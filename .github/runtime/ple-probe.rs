//! The per-layer embedding of a real checkpoint against llama.cpp: the row numbers, the values of the block for 13
//! tokens at once and for 12 and one more, and the bytes that a token moves. The model is the canonical definition of
//! `qwen4exp.rs`, ended after its embedding block.
use recipe::*;

const CONTEXT: usize = 16;
const PLAIN: [u32; 13] = [760, 3841, 13477, 37550, 33075, 888, 279, 15217, 5388, 11, 1179, 424, 68967];
const ENDED: [u32; 13] = [760, 3841, 13477, 37550, 33075, 248044, 279, 15217, 5388, 11, 1179, 424, 248044];
/// The names in the report of Recipe and in the reference.
const NAMES: [(&str, &str); 6] = [("ple_embd", "ple_embd"), ("hc_combine", "ple_in"), ("ple_gate", "ple_gate"), ("ple_gated_value", "ple_gated_value"), ("ple_conv_out", "ple_conv_out"), ("ple_out", "ple_out")];

fn hyper_gate(lanes: usize, rank: usize, width: usize) -> HyperGate {
	let scale = 1.0 / lanes as f64;
	HyperGate {
		read: recipe.model().no(bias).norm(rms).layer(rank).scale(scale).silu().layer(lanes * width).sigmoid(),
		write: recipe.model().no(bias).norm(rms).layer(lanes).scale(scale).sigmoid().scale(2.0),
		mean: scale,
	}
}

fn model() -> Model {
	let (width, vocabulary) = (qwen4exp.embedding_length, tokenizer.ggml.tokens.len());
	let (lanes, rank) = (qwen4exp.hyper_connection.count, qwen4exp.hyper_connection.low_rank);
	let attention = recipe.model().delta(qwen4exp.ssm.time_step_rank, qwen4exp.ssm.conv_kernel)
		.keys(qwen4exp.ssm.group_count, qwen4exp.ssm.state_size).values(qwen4exp.ssm.state_size)
		.delta_norms(l2, rms)
		.delta_activations(Activation::Silu, Activation::Sigmoid)
		.delta_gates(Activation::Softplus, Activation::Sigmoid);
	let scoring = match qwen4exp.expert_gating_func { 1 => Scoring::Softmax, 2 => Scoring::Sigmoid, value => panic!("unknown expert gating function {value}") };
	let shared = match qwen4exp.expert_shared_feed_forward_length {
		0 => SharedExpert::None,
		width => SharedExpert::Gated { count: width / qwen4exp.expert_feed_forward_length, gate: Activation::Sigmoid },
	};
	let experts = recipe.model().gguf_moe(qwen4exp.expert_count, qwen4exp.expert_used_count, qwen4exp.expert_feed_forward_length,
		Activation::Silu, scoring, qwen4exp.expert_weights_norm, shared, 1.0, false);
	let math = PleMath {
		key_norm: BlockNormalization::Rms,
		query_norm: BlockNormalization::Rms,
		output_norm: BlockNormalization::Rms,
		gate: PleGate::signed_root_sigmoid(1e-6, true),
		convolution: Activation::Silu,
	};
	assert_eq!(qwen4exp.ple.layers.len(), 1, "the checkpoint holds one per-layer embedding");
	recipe.model().embed(vocabulary, width)
		.hyper_gate(lanes, &attention, hyper_gate(lanes, rank, width))
		.hyper_gate(lanes, &experts, hyper_gate(lanes, rank, width))
		.ple(&ngram).ple_math(math)
		.layer(vocabulary)
}

/// The channels of the last node called `name` at `position`, from the pass whose window computed it.
fn channels(tensors: &[TensorObservation], name: &str, position: usize) -> Vec<f32> {
	window(tensors.iter().rev(), name, position)
}

fn window<'a>(mut tensors: impl Iterator<Item = &'a TensorObservation>, name: &str, position: usize) -> Vec<f32> {
	let tensor = tensors.find(|tensor| tensor.name == name && (tensor.input_window[0] as usize..tensor.input_window[1] as usize).contains(&position))
		.unwrap_or_else(|| panic!("{name} is not reported at position {position}"));
	assert_eq!(tensor.dtype, "fp32", "{name} has another type");
	let [_, width, length] = tensor.shape;
	assert_eq!(length, CONTEXT, "{name} holds another window");
	(0..width).map(|channel| f32::from_le_bytes(tensor.bytes[(channel * length + position) * 4..][..4].try_into().unwrap())).collect()
}

fn reference(run: &str, name: &str) -> Vec<f32> {
	reference_file(&format!("{run}.{name}.f32"))
}

