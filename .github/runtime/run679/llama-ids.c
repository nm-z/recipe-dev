/*
 * Holds the logits of qsa.rs against llama.cpp:	llama-ids MODEL.gguf RECORD THREADS BACKENDS
 * RECORD: fp32 count of the vocabulary, of the ids and of the given ids; the ids; fp64 logits after each id.
 * llama.cpp reads all ids in batches of 128. The exit code is 1 when a difference is over 10 % of llama.cpp's
 * range at that position, or when llama.cpp would have chosen another id than one of the greedy ones.
 */
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ggml-backend.h"
#include "llama.h"

enum { WINDOW = 128 };
/* llama.cpp's block scores of the first indexed layer after each id */
static struct { float *score; int64_t pools; } seen[4096];
static uint32_t batch_start;
static bool watch(struct ggml_tensor *tensor, bool ask, void *layer)
{
	bool wanted = strcmp(tensor->name, layer) == 0;
	if (ask || !wanted) return wanted;
	for (int64_t i = 0; i < tensor->ne[1] && batch_start + i < 4096; i++) {
		size_t bytes = (size_t)tensor->ne[0] * sizeof(float);
		seen[batch_start + i].pools = tensor->ne[0];
		seen[batch_start + i].score = realloc(seen[batch_start + i].score, bytes);
		ggml_backend_tensor_get(tensor, seen[batch_start + i].score, (size_t)i * tensor->nb[1], bytes);
	}
	return true;
}
static void stop(const char *why) { fprintf(stderr, "llama-ids: %s\n", why); exit(2); }
static void take(void *into, size_t bytes, FILE *file) { if (fread(into, 1, bytes, file) != bytes) stop("the record ends early"); }
static void quiet(enum ggml_log_level level, const char *text, void *unused) { (void)unused; if (level >= GGML_LOG_LEVEL_WARN) fputs(text, stderr); }

/* ids MODEL TEXT OUT COUNT: the first COUNT ids of a text in the model's own vocabulary */
static int tokenize(char **argv)
{
	struct llama_model_params loading = llama_model_default_params();
	loading.vocab_only = true;
	struct llama_model *model = llama_model_load_from_file(argv[2], loading);
	if (!model) stop("llama.cpp cannot read the vocabulary");
	FILE *text = fopen(argv[3], "rb"), *out = fopen(argv[4], "wb");
	int32_t count = atoi(argv[5]);
	static char bytes[1 << 20];
	if (!text || !out) stop("a file cannot be opened");
	size_t length = fread(bytes, 1, sizeof bytes, text);
	llama_token *ids = malloc((length + 8) * sizeof *ids);
	int32_t got = llama_tokenize(llama_model_get_vocab(model), bytes, (int32_t)length, ids, (int32_t)length + 8, true, false);
	if (got < count) stop("the text is too short");
	fwrite(ids, sizeof *ids, (size_t)count, out);
	fclose(out);
	printf("%d ids of a text of %d\n", count, got);
	return 0;
}

