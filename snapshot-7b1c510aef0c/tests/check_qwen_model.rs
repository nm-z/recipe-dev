use std::ffi::{c_char, CString};

unsafe extern "C" {
	fn qwen_open(path: *const c_char, device: i32, capacity: u32, output: *mut usize) -> isize;
	fn qwen_close(model: usize) -> i32;
	fn qwen_embedding_row(tensor: *const u8, token: u32, output: *mut f32) -> isize;
}

unsafe fn field32(model: usize, offset: usize) -> u32 {
	unsafe { std::ptr::read((model + offset) as *const u32) }
}

fn main() {
	let mut arguments = std::env::args().skip(1);
	let path = CString::new(arguments.next().expect("GGUF path required")).unwrap();
	let invalid_only = arguments.any(|s| s == "--invalid-only");
	unsafe {
		let mut model = 1usize;
		let missing = c"/nonexistent/recipe-model.gguf";
		assert_eq!(qwen_open(missing.as_ptr(), 0, 64, &mut model), -2);
		assert_eq!(model, 0);
		assert_eq!(qwen_open(path.as_ptr(), 0, 0, &mut model), -22);
		assert_eq!(model, 0);
		assert_eq!(qwen_close(0), 0);
		println!("missing_model=-2 zero_capacity=-22 failed_output=0 close_null=0");
		if invalid_only { return; }
		let begin = std::time::Instant::now();
		let status = qwen_open(path.as_ptr(), 0, 64, &mut model);
		assert_eq!(status, 0, "qwen_open status");
		assert_ne!(model, 0);
		let width = field32(model, 36) as usize;
		let vocabulary = field32(model, 72);
		let layers = field32(model, 32);
		let blocks = std::ptr::read((model + 320) as *const usize);
		let mut tensor_bytes = std::ptr::read((model + 160 + 56) as *const u64) + std::ptr::read((model + 240 + 56) as *const u64);
		for slot in 0..layers as usize * 12 {
			assert_ne!(std::ptr::read((blocks + slot * 80 + 64) as *const u64), 0);
			tensor_bytes += std::ptr::read((blocks + slot * 80 + 56) as *const u64);
		}
		println!("model_open=0 layers={layers} width={width} vocabulary={vocabulary} tensors_uploaded={} weight_bytes={tensor_bytes} load_seconds={:.6}", layers * 12 + 2, begin.elapsed().as_secs_f64());
		let tensor = (model + 80) as *const u8;
		for token in [0, 1, vocabulary - 1] {
			let mut output = vec![f32::from_bits(0x7fc00001); width + 16];
			assert_eq!(qwen_embedding_row(tensor, token, output.as_mut_ptr()), 0);
			assert!(output[..width].iter().all(|v| v.is_finite()));
			assert!(output[width..].iter().all(|v| v.to_bits() == 0x7fc00001));
			let sum = output[..width].iter().map(|&v| v as f64).sum::<f64>();
			println!("embedding token={token} finite={width} guard_mismatches=0 sum={sum:.9e}");
		}
		let mut output = vec![0f32; width];
		assert_eq!(qwen_embedding_row(tensor, vocabulary, output.as_mut_ptr()), -34);
		let closed = qwen_close(model); assert_eq!(closed, 0);
		println!("out_of_vocabulary=-34 model_close=0");
	}
}
