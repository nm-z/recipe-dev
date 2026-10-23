// Qwen3.8 Flash Next (qwen4exp) decode oracle. Optional resident GPU matvecs.
// Dense attention only (indexer is a no-op while the context is below indexer.top_k + ratio).
#[path = "../engine/matvec.rs"]
#[allow(dead_code)]
mod matvec;
use std::collections::HashMap;
use std::fs::File;
use std::io::{BufReader, Read, Seek};
use std::os::unix::fs::FileExt;

const N_EMBD: usize = 2560;
const HC: usize = 4;
const HC_DIM: usize = N_EMBD * HC;
const N_LAYER: usize = 48;
const N_EXPERT: usize = 512;
const N_USED: usize = 10;
const FF: usize = 640;
const EPS: f32 = 1e-6;
const N_VOCAB: usize = 248320;
const KV_HEADS_K: usize = 16;
const V_HEADS: usize = 48;
const HEAD_S: usize = 128;
const CONV_DIM: usize = 10240;
const N_HEAD: usize = 24;
const N_HEAD_KV: usize = 2;
const HEAD_DIM: usize = 256;
const N_ROT: usize = 64;
const FREQ_BASE: f32 = 10000000.0;
const PLE_LAYER: usize = 1;
const EOS: u64 = 248044;

#[derive(Clone)]
struct T { file: usize, dims: Vec<u64>, ty: u32, off: u64 }

fn rd<const N: usize>(f: &mut impl Read) -> [u8; N] { let mut b = [0u8; N]; f.read_exact(&mut b).unwrap(); b }
fn u32_(f: &mut impl Read) -> u32 { u32::from_le_bytes(rd(f)) }
fn u64_(f: &mut impl Read) -> u64 { u64::from_le_bytes(rd(f)) }
fn str_(f: &mut impl Read) -> String { let n = u64_(f) as usize; let mut v = vec![0u8; n]; f.read_exact(&mut v).unwrap(); String::from_utf8_lossy(&v).into_owned() }
fn skip_val(f: &mut (impl Read + Seek), t: u32, keep_strings: bool) -> Vec<String> {
    let mut out = vec![];
    match t {
        0 | 1 | 7 => { rd::<1>(f); } 2 | 3 => { rd::<2>(f); } 4 | 5 | 6 => { rd::<4>(f); } 10 | 11 | 12 => { rd::<8>(f); }
        8 => { let s = str_(f); if keep_strings { out.push(s); } }
        9 => { let et = u32_(f); let n = u64_(f); for _ in 0..n { out.extend(skip_val(f, et, keep_strings)); } }
        _ => panic!("kv type {}", t),
    }
    out
}

struct Model {
    files: Vec<File>, t: HashMap<String, T>, vocab: Vec<String>, threads: usize,
    dense: std::sync::Mutex<HashMap<String, std::sync::Arc<Vec<u8>>>>,
    gpu: Option<std::sync::Mutex<matvec::Matvec>>, socket: Option<String>,
}

fn row_bytes(ty: u32, k: usize) -> usize {
    match ty { 0 => k * 4, 1 | 30 => k * 2, 8 => k / 32 * 34, 12 => k / 256 * 144, 13 => k / 256 * 176, 14 => k / 256 * 210,
        16 => k / 256 * 66, 19 => k / 256 * 50, 20 => k / 32 * 18, _ => panic!("type {}", ty) }
}
fn f16(b: &[u8]) -> f32 { half(u16::from_le_bytes([b[0], b[1]])) }
fn half(h: u16) -> f32 {
    let s = ((h >> 15) & 1) as u32; let e = ((h >> 10) & 31) as i32; let m = (h & 1023) as u32;
    let v = if e == 0 { (m as f32) * 2f32.powi(-24) } else if e == 31 { if m == 0 { f32::INFINITY } else { f32::NAN } } else { (1.0 + m as f32 / 1024.0) * 2f32.powi(e - 15) };
    if s == 1 { -v } else { v }
}
fn scale_min_k4(j: usize, q: &[u8]) -> (u8, u8) {
    if j < 4 { (q[j] & 63, q[j + 4] & 63) } else { ((q[j + 4] & 0xF) | ((q[j - 4] >> 6) << 4), (q[j + 4] >> 4) | ((q[j] >> 6) << 4)) }
}
const KV_IQ4NL: [f32; 16] = [-127., -104., -83., -65., -49., -35., -22., -10., 1., 13., 25., 38., 53., 69., 89., 113.];

