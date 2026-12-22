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
/// `large.csv` is `linear.csv` with both columns scaled by this factor, so the summed
/// gradients pass the largest fp16 number.
const LARGE_SCALE: f64 = 256.0;
/// Worst relative error of a tensor's narrow gradient. bf16 rounds each factor by up
/// to 0.4%, and a derivative that a narrow format flushed is wrong by 100%.
const GRADIENT_TOLERANCE: f64 = 0.05;
/// A narrow run may keep this many times the share of its initial loss the fp32 run
/// keeps, or the share below which the 8 significant bits of bf16 decide.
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
		("token_embd.weight", vec![3, 3], 0, fp32_bytes(&[1.0, 2.0, 4.0, -2.0, 0.0, 3.0, 7.0, 7.0, 7.0])),
		("output.weight", vec![3, 3], 0, fp32_bytes(&[1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0])),
	];
	if scale { tensors.push(("output_norm.weight", vec![3], 0, fp32_bytes(&[2.0, -3.0, 0.5]))); }
	if shift { tensors.push(("output_norm.bias", vec![3], 0, fp32_bytes(&[0.25, -0.5, 1.0]))); }
	let mut metadata = llama_metadata();
	gguf_text(&mut metadata, "llama.attention.layer_norm_epsilon");
	metadata.extend_from_slice(&12u32.to_le_bytes());
	metadata.extend_from_slice(&0.25f64.to_le_bytes());
	write_gguf(path, 2, &metadata, &tensors);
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
			let model = recipe.model().no(bias).layer(1);
			let model = if name.ends_with("bf16") { model.bf(16) } else { model.fp(16) };
			let trained = save_first_epoch(&model.loss(mse), &features(), &shard_bundle(work, name, selected_devices().len()));
			println!("trained on {}", trained.memory.iter().filter(|line| !line.contains("memory: input 0 bytes")).count());
		}
		_ => {
			let changed = name.strip_prefix("suffix-").unwrap_or_else(|| panic!("unknown contract {name}"));
			recipe.train().seed(SEED).epochs(1).resume(work.join("attention-suffix.ogdl")).run(&suffix_model(changed), &features());
		}
	}
}

