//! Writes the token ids of COMPARE_TEXT under the tokenizer of COMPARE_GGUF, one a line, as a scoring pass reads the text.
use recipe::*;
fn main() {
	let file = recipe.gguf(&std::env::var("COMPARE_GGUF").expect("COMPARE_GGUF is absent"));
	let ids = file.tokenizer().encode(&std::fs::read_to_string(std::env::var("COMPARE_TEXT").expect("COMPARE_TEXT is absent")).expect("cannot read the text"));
	println!("the text has {} tokens", ids.len());
	std::fs::write(std::env::var("COMPARE_IDS").expect("COMPARE_IDS is absent"), ids.iter().map(|id| format!("{id}\n")).collect::<String>()).expect("cannot write the ids");
}
