use recipe::*;

// Greedy decode with DRAFT drafted ids a step from the model's draft head (MTP=1) or its n-grams:
// the ids, the time, and the rate.
fn main() {
	let model = std::env::var("MODEL").unwrap_or_else(|_| "/mnt/models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf".to_owned());
	let path = model.as_str();
	let head = "/mnt/models/unsloth/mtp-heads/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf";
	let draft = std::env::var("DRAFT").map_or(0, |value| value.parse().unwrap());
	let budget = std::env::var("BUDGET").map_or(48, |value| value.parse().unwrap());
	let text = std::fs::read_to_string("ref5k/reference.ids").unwrap();
	let prompt = text.split_whitespace().take(40).map(|id| id.parse::<u32>().unwrap()).collect::<Vec<_>>();
	let file = if std::env::var_os("MTP").is_some() { recipe.gguf(path).with(head) } else { recipe.gguf(path) };
	let placed = file.model().place(prompt.len() + budget + 8, &[]);
	eprintln!("split={:?} prompt={:?}", placed.split(), file.tokenizer().decode(&prompt));
	let mut sampler = recipe.sampler().temperature(0.0).draft(draft);
	let generation = placed.decode(&prompt, &mut sampler, &[], budget);
	eprintln!("draft={draft} prefill_seconds={:.3} generation_seconds={:.3} tok_s={:.2} drafted={} accepted={}", generation.prefill_seconds, generation.generation_seconds, budget as f64 / generation.generation_seconds, generation.drafted, generation.accepted);
	eprintln!("ids={:?}", &generation.ids[prompt.len()..]);
	eprintln!("text={:?}", file.tokenizer().decode(&generation.ids[prompt.len()..]));
}
