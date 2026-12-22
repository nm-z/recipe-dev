//! The per-layer embedding of a real checkpoint on one device, small enough for a card with 1 GB: the token table, the
//! delta attention of layer 0 under its hyper-connections, the embedding block of layer 1 and the head mixer. It writes
//! every buffer the block reports as fp32, one row of channels for each position, so two devices can be compared.
//! Environment: PLE_MODEL, the first file of the checkpoint, and PLE_OUT, the folder for the values.
use recipe::*;

/// Ids below the 2560 channels of the output, which has no vocabulary projection.
const PLAIN: [u32; 13] = [760, 888, 279, 11, 1179, 424, 760, 279, 11, 888, 424, 1179, 279];

fn main() {
	let path = std::env::var("PLE_MODEL").expect("PLE_MODEL is absent");
	let folder = std::env::var("PLE_OUT").expect("PLE_OUT is absent");
	let data = recipe.data(path.as_str());
	let (width, vocabulary) = (qwen4exp.embedding_length, tokenizer.ggml.tokens.len());
	let (lanes, rank) = (qwen4exp.hyper_connection.count, qwen4exp.hyper_connection.low_rank);
	let scale = 1.0 / lanes as f64;
	let gate = HyperGate {
		read: recipe.model().no(bias).norm(rms).layer(rank).scale(scale).silu().layer(lanes * width).sigmoid(),
		write: recipe.model().no(bias).norm(rms).layer(lanes).scale(scale).sigmoid().scale(2.0),
		mean: scale,
	};
	let attention = recipe.model().delta(qwen4exp.ssm.time_step_rank, qwen4exp.ssm.conv_kernel)
		.keys(qwen4exp.ssm.group_count, qwen4exp.ssm.state_size).values(qwen4exp.ssm.state_size)
		.delta_norms(l2, rms)
		.delta_activations(Activation::Silu, Activation::Sigmoid)
		.delta_gates(Activation::Softplus, Activation::Sigmoid);
	let math = PleMath {
		key_norm: BlockNormalization::Rms,
		query_norm: BlockNormalization::Rms,
		output_norm: BlockNormalization::Rms,
		gate: PleGate::signed_root_sigmoid(1e-6, true),
		convolution: Activation::Silu,
	};
	let model = recipe.model().embed(vocabulary, width).hyper_gate(lanes, &attention, gate).ple(&ngram).ple_math(math);
	let report = recipe.infer().prompt_ids(PLAIN).tokens(1).log([hc_values, ple_values]).run(&model, &data);
	for line in report.memory.iter() { println!("memory {line}"); }
	for name in ["hc_combine", "ple_embd", "ple_gate", "ple_gated_value", "ple_conv_out", "ple_out"] {
		let tensor = report.tensors.iter().rev().find(|tensor| tensor.name == name).unwrap_or_else(|| panic!("{name} is not reported"));
		assert_eq!((tensor.dtype.as_str(), tensor.input_window), ("fp32", [0, 13]), "{name} has another layout");
		let [_, channels, length] = tensor.shape;
		let mut bytes = Vec::with_capacity(13 * channels * 4);
		for position in 0..13 { for channel in 0..channels { bytes.extend_from_slice(&tensor.bytes[(channel * length + position) * 4..][..4]); } }
		std::fs::write(format!("{folder}/{name}.f32"), bytes).expect("cannot write the values");
		println!("{name} {} {channels} channels", tensor.device);
	}
}
