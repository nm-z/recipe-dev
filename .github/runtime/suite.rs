//! The runtime suite every Recipe CI cell executes.
//!
//! One invocation runs every check against one selected backend and writes a
//! machine-readable evidence document to `RECIPE_EVIDENCE`. The process exits
//! non-zero as soon as a check fails, so a cell can never report success
//! without having executed the checks.
//!
//! The datasets in `.github/runtime/data` encode exact linear relationships,
//! so the expected values below are arithmetic, not values recorded from an
//! earlier run.
use recipe::*;
use std::path::{Path, PathBuf};

/// `y = 3x + 7` over `linear.csv`.
const LINEAR_SLOPE: f64 = 3.0;
const LINEAR_INTERCEPT: f64 = 7.0;
const LINEAR_ROWS: usize = 128;
/// `y = 2a - 3b + 0.5c + 1` over `multi.csv`.
const MULTI_WEIGHTS: [f64; 3] = [2.0, -3.0, 0.5];
const MULTI_INTERCEPT: f64 = 1.0;
const MULTI_ROWS: usize = 432;

const SEED: usize = 17;
const RATE: f64 = 0.5;
const EPOCHS: usize = 400;
const PRECISION_BITS: u8 = 32;
/// The gated delta model trains for a few epochs at a small rate, which is enough for its loss to fall.
const DELTA_RATE: f64 = 0.01;
const DELTA_EPOCHS: usize = 20;

/// A converged fit of an exact linear relationship. The measured worst case on
/// a reference CPU run is 0.064 absolute over the sorted predictions and 0.044
/// through a persisted bundle, so this leaves better than a factor of two of
/// headroom while still rejecting an untrained model, whose error against these
/// targets exceeds 7.
const CLOSED_FORM_TOLERANCE: f64 = 0.15;
/// A converged run reaches roughly 1.3e-3 on `linear.csv` and 4.9e-5 on
/// `multi.csv` from an initial loss near 191. This threshold is two orders of
/// magnitude above the measured value and four below the initial loss.
const CONVERGED_LOSS: f64 = 0.1;

/// `small.csv` is `linear.csv` with both columns scaled by this factor, so the
/// relation is `y = 3x + 7 * NARROW_SCALE`. Its gradients sit near the bottom of
/// the fp16 range, where a narrow accumulator would round them to zero.
const NARROW_SCALE: f64 = 1.0 / 1024.0;
/// Worst error, in units of `y`, a narrow format may leave on `small.csv`.
const NARROW_TOLERANCE: f64 = 1.0;

struct Check {
	name: &'static str,
	detail: String,
	passed: bool,
}

struct Report {
	checks: Vec<Check>,
}

impl Report {
	fn record(&mut self, name: &'static str, passed: bool, detail: String) {
		println!("check {name} {} {detail}", if passed { "PASS" } else { "FAIL" });
		self.checks.push(Check { name, detail, passed });
	}
}

fn escape(value: &str) -> String {
	value.chars().flat_map(|character| match character {
		'"' => vec!['\\', '"'],
		'\\' => vec!['\\', '\\'],
		'\n' => vec!['\\', 'n'],
		other => vec![other],
	}).collect()
}

fn environment(name: &str) -> String {
	std::env::var(name).unwrap_or_else(|_| panic!("{name} is absent"))
}

fn prediction_bits(values: &[f64]) -> Vec<u64> { values.iter().map(|value| value.to_bits()).collect() }

fn nonzero_tile(extent: [u32; 3]) -> bool { extent.iter().all(|value| *value != 0) }

fn worst_absolute(got: &[f64], want: &[f64]) -> f64 {
	assert_eq!(got.len(), want.len(), "prediction count does not match the dataset");
	got.iter().zip(want).map(|(left, right)| (left - right).abs()).fold(0.0_f64, f64::max)
}

/// Predictions come back in the trainer's row order, so both sides are sorted
/// before they are compared. The target multiset is still exactly the closed
/// form, which is what this check is asserting.
fn sorted(values: impl IntoIterator<Item = f64>) -> Vec<f64> {
	let mut values: Vec<f64> = values.into_iter().collect();
	values.sort_by(f64::total_cmp);
	values
}

fn linear_targets() -> Vec<f64> {
	(-64..64).map(|index| LINEAR_SLOPE * (f64::from(index) / 8.0) + LINEAR_INTERCEPT).collect()
}

fn multi_targets() -> Vec<f64> {
	let mut targets = Vec::with_capacity(MULTI_ROWS);
	for first in -6..6 {
		for second in -3..3 {
			for third in -3..3 {
				let row = [f64::from(first) / 4.0, f64::from(second) / 2.0, f64::from(third) / 2.0];
				targets.push(MULTI_WEIGHTS.iter().zip(row).map(|(weight, value)| weight * value).sum::<f64>() + MULTI_INTERCEPT);
			}
		}
	}
	targets
}


fn small_targets() -> Vec<f64> {
	linear_targets().into_iter().map(|value| value * NARROW_SCALE).collect()
}

fn gguf_text(out: &mut Vec<u8>, value: &str) {
	out.extend_from_slice(&(value.len() as u64).to_le_bytes());
	out.extend_from_slice(value.as_bytes());
}

/// Writes a synthetic checkpoint: a native Q8_0 n-gram row table, a three-tap
/// convolution dilated by the order-3 n-gram, and dense tensors for the stream
/// around one per-layer embedding block.
fn write_stepper_checkpoint(path: &Path, positions: u32, attention_key: f32, attention_value: f32) {
	let tensors: Vec<(&str, Vec<f32>)> = vec![
		("token_embd.weight", vec![1.0, 2.0]),
		("blk.0.attn_q.weight", vec![attention_key]),
		("blk.0.attn_k.weight", vec![attention_key]),
		("blk.0.attn_v.weight", vec![attention_value]),
		("blk.0.attn_output.weight", vec![attention_value]),
		("blk.0.ffn_gate.weight", vec![2.0]),
		("blk.0.ffn_up.weight", vec![3.0]),
		("blk.0.ffn_down.weight", vec![1.0]),
		("output.weight", vec![1.0, -1.0]),
		("ngram.table", Vec::new()),
		("blk.0.ple_key.weight", vec![0.01; 64]),
		("blk.0.ple_norm_key.weight", vec![1.0]),
		("blk.0.ple_norm_query.weight", vec![1.0]),
		("blk.0.ple_value.weight", vec![0.02; 64]),
		("blk.0.ple_norm_conv.weight", vec![1.0]),
		("blk.0.ple_conv1d.weight", vec![0.6, -0.2, 0.1]),
	];
	let mut metadata = Vec::new();
	for (name, value) in [("general.architecture", "llama"), ("tokenizer.ggml.model", "gpt2"), ("tokenizer.ggml.pre", "gpt-2")] {
		gguf_text(&mut metadata, name);
		metadata.extend_from_slice(&8u32.to_le_bytes());
		gguf_text(&mut metadata, value);
	}
	for (name, value) in [("llama.context_length", positions), ("tokenizer.ggml.bos_token_id", 0), ("tokenizer.ggml.eos_token_id", 1), ("ngram.heads", 1), ("ngram.kernel", 3), ("ngram.layer", 0)] {
		gguf_text(&mut metadata, name);
		metadata.extend_from_slice(&4u32.to_le_bytes());
		metadata.extend_from_slice(&value.to_le_bytes());
	}
	gguf_text(&mut metadata, "tokenizer.ggml.add_bos_token");
	metadata.extend_from_slice(&7u32.to_le_bytes());
	metadata.push(1);
	for (name, values) in [("tokenizer.ggml.tokens", &["a", "b"][..]), ("tokenizer.ggml.merges", &[][..])] {
		gguf_text(&mut metadata, name);
		metadata.extend_from_slice(&9u32.to_le_bytes());
		metadata.extend_from_slice(&8u32.to_le_bytes());
		metadata.extend_from_slice(&(values.len() as u64).to_le_bytes());
		for value in values {
			gguf_text(&mut metadata, value);
		}
	}
	let mut out = b"GGUF".to_vec();
	out.extend_from_slice(&3u32.to_le_bytes());
	out.extend_from_slice(&(tensors.len() as u64).to_le_bytes());
	out.extend_from_slice(&12u64.to_le_bytes());
	out.extend(metadata);
	let mut data = Vec::new();
	for (name, values) in &tensors {
		gguf_text(&mut out, name);
		out.extend_from_slice(&2u32.to_le_bytes());
		let table = *name == "ngram.table";
		let columns: u64 = match *name {
			"ngram.table" => 32,
			"blk.0.ple_key.weight" | "blk.0.ple_value.weight" => 64,
			"blk.0.ple_conv1d.weight" => 3,
			_ => 1,
		};
		let rows: u64 = if table { 4 } else { values.len() as u64 / columns };
		out.extend_from_slice(&columns.to_le_bytes());
		out.extend_from_slice(&rows.to_le_bytes());
		out.extend_from_slice(&(if table { 8u32 } else { 0 }).to_le_bytes());
		out.extend_from_slice(&(data.len() as u64).to_le_bytes());
		if table {
			for code in [32i8, 96, -80, 48] {
				data.extend_from_slice(&0x2400u16.to_le_bytes());
				data.extend_from_slice(&[code as u8; 32]);
			}
		} else {
			for value in values {
				data.extend_from_slice(&value.to_le_bytes());
			}
		}
		while data.len() % 32 != 0 {
			data.push(0);
		}
	}
	while out.len() % 32 != 0 {
		out.push(0);
	}
	out.extend(data);
	std::fs::write(path, out).expect("cannot write the stepper checkpoint");
}

/// A model with a feed-forward and an output head large enough for a tensor
/// split to cut both: the feed-forward's sum and the head's rows then cross
/// between the dies.
const SPLIT_WIDTH: usize = 512;
const SPLIT_HIDDEN: usize = 5632;
const SPLIT_VOCABULARY: usize = 32768;
const SPLIT_PROMPT: [u32; 5] = [1, 7, 42, 300, 9000];
const SPLIT_STEPS: usize = 12;
/// More than the 128 positions of one window.
const SPLIT_POSITIONS: usize = 160;

