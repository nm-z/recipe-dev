//! Checks of the sparse attention for issue #679. QSA_MODE selects one:
//!	write DIR	qwen4exp files of delta and attention layers in turn, equal but for their selection: qsa.gguf keeps 8 blocks of 4
//!			keys, cover.gguf every block and dense.gguf has no compression ratio; only-*.gguf keep one part of a layer
//!	record FILE OUT GIVEN GREEDY	one-token steps over GIVEN fixed ids and then GREEDY of the model's own; OUT receives ids and logits
//!	equal FILE FILE	every step of both files, bit for bit
//!	splits FILE	a prefill of several lengths and then steps against steps alone: the largest difference in shares of the range
//!	bound FILE	the same file placed through Bound::place, eight ids and one step
use recipe::*;
use std::io::Write;
use std::path::Path;

const VOCABULARY: usize = 97;
const WIDTH: usize = 64;
const POSITIONS: usize = 512;

struct Random(u64);
impl Random {
	fn next(&mut self) -> f64 {
		self.0 ^= self.0 << 13;
		self.0 ^= self.0 >> 7;
		self.0 ^= self.0 << 17;
		(self.0 >> 11) as f64 / (1u64 << 53) as f64
	}
	fn normal(&mut self) -> f64 { (-2.0 * (1.0 - self.next()).ln()).sqrt() * (std::f64::consts::TAU * self.next()).cos() }
}

