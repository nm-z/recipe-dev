use std::ffi::{CStr, CString};
use std::fs::{File, OpenOptions};
use std::io::{Read, Seek, SeekFrom};
use std::os::fd::AsRawFd;

#[repr(C)]
struct Mapping { address: isize, length: usize }

unsafe extern "C" {
	fn file_map(path: *const std::ffi::c_char) -> Mapping;
	fn file_unmap(pointer: usize, length: usize) -> isize;
	fn heap_alloc(bytes: usize) -> isize;
	fn heap_free(pointer: usize) -> isize;
	fn heap_reset() -> isize;
	fn fmt_u64(value: u64) -> isize;
	fn fmt_i64(value: i64) -> isize;
	fn fmt_hex(value: u64) -> isize;
	fn fmt_f32(value: f32) -> isize;
	fn fmt_f64(value: f64) -> isize;
	fn args_init(stack: *const usize) -> isize;
	fn args_get(index: usize) -> usize;
	fn args_env(name: *const std::ffi::c_char) -> usize;
	fn args_equal(a: *const std::ffi::c_char, b: *const std::ffi::c_char) -> i32;
}

unsafe fn descriptor_call(number: usize, a: usize, b: usize) -> isize {
	let result: isize;
	unsafe { std::arch::asm!("syscall", inlateout("rax") number => result, in("rdi") a, in("rsi") b, lateout("rcx") _, lateout("r11") _, options(nostack)); }
	result
}

fn capture(file: &mut File, operation: impl FnOnce() -> isize) -> String {
	file.set_len(0).unwrap();
	file.seek(SeekFrom::Start(0)).unwrap();
	let saved = unsafe { descriptor_call(32, 2, 0) };
	assert!(saved >= 0);
	assert_eq!(unsafe { descriptor_call(33, file.as_raw_fd() as usize, 2) }, 2);
	let count = operation();
	assert_eq!(unsafe { descriptor_call(33, saved as usize, 2) }, 2);
	assert_eq!(unsafe { descriptor_call(3, saved as usize, 0) }, 0);
	file.seek(SeekFrom::Start(0)).unwrap();
	let mut text = String::new();
	file.read_to_string(&mut text).unwrap();
	assert_eq!(count, text.len() as isize);
	text
}

