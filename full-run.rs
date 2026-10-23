use recipe::*;

fn main() {
	let path = std::env::var("MODEL").unwrap();
	let head = std::env::var("HEAD").unwrap();
	let budget = std::env::var("BUDGET").map_or(48, |value| value.parse().unwrap());
	let drafts = std::env::var("DRAFTS").map_or_else(|_| vec![0], |value| value.split(',').map(|count| count.parse::<usize>().unwrap()).collect::<Vec<_>>());
	let text = std::fs::read_to_string("ref5k/reference.ids").unwrap();
	let prompt = text.split_whitespace().take(40).map(|id| id.parse::<u32>().unwrap()).collect::<Vec<_>>();
	let started = std::time::Instant::now();
	let file = recipe.gguf(path.as_str()).with(head.as_str());
	let placed = file.model().place(prompt.len() + budget + 8, &[]);
	eprintln!("split={:?} load_seconds={:.1}", placed.split(), started.elapsed().as_secs_f64());
	for draft in drafts {
		let mut sampler = recipe.sampler().temperature(0.0).draft(draft);
		let generation = placed.decode(&prompt, &mut sampler, &[], budget);
		eprintln!("draft={draft} pp_tok_s={:.2} tg_tok_s={:.2} prefill_seconds={:.3} generation_seconds={:.3} drafted={} accepted={}", prompt.len() as f64 / generation.prefill_seconds, budget as f64 / generation.generation_seconds, generation.prefill_seconds, generation.generation_seconds, generation.drafted, generation.accepted);
		eprintln!("draft={draft} ids={:?}", &generation.ids[prompt.len()..]);
		eprintln!("draft={draft} text={:?}", file.tokenizer().decode(&generation.ids[prompt.len()..]));
	}
}