/// Writes that model in Q8_0: blocks of one fp16 scale, the power of two near
/// one over the root of a row's length, and 32 seeded codes.
fn write_split_checkpoint(path: &Path) {
	let tensors = [
		("token_embd.weight", SPLIT_WIDTH, SPLIT_VOCABULARY, 6u16),
		("blk.0.attn_q.weight", SPLIT_WIDTH, SPLIT_WIDTH, 11),
		("blk.0.attn_k.weight", SPLIT_WIDTH, SPLIT_WIDTH, 11),
		("blk.0.attn_v.weight", SPLIT_WIDTH, SPLIT_WIDTH, 11),
		("blk.0.attn_output.weight", SPLIT_WIDTH, SPLIT_WIDTH, 11),
		("blk.0.ffn_gate.weight", SPLIT_WIDTH, SPLIT_HIDDEN, 11),
		("blk.0.ffn_up.weight", SPLIT_WIDTH, SPLIT_HIDDEN, 11),
		("blk.0.ffn_down.weight", SPLIT_HIDDEN, SPLIT_WIDTH, 12),
		("output.weight", SPLIT_WIDTH, SPLIT_VOCABULARY, 11),
	];
	let mut out = b"GGUF".to_vec();
	out.extend_from_slice(&3u32.to_le_bytes());
	out.extend_from_slice(&(tensors.len() as u64).to_le_bytes());
	out.extend_from_slice(&1u64.to_le_bytes());
	gguf_text(&mut out, "general.architecture");
	out.extend_from_slice(&8u32.to_le_bytes());
	gguf_text(&mut out, "llama");
	let mut data = Vec::new();
	let mut state = SEED as u64;
	for (name, columns, rows, shift) in tensors {
		gguf_text(&mut out, name);
		out.extend_from_slice(&2u32.to_le_bytes());
		out.extend_from_slice(&(columns as u64).to_le_bytes());
		out.extend_from_slice(&(rows as u64).to_le_bytes());
		out.extend_from_slice(&8u32.to_le_bytes());
		out.extend_from_slice(&(data.len() as u64).to_le_bytes());
		for _ in 0..columns * rows / 32 {
			data.extend_from_slice(&((15 - shift) << 10).to_le_bytes());
			for _ in 0..4 {
				state ^= state << 13;
				state ^= state >> 7;
				state ^= state << 17;
				data.extend(state.to_le_bytes().map(|code| (code as i8).max(-127) as u8));
			}
		}
		while data.len() % 32 != 0 { data.push(0); }
	}
	while out.len() % 32 != 0 { out.push(0); }
	out.extend(data);
	std::fs::write(path, out).expect("cannot write the split checkpoint");
}

/// Decodes the split model greedily on the selected dies, its head bare or
/// under a soft cap, writes every step's logits, and prints the ids and the
/// bytes one token moves between the dies.
fn decode_split(work: &Path, capped: bool) {
	let file = Gguf::open(&work.join("split.gguf")).expect("cannot open the split checkpoint");
	let gate = layer(SPLIT_HIDDEN).fp(32).silu().fp(32);
	let up = layer(SPLIT_HIDDEN).fp(32);
	let model = recipe.model().no(bias).embed(SPLIT_VOCABULARY, SPLIT_WIDTH).fp(32).res([attn(1).fp(32)]).fp(32)
		.res([(gate * up).fp(32), layer(SPLIT_WIDTH).fp(32)]).fp(32).layer(SPLIT_VOCABULARY).fp(32);
	let model = if capped { model.scale(1.0 / 30.0).tanh().scale(30.0) } else { model };
	let placed = file.place(&model, SPLIT_PROMPT.len() + SPLIT_STEPS, &[]);
	let mut ids = SPLIT_PROMPT.to_vec();
	let mut logits = placed.prefill(&ids);
	let mut bytes = Vec::new();
	for _ in 0..SPLIT_STEPS {
		bytes.extend(logits.iter().flat_map(|logit| logit.to_le_bytes()));
		let next = (0..logits.len()).max_by(|left, right| logits[*left].total_cmp(&logits[*right])).expect("the split model has no logits") as u32;
		ids.push(next);
		logits = placed.step(next);
	}
	std::fs::write(work.join(format!("split-{}.bin", placed.resident_bytes().len())), bytes).expect("cannot write the split logits");
	if !capped {
		// The exact graph keeps every position, and its output buffer holds one window of them.
		let tensor = |name: &str| file.tensor(name).expect("the split checkpoint lacks a tensor");
		let plan = file.plan().table(tensor("token_embd.weight"))
			.node(&[tensor("blk.0.attn_q.weight").clone(), tensor("blk.0.attn_k.weight").clone(), tensor("blk.0.attn_v.weight").clone()])
			.node(&[tensor("blk.0.attn_output.weight").clone()]).node(&[tensor("blk.0.ffn_gate.weight").clone()]).node(&[tensor("blk.0.ffn_up.weight").clone()])
			.node(&[tensor("blk.0.ffn_down.weight").clone()]).node(&[tensor("output.weight").clone()]);
		let input = (0..SPLIT_POSITIONS).map(|position| ((position * 7919) % SPLIT_VOCABULARY) as f64).collect::<Vec<_>>();
		let every = file.place_bound(&model, &plan, SPLIT_POSITIONS, &[]).infer(&input);
		std::fs::write(work.join(format!("split-every-{}.bin", placed.resident_bytes().len())), every.iter().flat_map(|logit| logit.to_le_bytes()).collect::<Vec<_>>()).expect("cannot write the split positions");
	}
	println!("{ids:?} {}", placed.moved_bytes());
}

/// One, two and four dies of the processor decode the same ids. For one token
/// each die writes its part of the feed-forward's sum and reads the parts of
/// all. The head's rows cross no exchange: the machine alone reads them.
fn check_split(report: &mut Report, work: &Path) {
	write_split_checkpoint(&work.join("split.gguf"));
	let decode = |dies: usize, head: &str| {
		let output = std::process::Command::new(std::env::current_exe().expect("cannot locate the suite")).args(["--split", head])
			.env("RECIPE_DEVICE", vec!["cpu"; dies].join(".")).output().expect("cannot execute the split decode");
		assert!(output.status.success(), "the decode on {dies} dies failed: {}", String::from_utf8_lossy(&output.stderr));
		let text = String::from_utf8_lossy(&output.stdout).into_owned();
		let (ids, moved) = text.lines().last().and_then(|line| line.rsplit_once(' ')).expect("the split decode printed no ids");
		let logits = std::fs::read(work.join(format!("split-{dies}.bin"))).expect("cannot read the split logits");
		let logits = logits.chunks_exact(8).map(|value| f64::from_le_bytes(value.try_into().unwrap())).collect::<Vec<_>>();
		(ids.to_owned(), moved.parse::<usize>().expect("the split decode printed no byte count"), logits)
	};
	for (head, names) in [("bare", ["split_two_dies", "split_four_dies"]), ("capped", ["split_two_dies_capped", "split_four_dies_capped"])] {
		let (ids, _, whole) = decode(1, head);
		let range = whole.iter().copied().fold(f64::MIN, f64::max) - whole.iter().copied().fold(f64::MAX, f64::min);
		for (name, dies) in names.into_iter().zip([2, 4]) {
			let (split_ids, moved, logits) = decode(dies, head);
			let expected = dies * (1 + dies) * SPLIT_WIDTH * 4;
			let worst = worst_absolute(&logits, &whole);
			report.record(name, split_ids == ids && worst < range * 1e-3 && moved == expected,
				format!("ids_equal={} worst_abs_err={worst:.9} logit_range={range:.6} moved_bytes={moved} expected_bytes={expected} ids={split_ids}", split_ids == ids));
		}
	}
	let every = |dies: usize| std::fs::read(work.join(format!("split-every-{dies}.bin"))).expect("cannot read the split positions")
		.chunks_exact(8).map(|value| f64::from_le_bytes(value.try_into().unwrap())).collect::<Vec<_>>();
	let whole = every(1);
	let largest = |position: usize| (0..SPLIT_VOCABULARY).map(|channel| whole[channel * SPLIT_POSITIONS + position].abs()).fold(0.0_f64, f64::max);
	let filled = (0..SPLIT_POSITIONS).all(|position| largest(position) > 0.0);
	let range = whole.iter().copied().fold(f64::MIN, f64::max) - whole.iter().copied().fold(f64::MAX, f64::min);
	for (name, dies) in [("split_two_dies_every_position", 2), ("split_four_dies_every_position", 4)] {
		let worst = worst_absolute(&every(dies), &whole);
		report.record(name, filled && whole.len() == SPLIT_VOCABULARY * SPLIT_POSITIONS && worst < range * 1e-3, format!("positions={SPLIT_POSITIONS} filled={filled} worst_abs_err={worst:.9} logit_range={range:.6}"));
	}
}

fn script_dependencies(work: &Path, report: &mut Report) {
	let binary = environment("RECIPE_BINARY");
	let source = work.join("dependencies.rs");
	let payload = work.join("dependency-input.json");
	let program = r##"//! ```cargo
//! [dependencies]
//! serde_json = "=1.0.145"
//! ```
use recipe::*;
fn main() {
	let value: serde_json::Value = serde_json::from_str(include_str!("dependency-input.json")).unwrap();
	let _model = recipe.model().layer(1).fp(32);
	println!("{} {}", value["value"], std::env::args().nth(1).unwrap());
}
"##;
	std::fs::write(&source, program).expect("cannot write the dependency program");
	for (name, value) in [("script_dependencies", 42), ("script_dependency_cache", 43)] {
		std::fs::write(&payload, format!("{{\"value\":{value}}}")).expect("cannot write the dependency input");
		let output = std::process::Command::new(&binary).arg("run").arg(&source).args(["--device", "cpu", "--", "argument"]).output().expect("cannot run the dependency program");
		let stdout = String::from_utf8_lossy(&output.stdout);
		let stderr = String::from_utf8_lossy(&output.stderr);
		std::fs::write(work.join(format!("{name}.log")), format!("exit_code={:?}\n{stdout}\n{stderr}", output.status.code())).expect("cannot write dependency evidence");
		report.record(name, output.status.success() && stdout.trim() == format!("{value} argument"), format!("exit_code={:?} output={}", output.status.code(), stdout.trim()));
	}
	std::fs::write(&source, program.replace("fn main() {", "fn main() { compile_error!(\"intentional compile failure\");")).expect("cannot write the invalid dependency program");
	let output = std::process::Command::new(&binary).arg("run").arg(&source).args(["--device", "cpu"]).output().expect("cannot run the invalid dependency program");
	let stderr = String::from_utf8_lossy(&output.stderr);
	std::fs::write(work.join("script_dependency_failure.log"), format!("exit_code={:?}\n{stderr}", output.status.code())).expect("cannot write dependency failure evidence");
	report.record("script_dependency_failure", !output.status.success() && output.stdout.is_empty() && stderr.contains("intentional compile failure"), format!("exit_code={:?} output_bytes={}", output.status.code(), output.stdout.len()));
}

