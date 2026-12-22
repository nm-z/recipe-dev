/*
 * How far llama.cpp's quantized key-value caches move its own logits: the KL divergence from the fp32 cache over a text.
 *
 *	llama-cache MODEL.gguf IDS THREADS BACKENDS
 */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ggml-backend.h"
#include "llama.h"

enum { WINDOW = 128 };

static void stop(const char *why) { fprintf(stderr, "llama-cache: %s\n", why); exit(2); }
static void quiet(enum ggml_log_level level, const char *text, void *unused) { (void)unused; if (level >= GGML_LOG_LEVEL_WARN) fputs(text, stderr); }

static void run(struct llama_model *model, const llama_token *ids, int count, int threads, enum ggml_type keys, enum ggml_type values, float *logits, int vocabulary)
{
	struct llama_context_params running = llama_context_default_params();
	running.n_ctx = (uint32_t)count;
	running.n_batch = running.n_ubatch = WINDOW;
	running.n_seq_max = 1;
	running.n_threads = running.n_threads_batch = threads;
	running.type_k = keys;
	running.type_v = values;
	running.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_ENABLED;
	struct llama_context *context = llama_init_from_model(model, running);
	if (!context) stop("llama.cpp cannot make a context");
	struct llama_batch batch = llama_batch_init(WINDOW, 0, 1);
	for (int start = 0; start < count; start += WINDOW) {
		batch.n_tokens = count - start < WINDOW ? count - start : WINDOW;
		for (int i = 0; i < batch.n_tokens; i++) {
			batch.token[i] = ids[start + i];
			batch.pos[i] = start + i;
			batch.n_seq_id[i] = 1;
			batch.seq_id[i][0] = 0;
			batch.logits[i] = 1;
		}
		if (llama_decode(context, batch) != 0) stop("llama.cpp cannot decode");
		for (int i = 0; i < batch.n_tokens; i++) memcpy(logits + (size_t)(start + i) * (size_t)vocabulary, llama_get_logits_ith(context, i), (size_t)vocabulary * sizeof *logits);
	}
	llama_batch_free(batch);
	llama_free(context);
}

int main(int argc, char **argv)
{
	if (argc != 5) stop("usage: llama-cache MODEL.gguf IDS THREADS BACKENDS");
	FILE *list = fopen(argv[2], "r");
	if (!list) stop("the ids cannot be opened");
	static llama_token ids[4096];
	int count = 0;
	for (int id; count < 4096 && fscanf(list, "%d", &id) == 1; count++) ids[count] = id;
	llama_log_set(quiet, NULL);
	ggml_backend_load_all_from_path(argv[4]);
	struct llama_model_params loading = llama_model_default_params();
	loading.n_gpu_layers = 0;
	struct llama_model *model = llama_model_load_from_file(argv[1], loading);
	if (!model) stop("llama.cpp cannot load the model");
	int vocabulary = llama_vocab_n_tokens(llama_model_get_vocab(model)), threads = atoi(argv[3]);
	float *exact = malloc((size_t)count * (size_t)vocabulary * sizeof *exact), *other = malloc((size_t)count * (size_t)vocabulary * sizeof *other);
	if (!exact || !other) stop("no memory for the logits");
	run(model, ids, count, threads, GGML_TYPE_F32, GGML_TYPE_F32, exact, vocabulary);
	const struct { const char *name; enum ggml_type keys, values; } caches[] = {
		{"fp32 again", GGML_TYPE_F32, GGML_TYPE_F32}, {"fp16", GGML_TYPE_F16, GGML_TYPE_F16}, {"q8_0", GGML_TYPE_Q8_0, GGML_TYPE_Q8_0}, {"q5_0", GGML_TYPE_Q5_0, GGML_TYPE_Q5_0},
		{"q4_0", GGML_TYPE_Q4_0, GGML_TYPE_Q4_0}, {"q4_0 keys", GGML_TYPE_Q4_0, GGML_TYPE_F32}, {"q4_0 values", GGML_TYPE_F32, GGML_TYPE_Q4_0},
	};
	for (size_t c = 0; c < sizeof caches / sizeof *caches; c++) {
		run(model, ids, count, threads, caches[c].keys, caches[c].values, other, vocabulary);
		double sum = 0, log_exact = 0, log_other = 0;
		int same = 0;
		for (int p = 0; p + 1 < count; p++) {
			const float *r = exact + (size_t)p * (size_t)vocabulary, *v = other + (size_t)p * (size_t)vocabulary;
			int top_r = 0, top_v = 0;
			for (int j = 1; j < vocabulary; j++) { if (r[j] > r[top_r]) top_r = j; if (v[j] > v[top_v]) top_v = j; }
			double sum_r = 0, sum_v = 0, kl = 0;
			for (int j = 0; j < vocabulary; j++) { sum_r += exp((double)r[j] - r[top_r]); sum_v += exp((double)v[j] - v[top_v]); }
			double shift_r = r[top_r] + log(sum_r), shift_v = v[top_v] + log(sum_v);
			for (int j = 0; j < vocabulary; j++) kl += exp(r[j] - shift_r) * ((r[j] - shift_r) - (v[j] - shift_v));
			sum += kl;
			same += top_r == top_v;
			log_exact += r[ids[p + 1]] - shift_r;
			log_other += v[ids[p + 1]] - shift_v;
		}
		printf("llama.cpp cache %s: kl mean %.6f top1 %.4f perplexity %.4f reference %.4f\n", caches[c].name, sum / (count - 1), (double)same / (count - 1), exp(-log_other / (count - 1)), exp(-log_exact / (count - 1)));
		fflush(stdout);
	}
	return 0;
}
