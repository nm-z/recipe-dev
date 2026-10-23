use recipe::recipe;

fn main() {
	let path = std::env::var("QWEN_GGUF").expect("QWEN_GGUF is required");
	let model = recipe.gguf(path);
	for tensor in model.tensors() {
		let name = tensor.name.as_str();
		if name == "token_embd.weight"
			|| name == "output.weight"
			|| name == "per_layer_token_embd.weight"
			|| name.starts_with("output_hc_")
			|| name.starts_with("blk.0.")
			|| name.starts_with("blk.1.")
			|| name.starts_with("blk.3.")
		{
			println!("{}\tkind={}\tshape={:?}\tbytes={}", tensor.name, tensor.kind, tensor.shape, tensor.bytes);
		}
	}
}
