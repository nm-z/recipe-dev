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
/// `large.csv` holds `y = 3x + 7` over the inputs of `linear.csv` scaled by this factor.
/// Its first weight gradient is 8.4e6, and the largest fp16 number is 65504. The intercept
/// stays 7, because AdamW decays a bias of 7 * 256 faster than its steps can raise it.
const LARGE_SCALE: f64 = 256.0;
/// Worst relative error of a tensor's narrow gradient. bf16 rounds each factor by up
/// to 0.4%, and a derivative that a narrow format flushed is wrong by 100%.
const GRADIENT_TOLERANCE: f64 = 0.05;
/// The lowest loss of a narrow run, as a share of its initial loss, may be this many
/// times that of the fp32 run, or the share below which the 8 significant bits of bf16
/// decide. The last loss is no measure: at a constant rate it jumps in every format.
const REMAINING_FACTOR: f64 = 4.0;
const REMAINING_FLOOR: f64 = 0.01;
/// Worst change of a prediction, in units of the target spread, through a bundle that
/// stores int8 blocks. One int8 step is 0.8% of a block's largest weight.
const SUFFIX_DRIFT: f64 = 0.02;
const REFERENCE_STEPS: usize = 4;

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
		other if other.is_control() => vec![' '],
		other => vec![other],
	}).collect()
}

fn environment(name: &str) -> String {
	std::env::var(name).unwrap_or_else(|_| panic!("{name} is absent"))
}

fn prediction_bits(values: &[f64]) -> Vec<u64> { values.iter().map(|value| value.to_bits()).collect() }

fn nonzero_tile(extent: [u32; 3]) -> bool { extent.iter().all(|value| *value != 0) }

