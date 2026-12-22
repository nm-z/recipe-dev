use recipe::*;
fn main() {
	let path = std::env::var("COMPARE_GGUF").unwrap();
	let count = std::env::var("COMPARE_TOKENS").unwrap().parse::<usize>().unwrap();
	let file = recipe.gguf(&path);
	let bound = file.model();
	let ids = file.tokenizer().encode(&std::fs::read_to_string(std::env::var("COMPARE_TEXT").unwrap()).unwrap());
	let report = recipe.infer().score_ids(&ids[..count]).run(bound.model(), &recipe.data(path.as_str()));
	let score = report.score.unwrap();
	println!("tokens {} logprob {:.6} first {:?}", score.tokens.len(), score.logprob, score.tokens.iter().take(4).map(|token| token.logprob).collect::<Vec<_>>());
}
