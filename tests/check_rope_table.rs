unsafe extern "C" {
	fn rope_table(c: *mut f32, s: *mut f32, d: u32, p: u32, b: f64);
}
fn main() {
	let mut bad = 0;
	let mut cases = 0;
	let mut values = 0;
	for dims in [6u32, 8, 16, 18, 30, 64, 128] {
		for pos in [0u32, 1, 7, 33, 8191, 32767, u32::MAX] {
			for base in [10000f64, 1000000f64] {
				let n = (dims / 2) as usize;
				let mut c = vec![0f32; n];
				let mut s = c.clone();
				unsafe {
					rope_table(c.as_mut_ptr(), s.as_mut_ptr(), dims, pos, base);
				}
				let scale = (base as f32).powf(-2.0 / dims as f32);
				let mut angle = pos as f32;
				let mut count = 0;
				for i in 0..n {
					count += usize::from(c[i].to_bits() != angle.cos().to_bits());
					count += usize::from(s[i].to_bits() != angle.sin().to_bits());
					angle *= scale;
				}
				bad += count;
				cases += 1;
				values += 2 * n;
				println!("dims={dims} pos={pos} base={base} bit_mismatches={count}");
			}
		}
	}
	println!("cases={cases} values={values} CPU_Glibc_chain_bit_mismatches={bad} GPU_calls=0");
	std::process::exit(i32::from(bad != 0));
}
