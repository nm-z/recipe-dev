// A stand-in for libcuda.so.1 that reports the limits of a GeForce RTX 2050 and runs nothing. Recipe compiles for the
// card it finds, so its kernels for that card are built on a machine without one.
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
int cuInit(unsigned flags) { (void)flags; return 0; }
int cuDriverGetVersion(int *version) { *version = 13050; return 0; }
int cuDeviceGetCount(int *count) { *count = 1; return 0; }
int cuDeviceGet(int *device, int ordinal) { *device = ordinal; return 0; }
int cuDeviceTotalMem_v2(size_t *bytes, int device) { (void)device; *bytes = (size_t)4096 << 20; return 0; }
int cuDeviceGetAttribute(int *value, int attribute, int device) {
	(void)device;
	switch (attribute) {
		case 1: *value = 1024; return 0;
		case 8: *value = 49152; return 0;
		case 10: *value = 32; return 0;
		case 16: *value = 16; return 0;
		case 39: *value = 1536; return 0;
		case 75: *value = 8; return 0;
		case 76: *value = 6; return 0;
		case 81: *value = 102400; return 0;
		case 82: *value = 65536; return 0;
		case 97: *value = 101376; return 0;
	}
	return 1;
}
int cuCtxCreate_v2(void **context, unsigned flags, int device) { (void)flags; (void)device; *context = (void *)1; return 0; }
int cuCtxSetCurrent(void *context) { (void)context; return 0; }
int cuCtxSynchronize(void) { return 0; }
int cuCtxEnablePeerAccess(void *context, unsigned flags) { (void)context; (void)flags; return 1; }
int cuMemAlloc_v2(uint64_t *pointer, size_t bytes) { *pointer = (uint64_t)(uintptr_t)calloc(1, bytes); return *pointer == 0; }
int cuMemFree_v2(uint64_t pointer) { free((void *)(uintptr_t)pointer); return 0; }
int cuMemcpyHtoD_v2(uint64_t to, const void *from, size_t bytes) { memcpy((void *)(uintptr_t)to, from, bytes); return 0; }
int cuMemcpyDtoH_v2(void *to, uint64_t from, size_t bytes) { memcpy(to, (const void *)(uintptr_t)from, bytes); return 0; }
int cuMemcpy2D_v2(const void *copy) { (void)copy; return 1; }
int cuMemsetD8_v2(uint64_t to, unsigned char value, size_t bytes) { memset((void *)(uintptr_t)to, value, bytes); return 0; }
int cuMemGetInfo_v2(size_t *available, size_t *total) { *available = (size_t)3072 << 20; *total = (size_t)4096 << 20; return 0; }
int cuMemHostAlloc(void **pointer, size_t bytes, unsigned flags) { (void)flags; *pointer = malloc(bytes); return *pointer == NULL; }
int cuMemFreeHost(void *pointer) { free(pointer); return 0; }
int cuMemHostGetDevicePointer_v2(uint64_t *device, void *pointer, unsigned flags) { (void)flags; *device = (uint64_t)(uintptr_t)pointer; return 0; }
int cuModuleLoadData(void **module, const void *image) { (void)image; *module = (void *)1; return 0; }
int cuModuleUnload(void *module) { (void)module; return 0; }
int cuModuleGetFunction(size_t *function, void *module, const char *name) { (void)module; (void)name; *function = 1; return 0; }
int cuModuleGetGlobal_v2(uint64_t *address, size_t *bytes, void *module, const char *name) { (void)address; (void)bytes; (void)module; (void)name; return 500; }
int cuFuncGetAttribute(int *value, int attribute, size_t function) { (void)attribute; (void)function; *value = 16; return 0; }
int cuFuncSetAttribute(size_t function, int attribute, int value) { (void)function; (void)attribute; (void)value; return 0; }
int cuOccupancyMaxActiveBlocksPerMultiprocessor(int *blocks, size_t function, int size, size_t dynamic) { (void)function; (void)size; (void)dynamic; *blocks = 4; return 0; }
int cuLaunchKernel(size_t function, unsigned gx, unsigned gy, unsigned gz, unsigned bx, unsigned by, unsigned bz, unsigned shared, void *stream, void **parameters, void **extra) {
	(void)function; (void)gx; (void)gy; (void)gz; (void)bx; (void)by; (void)bz; (void)shared; (void)stream; (void)parameters; (void)extra;
	return 1;
}