pub struct Tables { iq2xxs: Vec<[f32; 8]>, iq1: Vec<[f32; 8]>, ksigns: [u8; 128] }
pub fn tables() -> Tables {
    let src = include_str!("iq-codebooks.txt");
    fn parse(src: &str, name: &str) -> Vec<u16> {
        let at = src.find(name).unwrap(); let rest = &src[at..]; let start = rest.find("= [").unwrap() + 3; let end = rest[start..].find("];").unwrap() + start;
        rest[start..end].split(',').map(str::trim).filter(|s| !s.is_empty()).map(|s| s.parse().unwrap()).collect()
    }
    let a = parse(src, "const IQ2_XXS:"); let b = parse(src, "const IQ1:");
    let iq2xxs = a.iter().map(|&k| { let mut g = [0f32; 8]; for l in 0..8 { g[l] = [8., 25., 43., 0.][((k >> (2 * l)) & 3) as usize]; } g }).collect();
    let iq1 = b.iter().map(|&k| { let mut g = [0f32; 8]; for l in 0..8 { g[l] = ((k >> (2 * l)) & 3) as f32 - 1.0; } g }).collect();
    let mut ksigns = [0u8; 128]; for i in 0..128 { ksigns[i] = (i as u8) | (((i as u32).count_ones() & 1) << 7) as u8; }
    Tables { iq2xxs, iq1, ksigns }
}

pub fn dequant_row(tb: &Tables, ty: u32, b: &[u8], k: usize, out: &mut [f32]) {
    match ty {
        0 => for i in 0..k { out[i] = f32::from_le_bytes([b[4 * i], b[4 * i + 1], b[4 * i + 2], b[4 * i + 3]]); },
        1 => for i in 0..k { out[i] = half(u16::from_le_bytes([b[2 * i], b[2 * i + 1]])); },
        30 => for i in 0..k { out[i] = f32::from_bits((u16::from_le_bytes([b[2 * i], b[2 * i + 1]]) as u32) << 16); },
        8 => for blk in 0..k / 32 { let p = &b[blk * 34..]; let d = f16(p); for j in 0..32 { out[blk * 32 + j] = d * (p[2 + j] as i8 as f32); } },
        20 => for blk in 0..k / 32 { let p = &b[blk * 18..]; let d = f16(p); for j in 0..16 { out[blk * 32 + j] = d * KV_IQ4NL[(p[2 + j] & 15) as usize]; out[blk * 32 + j + 16] = d * KV_IQ4NL[(p[2 + j] >> 4) as usize]; } },
        12 => for blk in 0..k / 256 {
            let p = &b[blk * 144..]; let d = f16(p); let dmin = f16(&p[2..]); let sc = &p[4..16]; let qs = &p[16..144]; let o = &mut out[blk * 256..];
            let mut is = 0; let mut q = 0; let mut oo = 0;
            for _ in 0..4 {
                let (s1, m1) = scale_min_k4(is, sc); let (s2, m2) = scale_min_k4(is + 1, sc);
                let (d1, mm1) = (d * s1 as f32, dmin * m1 as f32); let (d2, mm2) = (d * s2 as f32, dmin * m2 as f32);
                for l in 0..32 { o[oo + l] = d1 * (qs[q + l] & 0xF) as f32 - mm1; }
                for l in 0..32 { o[oo + 32 + l] = d2 * (qs[q + l] >> 4) as f32 - mm2; }
                q += 32; oo += 64; is += 2;
            }
        },
        13 => for blk in 0..k / 256 {
            let p = &b[blk * 176..]; let d = f16(p); let dmin = f16(&p[2..]); let sc = &p[4..16]; let qh = &p[16..48]; let ql = &p[48..176]; let o = &mut out[blk * 256..];
            let mut is = 0; let mut q = 0; let mut oo = 0; let (mut u1, mut u2) = (1u8, 2u8);
            for _ in 0..4 {
                let (s1, m1) = scale_min_k4(is, sc); let (s2, m2) = scale_min_k4(is + 1, sc);
                let (d1, mm1) = (d * s1 as f32, dmin * m1 as f32); let (d2, mm2) = (d * s2 as f32, dmin * m2 as f32);
                for l in 0..32 { o[oo + l] = d1 * ((ql[q + l] & 0xF) as f32 + if qh[l] & u1 != 0 { 16.0 } else { 0.0 }) - mm1; }
                for l in 0..32 { o[oo + 32 + l] = d2 * ((ql[q + l] >> 4) as f32 + if qh[l] & u2 != 0 { 16.0 } else { 0.0 }) - mm2; }
                q += 32; oo += 64; is += 2; u1 <<= 2; u2 <<= 2;
            }
        },
        14 => for blk in 0..k / 256 {
            let p = &b[blk * 210..]; let ql0 = &p[0..128]; let qh0 = &p[128..192]; let sc0 = &p[192..208]; let d = f16(&p[208..]); let o = &mut out[blk * 256..];
            for n in 0..2 {
                let ql = &ql0[n * 64..]; let qh = &qh0[n * 32..]; let sc = &sc0[n * 8..]; let oo = n * 128;
                for l in 0..32 {
                    let is = l / 16;
                    let q1 = ((ql[l] & 0xF) | ((qh[l] & 3) << 4)) as i32 - 32; let q2 = ((ql[l + 32] & 0xF) | (((qh[l] >> 2) & 3) << 4)) as i32 - 32;
                    let q3 = ((ql[l] >> 4) | (((qh[l] >> 4) & 3) << 4)) as i32 - 32; let q4 = ((ql[l + 32] >> 4) | (((qh[l] >> 6) & 3) << 4)) as i32 - 32;
                    o[oo + l] = d * (sc[is] as i8 as f32) * q1 as f32; o[oo + l + 32] = d * (sc[is + 2] as i8 as f32) * q2 as f32;
                    o[oo + l + 64] = d * (sc[is + 4] as i8 as f32) * q3 as f32; o[oo + l + 96] = d * (sc[is + 6] as i8 as f32) * q4 as f32;
                }
            }
        },
        19 => for blk in 0..k / 256 {
            let p = &b[blk * 50..]; let d = f16(p); let qs = &p[2..34]; let o = &mut out[blk * 256..];
            for ib in 0..8 {
                let qh = u16::from_le_bytes([p[34 + 2 * ib], p[35 + 2 * ib]]);
                let dl = d * (2 * ((qh >> 12) & 7) as i32 + 1) as f32; let delta = if qh & 0x8000 != 0 { -0.125 } else { 0.125 };
                for l in 0..4 {
                    let idx = qs[4 * ib + l] as usize | ((((qh >> (3 * l)) & 7) as usize) << 8);
                    let g = &tb.iq1[idx]; for j in 0..8 { o[ib * 32 + l * 8 + j] = dl * (g[j] + delta); }
                }
            }
        },
        16 => for blk in 0..k / 256 {
            let p = &b[blk * 66..]; let d = f16(p); let o = &mut out[blk * 256..];
            for ib in 0..8 {
                let q = &p[2 + ib * 8..]; let aux1 = u32::from_le_bytes([q[4], q[5], q[6], q[7]]);
                let db = d * (0.5 + (aux1 >> 28) as f32) * 0.25;
                for l in 0..4 {
                    let g = &tb.iq2xxs[q[l] as usize]; let signs = tb.ksigns[((aux1 >> (7 * l)) & 127) as usize];
                    for j in 0..8 { o[ib * 32 + l * 8 + j] = db * g[j] * if signs & (1 << j) != 0 { -1.0 } else { 1.0 }; }
                }
            }
        },
        _ => panic!("dequant type {}", ty),
    }
}