/// A three-channel identity projection makes the affine normalization's output directly observable.
fn write_layer_norm_checkpoint(path: &Path, scale: bool, shift: bool) {
	let mut tensors = vec![
		("token_embd.weight", vec![3u64, 3], vec![1.0f32, 2.0, 4.0, -2.0, 0.0, 3.0, 7.0, 7.0, 7.0]),
		("output.weight", vec![3, 3], vec![1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]),
	];
	if scale { tensors.push(("output_norm.weight", vec![3], vec![2.0, -3.0, 0.5])); }
	if shift { tensors.push(("output_norm.bias", vec![3], vec![0.25, -0.5, 1.0])); }
	write_dense_checkpoint(path, tensors);
}

/// Writes fp32 tensors, each with its GGUF dimensions, as a llama checkpoint.
fn write_dense_checkpoint(path: &Path, tensors: Vec<(&str, Vec<u64>, Vec<f32>)>) {
	write_checkpoint(path, "llama", &[("attention.layer_norm_epsilon", 0.25)], tensors);
}

/// Writes fp32 tensors, each with its GGUF dimensions, behind the numbers of one architecture.
fn write_checkpoint(path: &Path, architecture: &str, numbers: &[(&str, f64)], tensors: Vec<(impl AsRef<str>, Vec<u64>, Vec<f32>)>) {
	let mut out = b"GGUF".to_vec();
	out.extend_from_slice(&3u32.to_le_bytes());
	out.extend_from_slice(&(tensors.len() as u64).to_le_bytes());
	out.extend_from_slice(&(numbers.len() as u64 + 1).to_le_bytes());
	gguf_text(&mut out, "general.architecture");
	out.extend_from_slice(&8u32.to_le_bytes());
	gguf_text(&mut out, architecture);
	for (key, value) in numbers {
		gguf_text(&mut out, &format!("{architecture}.{key}"));
		if value.fract() == 0.0 {
			out.extend_from_slice(&4u32.to_le_bytes());
			out.extend_from_slice(&(*value as u32).to_le_bytes());
		} else {
			out.extend_from_slice(&12u32.to_le_bytes());
			out.extend_from_slice(&value.to_le_bytes());
		}
	}
	let mut data = Vec::new();
	for (name, shape, values) in tensors {
		gguf_text(&mut out, name.as_ref());
		out.extend_from_slice(&(shape.len() as u32).to_le_bytes());
		for dimension in shape { out.extend_from_slice(&dimension.to_le_bytes()); }
		out.extend_from_slice(&0u32.to_le_bytes());
		out.extend_from_slice(&(data.len() as u64).to_le_bytes());
		for value in values { data.extend_from_slice(&value.to_le_bytes()); }
		while data.len() % 32 != 0 { data.push(0); }
	}
	while out.len() % 32 != 0 { out.push(0); }
	out.extend(data);
	std::fs::write(path, out).expect("cannot write the dense checkpoint");
}

/// The share of attention the last of 711 positions gives to the first one,
/// times 1000, under a rotary base of 10,000,000. Every query and key is
/// (3, 3, 3, 3) before the rotation, so the score at distance d is
/// 9 (cos d + cos (d / sqrt base)). At d = 710 the first cosine is 1, and the
/// second is 0.975; a base rounded to fp16, 65,504, turns it into -0.933.
fn rotary_base(work: &Path, report: &mut Report) {
	let path = work.join("rotary.gguf");
	let rows = |row: [f32; 4]| row.repeat(4);
	write_dense_checkpoint(&path, vec![
		("token_embd.weight", vec![4, 2], vec![1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0]),
		("blk.0.attn_q.weight", vec![4, 4], rows([3.0, 0.0, 0.0, 0.0])),
		("blk.0.attn_k.weight", vec![4, 4], rows([3.0, 0.0, 0.0, 0.0])),
		("blk.0.attn_v.weight", vec![4, 4], rows([0.0, 1.0, 0.0, 0.0])),
		("blk.0.attn_output.weight", vec![4, 4], (0..16).map(|cell| if cell % 5 == 0 { 1.0 } else { 0.0 }).collect()),
		("output.weight", vec![4, 2], vec![0.0, 0.0, 1000.0, 0.0, 0.0, 0.0, -1000.0, 0.0]),
	]);
	const BASE: f64 = 10_000_000.0;
	const POSITIONS: usize = 711;
	let model = recipe.model().no(bias).embed(2, 4).fp(32).res([attn(1).fp(32).kv(1).fp(32).rope(neox, 4, BASE).fp(16)]).fp(32).layer(2).fp(32);
	let file = recipe.gguf(path.to_str().expect("rotary path is not UTF-8"));
	let ids = (0..POSITIONS).map(|position| u32::from(position == 0)).collect::<Vec<_>>();
	let got = file.place(&model, POSITIONS, &[]).prefill(&ids);
	let score = |distance: usize| (9.0 * ((distance as f64).cos() + (distance as f64 / BASE.sqrt()).cos())).exp();
	let want = 1000.0 * score(POSITIONS - 1) / (0..POSITIONS).map(score).sum::<f64>();
	let worst = worst_absolute(&got, &[want, -want]) / want;
	report.record("rotary_fp16_base", worst < 0.03, format!("produced={:?} expected={want:.6} relative_err={worst:.6} tolerance=0.03", got));
	assert!(worst < 0.03, "fp16 storage changed the rotary base: relative error {worst}");
}

