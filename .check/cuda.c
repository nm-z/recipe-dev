/* A stand-in for libcuda.so.1: it names one device with the limits of one die of a Tesla M60 (sm_52), or with those that the
	compiler's -D options give, so that Recipe plans and compiles for it. Memory is the machine's own, and a launch runs nothing. */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#ifndef MAJOR
#define MAJOR 5
#define MINOR 2
#define THREADS 2048
#define SHARED 98304
#define OPTIN 0
#define DRIVER 12040
#define MEMORY (8ull << 30)
#endif

int cuInit(unsigned flags) { return 0; }
int cuDriverGetVersion(int *out) { *out = DRIVER; return 0; }
int cuDeviceGetCount(int *out) { *out = 1; return 0; }
int cuDeviceGet(int *out, int ordinal) { *out = ordinal; return 0; }
int cuDeviceTotalMem_v2(size_t *out, int device) { *out = MEMORY; return 0; }
int cuDeviceGetAttribute(int *out, int kind, int device)
{
	switch (kind) {
	case 1: *out = 1024; break;
	case 8: *out = 49152; break;
	case 10: *out = 32; break;
	case 16: *out = 16; break;
	case 39: *out = THREADS; break;
	case 75: *out = MAJOR; break;
	case 76: *out = MINOR; break;
	case 81: *out = SHARED; break;
	case 97: *out = OPTIN; break;
	case 82: *out = 65536; break;
	default: *out = 0;
	}
	return 0;
}
int cuCtxCreate_v2(void **out, unsigned flags, int device) { *out = (void *)1; return 0; }
int cuCtxSetCurrent(void *context) { return 0; }
int cuCtxSynchronize(void) { return 0; }
int cuCtxEnablePeerAccess(void *context, unsigned flags) { return 0; }
int cuMemAlloc_v2(uint64_t *out, size_t bytes) { *out = (uint64_t)calloc(1, bytes + 4096); return *out ? 0 : 2; }
int cuMemFree_v2(uint64_t pointer) { free((void *)pointer); return 0; }
int cuMemcpyHtoD_v2(uint64_t to, const void *from, size_t bytes) { memcpy((void *)to, from, bytes); return 0; }
int cuMemcpyDtoH_v2(void *to, uint64_t from, size_t bytes) { memcpy(to, (void *)from, bytes); return 0; }
int cuMemcpy2D_v2(const void *copy) { return 0; }
int cuMemsetD8_v2(uint64_t to, unsigned char value, size_t bytes) { memset((void *)to, value, bytes); return 0; }
int cuMemGetInfo_v2(size_t *left, size_t *total) { *left = MEMORY - (600ull << 20); *total = MEMORY; return 0; }
int cuMemHostAlloc(void **out, size_t bytes, unsigned flags) { *out = calloc(1, bytes + 4096); return *out ? 0 : 2; }
int cuMemFreeHost(void *pointer) { free(pointer); return 0; }
int cuMemHostGetDevicePointer_v2(uint64_t *out, void *pointer, unsigned flags) { *out = (uint64_t)pointer; return 0; }
int cuModuleLoadData(void **out, const void *image) { *out = (void *)1; return 0; }
int cuModuleUnload(void *module) { return 0; }
int cuModuleGetFunction(void **out, void *module, const char *name) { *out = (void *)1; return 0; }
int cuModuleGetGlobal_v2(uint64_t *out, size_t *bytes, void *module, const char *name) { static uint64_t words[512]; *out = (uint64_t)words; *bytes = 8; return 0; }
int cuFuncGetAttribute(int *out, int kind, void *function) { *out = kind == 0 ? 1024 : kind == 4 ? 60 : kind == 8 ? OPTIN : 0; return 0; }
int cuFuncSetAttribute(void *function, int kind, int value) { return 0; }
int cuOccupancyMaxActiveBlocksPerMultiprocessor(int *out, void *function, int width, size_t shared) { *out = 32; return 0; }
int cuLaunchKernel(void *function, unsigned x, unsigned y, unsigned z, unsigned width, unsigned height, unsigned depth, unsigned shared, void *stream, void **arguments, void **extra) { return 0; }
