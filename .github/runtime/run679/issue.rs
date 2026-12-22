//! The case of issue #679 for the installed program:	recipe run issue.rs --device cpu|nv0
//! Attention with 8 heads, 2 key heads, normalized queries and keys, a rotary, an output gate and an indexer of 2 heads
//! of 16 that keeps 4 blocks of 32 keys. 8 ids are given and 152 follow one by one. The logits after eight prefixes are
//! compared with one forward pass over the same ids, and a budget that covers every key with dense attention.
//! ISSUE_OUT names a folder for the logits. Where it already holds those of another device, they are compared.
use recipe::*;
use std::path::Path;

const POSITIONS: usize = 160;
const SPLITS: [usize; 8] = [16, 31, 32, 33, 64, 96, 128, 160];
fn text(out: &mut Vec<u8>, value: &str) { out.extend_from_slice(&(value.len() as u64).to_le_bytes()); out.extend_from_slice(value.as_bytes()); }

fn main() {
	let (vocabulary, width, heads, kv, head, index_heads, index) = (64, 256, 8, 2, 32, 2, 16);
	let tensors = [("token_embd.weight", width, vocabulary), ("blk.0.attn_q.weight", width, heads * head), ("blk.0.attn_k.weight", width, kv * head), ("blk.0.attn_v.weight", width, kv * head),
		("blk.0.attn_gate.weight", width, heads * head), ("blk.0.attn_output.weight", heads * head, width), ("blk.0.attn_q_norm.weight", head, 1), ("blk.0.attn_k_norm.weight", head, 1),
		("blk.0.indexer.q_proj.weight", width, index_heads * index), ("blk.0.indexer.k_proj.weight", width, index), ("blk.0.indexer.q_norm.weight", index, 1), ("blk.0.indexer.k_norm.weight", index, 1),
		("output.weight", width, vocabulary)];
	let mut out = b"GGUF".to_vec();
	out.extend_from_slice(&3u32.to_le_bytes());
	out.extend_from_slice(&(tensors.len() as u64).to_le_bytes());
	out.extend_from_slice(&1u64.to_le_bytes());
	text(&mut out, "general.architecture");
	out.extend_from_slice(&8u32.to_le_bytes());
	text(&mut out, "qwen4exp");
	let (mut data, mut state) = (Vec::new(), 17_u32);
	for (name, columns, rows) in tensors {
		text(&mut out, name);
		let shape = if rows == 1 { vec![columns as u64] } else { vec![columns as u64, rows as u64] };
		out.extend_from_slice(&(shape.len() as u32).to_le_bytes());
		for size in shape { out.extend_from_slice(&size.to_le_bytes()); }
		out.extend_from_slice(&0u32.to_le_bytes());
		out.extend_from_slice(&(data.len() as u64).to_le_bytes());
		for _ in 0..columns * rows {
			state = state.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
			let value = (state >> 8) as f32 / (1 << 23) as f32 - 1.0;
			data.extend_from_slice(&(if rows == 1 { 1.0 + 0.5 * value } else { value / 16.0 }).to_le_bytes());
		}
		while data.len() % 32 != 0 { data.push(0); }
	}
	while out.len() % 32 != 0 { out.push(0); }
	out.extend(data);
	let path = std::env::temp_dir().join(format!("issue-679-{}.gguf", std::process::id()));
	std::fs::write(&path, out).expect("cannot write the model");
	let file = Gguf::open(Path::new(&path)).expect("cannot open the model");
	// `keep` blocks of 32 keys; none is dense attention.
	let place = |keep: Option<usize>, trained: bool| {
		let block = recipe.model().attn_heads(heads).kv(kv).head(head).qk(rms).rope(neox, 32, 10000.0);
		let block = match keep { Some(keep) if trained => block.index(index_heads, index, 32, keep).score(rms, index), Some(keep) => block.index(index_heads, index, 32, keep), None => block };
		let gate = recipe.model().no(bias).layer(heads * head).sigmoid();
		file.place(&recipe.model().no(bias).embed(vocabulary, width).res([Block::from(block * gate), layer(width)]).layer(vocabulary), POSITIONS, &[])
	};
	let ids = (0..POSITIONS).map(|position| (position * 7 + position / 5) as u32 % vocabulary as u32).collect::<Vec<_>>();
	let decode = |placed: &Placed| {
		let mut logits = vec![placed.prefill(&ids[..8])];
		logits.extend(ids[8..].iter().map(|id| placed.step(*id)));
		logits
	};
	let distance = |left: &[f64], right: &[f64]| left.iter().zip(right).fold(0.0_f64, |worst, (a, b)| if a.is_finite() && b.is_finite() { worst.max((a - b).abs()) } else { f64::INFINITY });
	let range = |values: &[f64]| values.iter().fold(f64::MIN, |a, b| a.max(*b)) - values.iter().fold(f64::MAX, |a, b| a.min(*b));
	let dense = decode(&place(None, false));
	let mut failed = false;
	for (label, trained) in [("index", false), ("index-trained", true)] {
		let placed = place(Some(4), trained);
		let steps = decode(&placed);
		for split in SPLITS {
			let whole = placed.prefill(&ids[..split]);
			let step = &steps[split - 8];
			let share = distance(&whole, step) / range(&whole);
			failed |= !(share <= 0.1);
			println!("{label}: {split} ids, steps against one pass: {:.3e} of the range, {} of {} logits with equal bits", share, whole.iter().zip(step).filter(|(a, b)| a.to_bits() == b.to_bits()).count(), whole.len());
		}
		let covering = decode(&place(Some(POSITIONS / 32), trained));
		let equal = covering.iter().zip(&dense).filter(|(a, b)| a.iter().zip(b.iter()).all(|(a, b)| a.to_bits() == b.to_bits())).count();
		let away = steps.iter().zip(&dense).filter(|(a, b)| distance(a, b) > 0.0).count();
		failed |= equal != dense.len() || away == 0;
		println!("{label}: covering budget and dense attention have equal bits after {equal} of {} ids; with 4 blocks {away} differ", dense.len());
		if let Ok(folder) = std::env::var("ISSUE_OUT") {
			let other = Path::new(&folder).join(format!("{label}.f64"));
			match std::fs::read(&other) {
				Ok(bytes) => {
					let theirs = bytes.chunks_exact(8).map(|word| f64::from_le_bytes(word.try_into().unwrap())).collect::<Vec<_>>();
					assert_eq!(theirs.len(), steps.len() * vocabulary, "{} has another size", other.display());
					let share = steps.iter().zip(theirs.chunks_exact(vocabulary)).fold(0.0_f64, |worst, (mine, theirs)| worst.max(distance(mine, theirs) / range(theirs)));
					failed |= !(share <= 0.1);
					println!("{label}: this device against the other one: {share:.3e} of the range over {} positions", steps.len());
				}
				Err(_) => std::fs::write(&other, steps.iter().flatten().flat_map(|value| value.to_le_bytes()).collect::<Vec<_>>()).expect("cannot write the logits"),
			}
		}
	}
	let _ = std::fs::remove_file(path);
	assert!(!failed, "the case of issue #679 fails");
	println!("issue 679 PASS");
}
