#include <cuda.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#define CK(x) do { CUresult r_ = (x); if (r_ != CUDA_SUCCESS) { const char *s; cuGetErrorString(r_, &s); fprintf(stderr, "%s:%d %s -> %s\n", __FILE__, __LINE__, #x, s); exit(1); } } while (0)
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
int main(int argc, char **argv) {
	size_t big = 64ull << 20, lat_bytes = argc > 1 ? strtoull(argv[1], 0, 0) : 40960;
	int n; CK(cuInit(0)); CK(cuDeviceGetCount(&n));
	CUdevice dev[16]; CUcontext ctx[16]; CUdeviceptr buf[16], small[16];
	for (int i = 0; i < n; i++) {
		char name[64]; CK(cuDeviceGet(&dev[i], i)); CK(cuDeviceGetName(name, 64, dev[i]));
		int bus, slot; CK(cuDeviceGetAttribute(&bus, CU_DEVICE_ATTRIBUTE_PCI_BUS_ID, dev[i])); CK(cuDeviceGetAttribute(&slot, CU_DEVICE_ATTRIBUTE_PCI_DEVICE_ID, dev[i]));
		CK(cuCtxCreate(&ctx[i], 0, dev[i])); CK(cuMemAlloc(&buf[i], big)); CK(cuMemAlloc(&small[i], 1 << 20));
		printf("dev %d %s pci_bus=%02x\n", i, name, bus);
	}
	printf("access matrix (row=src can access col=dst)\n    ");
	for (int j = 0; j < n; j++) printf(" %d", j);
	printf("\n");
	int acc[16][16];
	for (int i = 0; i < n; i++) { printf("%d:  ", i); for (int j = 0; j < n; j++) { acc[i][j] = 0; if (i != j) CK(cuDeviceCanAccessPeer(&acc[i][j], dev[i], dev[j])); printf(" %c", i == j ? '-' : acc[i][j] ? 'Y' : 'n'); } printf("\n"); }
	for (int i = 0; i < n; i++) for (int j = 0; j < n; j++) if (i != j && acc[i][j]) { CK(cuCtxSetCurrent(ctx[i])); CUresult r = cuCtxEnablePeerAccess(ctx[j], 0); if (r != CUDA_SUCCESS && r != CUDA_ERROR_PEER_ACCESS_ALREADY_ENABLED) { printf("enable %d->%d failed %d\n", i, j, r); acc[i][j] = 0; } }
	printf("pair src dst p2p bw_GBps lat_us_%zuB lat_us_4B\n", lat_bytes);
	for (int i = 0; i < n; i++) for (int j = 0; j < n; j++) {
		if (i == j) continue;
		CK(cuCtxSetCurrent(ctx[i]));
		CK(cuMemcpyPeer(buf[j], ctx[j], buf[i], ctx[i], big)); CK(cuCtxSynchronize());
		double t0 = now(); int reps = 5;
		for (int r = 0; r < reps; r++) CK(cuMemcpyPeer(buf[j], ctx[j], buf[i], ctx[i], big));
		CK(cuCtxSynchronize()); CK(cuCtxSetCurrent(ctx[j])); CK(cuCtxSynchronize()); CK(cuCtxSetCurrent(ctx[i]));
		double bw = reps * (double)big / (now() - t0) / 1e9;
		double lat[2]; size_t sz[2] = { lat_bytes, 4 };
		for (int k = 0; k < 2; k++) { int m = 200; for (int w = 0; w < 10; w++) CK(cuMemcpyPeer(small[j], ctx[j], small[i], ctx[i], sz[k])); double a = now(); for (int r = 0; r < m; r++) CK(cuMemcpyPeer(small[j], ctx[j], small[i], ctx[i], sz[k])); lat[k] = (now() - a) / m * 1e6; }
		printf("pair %d %d %c %.2f %.1f %.1f\n", i, j, acc[i][j] ? 'Y' : 'n', bw, lat[0], lat[1]);
		fflush(stdout);
	}
	return 0;
}
