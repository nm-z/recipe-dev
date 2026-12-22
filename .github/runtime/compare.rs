//! Scores the first COMPARE_TOKENS tokens of COMPARE_TEXT with the model COMPARE_GGUF, and writes their ids to COMPARE_IDS.
//! RECIPE_REFERENCE_WRITE records the logits and RECIPE_REFERENCE compares them, as in every scoring pass.
use recipe::*;

fn environment(name: &str) -> String {
	std::env::var(name).unwrap_or_else(|_| panic!("{name} is absent"))
}

fn main() {
	let path = environment("COMPARE_GGUF");
	let count = environment("COMPARE_TOKENS").parse::<usize>().expect("COMPARE_TOKENS must be a number");
	let text = std::fs::read_to_string(environment("COMPARE_TEXT")).expect("cannot read the text");
	let file = recipe.gguf(&path);
	let bound = file.model();
	let data = recipe.data(path.as_str());
	let ids = file.tokenizer().encode(&text);
	assert!(ids.len() >= count, "the text has {} tokens", ids.len());
	let ids = &ids[..count];
	std::fs::write(environment("COMPARE_IDS"), ids.iter().map(|id| format!("{id}\n")).collect::<String>()).expect("cannot write the ids");
	let report = recipe.infer().score_ids(ids).run(bound.model(), &data);
	let score = report.score.as_ref().expect("no score");
	println!("score tokens {} logprob {:.6} perplexity {:.6}", score.tokens.len(), score.logprob, score.perplexity);
	println!("{}", report.memory);
	println!("peak resident bytes {:?}", report.peak_resident_bytes);
	let whole = report.timings.iter().map(|timing| timing.measured_seconds).sum::<f64>();
	let mut kinds = std::collections::BTreeMap::<(&str, &str), f64>::new();
	for timing in &report.timings { *kinds.entry((timing.kind, timing.op)).or_default() += timing.measured_seconds; }
	println!("node seconds {whole:.3} {kinds:?}");
	if let Some(comparison) = &score.comparison {
		println!("{comparison}");
	}
}