/// A model of two blocks, a delta rule and an attention, with a draft head behind
/// them, and beside it a head on its own that shares the model's table. One lane
/// makes a qwen35 model; more make a qwen4exp model with gated lanes and experts.
///
/// Ids are one-hot over 32 channels, and the output scores id `i` by channel
/// `i - 1`, so the model counts up through 0..30 wherever its blocks add less than
/// the id itself. The heads read the hidden stream alone, moved up one channel:
/// the stream that gave the last id peaks one below it, so the first head expects
/// the count to go on. The other scores 30 and 31 by the sum of the stream and its
/// negative, one of which always wins, and the model has no weight for either.
fn write_draft_checkpoints(path: &Path, refused: &Path, lanes: usize) {
	const WIDTH: usize = 32;
	let stream = lanes * WIDTH;
	let mut seed = 17u32;
	let mut noise = |shape: &[usize], scale: f32| {
		let values = (0..shape.iter().product::<usize>()).map(|_| {
			seed = seed.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
			((seed >> 16) as f32 / 32768.0 - 1.0) * scale
		}).collect::<Vec<_>>();
		(shape.iter().map(|extent| *extent as u64).collect::<Vec<_>>(), values)
	};
	let filled = |shape: &[usize], value: f32| (shape.iter().map(|extent| *extent as u64).collect::<Vec<_>>(), vec![value; shape.iter().product()]);
	let placed = |shape: [usize; 2], one: &dyn Fn(usize, usize) -> f32| {
		(shape.map(|extent| extent as u64).to_vec(), (0..shape[0] * shape[1]).map(|cell| one(cell / shape[0], cell % shape[0])).collect::<Vec<_>>())
	};
	let same = |left: usize, right: usize| if left == right { 1.0 } else { 0.0 };
	let mut model = Vec::new();
	let mut head = Vec::new();
	for block in 0..3 {
		let draft = block == 2;
		let out = if draft { 0.0 } else { 0.1 };
		let mut tensors = if lanes == 1 {
			vec![
				("attn_norm.weight", filled(&[WIDTH], 1.0)),
				("post_attention_norm.weight", filled(&[WIDTH], 1.0)),
				("ffn_gate.weight", noise(&[WIDTH, 64], 0.3)),
				("ffn_up.weight", noise(&[WIDTH, 64], 0.3)),
				("ffn_down.weight", noise(&[64, WIDTH], out)),
			]
		} else {
			vec![
				("hc_attn_norm.weight", filled(&[stream], 1.0)),
				("hc_attn_down.weight", noise(&[stream, 4], 0.3)),
				("hc_attn_up.weight", noise(&[4, stream], 0.3)),
				("hc_attn_inject.weight", noise(&[stream, lanes], 0.1)),
				("hc_ffn_norm.weight", filled(&[stream], 1.0)),
				("hc_ffn_down.weight", noise(&[stream, 4], 0.3)),
				("hc_ffn_up.weight", noise(&[4, stream], 0.3)),
				("hc_ffn_inject.weight", noise(&[stream, lanes], 0.1)),
				("ffn_gate_inp.weight", noise(&[WIDTH, 4], 0.3)),
				("ffn_gate_exps.weight", noise(&[WIDTH, 32, 4], 0.3)),
				("ffn_up_exps.weight", noise(&[WIDTH, 32, 4], 0.3)),
				("ffn_down_exps.weight", noise(&[32, WIDTH, 4], out)),
				("ffn_gate_inp_shexp.weight", noise(&[WIDTH], 0.3)),
				("ffn_gate_shexp.weight", noise(&[WIDTH, 32], 0.3)),
				("ffn_up_shexp.weight", noise(&[WIDTH, 32], 0.3)),
				("ffn_down_shexp.weight", noise(&[32, WIDTH], out)),
			]
		};
		if block == 0 {
			tensors.extend([
				("ssm_alpha.weight", noise(&[WIDTH, 4], 0.3)),
				("ssm_beta.weight", noise(&[WIDTH, 4], 0.3)),
				("ssm_dt.bias", filled(&[4], 0.0)),
				("ssm_a", filled(&[4], -0.5)),
				("attn_qkv.weight", noise(&[WIDTH, 96], 0.3)),
				("ssm_conv1d.weight", noise(&[4, 96], 0.5)),
				("ssm_norm.weight", filled(&[8], 1.0)),
				("attn_gate.weight", noise(&[WIDTH, WIDTH], 0.3)),
				("ssm_out.weight", noise(&[WIDTH, WIDTH], out)),
			]);
		} else {
			tensors.extend([
				("attn_q.weight", noise(&[WIDTH, 64], 0.3)),
				("attn_k.weight", noise(&[WIDTH, 16], 0.3)),
				("attn_v.weight", noise(&[WIDTH, 16], 0.3)),
				("attn_output.weight", noise(&[WIDTH, WIDTH], out)),
				("attn_q_norm.weight", filled(&[8], 1.0)),
				("attn_k_norm.weight", filled(&[8], 1.0)),
			]);
		}
		if draft {
			tensors.extend([
				("nextn.enorm.weight", filled(&[WIDTH], 1.0)),
				("nextn.hnorm.weight", filled(&[stream], 1.0)),
				("nextn.eh_proj.weight", placed([2 * WIDTH, WIDTH], &|row, input| same(input, WIDTH + (row + WIDTH - 1) % WIDTH))),
			]);
			if lanes == 1 {
				tensors.push(("nextn.shared_head_norm.weight", filled(&[WIDTH], 1.0)));
			} else {
				tensors.extend([
					("nextn.hc_head_norm.weight", filled(&[stream], 1.0)),
					("nextn.hc_head_down.weight", noise(&[stream, 4], 0.3)),
					("nextn.hc_head_up.weight", filled(&[4, stream], 0.0)),
				]);
			}
		}
		for (name, (shape, values)) in tensors {
			let named = (format!("blk.{block}.{name}"), shape, values);
			if draft { head.push(named.clone()); }
			model.push(named);
		}
	}
	let mut ends = vec![
		("token_embd.weight", placed([WIDTH, WIDTH], &same)),
		("output.weight", placed([WIDTH, WIDTH], &|id, channel| if id < 30 { same(channel, (id + 29) % 30) } else { 0.0 })),
	];
	if lanes == 1 {
		ends.push(("output_norm.weight", filled(&[WIDTH], 1.0)));
	} else {
		ends.extend([("output_hc_norm.weight", filled(&[stream], 1.0)), ("output_hc_down.weight", noise(&[stream, 4], 0.3)), ("output_hc_up.weight", filled(&[4, stream], 0.0))]);
	}
	for (name, (shape, values)) in ends {
		model.push((name.to_owned(), shape, values));
	}
	let (shape, values) = placed([WIDTH, WIDTH], &|id, _| match id { 30 => 1.0, 31 => -1.0, _ => 0.0 });
	head.push(("blk.2.nextn.shared_head_head.weight".to_owned(), shape, values));
	let mut numbers = vec![
		("block_count", 3.0), ("nextn_predict_layers", 1.0), ("context_length", 256.0), ("embedding_length", 32.0), ("feed_forward_length", 64.0),
		("attention.head_count", 4.0), ("attention.head_count_kv", 2.0), ("attention.key_length", 8.0), ("attention.value_length", 8.0), ("attention.layer_norm_rms_epsilon", 1e-6),
		("rope.dimension_count", 8.0), ("rope.freq_base", 10000.5), ("full_attention_interval", 2.0),
		("ssm.conv_kernel", 4.0), ("ssm.state_size", 8.0), ("ssm.group_count", 4.0), ("ssm.time_step_rank", 4.0), ("ssm.inner_size", 32.0),
	];
	if lanes != 1 {
		numbers.extend([
			("hyper_connection.count", lanes as f64), ("hyper_connection.low_rank", 4.0), ("expert_count", 4.0), ("expert_used_count", 2.0),
			("expert_feed_forward_length", 32.0), ("expert_shared_feed_forward_length", 32.0), ("expert_gating_func", 1.0),
		]);
	}
	let architecture = if lanes == 1 { "qwen35" } else { "qwen4exp" };
	write_checkpoint(path, architecture, &numbers, model);
	write_checkpoint(refused, architecture, &numbers, head);
}

/// Drafts change how many windows a reply takes and nothing else: with a head that
/// is partly right and with one that is always refused, every id and logit is the
/// one the model gives alone.
fn draft_head(work: &Path, report: &mut Report, lanes: usize) {
	const POSITIONS: usize = 256;
	let (path, refused) = (work.join(format!("draft-{lanes}.gguf")), work.join(format!("draft-{lanes}-refused.gguf")));
	write_draft_checkpoints(&path, &refused, lanes);
	let data = recipe.data(path.to_str().expect("draft path is not UTF-8"));
	let bound = recipe.gguf(&path).model();
	let first = (0..150).map(|position| position * 7 % 30).collect::<Vec<u32>>();
	let requests = |placed: &Placed| {
		let greedy = |prompt: &[u32]| placed.decode(prompt, &mut recipe.sampler().temperature(0.0), &[], 40);
		// A prompt of more than one window, a message after its reply, a prompt that
		// leaves the first one early, and a sampled reply that ends at a stop id.
		let reply = greedy(&first);
		let longer = greedy(&[&reply.ids[..], &[3, 1, 4]].concat());
		let other = greedy(&[&first[..100], &[5, 9, 2]].concat());
		let sampled = placed.decode(&first, &mut recipe.sampler().temperature(1.0).seed(5), &[11], 40);
		[reply, longer, other, sampled]
	};
	let plain = requests(&recipe.infer().place(bound.model(), &data, POSITIONS, &[]));
	for (name, head) in [("draft_accepted", &path), ("draft_refused", &refused)] {
		let placed = recipe.infer().mtp(head).place(bound.model(), &data, POSITIONS, &[]);
		let memory = placed.memory().iter().map(|part| part.total().expect("the placed memory overflows")).sum::<usize>();
		let accounted = memory == placed.resident_bytes().iter().sum::<usize>();
		let replies = requests(&placed);
		let ids = plain.iter().zip(&replies).all(|(plain, reply)| plain.ids == reply.ids && plain.cached == reply.cached);
		let worst = plain.iter().zip(&replies).map(|(plain, reply)| worst_absolute(&reply.logits, &plain.logits)).fold(0.0, f64::max);
		let total = |count: fn(&MtpReport) -> usize| replies.iter().map(|reply| count(&reply.mtp)).sum::<usize>();
		let (drafted, accepted, verifications) = (total(|mtp| mtp.drafted), total(|mtp| mtp.accepted), total(|mtp| mtp.verifications));
		let counted = drafted != 0 && if name == "draft_refused" { accepted == 0 } else { accepted != 0 && accepted < drafted };
		let detail = format!("ids_equal={ids} worst_abs_logit={worst:.9} drafted={drafted} accepted={accepted} verifications={verifications} memory_accounted={accounted}");
		report.record(name, ids && worst < 1e-4 && counted && accounted, detail.clone());
		assert!(ids && worst < 1e-4 && counted && accounted, "{name}: {detail}");
	}
}

fn check_layer_norm(report: &mut Report, work: &Path) {
	for (name, scale, shift) in [
		("layer_norm_affine", true, true),
		("layer_norm_default_scale", false, true),
		("layer_norm_default_shift", true, false),
		("layer_norm_defaults", false, false),
	] {
		let path = work.join(format!("{name}.gguf"));
		write_layer_norm_checkpoint(&path, scale, shift);
		let file = Gguf::open(&path).expect("cannot open the layer normalization checkpoint");
		let model = recipe.model().no(bias).embed(3, 3).fp(32).norm(layer).fp(32).scale_from("output_norm.weight").layer(3).fp(32);
		let placed = file.place(&model, 1, &[]);
		let got = (0..3).flat_map(|position| placed.infer(&[position as f64])).collect::<Vec<_>>();
		let mut want = vec![0.0; 9];
		for (position, input) in [[1.0f64, 2.0, 4.0], [-2.0, 0.0, 3.0], [7.0, 7.0, 7.0]].into_iter().enumerate() {
			let mean = input.iter().sum::<f64>() / 3.0;
			let variance = input.iter().map(|value| (value - mean).powi(2)).sum::<f64>() / 3.0;
			for channel in 0..3 {
				let gamma = if scale { [2.0, -3.0, 0.5][channel] } else { 1.0 };
				let beta = if shift { [0.25, -0.5, 1.0][channel] } else { 0.0 };
				want[position * 3 + channel] = (input[channel] - mean) / (variance + 0.25).sqrt() * gamma + beta;
			}
		}
		let worst = worst_absolute(&got, &want);
		report.record(name, worst < 2e-6, format!("worst_abs_err={worst:.9} scale={scale} shift={shift} epsilon=0.25 positions=3"));
		let sequence = file.place(&model.last(), 3, &[]).infer(&[0.0, 1.0, 2.0]);
		let sequence_worst = worst_absolute(&sequence, &want[6..9]);
		report.record("layer_norm_sequence", sequence_worst < 2e-6, format!("worst_abs_err={sequence_worst:.9} scale={scale} shift={shift} positions=3"));
		let explicit = model.e(0.5);
		let got = file.place(&explicit, 1, &[]).infer(&[0.0]);
		let want = (1.0 - 7.0 / 3.0) / (14.0f64 / 9.0 + 0.5).sqrt() * if scale { 2.0 } else { 1.0 } + if shift { 0.25 } else { 0.0 };
		report.record("layer_norm_explicit_epsilon", (got[0] - want).abs() < 2e-6, format!("produced={:.9} expected={want:.9}", got[0]));
	}
	// With no other trainable block, only gamma and beta can fit these targets.
	for (name, gamma, beta) in [("layer_norm_train_scale", 2.0, 0.0), ("layer_norm_train_shift", 1.0, 0.75)] {
		let path = work.join(format!("{name}.csv"));
		let mut csv = "a,b,c,y0,y1,y2\n".to_owned();
		for row in 0..24 {
			let input = [row as f64 / 8.0, (row % 5) as f64 - 2.0, (row % 7) as f64 / 3.0];
			let mean = input.iter().sum::<f64>() / 3.0;
			let denominator = (input.iter().map(|value| (value - mean).powi(2)).sum::<f64>() / 3.0 + 0.25).sqrt();
			let target = input.map(|value| (value - mean) / denominator * gamma + beta);
			csv.push_str(&format!("{},{},{},{},{},{}\n", input[0], input[1], input[2], target[0], target[1], target[2]));
		}
		std::fs::write(&path, csv).expect("cannot write the affine training dataset");
		let data = recipe.data(path.to_str().unwrap()).target(["y0", "y1", "y2"]);
		let model = recipe.model().e(0.25).norm(layer).fp(32).loss(mse);
		let bundle = work.join(format!("{name}.ogdl"));
		let trained = recipe.train().seed(SEED).lr(0.03).stop(0.0).epochs(EPOCHS).save(&bundle).run(&model, &data);
		let persisted = recipe.predict(&bundle, &[0.0, -2.0, 0.0]);
		let denominator = (8.0f64 / 9.0 + 0.25).sqrt();
		let want = [2.0 / 3.0, -4.0 / 3.0, 2.0 / 3.0].map(|value| value / denominator * gamma + beta);
		let worst = worst_absolute(&persisted, &want);
		report.record(name, trained.final_loss() < 1e-5 && worst < 0.01, format!("initial_loss={:.9} final_loss={:.9} persisted_worst={worst:.9}", trained.initial_loss(), trained.final_loss()));
	}
}