impl Model {
    fn open(paths: &[&str], threads: usize) -> Model {
        let mut files = vec![]; let mut t = HashMap::new(); let mut vocab = vec![];
        for (fi, p) in paths.iter().enumerate() {
            let mut f = BufReader::new(File::open(p).unwrap());
            assert_eq!(&rd::<4>(&mut f), b"GGUF"); u32_(&mut f); let nt = u64_(&mut f); let nkv = u64_(&mut f);
            for _ in 0..nkv { let k = str_(&mut f); let ty = u32_(&mut f); let keep = k == "tokenizer.ggml.tokens"; let v = skip_val(&mut f, ty, keep); if keep { vocab = v; } }
            let mut infos = vec![];
            for _ in 0..nt { let n = str_(&mut f); let nd = u32_(&mut f); let mut dims = vec![]; for _ in 0..nd { dims.push(u64_(&mut f)); } let ty = u32_(&mut f); let off = u64_(&mut f); infos.push((n, dims, ty, off)); }
            let pos = f.stream_position().unwrap(); let start = (pos + 31) & !31;
            for (n, dims, ty, off) in infos { t.insert(n, T { file: fi, dims, ty, off: start + off }); }
            files.push(f.into_inner());
        }
        let socket = std::env::var("RESIDENT_SOCKET").ok();
        let gpu = socket.as_ref().map(|socket| {
            let image = std::env::var("QUANT_CUBIN").expect("RESIDENT_SOCKET requires QUANT_CUBIN");
            let gpu = matvec::Matvec::open(socket, &std::fs::read(image).unwrap()).unwrap();
            assert!(gpu.manifest.full, "decode requires the full resident Flash-Next model and MTP head");
            std::sync::Mutex::new(gpu)
        });
        Model { files, t, vocab, threads, dense: std::sync::Mutex::new(HashMap::new()), gpu, socket }
    }
    fn get(&self, name: &str) -> &T { self.t.get(name).unwrap_or_else(|| panic!("missing tensor {}", name)) }
    fn read_f32(&self, name: &str) -> Vec<f32> {
        let t = self.get(name); let n: u64 = t.dims.iter().product(); assert_eq!(t.ty, 0);
        if let Some(gpu) = &self.gpu {
            return gpu.lock().unwrap().read_f32(name).unwrap();
        }
        let mut buf = vec![0u8; n as usize * 4]; self.files[t.file].read_exact_at(&mut buf, t.off).unwrap();
        buf.chunks(4).map(|c| f32::from_le_bytes([c[0], c[1], c[2], c[3]])).collect()
    }
    // y[r] = row(first_row + r) . x for r in 0..rows; the tensor is [k, total_rows(, experts)]; `expert` offsets whole matrices.
    fn matvec(&self, tb: &Tables, name: &str, expert: usize, rows: usize, x: &[f32], y: &mut [f32]) {
        if let Some(gpu) = &self.gpu {
            let result = gpu.lock().unwrap().mv(name, expert, x).unwrap();
            y[..rows].copy_from_slice(&result[..rows]); return;
        }
        let t = self.get(name); let k = t.dims[0] as usize; let rb = row_bytes(t.ty, k); assert_eq!(x.len(), k);
        let total_rows = t.dims[1] as usize; let base = t.off + (expert * total_rows * rb) as u64;
        let file = &self.files[t.file]; let ty = t.ty; let nth = self.threads.min(rows);
        let tot = (total_rows * rb) as u64;
        let cached: Option<std::sync::Arc<Vec<u8>>> = if t.dims.len() == 2 && tot < 400_000_000 { let mut g = self.dense.lock().unwrap(); Some(g.entry(name.to_string()).or_insert_with(|| { let mut b = vec![0u8; tot as usize]; file.read_exact_at(&mut b, t.off).unwrap(); std::sync::Arc::new(b) }).clone()) } else { None };
        let cached = &cached;
        let per = (rows + nth - 1) / nth;
        std::thread::scope(|s| {
            for (ci, ych) in y[..rows].chunks_mut(per).enumerate() {
                s.spawn(move || {
                    let r0 = ci * per; let n = ych.len(); let mut buf = vec![0u8; rb * n.min(64)]; let mut tmp = vec![0f32; k];
                    let mut r = 0;
                    while r < n {
                        let c = (n - r).min(64); let src: &[u8] = if let Some(d) = cached { &d[(r0 + r) * rb..(r0 + r + c) * rb] } else { file.read_exact_at(&mut buf[..rb * c], base + ((r0 + r) * rb) as u64).unwrap(); &buf[..rb * c] };
                        for i in 0..c { dequant_row(tb, ty, &src[i * rb..(i + 1) * rb], k, &mut tmp); let mut acc = 0f32; for j in 0..k { acc += tmp[j] * x[j]; } ych[r + i] = acc; }
                        r += c;
                    }
                });
            }
        });
    }
    fn row(&self, tb: &Tables, name: &str, row: usize, out: &mut [f32]) {
        let t = self.get(name); let k = t.dims[0] as usize; let rb = row_bytes(t.ty, k); let mut buf = vec![0u8; rb];
        if let Some(gpu) = &self.gpu {
            if name == "per_layer_token_embd.weight" {
                let socket = self.socket.as_ref().unwrap();
                matvec::resident::request(socket, &format!("HOST {name} {row}")).unwrap().read_exact(&mut buf).unwrap();
                dequant_row(tb, t.ty, &buf, k, out);
            } else { out.copy_from_slice(&gpu.lock().unwrap().row(name, 0, row).unwrap()); }
            return;
        }
        self.files[t.file].read_exact_at(&mut buf, t.off + (row * rb) as u64).unwrap(); dequant_row(tb, t.ty, &buf, k, out);
    }
}

