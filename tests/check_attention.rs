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
	fn ptx_emit_attention(out: *mut u8, sm: u32) -> usize;
}

fn ck(code: i32) {
	assert_eq!(code, 0, "CUDA status");
}
fn arg<T>(v: &mut T) -> *mut c_void {
	(v as *mut T).cast()
}
fn buffer(data: &[f32]) -> u64 {
	let mut pointer = 0;
	unsafe {
		ck(cuda_alloc(&mut pointer, data.len() * 4));
		ck(cuda_upload(pointer, data.as_ptr().cast(), data.len() * 4));
	}
	pointer
}

fn main() {
	unsafe {
		assert_eq!(std::env::var("CUDA_VISIBLE_DEVICES").unwrap(), "4");
		assert!(std::env::var("EXPECTED_GPU_UUID").is_ok());
		let mut state = [0u64; 2];
		ck(cuda_open(state.as_mut_ptr(), 0));
		cuda_identity::report();
		let mut ptx = vec![0u8; 65536];
		let len = ptx_emit_attention(ptx.as_mut_ptr(), (state[1] >> 32) as u32);
		assert!(len < ptx.len());
		if std::env::args().any(|a| a == "--negative-gqa") {
			let original = std::ffi::CStr::from_ptr(ptx.as_ptr().cast()).to_str().unwrap();
			let broken = original.replace("div.u32 %r6,%r5,%r6;", "mov.u32 %r6,0;");
			assert_ne!(original, broken);
			ptx = broken.into_bytes();
			ptx.push(0);
		}
		let mut modules = [[0usize; 2]; 3];
		for (module, name) in modules
			.iter_mut()
			.zip([b"recipe_attention_scores\0".as_slice(), b"recipe_attention_softmax\0", b"recipe_attention_values\0"])
		{
			ck(cuda_compile(module, ptx.as_ptr(), name.as_ptr()));
		}
		let mut total_bad = 0;
		for (mut heads, mut kv, mut dim, mut tokens) in [(6u32, 2u32, 32u32, 1u32), (6, 2, 32, 7), (12, 2, 128, 33), (12, 12, 128, 65)] {
			let n = (heads * dim) as usize;
			let cache = (tokens * kv * dim) as usize;
			let q: Vec<f32> = (0..n).map(|i| ((i * 11 + i / 7) as i32 % 23 - 11) as f32 / 8.0).collect();
			let k: Vec<f32> = (0..cache).map(|i| ((i * 7 + i / 13) as i32 % 31 - 15) as f32 / 8.0).collect();
			let v: Vec<f32> = (0..cache).map(|i| ((i * 17 + i / 19) as i32 % 29 - 14) as f32 / 8.0).collect();
			let mut expected = vec![0f64; n];
			for h in 0..heads as usize {
				let kh = h / (heads / kv) as usize;
				let mut score = vec![0f64; tokens as usize];
				for t in 0..tokens as usize {
					for d in 0..dim as usize {
						score[t] += q[h * dim as usize + d] as f64 * k[(t * kv as usize + kh) * dim as usize + d] as f64;
					}
					score[t] /= (dim as f64).sqrt();
				}
				let max = score.iter().copied().fold(f64::NEG_INFINITY, f64::max);
				for s in &mut score {
					*s = (*s - max).exp();
				}
				let sum = score.iter().sum::<f64>();
				for d in 0..dim as usize {
					for t in 0..tokens as usize {
						expected[h * dim as usize + d] += score[t] / sum * v[(t * kv as usize + kh) * dim as usize + d] as f64;
					}
				}
			}
			let mut dq = buffer(&q);
			let mut dk = buffer(&k);
			let mut dv = buffer(&v);
			let score_count = (heads as usize) * (tokens as usize + 2);
			let mut key_tile = tokens;
			let mut ds = buffer(&vec![f32::from_bits(0x7fc00001); score_count + 64]);
			let mut dy = buffer(&vec![f32::from_bits(0x7fc00001); n + 64]);
			let mut score_args = [arg(&mut dq), arg(&mut dk), arg(&mut ds), arg(&mut heads), arg(&mut kv), arg(&mut dim), arg(&mut tokens)];
			ck(cuda_launch(modules[0][1], heads, 32, score_args.as_mut_ptr()));
			let mut softmax_args = [arg(&mut ds), arg(&mut tokens), arg(&mut key_tile)];
			ck(cuda_launch(modules[1][1], heads, 32, softmax_args.as_mut_ptr()));
			let mut value_args = [
				arg(&mut ds),
				arg(&mut dv),
				arg(&mut dy),
				arg(&mut heads),
				arg(&mut kv),
				arg(&mut dim),
				arg(&mut tokens),
				arg(&mut key_tile),
			];
			ck(cuda_launch(modules[2][1], (n as u32).div_ceil(256), 256, value_args.as_mut_ptr()));
			ck(cuda_sync());
			let mut actual = vec![0f32; n + 64];
			ck(cuda_download(actual.as_mut_ptr().cast(), dy, actual.len() * 4));
			let mut score = vec![0f32; score_count + 64];
			ck(cuda_download(score.as_mut_ptr().cast(), ds, score.len() * 4));
			let mut max_error = 0f64;
			let mut bad = 0;
			for (&a, &b) in actual.iter().zip(&expected) {
				let error = (a as f64 - b).abs() / (1.0 + b.abs());
				max_error = max_error.max(error);
				bad += usize::from(!a.is_finite() || error > 1e-6);
			}
			let guard_bad = actual[n..].iter().chain(&score[score_count..]).filter(|v| v.to_bits() != 0x7fc00001).count();
			total_bad += bad + guard_bad;
			println!("attention heads={heads} kv_heads={kv} dim={dim} tokens={tokens} mismatches={bad} guard_mismatches={guard_bad} max_scaled_error={max_error:.9e}");
			for pointer in [dq, dk, dv, ds, dy] {
				ck(cuda_free(pointer));
			}
		}
		for module in modules {
			ck(cuda_unload(module[0]));
		}
		ck(cuda_close(state[0] as usize));
		std::process::exit(i32::from(total_bad != 0));
	}
}
