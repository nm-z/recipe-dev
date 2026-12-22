use recipe::*;

pub fn model() -> Model {
	let mut model = recipe.model().embed(tokenizer.ggml.tokens, qwen2.embedding_length);
	for _ in 0..qwen2.block_count {
		model = model
			.res([
				norm(rms),
				attn(qwen2.attention.head_count).kv(qwen2.attention.head_count_kv)
					.rope(neox, qwen2.embedding_length / qwen2.attention.head_count, qwen2.rope.freq_base),
			])
			.res([
				norm(rms),
				layer(qwen2.feed_forward_length).silu() * layer(qwen2.feed_forward_length),
				layer(qwen2.embedding_length),
			]);
	}
	model.norm(rms).layer(tokenizer.ggml.tokens)
}