/// A short convolution under the generated whole-row projection: 18 channels of
/// 13 positions feed 234 terms to one output. The lanes of a GPU workgroup share
/// those terms and exchange four partial sums, so the first loss changes as soon
/// as one of them runs apart from the others.
fn check_short_projection(report: &mut Report, work: &Path) {
	const ROWS: usize = 8;
	const FEATURES: usize = 20;
	let feature = |row: usize, column: usize| ((row * 7 + column * 3) % 11) as f64 / 11.0 - 0.4;
	let mut table = (0..FEATURES).map(|column| format!("f{column},")).collect::<String>() + "target\n";
	for row in 0..ROWS {
		let target = (0..FEATURES).map(|column| feature(row, column) * (column % 3) as f64).sum::<f64>() / FEATURES as f64;
		table.push_str(&(0..FEATURES).map(|column| format!("{},", feature(row, column))).collect::<String>());
		table.push_str(&format!("{target}\n"));
	}
	let source = work.join("projection.csv");
	std::fs::write(&source, table).expect("cannot write the projection rows");
	let data = recipe.data(source.to_str().expect("projection path is not UTF-8")).target("target");
	let model = recipe.model().conv(18, 8).fp(PRECISION_BITS).loss(mse);
	let bundle = work.join("projection.ogdl");
	let runs = (0..4).map(|_| recipe.train().seed(SEED).lr(0.0005).epochs(16).save(&bundle).run(&model, &data)).collect::<Vec<_>>();
	let bits = runs.iter().map(|run| (run.initial_loss().to_bits(), run.final_loss().to_bits(), prediction_bits(run.predictions()))).collect::<Vec<_>>();
	let repeats = bits.windows(2).all(|pair| pair[0] == pair[1]);
	let falls = runs[0].initial_loss().is_finite() && runs[0].final_loss() < runs[0].initial_loss();
	let trained = runs[0].predictions();
	assert_eq!(trained.len(), ROWS, "the projection did not produce one prediction per row");
	let reopened = (0..ROWS).map(|row| recipe.predict(&bundle, &(0..FEATURES).map(|column| feature(row, column)).collect::<Vec<_>>())[0]);
	let worst = worst_absolute(&sorted(reopened), &sorted(trained.iter().copied()));
	report.record(
		"short_projection",
		repeats && falls && worst < 1e-6,
		format!("runs={} equal={repeats} initial_loss={:.9} final_loss={:.9} reopened_worst_abs_err={worst:.9}", runs.len(), runs[0].initial_loss(), runs[0].final_loss()),
	);
}

/// Compare a public GPT-2 GGUF with teacher-forced CPU logits from llama.cpp b10705.
/// The reference stores GPTNORM1, four u32 counts (prompt, sequence, vocabulary,
/// steps), sequence u32 token IDs, then step-major fp32 logits, all little-endian.
fn check_gpt2_layer_norm(report: &mut Report) {
	let Some(path) = std::env::var_os("RECIPE_LAYER_NORM_GGUF") else { return };
	let reference = std::fs::read(environment("RECIPE_LAYER_NORM_REFERENCE")).expect("cannot read the GPT-2 reference");
	assert_eq!(&reference[..8], b"GPTNORM1");
	let count = |at| u32::from_le_bytes(reference[at..at + 4].try_into().unwrap()) as usize;
	let (prompt, length, vocabulary, steps) = (count(8), count(12), count(16), count(20));
	assert_eq!(length, prompt + steps - 1);
	assert_eq!(reference.len(), 24 + 4 * length + 4 * steps * vocabulary);
	let ids = (0..length).map(|position| count(24 + 4 * position)).collect::<Vec<_>>();
	let file = Gguf::open(Path::new(&path)).expect("cannot open the GPT-2 checkpoint");
	assert_eq!(file.value("general.architecture").unwrap().text(), Some("gpt2"));
	let integer = |key| file.value(key).unwrap().integer().unwrap() as usize;
	let (width, heads, hidden, blocks) = (integer("gpt2.embedding_length"), integer("gpt2.attention.head_count"), integer("gpt2.feed_forward_length"), integer("gpt2.block_count"));
	let mut used = std::collections::BTreeSet::new();
	let mut tensor = |name: &str| {
		used.insert(name.to_owned());
		file.tensor(name).unwrap_or_else(|| panic!("missing {name}")).clone()
	};
	let embedding = tensor("token_embd.weight");
	let positional = tensor("position_embd.weight");
	assert_eq!(embedding.shape, [width as u64, vocabulary as u64]);
	let mut plan = file.plan();
	let mut model = recipe.model();
	for block in 0..blocks {
		model = model.res([norm(layer).fp(32), attn(heads).kv(heads).fp(32).width(width / heads).fp(32)])
			.res([norm(layer).fp(32), layer(hidden).fp(32).gelu().fp(32), layer(width).fp(32)]);
		for stem in ["attn_norm", "attn_qkv", "attn_output", "ffn_norm", "ffn_up", "ffn_down"] {
			plan = plan.node(&[tensor(&format!("blk.{block}.{stem}.weight")), tensor(&format!("blk.{block}.{stem}.bias"))]);
		}
	}
	model = model.norm(layer).fp(32).layer(vocabulary).fp(32);
	plan = plan.node(&[tensor("output_norm.weight"), tensor("output_norm.bias")]);
	plan = if file.tensor("output.weight").is_some() { plan.node(&[tensor("output.weight")]) } else { plan.node(&[embedding.clone()]) };
	let unread = file.tensors().iter().filter(|tensor| !used.contains(&tensor.name)).map(|tensor| &tensor.name).collect::<Vec<_>>();
	assert!(unread.is_empty(), "unread {unread:?}");
	assert!(plan.defaulted().is_empty());
	// The public row lookup reads both embedding tables once. The compiled model
	// evaluates all teacher-forced positions in one forward, with no replay.
	let mut input = vec![0.0; width * length];
	for (position, id) in ids.iter().enumerate() {
		let token = file.row(&embedding, *id).unwrap();
		let position_values = file.row(&positional, position).unwrap();
		for channel in 0..width { input[channel * length + position] = f64::from(token[channel] as f32 + position_values[channel] as f32); }
	}
	let got = file.infer(&model, &plan, &input, width);
	assert_eq!(got.len(), length * vocabulary);
	let mut worst = 0.0f64;
	for step in 0..steps {
		let position = prompt - 1 + step;
		let at = 24 + 4 * length + 4 * step * vocabulary;
		let expected = reference[at..at + 4 * vocabulary].chunks_exact(4).map(|bytes| f64::from(f32::from_le_bytes(bytes.try_into().unwrap()))).collect::<Vec<_>>();
		assert!(expected.iter().all(|value| value.is_finite()));
		let range = expected.iter().copied().fold(f64::NEG_INFINITY, f64::max) - expected.iter().copied().fold(f64::INFINITY, f64::min);
		let error = expected.iter().enumerate().map(|(channel, value)| {
			let value = (got[channel * length + position] - value).abs();
			if value.is_finite() { value } else { f64::INFINITY }
		}).fold(0.0f64, f64::max) / range;
		worst = worst.max(error);
		println!("gpt2 step={step} position={position} max_error_of_range={error:.9}");
	}
	report.record("gpt2_layer_norm_logits", worst <= 0.1,
		format!("steps={steps} logits={} worst_error_of_range={worst:.9} tensors={} defaulted={:?} unread={unread:?}", steps * vocabulary, used.len(), plan.defaulted()));
}

/// Scores `ids` while `variable` names a reference file.
fn score_with(variable: &str, path: &Path, ids: &[u32], model: &Model, data: &Data) -> TextScore {
	// No Recipe worker runs between two scoring passes, so nothing reads the environment here.
	unsafe { std::env::set_var(variable, path); }
	let score = recipe.infer().score_ids(ids).run(model, data).score.expect("scoring returned no score");
	unsafe { std::env::remove_var(variable); }
	score
}

/// Writes a reference in the documented layout, as another program would.
fn write_reference(path: &Path, rows: &[[f64; 2]]) {
	let mut bytes = b"RCPREF01".to_vec();
	bytes.extend(1u32.to_le_bytes());
	bytes.extend(2u32.to_le_bytes());
	bytes.extend((rows.len() as u64).to_le_bytes());
	for (index, row) in rows.iter().enumerate() {
		bytes.extend((index as u64).to_le_bytes());
		bytes.extend(u32::from(row[1] > row[0]).to_le_bytes());
		row.iter().for_each(|value| bytes.extend(value.to_le_bytes()));
	}
	std::fs::write(path, bytes).expect("cannot write the reference");
}

