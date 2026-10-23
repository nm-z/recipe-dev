//! Float encodings shared by the host runtime and LLVM template generator.
//! Cargo.toml owns the bit layouts and FP8 special codes.

const MANIFEST: &[u8] = include_bytes!("Cargo.toml");

const fn equal(bytes: &[u8], start: usize, end: usize, wanted: &[u8]) -> bool {
	if end - start != wanted.len() { return false; }
	let mut i = 0;
	while i < wanted.len() {
		if bytes[start + i] != wanted[i] { return false; }
		i += 1;
	}
	true
}

/// Read one three-integer encoding row at compile time in both crates.
pub(crate) const fn fields(name: &str) -> [u8; 3] {
	let mut start = 0;
	let mut section = false;
	let mut found = false;
	let mut result = [0; 3];
	while start < MANIFEST.len() {
		let mut end = start;
		while end < MANIFEST.len() && MANIFEST[end] != b'\n' { end += 1; }
		let next = end + 1;
		while start < end && MANIFEST[start].is_ascii_whitespace() { start += 1; }
		let mut comment = start;
		while comment < end && MANIFEST[comment] != b'#' { comment += 1; }
		end = comment;
		while end > start && MANIFEST[end - 1].is_ascii_whitespace() { end -= 1; }
		if start < end && MANIFEST[start] == b'[' {
			section = equal(MANIFEST, start, end, b"[encoding]");
		} else if section {
			let mut key_end = start;
			while key_end < end && MANIFEST[key_end] != b'=' { key_end += 1; }
			let mut trimmed = key_end;
			while trimmed > start && MANIFEST[trimmed - 1].is_ascii_whitespace() { trimmed -= 1; }
			if equal(MANIFEST, start, trimmed, name.as_bytes()) {
				assert!(!found, "duplicate Cargo.toml encoding");
				found = true;
				let mut at = key_end + 1;
				while at < end && MANIFEST[at].is_ascii_whitespace() { at += 1; }
				assert!(at < end && MANIFEST[at] == b'[', "encoding must be an integer array");
				at += 1;
				let mut field = 0;
				while field < 3 {
					while at < end && MANIFEST[at].is_ascii_whitespace() { at += 1; }
					assert!(at < end && MANIFEST[at].is_ascii_digit(), "encoding requires three integers");
					let mut value = 0u16;
					while at < end && MANIFEST[at].is_ascii_digit() {
						value = value * 10 + (MANIFEST[at] - b'0') as u16;
						assert!(value <= 255, "encoding field exceeds a byte");
						at += 1;
					}
					result[field] = value as u8;
					while at < end && MANIFEST[at].is_ascii_whitespace() { at += 1; }
					assert!(at < end && MANIFEST[at] == if field == 2 { b']' } else { b',' }, "encoding requires three integers");
					at += 1;
					field += 1;
				}
				while at < end && MANIFEST[at].is_ascii_whitespace() { at += 1; }
				assert!(at == end, "unexpected text after encoding");
			}
		}
		start = next;
	}
	assert!(found, "missing Cargo.toml encoding");
	result
}