fn main() {
	let root = "/home/nate/codex/asm-port/recipe-exch";
	let mut output = OpenOptions::new().create(true).truncate(true).read(true).write(true).open(format!("{root}/format-capture.txt")).unwrap();
	for value in [0, 1, 10, u64::MAX] {
		assert_eq!(capture(&mut output, || unsafe { fmt_u64(value) }), value.to_string());
	}
	for value in [0, 1, -1, i64::MIN, i64::MAX] {
		assert_eq!(capture(&mut output, || unsafe { fmt_i64(value) }), value.to_string());
	}
	for value in [0, 1, 0x123456789abcdef0, u64::MAX] {
		assert_eq!(capture(&mut output, || unsafe { fmt_hex(value) }), format!("0x{value:016x}"));
	}
	let doubles = [0.0, -0.0, 1.0, -1.0, 1.5, 0.1, f64::MIN_POSITIVE, f64::from_bits(1), f64::MAX, f64::INFINITY, f64::NEG_INFINITY, f64::NAN];
	for value in doubles {
		let text = capture(&mut output, || unsafe { fmt_f64(value) });
		let decoded: f64 = text.parse().unwrap();
		if value.is_nan() { assert!(decoded.is_nan()); } else { assert_eq!(decoded.to_bits(), value.to_bits(), "{value:?}: {text}"); }
	}
	let singles = [0.0, -0.0, 1.0, -1.0, 1.5, 0.1, f32::MIN_POSITIVE, f32::from_bits(1), f32::MAX, f32::INFINITY, f32::NEG_INFINITY, f32::NAN];
	for value in singles {
		let text = capture(&mut output, || unsafe { fmt_f32(value) });
		let decoded: f32 = text.parse().unwrap();
		if value.is_nan() { assert!(decoded.is_nan()); } else { assert_eq!(decoded.to_bits(), value.to_bits(), "{value:?}: {text}"); }
	}
	let mut seed = 0x324ac74e149fa126u64;
	for _ in 0..256 {
		seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17;
		let value = f64::from_bits(seed);
		let text = capture(&mut output, || unsafe { fmt_f64(value) });
		let decoded: f64 = text.parse().unwrap();
		if value.is_nan() { assert!(decoded.is_nan()); } else { assert_eq!(decoded.to_bits(), value.to_bits(), "{value:?}: {text}"); }
		let value = f32::from_bits(seed as u32);
		let text = capture(&mut output, || unsafe { fmt_f32(value) });
		let decoded: f32 = text.parse().unwrap();
		if value.is_nan() { assert!(decoded.is_nan()); } else { assert_eq!(decoded.to_bits(), value.to_bits(), "{value:?}: {text}"); }
	}
	println!("formats: integer boundaries, IEEE special values, and 512 seeded float round trips passed");
	unsafe {
		assert_eq!(heap_reset(), 0);
		assert_eq!(heap_alloc(usize::MAX), -12);
		let first = heap_alloc(32); let second = heap_alloc(4096); let zero = heap_alloc(0);
		assert!(first > 0 && second > 0 && zero > 0);
		assert_eq!(first as usize % 16, 0); assert_eq!(second as usize % 16, 0); assert_eq!(zero as usize % 16, 0);
		std::ptr::write_bytes(first as *mut u8, 0x21, 32);
		std::ptr::write_bytes(second as *mut u8, 0x42, 4096);
		assert_eq!(heap_free(first as usize), 0);
		assert_eq!(heap_alloc(16), first);
		assert_eq!(*(second as *const u8), 0x42);
		let large = heap_alloc(100000); assert!(large > 0); assert_eq!(large as usize % 16, 0);
		std::ptr::write_bytes(large as *mut u8, 0x63, 100000);
		assert_eq!(*((large as usize + 99999) as *const u8), 0x63);
		assert_eq!(heap_free(0), 0); assert_eq!(heap_reset(), 0);
		assert!(heap_alloc(64) > 0); assert_eq!(heap_reset(), 0);
	}
	println!("heap: alignment, free-list reuse, large mappings, reset, and overflow passed");
	let path = CString::new("/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf").unwrap();
	unsafe {
		let mapped = file_map(path.as_ptr());
		assert!(mapped.address > 0); assert_eq!(mapped.length as u64, std::fs::metadata(path.to_str().unwrap()).unwrap().len());
		assert_eq!(std::ptr::read_unaligned(mapped.address as *const u32), 0x46554747);
		assert_eq!(file_unmap(mapped.address as usize, mapped.length), 0);
		let absent = CString::new(format!("{root}/nonexistent-m01-input")).unwrap();
		let mapped = file_map(absent.as_ptr()); assert_eq!(mapped.address, -2); assert_eq!(mapped.length, 0);
		File::create(format!("{root}/empty-input")).unwrap();
		let empty = CString::new(format!("{root}/empty-input")).unwrap();
		let mapped = file_map(empty.as_ptr()); assert_eq!(mapped.address, 0); assert_eq!(mapped.length, 0);
		assert_eq!(file_unmap(0, 0), 0);
	}
	println!("mapping: Qwen GGUF size and magic, unmap, ENOENT, and empty file passed");
	let argv0 = CString::new("recipe").unwrap(); let argv1 = CString::new("--version").unwrap();
	let env = CString::new("M01_CHECK=matched").unwrap(); let key = CString::new("M01_CHECK").unwrap(); let missing = CString::new("M01").unwrap();
	let stack = [2usize, argv0.as_ptr() as usize, argv1.as_ptr() as usize, 0, env.as_ptr() as usize, 0];
	unsafe {
		assert_eq!(args_init(stack.as_ptr()), 0); assert_eq!(args_get(0), argv0.as_ptr() as usize); assert_eq!(args_get(1), argv1.as_ptr() as usize);
		assert_eq!(args_get(2), 0); assert_eq!(args_get(usize::MAX), 0);
		let found = args_env(key.as_ptr()); assert_ne!(found, 0); assert_eq!(CStr::from_ptr(found as *const _).to_bytes(), b"matched");
		assert_eq!(args_env(missing.as_ptr()), 0); assert_eq!(args_equal(argv1.as_ptr(), argv1.as_ptr()), 1); assert_eq!(args_equal(argv0.as_ptr(), argv1.as_ptr()), 0);
	}
	println!("arguments: argv bounds, exact env lookup, and string equality passed");
}
