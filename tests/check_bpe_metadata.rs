use std::alloc::{alloc, dealloc, Layout};
use std::collections::HashMap;
use std::sync::{LazyLock, Mutex};

static LIVE: LazyLock<Mutex<HashMap<usize, Layout>>> = LazyLock::new(|| Mutex::new(HashMap::new()));
#[unsafe(no_mangle)]
unsafe extern "C" fn heap_alloc(bytes: usize) -> isize {
	let Some(size) = bytes.max(1).checked_add(15).map(|n| n & !15) else { return -12 };
	let Ok(layout) = Layout::from_size_align(size, 16) else { return -12 };
	let ptr = unsafe { alloc(layout) };
	if ptr.is_null() { return -12 }
	LIVE.lock().unwrap().insert(ptr as usize, layout);
	ptr as isize
}
#[unsafe(no_mangle)]
unsafe extern "C" fn heap_free(ptr: usize) -> isize {
	if ptr != 0 {
		let layout = LIVE.lock().unwrap().remove(&ptr).expect("unknown or duplicate free");
		unsafe { dealloc(ptr as *mut u8, layout) }
	}
	0
}
#[repr(C)]
struct Pair { ptr: isize, len: usize }
unsafe extern "C" {
	fn bpe_init(base: *const u8, len: usize) -> isize;
	fn bpe_encode(ctx: usize, text: *const u8, len: usize) -> Pair;
	fn bpe_destroy(ctx: usize) -> isize;
}
fn string(value: &[u8]) -> Vec<u8> {
	let mut out = (value.len() as u64).to_le_bytes().to_vec();
	out.extend(value);
	out
}
fn array(subtype: u32, items: &[Vec<u8>]) -> Vec<u8> {
	let mut out = subtype.to_le_bytes().to_vec();
	out.extend((items.len() as u64).to_le_bytes());
	for item in items { out.extend(item) }
	out
}
fn integer(ty: u32, value: u64) -> Vec<u8> {
	let width = match ty { 0 | 1 => 1, 2 | 3 => 2, 4 | 5 => 4, 10 | 11 => 8, _ => panic!("integer type {ty}") };
	value.to_le_bytes()[..width].to_vec()
}
type Entry = (&'static str, u32, Vec<u8>);
fn fixture(extra: Vec<Entry>) -> Vec<u8> {
	let mut cp = 256;
	let mut tokens = Vec::new();
	for byte in 0..=255u32 {
		let c = if (33..=126).contains(&byte) || (161..=172).contains(&byte) || byte >= 174 { byte } else { let c = cp; cp += 1; c };
		tokens.push(string(char::from_u32(c).unwrap().to_string().as_bytes()));
	}
	let types = (0..256).map(|_| 1i32.to_le_bytes().to_vec()).collect::<Vec<_>>();
	let mut metadata = vec![
		("tokenizer.ggml.tokens", 9, array(8, &tokens)),
		("tokenizer.ggml.merges", 9, array(8, &[])),
		("tokenizer.ggml.token_type", 9, array(5, &types)),
	];
	metadata.extend(extra);
	let mut out = 0x46554747u32.to_le_bytes().to_vec();
	out.extend(3u32.to_le_bytes());
	out.extend(0u64.to_le_bytes());
	out.extend((metadata.len() as u64).to_le_bytes());
	for (key, ty, payload) in metadata {
		out.extend(string(key.as_bytes()));
		out.extend(ty.to_le_bytes());
		out.extend(payload);
	}
	out
}
fn run(label: &str, entries: Vec<Entry>, expected: Option<&[u32]>) {
	let bytes = fixture(entries);
	let ctx = unsafe { bpe_init(bytes.as_ptr(), bytes.len()) };
	if let Some(expected) = expected {
		assert!(ctx > 0, "{label}: init={ctx}");
		let result = unsafe { bpe_encode(ctx as usize, b"A".as_ptr(), 1) };
		assert!(result.ptr > 0, "{label}: encode={}", result.ptr);
		let ids = unsafe { std::slice::from_raw_parts(result.ptr as *const u32, result.len) };
		assert_eq!(ids, expected, "{label}");
		unsafe { heap_free(result.ptr as usize); bpe_destroy(ctx as usize); }
		println!("case={label} init=0 ids={expected:?} retained_allocations=0");
	} else {
		assert_eq!(ctx, -22, "{label}");
		println!("case={label} init=-22 retained_allocations=0");
	}
	assert!(LIVE.lock().unwrap().is_empty(), "{label}: retained allocation");
}
fn main() {
	let mut negative = 0;
	let mut positive = 0;
	run("absent_flags_and_ids", vec![], Some(&[65])); positive += 1;
	for (name, flag, id) in [
		("bos", "tokenizer.ggml.add_bos_token", "tokenizer.ggml.bos_token_id"),
		("eos", "tokenizer.ggml.add_eos_token", "tokenizer.ggml.eos_token_id"),
	] {
		run(&format!("{name}_enabled_missing"), vec![(flag, 7, vec![1])], None); negative += 1;
		run(&format!("{name}_disabled_missing"), vec![(flag, 7, vec![0])], Some(&[65])); positive += 1;
		for ty in [0, 1, 2, 3, 4, 5, 10, 11] {
			let expected = if name == "bos" { [7, 65] } else { [65, 7] };
			run(&format!("{name}_integer_type_{ty}"), vec![(flag, 7, vec![1]), (id, ty, integer(ty, 7))], Some(&expected)); positive += 1;
		}
		for value in [0, 255] {
			let expected = if name == "bos" { [value as u32, 65] } else { [65, value as u32] };
			run(&format!("{name}_boundary_{value}"), vec![(flag, 7, vec![1]), (id, 4, integer(4, value))], Some(&expected)); positive += 1;
		}
		for ty in [1, 3, 5, 11] {
			run(&format!("{name}_negative_type_{ty}"), vec![(id, ty, integer(ty, u64::MAX))], None); negative += 1;
		}
		for ty in [2, 3, 4, 5, 10, 11] {
			for enabled in [0, 1] {
				run(&format!("{name}_range_type_{ty}_flag_{enabled}"), vec![(flag, 7, vec![enabled]), (id, ty, integer(ty, 256))], None); negative += 1;
			}
		}
		for ty in [10, 11] {
			run(&format!("{name}_wide_type_{ty}"), vec![(id, ty, integer(ty, 0x100000000))], None); negative += 1;
		}
		for (ty, payload) in [
			(6, 7f32.to_le_bytes().to_vec()), (7, vec![1]), (8, string(b"7")),
			(9, array(4, &[])), (9, array(4, &[7u32.to_le_bytes().to_vec()])),
			(9, array(4, &[7u32.to_le_bytes().to_vec(), 8u32.to_le_bytes().to_vec()])),
			(12, 7f64.to_le_bytes().to_vec()),
		].into_iter().enumerate() {
			let (kind, payload) = payload;
			run(&format!("{name}_nonscalar_or_noninteger_{ty}"), vec![(id, kind, payload)], None); negative += 1;
		}
		for (index, (ty, payload)) in [
			(4, 1u32.to_le_bytes().to_vec()), (6, 1f32.to_le_bytes().to_vec()), (8, string(b"1")),
			(9, array(7, &[vec![1]])), (7, vec![2]), (7, vec![255]),
		].into_iter().enumerate() {
			run(&format!("{name}_invalid_flag_{index}"), vec![(flag, ty, payload), (id, 4, integer(4, 7))], None); negative += 1;
		}
	}
	run("both_enabled", vec![
		("tokenizer.ggml.add_bos_token", 7, vec![1]), ("tokenizer.ggml.add_eos_token", 7, vec![1]),
		("tokenizer.ggml.bos_token_id", 4, integer(4, 0)), ("tokenizer.ggml.eos_token_id", 4, integer(4, 255)),
	], Some(&[0, 65, 255])); positive += 1;
	println!("metadata_negative_cases={negative} metadata_positive_cases={positive} final_allocations=0");
}
