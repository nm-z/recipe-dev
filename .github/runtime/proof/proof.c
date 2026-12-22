// Holds the sums of every path against exact integer sums, on random codes and on the codes of the largest magnitude.
#include <stdint.h>
#include <stdio.h>
#include <string.h>
struct path {
	const char *name;
	int integer;
	int (*su16)(const void *, const void *), (*ss16)(const void *, const void *);
	int (*su4)(int, const void *, int), (*ss4)(int, const void *, int);
	int (*halves)(void);
	long (*slot)(long);
	float (*u)(int), (*s)(int);
};
#include "table.h"
static uint64_t state = 17;
static int draw(int low, int high) {
	state = state * 6364136223846793005u + 1442695040888963407u;
	return low + (int)((state >> 33) % (uint64_t)(high - low + 1));
}
int main(void) {
	int failed = 0;
	for (size_t p = 0; p < sizeof paths / sizeof *paths; p++) {
		const struct path *path = &paths[p];
		long wrong = 0, cases = 0;
		if (path->integer) {
			int halves = path->halves();
			for (int round = 0; round < 200000; round++) {
				_Alignas(16) int8_t weights[16];
				_Alignas(16) uint8_t staged[64] = {0};
				int8_t codes[16];
				int extreme = round < 64, sign = round & 1;
				for (int signed_weights = 0; signed_weights < 2; signed_weights++) {
					int exact = 0, exact4[4] = {0};
					for (int i = 0; i < 16; i++) {
						int low = signed_weights ? -128 : 0, high = signed_weights ? 127 : 63;
						int w = extreme ? (round & 2 ? low : high) : draw(low, high);
						int y = extreme ? (sign ^ (round & 4 ? i & 1 : 0) ? 127 : -127) : draw(-127, 127);
						weights[i] = (int8_t)w;
						codes[i] = (int8_t)y;
						exact += w * y;
						exact4[i / 4] += w * y;
						long slot = path->slot(i);
						if (halves) { int16_t wide = codes[i]; memcpy(staged + 2 * slot, &wide, 2); }
						else staged[slot] = (uint8_t)codes[i];
					}
					cases++;
					wrong += (signed_weights ? path->ss16 : path->su16)(weights, staged) != exact;
					for (int word = 0; word < 4; word++) {
						int packed;
						memcpy(&packed, weights + 4 * word, 4);
						wrong += (signed_weights ? path->ss4 : path->su4)(packed, staged, word) != exact4[word];
					}
				}
			}
		} else {
			for (int code = 0; code < 1 << 22; code++, cases++) wrong += path->u(code) != (float)code;
			for (int code = -(1 << 22) + 1; code < 1 << 22; code++, cases++) wrong += path->s(code) != (float)code;
		}
		printf("exact %-22s cases %8ld wrong %ld\n", path->name, cases, wrong);
		failed |= wrong != 0;
	}
	return failed;
}
