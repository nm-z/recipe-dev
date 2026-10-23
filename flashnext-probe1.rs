use recipe::*;

fn main() {
	let path = "/mnt/models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf";
	let positions = std::env::var("POSITIONS").map_or(256, |value| value.parse().unwrap());
	let steps = std::env::var("STEPS").map_or(8, |value| value.parse().unwrap());
	let file = recipe.gguf(path);
	let started = std::time::Instant::now();
	let bound = file.model();
	eprintln!("model blocks={} tensors={}/{} build_seconds={:.3}", bound.blocks(), bound.tensors(), file.tensors().len(), started.elapsed().as_secs_f64());
	if std::env::var_os("BUILD_ONLY").is_some() {
		return;
	}
	let started = std::time::Instant::now();
	let split = std::env::var("PROBE_SPLIT").map_or(Vec::new(), |text| text.split(',').map(|part| part.parse().unwrap()).collect::<Vec<usize>>());
	let placed = bound.place(positions, &split);
	eprintln!("placed load_seconds={:.3} split={:?}", started.elapsed().as_secs_f64(), placed.split());
	let coder = file.tokenizer();
	let ids = coder.encode("Paris");
	let mut sampler = recipe.sampler().temperature(0.0);
	let generation = placed.decode(&ids, &mut sampler, &[], steps);
	let generated = generation.ids.len() - ids.len();
	let step_seconds = generation.generation_seconds;
	eprintln!("prefill_seconds={:.3} tg={:.3} tok/s", generation.prefill_seconds, generated as f64 / step_seconds);
	eprintln!("text={:?}", coder.decode(&generation.ids[ids.len()..]));
}
