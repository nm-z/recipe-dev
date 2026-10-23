use recipe::*;
use std::{fs, path::Path};
const W: usize = 256;
const V: usize = 17;
fn string(bytes: &mut Vec<u8>, value: &str) { bytes.extend_from_slice(&(value.len() as u64).to_le_bytes()); bytes.extend_from_slice(value.as_bytes()); }
fn fixture(path: &Path) {
	let tensors = [
		("token_embd.weight", W, V), ("blk.0.attn_q.weight", W, 512), ("blk.0.attn_k.weight", W, 64), ("blk.0.attn_v.weight", W, 64),
		("blk.0.attn_q_norm.weight", 32, 1), ("blk.0.attn_k_norm.weight", 32, 1), ("blk.0.attn_output.weight", W, W),
		("blk.0.indexer.q_proj.weight", W, 32), ("blk.0.indexer.k_proj.weight", W, 16),
		("blk.0.indexer.q_norm.weight", 16, 1), ("blk.0.indexer.k_norm.weight", 16, 1), ("output.weight", W, V),
	];
	let mut header = b"GGUF".to_vec(); header.extend_from_slice(&3_u32.to_le_bytes()); header.extend_from_slice(&(tensors.len() as u64).to_le_bytes()); header.extend_from_slice(&0_u64.to_le_bytes());
	let mut data = Vec::new();
	for (ti, (name, cols, rows)) in tensors.iter().enumerate() {
		string(&mut header, name); let dimensions = if *rows == 1 { 1_u32 } else { 2 }; header.extend_from_slice(&dimensions.to_le_bytes()); header.extend_from_slice(&(*cols as u64).to_le_bytes());
		if dimensions == 2 { header.extend_from_slice(&(*rows as u64).to_le_bytes()); }
		header.extend_from_slice(&0_u32.to_le_bytes()); header.extend_from_slice(&(data.len() as u64).to_le_bytes());
		for row in 0..*rows { for col in 0..*cols {
			let value = if name.contains("norm") { 0.75_f32 + (col % 7) as f32 / 16.0 } else { (((row * 43 + col * 29 + ti * 17) % 101) as f32 - 50.0) / 512.0 };
			data.extend_from_slice(&value.to_le_bytes());
		} }
		while data.len() % 32 != 0 { data.push(0); }
	}
	while header.len() % 32 != 0 { header.push(0); } header.extend(data); fs::write(path, header).unwrap();
}
fn model(keep: Option<usize>) -> Model {
	let mut a = attn(8).kv(2).qk(rms);
	if std::env::var("RC62_MIXED").is_ok() { a = a.fp(64); }
	a = a.rope(neox,32,10000.0);
	if std::env::var("RC62_MIXED").is_ok() { a = a.fp(32); }
	a = a.gate();
	if let Some(keep) = keep { a = a.index(2, 16, 32, keep); if std::env::var("RC62_TRAINED").is_ok() { a = a.score(rms,16); } }
	recipe.model().embed(V, W).res([a]).layer(V)
}
fn bits(a: &[f64], b: &[f64], label: &str) {
	assert_eq!(a.len(), b.len(), "{label} length");
	for (i, (x,y)) in a.iter().zip(b).enumerate() { assert_eq!(x.to_bits(), y.to_bits(), "{label} element {i}: {x} vs {y}"); }
}