/// A scored text spans several windows of positions. Every recorded row must hold the bits a
/// decode reaches step by step, and the comparison must report distances known in closed form.
fn check_logit_comparison(report: &mut Report, work: &Path, data: &Data, stepped: &Model, ids: &[u32], steps: &[Vec<f64>]) {
	let recorded = work.join("scored.bin");
	let first = score_with("RECIPE_REFERENCE_WRITE", &recorded, ids, stepped, data);
	let bytes = std::fs::read(&recorded).expect("the scoring pass recorded no reference");
	let rows = bytes[24..].chunks_exact(28).map(|row| row[12..].chunks_exact(8).map(|value| f64::from_le_bytes(value.try_into().expect("eight bytes"))).collect::<Vec<_>>()).collect::<Vec<_>>();
	let apart = rows.iter().zip(steps).filter(|(row, step)| prediction_bits(row) != prediction_bits(step)).count();
	let worst = rows.iter().zip(steps).map(|(row, step)| worst_absolute(row, step)).fold(0.0_f64, f64::max);
	report.record("score_windows_match_steps", rows.len() == steps.len() && apart == 0 && first.comparison.is_none(),
		format!("positions={} steps={} apart={apart} worst_abs_err={worst:.3e}", rows.len(), steps.len()));

	let second = score_with("RECIPE_REFERENCE", &recorded, ids, stepped, data);
	let compared = second.comparison.as_ref().expect("the scoring pass compared nothing");
	let identical = compared.positions.len() == steps.len() && compared.kl.max == 0.0 && compared.pearson.min == 1.0 && compared.spearman.min == 1.0
		&& compared.top1 == 1.0 && compared.top5 == 1.0 && compared.relative_max == 0.0 && compared.relative_p99 == 0.0 && compared.growth == 0.0
		&& compared.logprob == compared.reference_logprob && compared.logprob == second.logprob && compared.ok();
	report.record("logit_comparison_identical", identical, format!("kl={} pearson={} relative={} logprob={}", compared.kl.max, compared.pearson.min, compared.relative_max, compared.logprob));

	// The logits are half the embedded value x and its negative. A reference scaled by
	// 1 / (1 - 2q) puts each logit off by the share q of the reference's range.
	let model = recipe.model().no(bias).embed(2, 1).fp(64).layer(2).fp(64).scale(0.5).fp(64);
	let ids = (0..1101).map(|index| index % 2).collect::<Vec<u32>>();
	let last = (ids.len() - 2) as f64;
	for (name, low, high, bounded, flat) in [("logit_comparison_offset", 0.08, 0.08, true, true), ("logit_comparison_growth", 0.02, 0.08, true, false), ("logit_comparison_bound", 0.12, 0.12, false, true)] {
		let share = |position: usize| low + (high - low) * position as f64 / last;
		let half = |position: usize| f64::from(ids[position] + 1) / 2.0;
		let rows = (0..ids.len() - 1).map(|position| { let value = half(position) / (1.0 - 2.0 * share(position)); [value, -value] }).collect::<Vec<_>>();
		let path = work.join(format!("{name}.bin"));
		write_reference(&path, &rows);
		let score = score_with("RECIPE_REFERENCE", &path, &ids, &model, data);
		let compared = score.comparison.expect("the scoring pass compared nothing");
		let worst = compared.positions.iter().enumerate().map(|(position, delta)| {
			let (reference, run) = (1.0 / (1.0 + (-2.0 * rows[position][0]).exp()), 1.0 / (1.0 + (-2.0 * half(position)).exp()));
			let kl = reference * (reference / run).ln() + (1.0 - reference) * ((1.0 - reference) / (1.0 - run)).ln();
			(delta.kl - kl).abs().max((delta.max_relative - share(position)).abs())
		}).fold(0.0_f64, f64::max);
		let missed = [!bounded, !flat].into_iter().filter(|missed| *missed).count();
		let exact = worst < 1e-12 && (compared.growth - (high - low)).abs() < 1e-9 && compared.top1 == 1.0 && 1.0 - compared.pearson.min < 1e-12;
		report.record(name, exact && compared.failures.len() == missed && compared.ok() == (missed == 0),
			format!("positions={} worst_abs_err={worst:.3e} growth={:.9} failures={:?}", compared.positions.len(), compared.growth, compared.failures));
	}
}