fn reference_file(name: &str) -> Vec<f32> {
	let path = format!("{}/{name}", std::env::var("PLE_REFERENCE").expect("PLE_REFERENCE is absent"));
	std::fs::read(&path).unwrap_or_else(|error| panic!("{path}: {error}")).chunks_exact(4).map(|value| f32::from_le_bytes(value.try_into().unwrap())).collect()
}

fn against(run: &str, tensors: &[TensorObservation]) -> bool {
	let mut within = true;
	for (ours, theirs) in NAMES {
		let want = reference(run, theirs);
		let got = (0..13).flat_map(|position| channels(tensors, ours, position)).collect::<Vec<_>>();
		assert_eq!(got.len(), want.len(), "{ours} has another size");
		let (low, high) = want.iter().fold((f32::INFINITY, f32::NEG_INFINITY), |(low, high), value| (low.min(*value), high.max(*value)));
		let (at, worst) = got.iter().zip(&want).map(|(got, want)| (got - want).abs()).enumerate().max_by(|left, right| left.1.total_cmp(&right.1)).unwrap();
		let mean = got.iter().zip(&want).map(|(got, want)| f64::from((got - want).abs())).sum::<f64>() / want.len() as f64;
		let equal = got.iter().zip(&want).filter(|(got, want)| got.to_bits() == want.to_bits()).count();
		let share = worst / (high - low);
		within &= share < 0.1;
		println!("{run}\t{theirs}\tvalues {}\trange {low:.6}..{high:.6}\tworst {worst:.3e} = {:.4}% of the range at position {}\tmean {mean:.3e}\tequal bits {equal}", want.len(), 100.0 * share, at / (want.len() / 13));
	}
	within
}

fn energy(values: impl Iterator<Item = f32>) -> f64 {
	values.map(|value| f64::from(value).powi(2)).sum()
}

/// The root mean square of the difference over that of the reference, for each of the 13 tokens.
fn by_position(run: &str, name: &str, got: &[f32], want: &[f32]) {
	assert_eq!(got.len(), want.len(), "{name} has another size");
	let width = want.len() / 13;
	let shares = got.chunks(width).zip(want.chunks(width)).map(|(got, want)| format!("{:.4}", (energy(got.iter().zip(want).map(|(got, want)| got - want)) / energy(want.iter().copied())).sqrt())).collect::<Vec<_>>();
	let slope = got.iter().zip(want).map(|(got, want)| f64::from(got * want)).sum::<f64>() / energy(want.iter().copied());
	println!("{run}\tstep {name}\tslope {slope:.4}\trelative error by position {}", shares.join(" "));
}

/// Every step of layer 0 against llama.cpp. What a branch adds to the stream is taken back out of the combined stream.
fn steps(tensors: &[TensorObservation], file: &Gguf, ids: &[u32]) {
	let nth = |name: &'static str, count: usize| (0..13).flat_map(|position| window(tensors.iter().filter(|tensor| tensor.name == name).skip(count), name, position)).collect::<Vec<_>>();
	let embedding = file.tensor("token_embd.weight").expect("token_embd.weight is absent");
	let mut stream = ids.iter().flat_map(|id| { let row = file.row(embedding, *id as usize).unwrap(); (0..4).flat_map(move |_| row.clone()).map(|value| value as f32) }).collect::<Vec<_>>();
	for (branch, label, parts) in [(0, "attention", &["linear_attn_out.1"][..]), (1, "experts", &["ffn_moe_out.1", "ffn_shexp_gated.1"][..])] {
		let (inject, mixed, combined) = (nth("hc_inject", branch), nth("hc_mixed", branch), nth("hc_combine", branch));
		// Recipe reports the weight of each lane, llama.cpp the value under its sigmoid.
		let want = reference("whole", &format!("hc_inject.{}", branch + 1)).into_iter().map(|value| 2.0 / (1.0 + (-value).exp())).collect::<Vec<f32>>();
		by_position("whole", &format!("{label} lane weight"), &inject, &want);
		by_position("whole", &format!("{label} hc_mixed"), &mixed, &reference("whole", &format!("hc_mixed.{}", branch + 1)));
		let added = (0..13).flat_map(|position| {
			let weight = inject[position * 4];
			let (after, before) = (&combined[position * 10240..][..2560], &stream[position * 10240..][..2560]);
			after.iter().zip(before).map(|(after, before)| (after - before) / weight).collect::<Vec<_>>()
		}).collect::<Vec<_>>();
		let mut theirs = vec![0.0; added.len()];
		for part in parts { for (sum, value) in theirs.iter_mut().zip(reference("whole", part)) { *sum += value; } }
		by_position("whole", &format!("{label} output"), &added, &theirs);
		by_position("whole", &format!("{label} hc_combine"), &combined, &reference("whole", if branch == 0 { "hc_combine.1" } else { "ple_in" }));
		stream = combined;
	}
}

