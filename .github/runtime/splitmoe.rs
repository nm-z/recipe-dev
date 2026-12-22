//! Issue 1120: a mixture of experts on one part of the processor and on two.
//! splitmoe q8_0|q2_0 none|ungated OUT writes the logits; splitmoe cmp A B compares two of them.
use recipe::*;

const WIDTH: usize = 256;
const HIDDEN: usize = 128;
const EXPERTS: usize = 4;

fn main() {
	let arguments = std::env::args().skip(1).collect::<Vec<_>>();
	if arguments[0] == "cmp" { return compare(&arguments[1], &arguments[2]); }
	let (quantized, shared, out) = (arguments[0] == "q2_0", arguments[1] == "ungated", &arguments[2]);
	let mut state = 0x9E37_79B9_7F4A_7C15_u64;
	let mut next = || { state ^= state << 13; state ^= state >> 7; state ^= state << 17; state };
	let dense = |values: Vec<f32>| values.into_iter().flat_map(f32::to_le_bytes).collect::<Vec<u8>>();
	// Weights of -1, 0, 1 and 2 scales: Q2_0 holds them in 18 bytes for 64, Q8_0 holds the same ones in 34 bytes for 32.
	let mut table = |columns: usize, rows: usize| {
		let mut bytes = Vec::new();
		for block in 0..columns * rows / 64 {
			let scale = ((10 + (block % 3) as u16) << 10).to_le_bytes();
			let codes = (0..64).map(|_| (next() >> 24) as u8 & 3).collect::<Vec<_>>();
			if quantized {
				bytes.extend(scale);
				bytes.extend(codes.chunks(4).map(|lane| lane.iter().rev().fold(0_u8, |byte, code| byte << 2 | code)));
			} else {
				for half in codes.chunks(32) { bytes.extend(scale); bytes.extend(half.iter().map(|code| code.wrapping_sub(1))); }
			}
		}
		bytes
	};
	let kind = if quantized { 42_u32 } else { 8 };
	let embedding = (0..WIDTH * WIDTH).map(|at| if at % WIDTH == 0 { if at / WIDTH % 2 == 0 { 4.0 } else { -4.0 } } else { ((at * 7919) % 2001) as f32 / 1000.0 - 1.0 }).collect::<Vec<f32>>();
	let router = (0..WIDTH * EXPERTS).map(|at| if at % WIDTH != 0 { 0.0 } else if at / WIDTH < 2 { 0.5 } else { -0.5 }).collect::<Vec<f32>>();
	let identity = (0..WIDTH * WIDTH).map(|at| if at % WIDTH == at / WIDTH { 1.0 } else { 0.0 }).collect::<Vec<f32>>();
	let mut tensors = vec![
		("token_embd.weight", vec![WIDTH, WIDTH], 0, dense(embedding)),
		("blk.0.ffn_gate_inp.weight", vec![WIDTH, EXPERTS], 0, dense(router)),
		("blk.0.ffn_gate_exps.weight", vec![WIDTH, HIDDEN, EXPERTS], kind, table(WIDTH, HIDDEN * EXPERTS)),
		("blk.0.ffn_up_exps.weight", vec![WIDTH, HIDDEN, EXPERTS], kind, table(WIDTH, HIDDEN * EXPERTS)),
		("blk.0.ffn_down_exps.weight", vec![HIDDEN, WIDTH, EXPERTS], kind, table(HIDDEN, WIDTH * EXPERTS)),
		("output.weight", vec![WIDTH, WIDTH], 0, dense(identity)),
	];
	if shared {
		tensors.push(("blk.0.ffn_gate_shexp.weight", vec![WIDTH, HIDDEN], kind, table(WIDTH, HIDDEN)));
		tensors.push(("blk.0.ffn_up_shexp.weight", vec![WIDTH, HIDDEN], kind, table(WIDTH, HIDDEN)));
		tensors.push(("blk.0.ffn_down_shexp.weight", vec![HIDDEN, WIDTH], kind, table(HIDDEN, WIDTH)));
	}
	let path = format!("{out}.gguf");
	write(&path, &tensors);
	let file = Gguf::open(std::path::Path::new(&path)).unwrap();
	let expert = if shared { SharedExpert::Ungated { count: 1 } } else { SharedExpert::None };
	let routed = recipe.model().gguf_moe(EXPERTS, 2, HIDDEN, Activation::Silu, Scoring::Softmax, true, expert, 1.0, false).fp(32);
	let model = recipe.model().no(bias).embed(WIDTH, WIDTH).fp(32).res([Block::from(routed)]).layer(WIDTH).fp(32);
	let placed = file.place(&model, 4, &[]);
	let mut logits = Vec::new();
	for count in 1..4_u32 { logits.extend(placed.prefill(&(0..count).collect::<Vec<_>>())); }
	logits.extend(placed.step(3));
	std::fs::write(out, logits.iter().flat_map(|value| value.to_le_bytes()).collect::<Vec<u8>>()).unwrap();
	println!("{} parts={}", arguments.join(" "), placed.resident_bytes().len());
}
fn write(path: &str, tensors: &[(&str, Vec<usize>, u32, Vec<u8>)]) {
	let text = |out: &mut Vec<u8>, value: &str| { out.extend((value.len() as u64).to_le_bytes()); out.extend(value.as_bytes()); };
	let mut out = b"GGUF".to_vec();
	out.extend(3u32.to_le_bytes());
	out.extend((tensors.len() as u64).to_le_bytes());
	out.extend(1u64.to_le_bytes());
	text(&mut out, "general.architecture");
	out.extend(8u32.to_le_bytes());
	text(&mut out, "llama");
	let mut data = Vec::new();
	for (name, shape, kind, bytes) in tensors {
		text(&mut out, name);
		out.extend((shape.len() as u32).to_le_bytes());
		for size in shape { out.extend((*size as u64).to_le_bytes()); }
		out.extend(kind.to_le_bytes());
		out.extend((data.len() as u64).to_le_bytes());
		data.extend_from_slice(bytes);
		data.resize(data.len().next_multiple_of(32), 0);
	}
	out.resize(out.len().next_multiple_of(32), 0);
	out.extend(data);
	std::fs::write(path, out).unwrap();
}
fn compare(left: &str, right: &str) {
	let read = |path: &str| std::fs::read(path).unwrap().chunks_exact(8).map(|bytes| f64::from_le_bytes(bytes.try_into().unwrap())).collect::<Vec<_>>();
	let (left, right) = (read(left), read(right));
	for (window, (left, right)) in left.chunks(WIDTH).zip(right.chunks(WIDTH)).enumerate() {
		let off = (0..WIDTH).filter(|at| (left[*at] - right[*at]).abs() > 1e-4).collect::<Vec<_>>();
		let worst = left.iter().zip(right).map(|(left, right)| (left - right).abs()).fold(0.0, f64::max);
		println!("  window {window}: worst={worst:.6} channels_off={} first_off={:?}", off.len(), off.first().map(|at| (*at, left[*at], right[*at])));
	}
}
