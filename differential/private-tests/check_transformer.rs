mod cuda_identity;
use std::ffi::c_void;

unsafe extern "C" {
	fn cuda_open(state: *mut u64, ordinal: i32) -> i32;
	fn cuda_compile(out: *mut [usize; 2], ptx: *const u8, name: *const u8) -> i32;
	fn cuda_alloc(out: *mut u64, bytes: usize) -> i32;
	fn cuda_upload(dst: u64, src: *const c_void, bytes: usize) -> i32;
	fn cuda_download(dst: *mut c_void, src: u64, bytes: usize) -> i32;
	fn cuda_launch(kernel: usize, blocks: u32, threads: u32, args: *mut *mut c_void) -> i32;
	fn cuda_sync() -> i32;
	fn cuda_free(buffer: u64) -> i32;
	fn cuda_unload(module: usize) -> i32;
	fn cuda_close(context: usize) -> i32;
	fn ptx_emit_transformer(out: *mut u8, sm: u32) -> usize;
	fn rope_table(cosine: *mut f32, sine: *mut f32, dims: u32, pos: u32, base: f64);
}

fn ck(status: i32) {
	assert_eq!(status, 0, "CUDA status");
}

fn buffer(values: &[f32]) -> u64 {
	let mut pointer = 0;
	unsafe {
		ck(cuda_alloc(&mut pointer, values.len() * 4));
		ck(cuda_upload(pointer, values.as_ptr().cast(), values.len() * 4));
	}
	pointer
}

fn arg<T>(value: &mut T) -> *mut c_void {
	(value as *mut T).cast()
}

fn verify(name: &str, pointer: u64, expected: &[f64]) -> usize {
	let mut actual = vec![0f32; expected.len() + 64];
	unsafe {
		ck(cuda_download(actual.as_mut_ptr().cast(), pointer, actual.len() * 4));
	}
	let mut max_error = 0f64;
	let mut bad = 0;
	for (&x, &y) in actual.iter().zip(expected) {
		let error = (x as f64 - y).abs() / (1.0 + y.abs());
		max_error = max_error.max(error);
		bad += usize::from(!x.is_finite() || error > 1e-6);
	}
	let guard_bad = actual[expected.len()..].iter().filter(|v| v.to_bits() != 0x7fc00001).count();
	println!("kernel={name} n={} mismatches={bad} guard_mismatches={guard_bad} max_scaled_error={max_error:.9e}", expected.len());
	bad + guard_bad
}

