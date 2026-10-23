use std::ffi::{CString, c_char, c_void};
use std::fs::{self, File};
use std::io::{self, BufReader, Read, Seek, SeekFrom};

#[repr(C)]
#[derive(Default)]
struct Device {
	context: usize,
	ordinal: i32,
	sm: u32,
}
unsafe extern "C" {
	fn ptx_emit_matvec_q5_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn ptx_emit_matvec_q3_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn cuda_open(device: *mut Device, ordinal: i32) -> i32;
	fn cuda_compile(out: *mut [usize; 2], ptx: *const u8, name: *const u8) -> i32;
	fn cuda_alloc(out: *mut u64, bytes: usize) -> i32;
	fn cuda_upload(dst: u64, src: *const c_void, bytes: usize) -> i32;
	fn cuda_download(dst: *mut c_void, src: u64, bytes: usize) -> i32;
	fn cuda_launch(kernel: usize, blocks: u32, threads: u32, args: *mut *mut c_void) -> i32;
	fn cuda_sync() -> i32;
	fn cuda_free(buffer: u64) -> i32;
	fn cuda_unload(module: usize) -> i32;
	fn cuda_close(context: usize) -> i32;
	fn dlopen(path: *const c_char, flags: i32) -> *mut c_void;
	fn dlsym(library: *mut c_void, name: *const c_char) -> *mut c_void;
	fn dlclose(library: *mut c_void) -> i32;
}
#[derive(Clone, Copy)]
enum Format {
	Q5,
	Q3,
}
impl Format {
	fn tag(self) -> &'static str {
		match self {
			Self::Q5 => "q5_k",
			Self::Q3 => "q3_k",
		}
	}
	fn bytes(self) -> usize {
		match self {
			Self::Q5 => 176,
			Self::Q3 => 110,
		}
	}
	fn kind(self) -> u32 {
		match self {
			Self::Q5 => 13,
			Self::Q3 => 11,
		}
	}
}
fn check(code: i32) {
	assert_eq!(code, 0, "CUDA status");
}
fn xnum(k: usize) -> i64 {
	((k * 5 % 3) as i64) - 1
}
fn factor(row: usize, block: usize, second: bool) -> (u16, i64) {
	let choices = [(0x3000, 2), (0xb000, -2), (0x2c00, 1), (0xac00, -1), (0x0000, 0)];
	choices[if second { (row * 3 + block + 1) % 5 } else { (row + block) % 5 }]
}
fn q5_quant(r: usize, b: usize, k: usize) -> u8 {
	((r * 3 + b * 11 + k * 7 + k / 32 * 5) % 32) as u8
}
fn q5_scale(r: usize, b: usize, g: usize) -> u8 {
	((r * 11 + b * 7 + g * 13) % 64) as u8
}
fn q5_min(r: usize, b: usize, g: usize) -> u8 {
	((r * 19 + b * 3 + g * 23) % 64) as u8
}
fn q3_quant(r: usize, b: usize, k: usize) -> i8 {
	((r * 11 + b * 7 + k * 13 + k / 16 * 3) % 8) as i8 - 4
}
fn q3_scale(r: usize, b: usize, g: usize) -> i8 {
	((r * 19 + b * 29 + g * 17) % 64) as i8 - 32
}
fn logical_weight(f: Format, r: usize, b: usize, k: usize) -> i64 {
	match f {
		Format::Q5 => factor(r, b, false).1 * q5_scale(r, b, k / 32) as i64 * q5_quant(r, b, k) as i64 - factor(r, b, true).1 * q5_min(r, b, k / 32) as i64,
		Format::Q3 => factor(r, b, false).1 * q3_scale(r, b, k / 16) as i64 * q3_quant(r, b, k) as i64,
	}
}
fn half(bits: u16) -> f32 {
	let sign = (bits as u32 & 0x8000) << 16;
	let exp = (bits >> 10) & 31;
	let mut frac = (bits & 1023) as u32;
	let value = if exp == 0 {
		if frac == 0 {
			sign
		} else {
			let mut e = 113u32;
			while frac & 1024 == 0 {
				frac <<= 1;
				e -= 1;
			}
			sign | (e << 23) | ((frac & 1023) << 13)
		}
	} else if exp == 31 {
		sign | 0x7f800000 | (frac << 13)
	} else {
		sign | (((exp as u32) + 112) << 23) | (frac << 13)
	};
	f32::from_bits(value)
}
fn q5_scale_min(raw: &[u8], g: usize) -> (u8, u8) {
	let s = &raw[4..16];
	if g < 4 {
		(s[g] & 63, s[g + 4] & 63)
	} else {
		((s[g + 4] & 15) | ((s[g - 4] >> 6) << 4), (s[g + 4] >> 4) | ((s[g] >> 6) << 4))
	}
}
fn decode(f: Format, raw: &[u8]) -> [f32; 256] {
	let mut values = [0f32; 256];
	match f {
		Format::Q5 => {
			let d = half(u16::from_le_bytes(raw[0..2].try_into().unwrap()));
			let dm = half(u16::from_le_bytes(raw[2..4].try_into().unwrap()));
			let mut mask = 1u8;
			for chunk in 0..4 {
				let (s0, m0) = q5_scale_min(raw, 2 * chunk);
				let (s1, m1) = q5_scale_min(raw, 2 * chunk + 1);
				for lane in 0..32 {
					let low = raw[48 + chunk * 32 + lane];
					let high = raw[16 + lane];
					let a = (low & 15) + if high & mask != 0 { 16 } else { 0 };
					let b = (low >> 4) + if high & mask.wrapping_shl(1) != 0 { 16 } else { 0 };
					values[64 * chunk + lane] = (d * s0 as f32) * a as f32 - dm * m0 as f32;
					values[64 * chunk + lane + 32] = (d * s1 as f32) * b as f32 - dm * m1 as f32;
				}
				mask = mask.wrapping_shl(2);
			}
		}
		Format::Q3 => {
			let d = half(u16::from_le_bytes(raw[108..110].try_into().unwrap()));
			let a = u32::from_le_bytes(raw[96..100].try_into().unwrap());
			let b = u32::from_le_bytes(raw[100..104].try_into().unwrap());
			let hi = u32::from_le_bytes(raw[104..108].try_into().unwrap());
			let words = [
				(a & 0x0f0f0f0f) | ((hi & 0x03030303) << 4),
				(b & 0x0f0f0f0f) | (((hi >> 2) & 0x03030303) << 4),
				((a >> 4) & 0x0f0f0f0f) | (((hi >> 4) & 0x03030303) << 4),
				((b >> 4) & 0x0f0f0f0f) | (((hi >> 6) & 0x03030303) << 4),
			];
			let mut scales = [0i8; 16];
			for (group, w) in words.iter().enumerate() {
				for lane in 0..4 {
					scales[group * 4 + lane] = ((w >> (lane * 8)) & 255) as i8 - 32;
				}
			}
			let mut mask = 1u8;
			for part in 0..2 {
				for quarter in 0..4 {
					for half_group in 0..2 {
						let scale = d * scales[part * 8 + quarter * 2 + half_group] as f32;
						for lane in 0..16 {
							let at = lane + half_group * 16;
							let low = (raw[32 + part * 32 + at] >> (quarter * 2)) & 3;
							let quant = low as i8 - if raw[at] & mask != 0 { 0 } else { 4 };
							values[part * 128 + quarter * 32 + at] = scale * quant as f32;
						}
					}
					mask = mask.wrapping_shl(1);
				}
			}
		}
	}
	values
}
fn packed(f: Format, rows: usize, blocks: usize) -> Vec<u8> {
	let mut weights = vec![0u8; rows * blocks * f.bytes()];
	for r in 0..rows {
		for b in 0..blocks {
			let raw = &mut weights[(r * blocks + b) * f.bytes()..][..f.bytes()];
			match f {
				Format::Q5 => {
					raw[0..2].copy_from_slice(&factor(r, b, false).0.to_le_bytes());
					raw[2..4].copy_from_slice(&factor(r, b, true).0.to_le_bytes());
					for g in 0..4 {
						let s = q5_scale(r, b, g);
						let m = q5_min(r, b, g);
						let sh = q5_scale(r, b, g + 4);
						let mh = q5_min(r, b, g + 4);
						raw[4 + g] = s | ((sh >> 4) << 6);
						raw[8 + g] = m | ((mh >> 4) << 6);
						raw[12 + g] = (sh & 15) | ((mh & 15) << 4);
					}
					for chunk in 0..4 {
						for lane in 0..32 {
							let a = q5_quant(r, b, chunk * 64 + lane);
							let c = q5_quant(r, b, chunk * 64 + lane + 32);
							raw[48 + chunk * 32 + lane] = (a & 15) | ((c & 15) << 4);
							raw[16 + lane] |= (a >> 4) << (chunk * 2) | (c >> 4) << (chunk * 2 + 1);
						}
					}
				}
				Format::Q3 => {
					for g in 0..16 {
						let s = (q3_scale(r, b, g) as i16 + 32) as u8;
						raw[96 + g % 8] |= (s & 15) << (if g < 8 { 0 } else { 4 });
						raw[104 + g % 4] |= (s >> 4) << (2 * (g / 4));
					}
					raw[108..110].copy_from_slice(&factor(r, b, false).0.to_le_bytes());
					for part in 0..2 {
						for lane in 0..32 {
							let mut low = 0;
							for quarter in 0..4 {
								let k = part * 128 + quarter * 32 + lane;
								let q = q3_quant(r, b, k);
								low |= ((q as u8) & 3) << (quarter * 2);
								if q >= 0 {
									raw[lane] |= 1 << (part * 4 + quarter);
								}
							}
							raw[32 + part * 32 + lane] = low;
						}
					}
				}
			}
			let decoded = decode(f, raw);
			for k in 0..256 {
				assert_eq!(decoded[k], logical_weight(f, r, b, k) as f32 / 16.0, "packed fixture roundtrip");
			}
		}
	}
	weights
}
fn reference(f: Format, row: usize, cols: usize) -> f32 {
	(0..cols).map(|k| logical_weight(f, row, k / 256, k % 256) * xnum(k)).sum::<i64>() as f32 / 128.0
}
fn fnv(bytes: &[u8]) -> u64 {
	bytes.iter().fold(0xcbf29ce484222325, |h, b| (h ^ *b as u64).wrapping_mul(0x100000001b3))
}
fn f32_bytes(values: &[f32]) -> Vec<u8> {
	values.iter().flat_map(|x| x.to_le_bytes()).collect()
}
unsafe fn identity(device: i32) -> String {
	unsafe {
		let library = dlopen(c"libcuda.so.1".as_ptr(), 2);
		assert!(!library.is_null());
		let mut symbol = dlsym(library, c"cuDeviceGetUuid_v2".as_ptr());
		if symbol.is_null() {
			symbol = dlsym(library, c"cuDeviceGetUuid".as_ptr());
		}
		assert!(!symbol.is_null());
		let get_uuid: extern "C" fn(*mut u8, i32) -> i32 = std::mem::transmute(symbol);
		let mut uuid = [0u8; 16];
		check(get_uuid(uuid.as_mut_ptr(), device));
		check(dlclose(library));
		let h: String = uuid.iter().map(|b| format!("{b:02x}")).collect();
		format!("GPU-{}-{}-{}-{}-{}", &h[..8], &h[8..12], &h[12..16], &h[16..20], &h[20..])
	}
}
unsafe fn select_ordinal(expected: &str) -> (i32, *mut c_void) {
	unsafe {
		let library = dlopen(c"libcuda.so.1".as_ptr(), 2);
		assert!(!library.is_null());
		let init_symbol = dlsym(library, c"cuInit".as_ptr());
		let count_symbol = dlsym(library, c"cuDeviceGetCount".as_ptr());
		let get_symbol = dlsym(library, c"cuDeviceGet".as_ptr());
		assert!(!init_symbol.is_null() && !count_symbol.is_null() && !get_symbol.is_null());
		let init: extern "C" fn(u32) -> i32 = std::mem::transmute(init_symbol);
		let count: extern "C" fn(*mut i32) -> i32 = std::mem::transmute(count_symbol);
		let get: extern "C" fn(*mut i32, i32) -> i32 = std::mem::transmute(get_symbol);
		let mut symbol = dlsym(library, c"cuDeviceGetUuid_v2".as_ptr());
		if symbol.is_null() {
			symbol = dlsym(library, c"cuDeviceGetUuid".as_ptr());
		}
		assert!(!symbol.is_null());
		let get_uuid: extern "C" fn(*mut u8, i32) -> i32 = std::mem::transmute(symbol);
		check(init(0));
		let mut n = 0;
		check(count(&mut n));
		let mut selected = None;
		for ordinal in 0..n {
			let mut device = 0;
			check(get(&mut device, ordinal));
			let mut uuid = [0u8; 16];
			check(get_uuid(uuid.as_mut_ptr(), device));
			let h: String = uuid.iter().map(|b| format!("{b:02x}")).collect();
			let value = format!("GPU-{}-{}-{}-{}-{}", &h[..8], &h[8..12], &h[12..16], &h[16..20], &h[20..]);
			if value == expected {
				assert!(selected.is_none());
				selected = Some(ordinal);
			}
		}
		(selected.expect("expected UUID is absent from driver enumeration"), library)
	}
}
unsafe fn gpu(kernel: usize, mut rows: u32, mut cols: u32, weights: &[u8], x: &[f32]) -> (Vec<f32>, usize) {
	unsafe {
		let mut y = vec![f32::from_bits(0x7fc00001); rows as usize + 64];
		let (mut dw, mut dx, mut dy) = (0, 0, 0);
		check(cuda_alloc(&mut dw, weights.len().max(16)));
		check(cuda_alloc(&mut dx, (x.len() * 4).max(16)));
		check(cuda_alloc(&mut dy, y.len() * 4));
		if !weights.is_empty() {
			check(cuda_upload(dw, weights.as_ptr().cast(), weights.len()));
		}
		if !x.is_empty() {
			check(cuda_upload(dx, x.as_ptr().cast(), x.len() * 4));
		}
		check(cuda_upload(dy, y.as_ptr().cast(), y.len() * 4));
		let mut wback = vec![0u8; weights.len()];
		let mut xback = vec![0f32; x.len()];
		if !weights.is_empty() {
			check(cuda_download(wback.as_mut_ptr().cast(), dw, wback.len()));
		}
		if !x.is_empty() {
			check(cuda_download(xback.as_mut_ptr().cast(), dx, xback.len() * 4));
		}
		let upload_bad = wback.iter().zip(weights).filter(|(a, b)| a != b).count() + xback.iter().zip(x).filter(|(a, b)| a.to_bits() != b.to_bits()).count();
		if upload_bad != 0 {
			check(cuda_free(dw));
			check(cuda_free(dx));
			check(cuda_free(dy));
			panic!("prelaunch upload_mismatches={upload_bad}");
		}
		let mut args: [*mut c_void; 5] = [
			(&mut dw as *mut u64).cast(),
			(&mut dx as *mut u64).cast(),
			(&mut dy as *mut u64).cast(),
			(&mut rows as *mut u32).cast(),
			(&mut cols as *mut u32).cast(),
		];
		check(cuda_launch(kernel, rows.div_ceil(8).max(1), 256, args.as_mut_ptr()));
		check(cuda_sync());
		check(cuda_download(y.as_mut_ptr().cast(), dy, y.len() * 4));
		let guard = y[rows as usize..].iter().filter(|v| v.to_bits() != 0x7fc00001).count();
		check(cuda_free(dw));
		check(cuda_free(dx));
		check(cuda_free(dy));
		y.truncate(rows as usize);
		(y, guard)
	}
}
fn read32<R: Read>(r: &mut R) -> io::Result<u32> {
	let mut b = [0; 4];
	r.read_exact(&mut b)?;
	Ok(u32::from_le_bytes(b))
}
fn read64<R: Read>(r: &mut R) -> io::Result<u64> {
	let mut b = [0; 8];
	r.read_exact(&mut b)?;
	Ok(u64::from_le_bytes(b))
}
fn string<R: Read>(r: &mut R) -> io::Result<Vec<u8>> {
	let n = read64(r)? as usize;
	assert!(n < 16 << 20);
	let mut b = vec![0; n];
	r.read_exact(&mut b)?;
	Ok(b)
}
fn skip<R: Read + Seek>(r: &mut R, kind: u32) -> io::Result<()> {
	let n = match kind {
		0 | 1 | 7 => 1,
		2 | 3 => 2,
		4 | 5 | 6 => 4,
		10 | 11 | 12 => 8,
		8 => read64(r)?,
		9 => {
			let inner = read32(r)?;
			let n = read64(r)?;
			for _ in 0..n {
				skip(r, inner)?;
			}
			return Ok(());
		}
		_ => return Err(io::ErrorKind::InvalidData.into()),
	};
	r.seek(SeekFrom::Current(n as i64))?;
	Ok(())
}
fn real_rows(f: Format) -> io::Result<(Vec<u8>, Vec<f32>, Vec<f32>, Vec<usize>, String, u64)> {
	let (path, name) = match f {
		Format::Q5 => (
			"/home/nate/mnt/sentry-models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-00002-of-00003.gguf",
			"blk.23.attn_output.weight",
		),
		Format::Q3 => ("/home/nate/models/qwen27b/Qwen3.8-27B-UD-IQ2_XXS.gguf", "output.weight"),
	};
	let mut r = BufReader::new(File::open(path)?);
	assert_eq!(read32(&mut r)?, 0x46554747);
	assert_eq!(read32(&mut r)?, 3);
	let tensors = read64(&mut r)?;
	let kvs = read64(&mut r)?;
	let mut align = 32;
	for _ in 0..kvs {
		let key = string(&mut r)?;
		let kind = read32(&mut r)?;
		if key == b"general.alignment" && kind == 4 {
			align = read32(&mut r)? as u64;
		} else {
			skip(&mut r, kind)?;
		}
	}
	let mut found = None;
	for _ in 0..tensors {
		let tensor = string(&mut r)?;
		let nd = read32(&mut r)?;
		let mut dims = Vec::new();
		for _ in 0..nd {
			dims.push(read64(&mut r)?);
		}
		let kind = read32(&mut r)?;
		let off = read64(&mut r)?;
		if tensor == name.as_bytes() {
			found = Some((dims, kind, off));
		}
	}
	let at = r.stream_position()?;
	let data = at + (align - at % align) % align;
	let (dims, kind, off) = found.unwrap();
	assert_eq!(kind, f.kind());
	assert_eq!(dims.len(), 2);
	assert_eq!(dims[0] % 256, 0);
	let cols = dims[0] as usize;
	let rows = dims[1] as usize;
	let selected = vec![0, rows / 2, rows - 1];
	let row_bytes = cols / 256 * f.bytes();
	let mut weights = vec![0u8; selected.len() * row_bytes];
	for (i, row) in selected.iter().enumerate() {
		r.seek(SeekFrom::Start(data + off + *row as u64 * row_bytes as u64))?;
		r.read_exact(&mut weights[i * row_bytes..][..row_bytes])?;
	}
	let x: Vec<f32> = (0..cols).map(|k| xnum(k) as f32 / 8.0).collect();
	let mut expected = Vec::new();
	for row in 0..selected.len() {
		let mut sum = 0f64;
		for b in 0..cols / 256 {
			let values = decode(f, &weights[row * row_bytes + b * f.bytes()..][..f.bytes()]);
			for k in 0..256 {
				sum += values[k] as f64 * x[b * 256 + k] as f64;
			}
		}
		expected.push(sum as f32);
	}
	Ok((weights, x, expected, selected, format!("{path}:{name}"), data + off))
}
fn main() {
	unsafe {
		run();
	}
}
unsafe fn run() {
	unsafe {
		let args: Vec<_> = std::env::args().skip(1).collect();
		let f = match args[0].as_str() {
			"q5" => Format::Q5,
			"q3" => Format::Q3,
			_ => panic!("format"),
		};
		let mode = &args[1];
		assert_eq!(std::env::var("CUDA_DEVICE_ORDER").unwrap(), "PCI_BUS_ID");
		assert_eq!(std::env::var("CUDA_VISIBLE_DEVICES").unwrap(), "4");
		let expected_uuid = std::env::var("NV4_UUID").unwrap();
		let (ordinal, library) = select_ordinal(&expected_uuid);
		let mut device = Device::default();
		check(cuda_open(&mut device, ordinal));
		check(dlclose(library));
		let uuid = identity(device.ordinal);
		assert_eq!(uuid, expected_uuid);
		assert_eq!(device.sm, 52);
		println!(
			"format={} mode={mode} device=nv4 selected_ordinal={ordinal} driver_device={} sm={} uuid={uuid}",
			f.tag(),
			device.ordinal,
			device.sm
		);
		let mut out = vec![0xa5u8; 65536];
		let name = CString::new(format!("{}_test", f.tag())).unwrap();
		let len = match f {
			Format::Q5 => ptx_emit_matvec_q5_k(out.as_mut_ptr(), device.sm, name.as_ptr().cast()),
			Format::Q3 => ptx_emit_matvec_q3_k(out.as_mut_ptr(), device.sm, name.as_ptr().cast()),
		};
		assert!(len < out.len());
		assert_eq!(out[len], 0);
		assert!(out[len + 1..].iter().all(|b| *b == 0xa5));
		let mut text = String::from_utf8(out[..len].to_vec()).unwrap();
		let mutation = match (f, mode.as_str()) {
			(Format::Q5, "negative-high") => Some(("shr.u32 %r21, %r21, %r12;", "shr.u32 %r21, %r21, 0;")),
			(Format::Q5, "negative-low") => Some(("shr.u32 %r19, %r19, %r20;", "shr.u32 %r19, %r19, 0;")),
			(Format::Q5, "negative-scale") => Some(("shr.u32 %r16, %r16, 6;", "shr.u32 %r16, %r16, 0;")),
			(Format::Q3, "negative-high") => Some(("shr.u32 %r17, %r17, %r12;", "shr.u32 %r17, %r17, 0;")),
			(Format::Q3, "negative-low") => Some(("shr.u32 %r15, %r15, %r16;", "shr.u32 %r15, %r15, 0;")),
			(Format::Q3, "negative-scale") => Some(("shr.u32 %r25, %r25, %r26;", "shr.u32 %r25, %r25, 0;")),
			(_, "positive" | "real") => None,
			_ => panic!("mode"),
		};
		if let Some((from, to)) = mutation {
			assert_eq!(text.matches(from).count(), 1);
			text = text.replace(from, to);
		}
		fs::write(format!("{}-{mode}.ptx", f.tag()), &text).unwrap();
		let mut ptx = text.into_bytes();
		ptx.push(0);
		let mut program = [0usize; 2];
		check(cuda_compile(&mut program, ptx.as_ptr(), name.as_ptr().cast()));
		fs::create_dir_all("fixtures").unwrap();
		let mut bad_total = 0;
		if mode == "real" {
			let (weights, x, expected, selected, source, offset) = real_rows(f).unwrap();
			let cols = x.len() as u32;
			let (y, guard) = gpu(program[1], selected.len() as u32, cols, &weights, &x);
			let mut worst = 0f64;
			for i in 0..selected.len() {
				let abs = (y[i] as f64 - expected[i] as f64).abs();
				let relative = abs / (expected[i] as f64).abs().max(1e-12);
				worst = worst.max(relative);
				let bad = !y[i].is_finite() || relative > 1e-6;
				bad_total += usize::from(bad);
				println!(
					"format={} real_row={} cols={} actual={:.9e} reference={:.9e} relative_error={:.9e} mismatch={}",
					f.tag(),
					selected[i],
					cols,
					y[i],
					expected[i],
					relative,
					usize::from(bad)
				);
			}
			bad_total += guard;
			println!(
				"format={} source={} tensor_file_offset={} selected_rows={selected:?} packed_fnv64={:016x} max_relative_error={:.9e} guard_mismatches={guard}",
				f.tag(),
				source,
				offset,
				fnv(&weights),
				worst
			);
			fs::write(format!("fixtures/{}-real.weights.bin", f.tag()), weights).unwrap();
			fs::write(format!("fixtures/{}-real.x.bin", f.tag()), f32_bytes(&x)).unwrap();
			fs::write(format!("fixtures/{}-real.reference.bin", f.tag()), f32_bytes(&expected)).unwrap();
			fs::write(format!("fixtures/{}-real.y.bin", f.tag()), f32_bytes(&y)).unwrap();
		} else {
			for (rows, cols) in [(0u32, 256u32), (1, 0), (1, 1), (3, 255), (7, 256), (9, 257), (17, 511), (33, 768), (129, 4096), (1024, 4096)] {
				let blocks = (cols as usize).div_ceil(256);
				let weights = packed(f, rows as usize + 64, blocks);
				let x: Vec<f32> = (0..cols as usize).map(|k| xnum(k) as f32 / 8.0).collect();
				let expected: Vec<f32> = (0..rows as usize).map(|r| reference(f, r, cols as usize)).collect();
				let (y, guard) = gpu(program[1], rows, cols, &weights, &x);
				let bad = y.iter().zip(&expected).filter(|(a, b)| a.to_bits() != b.to_bits()).count();
				bad_total += bad + guard;
				println!(
					"format={} mode={mode} rows={rows} cols={cols} mismatches={bad} guard_mismatches={guard} packed_fnv64={:016x} ptx_bytes={len}",
					f.tag(),
					fnv(&weights)
				);
				if mode == "positive" {
					let stem = format!("fixtures/{}-{rows}x{cols}", f.tag());
					fs::write(format!("{stem}.weights.bin"), weights).unwrap();
					fs::write(format!("{stem}.x.bin"), f32_bytes(&x)).unwrap();
					fs::write(format!("{stem}.reference.bin"), f32_bytes(&expected)).unwrap();
					fs::write(format!("{stem}.y.bin"), f32_bytes(&y)).unwrap();
				}
			}
		}
		check(cuda_unload(program[0]));
		check(cuda_close(device.context));
		println!("format={} mode={mode} total_mismatches={bad_total}", f.tag());
		std::process::exit(i32::from(bad_total != 0));
	}
}