/// The first and the last row of every weight of the two layers against ggml's own decoder.
fn weights(file: &Gguf) -> bool {
	let mut same = true;
	let mut names = std::fs::read_dir(std::env::var("PLE_REFERENCE").unwrap()).unwrap().filter_map(|entry| Some(entry.unwrap().file_name().to_str()?.strip_prefix("weight.")?.strip_suffix(".f32")?.to_owned())).collect::<Vec<_>>();
	names.sort();
	for name in names {
		let tensor = file.tensor(&name).unwrap_or_else(|| panic!("{name} is absent"));
		let want = reference_file(&format!("weight.{name}.f32"));
		// llama.cpp views a norm scale as one row for each lane.
		let width = want.len() / 2;
		let rows = tensor.shape.iter().product::<u64>() as usize / width;
		let got = if tensor.shape[0] as usize == width {
			[0, rows - 1].iter().flat_map(|row| file.row(tensor, *row).unwrap()).collect::<Vec<_>>()
		} else {
			let whole = file.values(tensor).unwrap();
			[&whole[..width], &whole[whole.len() - width..]].concat()
		};
		let worst = got.iter().zip(&want).map(|(got, want)| (got - f64::from(*want)).abs()).fold(0.0, f64::max);
		let largest = want.iter().map(|value| f64::from(value.abs())).fold(0.0, f64::max);
		same &= worst <= 1e-6 * largest;
		println!("weight\t{name}\ttype {}\t{rows} rows of {width}\tworst {worst:.3e} of {largest:.3e}", tensor.kind);
	}
	same
}

/// The formula of the block in fp64, written from the reference and apart from both programs: what it gives for the
/// input that a program reported has to be what that program reported as its output.
struct Formula { key: Vec<f64>, value: Vec<f64>, norm_key: Vec<f64>, norm_query: Vec<f64>, norm_conv: Vec<f64>, taps: Vec<f64>, epsilon: f64 }

impl Formula {
	fn new(file: &Gguf) -> Self {
		let read = |name: &str| { let name = format!("blk.1.ple_{name}.weight"); file.values(file.tensor(&name).unwrap_or_else(|| panic!("{name} is absent"))).unwrap() };
		Self { key: read("key"), value: read("value"), norm_key: read("norm_key"), norm_query: read("norm_query"), norm_conv: read("norm_conv"), taps: read("conv1d"), epsilon: qwen4exp.attention.layer_norm_rms_epsilon }
	}
	fn norm(&self, values: &[f64], scale: &[f64]) -> Vec<f64> {
		values.chunks(2560).zip(scale.chunks(2560)).flat_map(|(lane, scale)| {
			let root = (lane.iter().map(|value| value * value).sum::<f64>() / 2560.0 + self.epsilon).sqrt();
			lane.iter().zip(scale).map(move |(value, scale)| value / root * scale)
		}).collect()
	}
	fn check(&self, program: &str, read: impl Fn(&str) -> Vec<f32>) -> f64 {
		let wide = |name: &str| read(name).into_iter().map(f64::from).collect::<Vec<_>>();
		let (rows, input) = (wide("ple_embd"), wide("ple_in"));
		let project = |matrix: &[f64], row: &[f64]| matrix.chunks(2560).map(|weights| weights.iter().zip(row).map(|(weight, value)| weight * value).sum::<f64>()).collect::<Vec<_>>();
		let (mut gates, mut gated, mut normalized) = (Vec::new(), Vec::new(), Vec::new());
		for position in 0..13 {
			let row = &rows[position * 2560..][..2560];
			let key = self.norm(&project(&self.key, row), &self.norm_key);
			let query = self.norm(&input[position * 10240..][..10240], &self.norm_query);
			let value = project(&self.value, row);
			let mut out = Vec::new();
			for lane in 0..4 {
				let score = (0..2560).map(|index| key[lane * 2560 + index] * query[lane * 2560 + index]).sum::<f64>() / 2560.0_f64.sqrt();
				let gate = 1.0 / (1.0 + (-score.signum() * score.abs().max(1e-6).sqrt()).exp());
				gates.push(gate);
				out.extend(value.iter().map(|value| value * gate));
			}
			normalized.push(self.norm(&out, &self.norm_conv));
			gated.extend(out);
		}
		let convolved = (0..13).flat_map(|position| (0..10240).map(|channel| {
			let sum = (0..4).filter(|tap| position >= (3 - tap) * 3).map(|tap| self.taps[channel * 4 + tap] * normalized[position - (3 - tap) * 3][channel]).sum::<f64>();
			sum / (1.0 + (-sum).exp())
		}).collect::<Vec<_>>()).collect::<Vec<_>>();
		let out = input.iter().zip(&gated).zip(&convolved).map(|((input, gated), convolved)| input + gated + convolved).collect::<Vec<_>>();
		[("ple_gate", gates), ("ple_gated_value", gated), ("ple_conv_out", convolved), ("ple_out", out)].into_iter().map(|(name, want)| {
			let got = wide(name);
			assert_eq!(got.len(), want.len(), "{name} has another size");
			let (low, high) = want.iter().fold((f64::INFINITY, f64::NEG_INFINITY), |(low, high), value| (low.min(*value), high.max(*value)));
			let worst = got.iter().zip(&want).map(|(got, want)| (got - want).abs()).fold(0.0, f64::max);
			println!("formula\t{program}\t{name}\tworst {worst:.3e} = {:.5}% of the range {low:.6}..{high:.6}", 100.0 * worst / (high - low));
			worst / (high - low)
		}).fold(0.0, f64::max)
	}
}

