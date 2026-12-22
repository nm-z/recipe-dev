/*
 * Holds a Recipe decode against llama.cpp under the logit bound of issue #1044.
 *
 *	llama-bound MODEL.gguf RECORD PROMPT THREADS BACKENDS [LIMIT]
 *
 * RECORD is what Recipe wrote with RECIPE_REFERENCE_WRITE (layout: reference.rs). llama.cpp reads PROMPT with its own
 * tokenizer and then the winners of the record, on the CPU backends in the folder BACKENDS with an fp32 cache. At each
 * position the largest logit difference is divided by the range of llama.cpp's logits there. The exit code is 1 when
 * one position is over LIMIT, which is 0.10 when it is left out.
 */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ggml-backend.h"
#include "llama.h"

enum { WINDOW = 512, SPAN = 256 };

static void stop(const char *why)
{
	fprintf(stderr, "llama-bound: %s\n", why);
	exit(2);
}

static void take(void *into, size_t bytes, FILE *file)
{
	if (fread(into, 1, bytes, file) != bytes)
		stop("the record ends early");
}

static void quiet(enum ggml_log_level level, const char *text, void *unused)
{
	(void)unused;
	if (level >= GGML_LOG_LEVEL_WARN)
		fputs(text, stderr);
}

int main(int argc, char **argv)
{
	if (argc != 6 && argc != 7)
		stop("usage: llama-bound MODEL.gguf RECORD PROMPT THREADS BACKENDS [LIMIT]");
	const char *prompt = argv[3];
	int threads = atoi(argv[4]);
	double limit = argc == 7 ? atof(argv[6]) : 0.10;

	/* magic, version, vocabulary, steps; then for each step its index, its winner and the fp64 logits */
	FILE *record = fopen(argv[2], "rb");
	if (!record)
		stop("the record cannot be opened");
	char magic[8];
	uint32_t version, vocabulary;
	uint64_t steps;
	take(magic, sizeof magic, record);
	take(&version, sizeof version, record);
	take(&vocabulary, sizeof vocabulary, record);
	take(&steps, sizeof steps, record);
	if (memcmp(magic, "RCPREF01", 8) != 0 || version != 1 || vocabulary == 0 || steps == 0)
		stop("this is no finished record of version 1");
	long first = ftell(record);
	long stride = 12 + 8 * (long)vocabulary;
	uint32_t *winners = malloc(steps * sizeof *winners);
	for (uint64_t k = 0; k < steps; k++) {
		uint64_t index;
		if (fseek(record, first + (long)k * stride, SEEK_SET) != 0)
			stop("the record ends early");
		take(&index, sizeof index, record);
		take(&winners[k], sizeof winners[k], record);
		if (index != k)
			stop("a step of the record is out of order");
	}
	fseek(record, first, SEEK_SET);

	llama_log_set(quiet, NULL);
	ggml_backend_load_all_from_path(argv[5]);
	struct llama_model_params loading = llama_model_default_params();
	loading.n_gpu_layers = 0;
	struct llama_model *model = llama_model_load_from_file(argv[1], loading);
	if (!model)
		stop("llama.cpp cannot load the model");
	const struct llama_vocab *vocab = llama_model_get_vocab(model);
	if ((uint32_t)llama_vocab_n_tokens(vocab) != vocabulary)
		stop("the record has another vocabulary than the model");

	int32_t room = (int32_t)strlen(prompt) + 16;
	uint64_t length = (uint64_t)room + steps;
	llama_token *ids = malloc(length * sizeof *ids);
	int32_t given = llama_tokenize(vocab, prompt, (int32_t)strlen(prompt), ids, room, true, false);
	if (given <= 0)
		stop("llama.cpp cannot read the prompt");
	printf("llama.cpp input ids [");
	for (int32_t i = 0; i < given; i++)
		printf("%s%d", i ? ", " : "", ids[i]);
	printf("]\n");
	/* the last winner is never read again */
	for (uint64_t k = 0; k + 1 < steps; k++)
		ids[(uint64_t)given + k] = (llama_token)winners[k];
	length = (uint64_t)given + steps - 1;

	struct llama_context_params running = llama_context_default_params();
	running.n_ctx = (uint32_t)length;
	running.n_batch = WINDOW;
	running.n_ubatch = WINDOW;
	running.n_seq_max = 1;
	running.n_threads = threads;
	running.n_threads_batch = threads;
	running.type_k = GGML_TYPE_F32;
	running.type_v = GGML_TYPE_F32;
	running.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_DISABLED;
	struct llama_context *context = llama_init_from_model(model, running);
	if (!context)
		stop("llama.cpp cannot make a context");
	struct llama_batch batch = llama_batch_init(WINDOW, 0, 1);
	double *ours = malloc(vocabulary * sizeof *ours);

	/* one line for each position, and the logits of this model in the layout of the record, with the winners of the record */
	const char *steps_path = getenv("BOUND_STEPS"), *write_path = getenv("BOUND_WRITE");
	FILE *lines = steps_path ? fopen(steps_path, "w") : NULL, *written = write_path ? fopen(write_path, "wb") : NULL;
	if ((steps_path && !lines) || (write_path && !written))
		stop("an output cannot be opened");
	if (lines)
		fprintf(lines, "step\tshare\ttoken\trecord\tmodel\trange\tmean\trms\n");
	if (written) {
		fwrite(magic, 1, sizeof magic, written);
		fwrite(&version, sizeof version, 1, written);
		fwrite(&vocabulary, sizeof vocabulary, 1, written);
		fwrite(&steps, sizeof steps, 1, written);
	}
	double worst = 0, sum = 0, quarter[4] = {0};
	uint64_t worst_step = 0, over = 0, others = 0, in_quarter[4] = {0};
	double span_sum = 0, span_worst = 0, widest_flip = 0;
	printf("steps\tmean\tmax\t(largest logit difference at a position, in %% of llama.cpp's range there)\n");
	for (uint64_t start = 0; start < length; start += WINDOW) {
		int32_t count = (int32_t)(length - start < WINDOW ? length - start : WINDOW);
		for (int32_t i = 0; i < count; i++) {
			uint64_t position = start + (uint64_t)i;
			batch.token[i] = ids[position];
			batch.pos[i] = (llama_pos)position;
			batch.n_seq_id[i] = 1;
			batch.seq_id[i][0] = 0;
			batch.logits[i] = position + 1 >= (uint64_t)given;
		}
		batch.n_tokens = count;
		if (llama_decode(context, batch) != 0)
			stop("llama.cpp cannot decode");
		for (int32_t i = 0; i < count; i++) {
			uint64_t position = start + (uint64_t)i;
			if (position + 1 < (uint64_t)given)
				continue;
			uint64_t k = position + 1 - (uint64_t)given;
			unsigned char head[12];
			take(head, sizeof head, record);
			take(ours, vocabulary * sizeof *ours, record);
			const float *theirs = llama_get_logits_ith(context, i);
			if (!theirs)
				stop("llama.cpp gave no logits");
			uint32_t best = 0, at = 0;
			double shift = 0, square = 0;
			if (written) {
				fwrite(&k, sizeof k, 1, written);
				fwrite(&winners[k], sizeof winners[k], 1, written);
			}
			double low = theirs[0], largest = 0;
			for (uint32_t j = 0; j < vocabulary; j++) {
				double difference = fabs((double)theirs[j] - ours[j]);
				/* a value that is no number compares false with everything */
				double value = theirs[j];
				shift += (ours[j] - value) / vocabulary;
				square += difference * difference / vocabulary;
				if (written)
					fwrite(&value, sizeof value, 1, written);
				if (!(difference <= largest)) {
					largest = isnan(difference) ? INFINITY : difference;
					at = j;
				}
				if (theirs[j] > theirs[best])
					best = j;
				if (theirs[j] < low)
					low = theirs[j];
			}
			double range = theirs[best] - low;
			double share = range > 0 ? largest / range : INFINITY;
			if (lines)
				fprintf(lines, "%llu\t%.3f\t%u\t%.4f\t%.4f\t%.4f\t%.3f\t%.3f\n", (unsigned long long)k, 100 * share, at, ours[at], theirs[at], range, 100 * shift / range, 100 * sqrt(square) / range);
			if (best != winners[k]) {
				double flip = ((double)theirs[best] - theirs[winners[k]]) / range;
				others++;
				widest_flip = flip > widest_flip ? flip : widest_flip;
			}
			over += share > limit;
			if (share > worst) {
				worst = share;
				worst_step = k;
			}
			sum += share;
			span_sum += share;
			span_worst = share > span_worst ? share : span_worst;
			quarter[k * 4 / steps] += share;
			in_quarter[k * 4 / steps]++;
			if ((k + 1) % SPAN == 0 || k + 1 == steps) {
				uint64_t from = k / SPAN * SPAN;
				printf("%llu-%llu\t%.3f\t%.3f\n", (unsigned long long)from, (unsigned long long)k, 100 * span_sum / (double)(k + 1 - from), 100 * span_worst);
				span_sum = span_worst = 0;
			}
		}
	}
	double growth = in_quarter[0] && in_quarter[3] ? quarter[3] / (double)in_quarter[3] - quarter[0] / (double)in_quarter[0] : 0;
	printf("bound\t%s\tsteps %llu\tmax %.3f %% at step %llu\tmean %.3f %%\tover the limit of %.1f %% at %llu steps\tlast quarter minus first %+.3f points\tother winner at %llu steps, at most %.3f %% apart in llama.cpp\n",
		over ? "FAIL" : "PASS", (unsigned long long)steps, 100 * worst, (unsigned long long)worst_step, 100 * sum / (double)steps, 100 * limit, (unsigned long long)over, 100 * growth, (unsigned long long)others, 100 * widest_flip);
	if ((lines && fclose(lines)) || (written && fclose(written)))
		stop("an output cannot be written");
	return over != 0;
}
