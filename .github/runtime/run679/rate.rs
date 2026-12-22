//! Step rates for issue #679: RATE_CASE is `issue` (512 positions, 8 heads of 32, blocks of 32 keys, 4 kept) or
//! `long` (4096 positions, blocks of 4 keys, 16 kept), RATE_KEEP=0 drops the indexer. Every operation names fp32.
use recipe::*;
use std::path::Path;
use std::time::Instant;

fn text(out: &mut Vec<u8>, value: &str) { out.extend_from_slice(&(value.len() as u64).to_le_bytes()); out.extend_from_slice(value.as_bytes()); }

fn main() {
	let long = std::env::var("RATE_CASE").is_ok_and(|case| case == "long");
	let dense = std::env::var("RATE_KEEP").is_ok_and(|keep| keep == "0");
	let (positions, rounds, block, keep) = if long { (4096, 1, 4, 16) } else { (512, 9, 32, 4) };
	let (vocabulary, width, heads, kv, head, index_heads, index) = (64, 256, 8, 2, 32, 2, 16);
	let tensors = [("token_embd.weight", width, vocabulary), ("blk.0.attn_q.weight", width, heads * head), ("blk.0.attn_k.weight", width, kv * head), ("blk.0.attn_v.weight", width, kv * head),
		("blk.0.attn_output.weight", heads * head, width), ("blk.0.attn_q_norm.weight", head, 1), ("blk.0.attn_k_norm.weight", head, 1), ("blk.0.indexer.q_proj.weight", width, index_heads * index),
		("blk.0.indexer.k_proj.weight", width, index), ("blk.0.indexer.q_norm.weight", index, 1), ("blk.0.indexer.k_norm.weight", index, 1), ("output.weight", width, vocabulary)];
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
			data.extend_from_slice(&(((state >> 8) as f32 / (1 << 23) as f32 - 1.0) / if rows == 1 { 1.0 } else { 16.0 }).to_le_bytes());
		}
		while data.len() % 32 != 0 { data.push(0); }
	}
	while out.len() % 32 != 0 { out.push(0); }
	out.extend(data);
	let path = std::env::temp_dir().join(format!("rate-{}.gguf", std::process::id()));
	std::fs::write(&path, out).expect("cannot write the model");
	let file = Gguf::open(Path::new(&path)).expect("cannot open the model");
	let attention = attn(heads).fp(32).kv(kv).fp(32).width(head).qk(rms).fp(32).rope(neox, 32, 10000.0).fp(32);
	let attention = if dense { attention } else { attention.index(index_heads, index, block, keep).score(rms, index) };
	let model = recipe.model().no(bias).embed(vocabulary, width).fp(32).res([attention]).fp(32).layer(vocabulary).fp(32);
	let placed = file.place(&model, positions, &[]);
	let steps = positions - 8;
	let ids = (0..positions).map(|position| (position * 7 + position / 5) as u32 % vocabulary as u32).collect::<Vec<_>>();
	let (mut seconds, mut prefills) = (vec![Vec::new(); steps], Vec::new());
	for round in 0..=rounds {
		let started = Instant::now();
		placed.prefill(&ids[..8]);
		let prefill = started.elapsed().as_secs_f64();
		if round > 0 || rounds == 1 { prefills.push(prefill); }
		for step in 0..steps {
			let started = Instant::now();
			placed.step(ids[8 + step]);
			if round > 0 { seconds[step].push(started.elapsed().as_secs_f64()); }
		}
	}
	let median = |values: &[f64]| { let mut values = values.to_vec(); values.sort_by(f64::total_cmp); values[values.len() / 2] };
	let medians = seconds.iter().map(|values| median(values)).collect::<Vec<_>>();
	let rate = |from: usize, to: usize| (to + 1 - from) as f64 / medians[from - 1..to].iter().sum::<f64>();
	let windows = if long { vec![(1, 32), (225, 256), (481, 512), (993, 1024), (2017, 2048), (3041, 3072), (4057, 4088)] } else { vec![(1, 32), (33, 64), (97, 128), (161, 192), (225, 256), (289, 320), (353, 384), (417, 448), (473, 504)] };
	println!("rate {} {}: prefill of 8 ids {:.1} tokens/s, contexts {:?} bytes", if long { "long" } else { "issue" }, if dense { "dense" } else { "indexed" }, 8.0 / median(&prefills), placed.memory().iter().map(|row| row.contexts).collect::<Vec<_>>());
	for (from, to) in windows { println!("	steps {from}-{to}: {:.1} steps/s, {:.3} of steps 1-32", rate(from, to), rate(from, to) / rate(1, 32)); }
	let _ = std::fs::remove_file(path);
}
