use recipe::*;

// Greedy decode of a fixed 40-id prompt (ids folded into the vocabulary) for BUDGET tokens:
// the prefill and decode rates, and the ids.
fn main() {
	let path = std::env::var("MODEL").unwrap();
	let budget = std::env::var("BUDGET").map_or(256, |value| value.parse().unwrap());
	let vocabulary = std::env::var("VOCAB").map_or(32000, |value| value.parse::<u32>().unwrap());
	let text = std::fs::read_to_string("ref5k/reference.ids").unwrap();
	let prompt = match std::env::var("IDS") { Ok(ids) => ids.split(',').map(|id| id.trim().parse::<u32>().unwrap()).collect::<Vec<_>>(), Err(_) => text.split_whitespace().take(40).map(|id| id.parse::<u32>().unwrap() % vocabulary).collect::<Vec<_>>() };
	let file = recipe.gguf(path.as_str());
	let split = std::env::var("SPLIT").map_or_else(|_| Vec::new(), |value| value.split(',').map(|count| count.parse::<usize>().unwrap()).collect());
	let placed = file.model().place(prompt.len() + budget + 8, &split);
	eprintln!("split={:?}", placed.split()); eprintln!("resident_bytes={:?}", placed.resident_bytes()); for part in placed.memory() { eprintln!("memory device={} weights={} values={} contexts={} input={} scratch={}", part.device, part.weights, part.values, part.contexts, part.input, part.scratch); }
	let mut sampler = recipe.sampler().temperature(0.0);
	let generation = placed.decode(&prompt, &mut sampler, &[], budget);
	eprintln!("pp_tok_s={:.2} tg_tok_s={:.2} prefill_seconds={:.3} generation_seconds={:.3}", prompt.len() as f64 / generation.prefill_seconds, budget as f64 / generation.generation_seconds, generation.prefill_seconds, generation.generation_seconds);
	eprintln!("ids={:?}", &generation.ids[prompt.len()..]);
}
