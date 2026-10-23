use recipe::*;
fn main() {
	let args = std::env::args().collect::<Vec<_>>();
	let bytes = std::fs::read(&args[2]).unwrap();
	let limit = args[3].parse::<usize>().unwrap();
	let text = std::str::from_utf8(&bytes[..limit]).unwrap();
	let file = recipe.gguf(args[1].as_str());
	let coder = file.tokenizer();
	let ids = coder.encode(text);
	println!("ids={ids:?}");
	println!("roundtrip={}", u8::from(coder.decode(&ids) == text));
}