fn silu(x: f32) -> f32 { x / (1.0 + (-x).exp()) }
fn sigmoid(x: f32) -> f32 { 1.0 / (1.0 + (-x).exp()) }
fn rms_scale(x: &[f32]) -> f32 { let s: f32 = x.iter().map(|v| v * v).sum(); 1.0 / (s / x.len() as f32 + EPS).sqrt() }
fn gnorm(x: &[f32], w: &[f32]) -> Vec<f32> { let mut o = vec![0f32; HC_DIM]; for s in 0..HC { let sc = rms_scale(&x[s * N_EMBD..(s + 1) * N_EMBD]); for e in 0..N_EMBD { o[s * N_EMBD + e] = x[s * N_EMBD + e] * sc * w[s * N_EMBD + e]; } } o }

struct State {
    res: Vec<f32>, conv: Vec<Vec<f32>>, ssm: Vec<Vec<f32>>, kc: Vec<Vec<f32>>, vc: Vec<Vec<f32>>, ple_hist: Vec<Vec<f32>>, toks: Vec<u64>,
}

struct Oracle { m: Model, tb: Tables, st: State, debug: bool, cache: HashMap<String, Vec<f32>> }

impl Oracle {
    fn small(&mut self, name: &str) -> Vec<f32> { if let Some(v) = self.cache.get(name) { return v.clone(); } let v = self.m.read_f32(name); self.cache.insert(name.to_string(), v.clone()); v }
    fn mv(&self, name: &str, x: &[f32], rows: usize) -> Vec<f32> { let mut y = vec![0f32; rows]; self.m.matvec(&self.tb, name, 0, rows, x, &mut y); y }

