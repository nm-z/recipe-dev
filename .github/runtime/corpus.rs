//! Run branch of issue #1079, never merged: the greedy decode of a corpus model with an empty stop list, so it takes every step.
use recipe::*;

fn environment(name: &str) -> String {
	std::env::var(name).unwrap_or_else(|_| panic!("{name} is absent"))
}

fn main() {
	let steps = environment("RECIPE_CORPUS_STEPS").parse::<usize>().expect("RECIPE_CORPUS_STEPS must be a number");
	let prompt = std::fs::read_to_string(environment("RNJ_PROMPT_FILE")).expect("cannot read the prompt");
	let file = recipe.gguf(&environment("RECIPE_CORPUS_GGUF"));
	let ids = file.tokenizer().encode(&prompt);
	println!("recipe input ids {ids:?}");
	let placed = file.model().place(ids.len() + steps, &[]);
	let started = std::time::Instant::now();
	placed.decode(&ids, &mut recipe.sampler(), &[], steps);
	println!("speed\t{:.2} tokens/s with the prompt", (ids.len() + steps) as f64 / started.elapsed().as_secs_f64());
}
