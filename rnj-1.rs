use recipe::*;
use recipe::infer::{cached, input, out, pp, tg, time};

const GGUF: &str = "/home/nate/.lmstudio/models/lmstudio-community/rnj-1-instruct-GGUF/rnj-1-instruct-Q4_K_M.gguf";
// llama.cpp's Gemma3 loader uses this architecture default and ignores the
// file's stray yarn_beta_fast = 64 metadata.
const YARN_FAST: f64 = 32.0;
#[rustfmt::skip]
fn main() {
	let data = recipe.data(std::env::var("RECIPE_INPUT").as_deref().unwrap_or(GGUF));

	let mut model = recipe.model()
		.no(bias)
		.embed(tokenizer.ggml.tokens, gemma3.embedding_length)
		.scale(gemma3.embedding_length.sqrt());

	for _ in 0..gemma3.block_count {
		model = model
			.res([
				norm(rms),
				attn(gemma3.attention.head_count)
					.kv(gemma3.attention.head_count_kv)
					.qk(rms)
					.rope(
						neox,
						gemma3.attention.key_length,
						gemma3.rope.freq_base
					)
					.yarn(
						gemma3.rope.scaling.factor,
						gemma3.rope.scaling.original_context_length,
						YARN_FAST,
						gemma3.rope.scaling.yarn_beta_slow
					),
				norm(rms),
			])
			.res([
				norm(rms),
				layer(gemma3.feed_forward_length).gelu()
					* layer(gemma3.feed_forward_length),
				layer(gemma3.embedding_length),
				norm(rms),
			]);
	}

	model = model
		.norm(rms)
		.layer(tokenizer.ggml.tokens)
		.scale(1.0 / gemma3.final_logit_softcapping)
		.tanh()
		.scale(gemma3.final_logit_softcapping);

	let infer = recipe.infer();
	let report = if std::env::var_os("RECIPE_SCORE").is_some() {
		infer.score().run(&model, &data)
	} else {
		infer.chat([time, pp, tg, input, out, cached]).run(&model, &data)
	};
	if let Some(bytes) = report.peak_resident_bytes {
		println!("peak resident bytes {bytes}");
	}
	if let Some(score) = &report.score {
		for token in &score.tokens {
			println!("token {} {:?} {:.12} {}", token.id, token.piece, token.logprob, token.rank);
		}
		for word in &score.words {
			println!("word {:?} {} {:.12}", word.text, word.tokens, word.logprob);
		}
		println!("total {:.12} tokens {} perplexity {:.6}", score.logprob, score.tokens.len(), score.perplexity);
	}
	for timing in &report.timings {
		let predicted = timing.predicted_seconds.map_or_else(|| "n/a".to_owned(), |seconds| format!("{seconds:.6} s"));
		println!("node {} {} {} block {} operations {:.3e} bytes {:.3e} predicted {predicted} measured {:.6} s forwards {}", timing.node, timing.kind, timing.op, timing.block, timing.operations, timing.bytes, timing.measured_seconds, timing.forwards);
	}
	for gap in report.gaps(2.0) {
		println!("gap node {} kind {} op {} predicted {:.6} s measured {:.6} s ratio {:.2}", gap.node, gap.kind, gap.op, gap.predicted_seconds, gap.measured_seconds, gap.ratio);
	}
	for error in report.format_errors() {
		let median = error.median.map_or_else(|| "n/a".to_owned(), |median| format!("{:.1}%", median * 100.0));
		println!("format {} device {} {} held-out error {median} shapes {} sums {} predicted {}", error.formats, error.device, if error.window { "window" } else { "step" }, error.shapes, error.sums, error.predicted);
	}
	if let Some(comparison) = report.score.as_ref().and_then(|score| score.comparison.as_ref()) {
		println!("{comparison}");
		assert!(comparison.ok(), "the logits are outside the bounds of the reference");
	}
}