    fn hc_mix(&mut self, x: &[f32], norm: &str, down: &str, up: &str, inject: Option<&str>) -> (Vec<f32>, Vec<f32>) {
        let w = self.small(norm); let xn = gnorm(x, &w);
        let lo: Vec<f32> = self.mv(down, &xn, 320).iter().map(|v| silu(v / HC as f32)).collect();
        let gate: Vec<f32> = self.mv(up, &lo, HC_DIM).iter().map(|v| sigmoid(*v)).collect();
        let mut mixed = vec![0f32; N_EMBD];
        for e in 0..N_EMBD { let mut a = 0f32; for s in 0..HC { a += xn[s * N_EMBD + e] * gate[s * N_EMBD + e]; } mixed[e] = a / HC as f32; }
        let inj = match inject { Some(n) => { let iw = self.small(n); (0..HC).map(|s| (0..HC_DIM).map(|k| iw[s * HC_DIM + k] * xn[k]).sum::<f32>()).collect() } None => vec![] };
        (mixed, inj)
    }
    fn hc_combine(res: &mut [f32], blk: &[f32], inj: &[f32]) {
        for s in 0..HC { let w = 2.0 * sigmoid(inj[s] / HC as f32); for e in 0..N_EMBD { res[s * N_EMBD + e] += blk[e] * w; } }
    }
    fn rms_head(x: &mut [f32], w: &[f32]) { let sc = rms_scale(x); for i in 0..x.len() { x[i] = x[i] * sc * w[i]; } }
    fn rope(x: &mut [f32], pos: usize) {
        for i in 0..N_ROT / 2 {
            let theta = pos as f32 * FREQ_BASE.powf(-2.0 * i as f32 / N_ROT as f32);
            let (s, c) = theta.sin_cos(); let (a, b) = (x[i], x[i + N_ROT / 2]); x[i] = a * c - b * s; x[i + N_ROT / 2] = a * s + b * c;
        }
    }

    fn ple(&mut self, il: usize, pos: usize) {
        let hp = |s: &str| format!("blk.{il}.{s}");
        let tok = self.st.toks[pos];
        let mut c = [tok, EOS, EOS]; let mut cut = false;
        for s in 1..3usize { let t = if cut || pos < s { None } else { Some(self.st.toks[pos - s]) }; cut = cut || t.is_none() || t == Some(EOS); c[s] = if cut { EOS } else { t.unwrap() }; }
        let mult = [23703573157769u64, 20109073645365, 8052911324071];
        let offs: [u64; 16] = [0, 20000003, 40000026, 60000059, 80000106, 100000165, 120000228, 140000297, 160000374, 180000455, 200000548, 220000655, 240000802, 260000955, 280001114, 300001275];
        let vocab: [u64; 16] = [20000003, 20000023, 20000033, 20000047, 20000059, 20000063, 20000069, 20000077, 20000081, 20000093, 20000107, 20000147, 20000153, 20000159, 20000161, 20000171];
        let mut emb = vec![0f32; N_EMBD];
        for n in 2..=3usize {
            let mut mixed = c[0].wrapping_mul(mult[0]); for j in 1..n { mixed ^= c[j].wrapping_mul(mult[j]); }
            for g in 0..8 { let h = (n - 2) * 8 + g; let idx = (mixed % vocab[h] + offs[h]) as usize; self.m.row(&self.tb, "per_layer_token_embd.weight", idx, &mut emb[h * 160..(h + 1) * 160]); }
        }
        let key = self.mv(&hp("ple_key.weight"), &emb, HC_DIM); let value = self.mv(&hp("ple_value.weight"), &emb, N_EMBD);
        let wk = self.small(&hp("ple_norm_key.weight")); let wq = self.small(&hp("ple_norm_query.weight")); let wc = self.small(&hp("ple_norm_conv.weight"));
        let key = gnorm(&key, &wk); let query = gnorm(&self.st.res, &wq);
        let mut gated = vec![0f32; HC_DIM];
        for s in 0..HC {
            let dot: f32 = (0..N_EMBD).map(|e| key[s * N_EMBD + e] * query[s * N_EMBD + e]).sum::<f32>() / (N_EMBD as f32).sqrt();
            let mag = dot.abs().max(1e-6).sqrt(); let sg = if dot > 0.0 { 1.0 } else if dot < 0.0 { -1.0 } else { 0.0 }; let gate = sigmoid(sg * mag);
            for e in 0..N_EMBD { gated[s * N_EMBD + e] = value[e] * gate; }
        }
        let normalized = gnorm(&gated, &wc);
        let cw = self.small(&hp("ple_conv1d.weight"));
        let hist = &self.st.ple_hist[0]; // columns oldest..newest, 9 columns
        let mut conv = vec![0f32; HC_DIM];
        for c in 0..HC_DIM {
            let mut a = 0f32;
            for k in 0..4 { let back = (3 - k) * 3; let v = if back == 0 { normalized[c] } else { hist[(9 - back) * HC_DIM + c] }; a += cw[k + 4 * c] * v; }
            conv[c] = silu(a);
        }
        let h = &mut self.st.ple_hist[0]; h.drain(0..HC_DIM); h.extend_from_slice(&normalized);
        for i in 0..HC_DIM { self.st.res[i] += gated[i] + conv[i]; }
    }