struct File { metadata: Vec<u8>, keys: u64, tensors: Vec<(String, Vec<u64>, Vec<f32>)>, random: Random, silent: Vec<&'static str> }
fn text(out: &mut Vec<u8>, value: &str) {
	out.extend_from_slice(&(value.len() as u64).to_le_bytes());
	out.extend_from_slice(value.as_bytes());
}
impl File {
	fn key(&mut self, name: &str, kind: u32) {
		text(&mut self.metadata, name);
		self.metadata.extend_from_slice(&kind.to_le_bytes());
		self.keys += 1;
	}
	fn string(&mut self, name: &str, value: &str) { self.key(name, 8); text(&mut self.metadata, value); }
	fn count(&mut self, name: &str, value: usize) { self.key(&format!("qwen4exp.{name}"), 4); self.metadata.extend_from_slice(&(value as u32).to_le_bytes()); }
	fn real(&mut self, name: &str, value: f32) { self.key(&format!("qwen4exp.{name}"), 6); self.metadata.extend_from_slice(&value.to_le_bytes()); }
	fn counts(&mut self, name: &str, values: &[usize]) {
		self.key(&format!("qwen4exp.{name}"), 9);
		self.metadata.extend_from_slice(&5u32.to_le_bytes());
		self.metadata.extend_from_slice(&(values.len() as u64).to_le_bytes());
		for value in values { self.metadata.extend_from_slice(&(*value as i32).to_le_bytes()); }
	}
	/// A projection whose outputs have about the size of its inputs times `gain`.
	fn weight(&mut self, name: String, shape: &[usize], gain: f64) {
		let silent = self.silent.iter().any(|part| name.ends_with(part));
		let scale = gain / (shape[0] as f64).sqrt() * f64::from(u8::from(!silent));
		let values = (0..shape.iter().product::<usize>()).map(|_| (self.random.normal() * scale) as f32).collect();
		self.tensors.push((name, shape.iter().map(|size| *size as u64).collect(), values));
	}
	fn around(&mut self, name: String, count: usize, center: f64, spread: f64) {
		let values = (0..count).map(|_| (center + spread * (2.0 * self.random.next() - 1.0)) as f32).collect();
		self.tensors.push((name, vec![count as u64], values));
	}
	fn write(self, path: &Path) {
		let mut out = b"GGUF".to_vec();
		out.extend_from_slice(&3u32.to_le_bytes());
		out.extend_from_slice(&(self.tensors.len() as u64).to_le_bytes());
		out.extend_from_slice(&self.keys.to_le_bytes());
		out.extend_from_slice(&self.metadata);
		let mut data = Vec::new();
		for (name, shape, values) in &self.tensors {
			text(&mut out, name);
			out.extend_from_slice(&(shape.len() as u32).to_le_bytes());
			for size in shape { out.extend_from_slice(&size.to_le_bytes()); }
			out.extend_from_slice(&0u32.to_le_bytes());
			out.extend_from_slice(&(data.len() as u64).to_le_bytes());
			for value in values { data.extend_from_slice(&value.to_le_bytes()); }
			while data.len() % 32 != 0 { data.push(0); }
		}
		while out.len() % 32 != 0 { out.push(0); }
		out.extend(data);
		std::fs::write(path, out).expect("cannot write the model");
	}
}

/// One small model. `interval` 1 gives sparse attention in every layer, 2 a delta layer before each. The tensors whose
/// names end as `silent` says are zero, which leaves the part behind them out of the result.
fn model(path: &Path, layers: usize, interval: usize, budget: usize, ratio: usize, index_heads: usize, silent: &[&'static str]) {
	let (heads, kv, head, index, lanes, rank, experts, hidden, state) = (4, 2, 32, 32, 4, 32, 4, 32, 16);
	let mut file = File { metadata: Vec::new(), keys: 0, tensors: Vec::new(), random: Random(0x679_679_679), silent: silent.to_vec() };
	file.string("general.architecture", "qwen4exp");
	file.string("tokenizer.ggml.model", "none");
	for (name, value) in [("vocab_size", VOCABULARY), ("block_count", layers), ("context_length", 4096), ("embedding_length", WIDTH), ("attention.head_count", heads), ("attention.head_count_kv", kv),
		("attention.key_length", head), ("attention.value_length", head), ("rope.dimension_count", 16), ("expert_count", experts), ("expert_used_count", 2), ("expert_feed_forward_length", hidden),
		("expert_shared_feed_forward_length", hidden), ("ssm.conv_kernel", 4), ("ssm.state_size", state), ("ssm.group_count", 2), ("ssm.time_step_rank", 4), ("ssm.inner_size", 4 * state),
		("full_attention_interval", interval), ("hyper_connection.count", lanes), ("hyper_connection.low_rank", rank), ("attention.indexer.head_count", index_heads), ("attention.indexer.key_length", index),
		("attention.indexer.top_k", budget)] { file.count(name, value); }
	file.real("rope.freq_base", 10000.0);
	file.real("attention.layer_norm_rms_epsilon", 1e-6);
	file.counts("rope.dimension_sections", &[3, 3, 2, 0]);
	file.counts("attention.compress_ratios", &(0..layers).map(|layer| if (layer + 1) % interval == 0 { ratio } else { 0 }).collect::<Vec<_>>());
	file.weight("token_embd.weight".to_owned(), &[WIDTH, VOCABULARY], (WIDTH as f64).sqrt());
	file.weight("output.weight".to_owned(), &[WIDTH, VOCABULARY], 4.0);
	let stream = lanes * WIDTH;
	file.around("output_hc_norm.weight".to_owned(), stream, 1.0, 0.3);
	file.weight("output_hc_down.weight".to_owned(), &[stream, rank], 2.0);
	file.weight("output_hc_up.weight".to_owned(), &[rank, stream], 2.0);
	for layer in 0..layers {
		let name = |suffix: &str| format!("blk.{layer}.{suffix}");
		for part in ["attn", "ffn"] {
			file.around(name(&format!("hc_{part}_norm.weight")), stream, 1.0, 0.3);
			file.weight(name(&format!("hc_{part}_down.weight")), &[stream, rank], 2.0);
			file.weight(name(&format!("hc_{part}_up.weight")), &[rank, stream], 2.0);
			file.weight(name(&format!("hc_{part}_inject.weight")), &[stream, lanes], 1.0);
		}
		if (layer + 1) % interval == 0 {
			file.weight(name("attn_q.weight"), &[WIDTH, 2 * heads * head], 1.0);
			file.weight(name("attn_k.weight"), &[WIDTH, kv * head], 1.0);
			file.weight(name("attn_v.weight"), &[WIDTH, kv * head], 2.0);
			file.weight(name("attn_output.weight"), &[heads * head, WIDTH], 2.0);
			file.around(name("attn_q_norm.weight"), head, 1.2, 0.4);
			file.around(name("attn_k_norm.weight"), head, 1.2, 0.4);
			file.weight(name("indexer.q_proj.weight"), &[WIDTH, index_heads * index], 1.0);
			file.weight(name("indexer.k_proj.weight"), &[WIDTH, index], 1.0);
			file.around(name("indexer.q_norm.weight"), index, 1.0, 0.5);
			file.around(name("indexer.k_norm.weight"), index, 1.0, 0.5);
		} else {
			file.weight(name("attn_qkv.weight"), &[WIDTH, 8 * state], 1.0);
			file.weight(name("attn_gate.weight"), &[WIDTH, 4 * state], 1.0);
			file.weight(name("ssm_conv1d.weight"), &[4, 8 * state], 1.0);
			file.around(name("ssm_dt.bias"), 4, 0.0, 0.5);
			file.around(name("ssm_a"), 4, -2.0, 1.0);
			file.weight(name("ssm_beta.weight"), &[WIDTH, 4], 1.0);
			file.weight(name("ssm_alpha.weight"), &[WIDTH, 4], 1.0);
			file.around(name("ssm_norm.weight"), state, 1.0, 0.3);
			file.weight(name("ssm_out.weight"), &[4 * state, WIDTH], 2.0);
		}
		file.weight(name("ffn_gate_inp.weight"), &[WIDTH, experts], 2.0);
		file.weight(name("ffn_gate_exps.weight"), &[WIDTH, hidden, experts], 1.0);
		file.weight(name("ffn_up_exps.weight"), &[WIDTH, hidden, experts], 1.0);
		file.weight(name("ffn_down_exps.weight"), &[hidden, WIDTH, experts], 1.0);
		file.around(name("ffn_gate_inp_shexp.weight"), WIDTH, 0.0, 0.2);
		file.weight(name("ffn_gate_shexp.weight"), &[WIDTH, hidden], 1.0);
		file.weight(name("ffn_up_shexp.weight"), &[WIDTH, hidden], 1.0);
		file.weight(name("ffn_down_shexp.weight"), &[hidden, WIDTH], 1.0);
	}
	file.write(path);
}

fn fixed(count: usize) -> Vec<u32> {
	let mut random = Random(0x1D5);
	(0..count).map(|_| (random.next() * VOCABULARY as f64) as u32).collect()
}
fn place(path: &str) -> Placed {
	let file = Gguf::open(Path::new(path)).expect("cannot open the model");
	file.place(file.model().model(), POSITIONS, &[])
}
fn step(placed: &Placed, position: usize, id: u32) -> Vec<f64> { if position == 0 { placed.prefill(&[id]) } else { placed.step(id) } }
fn bits(values: &[f64]) -> Vec<u64> { values.iter().map(|value| value.to_bits()).collect() }

/// The ids and the logits after each id from position `first` on, as llama-ids.c reads them.
fn record(path: &str, ids: &[u32], given: usize, first: usize, logits: &[Vec<f64>]) {
	let mut record = std::io::BufWriter::new(std::fs::File::create(path).expect("cannot create the record"));
	for word in [logits[0].len(), ids.len(), given, first] { record.write_all(&(word as u32).to_le_bytes()).unwrap(); }
	for id in ids { record.write_all(&id.to_le_bytes()).unwrap(); }
	for value in logits.iter().flatten() { record.write_all(&value.to_le_bytes()).unwrap(); }
}

fn main() {
	let words = std::env::var("QSA_MODE").expect("QSA_MODE is absent");
	let words = words.split(' ').collect::<Vec<_>>();
	match words[..] {
		["write", folder] => {
			let at = |name: &str| Path::new(folder).join(name);
			model(&at("qsa.gguf"), 4, 2, 32, 4, 4, &[]);
			model(&at("cover.gguf"), 4, 2, 2048, 4, 4, &[]);
			model(&at("dense.gguf"), 4, 2, 32, 0, 4, &[]);
			let parts = ["attn_output.weight", "ssm_out.weight", "ffn_down_exps.weight", "ffn_down_shexp.weight"];
			let but = |kept: &str| parts.into_iter().filter(|part| *part != kept).collect::<Vec<_>>();
			model(&at("only-streams.gguf"), 2, 2, 32, 0, 4, &parts);
			model(&at("only-flat.gguf"), 2, 2, 32, 0, 4, &[&parts[..], &["_up.weight", "_inject.weight"][..]].concat());
			model(&at("only-attention.gguf"), 2, 2, 32, 0, 4, &but("attn_output.weight"));
			model(&at("only-indexed.gguf"), 2, 2, 32, 4, 4, &but("attn_output.weight"));
			model(&at("only-delta.gguf"), 2, 2, 32, 0, 4, &but("ssm_out.weight"));
			model(&at("only-experts.gguf"), 2, 2, 32, 0, 4, &but("ffn_down_exps.weight"));
			model(&at("only-shared.gguf"), 2, 2, 32, 0, 4, &but("ffn_down_shexp.weight"));
			model(&at("still-qsa.gguf"), 4, 2, 32, 4, 4, &["ssm_out.weight"]);
			model(&at("still-dense.gguf"), 4, 2, 32, 0, 4, &["ssm_out.weight"]);
			// Sixteen heads leave no block without a score, so no two blocks tie at the edge of the budget.
			model(&at("many-qsa.gguf"), 4, 2, 32, 4, 16, &[]);
			model(&at("many-still.gguf"), 4, 2, 32, 4, 16, &["ssm_out.weight"]);
			// One sparse attention, the last layer: a choice between two equal blocks stays at its own position.
			model(&at("last-qsa.gguf"), 2, 2, 32, 4, 4, &["ssm_out.weight"]);
		}
		["record", file, out, given, greedy] => {
			let (given, greedy): (usize, usize) = (given.parse().unwrap(), greedy.parse().unwrap());
			let placed = place(file);
			let mut ids = fixed(given);
			let mut logits = Vec::new();
			for position in 0..given + greedy {
				if position == ids.len() {
					let last: &Vec<f64> = logits.last().unwrap();
					ids.push((0..VOCABULARY).fold(0, |best, id| if last[id] > last[best] { id } else { best }) as u32);
				}
				logits.push(step(&placed, position, ids[position]));
			}
			record(out, &ids, given, 0, &logits);
			println!("recorded {file}: {given} given ids and {greedy} greedy ids {:?}", &ids[given..]);
		}
		["follow", file, given, out, prefill, greedy] => {
			let bytes = std::fs::read(given).expect("cannot read the ids");
			let mut ids = bytes.chunks_exact(4).map(|word| u32::from_le_bytes(word.try_into().unwrap())).collect::<Vec<_>>();
			let (count, prefill, greedy): (usize, usize, usize) = (ids.len(), prefill.parse().unwrap(), greedy.parse().unwrap());
			let gguf = Gguf::open(Path::new(file)).expect("cannot open the model");
			let placed = gguf.place(gguf.model().model(), count + greedy, &[]);
			let started = std::time::Instant::now();
			let mut logits = vec![placed.prefill(&ids[..prefill])];
			println!("prefill of {prefill} ids in {:.1} s", started.elapsed().as_secs_f64());
			let started = std::time::Instant::now();
			for position in prefill..count + greedy {
				if position == ids.len() {
					let last = logits.last().unwrap();
					ids.push((0..last.len()).fold(0, |best, id| if last[id] > last[best] { id } else { best }) as u32);
				}
				logits.push(placed.step(ids[position]));
			}
			println!("{} steps in {:.1} s", count + greedy - prefill, started.elapsed().as_secs_f64());
			record(out, &ids, count, prefill - 1, &logits);
			println!("recorded {file}: greedy ids {:?}", &ids[count..]);
		}
		["equal", left, right] => {
			let (left_placed, right_placed) = (place(left), place(right));
			let same = fixed(POSITIONS).into_iter().enumerate().filter(|(position, id)| bits(&step(&left_placed, *position, *id)) == bits(&step(&right_placed, *position, *id))).count();
			println!("equal {left} {right}: {same} of {POSITIONS} steps have the same bits");
			assert_eq!(same, POSITIONS);
		}
		["splits", file] => {
			let (placed, ids) = (place(file), fixed(160));
			let steps = ids.iter().enumerate().map(|(position, id)| step(&placed, position, *id)).collect::<Vec<_>>();
			let share = |got: &[f64], want: &[f64]| {
				let range = want.iter().copied().fold(f64::MIN, f64::max) - want.iter().copied().fold(f64::MAX, f64::min);
				got.iter().zip(want).map(|(got, want)| (got - want).abs()).fold(0.0, f64::max) / range
			};
			for split in [8, 16, 31, 32, 33, 64, 96, 128, 160] {
				let mut errors = vec![share(&placed.prefill(&ids[..split]), &steps[split - 1])];
				errors.extend((split..ids.len()).map(|position| share(&placed.step(ids[position]), &steps[position])));
				let same = errors.iter().filter(|error| **error == 0.0).count();
				println!("splits {file}: prefill of {split} and {} steps, largest difference {:.3e} of the range, {same} of {} results have the same bits", ids.len() - split, errors.iter().copied().fold(0.0, f64::max), errors.len());
			}
		}
		["bound", file] => {
			let placed = Gguf::open(Path::new(file)).expect("cannot open the model").model().place(POSITIONS, &[]);
			println!("bound {file}: {} logits after a prefill, {} after a step", placed.prefill(&fixed(8)).len(), placed.step(1).len());
		}
		_ => panic!("unknown QSA_MODE {words:?}"),
	}
}
