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
	if let Ok(prefetch) = std::env::var("PREFETCH") {
		use std::io::{Read, Seek, SeekFrom};
		let parts = prefetch.split(':').collect::<Vec<_>>();
		let (from, to) = (parts[1].parse::<u64>().unwrap(), parts[2].parse::<u64>().unwrap());
		let mut handle = std::fs::File::open(parts[0]).unwrap();
		handle.seek(SeekFrom::Start(from)).unwrap();
		let mut buffer = vec![0u8; 8 << 20];
		let mut left = to - from;
		let began = std::time::Instant::now();
		while left > 0 { let n = handle.read(&mut buffer[..(left.min(8 << 20)) as usize]).unwrap(); if n == 0 { break; } left -= n as u64; }
		eprintln!("prefetch bytes={} seconds={:.1}", to - from - left, began.elapsed().as_secs_f64());
	}
	for draft in drafts {
		let mut sampler = recipe.sampler().temperature(0.0).draft(draft);
		let generation = placed.decode(&prompt, &mut sampler, &[], budget);
		eprintln!("draft={draft} pp_tok_s={:.2} tg_tok_s={:.2} prefill_seconds={:.3} generation_seconds={:.3} drafted={} accepted={}", prompt.len() as f64 / generation.prefill_seconds, budget as f64 / generation.generation_seconds, generation.prefill_seconds, generation.generation_seconds, generation.drafted, generation.accepted);
		eprintln!("draft={draft} ids={:?}", &generation.ids[prompt.len()..]);
		eprintln!("draft={draft} text={:?}", file.tokenizer().decode(&generation.ids[prompt.len()..]));
	}
}