fn main() {
	let path = std::env::var("PLE_MODEL").expect("PLE_MODEL is absent");
	let data = recipe.data(path.as_str());
	let model = model();
	let mut passed = true;
	for (run, ids) in [("whole", PLAIN), ("ended", ENDED)] {
		let rows = (0..13).map(|position| ngram.rows(&ids, position).iter().map(usize::to_string).collect::<Vec<_>>().join(" ")).collect::<Vec<_>>();
		let file = format!("{}/{run}.rows.txt", std::env::var("PLE_REFERENCE").unwrap());
		let same = std::fs::read_to_string(&file).unwrap().lines().eq(rows.iter().map(String::as_str));
		println!("{run}\trows\t13 tokens of 16 rows\tequal to llama.cpp {same}\tfirst token {}", rows[0]);
		passed &= same;
	}
	let ask = |ids: &[u32], count: usize| recipe.infer().prompt_ids(ids).tokens(count).log([hc_values, ple_values]).run(&model, &data);
	let file = recipe.gguf(&path);
	passed &= std::env::var_os("PLE_ONLY").is_some() || weights(&file);
	let whole = ask(&PLAIN, 1);
	if std::env::var_os("PLE_ONLY").is_some() {
		steps(&whole.tensors, &file, &PLAIN);
		assert!(against("whole", &whole.tensors), "the per-layer embedding differs");
		return;
	}
	steps(&whole.tensors, &file, &PLAIN);
	let formula = Formula::new(&file);
	let ours = |name: &str| -> Vec<f32> { let name = if name == "ple_in" { "hc_combine" } else { name }; (0..13).flat_map(|position| channels(&whole.tensors, name, position)).collect() };
	passed &= formula.check("recipe", ours) < 1e-3;
	passed &= formula.check("llama.cpp", |name| reference("whole", name)) < 0.1;
	passed &= against("whole", &whole.tensors);
	passed &= against("ended", &ask(&ENDED, 1).tensors);
	let stepped = ask(&PLAIN[..12], 2);
	let next = stepped.output_ids[0];
	let mut longer = PLAIN[..12].to_vec();
	longer.push(next);
	let direct = ask(&longer, 1);
	for (name, _) in NAMES {
		let (step, once) = (channels(&stepped.tensors, name, 12), channels(&direct.tensors, name, 12));
		let worst = step.iter().zip(&once).map(|(step, once)| (step - once).abs()).fold(0.0_f32, f32::max);
		let equal = step.iter().zip(&once).filter(|(step, once)| step.to_bits() == once.to_bits()).count();
		let span = once.iter().fold((f32::INFINITY, f32::NEG_INFINITY), |(low, high), value| (low.min(*value), high.max(*value)));
		println!("12+1 against 13, id {next}\t{name}\tworst {worst:.3e}\trange {:.6}..{:.6}\tequal bits {equal} of {}", span.0, span.1, once.len());
		passed &= worst <= 1e-3 * (span.1 - span.0) && span.0 != span.1;
	}
	let placed = file.place(&model, CONTEXT, &[]);
	let (name, rows, row) = ngram.table();
	println!("moved {} bytes a token\t{name} holds {rows} rows of {row} bytes = {} bytes\tresident {:?}", placed.moved_bytes(), rows * row, placed.resident_bytes());
	passed &= placed.moved_bytes() == 16 * row && placed.resident_bytes().iter().all(|bytes| *bytes < rows * row);
	println!("PLE {}", if passed { "PASS" } else { "FAIL" });
	assert!(passed, "the per-layer embedding differs");
}
