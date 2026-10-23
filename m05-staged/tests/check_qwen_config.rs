use std::ffi::{c_char, CString};

#[repr(C)]
struct Mapping { address: isize, length: usize }

unsafe extern "C" {
	fn file_map(path: *const c_char) -> Mapping;
	fn file_unmap(pointer: usize, length: usize) -> isize;
	fn qwen_config(base: *const u8, length: usize, output: *mut u32) -> isize;
}

fn main() {
	let path = CString::new(std::env::args().nth(1).expect("GGUF path required")).unwrap();
	unsafe {
		let map = file_map(path.as_ptr()); assert!(map.address > 0);
		let mut config = [0u32; 12];
		assert_eq!(qwen_config(map.address as *const u8, map.length, config.as_mut_ptr()), 0);
		println!("qwen2 layers={} width={} feed_forward={} heads={} kv_heads={} context={} rms_epsilon={} rope_base={} head_dim={} rope_dim={} vocabulary={}", config[0], config[1], config[2], config[3], config[4], config[5], f32::from_bits(config[6]), f32::from_bits(config[7]), config[8], config[9], config[10]);
		assert_eq!(qwen_config(map.address as *const u8, 24, config.as_mut_ptr()), -22);
		assert_eq!(file_unmap(map.address as usize, map.length), 0);
		let key = b"general.architecture";
		let mut wrong = Vec::from(*b"GGUF");
		wrong.extend(3u32.to_le_bytes()); wrong.extend(0u64.to_le_bytes()); wrong.extend(1u64.to_le_bytes());
		wrong.extend((key.len() as u64).to_le_bytes()); wrong.extend(key); wrong.extend(8u32.to_le_bytes()); wrong.extend(5u64.to_le_bytes()); wrong.extend(b"llama");
		assert_eq!(qwen_config(wrong.as_ptr(), wrong.len(), config.as_mut_ptr()), -95);
		println!("truncated_metadata=-22 unsupported_architecture=-95");
	}
}