    fn linear_attn(&mut self, il: usize, x: &[f32]) -> Vec<f32> {
        let hp = |s: &str| format!("blk.{il}.{s}");
        let qkv = self.mv(&hp("attn_qkv.weight"), x, CONV_DIM); let z = self.mv(&hp("attn_gate.weight"), x, V_HEADS * HEAD_S);
        let beta: Vec<f32> = self.mv(&hp("ssm_beta.weight"), x, V_HEADS).iter().map(|v| sigmoid(*v)).collect();
        let alpha = self.mv(&hp("ssm_alpha.weight"), x, V_HEADS);
        let dt = self.small(&hp("ssm_dt.bias")); let a = self.small(&hp("ssm_a"));
        let gate: Vec<f32> = (0..V_HEADS).map(|h| { let v = alpha[h] + dt[h]; let sp = if v > 20.0 { v } else { v.exp().ln_1p() }; sp * a[h] }).collect();
        let cw = self.small(&hp("ssm_conv1d.weight"));
        let state = &mut self.st.conv[il]; // 3 columns x CONV_DIM
        let mut co = vec![0f32; CONV_DIM];
        for c in 0..CONV_DIM {
            let mut acc = 0f32;
            for i in 0..4 { let v = if i < 3 { state[i * CONV_DIM + c] } else { qkv[c] }; acc += v * cw[i + 4 * c]; }
            co[c] = silu(acc);
        }
        state.drain(0..CONV_DIM); state.extend_from_slice(&qkv);
        let (qv, rest) = co.split_at_mut(KV_HEADS_K * HEAD_S); let (kv, vv) = rest.split_at_mut(KV_HEADS_K * HEAD_S);
        for h in 0..KV_HEADS_K { for v in [&mut qv[h * HEAD_S..(h + 1) * HEAD_S], &mut kv[h * HEAD_S..(h + 1) * HEAD_S]] { let n = v.iter().map(|x| x * x).sum::<f32>().sqrt().max(EPS); for x in v.iter_mut() { *x /= n; } } }
        let nw = self.small(&hp("ssm_norm.weight")); let mut out = vec![0f32; V_HEADS * HEAD_S];
        let qscale = 1.0 / (HEAD_S as f32).sqrt();
        for h in 0..V_HEADS {
            let kh = h % KV_HEADS_K; let q = &qv[kh * HEAD_S..(kh + 1) * HEAD_S]; let k = &kv[kh * HEAD_S..(kh + 1) * HEAD_S]; let v = &vv[h * HEAD_S..(h + 1) * HEAD_S];
            let s = &mut self.st.ssm[il][h * HEAD_S * HEAD_S..(h + 1) * HEAD_S * HEAD_S]; // s[i*128 + j], i = key dim
            let g = gate[h].exp();
            for e in s.iter_mut() { *e *= g; }
            let mut d = [0f32; HEAD_S];
            for j in 0..HEAD_S { let mut sk = 0f32; for i in 0..HEAD_S { sk += s[i * HEAD_S + j] * k[i]; } d[j] = (v[j] - sk) * beta[h]; }
            for i in 0..HEAD_S { for j in 0..HEAD_S { s[i * HEAD_S + j] += k[i] * d[j]; } }
            let o = &mut out[h * HEAD_S..(h + 1) * HEAD_S];
            for j in 0..HEAD_S { let mut a = 0f32; for i in 0..HEAD_S { a += s[i * HEAD_S + j] * q[i] * qscale; } o[j] = a; }
            let sc = rms_scale(o);
            for j in 0..HEAD_S { o[j] = o[j] * sc * nw[j] * sigmoid(z[h * HEAD_S + j]); }
        }
        self.mv(&hp("ssm_out.weight"), &out, N_EMBD)
    }

