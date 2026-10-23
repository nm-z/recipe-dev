#[path = "../engine/matvec.rs"]
mod matvec;
#[path = "../tools/flashnext_oracle.rs"]
#[allow(dead_code)]
mod oracle;
use std::fs::File;
use std::os::unix::fs::FileExt;
fn main() -> Result<(), Box<dyn std::error::Error>> {
    let a: Vec<_> = std::env::args().collect();
    if a.len() != 3 { return Err("usage: check-resident-matvec SOCKET CUBIN".into()); }
    let engine = matvec::Matvec::open(&a[1], &std::fs::read(&a[2])?)?;
    let tables = oracle::tables();
    let mut rows_checked = 0; let mut max_error = 0.0f64;
    for e in &engine.manifest.entries {
        let t = &e.tensor; if t.host() { continue; }
        let file = File::open(&t.path)?; let width = t.dims[0] as usize;
        if t.ty == 0 && t.outer()? == 1 {
            let values = engine.read_f32(&t.name)?;
            let mut bytes = vec![0u8; t.bytes()? as usize]; file.read_exact_at(&mut bytes, t.offset)?;
            assert!(values.iter().zip(bytes.chunks_exact(4)).all(|(&value, raw)| value.to_bits() == u32::from_le_bytes(raw.try_into().unwrap())), "F32 readback {}", t.name);
        }
        let input: Vec<f32> = (0..width).map(|i| ((i * 37 % 257) as f32 - 128.0) / 128.0).collect();
        let mut experts = vec![0, t.outer()? as usize - 1]; experts.sort_unstable(); experts.dedup();
        for expert in experts {
            let actual = engine.mv(&t.name, expert, &input)?;
            let mut rows: Vec<_> = e.slices.iter().filter(|s| s.rows > 0).flat_map(|s| [s.first, s.first + s.rows - 1]).collect();
            rows.sort_unstable(); rows.dedup();
            for row in rows {
                let mut packed = vec![0u8; t.row_bytes()? as usize];
                let offset = t.offset + (expert as u64 * t.rows() + row) * packed.len() as u64;
                file.read_exact_at(&mut packed, offset)?;
                let mut expected = vec![0.0; width]; oracle::dequant_row(&tables, t.ty, &packed, width, &mut expected);
                let decoded = engine.row(&t.name, expert, row as usize)?;
                for (k, (&a, &b)) in decoded.iter().zip(&expected).enumerate() {
                    assert!(a.is_finite() && b.is_finite() && (a - b).abs() <= 1e-7 * b.abs().max(1.0), "dequant {} expert={expert} row={row} k={k}: gpu={a} cpu={b}", t.name);
                }
                let reference: f64 = expected.iter().zip(&input).map(|(&w, &x)| w as f64 * x as f64).sum();
                let absolute_sum: f64 = expected.iter().zip(&input).map(|(&w, &x)| (w as f64 * x as f64).abs()).sum();
                let error = (actual[row as usize] as f64 - reference).abs();
                assert!(actual[row as usize].is_finite() && error <= 2e-6 * absolute_sum.max(1.0), "matvec {} expert={expert} row={row}: gpu={} f64={reference} error={error}", t.name, actual[row as usize]);
                max_error = max_error.max(error); rows_checked += 1;
            }
        }
        println!("checked {} type={}", t.name, t.ty);
    }
    println!("PASS tensors={} sampled_rows={rows_checked} max_matvec_absolute_error={max_error:.9}", engine.manifest.entries.iter().filter(|e| !e.tensor.host()).count());
    Ok(())
}
