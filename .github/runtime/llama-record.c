/*
 * Writes the logits llama.cpp gives every position of a text but the last, in the layout of reference.rs.
 *
 *	llama-record MODEL.gguf IDS OUT THREADS BACKENDS
 *
 * IDS holds one token id a line. The cache is fp32 and flash attention is off.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "ggml-backend.h"
#include "llama.h"

enum { WINDOW = 512 };

static void stop(const char *why) { fprintf(stderr, "llama-record: %s\n", why); exit(2); }
static void put(const void *from, size_t bytes, FILE *file) { if (fwrite(from, 1, bytes, file) != bytes) stop("the record cannot be written"); }
static void quiet(enum ggml_log_level level, const char *text, void *unused) { (void)unused; if (level >= GGML_LOG_LEVEL_WARN) fputs(text, stderr); }

int main(int argc, char **argv)
{
	if (argc != 6) stop("usage: llama-record MODEL.gguf IDS OUT THREADS BACKENDS");
	FILE *list = fopen(argv[2], "r");
	if (!list) stop("the ids cannot be opened");
	size_t count = 0, room = 4096;
	llama_token *ids = malloc(room * sizeof *ids);
	for (int id; fscanf(list, "%d", &id) == 1; ids[count++] = id)
		if (count == room) ids = realloc(ids, (room *= 2) * sizeof *ids);
	if (count < 2) stop("fewer than two ids");
	llama_log_set(quiet, NULL);
	ggml_backend_load_all_from_path(argv[5]);
	struct llama_model_params loading = llama_model_default_params();
	loading.n_gpu_layers = 0;
	struct llama_model *model = llama_model_load_from_file(argv[1], loading);
	if (!model) stop("llama.cpp cannot load the model");
	uint32_t vocabulary = (uint32_t)llama_vocab_n_tokens(llama_model_get_vocab(model)), version = 1;
	struct llama_context_params running = llama_context_default_params();
	running.n_ctx = (uint32_t)count;
	running.n_batch = running.n_ubatch = WINDOW;
	running.n_seq_max = 1;
	running.n_threads = running.n_threads_batch = atoi(argv[4]);
	running.type_k = running.type_v = GGML_TYPE_F32;
	running.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_DISABLED;
	struct llama_context *context = llama_init_from_model(model, running);
	if (!context) stop("llama.cpp cannot make a context");
	struct llama_batch batch = llama_batch_init(WINDOW, 0, 1);
	double *row = malloc(vocabulary * sizeof *row);
	FILE *out = fopen(argv[3], "wb");
	if (!out) stop("the record cannot be opened");
	uint64_t steps = count - 1;
	put("RCPREF01", 8, out);
	put(&version, sizeof version, out);
	put(&vocabulary, sizeof vocabulary, out);
	put(&steps, sizeof steps, out);
	for (uint64_t start = 0; start < steps; start += WINDOW) {
		int32_t size = (int32_t)(steps - start < WINDOW ? steps - start : WINDOW);
		for (int32_t i = 0; i < size; i++) {
			batch.token[i] = ids[start + (uint64_t)i];
			batch.pos[i] = (llama_pos)(start + (uint64_t)i);
			batch.n_seq_id[i] = 1;
			batch.seq_id[i][0] = 0;
			batch.logits[i] = 1;
		}
		batch.n_tokens = size;
		if (llama_decode(context, batch) != 0) stop("llama.cpp cannot decode");
		for (int32_t i = 0; i < size; i++) {
			const float *logits = llama_get_logits_ith(context, i);
			if (!logits) stop("llama.cpp gave no logits");
			uint32_t best = 0;
			for (uint32_t j = 0; j < vocabulary; j++) {
				row[j] = logits[j];
				if (logits[j] > logits[best]) best = j;
			}
			uint64_t index = start + (uint64_t)i;
			put(&index, sizeof index, out);
			put(&best, sizeof best, out);
			put(row, vocabulary * sizeof *row, out);
		}
	}
	if (fclose(out) != 0) stop("the record cannot be written");
	printf("llama.cpp recorded %llu positions of %u logits\n", (unsigned long long)steps, vocabulary);
	return 0;
}