    fn full_attn(&mut self, il: usize, x: &[f32], pos: usize) -> Vec<f32> {
        let hp = |s: &str| format!("blk.{il}.{s}");
        let qf = self.mv(&hp("attn_q.weight"), x, N_HEAD * HEAD_DIM * 2);
        let mut k = self.mv(&hp("attn_k.weight"), x, N_HEAD_KV * HEAD_DIM); let v = self.mv(&hp("attn_v.weight"), x, N_HEAD_KV * HEAD_DIM);
        let qn = self.small(&hp("attn_q_norm.weight")); let kn = self.small(&hp("attn_k_norm.weight"));
        let mut q = vec![0f32; N_HEAD * HEAD_DIM]; let mut gate = vec![0f32; N_HEAD * HEAD_DIM];
        for h in 0..N_HEAD { q[h * HEAD_DIM..(h + 1) * HEAD_DIM].copy_from_slice(&qf[h * 512..h * 512 + 256]); gate[h * HEAD_DIM..(h + 1) * HEAD_DIM].copy_from_slice(&qf[h * 512 + 256..h * 512 + 512]); }
        for h in 0..N_HEAD { let s = &mut q[h * HEAD_DIM..(h + 1) * HEAD_DIM]; Self::rms_head(s, &qn); Self::rope(s, pos); }
        for h in 0..N_HEAD_KV { let s = &mut k[h * HEAD_DIM..(h + 1) * HEAD_DIM]; Self::rms_head(s, &kn); Self::rope(s, pos); }
        self.st.kc[il].extend_from_slice(&k); self.st.vc[il].extend_from_slice(&v);
        let n = self.st.kc[il].len() / (N_HEAD_KV * HEAD_DIM); let scale = 1.0 / (HEAD_DIM as f32).sqrt();
        let mut o = vec![0f32; N_HEAD * HEAD_DIM];
        for h in 0..N_HEAD {
            let kvh = h / (N_HEAD / N_HEAD_KV); let qh = &q[h * HEAD_DIM..(h + 1) * HEAD_DIM];
            let mut sc: Vec<f32> = (0..n).map(|t| { let kk = &self.st.kc[il][(t * N_HEAD_KV + kvh) * HEAD_DIM..][..HEAD_DIM]; qh.iter().zip(kk).map(|(a, b)| a * b).sum::<f32>() * scale }).collect();
            let mx = sc.iter().cloned().fold(f32::MIN, f32::max); let mut sum = 0f32; for s in sc.iter_mut() { *s = (*s - mx).exp(); sum += *s; }
            for t in 0..n { let w = sc[t] / sum; let vv = &self.st.vc[il][(t * N_HEAD_KV + kvh) * HEAD_DIM..][..HEAD_DIM]; for d in 0..HEAD_DIM { o[h * HEAD_DIM + d] += w * vv[d]; } }
        }
        for i in 0..o.len() { o[i] *= sigmoid(gate[i]); }
        self.mv(&hp("attn_output.weight"), &o, N_EMBD)
    }

    fn ffn(&mut self, il: usize, x: &[f32]) -> Vec<f32> {
        let hp = |s: &str| format!("blk.{il}.{s}");
        let logits = self.mv(&hp("ffn_gate_inp.weight"), x, N_EXPERT);
        let mx = logits.iter().cloned().fold(f32::MIN, f32::max); let mut p: Vec<f32> = logits.iter().map(|l| (l - mx).exp()).collect(); let s: f32 = p.iter().sum(); for v in p.iter_mut() { *v /= s; }
        let mut idx: Vec<usize> = (0..N_EXPERT).collect(); idx.sort_by(|&a, &b| p[b].partial_cmp(&p[a]).unwrap().then(a.cmp(&b))); idx.truncate(N_USED);
        let wsum: f32 = idx.iter().map(|&e| p[e]).sum::<f32>().max(6.103515625e-5);
        let mut out = vec![0f32; N_EMBD];
        if self.debug { eprintln!("  L{il} experts {:?}", idx.iter().map(|&e| (e, (p[e] / wsum * 1000.0).round() / 1000.0)).collect::<Vec<_>>()); }
        for &e in &idx {
            let w = p[e] / wsum; let (mut g, mut u) = (vec![0f32; FF], vec![0f32; FF]);
            self.m.matvec(&self.tb, &hp("ffn_gate_exps.weight"), e, FF, x, &mut g); self.m.matvec(&self.tb, &hp("ffn_up_exps.weight"), e, FF, x, &mut u);
            let h: Vec<f32> = (0..FF).map(|i| silu(g[i]) * u[i]).collect();
            let mut d = vec![0f32; N_EMBD]; self.m.matvec(&self.tb, &hp("ffn_down_exps.weight"), e, N_EMBD, &h, &mut d);
            for i in 0..N_EMBD { out[i] += w * d[i]; }
        }
        let g = self.mv(&hp("ffn_gate_shexp.weight"), x, FF); let u = self.mv(&hp("ffn_up_shexp.weight"), x, FF);
        let h: Vec<f32> = (0..FF).map(|i| silu(g[i]) * u[i]).collect(); let d = self.mv(&hp("ffn_down_shexp.weight"), &h, N_EMBD);
        let gw = self.small(&hp("ffn_gate_inp_shexp.weight")); let sg = sigmoid(gw.iter().zip(x).map(|(a, b)| a * b).sum::<f32>());
        for i in 0..N_EMBD { out[i] += d[i] * sg; }
        out
    }