/// Trains `y = 3x + 7` in fp16 and bf16 over `small.csv`, whose gradients sit near the
/// bottom of the fp16 range, and over the same relation scaled by `LARGE_SCALE`, whose
/// gradients pass its top. Each fit must reach the closed form, and a saved bundle must
/// resume from the state it left.
fn check_narrow(report: &mut Report, root: &Path, work: &Path) {
	let large = work.join("large.csv");
	write_dataset(&large, LINEAR_ROWS, 1, |row, _| (row as f64 - 64.0) / 8.0 * LARGE_SCALE, |inputs| LINEAR_SLOPE * inputs[0] + LINEAR_INTERCEPT * LARGE_SCALE);
	let (small, large) = (dataset(&root.join("data/small.csv")), dataset(&large));
	for (name, model, data, scale) in [
		("narrow_fp16", recipe.model().layer(1).fp(16), &small, NARROW_SCALE),
		("narrow_bf16", recipe.model().layer(1).bf(16), &small, NARROW_SCALE),
		("large_fp16", recipe.model().layer(1).fp(16), &large, LARGE_SCALE),
		("large_bf16", recipe.model().layer(1).bf(16), &large, LARGE_SCALE),
	] {
		let (model, saved) = (model.loss(mse), work.join(format!("{name}.ogdl")));
		let run = recipe.train().seed(SEED).lr(RATE).epochs(EPOCHS).save(&saved).run(&model, data);
		let targets = linear_targets().into_iter().map(|value| value * scale);
		let worst = worst_absolute(&sorted(run.predictions().iter().copied()), &sorted(targets)) / scale;
		let resumed = recipe.train().seed(SEED).lr(RATE).epochs(10).resume(&saved).save(&saved).run(&model, data);
		let resumes = resumed.initial_loss().is_finite() && resumed.initial_loss() <= 2.0 * run.final_loss();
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
/// and training reaches a loss near that of the fp32 run.
fn check_narrow_backward(report: &mut Report, work: &Path) {
	let path = work.join("sequence.csv");
	write_dataset(&path, 256, 4, |row, column| (row >> (2 * column) & 3) as f64 / 2.0 - 0.75, |inputs| inputs.iter().sum::<f64>() * NARROW_SCALE);
	let data = dataset(&path);
	for (family, names) in [
		("attention", ["attention_backward_fp16", "attention_backward_bf16"]),
		("rnn", ["one_gate_backward_fp16", "one_gate_backward_bf16"]),
		("gru", ["three_gate_backward_fp16", "three_gate_backward_bf16"]),
		("lstm", ["four_gate_backward_fp16", "four_gate_backward_bf16"]),
		("normalization", ["normalization_backward_fp16", "normalization_backward_bf16"]),
	] {
		let measure = |format: &str| {
			let (model, bundle) = (sequence_model(family, format), work.join(format!("{family}-{format}.ogdl")));
			save_first_epoch(&model, &data, &bundle);
			let trained = recipe.train().seed(SEED).lr(0.02).stop(0.0).epochs(200).run(&model, &data);
			(saved_gradient(&bundle), trained.final_loss() / trained.initial_loss())
		};
		let (gradient, remaining) = measure("fp32");
		for (name, format) in names.into_iter().zip(["fp16", "bf16"]) {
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
	let square = |name: &'static str, values: &[f32]| (name, vec![4, 4], 0, fp32_bytes(values));
	write_gguf(&path, 1, &llama_metadata(), &[
		square("token_embd.weight", &rows),
		square("blk.0.attn_q.weight", &identity),
		square("blk.0.attn_k.weight", &identity),
		square("blk.0.attn_v.weight", &identity),
		square("blk.0.attn_output.weight", &identity),
		square("output.weight", &identity),
		("rope_freqs.weight", vec![2], 0, fp32_bytes(&[1.0, 2.0])),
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

/// Two devices that share the rows compute the gradient one device computes over all of them.
fn check_sharded_training(report: &mut Report, work: &Path) {
	let devices = selected_devices();
	write_features(work);
	for (name, sharded) in [("sharded_fp16", "sharded-fp16"), ("sharded_bf16", "sharded-bf16")] {
		if devices.len() < 2 {
			println!("check {name} SKIP one selected device");
			continue;
		}
		let runs = [run_contract(sharded, &[("RECIPE_DEVICE", devices[0].as_str())]), run_contract(sharded, &[])];
		if let Some(failed) = runs.iter().find(|run| !run.status.success()) {
			report.record(name, false, format!("{} {}", failed.status, String::from_utf8_lossy(&failed.stderr).trim()));
			continue;
		}
		let trained = String::from_utf8_lossy(&runs[1].stdout).trim().to_owned();
		if trained != format!("trained on {}", devices.len()) {
			println!("check {name} SKIP the automatic placement {trained} of {} devices; build with multi-device = true", devices.len());
			continue;
		}
		let [single, shared] = [1, devices.len()].map(|count| saved_gradient(&shard_bundle(work, sharded, count)).concat());
		let largest = single.iter().fold(0.0f64, |largest, value| largest.max(value.abs()));
		let worst = worst_absolute(&shared, &single) / largest;
		report.record(name, largest > 0.0 && worst <= 2e-5, format!("devices={} {trained} gradient_values={} worst_error_of_largest={worst:.9} tolerance=0.00002", devices.join("."), single.len()));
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

	// Each process describes one GGUF model. Isolate these fixtures from the stepper below.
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
	for (mode, config, name) in [
		("--attention", None, "attention_fp16_kv_wide_sum"),
		("--attention-rescale", None, "attention_fp16_kv_wide_rescale"),
		("--attention", Some("llamacpp"), "attention_online_fp16_kv_wide_sum"),
		("--attention-rescale", Some("llamacpp"), "attention_online_fp16_kv_wide_rescale"),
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
	if traced.split().len() == 1 {
		report.record("single_device_has_no_exchange", !trace.lines().any(|line| line.starts_with("exchange phase ")), "ordinary placement has no exchange phase records".to_owned());
	} else {
		println!("check single_device_has_no_exchange SKIP {} selected devices", traced.split().len());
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