/// The largest difference. A value that is not a number is infinitely wrong.
fn worst_absolute(got: &[f64], want: &[f64]) -> f64 {
	assert_eq!(got.len(), want.len(), "prediction count does not match the dataset");
	got.iter().zip(want).map(|(left, right)| (left - right).abs()).map(|error| if error.is_nan() { f64::INFINITY } else { error }).fold(0.0_f64, f64::max)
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


fn gguf_text(out: &mut Vec<u8>, value: &str) {
	out.extend_from_slice(&(value.len() as u64).to_le_bytes());
	out.extend_from_slice(value.as_bytes());
}

fn fp32_bytes(values: &[f32]) -> Vec<u8> { values.iter().flat_map(|value| value.to_le_bytes()).collect() }

/// Writes a GGUF file from `entries` encoded metadata pairs and tensors of name, shape, type code and bytes.
fn write_gguf(path: &Path, entries: u64, metadata: &[u8], tensors: &[(&str, Vec<u64>, u32, Vec<u8>)]) {
	let mut out = b"GGUF".to_vec();
	out.extend_from_slice(&3u32.to_le_bytes());
	out.extend_from_slice(&(tensors.len() as u64).to_le_bytes());
	out.extend_from_slice(&entries.to_le_bytes());
	out.extend_from_slice(metadata);
	let mut data = Vec::new();
	for (name, shape, kind, bytes) in tensors {
		gguf_text(&mut out, name);
		out.extend_from_slice(&(shape.len() as u32).to_le_bytes());
		for dimension in shape { out.extend_from_slice(&dimension.to_le_bytes()); }
		out.extend_from_slice(&kind.to_le_bytes());
		out.extend_from_slice(&(data.len() as u64).to_le_bytes());
		data.extend_from_slice(bytes);
		data.resize(data.len().next_multiple_of(32), 0);
	}
	out.resize(out.len().next_multiple_of(32), 0);
	out.extend(data);
	std::fs::write(path, out).unwrap_or_else(|error| panic!("cannot write {}: {error}", path.display()));
}

/// Writes a synthetic checkpoint: a native Q8_0 n-gram row table, a three-tap
/// convolution dilated by the order-3 n-gram, and dense tensors for the stream
/// around one per-layer embedding block. The tokenizer suppresses id 0.
fn write_stepper_checkpoint(path: &Path, positions: u32, attention_key: f32, attention_value: f32) {
	let dense = |name: &'static str, columns: u64, values: &[f32]| (name, vec![columns, values.len() as u64 / columns], 0, fp32_bytes(values));
	let mut table = Vec::new();
	for code in [32i8, 96, -80, 48] {
		table.extend_from_slice(&0x2400u16.to_le_bytes());
		table.extend_from_slice(&[code as u8; 32]);
	}
	let tensors = [
		dense("token_embd.weight", 1, &[1.0, 2.0]),
		dense("blk.0.attn_q.weight", 1, &[attention_key]),
		dense("blk.0.attn_k.weight", 1, &[attention_key]),
		dense("blk.0.attn_v.weight", 1, &[attention_value]),
		dense("blk.0.attn_output.weight", 1, &[attention_value]),
		dense("blk.0.ffn_gate.weight", 1, &[2.0]),
		dense("blk.0.ffn_up.weight", 1, &[3.0]),
		dense("blk.0.ffn_down.weight", 1, &[1.0]),
		dense("output.weight", 1, &[1.0, -1.0]),
		("ngram.table", vec![32, 4], 8, table),
		dense("blk.0.ple_key.weight", 64, &[0.01; 64]),
		dense("blk.0.ple_norm_key.weight", 1, &[1.0]),
		dense("blk.0.ple_norm_query.weight", 1, &[1.0]),
		dense("blk.0.ple_value.weight", 64, &[0.02; 64]),
		dense("blk.0.ple_norm_conv.weight", 1, &[1.0]),
		dense("blk.0.ple_conv1d.weight", 3, &[0.6, -0.2, 0.1]),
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
	gguf_text(&mut metadata, "tokenizer.ggml.suppress_tokens");
	metadata.extend_from_slice(&9u32.to_le_bytes());
	metadata.extend_from_slice(&4u32.to_le_bytes());
	metadata.extend_from_slice(&1u64.to_le_bytes());
	metadata.extend_from_slice(&0u32.to_le_bytes());
	write_gguf(path, 13, &metadata, &tensors);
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
	let mut state = SEED as u64;
	let tensors = tensors.map(|(name, columns, rows, shift)| {
		let mut blocks = Vec::with_capacity(columns * rows / 32 * 34);
		for _ in 0..columns * rows / 32 {
			blocks.extend_from_slice(&((15 - shift) << 10).to_le_bytes());
			for _ in 0..4 {
				state ^= state << 13;
				state ^= state >> 7;
				state ^= state << 17;
				blocks.extend(state.to_le_bytes().map(|code| (code as i8).max(-127) as u8));
			}
		}
		(name, vec![columns as u64, rows as u64], 8, blocks)
	});
	write_gguf(path, 1, &llama_metadata(), &tensors);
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

/// Metadata that names the llama tensor conventions.
fn llama_metadata() -> Vec<u8> {
	let mut metadata = Vec::new();
	gguf_text(&mut metadata, "general.architecture");
	metadata.extend_from_slice(&8u32.to_le_bytes());
	gguf_text(&mut metadata, "llama");
	metadata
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
	let mut metadata = llama_metadata();
	gguf_text(&mut metadata, "llama.attention.layer_norm_epsilon");
	metadata.extend_from_slice(&12u32.to_le_bytes());
	metadata.extend_from_slice(&0.25f64.to_le_bytes());
	write_gguf(path, 2, &metadata, &tensors.into_iter().map(|(name, shape, values)| (name, shape, 0, fp32_bytes(&values))).collect::<Vec<_>>());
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

const INDEXED_VOCABULARY: usize = 11;
const INDEXED_WIDTH: usize = 12;
/// Query heads and channels of each head; one key and value head serves them all.
const INDEXED_ATTENTION: (usize, usize) = (2, 8);
/// Query heads and channels of each head of the indexer.
const INDEXED_SCORE: (usize, usize) = (2, 8);
const INDEXED_ROPE: (usize, f64) = (4, 100.0);
/// Keys of one block, and the blocks a query keeps.
const INDEXED_BLOCKS: (usize, usize) = (4, 3);
const INDEXED_EPSILON: f32 = 1e-5;
const INDEXED_POSITIONS: usize = 160;

/// The f32 tensors of one sparse attention between an embedding and an output projection.
struct IndexedCheckpoint {
	tensors: Vec<(&'static str, usize, Vec<f32>)>,
}

impl IndexedCheckpoint {
	/// Weights from a fixed linear congruence, spread evenly over -1 to 1.
	fn new() -> Self {
		let ((heads, head), (score_heads, score)) = (INDEXED_ATTENTION, INDEXED_SCORE);
		let mut state = 17_u32;
		let mut draw = |count: usize| {
			(0..count)
				.map(|_| {
					state = state.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
					(state >> 8) as f32 / (1 << 23) as f32 - 1.0
				})
				.collect::<Vec<_>>()
		};
		let tensors = [
			("token_embd.weight", INDEXED_WIDTH, INDEXED_VOCABULARY),
			("blk.0.attn_q.weight", INDEXED_WIDTH, heads * head),
			("blk.0.attn_k.weight", INDEXED_WIDTH, head),
			("blk.0.attn_v.weight", INDEXED_WIDTH, head),
			("blk.0.attn_output.weight", heads * head, INDEXED_WIDTH),
			("blk.0.indexer.q_proj.weight", INDEXED_WIDTH, score_heads * score),
			("blk.0.indexer.k_proj.weight", INDEXED_WIDTH, score),
			("blk.0.indexer.q_norm.weight", score, 1),
			("blk.0.indexer.k_norm.weight", score, 1),
			("output.weight", INDEXED_WIDTH, INDEXED_VOCABULARY),
		];
		Self { tensors: tensors.into_iter().map(|(name, columns, rows)| (name, columns, draw(columns * rows))).collect() }
	}

	fn write(&self, path: &Path) {
		let mut out = b"GGUF".to_vec();
		out.extend_from_slice(&3u32.to_le_bytes());
		out.extend_from_slice(&(self.tensors.len() as u64).to_le_bytes());
		out.extend_from_slice(&2u64.to_le_bytes());
		gguf_text(&mut out, "general.architecture");
		out.extend_from_slice(&8u32.to_le_bytes());
		gguf_text(&mut out, "qwen4exp");
		gguf_text(&mut out, "qwen4exp.attention.layer_norm_rms_epsilon");
		out.extend_from_slice(&6u32.to_le_bytes());
		out.extend_from_slice(&INDEXED_EPSILON.to_le_bytes());
		let mut data = Vec::new();
		for (name, columns, values) in &self.tensors {
			gguf_text(&mut out, name);
			let rows = values.len() / columns;
			let shape = if rows == 1 { vec![*columns as u64] } else { vec![*columns as u64, rows as u64] };
			out.extend_from_slice(&(shape.len() as u32).to_le_bytes());
			for dimension in shape { out.extend_from_slice(&dimension.to_le_bytes()); }
			out.extend_from_slice(&0u32.to_le_bytes());
			out.extend_from_slice(&(data.len() as u64).to_le_bytes());
			for value in values { data.extend_from_slice(&value.to_le_bytes()); }
			while data.len() % 32 != 0 { data.push(0); }
		}
		while out.len() % 32 != 0 { out.push(0); }
		out.extend(data);
		std::fs::write(path, out).expect("cannot write the indexed checkpoint");
	}

	fn tensor(&self, name: &str) -> &[f32] {
		&self.tensors.iter().find(|(known, ..)| *known == name).unwrap_or_else(|| panic!("the indexed checkpoint has no {name}")).2
	}

	fn project(&self, name: &str, input: &[f64]) -> Vec<f64> {
		self.tensor(name).chunks(input.len()).map(|row| row.iter().zip(input).map(|(weight, value)| f64::from(*weight) * value).sum()).collect()
	}

	/// Divides `values` by their root mean square and applies the named scale.
	fn normalize(&self, name: &str, values: &mut [f64]) {
		let mean = values.iter().map(|value| value * value).sum::<f64>() / values.len() as f64;
		let root = (mean + f64::from(INDEXED_EPSILON)).sqrt();
		for (value, scale) in values.iter_mut().zip(self.tensor(name)) { *value = *value / root * f64::from(*scale); }
	}

	/// The logits after each position in fp64, by the rules of Qwen4ExpTextQSAIndexer in Transformers 8498ed4:
	/// a completed block is scored by the mean of its raw keys, normalized and then rotated to its first position;
	/// each head's score is rectified before the sum; the best blocks and every key after the last completed one are kept.
	fn logits(&self, ids: &[u32]) -> Vec<Vec<f64>> {
		let ((heads, head), (_, score), (block, keep)) = (INDEXED_ATTENTION, INDEXED_SCORE, INDEXED_BLOCKS);
		let rotate = |values: &mut [f64], position: usize| {
			let half = INDEXED_ROPE.0 / 2;
			for pair in 0..half {
				let (sine, cosine) = (position as f64 * INDEXED_ROPE.1.powf(-(pair as f64) / half as f64)).sin_cos();
				let (lower, upper) = (values[pair], values[pair + half]);
				(values[pair], values[pair + half]) = (lower * cosine - upper * sine, upper * cosine + lower * sine);
			}
		};
		let dot = |left: &[f64], right: &[f64]| left.iter().zip(right).map(|(left, right)| left * right).sum::<f64>();
		let (mut keys, mut values, mut raw, mut pooled) = (Vec::new(), Vec::new(), Vec::<Vec<f64>>::new(), Vec::new());
		let mut logits = Vec::new();
		for (position, id) in ids.iter().enumerate() {
			let stream = self.tensor("token_embd.weight").chunks(INDEXED_WIDTH).nth(*id as usize).expect("the id is outside the vocabulary").iter().map(|value| f64::from(*value)).collect::<Vec<_>>();
			let mut key = self.project("blk.0.attn_k.weight", &stream);
			rotate(&mut key, position);
			keys.push(key);
			values.push(self.project("blk.0.attn_v.weight", &stream));
			raw.push(self.project("blk.0.indexer.k_proj.weight", &stream));
			let complete = (position + 1) / block;
			if complete > pooled.len() {
				let first = pooled.len() * block;
				let mut mean = (0..score).map(|channel| raw[first..first + block].iter().map(|key| key[channel]).sum::<f64>() / block as f64).collect::<Vec<_>>();
				self.normalize("blk.0.indexer.k_norm.weight", &mut mean);
				rotate(&mut mean, first);
				pooled.push(mean);
			}
			let mut scores = vec![0.0; complete];
			for query in self.project("blk.0.indexer.q_proj.weight", &stream).chunks_mut(score) {
				self.normalize("blk.0.indexer.q_norm.weight", query);
				rotate(query, position);
				for (total, key) in scores.iter_mut().zip(&pooled) { *total += dot(query, key).max(0.0); }
			}
			let mut best = (0..complete).collect::<Vec<_>>();
			best.sort_by(|left, right| scores[*right].total_cmp(&scores[*left]));
			best.truncate(keep);
			let kept = best.into_iter().flat_map(|index| index * block..(index + 1) * block).chain(complete * block..position + 1).collect::<Vec<_>>();
			let mut attended = Vec::new();
			for query in self.project("blk.0.attn_q.weight", &stream).chunks_mut(head) {
				rotate(query, position);
				let weights = kept.iter().map(|key| (dot(query, &keys[*key]) / (head as f64).sqrt()).exp()).collect::<Vec<_>>();
				let total = weights.iter().sum::<f64>();
				attended.extend((0..head).map(|channel| kept.iter().zip(&weights).map(|(key, weight)| weight * values[*key][channel]).sum::<f64>() / total));
			}
			assert_eq!(attended.len(), heads * head);
			let output = stream.iter().zip(self.project("blk.0.attn_output.weight", &attended)).map(|(stream, value)| stream + value).collect::<Vec<_>>();
			logits.push(self.project("output.weight", &output));
		}
		logits
	}
}

/// A sparse attention on one device against its definition: every step, every split between a prefill and the
/// steps after it, a prompt that changes in the middle, a budget that keeps every block against no indexer, and
/// the predictions and the loss of a training run.
fn check_indexer(report: &mut Report, work: &Path) {
	let ((heads, head), (score_heads, score), (dims, base), (block, keep)) = (INDEXED_ATTENTION, INDEXED_SCORE, INDEXED_ROPE, INDEXED_BLOCKS);
	let checkpoint = IndexedCheckpoint::new();
	let path = work.join("indexed.gguf");
	checkpoint.write(&path);
	let file = Gguf::open(&path).expect("cannot open the indexed checkpoint");
	let model = |keep: usize| {
		let dense = attn(heads).fp(32).kv(1).fp(32).width(head).rope(neox, dims, base).fp(32);
		let attention = if keep == 0 { dense } else { dense.index(score_heads, score, block, keep).score(rms, dims) };
		recipe.model().no(bias).embed(INDEXED_VOCABULARY, INDEXED_WIDTH).fp(32).res([attention]).fp(32).layer(INDEXED_VOCABULARY).fp(32)
	};
	let place = |keep: usize| file.place(&model(keep), INDEXED_POSITIONS, &[]);
	let ids = (0..INDEXED_POSITIONS).map(|position| (position * position + 3 * position / 2) as u32 % INDEXED_VOCABULARY as u32).collect::<Vec<_>>();
	let placed = place(keep);
	let steps = ids.iter().enumerate().map(|(position, id)| if position == 0 { placed.prefill(&[*id]) } else { placed.step(*id) }).collect::<Vec<_>>();
	let expected = checkpoint.logits(&ids);
	let mut worst = (0.0_f64, 0);
	for (position, (got, want)) in steps.iter().zip(&expected).enumerate() {
		let range = want.iter().copied().fold(f64::MIN, f64::max) - want.iter().copied().fold(f64::MAX, f64::min);
		let share = worst_absolute(got, want) / range;
		if share > worst.0 || share.is_nan() { worst = (share, position); }
	}
	report.record("indexer_matches_reference", worst.0 < 1e-4, format!("positions={INDEXED_POSITIONS} worst_share_of_range={:.3e} at={}", worst.0, worst.1));

	// A window sums its projections in another order than a step, so fp32 rounds them apart, with an indexer or without.
	let apart = |placed: &Placed| {
		let steps = ids.iter().enumerate().map(|(position, id)| if position == 0 { placed.prefill(&[*id]) } else { placed.step(*id) }).collect::<Vec<_>>();
		let mut worst = 0.0_f64;
		for split in [2_usize, 7, 8, 64, 127, 128, 130, INDEXED_POSITIONS] {
			for position in split - 1..ids.len() {
				let logits = if position == split - 1 { placed.prefill(&ids[..split]) } else { placed.step(ids[position]) };
				let error = worst_absolute(&logits, &steps[position]);
				worst = if error.is_nan() { f64::INFINITY } else { worst.max(error) };
			}
		}
		worst
	};
	let (covering, dense) = (place(INDEXED_POSITIONS), place(0));
	let largest = steps.iter().flatten().fold(0.0_f64, |largest, logit| largest.max(logit.abs()));
	let (sparse_apart, dense_apart) = (apart(&placed), apart(&dense));
	report.record("indexer_steps_match_prefill", sparse_apart <= 8.0 * f64::from(f32::EPSILON) * largest, format!("splits=8 worst_abs_err={sparse_apart:.3e} without_indexer={dense_apart:.3e} largest_logit={largest:.3}"));

	let turn = 70;
	let mut changed = ids.clone();
	for id in &mut changed[turn..] { *id = (*id + 1) % INDEXED_VOCABULARY as u32; }
	let mut sampler = recipe.sampler();
	placed.decode(&ids, &mut sampler, &[], 0);
	let rewound = placed.decode(&changed, &mut sampler, &[], 0);
	let fresh = placed.prefill(&changed);
	report.record("indexer_rewinds", rewound.cached == turn && prediction_bits(&rewound.logits) == prediction_bits(&fresh), format!("cached={} changed_at={turn}", rewound.cached));

	let mut same = 0;
	for (position, id) in ids.iter().enumerate() {
		let logits = [&covering, &dense].map(|placed| prediction_bits(&if position == 0 { placed.prefill(&[*id]) } else { placed.step(*id) }));
		same += usize::from(logits[0] == logits[1]);
	}
	report.record("indexer_covering_budget_is_dense", same == ids.len(), format!("equal_steps={same} of {}", ids.len()));

	const ROWS: usize = 4;
	const TOKENS: usize = 26;
	const TARGETS: [&str; INDEXED_VOCABULARY] = ["next_0", "next_1", "next_2", "next_3", "next_4", "next_5", "next_6", "next_7", "next_8", "next_9", "next_10"];
	let row = |row: usize| (0..TOKENS).map(|position| (position * position + 5 * row + position) as u32 % INDEXED_VOCABULARY as u32).collect::<Vec<_>>();
	let mut table = (0..TOKENS).map(|position| format!("token_{position},")).collect::<String>() + &TARGETS.join(",") + "\n";
	for index in 0..ROWS {
		table.push_str(&row(index).iter().map(|id| format!("{id},")).collect::<String>());
		table.push_str(&((0..INDEXED_VOCABULARY).map(|target| ((index + target) % 3).to_string()).collect::<Vec<_>>().join(",") + "\n"));
	}
	let source = work.join("indexed.csv");
	std::fs::write(&source, table).expect("cannot write the indexed rows");
	let data = recipe.data([path.to_str().expect("the indexed path is not UTF-8"), source.to_str().expect("the indexed rows path is not UTF-8")]).target(TARGETS);
	let trained = model(keep).last().loss(mse);
	// A rate this small leaves the weights where they are, so the predictions are those of the checkpoint.
	let still = recipe.train().seed(SEED).lr(1e-12).epochs(1).run(&trained, &data);
	let expected = sorted((0..ROWS).flat_map(|index| checkpoint.logits(&row(index)).pop().expect("a row has no position")));
	let largest = expected.iter().fold(0.0_f64, |largest, logit| largest.max(logit.abs()));
	let error = if still.predictions().len() == expected.len() { worst_absolute(&sorted(still.predictions().iter().copied()), &expected) / largest } else { f64::INFINITY };
	let moved = recipe.train().seed(SEED).lr(0.001).epochs(20).run(&trained, &data);
	let falls = moved.final_loss().is_finite() && moved.final_loss() < moved.initial_loss();
	report.record("indexer_trains", error < 1e-4 && falls, format!("predictions={} worst_share={error:.3e} initial_loss={:.6} final_loss={:.6}", still.predictions().len(), moved.initial_loss(), moved.final_loss()));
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

/// Opens a CSV file whose last column is the target.
fn dataset(path: &Path) -> Data {
	recipe.data(path.to_str().expect("dataset path is not UTF-8")).target("target")
}

/// Writes `rows` rows of `columns` inputs, each with the target its inputs give.
fn write_dataset(path: &Path, rows: usize, columns: usize, value: impl Fn(usize, usize) -> f64, target: impl Fn(&[f64]) -> f64) {
	let mut csv = (0..columns).map(|column| format!("x{column},")).collect::<String>() + "target\n";
	for row in 0..rows {
		let inputs = (0..columns).map(|column| value(row, column)).collect::<Vec<_>>();
		csv.extend(inputs.iter().map(|input| format!("{input},")));
		csv.push_str(&format!("{}\n", target(&inputs)));
	}
	std::fs::write(path, csv).unwrap_or_else(|error| panic!("cannot write {}: {error}", path.display()));
}

/// `features.csv`: the target is the mean of one whole integer block of inputs.
const FEATURES: usize = 32;
const FEATURE_ROWS: usize = 64;
fn feature(row: usize, column: usize) -> f64 { ((row * (column * 2 + 1) + column) % 31) as f64 / 32.0 - 0.5 }
fn mean(values: &[f64]) -> f64 { values.iter().sum::<f64>() / values.len() as f64 }
/// The distance between the largest and the smallest target of `features.csv`.
fn feature_spread() -> f64 {
	let targets = sorted((0..FEATURE_ROWS).map(|row| mean(&(0..FEATURES).map(|column| feature(row, column)).collect::<Vec<_>>())));
	targets[FEATURE_ROWS - 1] - targets[0]
}

/// The values of every line a saved bundle names `field`.
fn bundle_field(bundle: &Path, field: &str) -> Vec<String> {
	let document = std::fs::read_to_string(bundle).unwrap_or_else(|error| panic!("cannot read {}: {error}", bundle.display()));
	document.lines().filter_map(|line| line.trim().strip_prefix(field)?.strip_prefix(' ')).map(str::to_owned).collect()
}

/// Trains one epoch into a new bundle. An existing bundle would stay when its loss is lower.
fn save_first_epoch(model: &Model, data: &Data, bundle: &Path) -> TrainingReport {
	if bundle.exists() { std::fs::remove_file(bundle).expect("cannot remove an earlier bundle"); }
	recipe.train().seed(SEED).epochs(1).save(bundle).run(model, data)
}

/// The gradient of a bundle saved after one epoch, tensor by tensor. The optimizer's
/// first moment is then the gradient times one constant, in the accumulator's precision.
fn saved_gradient(bundle: &Path) -> Vec<Vec<f64>> {
	let mut moments = bundle_field(bundle, "moments").iter().flat_map(|line| line.split_whitespace()).map(|value| value.parse::<f64>().expect("a saved moment is not a number")).collect::<Vec<_>>();
	let gradient = bundle_field(bundle, "tensor").iter().map(|tensor| {
		let count = tensor.split(' ').nth(1).and_then(|count| count.parse::<usize>().ok()).expect("a saved tensor names no count");
		moments.drain(..count).collect::<Vec<_>>()
	}).collect::<Vec<_>>();
	assert!(moments.is_empty(), "the saved moments do not cover the saved tensors");
	gradient
}

/// The largest relative error among the tensors of a gradient. An absent or non-finite gradient is infinitely wrong.
fn gradient_error(got: &[Vec<f64>], want: &[Vec<f64>]) -> f64 {
	assert_eq!(got.len(), want.len(), "the gradients do not cover the same tensors");
	let length = |values: &mut dyn Iterator<Item = f64>| values.map(|value| value * value).sum::<f64>().sqrt();
	got.iter().zip(want).map(|(got, want)| {
		let error = length(&mut got.iter().zip(want).map(|(got, want)| got - want)) / length(&mut want.iter().copied());
		if error.is_finite() { error } else { f64::INFINITY }
	}).fold(0.0, f64::max)
}

/// Runs one contract in a process of its own, because a precision table, a device
/// selection, a recorded reference and a refusal each hold for a whole process.
fn run_contract(name: &str, environment: &[(&str, &str)]) -> std::process::Output {
	std::process::Command::new(std::env::current_exe().expect("cannot locate the suite"))
		.args(["--contract", name]).envs(environment.iter().copied()).output().expect("cannot execute a contract")
}

/// Records whether a contract was refused for `reason`.
fn check_refusal(report: &mut Report, name: &'static str, contract: &str, environment: &[(&str, &str)], reason: &str) {
	let output = run_contract(contract, environment);
	let stderr = String::from_utf8_lossy(&output.stderr);
	let line = stderr.lines().find(|line| line.contains(reason));
	report.record(name, !output.status.success() && line.is_some(), format!("{} {}", output.status, line.unwrap_or_else(|| stderr.trim())));
}

/// Every precision suffix of an attention block, with the suffix `changed` names in another format.
fn suffix_model(changed: &str) -> Model {
	let bits = |suffix: &str, saved: u8, other: u8| if suffix == changed { other } else { saved };
	let attention = recipe.model().layer(FEATURES).fp(32).attn(1).int(bits("attn", 8, 16)).kv(1);
	let attention = if changed == "kv" { attention.fp(16) } else { attention.bf(16) };
	attention.qk(rms).fp(bits("qk", 16, 32)).rope(neox, FEATURES, 10000.0).fp(bits("rope", 32, 16)).last().layer(1).fp(32).loss(mse)
}

/// The two-token model whose logits the scoring and reference checks read.
fn score_model() -> Model { recipe.model().no(bias).embed(2, 1).fp(64).layer(2).fp(64).scale(100.0).fp(64) }

fn train_integer(bits: u8, data: &Data, bundle: &Path) -> TrainingReport {
	recipe.train().seed(SEED).lr(0.01).stop(0.0).epochs(100).save(bundle).run(&recipe.model().no(bias).layer(1).int(bits).loss(mse), data)
}

/// The body of one `run_contract` process.
fn contract(name: &str, root: &Path, work: &Path) {
	let linear = || dataset(&root.join("data/linear.csv"));
	let features = || dataset(&work.join("features.csv"));
	match name {
		"narrow" => {
			let work = work.join("narrow");
			std::fs::create_dir_all(&work).expect("cannot create the contract's work directory");
			let mut report = Report { checks: Vec::new() };
			check_narrow(&mut report, root, &work);
			assert!(report.checks.iter().all(|check| check.passed), "a narrow check failed");
		}
		"fp8" => { recipe.train().epochs(1).run(&recipe.model().layer(1).fp(8).loss(mse), &linear()); }
		"profile" => { recipe.train().seed(SEED).epochs(1).resume(work.join("linear.ogdl")).run(&recipe.model().layer(1).fp(PRECISION_BITS).loss(mse), &linear()); }
		"train" => println!("final_loss={}", train_integer(16, &features(), &work.join("train.ogdl")).final_loss()),
		"reference" => {
			let file = Gguf::open(&work.join("stepper.gguf")).expect("cannot open the stepper checkpoint");
			file.place(&score_model(), 8, &[]).decode(&[0], &mut recipe.sampler().temperature(0.0), &[], REFERENCE_STEPS);
		}
		"sharded-fp16" | "sharded-bf16" => {
			let at = |model: Model| if name.ends_with("bf16") { model.bf(16) } else { model.fp(16) };
			let model = at(at(recipe.model().no(bias).layer(SHARD_WIDTH)).layer(1)).loss(mse);
			let trained = save_first_epoch(&model, &features(), &shard_bundle(work, name, selected_devices().len()));
			println!("trained on {}", trained.memory.iter().filter(|line| !line.contains("memory: input 0 bytes")).count());
		}
		_ => {
			let changed = name.strip_prefix("suffix-").unwrap_or_else(|| panic!("unknown contract {name}"));
			recipe.train().seed(SEED).epochs(1).resume(work.join("attention-suffix.ogdl")).run(&suffix_model(changed), &features());
		}
	}
}

/// Trains `y = 3x + 7` in fp16 and bf16 over `small.csv`, whose gradients sit near the
/// bottom of the fp16 range, and over inputs scaled by `LARGE_SCALE`, whose gradients
/// pass its top. Each fit must reach the closed form, and its bundle must
/// resume from the loss the run reported. `stop(0.0)` saves once, after the last epoch.
fn check_narrow(report: &mut Report, root: &Path, work: &Path) {
	let large = work.join("large.csv");
	write_dataset(&large, LINEAR_ROWS, 1, |row, _| (row as f64 - 64.0) / 8.0 * LARGE_SCALE, |inputs| LINEAR_SLOPE * inputs[0] + LINEAR_INTERCEPT);
	let (small, large) = (dataset(&root.join("data/small.csv")), dataset(&large));
	let small_targets = linear_targets().into_iter().map(|value| value * NARROW_SCALE).collect::<Vec<_>>();
	let large_targets = linear_targets().into_iter().map(|value| (value - LINEAR_INTERCEPT) * LARGE_SCALE + LINEAR_INTERCEPT).collect::<Vec<_>>();
	for (name, model, data, targets, scale) in [
		("narrow_fp16", recipe.model().layer(1).fp(16), &small, &small_targets, NARROW_SCALE),
		("narrow_bf16", recipe.model().layer(1).bf(16), &small, &small_targets, NARROW_SCALE),
		("large_fp16", recipe.model().layer(1).fp(16), &large, &large_targets, LARGE_SCALE),
		("large_bf16", recipe.model().layer(1).bf(16), &large, &large_targets, LARGE_SCALE),
	] {
		let (model, saved) = (model.loss(mse), work.join(format!("{name}.ogdl")));
		let run = recipe.train().seed(SEED).lr(RATE).stop(0.0).epochs(EPOCHS).save(&saved).run(&model, data);
		let worst = worst_absolute(&sorted(run.predictions().iter().copied()), targets) / scale;
		let resumed = recipe.train().seed(SEED).lr(RATE).epochs(1).resume(&saved).run(&model, data);
		let resumes = (resumed.initial_loss() - run.final_loss()).abs() <= 1e-6 * run.final_loss();
		let double = run.formats.iter().any(|line| line.contains("accumulator fp64"));
		report.record(name, worst <= NARROW_TOLERANCE && resumes, format!("worst_abs_err_in_y={worst:.9} tolerance={NARROW_TOLERANCE} resumes={resumes} fp64_accumulator={double} final_loss={:.9e} resume_initial_loss={:.9e}", run.final_loss(), resumed.initial_loss()));
	}
}

/// Repeats the narrow checks with the fp64 accumulator of `check64`. Each fit must
/// also end no worse than twice the loss the fp32 accumulator reached.
fn check_double_accumulator(report: &mut Report) {
	let output = run_contract("narrow", &[("RECIPE_CONFIG", "check64")]);
	let stdout = String::from_utf8_lossy(&output.stdout);
	let loss = |detail: &str| detail.split_whitespace().find_map(|field| field.strip_prefix("final_loss=")?.parse::<f64>().ok());
	let compared = report.checks.iter().filter(|check| check.name.starts_with("narrow_") || check.name.starts_with("large_")).map(|check| {
		let double = stdout.lines().find(|line| line.starts_with(&format!("check {} PASS ", check.name)) && line.contains("fp64_accumulator=true")).and_then(loss);
		(check.name, double, loss(&check.detail))
	}).collect::<Vec<_>>();
	let holds = compared.len() == 4 && compared.iter().all(|(_, double, single)| double.zip(*single).is_some_and(|(double, single)| double <= 2.0 * single));
	report.record("double_accumulator", output.status.success() && holds, format!("{} fp64_and_fp32_accumulator_losses={compared:?}", output.status));
}

/// One model family in one format. The final scale runs in fp32 and leaves every
/// sample's derivative below the smallest fp16 number.
fn sequence_model(family: &str, format: &str) -> Model {
	let at = |block: Block| match format { "bf16" => block.bf(16), "fp16" => block.fp(16), _ => block.fp(32) };
	let model = match family {
		"attention" => recipe.model().block(at(layer(4))).block(at(res([at(at(at(attn_heads(1)).kv(1)) * at(at(layer(4)).sigmoid()))]))).last(),
		"rnn" => recipe.model().block(at(rnn(4))).last(),
		"gru" => recipe.model().block(at(gru(4))).last(),
		"lstm" => recipe.model().block(at(lstm(4))).last(),
		"normalization" => recipe.model().block(at(at(layer(32)).norm(rms))),
		_ => panic!("unknown model family {family}"),
	};
	model.block(at(layer(1))).scale(NARROW_SCALE).fp(32).loss(mse)
}

/// The backward passes of attention with a gate, of recurrences with 1, 3 and 4 gates,
/// and of normalization: the first gradient of every tensor follows the fp32 gradient,
/// and training reaches a lowest loss near that of the fp32 run.
fn check_narrow_backward(report: &mut Report, work: &Path) {
	let path = work.join("sequence.csv");
	write_dataset(&path, 256, 4, |row, column| (row >> (2 * column) & 3) as f64 / 2.0 - 0.75, |inputs| inputs.iter().sum::<f64>() * NARROW_SCALE);
	let data = dataset(&path);
	for (family, checks) in [
		("attention", &[("attention_backward_fp16", "fp16"), ("attention_backward_bf16", "bf16")][..]),
		("rnn", &[("one_gate_backward_fp16", "fp16"), ("one_gate_backward_bf16", "bf16")][..]),
		("gru", &[("three_gate_backward_fp16", "fp16"), ("three_gate_backward_bf16", "bf16")][..]),
		("lstm", &[("four_gate_backward_fp16", "fp16"), ("four_gate_backward_bf16", "bf16")][..]),
		("normalization", &[("normalization_backward_fp16", "fp16")][..]),
	] {
		let measure = |format: &str| {
			let (model, bundle) = (sequence_model(family, format), work.join(format!("{family}-{format}.ogdl")));
			save_first_epoch(&model, &data, &bundle);
			let trained = recipe.train().seed(SEED).lr(0.02).stop(0.0).epochs(400).run(&model, &data);
			assert!(trained.final_loss().is_finite(), "{family} training in {format} ends without a finite loss");
			let lowest = trained.loss.iter().flatten().copied().fold(trained.final_loss(), f64::min);
			(saved_gradient(&bundle), lowest / trained.initial_loss())
		};
		let (gradient, remaining) = measure("fp32");
		for &(name, format) in checks {
			let (narrow_gradient, narrow_remaining) = measure(format);
			let error = gradient_error(&narrow_gradient, &gradient);
			let bound = (REMAINING_FACTOR * remaining).max(REMAINING_FLOOR);
			report.record(name, error <= GRADIENT_TOLERANCE && remaining <= 0.5 && narrow_remaining <= bound,
				format!("gradient_error={error:.9} tolerance={GRADIENT_TOLERANCE} remaining_loss={narrow_remaining:.9} bound={bound:.9} fp32_remaining_loss={remaining:.9}"));
		}
	}
}

/// Integer layers train, are saved in the one block layout of their width, and
/// predict from it. A table without `train` trains them in fp32.
fn check_integer_storage(report: &mut Report, work: &Path, int4: bool) {
	let data = dataset(&work.join("features.csv"));
	let bound = 0.1 * feature_spread();
	for (name, bits, bytes) in [("integer_storage_int4", 4, 20), ("integer_storage_int8", 8, 34), ("integer_storage_int16", 16, 34), ("integer_storage_int32", 32, 34)] {
		if bits == 4 && !int4 {
			println!("check {name} SKIP this device has no int4 instruction");
			continue;
		}
		let bundle = work.join(format!("{name}.ogdl"));
		let run = train_integer(bits, &data, &bundle);
		let stored = bundle_field(&bundle, "tensor").iter().map(|tensor| tensor.rsplit(' ').next().map_or(0, str::len) / 2).collect::<Vec<_>>();
		let rows = (0..4).map(|row| (0..FEATURES).map(|column| feature(row, column)).collect::<Vec<_>>()).collect::<Vec<_>>();
		let worst = worst_absolute(&rows.iter().map(|row| recipe.predict(&bundle, row)[0]).collect::<Vec<_>>(), &rows.iter().map(|row| mean(row)).collect::<Vec<_>>());
		report.record(name, run.final_loss() < run.initial_loss() && stored == [bytes] && worst <= bound,
			format!("stored_bytes={stored:?} expected_bytes={bytes} worst_abs_err={worst:.9} bound={bound:.9} initial_loss={:.9e} final_loss={:.9e}", run.initial_loss(), run.final_loss()));
		if bits == 16 {
			let output = run_contract("train", &[("RECIPE_CONFIG", "stored")]);
			let stdout = String::from_utf8_lossy(&output.stdout);
			let default = stdout.lines().find_map(|line| line.strip_prefix("final_loss=")?.parse::<f64>().ok());
			report.record("integer_training_defaults_to_fp32", output.status.success() && default == Some(run.final_loss()), format!("{} final_loss={default:?} with_train_fp32={}", output.status, run.final_loss()));
		}
	}
}

/// A q4_0 tensor bound to an int4 layer: both layouts hold the weights exactly, and the
/// inputs are whole steps of an int8 activation, so the dot product has one value.
fn check_quantized_source(report: &mut Report, work: &Path) {
	let path = work.join("quantized.gguf");
	// Half a unit for each code. Byte `i` holds weight `i` low and weight `i + 16` high.
	let mut block = 0x3800u16.to_le_bytes().to_vec();
	block.extend((0u8..16).map(|index| index | (15 - index) << 4));
	write_gguf(&path, 1, &llama_metadata(), &[("source.weight", vec![32, 1], 2, block)]);
	let weight = |index: usize| {
		let code = if index < 16 { index as f64 } else { 31.0 - index as f64 };
		(code - 8.0) * 0.5
	};
	let inputs = (0..32).map(|index| 127.0 - 8.0 * index as f64).collect::<Vec<_>>();
	let want = inputs.iter().enumerate().map(|(index, input)| input * weight(index)).sum::<f64>();
	let file = Gguf::open(&path).expect("cannot open the quantized checkpoint");
	let got = file.infer(&recipe.model().no(bias).layer(1).int(4), &file.plan().named(&file, "source.weight"), &inputs, 32);
	let worst = worst_absolute(&got, &[want]);
	report.record("quantized_source_conversion", worst <= 1e-5, format!("produced={got:?} expected={want} tolerance=0.00001"));
}

/// Two positions of one attention head behind identity projections. The llama layout
/// turns neighbouring channels: base 4 gives the two pairs 1 and 1/2 radian for each
/// position, and the stored factors 1 and 2 divide those.
fn check_rope_factors(report: &mut Report, work: &Path) {
	let path = work.join("rope-factors.gguf");
	let (first, last) = ([2.0f32, 1.0, -1.0, 1.0], [1.0f32, 2.0, 1.0, -1.0]);
	let rows = [first, last, [0.0; 4], [0.0; 4]].concat();
	let identity = (0..16).map(|index| if index % 5 == 0 { 1.0 } else { 0.0 }).collect::<Vec<f32>>();
	write_dense_checkpoint(&path, vec![
		("token_embd.weight", vec![4, 4], rows),
		("blk.0.attn_q.weight", vec![4, 4], identity.clone()),
		("blk.0.attn_k.weight", vec![4, 4], identity.clone()),
		("blk.0.attn_v.weight", vec![4, 4], identity.clone()),
		("blk.0.attn_output.weight", vec![4, 4], identity.clone()),
		("output.weight", vec![4, 4], identity),
		("rope_freqs.weight", vec![2], vec![1.0, 2.0]),
	]);
	let attention = attn(1).fp(32).kv(1).fp(32).rope(neox, 4, 4.0).fp(32);
	let model = recipe.model().no(bias).embed(4, 4).fp(32).res([attention]).fp(32).layer(4).fp(32);
	let got = Gguf::open(&path).expect("cannot open the rotary checkpoint").place(&model, 2, &[]).infer(&[0.0, 1.0]);
	let (first, last) = (first.map(f64::from), last.map(f64::from));
	let expected = |angles: [f64; 2]| {
		let mut query = last;
		for (pair, angle) in angles.into_iter().enumerate() {
			let (left, right) = (last[2 * pair], last[2 * pair + 1]);
			(query[2 * pair], query[2 * pair + 1]) = (left * angle.cos() - right * angle.sin(), right * angle.cos() + left * angle.sin());
		}
		// The first position is not turned, and the last key turns with the query.
		let score = |key: [f64; 4]| query.iter().zip(key).map(|(query, key)| query * key).sum::<f64>() / 2.0;
		let share = 1.0 / (1.0 + (score(query) - score(first)).exp());
		(0..4).map(|channel| last[channel] + share * first[channel] + (1.0 - share) * last[channel]).collect::<Vec<_>>()
	};
	let want = expected([1.0, 0.25]);
	let worst = worst_absolute(&got, &want);
	report.record("proportional_rope_factors", worst <= 1e-5, format!("worst_abs_err={worst:.9} tolerance=0.00001 without_factors={:.9}", worst_absolute(&expected([1.0, 0.5]), &want)));
}

/// A bundle keeps the precision of every attention suffix: it resumes under the same
/// suffixes, and a model that differs in one of them does not overwrite it.
fn check_attention_suffixes(report: &mut Report, work: &Path) {
	let (data, bundle, spread) = (dataset(&work.join("features.csv")), work.join("attention-suffix.ogdl"), feature_spread());
	let trained = recipe.train().seed(SEED).lr(0.01).stop(0.0).epochs(60).save(&bundle).run(&suffix_model(""), &data);
	let resumed = recipe.train().seed(SEED).epochs(1).resume(&bundle).run(&suffix_model(""), &data);
	let moved = worst_absolute(trained.initial_predictions(), trained.predictions()) / spread;
	let drift = worst_absolute(resumed.initial_predictions(), trained.predictions()) / spread;
	report.record("attention_suffix_resume", trained.final_loss() < trained.initial_loss() && moved >= 5.0 * SUFFIX_DRIFT && drift <= SUFFIX_DRIFT,
		format!("drift_of_spread={drift:.9} tolerance={SUFFIX_DRIFT} trained_change_of_spread={moved:.9} final_loss={:.9e} resume_initial_loss={:.9e}", trained.final_loss(), resumed.initial_loss()));
	for (name, changed) in [("attention_suffix_attn_refused", "suffix-attn"), ("attention_suffix_kv_refused", "suffix-kv"), ("attention_suffix_qk_refused", "suffix-qk"), ("attention_suffix_rope_refused", "suffix-rope")] {
		check_refusal(report, name, changed, &[], "model mismatch not overwritten");
	}
}

/// The table's tolerance decides a comparison with a recorded decode: a shift inside it
/// passes, one outside it fails the run, and an exact profile on the processor accepts none.
fn check_reference_policy(report: &mut Report, work: &Path, cpu: bool) {
	let (recorded, shifted) = (work.join("recorded.bin"), work.join("shifted.bin"));
	let text = |path: &PathBuf| path.to_str().expect("reference path is not UTF-8").to_owned();
	for (name, table, shift, refusal) in [
		("reference_repeats", "recipe", 0.0, None),
		("reference_inside_tolerance", "recipe", 0.0005, None),
		("reference_outside_tolerance", "recipe", 0.01, Some("exceeds tolerance")),
		("reference_exact_profile", "llamacpp", 0.0005, cpu.then_some("(exact profile)")),
	] {
		let recording = run_contract("reference", &[("RECIPE_CONFIG", table), ("RECIPE_REFERENCE_WRITE", text(&recorded).as_str())]);
		assert!(recording.status.success(), "cannot record a reference: {}", String::from_utf8_lossy(&recording.stderr));
		let mut bytes = std::fs::read(&recorded).expect("the recorded reference is absent");
		// 24 bytes of header and 12 of step label precede the logits. Id 0 is suppressed, so id 1 stays the winner.
		let logit = 24 + 12 + 8..24 + 12 + 16;
		let value = f64::from_le_bytes(bytes[logit.clone()].try_into().unwrap()) + shift;
		bytes[logit].copy_from_slice(&value.to_le_bytes());
		std::fs::write(&shifted, bytes).expect("cannot write the shifted reference");
		let output = run_contract("reference", &[("RECIPE_CONFIG", table), ("RECIPE_REFERENCE", text(&shifted).as_str())]);
		let stderr = String::from_utf8_lossy(&output.stderr);
		let compared = stderr.contains(&format!("{REFERENCE_STEPS} steps compared"));
		let passed = match refusal {
			Some(reason) => !output.status.success() && stderr.contains(reason) && stderr.contains("reference logits comparison failed"),
			None => output.status.success(),
		};
		report.record(name, compared && passed, format!("table={table} shift={shift} {} {}", output.status, stderr.lines().filter(|line| line.starts_with("reference: ")).collect::<Vec<_>>().join("; ")));
	}
}

fn selected_devices() -> Vec<String> {
	std::env::var("RECIPE_DEVICE").map_or_else(|_| Vec::new(), |selection| device_names(&selection).expect("invalid device selection"))
}

fn shard_bundle(work: &Path, name: &str, devices: usize) -> PathBuf { work.join(format!("{name}-{devices}.ogdl")) }

/// Wide enough that the automatic placement expects a gain from a second device.
const SHARD_WIDTH: usize = 2048;

/// Two devices that share the rows compute the gradient one device computes over all of
/// them. The processor plays both when the selection names no other device.
fn check_sharded_training(report: &mut Report, work: &Path) {
	let mut devices = selected_devices();
	if devices.len() < 2 && devices.iter().all(|device| device.ends_with("cpu")) { devices = vec!["cpu".to_owned(); 2]; }
	let selection = devices.join(".");
	write_features(work);
	for (name, sharded) in [("sharded_fp16", "sharded-fp16"), ("sharded_bf16", "sharded-bf16")] {
		if devices.len() < 2 {
			println!("check {name} SKIP one selected device");
			continue;
		}
		let runs = [run_contract(sharded, &[("RECIPE_DEVICE", devices[0].as_str())]), run_contract(sharded, &[("RECIPE_DEVICE", selection.as_str())])];
		if let Some(failed) = runs.iter().find(|run| !run.status.success()) {
			report.record(name, false, format!("{} {}", failed.status, String::from_utf8_lossy(&failed.stderr).trim()));
			continue;
		}
		let trained = String::from_utf8_lossy(&runs[1].stdout).trim().to_owned();
		if trained != format!("trained on {}", devices.len()) {
			println!("check {name} SKIP the automatic placement {trained} of {} devices; build with multi-device = true", devices.len());
			continue;
		}
		let [single, shared] = [1, devices.len()].map(|count| saved_gradient(&shard_bundle(work, sharded, count)));
		let error = gradient_error(&shared, &single);
		report.record(name, error <= 2e-5, format!("devices={selection} {trained} gradient_values={} gradient_error={error:.9} tolerance=0.00002", single.iter().map(Vec::len).sum::<usize>()));
	}
}

fn write_features(work: &Path) { write_dataset(&work.join("features.csv"), FEATURE_ROWS, FEATURES, feature, mean); }

fn main() {
	let root = PathBuf::from(environment("RECIPE_SUITE_ROOT"));
	let work = PathBuf::from(environment("RECIPE_SUITE_WORK"));
	let evidence = PathBuf::from(environment("RECIPE_EVIDENCE"));
	std::fs::create_dir_all(&work).expect("cannot create the suite work directory");
	let trace_path = std::env::var_os("RECIPE_TRACE_PATH").map(PathBuf::from).unwrap_or_else(|| work.join("phases.log"));
	// Set the log destination before Recipe starts any workers.
	unsafe { std::env::set_var("RECIPE_TRACE_PATH", &trace_path); }
	if let Some(name) = std::env::args().skip_while(|argument| argument != "--contract").nth(1) { return contract(&name, &root, &work); }
	let linear_source = root.join("data/linear.csv");
	let multi_source = root.join("data/multi.csv");
	let mut report = Report { checks: Vec::new() };
	if std::env::var("RECIPE_SUITE_GROUP").as_deref() == Ok("decode-dies") { return decode_dies(&work); }
	// Select the LayerNorm group while keeping the checks on the public API.
	if let Ok(group) = std::env::var("RECIPE_SUITE_GROUP") && matches!(group.as_str(), "layer-norm" | "gpt2" | "sharded") {
		match group.as_str() {
			"layer-norm" => check_layer_norm(&mut report, &work),
			"sharded" => check_sharded_training(&mut report, &work),
			_ => assert!(std::env::var_os("RECIPE_LAYER_NORM_GGUF").is_some(), "the GPT-2 group requires RECIPE_LAYER_NORM_GGUF"),
		}
		check_gpt2_layer_norm(&mut report);
		let failed = report.checks.iter().filter(|check| !check.passed).map(|check| check.name).collect::<Vec<_>>();
		write_document(&evidence, &format!("{{\"schema\":\"recipe-{group}/1\",\"executed\":{},\"failed\":{}}}", report.checks.len(), failed.len()));
		assert!(failed.is_empty(), "{group} checks failed: {failed:?}");
		assert!(!report.checks.is_empty(), "no {group} check ran");
		println!("{group} PASS executed={}", report.checks.len());
		return;
	}
	if std::env::args().any(|argument| argument == "--split") {
		decode_split(&work, std::env::args().any(|argument| argument == "capped"));
		return;
	}
	if std::env::args().any(|argument| argument == "--indexer") {
		check_indexer(&mut report, &work);
		let failed = report.checks.iter().filter(|check| !check.passed).map(|check| check.name).collect::<Vec<_>>();
		assert!(failed.is_empty(), "indexer checks failed: {failed:?}");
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
	script_dependencies(&work, &mut report);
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
		("--indexer", None, "indexer"),
		("--indexer", Some("llamacpp"), "indexer_online"),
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

	// 7. Narrow precisions: gradients near both ends of the fp16 range must survive
	//    under either accumulator, at every precision family the bundle stores.
	check_narrow(&mut report, &root, &work);
	check_double_accumulator(&mut report);

	// 8. A per-layer embedding stepper: a whole sequence, a prefill, and a
	//    prefill followed by single steps must produce the same logits bits.
	let stepper = work.join("stepper.gguf");
	write_stepper_checkpoint(&stepper, 160, 0.0, 0.0);
	let score_model = score_model();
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
	// The checkpoint suppresses id 0, whose logit is the highest at every step.
	let greedy = placed.decode(&[0], &mut recipe.sampler().temperature(0.0), &[], 8);
	let unmasked = placed.prefill(&greedy.ids[..8]);
	report.record("sampler_suppression", unmasked[0] > unmasked[1] && greedy.ids.len() == 9 && greedy.ids[1..].iter().all(|id| *id != 0), format!("suppressed=0 generated={:?} last_logits={unmasked:?}", &greedy.ids[1..]));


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

	// 10. Precision, storage and refusal contracts, each in the process its settings need.
	let kind = device.rsplit(':').next().unwrap_or(device);
	let int4 = !kind.starts_with("nv");
	check_sharded_training(&mut report, &work);
	check_narrow_backward(&mut report, &work);
	check_attention_suffixes(&mut report, &work);
	check_integer_storage(&mut report, &work, int4);
	if int4 { check_quantized_source(&mut report, &work); } else { println!("check quantized_source_conversion SKIP this device has no int4 instruction"); }
	check_rope_factors(&mut report, &work);
	check_reference_policy(&mut report, &work, kind == "cpu");
	check_refusal(&mut report, "fp8_refused", "fp8", &[], "has no fp8 instruction");
	check_refusal(&mut report, "other_profile_refused", "profile", &[("RECIPE_CONFIG", "stored")], "saved precision profile is absent or differs");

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
	if traced.split().len() == 1 {
		report.record("single_device_receives_nothing", !trace.lines().any(|line| line.starts_with("received node=")), "a placement on one die has no records of received values".to_owned());
	} else {
		println!("check single_device_receives_nothing SKIP {} selected devices", traced.split().len());
	}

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