    fn forward(&mut self, token: u64) -> Vec<f32> {
        let pos = self.st.toks.len(); self.st.toks.push(token);
        let mut emb = vec![0f32; N_EMBD]; self.m.row(&self.tb, "token_embd.weight", token as usize, &mut emb);
        for s in 0..HC { self.st.res[s * N_EMBD..(s + 1) * N_EMBD].copy_from_slice(&emb); }
        for il in 0..N_LAYER {
            if il == PLE_LAYER { self.ple(il, pos); }
            let hp = |s: &str| format!("blk.{il}.{s}");
            let res = self.st.res.clone();
            let (cur, inj) = self.hc_mix(&res, &hp("hc_attn_norm.weight"), &hp("hc_attn_down.weight"), &hp("hc_attn_up.weight"), Some(&hp("hc_attn_inject.weight")));
            let blk = if il % 4 == 3 { self.full_attn(il, &cur, pos) } else { self.linear_attn(il, &cur) };
            let mut r = self.st.res.clone(); Self::hc_combine(&mut r, &blk, &inj);
            let (cur, inj) = self.hc_mix(&r, &hp("hc_ffn_norm.weight"), &hp("hc_ffn_down.weight"), &hp("hc_ffn_up.weight"), Some(&hp("hc_ffn_inject.weight")));
            let f = self.ffn(il, &cur); Self::hc_combine(&mut r, &f, &inj);
            self.st.res = r;
            if self.debug { let n: f32 = self.st.res.iter().map(|v| v * v).sum::<f32>().sqrt(); eprintln!("L{il} res_norm {n:.4} res[0..3] {:?}", &self.st.res[..3]); }
        }
        let res = self.st.res.clone();
        let (cur, _) = self.hc_mix(&res, "output_hc_norm.weight", "output_hc_down.weight", "output_hc_up.weight", None);
        self.mv("output.weight", &cur, N_VOCAB)
    }
    fn text(&self, id: usize) -> String { self.m.vocab[id].replace('Ġ', " ").replace('Ċ', "\\n") }
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let dir = std::env::var("MODEL_DIR").unwrap_or("/data/archy-models/unsloth/Qwen3.8-Flash-Next-IQ1_S".into());
    let p = |i: u32| format!("{dir}/Qwen3.8-Flash-Next-UD-IQ1_S-0000{i}-of-00003.gguf");
    let (p1, p2, p3) = (p(1), p(2), p(3));
    let threads: usize = std::env::var("THREADS").ok().and_then(|v| v.parse().ok()).unwrap_or(16);
    let m = Model::open(&[&p1, &p2, &p3], threads);
    let mut ids: Vec<u64> = vec![]; let mut gen = 8usize; let mut debug = false;
    let mut i = 1;
    while i < a.len() {
        match a[i].as_str() {
            "--ids" => { i += 1; ids.extend(a[i].split(',').map(|s| s.parse::<u64>().unwrap())); }
            "--text" => { i += 1; for piece in a[i].split('|') { let key = piece.replace(' ', "Ġ").replace('\n', "Ċ"); let id = m.vocab.iter().position(|v| *v == key).unwrap_or_else(|| panic!("no token {piece:?}")); ids.push(id as u64); } }
            "--gen" => { i += 1; gen = a[i].parse().unwrap(); }
            "--debug" => debug = true,
            _ => panic!("arg {}", a[i]),
        }
        i += 1;
    }
    let st = State { res: vec![0.0; HC_DIM], conv: vec![vec![0.0; 3 * CONV_DIM]; N_LAYER], ssm: (0..N_LAYER).map(|l| if l % 4 == 3 { vec![] } else { vec![0.0; V_HEADS * HEAD_S * HEAD_S] }).collect(),
        kc: vec![vec![]; N_LAYER], vc: vec![vec![]; N_LAYER], ple_hist: vec![vec![0.0; 9 * HC_DIM]], toks: vec![] };
    let mut o = Oracle { m, tb: tables(), st, debug, cache: HashMap::new() };
    let mut next = 0u64; let mut text = String::new();
    for step in 0..ids.len() + gen {
        let tok = if step < ids.len() { ids[step] } else { next };
        let t0 = std::time::Instant::now();
        let logits = o.forward(tok);
        let mut order: Vec<usize> = (0..N_VOCAB).collect(); order.select_nth_unstable_by(5, |&x, &y| logits[y].partial_cmp(&logits[x]).unwrap()); order.truncate(5); order.sort_by(|&x, &y| logits[y].partial_cmp(&logits[x]).unwrap());
        next = order[0] as u64;
        if step >= ids.len() - 1 { text.push_str(&o.text(next as usize)); }
        println!("step {step} in={tok} next={next} {:?} top5={:?} ({:.1}s)", o.text(next as usize), order.iter().map(|&i| (i, logits[i])).collect::<Vec<_>>(), t0.elapsed().as_secs_f64());
    }
    println!("TEXT: {text}");
    println!("IDS: {:?}", o.st.toks);
}
