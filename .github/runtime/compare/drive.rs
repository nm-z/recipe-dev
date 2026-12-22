// The end of both programs: decodes from a prompt on the public API. Tokens named after the prompt are fed as they
// are; without them the decode is greedy. Every step's logits go to LOGITS and its winner to the output.
fn main() {
	use std::io::Write as _;
	let named = |name: &str| std::env::var(name).unwrap_or_else(|_| panic!("{name} is not set"));
	let path = named("GGUF");
	let _ = recipe.data(path.as_str());
	if std::env::var_os("TRACED").is_some() { let _ = recipe.infer().log([debug]); }
	let file = recipe.gguf(path.as_str());
	let ids: Vec<u32> = named("IDS").split(',').map(|id| id.trim().parse().expect("an id is no number")).collect();
	let (prompt, steps): (usize, usize) = (named("PROMPT").parse().expect("PROMPT"), named("STEPS").parse().expect("STEPS"));
	let placed = file.place(&model(), 64, &[]);
	for row in placed.memory() { println!("memory values {} contexts {} weights {}", row.values, row.contexts, row.weights); }
	let mut sink = std::io::BufWriter::new(std::fs::File::create(named("LOGITS")).expect("cannot create the logits"));
	let started = std::time::Instant::now();
	let mut logits = placed.prefill(&ids[..prompt]);
	println!("prefill_seconds {:.6}", started.elapsed().as_secs_f64());
	let (mut winners, started) = (Vec::new(), std::time::Instant::now());
	for step in 0..steps {
		for value in &logits { sink.write_all(&value.to_le_bytes()).expect("cannot write the logits"); }
		let winner = (0..logits.len()).max_by(|left, right| logits[*left].total_cmp(&logits[*right])).expect("no logits") as u32;
		winners.push(winner);
		if step + 1 < steps { logits = placed.step(ids.get(prompt + step).copied().unwrap_or(winner)); }
	}
	println!("step_seconds {:.6}", started.elapsed().as_secs_f64() / (steps.max(2) - 1) as f64);
	println!("winners {winners:?}");
}
