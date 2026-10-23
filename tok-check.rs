use recipe::*;

// Tokenizes TEXT with the GGUF file MODEL, then decodes the ids back.
fn main() {
	let file = recipe.gguf(std::env::var("MODEL").unwrap().as_str());
	let vocab = file.tokenizer();
	let text = std::env::var("TEXT").unwrap();
	let ids = vocab.encode(&text);
	eprintln!("ids={ids:?}");
	eprintln!("back={:?}", vocab.decode(&ids));
}
