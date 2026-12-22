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
fn write_split_checkpoint(path: &Path, width: usize, hidden: usize, vocabulary: usize) {
	// The codes' root mean square is near 73.
	let shift = |columns: usize| (73.0 * (columns as f64).sqrt()).log2().round() as u16;
	let tensors = [
		("token_embd.weight", width, vocabulary, 6u16),
		("blk.0.attn_q.weight", width, width, shift(width)),
		("blk.0.attn_k.weight", width, width, shift(width)),
		("blk.0.attn_v.weight", width, width, shift(width)),
		("blk.0.attn_output.weight", width, width, shift(width)),
		("blk.0.ffn_gate.weight", width, hidden, shift(width)),
		("blk.0.ffn_up.weight", width, hidden, shift(width)),
		("blk.0.ffn_down.weight", hidden, width, shift(hidden)),
		("output.weight", width, vocabulary, shift(width)),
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

fn split_model() -> Model {
	let gate = layer(SPLIT_HIDDEN).fp(32).silu().fp(32);
	let up = layer(SPLIT_HIDDEN).fp(32);
	recipe.model().no(bias).embed(SPLIT_VOCABULARY, SPLIT_WIDTH).fp(32).res([attn(1).fp(32)]).fp(32)
		.res([(gate * up).fp(32), layer(SPLIT_WIDTH).fp(32)]).fp(32).layer(SPLIT_VOCABULARY).fp(32)
}

/// Decodes the split model greedily on the selected dies, its head bare or
/// under a soft cap, writes every step's logits, and prints the ids and the
/// bytes one token moves between the dies.
fn decode_split(work: &Path, capped: bool) {
	let file = Gguf::open(&work.join("split.gguf")).expect("cannot open the split checkpoint");
	let model = split_model();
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
/// each die sends the others its part of the feed-forward's sum. The head's rows
/// stay where they are: the machine alone reads them.
fn check_split(report: &mut Report, work: &Path) {
	write_split_checkpoint(&work.join("split.gguf"), SPLIT_WIDTH, SPLIT_HIDDEN, SPLIT_VOCABULARY);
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
			let expected = dies * (dies - 1) * SPLIT_WIDTH * 4;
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

/// A model whose attention is wide enough to be split as well. A token then
/// crosses between the dies three times: the rows of the queries, keys and
/// values, the rows of the attention's output, and the feed-forward's sum.
const WIDE_WIDTH: usize = 4096;
const WIDE_HIDDEN: usize = 1024;
const WIDE_VOCABULARY: usize = 256;
/// More than the 128 positions one window holds.
const WIDE_PROMPT: usize = 130;
const WIDE_STEPS: usize = 200;

/// Decodes one sequence of the wide model twice on the selected dies, writes
/// the logits of every step, and prints whether the second pass gave the same
/// bits, whether the memory report counts what the dies hold, and the bytes one
/// token moves between them.
fn decode_wide(work: &Path) {
	let file = Gguf::open(&work.join("wide.gguf")).expect("cannot open the wide checkpoint");
	let gate = layer(WIDE_HIDDEN).fp(32).silu().fp(32);
	let up = layer(WIDE_HIDDEN).fp(32);
	let model = recipe.model().no(bias).embed(WIDE_VOCABULARY, WIDE_WIDTH).fp(32).res([attn(1).fp(32)]).fp(32)
		.res([(gate * up).fp(32), layer(WIDE_WIDTH).fp(32)]).fp(32).layer(WIDE_VOCABULARY).fp(32);
	let placed = file.place(&model, WIDE_PROMPT + WIDE_STEPS, &[]);
	let ids = (0..WIDE_PROMPT + WIDE_STEPS).map(|index| (index * 37 % WIDE_VOCABULARY) as u32).collect::<Vec<_>>();
	let pass = || {
		let mut logits = placed.prefill(&ids[..WIDE_PROMPT]);
		for id in &ids[WIDE_PROMPT..] {
			logits.extend(placed.step(*id));
		}
		logits
	};
	let (first, second) = (pass(), pass());
	let held: usize = placed.memory().iter().map(|row| row.total().expect("invalid placement memory total")).sum();
	let dies = placed.resident_bytes().len();
	std::fs::write(work.join(format!("wide-{dies}.bin")), first.iter().flat_map(|logit| logit.to_le_bytes()).collect::<Vec<_>>()).expect("cannot write the wide logits");
	println!("{} {} {}", prediction_bits(&first) == prediction_bits(&second), held == placed.resident_bytes().iter().sum::<usize>(), placed.moved_bytes());
}

/// Dies that run at the same time give the logits of the first one alone, at every
/// one of some hundred windows, and the same bits when they run again.
fn check_wide(report: &mut Report, work: &Path, one: &str, splits: &[(&'static str, &str)]) {
	write_split_checkpoint(&work.join("wide.gguf"), WIDE_WIDTH, WIDE_HIDDEN, WIDE_VOCABULARY);
	let decode = |devices: &str| {
		let output = std::process::Command::new(std::env::current_exe().expect("cannot locate the suite")).arg("--wide")
			.env("RECIPE_DEVICE", devices).output().expect("cannot execute the wide decode");
		assert!(output.status.success(), "the wide decode on {devices} failed: {}", String::from_utf8_lossy(&output.stderr));
		let text = String::from_utf8_lossy(&output.stdout).into_owned();
		let line = text.lines().last().expect("the wide decode printed nothing").split(' ').map(str::to_owned).collect::<Vec<_>>();
		let logits = std::fs::read(work.join(format!("wide-{}.bin", devices.split('.').count()))).expect("cannot read the wide logits");
		(line, logits.chunks_exact(8).map(|value| f64::from_le_bytes(value.try_into().unwrap())).collect::<Vec<_>>())
	};
	let (_, whole) = decode(one);
	let range = whole.iter().copied().fold(f64::MIN, f64::max) - whole.iter().copied().fold(f64::MAX, f64::min);
	for &(name, devices) in splits {
		let (line, logits) = decode(devices);
		let dies = devices.split('.').count();
		// Each die sends its rows of four widths, and its whole part of the sum, to every other.
		let expected = (dies - 1) * (4 + dies) * WIDE_WIDTH * 4;
		let worst = worst_absolute(&logits, &whole);
		let moved = line[2].parse::<usize>().expect("the wide decode printed no byte count");
		report.record(name, worst < range * 1e-3 && line[0] == "true" && line[1] == "true" && moved == expected,
			format!("logits={} worst_abs_err={worst:.9} logit_range={range:.6} second_pass_same_bits={} memory_matches={} moved_bytes={moved} expected_bytes={expected}", logits.len(), line[0], line[1]));
	}
	std::fs::remove_file(work.join("wide.gguf")).expect("cannot remove the wide checkpoint");
}

fn embedding_math() -> PleMath {
	PleMath {
		key_norm: BlockNormalization::Rms,
		query_norm: BlockNormalization::Rms,
		output_norm: BlockNormalization::Rms,
		gate: PleGate::signed_root_sigmoid(1e-6, true),
		convolution: Activation::Silu,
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

/// The expert model the dies are checked with: a block of four routed experts and
/// a block of one gated feed-forward, each behind an attention. One token reads
/// more than 8 MiB of either, so a split over dies cuts both. The feed-forward is
/// 163 blocks of 32 wide, so neither two nor three dies take equal shares of it.
const DIE_WIDTH: usize = 512;
const DIE_VOCABULARY: usize = 256;
const DIE_EXPERTS: usize = 4;
const DIE_ROUTED: usize = 2;
const DIE_EXPERT_HIDDEN: usize = 3072;
const DIE_HIDDEN: usize = 163 * 32;
const DIE_PROMPT: u32 = 24;
const DIE_STEPS: usize = 16;

/// The model, its last feed-forward in fp32 or, as the tables of llama.cpp have
/// it, in int8 sums over the same Q8_0 blocks.
fn die_model(int8: bool) -> Model {
	let sum = |width: usize| if int8 { layer(width).int(8) } else { layer(width).fp(32) };
	let experts = recipe.model().gguf_moe(DIE_EXPERTS, DIE_ROUTED, DIE_EXPERT_HIDDEN, Activation::Silu, Scoring::Softmax, true, SharedExpert::None, 1.0, false).fp(32);
	let gate = sum(DIE_HIDDEN).silu().fp(32);
	recipe.model().no(bias).embed(DIE_VOCABULARY, DIE_WIDTH).fp(32)
		.res([norm(rms).fp(32), attn(4).fp(32)]).fp(32)
		.res([norm(rms).fp(32), experts.into()]).fp(32)
		.res([norm(rms).fp(32), attn(4).fp(32)]).fp(32)
		.res([norm(rms).fp(32), (gate * sum(DIE_HIDDEN)).fp(32), sum(DIE_WIDTH)]).fp(32)
		.norm(rms).fp(32).layer(DIE_VOCABULARY).fp(32)
}

/// Q8_0 matrices of seeded codes under one block scale, and fp32 normalization scales.
fn write_die_checkpoint(path: &Path) {
	let (width, vocabulary, experts) = (DIE_WIDTH as u64, DIE_VOCABULARY as u64, DIE_EXPERTS as u64);
	let (routed, hidden) = (DIE_EXPERT_HIDDEN as u64, DIE_HIDDEN as u64);
	let mut tensors = vec![("token_embd.weight".to_owned(), vec![width, vocabulary]), ("output_norm.weight".to_owned(), vec![width]), ("output.weight".to_owned(), vec![width, vocabulary])];
	for block in 0..2 {
		tensors.extend(["attn_q", "attn_k", "attn_v", "attn_output"].map(|name| (format!("blk.{block}.{name}.weight"), vec![width, width])));
		tensors.extend(["attn_norm", "ffn_norm"].map(|name| (format!("blk.{block}.{name}.weight"), vec![width])));
	}
	for (name, shape) in [
		("blk.0.ffn_gate_inp.weight", vec![width, experts]),
		("blk.0.ffn_gate_exps.weight", vec![width, routed, experts]),
		("blk.0.ffn_up_exps.weight", vec![width, routed, experts]),
		("blk.0.ffn_down_exps.weight", vec![routed, width, experts]),
		("blk.1.ffn_gate.weight", vec![width, hidden]),
		("blk.1.ffn_up.weight", vec![width, hidden]),
		("blk.1.ffn_down.weight", vec![hidden, width]),
	] { tensors.push((name.to_owned(), shape)); }
	let mut out = b"GGUF".to_vec();
	out.extend_from_slice(&3u32.to_le_bytes());
	out.extend_from_slice(&(tensors.len() as u64).to_le_bytes());
	out.extend_from_slice(&1u64.to_le_bytes());
	gguf_text(&mut out, "general.architecture");
	out.extend_from_slice(&8u32.to_le_bytes());
	gguf_text(&mut out, "llama");
	let (mut data, mut state) = (Vec::new(), 0x2545_F491_4F6C_DD1D_u64);
	let mut random = || {
		state ^= state << 13;
		state ^= state >> 7;
		state ^= state << 17;
		state.to_le_bytes()
	};
	for (name, shape) in &tensors {
		let kind = if shape.len() == 1 { 0u32 } else { 8 };
		gguf_text(&mut out, name);
		out.extend_from_slice(&(shape.len() as u32).to_le_bytes());
		for dimension in shape { out.extend_from_slice(&dimension.to_le_bytes()); }
		out.extend_from_slice(&kind.to_le_bytes());
		out.extend_from_slice(&(data.len() as u64).to_le_bytes());
		let count = shape.iter().product::<u64>();
		if kind == 0 {
			for index in 0..count { data.extend_from_slice(&(1.0 + (index % 7) as f32 / 16.0).to_le_bytes()); }
		} else {
			// Codes from -64 to 63 under the fp16 scale 0.0012: values near
			// 1 / sqrt(512), a unit gain at this width.
			for _ in 0..count / 32 {
				data.extend_from_slice(&0x14EAu16.to_le_bytes());
				for _ in 0..4 { data.extend_from_slice(&random().map(|byte| ((byte & 127) as i8 - 64) as u8)); }
			}
		}
		while data.len() % 32 != 0 { data.push(0); }
	}
	while out.len() % 32 != 0 { out.push(0); }
	out.extend(data);
	std::fs::write(path, out).expect("cannot write the expert checkpoint");
}

/// Decodes the expert model greedily on the selected devices: one line of the
/// ids it chose, then a line of logit bits for every step.
fn decode_dies(work: &Path) {
	let file = Gguf::open(&work.join("dies.gguf")).expect("cannot open the expert checkpoint");
	let placed = file.place(&die_model(std::env::var_os("RECIPE_SUITE_DIES_INT8").is_some()), 64, &[]);
	let prompt = (0..DIE_PROMPT).map(|index| (index * 37 + 11) % DIE_VOCABULARY as u32).collect::<Vec<_>>();
	let (mut ids, mut rows, mut logits) = (Vec::new(), String::new(), placed.prefill(&prompt));
	for _ in 0..DIE_STEPS {
		let last = &logits[logits.len() - DIE_VOCABULARY..];
		rows.push_str(&last.iter().map(|value| format!("{:016x}", value.to_bits())).collect::<Vec<_>>().join(" "));
		rows.push('\n');
		let id = last.iter().enumerate().max_by(|left, right| left.1.total_cmp(right.1)).map_or(0, |(id, _)| id as u32);
		ids.push(id.to_string());
		logits = placed.step(id);
	}
	std::fs::write(environment("RECIPE_SUITE_DIES"), format!("{}\n{rows}", ids.join(" "))).expect("cannot write the decode of the dies");
}

/// How a program stopped: the message of its panic or its last line, and its status.
fn stopped(output: &std::process::Output) -> String {
	let text = String::from_utf8_lossy(&output.stderr);
	let mut lines = text.lines();
	let said = lines.by_ref().find(|line| line.contains(" panicked at ")).and_then(|_| lines.next()).or_else(|| text.lines().last()).unwrap_or_default();
	format!("{said} ({})", output.status)
}

/// The processor plays two and three dies, each with the program of its own graph,
/// and decodes the ids one die decodes. An export writes the programs of two.
fn check_dies(report: &mut Report, root: &Path, work: &Path) {
	write_die_checkpoint(&work.join("dies.gguf"));
	let run = |devices: &str, int8: bool| {
		let path = work.join(format!("dies-{devices}-{int8}.txt"));
		std::fs::remove_file(&path).ok();
		let mut command = std::process::Command::new(std::env::current_exe().expect("cannot locate the suite"));
		command.env("RECIPE_SUITE_GROUP", "decode-dies").env("RECIPE_SUITE_DIES", &path).env("RECIPE_DEVICE", devices);
		if int8 { command.env("RECIPE_SUITE_DIES_INT8", "1"); }
		let output = command.output().expect("cannot run the dies");
		let text = std::fs::read_to_string(&path).unwrap_or_default();
		let mut lines = text.lines();
		let ids = lines.next().unwrap_or_default().to_owned();
		let logits = lines.flat_map(str::split_whitespace).map(|bits| f64::from_bits(u64::from_str_radix(bits, 16).expect("a logit is not hexadecimal"))).collect::<Vec<_>>();
		(ids, logits, if output.status.success() { "ended".to_owned() } else { stopped(&output) })
	};
	let whole = [run("cpu", false), run("cpu", true)];
	for (name, devices, int8) in [("two_dies_decode_alike", "cpu.cpu", false), ("three_dies_decode_alike", "cpu.cpu.cpu", false), ("two_dies_decode_int8_alike", "cpu.cpu", true)] {
		let one = &whole[usize::from(int8)];
		let range = one.1.iter().copied().fold(f64::NEG_INFINITY, f64::max) - one.1.iter().copied().fold(f64::INFINITY, f64::min);
		let split = run(devices, int8);
		let complete = one.1.len() == DIE_STEPS * DIE_VOCABULARY && one.1.len() == split.1.len();
		let worst = if complete { worst_absolute(&split.1, &one.1) } else { f64::INFINITY };
		report.record(name, complete && one.0 == split.0 && worst <= range * 1e-3,
			format!("steps={DIE_STEPS} worst_abs_err={worst:.3e} logit_range={range:.3} one=[{}] {} split=[{}] {}", one.0, one.2, split.0, split.2));
	}

	let script = work.join("dies.rs");
	std::fs::copy(root.join("suite.rs"), &script).expect("cannot copy the suite");
	let output = std::process::Command::new(environment("RECIPE_BINARY")).arg(&script).args(["--device", "cpu.cpu", "export"]).env("RECIPE_SUITE_GROUP", "decode-dies").output().expect("cannot export the dies");
	let tables = [0, 1].map(|die| std::fs::read_to_string(work.join(format!("dies.die{die}.cpu.tsv"))).unwrap_or_default());
	let programs = [0, 1].iter().all(|die| std::fs::read_to_string(work.join(format!("dies.die{die}.cpu.ll"))).is_ok_and(|ir| ir.contains("@recipe_model_forward")));
	let count = |table: &str, operation: &str| table.lines().filter(|line| line.split('\t').nth(1) == Some(operation)).count();
	// The parts one die computes a share of: rows of a matrix, or its inputs.
	let shares = tables[0].lines().skip(1).filter_map(|line| {
		let fields = line.split('\t').collect::<Vec<_>>();
		(!matches!(fields[1], "Send" | "Recv") && (fields[10] != "all" || fields[11] != "all")).then(|| format!("{}:{}/{}", fields[1], fields[10], fields[11]))
	}).collect::<Vec<_>>();
	let cut = ["ExpertOut:", "Contraction:"].iter().all(|operation| shares.iter().any(|share| share.starts_with(operation)));
	let nodes = |operation: &str| tables.iter().map(|table| count(table, operation)).sum::<usize>();
	let (sent, received) = (nodes("Send"), nodes("Recv"));
	report.record("dies_export", output.status.success() && programs && cut && sent == received && sent != 0 && tables[0] != tables[1],
		format!("exit_code={:?} nodes={:?} shares=[{}] sent={sent} received={received} {}", output.status.code(), tables.each_ref().map(|table| table.lines().count().saturating_sub(1)), shares.join(" "), stopped(&output)));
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
	let mut out = b"GGUF".to_vec();
	out.extend_from_slice(&3u32.to_le_bytes());
	out.extend_from_slice(&(tensors.len() as u64).to_le_bytes());
	out.extend_from_slice(&2u64.to_le_bytes());
	gguf_text(&mut out, "general.architecture");
	out.extend_from_slice(&8u32.to_le_bytes());
	gguf_text(&mut out, "llama");
	gguf_text(&mut out, "llama.attention.layer_norm_epsilon");
	out.extend_from_slice(&12u32.to_le_bytes());
	out.extend_from_slice(&0.25f64.to_le_bytes());
	let mut data = Vec::new();
	for (name, shape, values) in tensors {
		gguf_text(&mut out, name);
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

/// Four value heads over two key heads. A GGUF repeats its key heads as a whole,
/// so a file that stores the heads 0, 1, 0, 1 means the same model, and one that
/// stores 0, 0, 1, 1 means another.
fn delta_key_heads(work: &Path, report: &mut Report) {
	let mut state = 17_u32;
	let mut fill = |count: usize| {
		(0..count).map(|_| {
			state = state.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
			(state >> 8) as f32 / (1_u32 << 22) as f32 - 2.0
		}).collect::<Vec<_>>()
	};
	let (embedding, output) = (fill(12), fill(12));
	let (queries, keys, values) = ([fill(8), fill(8)], [fill(8), fill(8)], fill(32));
	let (alpha, beta, gate, out) = (fill(16), fill(16), fill(32), fill(32));
	let logits = |name: &str, order: &[usize]| {
		let path = work.join(format!("{name}.gguf"));
		let stored = |heads: &[Vec<f32>; 2]| order.iter().flat_map(|head| heads[*head].clone()).collect::<Vec<_>>();
		let channels = 4 * order.len() + 8;
		write_dense_checkpoint(&path, vec![
			("token_embd.weight", vec![4, 3], embedding.clone()),
			("blk.0.ssm_alpha.weight", vec![4, 4], alpha.clone()),
			("blk.0.ssm_beta.weight", vec![4, 4], beta.clone()),
			("blk.0.ssm_a", vec![4], vec![-0.5, -1.0, -1.5, -2.0]),
			("blk.0.attn_qkv.weight", vec![4, channels as u64], [stored(&queries), stored(&keys), values.clone()].concat()),
			("blk.0.ssm_conv1d.weight", vec![2, channels as u64], [0.25_f32, 0.75].repeat(channels)),
			("blk.0.ssm_norm.weight", vec![2], vec![1.0, 1.0]),
			("blk.0.attn_gate.weight", vec![4, 8], gate.clone()),
			("blk.0.ssm_out.weight", vec![8, 4], out.clone()),
			("output.weight", vec![4, 3], output.clone()),
		]);
		let delta = recipe.model().delta(4, 2).fp(32).keys(order.len(), 2).values(2).delta_norms(l2, rms)
			.delta_activations(Activation::Silu, Activation::Sigmoid).delta_gates(Activation::Softplus, Activation::Sigmoid);
		let model = recipe.model().no(bias).embed(3, 4).fp(32).res([Block::from(delta)]).fp(32).layer(3).fp(32);
		Gguf::open(&path).expect("cannot open the delta checkpoint").place(&model, 5, &[]).prefill(&[0, 1, 2, 1, 0])
	};
	let shared = logits("delta_shared", &[0, 1]);
	let (same, other) = (worst_absolute(&shared, &logits("delta_repeated", &[0, 1, 0, 1])), worst_absolute(&shared, &logits("delta_grouped", &[0, 0, 1, 1])));
	report.record("delta_key_head_order", same < 1e-5 && other > 1e-2, format!("repeated_abs_err={same:.3e} grouped_abs_err={other:.3e} logits={shared:?}"));
	assert!(same < 1e-5 && other > 1e-2, "value heads read the wrong key heads: repeated {same}, grouped {other}");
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

/// Uniform scores make a sliding layer the mean of the values its window holds, so every logit is arithmetic.
/// With `train` the same layer is trained over a longer sequence, which the reverse pass refuses.
fn check_attention_window(report: &mut Report, work: &Path, train: bool) {
	let path = work.join("attention-window.gguf");
	write_stepper_checkpoint(&path, 8, 0.0, 1.0);
	let path = path.to_str().expect("the window checkpoint path is not UTF-8");
	let model = |window| recipe.model().no(bias).embed(2, 1).fp(32).res([attn(1).fp(32).kv(1).fp(16).window(window)]).fp(32).layer(2).fp(32);
	if train {
		let table = work.join("attention-window.csv");
		std::fs::write(&table, "token_0,token_1,token_2,next_0,next_1\n0,1,0,1,0\n1,0,1,0,1\n").expect("cannot write the window dataset");
		let data = recipe.data([path, table.to_str().expect("the window dataset path is not UTF-8")]).target(["next_0", "next_1"]);
		recipe.train().seed(SEED).lr(RATE).epochs(1).run(&model(2).last().loss(mse), &data);
		return;
	}
	let file = recipe.gguf(path);
	let ids = [1_u32, 1, 1, 0, 0, 1, 0, 1];
	for window in [0_usize, 1, 3, 8] {
		let placed = file.place(&model(window), ids.len(), &[]);
		// The residual adds the last value to the mean. A result that is no number orders above every error.
		let error = |got: Vec<f64>, count: usize| {
			let seen = &ids[if window == 0 { 0 } else { count.saturating_sub(window) }..count];
			let output = seen.iter().map(|id| f64::from(*id) + 1.0).sum::<f64>() / seen.len() as f64 + f64::from(ids[count - 1]) + 1.0;
			assert_eq!(got.len(), 2, "the window model has two logits");
			[(got[0] - output).abs(), (got[1] + output).abs()].into_iter().max_by(f64::total_cmp).unwrap()
		};
		let mut errors = (1..=ids.len()).map(|count| error(placed.prefill(&ids[..count]), count)).collect::<Vec<_>>();
		placed.prefill(&ids[..1]);
		errors.extend((2..=ids.len()).map(|count| error(placed.step(ids[count - 1]), count)));
		let worst = errors.into_iter().max_by(f64::total_cmp).unwrap();
		report.record("attention_window", worst < 1e-6, format!("window={window} positions={} worst_abs_err={worst:.9} tolerance=0.000001", ids.len()));
		assert!(worst < 1e-6, "a window of {window} positions gave another mean: {worst}");
	}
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

const HELD_ROWS: usize = 4;
/// Two tables of 64 MiB each: large enough that a call can be stopped while it loads them.
const HELD_WIDTH: usize = 1 << 22;

/// `factor` scales the second table, so every factor is another content with another output.
#[cfg(target_os = "linux")]
fn write_held_checkpoint(path: &Path, factor: f32) {
	let table = |step: usize, factor: f32| (0..HELD_ROWS).flat_map(|row| {
		let pattern = (0..64).map(|column| (((column * 5 + row * step) % 13) as f32 - 5.0) / 8.0 * factor).collect::<Vec<_>>();
		pattern.repeat(HELD_WIDTH / 64)
	}).collect::<Vec<f32>>();
	let shape = vec![HELD_WIDTH as u64, HELD_ROWS as u64];
	write_dense_checkpoint(path, vec![("token_embd.weight", shape.clone(), table(11, 1.0)), ("output.weight", shape, table(3, factor))]);
}

/// One call of the weight holder check, `--weights PATH VARIANT [hold]`: it prints its
/// process, what its weights cost, and a digest of the bits of its output. With `hold` it keeps its
/// placement until a line arrives, and computes once more.
#[cfg(target_os = "linux")]
fn place_held_weights() {
	let arguments = std::env::args().collect::<Vec<_>>();
	println!("process {}", std::process::id());
	let file = recipe.gguf(&arguments[2]);
	let model = recipe.model().no(bias).embed(HELD_ROWS, HELD_WIDTH).fp(32);
	let (model, rows) = match arguments[3].as_str() {
		"scaled" => (model.layer(HELD_ROWS).fp(32).scale(2.0).fp(32), HELD_ROWS),
		"narrow" => (model.layer(HELD_ROWS).fp(16), HELD_ROWS),
		"divided" => (split_model(), HELD_ROWS),
		"lookup" => (recipe.model().no(bias).embed(2, 1).fp(64).ple(&file.ngram()).ple_math(embedding_math()).fp(64).layer(2).fp(64), 2),
		_ => (model.layer(HELD_ROWS).fp(32), HELD_ROWS),
	};
	let placed = file.place(&model, 1, &[]);
	let compute = || {
		let output = (0..rows).flat_map(|row| placed.infer(&[row as f64])).collect::<Vec<_>>();
		println!("output {:016x}", prediction_bits(&output).iter().fold(0xcbf2_9ce4_8422_2325_u64, |digest, bits| (digest ^ bits).wrapping_mul(0x100_0000_01b3)));
	};
	for weights in placed.residency() {
		println!("weights {} {} {} {} {}", weights.outcome, weights.identity, weights.holder_pid, weights.read_bytes + weights.converted_bytes + weights.uploaded_bytes, weights.released);
	}
	compute();
	if arguments.get(4).is_some() {
		std::io::stdin().read_line(&mut String::new()).expect("cannot read the line that ends the hold");
		compute();
	}
}

/// What one ended call printed. The weights of several devices count as one: their
/// identities are joined, and their bytes added.
#[cfg(target_os = "linux")]
#[derive(Debug, Default, PartialEq)]
struct HeldResult {
	outcome: String,
	identity: String,
	holder: i32,
	moved: usize,
	released: usize,
	outputs: Vec<String>,
	succeeded: bool,
	errors: String,
}
#[cfg(target_os = "linux")]
impl HeldResult {
	fn of(output: &std::process::Output) -> Self {
		let mut result = Self { succeeded: output.status.success(), errors: String::from_utf8_lossy(&output.stderr).trim().to_owned(), ..Self::default() };
		for line in String::from_utf8_lossy(&output.stdout).lines() {
			match line.split(' ').collect::<Vec<_>>().as_slice() {
				["weights", outcome, identity, holder, moved, released] => {
					if !result.outcome.is_empty() { result.identity.push('+'); }
					result.outcome = if result.outcome.is_empty() || result.outcome == *outcome { (*outcome).to_owned() } else { "mixed".to_owned() };
					result.identity.push_str(identity);
					result.holder = holder.parse().unwrap();
					result.moved += moved.parse::<usize>().unwrap();
					result.released += released.parse::<usize>().unwrap();
				}
				["output", bits] => result.outputs.push((*bits).to_owned()),
				_ => {}
			}
		}
		result
	}
	/// The call took the buffer `identity` and moved no byte of the weights.
	fn reused(&self, identity: &str, output: &str) -> bool {
		self.succeeded && self.outcome == "reused" && self.identity == identity && self.moved == 0 && self.outputs.iter().all(|bits| bits == output) && !self.outputs.is_empty()
	}
	fn created(&self, output: &str) -> bool {
		self.succeeded && self.outcome == "created" && self.moved != 0 && self.outputs.iter().all(|bits| bits == output) && !self.outputs.is_empty()
	}
	fn summary(&self) -> String {
		format!("{} {} moved_bytes={} outputs={}{}{}", self.outcome, self.identity, self.moved, self.outputs.len(), if self.errors.is_empty() { "" } else { " errors=" }, self.errors.lines().filter(|line| line.contains("holder") || !self.succeeded).collect::<Vec<_>>().join(" "))
	}
}

/// The calls of one user directory. Each has a weight holder of its own, so the check
/// touches no weights that are resident for anyone else.
#[cfg(target_os = "linux")]
struct HeldHome(PathBuf);
#[cfg(target_os = "linux")]
impl HeldHome {
	fn new(path: PathBuf) -> Self {
		std::fs::create_dir_all(&path).expect("cannot create the directory of the weight holder check");
		Self(path)
	}
	fn command(&self, program: &Path, ttl: Option<u64>) -> std::process::Command {
		let mut command = std::process::Command::new(program);
		command.env("HOME", &self.0).env_remove("RECIPE_TTL").stdin(std::process::Stdio::piped()).stdout(std::process::Stdio::piped()).stderr(std::process::Stdio::piped());
		if let Some(ttl) = ttl { command.env("RECIPE_TTL", ttl.to_string()); }
		command
	}
	fn start(&self, ttl: Option<u64>, path: &Path, variant: &str, hold: bool) -> std::process::Child {
		let mut command = self.command(&std::env::current_exe().expect("cannot locate the suite"), ttl);
		command.arg("--weights").arg(path).arg(variant).args(hold.then_some("hold"));
		command.spawn().expect("cannot start a call of the weight holder check")
	}
	fn call(&self, ttl: Option<u64>, path: &Path, variant: &str) -> HeldResult {
		held_result(self.start(ttl, path, variant, false))
	}
	/// One request to the holder of this directory, or nothing when none runs.
	fn ask(&self, request: &str) -> Option<String> {
		use std::io::{BufRead, Write};
		let mut stream = std::os::unix::net::UnixStream::connect(self.socket()?).ok()?;
		stream.write_all(format!("{request}\n").as_bytes()).ok()?;
		let mut answer = String::new();
		std::io::BufReader::new(stream).read_line(&mut answer).ok()?;
		Some(answer.trim_end().to_owned())
	}
	fn socket(&self) -> Option<PathBuf> {
		std::fs::read_dir(self.0.join(".cache/recipe/retained")).ok()?.flatten().map(|entry| entry.path()).find(|path| path.extension().is_some_and(|extension| extension == "sock"))
	}
	/// The bytes the holder keeps in all.
	fn resident(&self) -> u64 {
		self.ask("recipe-weights-1 resident -").and_then(|answer| answer.split(' ').nth(1)?.parse().ok()).unwrap_or(0)
	}
	/// The connections the holder has open.
	fn connections(&self) -> usize {
		let Some(socket) = self.socket() else { return 0 };
		let socket = socket.display().to_string();
		std::fs::read_to_string("/proc/net/unix").unwrap_or_default().lines().filter(|line| line.ends_with(&socket) && line.split_whitespace().nth(5) == Some("03")).count()
	}
}
#[cfg(target_os = "linux")]
fn held_result(call: std::process::Child) -> HeldResult {
	HeldResult::of(&call.wait_with_output().expect("cannot read a call of the weight holder check"))
}
/// Reads what a call prints until it has computed once.
#[cfg(target_os = "linux")]
fn held_first_output(call: &mut std::process::Child) -> String {
	use std::io::Read;
	let (mut text, mut byte) = (String::new(), [0]);
	let output = call.stdout.as_mut().expect("the output of the call is piped");
	while !(text.ends_with('\n') && text.lines().last().is_some_and(|line| line.starts_with("output "))) && output.read(&mut byte).expect("cannot read the call") == 1 {
		text.push(char::from(byte[0]));
	}
	text
}
#[cfg(target_os = "linux")]
fn held_signal(process: i32, signal: i32) {
	// Zero and negative numbers name groups of processes, the suite's own among them.
	assert!(process > 0, "a call named no process to signal");
	unsafe extern "C" { fn kill(process: i32, signal: i32) -> i32; }
	assert_eq!(unsafe { kill(process, signal) }, 0, "cannot signal process {process}");
}
/// Waits until `condition` holds, for at most `seconds`.
#[cfg(target_os = "linux")]
fn held_until(seconds: f64, mut condition: impl FnMut() -> bool) -> bool {
	let started = std::time::Instant::now();
	while started.elapsed().as_secs_f64() < seconds {
		if condition() { return true; }
		std::thread::sleep(std::time::Duration::from_millis(1));
	}
	false
}

/// Weights and a lookup table that stay for good, with `--ttl forever`: neither a killed
/// call nor the signals that end a session take them away.
#[cfg(target_os = "linux")]
fn check_lasting_weights(report: &mut Report, work: &Path) {
	const KILL: i32 = 9;
	let home = HeldHome::new(work.join("held-forever"));
	let path = work.join("held-lookup.gguf");
	write_stepper_checkpoint(&path, 1, 0.0, 0.0);
	let start = |hold: bool| {
		let mut command = home.command(&std::env::current_exe().expect("cannot locate the suite"), None);
		command.env("RECIPE_TTL", "forever").arg("--weights").arg(&path).arg("lookup").args(hold.then_some("hold"));
		command.spawn().expect("cannot start a call with a lasting lease")
	};
	let alone = home.call(None, &path, "lookup");
	assert!(alone.succeeded && alone.outputs.len() == 1, "a call without a TTL failed: {alone:?}");
	let output = alone.outputs[0].clone();
	let created = held_result(start(false));
	let mut killed = start(true);
	held_first_output(&mut killed);
	held_signal(killed.id() as i32, KILL);
	killed.wait().expect("cannot collect the killed call");
	for hangup_interrupt_terminate in [1, 2, 15] { held_signal(created.holder, hangup_interrupt_terminate); }
	let after = held_result(start(false));
	report.record("weights_and_tables_stay_for_good", created.created(&output) && created.identity.split('+').count() == 2 && after.reused(&created.identity, &output) && after.holder == created.holder,
		format!("first: {}; after a killed call and three signals: {}", created.summary(), after.summary()));
	held_signal(created.holder, KILL);
}

/// Weights that stay between calls with `--ttl`. Every call is a process of its own, and
/// its output is compared with that of a call without a TTL, which loads for itself.
#[cfg(target_os = "linux")]
fn check_weight_holder(report: &mut Report, work: &Path, suite: &Path) {
	const KILL: i32 = 9;
	const STOP: i32 = 19;
	let home = HeldHome::new(work.join("held"));
	let checkpoint = |factor: f32| {
		let path = work.join(format!("held-{factor}.gguf"));
		write_held_checkpoint(&path, factor);
		path
	};
	let alone = |path: &Path, variant: &str| {
		let result = home.call(None, path, variant);
		assert!(result.succeeded && result.outcome == "private" && result.outputs.len() == 1, "a call without a TTL failed: {result:?}");
		result.outputs[0].clone()
	};

	// The lease of a minute runs beside the other cases.
	let first = checkpoint(1.0);
	let (plain, scaled, narrow) = (alone(&first, "plain"), alone(&first, "scaled"), alone(&first, "narrow"));
	let minute = HeldHome::new(work.join("held-minute"));
	let expiring = minute.call(Some(1), &first, "plain");
	let ended = std::time::Instant::now();
	let kept = minute.resident();

	// Two calls through the installed launcher, one after the other.
	let launched = || {
		let mut command = home.command(Path::new(&environment("RECIPE_BINARY")), None);
		// Another home directory must not hide the toolchain that builds the script.
		for (name, directory) in [("RUSTUP_HOME", ".rustup"), ("CARGO_HOME", ".cargo")] {
			if std::env::var_os(name).is_none() && let Some(home) = std::env::var_os("HOME") { command.env(name, PathBuf::from(home).join(directory)); }
		}
		command.arg("run").arg(suite).args(["--ttl", "30", "--", "--weights"]).arg(&first).arg("plain");
		held_result(command.spawn().expect("cannot start the launcher"))
	};
	let (created, reused) = (launched(), launched());
	report.record("weights_stay_between_calls", created.created(&plain) && reused.reused(&created.identity, &plain), format!("first: {}; second: {}", created.summary(), reused.summary()));

	let other = home.call(Some(30), &first, "scaled");
	report.record("weights_stay_for_another_kernel", scaled != plain && other.reused(&created.identity, &scaled), other.summary());
	let layout = home.call(Some(30), &first, "narrow");
	report.record("another_layout_loads_its_own_weights", layout.created(&narrow) && layout.identity != created.identity, layout.summary());

	// A runner that is killed leaves the weights to the next one.
	let mut killed = home.start(Some(30), &first, "plain", true);
	held_first_output(&mut killed);
	held_signal(killed.id() as i32, KILL);
	killed.wait().expect("cannot collect the killed call");
	let after = home.call(Some(30), &first, "plain");
	report.record("weights_survive_a_killed_call", after.reused(&created.identity, &plain), after.summary());

	// The same path with other content: the earlier weights go, and the new ones are loaded.
	write_held_checkpoint(&first, 2.0);
	let changed = alone(&first, "plain");
	let content = home.call(Some(30), &first, "plain");
	report.record("changed_content_replaces_the_weights", changed != plain && content.created(&changed) && content.released == 2, format!("{} released={}", content.summary(), content.released));

	// Two calls at once: one loads, the other waits for it.
	let second = checkpoint(3.0);
	let output = alone(&second, "plain");
	let pair = [home.start(Some(30), &second, "plain", false), home.start(Some(30), &second, "plain", false)].map(held_result);
	let loader = pair.iter().position(|result| result.outcome == "created").unwrap_or(0);
	report.record("two_calls_at_once_load_once", pair[loader].created(&output) && pair[1 - loader].reused(&pair[loader].identity, &output), format!("one: {}; other: {}", pair[0].summary(), pair[1].summary()));
	let shared = pair[loader].identity.clone();

	// The call that loads is stopped halfway and killed while another waits for it.
	let third = checkpoint(4.0);
	let output_third = alone(&third, "plain");
	let before = home.resident();
	let mut loading = home.start(Some(30), &third, "plain", false);
	let taken = held_until(60.0, || home.resident() > before);
	held_signal(loading.id() as i32, STOP);
	let waiting = home.start(Some(30), &third, "plain", false);
	let waited = held_until(60.0, || home.connections() >= 2);
	held_signal(loading.id() as i32, KILL);
	loading.wait().expect("cannot collect the killed loader");
	let heir = held_result(waiting);
	let next = home.call(Some(30), &third, "plain");
	report.record("a_killed_loader_leaves_its_place", taken && waited && heir.created(&output_third) && next.reused(&heir.identity, &output_third), format!("waiting: {}; next: {}", heir.summary(), next.summary()));

	// Two devices keep their shares, and a later call divides the model as they do.
	if std::env::var("RECIPE_DEVICE").map_or(std::env::var_os("RECIPE_FORCE_CPU").is_some(), |device| device.ends_with("cpu")) {
		let model = work.join("held-divided.gguf");
		write_split_checkpoint(&model, SPLIT_WIDTH, SPLIT_HIDDEN, SPLIT_VOCABULARY);
		let divided = |ttl: Option<u64>| {
			let mut command = home.command(&std::env::current_exe().expect("cannot locate the suite"), ttl);
			held_result(command.env("RECIPE_DEVICE", "cpu.cpu").arg("--weights").arg(&model).arg("divided").spawn().expect("cannot start the divided call"))
		};
		let (alone, created, reused) = (divided(None), divided(Some(30)), divided(Some(30)));
		let output = alone.outputs.first().cloned().unwrap_or_default();
		let apart = created.identity.split_once('+').is_some_and(|(one, other)| one != other);
		report.record("a_divided_model_keeps_its_shares", created.created(&output) && reused.reused(&created.identity, &output) && apart, format!("first: {}; second: {}", created.summary(), reused.summary()));
		std::fs::remove_file(&model).ok();
	}

	// A lease of zero minutes is over at once, but not for the request that runs.
	let fourth = checkpoint(5.0);
	let output_fourth = alone(&fourth, "plain");
	let before = home.resident();
	let mut running = home.start(Some(0), &fourth, "plain", true);
	held_first_output(&mut running);
	let beside = home.call(Some(0), &fourth, "plain");
	let during = home.resident();
	// `wait_with_output` closes the input, which ends the hold.
	let running = held_result(running);
	let gone = held_until(10.0, || home.resident() == before);
	let again = home.call(Some(0), &fourth, "plain");
	report.record("a_request_outlives_its_lease", beside.outcome == "reused" && beside.outputs == [output_fourth.clone()] && during > before && running.succeeded && running.outputs == [output_fourth.clone()] && gone && again.created(&output_fourth) && again.identity != beside.identity,
		format!("beside: {}; resident_before={before} during={during} released_after={gone}; again: {}", beside.summary(), again.summary()));

	// Weights that do not fit are refused, and nothing that is held goes for them.
	let before = home.resident();
	let refused = home.ask(&format!("recipe-weights-1 acquire {:064} {} 0 source content - -", 0, 1_u64 << 60)).unwrap_or_default();
	let kept_beside = home.call(Some(30), &second, "plain");
	report.record("weights_that_do_not_fit_are_refused", refused.starts_with("error ") && refused.contains("bytes free") && home.resident() == before && kept_beside.reused(&shared, &output), refused);
	let foreign = home.ask("recipe-weights-0 resident -").unwrap_or_default();
	report.record("another_protocol_is_refused", foreign.starts_with("error ") && foreign.contains("recipe-weights-1"), foreign);

	// Without its holder a request ends with an error, and the next call loads again.
	let mut orphan = home.start(Some(30), &second, "plain", true);
	held_first_output(&mut orphan);
	held_signal(kept_beside.holder, KILL);
	held_until(10.0, || !Path::new(&format!("/proc/{}/fd/0", kept_beside.holder)).exists());
	let orphan = held_result(orphan);
	let restarted = home.call(Some(30), &second, "plain");
	report.record("a_killed_holder_ends_the_request", !orphan.succeeded && orphan.outputs.is_empty() && orphan.errors.contains("weight holder") && restarted.created(&output) && restarted.holder != kept_beside.holder,
		format!("request: {}; next: {}", orphan.summary(), restarted.summary()));
	held_signal(restarted.holder, KILL);

	// After its minute the weights are given back, and the holder without work ends.
	let left = 61.0 - ended.elapsed().as_secs_f64();
	let early = left < 11.0 || minute.resident() == kept;
	std::thread::sleep(std::time::Duration::from_secs_f64(left.max(0.0)));
	let expired = minute.resident() == 0;
	let exited = held_until(20.0, || minute.socket().is_none());
	report.record("weights_expire_after_their_lease", expiring.created(&plain) && kept > 0 && early && expired && exited, format!("resident_bytes={kept} given_back={expired} holder_ended={exited}"));
	for path in [first, second, third, fourth] { std::fs::remove_file(path).ok(); }
}

fn main() {
	#[cfg(target_os = "linux")]
	if std::env::args().nth(1).as_deref() == Some("--weights") { return place_held_weights(); }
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
	if std::env::var("RECIPE_SUITE_GROUP").as_deref() == Ok("decode-dies") { return decode_dies(&work); }
	// The weight holder alone, for a device whose other checks have run.
	#[cfg(target_os = "linux")]
	if std::env::var("RECIPE_SUITE_GROUP").is_ok_and(|group| group == "weights") {
		check_weight_holder(&mut report, &work, &root.join("suite.rs"));
		check_lasting_weights(&mut report, &work);
		let failed = report.checks.iter().filter(|check| !check.passed).map(|check| check.name).collect::<Vec<_>>();
		write_document(&evidence, &format!("{{\"schema\":\"recipe-weights/1\",\"executed\":{},\"failed\":{}}}", report.checks.len(), failed.len()));
		assert!(failed.is_empty(), "weight holder checks failed: {failed:?}");
		println!("WEIGHTS PASS executed={}", report.checks.len());
		return;
	}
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
	if std::env::args().any(|argument| argument == "--wide") {
		decode_wide(&work);
		return;
	}
	// The dies of one card or of several, as `nv0.nv1`, held against the first of them.
	if std::env::var("RECIPE_SUITE_GROUP").is_ok_and(|group| group == "dies") {
		let dies = environment("RECIPE_SUITE_DIES");
		check_wide(&mut report, &work, dies.split('.').next().expect("RECIPE_SUITE_DIES names no die"), &[("wide_dies", dies.as_str())]);
		assert!(report.checks.iter().all(|check| check.passed), "the dies {dies} do not give the logits of one");
		println!("DIES PASS executed={}", report.checks.len());
		return;
	}
	if let Some(mode) = std::env::args().find(|argument| matches!(argument.as_str(), "--attention-window" | "--attention-window-train")) {
		check_attention_window(&mut report, &work, mode == "--attention-window-train");
		return;
	}
	script_dependencies(&work, &mut report);

	// Each process describes one GGUF model. Isolate these fixtures from the stepper below.
	if std::env::args().any(|argument| argument == "--rotary-base") { return rotary_base(&work, &mut report); }
	if std::env::args().any(|argument| argument == "--delta-key-heads") { return delta_key_heads(&work, &mut report); }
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
	let refused = std::process::Command::new(std::env::current_exe().expect("cannot locate the suite")).arg("--attention-window-train").output().expect("cannot execute the window training check");
	let refusal = String::from_utf8_lossy(&refused.stderr);
	let reason = refusal.lines().find(|line| line.contains("attention sliding window is 2, but this graph has 3 positions; the reverse pass has no sliding mask"));
	report.record("attention_window_training_refused", !refused.status.success() && reason.is_some(), reason.unwrap_or(&refusal).trim().to_owned());
	for (mode, config, name) in [
		("--attention-window", None, "attention_window"),
		("--attention-window", Some("llamacpp"), "attention_online_window"),
		("--attention", None, "attention_fp16_kv_wide_sum"),
		("--attention-rescale", None, "attention_fp16_kv_wide_rescale"),
		("--attention", Some("llamacpp"), "attention_online_fp16_kv_wide_sum"),
		("--attention-rescale", Some("llamacpp"), "attention_online_fp16_kv_wide_rescale"),
		("--rotary-base", None, "rotary_chain_fp16_base"),
		("--rotary-base", Some("check64"), "rotary_direct_fp16_base"),
		("--delta-key-heads", None, "delta_key_head_order"),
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
	let stream = recipe.model().no(bias).embed(2, 1).fp(64).ple(&table).ple_math(embedding_math()).fp(64);
	let stepped_model = stream.res([attn(1).fp(64)]).fp(64).res([(gate * up).fp(64), layer(1).fp(64)]).fp(64).layer(2).fp(64);
	let placed = file.place(&stepped_model, 160, &[]);
	let memory = placed.memory();
	let memory_total: usize = memory.iter().map(|row| row.total().expect("invalid placement memory total")).sum();
	let resident_total: usize = placed.resident_bytes().iter().sum();
	report.record("placed_memory_matches_resident", memory_total == resident_total, format!("memory_bytes={memory_total} resident_bytes={resident_total} devices={}", placed.resident_bytes().len()));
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
	if device.ends_with(":cpu") {
		check_split(&mut report, &work);
		check_wide(&mut report, &work, "cpu", &[("wide_two_dies", "cpu.cpu"), ("wide_four_dies", "cpu.cpu.cpu.cpu")]);
		check_dies(&mut report, &root, &work);
	}
	#[cfg(target_os = "linux")]
	check_weight_holder(&mut report, &work, &root.join("suite.rs"));
	#[cfg(target_os = "linux")]
	check_lasting_weights(&mut report, &work);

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
	// The same step names, for every node, the grid barriers it passed and the time from each one's first arrival to its last.
	let barriers = trace.lines().rev().find(|line| line.starts_with("barriers window 159..160 ")).unwrap_or_default();
	let pairs = barriers.split_whitespace().filter_map(|field| {
		let (name, pair) = field.split_once(':')?;
		let (count, spread) = pair.split_once('/')?;
		Some((name, count.parse::<i64>().ok()?, spread.parse::<i64>().ok()?))
	}).collect::<Vec<_>>();
	let (nodes, total) = pairs.split_at(pairs.len().saturating_sub(1));
	let summed = nodes.iter().fold((0, 0), |sum, (_, count, spread)| (sum.0 + count, sum.1 + spread));
	let counted = summed.0 > 0 && summed.1 >= 0 && nodes.iter().all(|(_, count, spread)| *count >= 0 && *spread >= 0) && total.first().is_some_and(|(name, count, spread)| *name == "total" && (*count, *spread) == summed);
	report.record("traced_barrier_spread", counted, format!("nodes={} barriers={} spread={}", nodes.len(), summed.0, summed.1));
	report.record("single_device_receives_nothing", !trace.lines().any(|line| line.starts_with("received node=")), "a placement on one die has no records of received values".to_owned());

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
