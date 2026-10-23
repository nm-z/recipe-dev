use std::ffi::{c_char, CString};
mod cuda_identity;

unsafe extern "C" {
	fn qwen_open(path: *const c_char, device: i32, capacity: u32, output: *mut usize) -> isize;
	fn qwen_close(model: usize) -> i32;
	fn qwen_embedding_row(tensor: *const u8, token: u32, output: *mut f32) -> isize;
	fn cuda_download(output: *mut u8, input: u64, bytes: usize) -> i32;
}

unsafe fn field32(model: usize, offset: usize) -> u32 {
	unsafe { std::ptr::read((model + offset) as *const u32) }
}

fn main() {
	let mut arguments = std::env::args().skip(1);
	let path = CString::new(arguments.next().expect("GGUF path required")).unwrap();
	let options: Vec<_> = arguments.collect();
	let invalid_only = options.iter().any(|s| s == "--invalid-only");
	let expect_budget_rejection = options.iter().any(|s| s == "--expect-budget-rejection");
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
		if expect_budget_rejection {
			cuda_identity::report();
			println!("model_open={status} output_context={model} expected_budget_rejection=2");
			assert_eq!(status, 2);
			assert_eq!(model, 0);
			return;
		}
		assert_eq!(status, 0, "qwen_open status");
		assert_ne!(model, 0);
		cuda_identity::report();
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
		let tensors = [model + 160, model + 240].into_iter()
			.chain((0..layers as usize * 12).map(|i| blocks + i * 80));
		let mut readbacks = 0;
		let mut byte_mismatches = 0;
		for tensor in tensors {
			let name_ptr = std::ptr::read(tensor as *const *const u8);
			let name_len = std::ptr::read((tensor + 8) as *const usize);
			let name = String::from_utf8_lossy(std::slice::from_raw_parts(name_ptr, name_len));
			let cpu = std::ptr::read((tensor + 48) as *const usize);
			let bytes = std::ptr::read((tensor + 56) as *const usize);
			let gpu = std::ptr::read((tensor + 64) as *const u64);
			let length = bytes.min(64);
			for offset in [0, bytes - length] {
				let mut output = vec![0u8; length];
				assert_eq!(cuda_download(output.as_mut_ptr(), gpu + offset as u64, length), 0);
				let source = std::slice::from_raw_parts((cpu + offset) as *const u8, length);
				let different = output.iter().zip(source).filter(|(a,b)| a != b).count();
				byte_mismatches += different;
				if different != 0 {
					println!("tensor={name} offset={offset} gpu={gpu:x} mismatched_bytes={different}");
				}
				readbacks += 1;
			}
			if field32(tensor, 28) == 0 {
				assert!(std::slice::from_raw_parts(cpu as *const f32, bytes / 4).iter().all(|x| x.is_finite()));
			}
		}
		println!("tensor_head_tail_readbacks={readbacks} byte_mismatches={byte_mismatches} f32_weights_finite=1");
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
		assert_eq!(byte_mismatches, 0);
	}
}
