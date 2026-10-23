#include <cuda.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#define CK(x) do { CUresult r_ = (x); if (r_ != CUDA_SUCCESS) { const char *s; cuGetErrorString(r_, &s); fprintf(stderr, "%d %s -> %s\n", __LINE__, #x, s); exit(1); } } while (0)
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
static const char *ptx =
".version 7.0\n.target sm_35\n.address_size 64\n"
".visible .entry ping(.param .u64 mine, .param .u64 peer, .param .u32 n, .param .u32 first) {\n"
".reg .pred %p<4>; .reg .b32 %r<10>; .reg .b64 %a<4>;\n"
"ld.param.u64 %a1,[mine]; ld.param.u64 %a2,[peer]; ld.param.u32 %r1,[n]; ld.param.u32 %r2,[first];\n"
"mov.u32 %r3,0;\n"
"LOOP: setp.ge.u32 %p1,%r3,%r1; @%p1 bra DONE;\n"
"shl.b32 %r4,%r3,1; add.u32 %r5,%r4,1; add.u32 %r6,%r4,2;\n"
"setp.ne.u32 %p2,%r2,0; @!%p2 bra SECOND;\n"
"st.volatile.global.u32 [%a2],%r5;\n"
"W1: ld.volatile.global.u32 %r7,[%a1]; setp.ne.u32 %p3,%r7,%r6; @%p3 bra W1; bra NEXT;\n"
"SECOND: ld.volatile.global.u32 %r7,[%a1]; setp.ne.u32 %p3,%r7,%r5; @%p3 bra SECOND;\n"
"st.volatile.global.u32 [%a2],%r6;\n"
"NEXT: add.u32 %r3,%r3,1; bra LOOP;\nDONE: ret;\n}\n"
".visible .entry push(.param .u64 dst, .param .u64 src, .param .u32 words, .param .u32 reps) {\n"
".reg .pred %p<3>; .reg .b32 %r<12>; .reg .b64 %a<6>; .reg .b32 %v<6>;\n"
"ld.param.u64 %a1,[dst]; ld.param.u64 %a2,[src]; ld.param.u32 %r1,[words]; ld.param.u32 %r2,[reps];\n"
"mov.u32 %r3,%ctaid.x; mov.u32 %r4,%ntid.x; mov.u32 %r5,%tid.x; mad.lo.u32 %r6,%r3,%r4,%r5; mov.u32 %r7,%nctaid.x; mul.lo.u32 %r8,%r7,%r4;\n"
"mov.u32 %r9,0;\nREP: setp.ge.u32 %p1,%r9,%r2; @%p1 bra END; mov.u32 %r10,%r6;\n"
"L: setp.ge.u32 %p2,%r10,%r1; @%p2 bra NR; mul.wide.u32 %a3,%r10,16; add.u64 %a4,%a2,%a3; ld.global.v4.u32 {%v1,%v2,%v3,%v4},[%a4]; add.u64 %a5,%a1,%a3; st.global.v4.u32 [%a5],{%v1,%v2,%v3,%v4}; add.u32 %r10,%r10,%r8; bra L;\n"
"NR: add.u32 %r9,%r9,1; bra REP;\nEND: ret;\n}\n";
int main(void) {
	int n; CK(cuInit(0)); CK(cuDeviceGetCount(&n));
	CUcontext ctx[16]; CUmodule mod[16]; CUfunction fping[16], fpush[16]; CUdeviceptr flag[16], buf[16], big[16];
	for (int i = 0; i < n; i++) { CUdevice d; CK(cuDeviceGet(&d, i)); CK(cuCtxCreate(&ctx[i], 0, d)); { char log[8192]={0}; CUjit_option o[2]={CU_JIT_ERROR_LOG_BUFFER,CU_JIT_ERROR_LOG_BUFFER_SIZE_BYTES}; void *v[2]={log,(void*)(size_t)8192}; CUresult r=cuModuleLoadDataEx(&mod[i], ptx, 2, o, v); if (r) { fprintf(stderr,"jit: %s\n",log); exit(1);} } CK(cuModuleGetFunction(&fping[i], mod[i], "ping")); CK(cuModuleGetFunction(&fpush[i], mod[i], "push")); CK(cuMemAlloc(&flag[i], 256)); CK(cuMemAlloc(&buf[i], 1 << 20)); CK(cuMemAlloc(&big[i], 64 << 20)); }
	for (int i = 0; i < n; i++) for (int j = 0; j < n; j++) if (i != j) { int a; CK(cuDeviceCanAccessPeer(&a, i, j)); if (a) { CK(cuCtxSetCurrent(ctx[i])); cuCtxEnablePeerAccess(ctx[j], 0); } }
	printf("pair a b rtt_us one_way_us push40KB_us push40KB_GBps push64MB_GBps\n");
	for (int a = 0; a < n; a++) for (int b = a + 1; b < n; b++) {
		int ok; CK(cuDeviceCanAccessPeer(&ok, a, b)); if (!ok) continue;
		unsigned iters = 20000;
		for (int k = 0; k < 2; k++) { int dv = k ? b : a; CK(cuCtxSetCurrent(ctx[dv])); CK(cuMemsetD32(flag[dv], 0, 64)); CK(cuCtxSynchronize()); }
		unsigned first = 1, second = 0;
		void *pa[] = { &flag[a], &flag[b], &iters, &first }, *pb[] = { &flag[b], &flag[a], &iters, &second };
		double t0 = now();
		CK(cuCtxSetCurrent(ctx[b])); CK(cuLaunchKernel(fping[b], 1, 1, 1, 1, 1, 1, 0, 0, pb, 0));
		CK(cuCtxSetCurrent(ctx[a])); CK(cuLaunchKernel(fping[a], 1, 1, 1, 1, 1, 1, 0, 0, pa, 0));
		CK(cuCtxSynchronize()); CK(cuCtxSetCurrent(ctx[b])); CK(cuCtxSynchronize());
		double rtt = (now() - t0) / iters * 1e6;
		CK(cuCtxSetCurrent(ctx[a]));
		unsigned words = 40960 / 16, reps = 1000; void *pp[] = { &buf[b], &buf[a], &words, &reps };
		CK(cuLaunchKernel(fpush[a], 4, 1, 1, 256, 1, 1, 0, 0, pp, 0)); CK(cuCtxSynchronize());
		double t1 = now(); CK(cuLaunchKernel(fpush[a], 4, 1, 1, 256, 1, 1, 0, 0, pp, 0)); CK(cuCtxSynchronize()); double p40 = (now() - t1) / reps * 1e6;
		unsigned bw = (64 << 20) / 16, r1 = 3; void *pq[] = { &big[b], &big[a], &bw, &r1 };
		CK(cuLaunchKernel(fpush[a], 64, 1, 1, 256, 1, 1, 0, 0, pq, 0)); CK(cuCtxSynchronize());
		double t2 = now(); CK(cuLaunchKernel(fpush[a], 64, 1, 1, 256, 1, 1, 0, 0, pq, 0)); CK(cuCtxSynchronize()); double gbps = 3.0 * (64 << 20) / (now() - t2) / 1e9;
		printf("pair %d %d %.2f %.2f %.2f %.2f %.2f\n", a, b, rtt, rtt / 2, p40, 40960 / p40 / 1e3, gbps); fflush(stdout);
	}
	return 0;
}
