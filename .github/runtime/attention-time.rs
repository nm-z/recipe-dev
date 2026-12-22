//! Times one attention head of 128 coordinates at the end of a long context, in whichever cache the build has. The model is
//! one attention block with random weights, written here. TIME_CONTEXTS names the contexts and TIME_FILE the file to write.
use recipe::*;

const WIDTH: usize = 128;
const VOCABULARY: usize = 64;
const WINDOW: usize = 128;

fn text(out: &mut Vec<u8>, value: &str) {
	out.extend((value.len() as u64).to_le_bytes());
	out.extend(value.as_bytes());
}

fn write(path: &str) {
	let names = ["token_embd.weight", "blk.0.attn_q.weight", "blk.0.attn_k.weight", "blk.0.attn_v.weight", "blk.0.attn_output.weight", "output.weight"];
	let mut out = b"GGUF".to_vec();
	out.extend(3u32.to_le_bytes());
	out.extend((names.len() as u64).to_le_bytes());
	out.extend(1u64.to_le_bytes());
	text(&mut out, "general.architecture");
	out.extend(8u32.to_le_bytes());
	text(&mut out, "llama");
	let (mut data, mut state) = (Vec::new(), 17u32);
	for name in names {
		let rows = if name.starts_with("blk") { WIDTH } else { VOCABULARY };
		text(&mut out, name);
		out.extend(2u32.to_le_bytes());
		out.extend((WIDTH as u64).to_le_bytes());
		out.extend((rows as u64).to_le_bytes());
		out.extend(0u32.to_le_bytes());
		out.extend((data.len() as u64).to_le_bytes());
		for _ in 0..rows * WIDTH {
			state ^= state << 13;
			state ^= state >> 17;
			state ^= state << 5;
			data.extend(((state as f32 / u32::MAX as f32 - 0.5) * 0.3).to_le_bytes());
		}
	}
	while out.len() % 32 != 0 { out.push(0); }
	out.extend(data);
	std::fs::write(path, out).expect("cannot write the model");
}

fn attention(placed: &Placed) -> f64 {
	let seconds = placed.timings().iter().filter(|timing| timing.op == "attention").map(|timing| timing.measured_seconds).sum();
	assert!(seconds > 0.0, "no attention node was timed");
	seconds
}

fn main() {
	let path = std::env::var("TIME_FILE").expect("TIME_FILE is absent");
	write(&path);
	let file = recipe.gguf(&path);
	let model = recipe.model().no(bias).embed(VOCABULARY, WIDTH).fp(32).res([attn(1).fp(32)]).fp(32).layer(VOCABULARY).fp(32);
	for context in std::env::var("TIME_CONTEXTS").expect("TIME_CONTEXTS is absent").split_whitespace().map(|context| context.parse::<usize>().expect("a context is a number")) {
		let ids = (0..context).map(|position| (position * 31 % 61) as u32).collect::<Vec<_>>();
		let placed = file.place(&model, context, &[]);
		let mut sampler = recipe.sampler().temperature(0.0);
		// A decode without a budget only extends the settled prefix, here by one window and then by single positions.
		let mut extend = |to: usize| { placed.decode(&ids[..to], &mut sampler, &[], 0); attention(&placed) };
		let filled = extend(context - 2 * WINDOW);
		let window = extend(context - WINDOW) - filled;
		let before = filled + window;
		let steps = (context - WINDOW + 1..=context).map(&mut extend).last().expect("a window has positions") - before;
		println!("context {context}: window {:.3} us a query, step {:.3} us, cache and state {} bytes, filled in {filled:.1} s", window / WINDOW as f64 * 1e6, steps / WINDOW as f64 * 1e6, placed.memory()[0].contexts);
	}
}