fn main() {
	unsafe {
		assert_eq!(std::env::var("CUDA_VISIBLE_DEVICES").unwrap(), "4");
		assert!(std::env::var("EXPECTED_GPU_UUID").is_ok());
		let mut state = [0u64; 2];
		ck(cuda_open(state.as_mut_ptr(), 0));
		cuda_identity::report();
		let sm = (state[1] >> 32) as u32;
		let mut ptx = vec![0u8; 65536];
		let len = ptx_emit_transformer(ptx.as_mut_ptr(), sm);
		assert!(len < ptx.len());
		for (flag, before, after) in [
			("--negative-rmsnorm", "sqrt.rn.f64 %fd1,%fd1;", "mov.f64 %fd1,0d3ff0000000000000;"),
			("--negative-silu", "add.f32 %f3,%f3,0f3f800000;", "add.f32 %f3,%f3,0f40000000;"),
			("--negative-rope", "neg.f32 %f12,%f12;", "mov.f32 %f12,%f12;"),
		] {
			if std::env::args().any(|s| s == flag) {
				let original = std::ffi::CStr::from_ptr(ptx.as_ptr().cast()).to_str().unwrap();
				let broken = original.replace(before, after);
				assert_ne!(original, broken);
				ptx = broken.into_bytes();
				ptx.push(0);
			}
		}
		let mut bad = 0;
		for name in ["recipe_rmsnorm", "recipe_silu_mul", "recipe_rope"] {
			let mut symbol = name.as_bytes().to_vec();
			symbol.push(0);
			let mut module = [0; 2];
			ck(cuda_compile(&mut module, ptx.as_ptr(), symbol.as_ptr()));
			if name == "recipe_rope" {
				for (mut dim, mut rd, pos) in [(128u32, 128u32, 0u32), (128, 128, 63), (128, 64, 8191)] {
					let mut n = dim * 12;
					let base = 1_000_000f32;
					let x: Vec<f32> = (0..n).map(|i| (i as i32 % 23 - 11) as f32 / 8.0).collect();
					let mut expected = Vec::new();
					for i in 0..n as usize {
						let local = i % dim as usize;
						if local >= rd as usize {
							expected.push(x[i] as f64);
							continue;
						}
						let half = rd as usize / 2;
						let j = local % half;
						let step = base.powf(-2.0 / rd as f32);
						let mut angle = pos as f32;
						for _ in 0..j {
							angle *= step;
						}
						let a = x[i - local + j];
						let b = x[i - local + j + half];
						expected.push(
							(if local < half {
								a.mul_add(angle.cos(), -(b * angle.sin()))
							} else {
								a.mul_add(angle.sin(), b * angle.cos())
							}) as f64,
						);
					}
					let mut dx = buffer(&x);
					let mut cosine = vec![0f32; rd as usize / 2];
					let mut sine = vec![0f32; rd as usize / 2];
					rope_table(cosine.as_mut_ptr(), sine.as_mut_ptr(), rd, pos, base as f64);
					let mut dc = buffer(&cosine);
					let mut ds = buffer(&sine);
					let mut dy = buffer(&vec![f32::from_bits(0x7fc00001); n as usize + 64]);
					let mut args = [arg(&mut dx), arg(&mut dc), arg(&mut ds), arg(&mut dy), arg(&mut n), arg(&mut dim), arg(&mut rd)];
					ck(cuda_launch(module[1], n.div_ceil(256), 256, args.as_mut_ptr()));
					ck(cuda_sync());
					bad += verify(&format!("{name}:dim={dim}:rope={rd}:pos={pos}"), dy, &expected);
					ck(cuda_free(dx));
					ck(cuda_free(dc));
					ck(cuda_free(ds));
					ck(cuda_free(dy));
				}
			} else {
				for mut n in [1u32, 31, 32, 33, 1536] {
					let mut eps = 1e-6f32;
					let x: Vec<f32> = (0..n).map(|i| (i as i32 % 41 - 20) as f32 / 2.0).collect();
					let w: Vec<f32> = (0..n).map(|i| (i as i32 % 17 - 8) as f32 / 8.0).collect();
					let scale = 1.0 / (x.iter().map(|v| (*v as f64).powi(2)).sum::<f64>() / n as f64 + eps as f64).sqrt();
					let expected: Vec<f64> = x
						.iter()
						.zip(&w)
						.map(|(&a, &b)| {
							if name == "recipe_rmsnorm" {
								a as f64 * scale * b as f64
							} else {
								a as f64 / (1.0 + (-a as f64).exp()) * b as f64
							}
						})
						.collect();
					let mut dx = buffer(&x);
					let mut dw = buffer(&w);
					let mut dy = buffer(&vec![f32::from_bits(0x7fc00001); n as usize + 64]);
					let mut args = [arg(&mut dx), arg(&mut dw), arg(&mut dy), arg(&mut n), arg(&mut eps)];
					let (groups, threads) = if name == "recipe_rmsnorm" { (1, 32) } else { (n.div_ceil(256), 256) };
					ck(cuda_launch(module[1], groups, threads, args.as_mut_ptr()));
					ck(cuda_sync());
					bad += verify(name, dy, &expected);
					ck(cuda_free(dx));
					ck(cuda_free(dw));
					ck(cuda_free(dy));
				}
			}
			ck(cuda_unload(module[0]));
		}
		ck(cuda_close(state[0] as usize));
		std::process::exit(i32::from(bad != 0));
	}
}
