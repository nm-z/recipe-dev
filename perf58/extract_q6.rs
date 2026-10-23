use std::{ffi::{c_char, CString}, fs, path::Path};

#[repr(C)]
struct Mapping { pointer: usize, length: usize }

#[repr(C, align(64))]
struct Tensor { words: [u64; 8] }

unsafe extern "C" {
	fn file_map(path: *const c_char) -> Mapping;
	fn file_unmap(pointer: usize, length: usize) -> isize;
	fn gguf_tensor_lookup(map: usize, length: usize, name: *const c_char, descriptor: *mut Tensor) -> isize;
}

fn string(output: &mut Vec<u8>, value: &str) {
	output.extend_from_slice(&(value.len() as u64).to_le_bytes());
	output.extend_from_slice(value.as_bytes());
}

fn main() {
	let args: Vec<_> = std::env::args().collect();
	assert_eq!(args.len(), 3);
	let path = CString::new(args[1].as_bytes()).unwrap();
	let map = unsafe { file_map(path.as_ptr()) };
	assert!((map.pointer as isize) > 0 && map.length > 0);
	for (case, name, expected_cols, expected_rows) in [
		("output", "output.weight", 1536u32, 151936u32),
		("ffn-down", "blk.0.ffn_down.weight", 8960u32, 1536u32),
	] {
		let name_c = CString::new(name).unwrap();
		let mut descriptor = Tensor { words: [0; 8] };
		assert_eq!(unsafe { gguf_tensor_lookup(map.pointer, map.length, name_c.as_ptr(), &mut descriptor) }, 0);
		assert_eq!(descriptor.words[3] as u32, 2);
		assert_eq!((descriptor.words[3] >> 32) as u32, 14);
		assert_eq!(descriptor.words[4] as u32, 256);
		assert_eq!((descriptor.words[4] >> 32) as u32, 210);
		let dimensions = unsafe { std::slice::from_raw_parts(descriptor.words[2] as *const u64, 2) };
		assert_eq!(dimensions, [expected_cols as u64, expected_rows as u64]);
		let bytes = expected_cols as usize / 256 * expected_rows as usize * 210;
		assert_eq!(descriptor.words[7] as usize, bytes);
		let start = descriptor.words[6] as usize;
		assert!(start >= map.pointer && start + bytes <= map.pointer + map.length);
		let weights = unsafe { std::slice::from_raw_parts(start as *const u8, bytes) };
		let root = Path::new(&args[2]).join(case);
		fs::create_dir_all(&root).unwrap();
		fs::write(root.join("weights.bin"), weights).unwrap();
		let mut header = Vec::new();
		header.extend_from_slice(b"GGUF");
		header.extend_from_slice(&3u32.to_le_bytes());
		header.extend_from_slice(&1u64.to_le_bytes());
		header.extend_from_slice(&0u64.to_le_bytes());
		string(&mut header, "weights");
		header.extend_from_slice(&2u32.to_le_bytes());
		header.extend_from_slice(&(expected_cols as u64).to_le_bytes());
		header.extend_from_slice(&(expected_rows as u64).to_le_bytes());
		header.extend_from_slice(&14u32.to_le_bytes());
		header.extend_from_slice(&0u64.to_le_bytes());
		while header.len() % 32 != 0 { header.push(0); }
		let mut file = fs::File::create(root.join("weights.gguf")).unwrap();
		use std::io::Write;
		file.write_all(&header).unwrap();
		file.write_all(weights).unwrap();
		let input: Vec<f32> = (0..expected_cols).map(|k| ((k * 13 % 53) as i32 - 26) as f32 * 0.0311).collect();
		fs::write(root.join("input.bin"), input.iter().flat_map(|value| value.to_le_bytes()).collect::<Vec<_>>()).unwrap();
		fs::write(root.join("shape.txt"), format!("{expected_rows} {expected_cols}\n")).unwrap();
		let details = format!("tensor={name} type=14 rows={expected_rows} cols={expected_cols} bytes={bytes} file_offset={}\n", start - map.pointer);
		fs::write(root.join("source.txt"), &details).unwrap();
		print!("{details}");
	}
	assert_eq!(unsafe { file_unmap(map.pointer, map.length) }, 0);
}