fn main() {
	let root = PathBuf::from(environment("RECIPE_SUITE_ROOT"));
	let work = PathBuf::from(environment("RECIPE_SUITE_WORK"));
	let evidence = PathBuf::from(environment("RECIPE_EVIDENCE"));
	std::fs::create_dir_all(&work).expect("cannot create the suite work directory");
	let trace_path = std::env::var_os("RECIPE_TRACE_PATH").map(PathBuf::from).unwrap_or_else(|| work.join("phases.log"));
	// Set the log destination before Recipe starts any workers.
	unsafe { std::env::set_var("RECIPE_TRACE_PATH", &trace_path); }
	let linear_source = root.join("data/linear.csv");
	let multi_source = root.join("data/multi.csv");
	let mut report = Report { checks: Vec::new() };
	// Select the LayerNorm group while keeping the checks on the public API.
	if let Ok(group) = std::env::var("RECIPE_SUITE_GROUP") && matches!(group.as_str(), "layer-norm" | "gpt2") {
		if group == "layer-norm" { check_layer_norm(&mut report, &work); }
		else { assert!(std::env::var_os("RECIPE_LAYER_NORM_GGUF").is_some(), "the GPT-2 group requires RECIPE_LAYER_NORM_GGUF"); }
		check_gpt2_layer_norm(&mut report);
		let failed = report.checks.iter().filter(|check| !check.passed).map(|check| check.name).collect::<Vec<_>>();
		write_document(&evidence, &format!("{{\"schema\":\"recipe-layer-norm/1\",\"executed\":{},\"failed\":{}}}", report.checks.len(), failed.len()));
		assert!(failed.is_empty(), "layer normalization checks failed: {failed:?}");
		println!("LAYER NORM PASS executed={}", report.checks.len());
		return;
	}
	if std::env::args().any(|argument| argument == "--split") {
		decode_split(&work, std::env::args().any(|argument| argument == "capped"));
		return;
	}
	if std::env::args().len() == 1 {
		std::process::Command::new("bash").arg(".github/run/measure.sh").status().expect("cannot start the measurement");
	}
	script_dependencies(&work, &mut report);

	// Each process describes one GGUF model. Isolate these fixtures from the stepper below.
	if std::env::args().any(|argument| argument == "--rotary-base") { return rotary_base(&work, &mut report); }
	if std::env::args().any(|argument| argument == "--draft-head") { return draft_head(&work, &mut report, 1); }
	if std::env::args().any(|argument| argument == "--draft-lanes") { return draft_head(&work, &mut report, 2); }
	if let Some(attention_mode) = std::env::args().find(|argument| matches!(argument.as_str(), "--attention" | "--attention-rescale")) {
		let rescaling = attention_mode == "--attention-rescale";
		let positions = if rescaling { 2 } else { 4096 };
		let attention = work.join("attention.gguf");
		write_stepper_checkpoint(&attention, positions, if rescaling { 1.0 } else { 0.0 }, 1.0);
		let attention_model = recipe.model().no(bias).embed(2, 1).fp(32).res([attn(1).fp(32).kv(1).fp(16)]).fp(32).layer(2).fp(32);
		let attention_file = recipe.gguf(attention.to_str().expect("attention path is not UTF-8"));
		let attention_placed = attention_file.place(&attention_model, positions as usize, &[]);
		if rescaling {
			// Scores 2 and 4 raise the maximum after accumulating a nonzero value.
			let whole = attention_placed.prefill(&[0, 1]);
			attention_placed.prefill(&[0]);
			let stepped = attention_placed.step(1);
			let expected = 2.0 + (1.0 + 2.0 * 2.0_f64.exp()) / (1.0 + 2.0_f64.exp());
			let worst = worst_absolute(&whole, &[expected, -expected]).max(worst_absolute(&stepped, &[expected, -expected]));
			report.record("attention_fp16_kv_wide_rescale", worst < 1e-6, format!("scores=2,4 worst_abs_err={worst:.9} tolerance=0.000001"));
			assert!(worst < 1e-6, "fp16 KV storage rounded the attention value rescale: {worst}");
		} else {
			// Uniform attention averages alternating values 1 and 2; the residual adds the last input.
			let ids: Vec<u32> = (0..4096).map(|position| (position % 2) as u32).collect();
			let whole = attention_placed.prefill(&ids);
			let prefix = attention_placed.prefill(&ids[..4094]);
			let odd = attention_placed.step(0);
			let even = attention_placed.step(1);
			let expected_odd = (2048.0 + 2047.0 * 2.0) / 4095.0;
			let worst = worst_absolute(&whole, &[3.5, -3.5]).max(worst_absolute(&prefix, &[3.5, -3.5]))
				.max(worst_absolute(&odd, &[1.0 + expected_odd, -1.0 - expected_odd])).max(worst_absolute(&even, &[3.5, -3.5]));
			report.record("attention_fp16_kv_wide_sum", worst < 1e-6, format!("positions=4096 worst_abs_err={worst:.9} tolerance=0.000001"));
			assert!(worst < 1e-6, "fp16 KV storage rounded the attention value sum: {worst}");
		}
		return;
	}
	for (mode, config, name) in [
		("--attention", None, "attention_fp16_kv_wide_sum"),
		("--attention-rescale", None, "attention_fp16_kv_wide_rescale"),
		("--attention", Some("llamacpp"), "attention_online_fp16_kv_wide_sum"),
		("--attention-rescale", Some("llamacpp"), "attention_online_fp16_kv_wide_rescale"),
		("--rotary-base", None, "rotary_chain_fp16_base"),
		("--rotary-base", Some("check64"), "rotary_direct_fp16_base"),
		("--draft-head", None, "draft_head"),
		("--draft-lanes", None, "draft_head_lanes"),
	] {
		let mut attention_command = std::process::Command::new(std::env::current_exe().expect("cannot locate the suite"));
		attention_command.arg(mode);
		if let Some(config) = config { attention_command.env("RECIPE_CONFIG", config); }
		let attention_check = attention_command.output().expect("cannot execute attention check");
		report.record(name, attention_check.status.success(), String::from_utf8_lossy(&attention_check.stdout).trim().to_owned());
		assert!(attention_check.status.success(), "{name} failed: {}", String::from_utf8_lossy(&attention_check.stderr));
	}

	// 1. A linear model recovers an exact linear relationship, checked against
	//    the closed form rather than against a recorded value.
	let linear = recipe.data(linear_source.to_str().expect("linear path is not UTF-8")).target("target");
	let model = recipe.model().layer(1).fp(PRECISION_BITS).loss(mse);
	let bundle = work.join("linear.ogdl");
	let training = recipe.train().seed(SEED).lr(RATE).epochs(EPOCHS).save(&bundle);
	let training = if std::env::var_os("RECIPE_SUITE_PROGRESS").is_some() { training.log([Epoch, Loss, debug]) } else { training };
	let trained = training.run(&model, &linear);
	let device = trained.memory.first().and_then(|line| line.split_whitespace().next()).expect("training reported no device memory");
	println!("suite device {device}");
	assert_eq!(trained.predictions().len(), LINEAR_ROWS, "linear.csv did not produce one prediction per row");
	let worst = worst_absolute(&sorted(trained.predictions().iter().copied()), &sorted(linear_targets()));
	report.record("linear_closed_form", worst <= CLOSED_FORM_TOLERANCE, format!("worst_abs_err={worst:.9} tolerance={CLOSED_FORM_TOLERANCE}"));
	report.record("linear_converged", trained.final_loss() < CONVERGED_LOSS, format!("final_loss={:.9} threshold={CONVERGED_LOSS}", trained.final_loss()));

	// 2. Backward and optimizer execution: the loss must actually fall.
	let improved = trained.final_loss() < trained.initial_loss() && trained.initial_loss().is_finite();
	report.record("optimizer_progress", improved, format!("initial_loss={:.9} final_loss={:.9}", trained.initial_loss(), trained.final_loss()));

	// 3. A reduction across three features with mixed signs, again against the
	//    closed form.
	let multi = recipe.data(multi_source.to_str().expect("multi path is not UTF-8")).target("target");
	let multi_model = recipe.model().layer(1).fp(PRECISION_BITS).loss(mse);
	let multi_trained = recipe.train().seed(SEED).lr(RATE).epochs(EPOCHS).run(&multi_model, &multi);
	assert_eq!(multi_trained.predictions().len(), MULTI_ROWS, "multi.csv did not produce one prediction per row");
	let multi_worst = worst_absolute(&sorted(multi_trained.predictions().iter().copied()), &sorted(multi_targets()));
	report.record("multi_feature_reduction", multi_worst <= CLOSED_FORM_TOLERANCE, format!("worst_abs_err={multi_worst:.9} rows={MULTI_ROWS} features={}", MULTI_WEIGHTS.len()));

	// 4. The same seed must reproduce the report bits and tile on the same backend.
	let first = recipe.train().seed(SEED).lr(RATE).epochs(120).run(&model, &linear);
	let second = recipe.train().seed(SEED).lr(RATE).epochs(120).run(&model, &linear);
	let first_tile = first.tile();
	let second_tile = second.tile();
	let predictions_identical = prediction_bits(first.predictions()) == prediction_bits(second.predictions());
	let identical = first.initial_loss().to_bits() == second.initial_loss().to_bits()
		&& first.final_loss().to_bits() == second.final_loss().to_bits()
		&& predictions_identical
		&& first_tile == second_tile
		&& nonzero_tile(first_tile);
	report.record(
		"determinism",
		identical,
		format!(
			"first_bits={:016x} second_bits={:016x} initial_bits={:016x}/{:016x} prediction_bits_equal={} tile={:?}/{:?}",
			first.final_loss().to_bits(),
			second.final_loss().to_bits(),
			first.initial_loss().to_bits(),
			second.initial_loss().to_bits(),
			predictions_identical,
			first_tile,
			second_tile,
		),
	);
	check_short_projection(&mut report, &work);

	// 5. Persistence: a resumed run starts from the state training saved, and
	//    inference reads the bundle without rewriting it.
	let saved = std::fs::read(&bundle).expect("training did not save a bundle");
	assert!(!saved.is_empty(), "training saved an empty bundle");
	let resumed = recipe.train().seed(SEED).lr(RATE).epochs(60).resume(&bundle).save(&bundle).run(&model, &linear);
	let resumed_bytes = std::fs::read(&bundle).expect("resume did not save a bundle");
	let trained_tile = trained.tile();
	let resumed_tile = resumed.tile();
	let resume_predictions_match = prediction_bits(resumed.initial_predictions()) == prediction_bits(trained.predictions());
	let resume_matches = resumed.initial_loss().is_finite()
		&& resumed.initial_loss().to_bits() == trained.final_loss().to_bits()
		&& resume_predictions_match
		&& !resumed_bytes.is_empty()
		&& trained_tile == resumed_tile
		&& nonzero_tile(trained_tile);
	report.record(
		"persistence_resume",
		resume_matches,
		format!(
			"resume_initial_loss={:.9} bundle_bytes={} resume_initial_bits={:016x} trained_final_bits={:016x} prediction_bits_equal={} tile={:?}/{:?}",
			resumed.initial_loss(),
			resumed_bytes.len(),
			resumed.initial_loss().to_bits(),
			trained.final_loss().to_bits(),
			resume_predictions_match,
			trained_tile,
			resumed_tile,
		),
	);

	// 6. Inference through the persisted bundle, point by point against the
	//    closed form, and the bundle must be unchanged afterwards.
	let mut inference_worst = 0.0_f64;
	let mut points = Vec::new();
	for point in [-4.0, -1.5, 0.0, 2.0, 5.25] {
		let produced = recipe.predict(&bundle, &[point]);
		assert_eq!(produced.len(), 1, "inference returned {} values for one input", produced.len());
		let want = LINEAR_SLOPE * point + LINEAR_INTERCEPT;
		inference_worst = inference_worst.max((produced[0] - want).abs());
		points.push(format!("{{\"input\":{point},\"produced\":{:.9},\"expected\":{want:.9}}}", produced[0]));
	}
	let after = std::fs::read(&bundle).expect("inference removed the bundle");
	report.record("inference_closed_form", inference_worst <= CLOSED_FORM_TOLERANCE, format!("worst_abs_err={inference_worst:.9} tolerance={CLOSED_FORM_TOLERANCE}"));
	report.record("inference_is_read_only", after == resumed_bytes, format!("bundle_bytes_before={} bundle_bytes_after={}", resumed_bytes.len(), after.len()));

	// 7. Narrow precisions: gradients near the bottom of the fp16 range must
	//    survive, and a saved bundle must resume from exactly the state it left,
	//    at every precision family the bundle stores.
	let small_source = root.join("data/small.csv");
	let small = recipe.data(small_source.to_str().expect("small path is not UTF-8")).target("target");
	let narrow = [
		("narrow_fp16", recipe.model().layer(1).fp(16).loss(mse)),
		("narrow_bf16", recipe.model().layer(1).bf(16).loss(mse)),
	];
	for (name, narrow_model) in &narrow {
		let saved = work.join(format!("{name}.ogdl"));
		let run = recipe.train().seed(SEED).lr(RATE).epochs(EPOCHS).save(&saved).run(narrow_model, &small);
		let worst = worst_absolute(&sorted(run.predictions().iter().copied()), &sorted(small_targets())) / NARROW_SCALE;
		let resumed = recipe.train().seed(SEED).lr(RATE).epochs(10).resume(&saved).save(&saved).run(narrow_model, &small);
		let resumes = resumed.initial_loss().is_finite() && resumed.initial_loss() <= 2.0 * run.final_loss();
		report.record(*name, worst <= NARROW_TOLERANCE && resumes, format!("worst_abs_err_in_y={worst:.9} tolerance={NARROW_TOLERANCE} resumes={resumes} final_loss={:.9e} resume_initial_loss={:.9e}", run.final_loss(), resumed.initial_loss()));
	}

	// 8. A per-layer embedding stepper: a whole sequence, a prefill, and a
	//    prefill followed by single steps must produce the same logits bits.
	let stepper = work.join("stepper.gguf");
	write_stepper_checkpoint(&stepper, 160, 0.0, 0.0);
	let score_model = recipe.model().no(bias).embed(2, 1).fp(64).layer(2).fp(64).scale(100.0).fp(64);
	let score_data = recipe.data(stepper.to_str().expect("score path is not UTF-8"));
	let scored = recipe.infer().score_ids([0, 1, 0, 1]).run(&score_model, &score_data);
	let score = scored.score.as_ref().expect("scoring returned no score");
	let expected = [-200.0, 0.0, -200.0];
	let token_error = worst_absolute(&score.tokens.iter().map(|token| token.logprob).collect::<Vec<_>>(), &expected);
	let words_sum = score.words.iter().map(|word| word.logprob).sum::<f64>();
	let underflows = (-200.0_f32).exp() == 0.0 && score.tokens[0].logprob.is_finite();
	let metadata = score.tokens.iter().map(|token| (token.id, token.piece.as_str(), token.rank)).collect::<Vec<_>>() == [(1, "b", 2), (0, "a", 1), (1, "b", 2)];
	let word = score.words.len() == 1 && score.words[0].text == "abab" && score.words[0].tokens == 3;
	let aggregate = score.logprob == -400.0 && words_sum == score.logprob && score.perplexity == (400.0_f64 / 3.0).exp();
	report.record("teacher_forced_score", token_error < 1e-12 && metadata && word && aggregate && underflows && scored.requests == 0,
		format!("tokens={} max_logprob_error={token_error:.3e} word_sum={words_sum} f32_underflow={underflows} requests={}", score.tokens.len(), scored.requests));
	let without_bos = recipe.infer().score_ids([1, 0, 1]).run(&score_model, &score_data).score.expect("token ids without BOS could not be scored");
	let without_bos_ok = without_bos.tokens.len() == 2 && without_bos.tokens[0].id == 0 && without_bos.tokens[1].id == 1 && without_bos.logprob == -200.0;
	report.record("score_ids_without_bos", without_bos_ok, format!("tokens={} logprob={}", without_bos.tokens.len(), without_bos.logprob));
	let grouped = TextScore::from_logits(&[100.0, 200.0, 100.0, 0.0, -100.0, -200.0, -100.0, 0.0], 2, 4,
		&[vec![0], vec![1, 0], vec![1]], |ids| ids.iter().map(|id| if *id == 0 { 'a' } else { 'b' }).collect()).expect("word groups could not be scored");
	let grouped_ok = grouped.words.len() == 2 && grouped.words[0].text == "ba" && grouped.words[0].tokens == 2 && grouped.words[0].logprob == -200.0
		&& grouped.words[1].text == "b" && grouped.words[1].tokens == 1 && grouped.words[1].logprob == -200.0 && grouped.logprob == -400.0;
	report.record("score_word_groups", grouped_ok, format!("words={} logprob={}", grouped.words.len(), grouped.logprob));
	let offset_score = TextScore::from_logits(&[1e16; 6], 2, 3, &[vec![0, 1, 0]], |_| String::new()).expect("constant logits could not be scored");
	let offset_error = offset_score.tokens.iter().map(|token| (token.logprob + 2.0_f64.ln()).abs()).fold(0.0_f64, f64::max);
	report.record("score_logit_offset", offset_error == 0.0, format!("offset=1e16 max_logprob_error={offset_error:.3e}"));
	let dimensions = TextScore::from_logits(&[], usize::MAX, 2, &[vec![0, 1]], |_| String::new()).is_err();
	let invalid_id = TextScore::from_logits(&[0.0; 4], 2, 2, &[vec![2, 0]], |_| String::new()).is_err();
	report.record("score_invalid_input", dimensions && invalid_id, format!("dimension_overflow={dimensions} invalid_first_id={invalid_id}"));
	let file = recipe.gguf(stepper.to_str().expect("stepper path is not UTF-8"));
	let table = file.ngram();
	let gate = layer(1).fp(64).silu().fp(64);
	let up = layer(1).fp(64);
	let embedding_math = PleMath {
		key_norm: BlockNormalization::Rms,
		query_norm: BlockNormalization::Rms,
		output_norm: BlockNormalization::Rms,
		gate: PleGate::signed_root_sigmoid(1e-6, true),
		convolution: Activation::Silu,
	};
	let stream = recipe.model().no(bias).embed(2, 1).fp(64).ple(&table).ple_math(embedding_math).fp(64);
	let stepped_model = stream.res([attn(1).fp(64)]).fp(64).res([(gate * up).fp(64), layer(1).fp(64)]).fp(64).layer(2).fp(64);
	let placed = file.place(&stepped_model, 160, &[]);
	let memory = placed.memory();
	let memory_total: usize = memory.iter().map(|row| row.total().expect("invalid placement memory total")).sum();
	let resident_total: usize = placed.resident_bytes().iter().sum();
	report.record("placed_memory_matches_resident", memory_total == resident_total, format!("memory_bytes={memory_total} resident_bytes={resident_total} devices={}", placed.resident_bytes().len()));
	if let Ok(expected) = std::env::var("RECIPE_SUITE_EXCHANGE_BYTES") {
		let expected: usize = expected.parse().expect("RECIPE_SUITE_EXCHANGE_BYTES is not an unsigned integer");
		let matches = memory.first().zip(memory.get(1)).is_some_and(|(owner, peer)| {
			owner.values == peer.values + expected && owner.total().unwrap() == peer.total().unwrap() + expected
		});
		report.record("placed_exchange_bytes", matches, format!("expected_bytes={expected} values={:?} resident_bytes={:?}", memory.iter().map(|row| row.values).collect::<Vec<_>>(), placed.resident_bytes()));
	}
	let ids: Vec<u32> = (0..160).map(|index| (index % 2) as u32).collect();
	let whole = placed.infer(&ids.iter().map(|id| f64::from(*id)).collect::<Vec<_>>());
	let direct = placed.prefill(&ids[..13]);
	let prefix = placed.prefill(&ids[..12]);
	let prefix_then_step = placed.step(ids[12]);
	let mut splits_match = prediction_bits(&direct) == prediction_bits(&prefix_then_step) && prediction_bits(&direct) != prediction_bits(&prefix);
	for split in [1usize, 2, 4, 8, 16, 32, 64, 128] {
		let mut logits = placed.prefill(&ids[..split]);
		for id in &ids[split..] {
			logits = placed.step(*id);
		}
		splits_match &= prediction_bits(&logits) == prediction_bits(&whole);
	}
	report.record("ple_prefill_steps_match_whole", splits_match && whole.iter().all(|value| value.is_finite()), format!("positions=160 logits={}", whole.len()));
	let mut steps = vec![placed.prefill(&ids[..1])];
	steps.extend(ids[1..159].iter().map(|id| placed.step(*id)));
	check_logit_comparison(&mut report, &work, &score_data, &stepped_model, &ids, &steps);


	// 9. A gated delta model trains at each precision: it is not refused, its loss is finite and falls,
	//    and the same seed repeats the report bits.
	for (name, bits) in [("delta_fp32", 32_u8), ("delta_fp16", 16_u8)] {
		let delta = recipe.model().layer(32).fp(bits).delta(1, 2).fp(bits).keys(1, 32).values(32).delta_norms(l2, rms).delta_activations(Activation::Silu, Activation::Sigmoid).delta_gates(Activation::Softplus, Activation::Sigmoid).layer(1).fp(bits).loss(mse);
		let first = recipe.train().seed(SEED).lr(DELTA_RATE).epochs(DELTA_EPOCHS).run(&delta, &multi);
		let second = recipe.train().seed(SEED).lr(DELTA_RATE).epochs(DELTA_EPOCHS).run(&delta, &multi);
		let falls = first.initial_loss().is_finite() && first.final_loss().is_finite() && first.final_loss() < first.initial_loss();
		let repeats = first.initial_loss().to_bits() == second.initial_loss().to_bits() && first.final_loss().to_bits() == second.final_loss().to_bits() && prediction_bits(first.predictions()) == prediction_bits(second.predictions());
		report.record(name, falls && repeats, format!("initial_loss={:.9} final_loss={:.9} final_bits={:016x} repeats={repeats}", first.initial_loss(), first.final_loss(), first.final_loss().to_bits()));
	}

	check_layer_norm(&mut report, &work);
	check_gpt2_layer_norm(&mut report);
	if device.ends_with(":cpu") { check_split(&mut report, &work); }

	// The shared device-clock writer must preserve full-window and step outputs.
	let _ = recipe.infer().log([debug]);
	let traced = file.place(&stepped_model, 160, &[]);
	let traced_whole = traced.infer(&ids.iter().map(|id| f64::from(*id)).collect::<Vec<_>>());
	traced.prefill(&ids[..159]);
	let traced_step = traced.step(ids[159]);
	let unchanged = prediction_bits(&traced_whole) == prediction_bits(&whole) && prediction_bits(&traced_step) == prediction_bits(&whole);
	let trace = std::fs::read_to_string(&trace_path).expect("traced placement did not write its log");
	let window = trace.lines().rev().find(|line| line.starts_with("range window ") && line.contains("positions=159..160"));
	let seconds = window.and_then(|line| line.split_whitespace().find_map(|field| field.strip_prefix("window_seconds=")?.parse::<f64>().ok()));
	let clocks = trace.lines().rev().find(|line| line.starts_with("clocks window 159..160 "));
	let stamps = clocks.map(|line| line.split_whitespace().filter(|field| field.starts_with('n') && field.contains(':')).collect::<Vec<_>>()).unwrap_or_default();
	let measured = !stamps.is_empty() && stamps.iter().all(|field| field.split_once(':').is_some_and(|(_, ticks)| ticks.parse::<u64>().is_ok()))
		&& seconds.is_some_and(|seconds| seconds.is_finite() && seconds > 0.0) && window.is_some_and(|line| line.contains("device=")) && clocks.is_some_and(|line| line.contains("device="));
	report.record("traced_window_and_step", unchanged && measured, format!("output_bits_equal={unchanged} node_clocks={} window_seconds={seconds:?}", stamps.len()));
	report.record("single_device_has_no_exchange", !trace.lines().any(|line| line.starts_with("exchange phase ")), "ordinary placement has no exchange phase records".to_owned());

	let failed: Vec<&str> = report.checks.iter().filter(|check| !check.passed).map(|check| check.name).collect();
	let body = report
		.checks
		.iter()
		.map(|check| format!("{{\"name\":\"{}\",\"passed\":{},\"detail\":\"{}\"}}", check.name, check.passed, escape(&check.detail)))
		.collect::<Vec<_>>()
		.join(",");
	let document = format!(
		"{{\"schema\":\"recipe-runtime-suite/1\",\"executed\":{},\"failed\":{},\"linear\":{{\"rows\":{LINEAR_ROWS},\"initial_loss\":{:.9},\"final_loss\":{:.9},\"initial_loss_bits\":\"{:016x}\",\"final_loss_bits\":\"{:016x}\"}},\"multi\":{{\"rows\":{MULTI_ROWS},\"final_loss\":{:.9}}},\"inference\":[{}],\"checks\":[{body}]}}",
		report.checks.len(),
		failed.len(),
		trained.initial_loss(),
		trained.final_loss(),
		trained.initial_loss().to_bits(),
		trained.final_loss().to_bits(),
		multi_trained.final_loss(),
		points.join(","),
	);
	write_document(&evidence, &document);
	println!("suite executed={} failed={}", report.checks.len(), failed.len());
	assert!(failed.is_empty(), "runtime suite checks failed: {}", failed.join(", "));
	println!("SUITE PASS executed={}", report.checks.len());
}

fn write_document(path: &Path, document: &str) {
	if let Some(parent) = path.parent() {
		std::fs::create_dir_all(parent).expect("cannot create the evidence directory");
	}
	std::fs::write(path, document).unwrap_or_else(|error| panic!("cannot write {}: {error}", path.display()));
}