int main(int argc, char **argv)
{
	if (argc == 6 && strcmp(argv[1], "ids") == 0) return tokenize(argv);
	if (argc != 5) stop("usage: llama-ids MODEL.gguf RECORD THREADS BACKENDS");
	FILE *record = fopen(argv[2], "rb");
	if (!record) stop("the record cannot be opened");
	uint32_t vocabulary, count, given, first;
	take(&vocabulary, 4, record); take(&count, 4, record); take(&given, 4, record); take(&first, 4, record);
	uint32_t *ids = malloc(count * sizeof *ids);
	take(ids, count * sizeof *ids, record);
	double *ours = malloc((size_t)(count - first) * vocabulary * sizeof *ours);
	take(ours, (size_t)(count - first) * vocabulary * sizeof *ours, record);

	llama_log_set(quiet, NULL);
	ggml_backend_load_all_from_path(argv[4]);
	struct llama_model_params loading = llama_model_default_params();
	loading.n_gpu_layers = 0;
	struct llama_model *model = llama_model_load_from_file(argv[1], loading);
	if (!model) stop("llama.cpp cannot load the model");
	if ((uint32_t)llama_vocab_n_tokens(llama_model_get_vocab(model)) != vocabulary) stop("the record has another vocabulary than the model");
	struct llama_context_params running = llama_context_default_params();
	running.n_ctx = count; running.n_batch = WINDOW; running.n_ubatch = WINDOW; running.n_seq_max = 1;
	running.n_threads = running.n_threads_batch = atoi(argv[3]);
	running.type_k = running.type_v = GGML_TYPE_F32;
	running.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_DISABLED;
	running.cb_eval = watch;
	running.cb_eval_user_data = "indexer_score-1";
	struct llama_context *context = llama_init_from_model(model, running);
	if (!context) stop("llama.cpp cannot make a context");
	struct llama_batch batch = llama_batch_init(WINDOW, 0, 1);
	double worst = 0, sum = 0;
	uint32_t worst_at = 0, over = 0, others = 0, first_other = 0, shown = 0;
	for (uint32_t start = 0; start < count; start += WINDOW) {
		uint32_t part = count - start < WINDOW ? count - start : WINDOW;
		for (uint32_t i = 0; i < part; i++) {
			batch.token[i] = (llama_token)ids[start + i]; batch.pos[i] = (llama_pos)(start + i);
			batch.n_seq_id[i] = 1; batch.seq_id[i][0] = 0; batch.logits[i] = start + i >= first;
		}
		batch.n_tokens = (int32_t)part;
		batch_start = start;
		if (llama_decode(context, batch) != 0) stop("llama.cpp cannot decode");
		for (uint32_t i = 0; i < part; i++) {
			uint32_t at = start + i, best = 0;
			if (at < first) continue;
			const float *theirs = llama_get_logits_ith(context, (int32_t)i);
			const double *mine = ours + (size_t)(at - first) * vocabulary;
			double low = theirs[0], largest = 0;
			for (uint32_t id = 0; id < vocabulary; id++) {
				double difference = fabs(theirs[id] - mine[id]);
				if (!(difference <= largest)) largest = isnan(difference) ? INFINITY : difference;
				if (theirs[id] > theirs[best]) best = id;
				if (theirs[id] < low) low = theirs[id];
			}
			double share = largest / (theirs[best] - low);
			/* the best blocks llama.cpp saw, where the two programs part */
			if (share > 0.005 && shown < 6 && seen[at].score) {
				shown++;
				printf("	at position %u %.3f %%, %u completed blocks, best scores", at, 100 * share, (at + 1) / 4);
				bool *used = calloc((size_t)seen[at].pools, 1);
				for (int rank = 0; rank < 12; rank++) {
					int64_t top = -1;
					for (int64_t b = 0; b < seen[at].pools; b++) if (!used[b] && seen[at].score[b] >= 0 && (top < 0 || seen[at].score[b] > seen[at].score[top])) top = b;
					if (top < 0) break;
					used[top] = true;
					printf(" %lld:%.9g", (long long)top, seen[at].score[top]);
				}
				free(used);
				printf("\n");
			}
			if (share > worst) { worst = share; worst_at = at; }
			if (at < first + 3 || at == first + 7 || at == first + 63) printf("	at position %u %.6f %%, best %u of %u\n", at, 100 * share, best, at + 1 < count ? ids[at + 1] : 0);
			sum += share;
			over += !(share <= 0.10);
			if (at + 1 >= given && at + 1 < count && best != ids[at + 1]) { if (!others) first_other = at + 1; others++; }
		}
	}
	printf("llama\t%s\t%u positions\tlargest difference: mean %.6f %%, max %.6f %% of the range, at position %u\tover 10 %%: %u\tgreedy ids: %u equal of %u",
		argv[1], count - first, 100 * sum / (count - first), 100 * worst, worst_at, over, count - given - others, count - given);
	if (others) printf(", first other at %u", first_other);
	printf("\n");
	return over || others;
}
