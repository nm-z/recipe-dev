/* A stand-in for libhsa-runtime64: it names one AMD agent, so that Recipe plans and compiles for it, and runs nothing.
	FAKE_WAVE and FAKE_CUS describe the agent; the KFD properties come from the file FAKE_PROPERTIES. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static uint32_t number(const char *name) { const char *text = getenv(name); return text ? (uint32_t)strtoul(text, 0, 10) : 0; }

int open64(const char *path, int flags, ...)
{
	static int (*next)(const char *, int, ...);
	va_list list; va_start(list, flags); int mode = va_arg(list, int); va_end(list);
	if (!next) next = (int (*)(const char *, int, ...))dlsym(RTLD_NEXT, "open64");
	if (!strncmp(path, "/sys/class/kfd/", 15)) path = getenv("FAKE_PROPERTIES");
	return next(path, flags, mode);
}

int hsa_init(void) { return 0; }
int hsa_iterate_agents(int (*visit)(uint64_t, void *), void *data) { int status = visit(1, data); return status ? status : visit(2, data); }
int hsa_agent_get_info(uint64_t agent, int attribute, void *out)
{
	uint32_t *word = out;
	switch (attribute) {
	case 17: *word = agent == 2; return 0;
	case 6: *word = number("FAKE_WAVE"); return 0;
	case 8: *word = 1024; return 0;
	case 0xA002: case 0xA014: *word = number("FAKE_CUS"); return 0;
	case 0xA004: *word = 1; return 0;
	case 0xA114: *(uint64_t *)out = 0; return 0;
	case 0xA015: *(uint64_t *)out = 12868124672ull; return 0;
	default: return 1;
	}
}
int hsa_amd_agent_iterate_memory_pools(uint64_t agent, int (*visit)(uint64_t, void *), void *data) { return visit(agent * 10, data); }
int hsa_amd_memory_pool_get_info(uint64_t pool, int attribute, void *out)
{
	if (attribute == 0) *(uint32_t *)out = 0;
	else if (attribute == 1) *(uint32_t *)out = pool == 20 ? 4 : 3;
	else if (attribute == 2) *(size_t *)out = 12868124672ull;
	else return 1;
	return 0;
}
int hsa_amd_agents_allow_access(uint32_t count, const uint64_t *agents, const uint32_t *flags, const void *pointer) { return 0; }
int hsa_amd_memory_fill(void *pointer, uint32_t value, size_t count) { uint32_t *word = pointer; while (count--) *word++ = value; return 0; }
int hsa_amd_memory_pool_allocate(uint64_t pool, size_t bytes, uint32_t flags, void **out) { *out = calloc(1, bytes + 4096); return *out ? 0 : 1; }
int hsa_amd_memory_pool_free(void *pointer) { free(pointer); return 0; }
int hsa_memory_copy(void *to, const void *from, size_t bytes) { memcpy(to, from, bytes); return 0; }

static uint8_t *object; static size_t object_bytes;
int hsa_code_object_reader_create_from_memory(const void *bytes, size_t count, uint64_t *reader)
{
	object = malloc(count); memcpy(object, bytes, count); object_bytes = count; *reader = 1; return 0;
}
int hsa_code_object_reader_destroy(uint64_t reader) { return 0; }
int hsa_executable_create_alt(int profile, int rounding, void *options, uint64_t *out) { *out = 1; return 0; }
int hsa_executable_destroy(uint64_t executable) { return 0; }
int hsa_executable_load_agent_code_object(uint64_t executable, uint64_t agent, uint64_t reader, void *options, void *out) { return 0; }
int hsa_executable_freeze(uint64_t executable, void *options) { return 0; }

static char names[64][128]; static int name_count;
int hsa_executable_get_symbol_by_name(uint64_t executable, const char *name, const uint64_t *agent, uint64_t *symbol)
{
	int slot = name_count++ % 64; strncpy(names[slot], name, 127);
	char *end = strstr(names[slot], ".kd"); if (end) *end = 0;
	*symbol = slot + 1; return 0;
}
/* The value of KEY in the metadata map of kernel NAME: the last KEY before the name string. */
static uint32_t metadata(const char *name, const char *key)
{
	size_t length = strlen(name), key_length = strlen(key); uint32_t value = 0;
	uint8_t needle[130]; size_t head = length < 32 ? 1 : 2;
	if (length < 32) needle[0] = 0xa0 | length; else { needle[0] = 0xd9; needle[1] = length; }
	memcpy(needle + head, name, length);
	uint8_t *at = memmem(object, object_bytes, needle, head + length);
	for (uint8_t *scan = object; at && (scan = memmem(scan, at - scan, key, key_length)); ) {
		scan += key_length;
		value = *scan < 0x80 ? *scan : *scan == 0xcc ? scan[1] : *scan == 0xcd ? scan[1] << 8 | scan[2] : (uint32_t)scan[1] << 24 | scan[2] << 16 | scan[3] << 8 | scan[4];
	}
	return value;
}
int hsa_executable_symbol_get_info(uint64_t symbol, int attribute, void *out)
{
	const char *name = names[symbol - 1];
	if (attribute == 22) *(uint64_t *)out = 1;
	else if (attribute == 11) *(uint32_t *)out = metadata(name, ".kernarg_segment_size");
	else if (attribute == 13) *(uint32_t *)out = metadata(name, ".group_segment_fixed_size");
	else if (attribute == 14) *(uint32_t *)out = 0;
	else return 1;
	return 0;
}
struct queue { uint32_t kind, features; void *base; uint64_t doorbell; uint32_t size, reserved; uint64_t id; };
int hsa_queue_create(uint64_t agent, uint32_t size, uint32_t type, void *callback, void *data, uint32_t private_bytes, uint32_t group_bytes, struct queue **out)
{
	struct queue *queue = calloc(1, 256); queue->base = calloc(size, 64); queue->size = size; *out = queue; return 0;
}
uint64_t hsa_queue_add_write_index_scacq_screl(const struct queue *queue, uint64_t value) { static uint64_t index; uint64_t old = index; index += value; return old; }
int hsa_signal_create(int64_t value, uint32_t count, const uint64_t *consumers, uint64_t *out) { *out = 1; return 0; }
void hsa_signal_store_screlease(uint64_t signal, int64_t value) {}
int64_t hsa_signal_wait_scacquire(uint64_t signal, int condition, int64_t value, uint64_t timeout, int state) { return 0; }
