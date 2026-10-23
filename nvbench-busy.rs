// Streaming-read bandwidth per GPU and P2P flag round-trip latency between GPU pairs.
// Build: rustc -O nvbench.rs -l cuda
use std::ffi::c_void;
use std::time::Instant;

type Ctx = *mut c_void;
type Module = *mut c_void;
type Function = *mut c_void;
type Stream = *mut c_void;

#[link(name = "cuda")]
unsafe extern "C" {
	fn cuInit(flags: u32) -> i32;
	fn cuDeviceGet(device: *mut i32, ordinal: i32) -> i32;
	fn cuCtxCreate_v2(ctx: *mut Ctx, flags: u32, device: i32) -> i32;
	fn cuCtxSetCurrent(ctx: Ctx) -> i32;
	fn cuCtxSynchronize() -> i32;
	fn cuCtxEnablePeerAccess(peer: Ctx, flags: u32) -> i32;
	fn cuModuleLoadData(module: *mut Module, image: *const c_void) -> i32;
	fn cuModuleGetFunction(function: *mut Function, module: Module, name: *const u8) -> i32;
	fn cuMemAlloc_v2(pointer: *mut u64, bytes: usize) -> i32;
	fn cuMemsetD8_v2(pointer: u64, value: u8, bytes: usize) -> i32;
	fn cuLaunchKernel(f: Function, gx: u32, gy: u32, gz: u32, bx: u32, by: u32, bz: u32, shared: u32, stream: Stream, params: *mut *mut c_void, extra: *mut *mut c_void) -> i32;
	fn cuMemHostAlloc(pointer: *mut *mut c_void, bytes: usize, flags: u32) -> i32;
	fn cuMemHostGetDevicePointer_v2(device: *mut u64, host: *mut c_void, flags: u32) -> i32;
	fn cuDeviceGetAttribute(value: *mut i32, attribute: i32, device: i32) -> i32;
}

fn check(status: i32, what: &str) {
	assert!(status == 0, "{what} failed: {status}");
}

const PTX: &str = r#"
.version 6.0
.target sm_37
.address_size 64
.visible .entry stream(.param .u64 input, .param .u64 count, .param .u64 output) {
	.reg .u64 %rd<12>; .reg .u32 %r<16>; .reg .pred %p;
	ld.param.u64 %rd1, [input]; ld.param.u64 %rd2, [count]; ld.param.u64 %rd3, [output];
	mov.u32 %r1, %ctaid.x; mov.u32 %r2, %ntid.x; mov.u32 %r3, %tid.x; mov.u32 %r4, %nctaid.x;
	mad.wide.u32 %rd4, %r1, %r2, 0; cvt.u64.u32 %rd5, %r3; add.u64 %rd4, %rd4, %rd5;
	mul.wide.u32 %rd6, %r4, %r2;
	mov.u32 %r10, 0;
LOOP:
	setp.ge.u64 %p, %rd4, %rd2; @%p bra DONE;
	shl.b64 %rd7, %rd4, 4; add.u64 %rd8, %rd1, %rd7;
	ld.global.nc.v4.u32 {%r5, %r6, %r7, %r8}, [%rd8];
	xor.b32 %r10, %r10, %r5; xor.b32 %r10, %r10, %r6; xor.b32 %r10, %r10, %r7; xor.b32 %r10, %r10, %r8;
	add.u64 %rd4, %rd4, %rd6; bra LOOP;
DONE:
	mad.wide.u32 %rd9, %r1, %r2, 0; add.u64 %rd9, %rd9, %rd5; shl.b64 %rd9, %rd9, 2; add.u64 %rd10, %rd3, %rd9;
	st.global.u32 [%rd10], %r10;
	ret;
}
.visible .entry busypong(.param .u64 local, .param .u64 remote, .param .u32 rounds, .param .u32 starter, .param .u64 spin) {
	.reg .u64 %rd<6>; .reg .u32 %r<10>; .reg .pred %p<6>;
	ld.param.u64 %rd1, [local]; ld.param.u64 %rd2, [remote]; ld.param.u32 %r1, [rounds]; ld.param.u32 %r2, [starter]; ld.param.u64 %rd3, [spin];
	mov.u32 %r5, %ctaid.x; mov.u32 %r6, %tid.x; setp.ne.u32 %p4, %r5, 0; @%p4 bra SPIN;
	setp.ge.u32 %p4, %r6, 32; @%p4 bra SPIN;
	setp.ne.u32 %p4, %r6, 0; @%p4 bra QUIT;
	setp.ne.u32 %p1, %r2, 0;
	mov.u32 %r3, 1;
BROUND:
	setp.gt.u32 %p2, %r3, %r1; @%p2 bra BDONE;
	@!%p1 bra BWAIT;
	st.volatile.global.u32 [%rd2], %r3; membar.sys;
BWAIT:
	ld.volatile.global.u32 %r4, [%rd1];
	setp.ne.u32 %p3, %r4, %r3; @%p3 bra BWAIT;
	@%p1 bra BNEXT;
	st.volatile.global.u32 [%rd2], %r3; membar.sys;
BNEXT:
	add.u32 %r3, %r3, 1; bra BROUND;
BDONE:
	mov.u32 %r8, 1; st.volatile.global.u32 [%rd3], %r8; membar.gl;
	ret;
QUIT:
	ret;
SPIN:
	ld.volatile.global.u32 %r9, [%rd3];
	setp.eq.u32 %p5, %r9, 0; @%p5 bra SPIN;
	ret;
}
.visible .entry pingpong(.param .u64 local, .param .u64 remote, .param .u32 rounds, .param .u32 starter) {
	.reg .u64 %rd<4>; .reg .u32 %r<8>; .reg .pred %p<4>;
	ld.param.u64 %rd1, [local]; ld.param.u64 %rd2, [remote]; ld.param.u32 %r1, [rounds]; ld.param.u32 %r2, [starter];
	setp.ne.u32 %p1, %r2, 0;
	mov.u32 %r3, 1;
ROUND:
	setp.gt.u32 %p2, %r3, %r1; @%p2 bra DONE;
	@!%p1 bra WAIT;
	st.volatile.global.u32 [%rd2], %r3; membar.sys;
WAIT:
	ld.volatile.global.u32 %r4, [%rd1];
	setp.ne.u32 %p3, %r4, %r3; @%p3 bra WAIT;
	@%p1 bra NEXT;
	st.volatile.global.u32 [%rd2], %r3; membar.sys;
NEXT:
	add.u32 %r3, %r3, 1; bra ROUND;
DONE:
	ret;
}
"#;

struct Gpu {
	ctx: Ctx,
	stream: Function,
	pingpong: Function,
	busypong: Function,
	sms: i32,
}

fn open(ordinal: i32) -> Gpu {
	unsafe {
		let mut device = 0;
		check(cuDeviceGet(&mut device, ordinal), "device");
		let mut ctx = std::ptr::null_mut();
		check(cuCtxCreate_v2(&mut ctx, 0, device), "context");
		let source = format!("{PTX}\0");
		let mut module = std::ptr::null_mut();
		check(cuModuleLoadData(&mut module, source.as_ptr().cast()), "module");
		let (mut stream, mut pingpong, mut busypong) = (std::ptr::null_mut(), std::ptr::null_mut(), std::ptr::null_mut());
		check(cuModuleGetFunction(&mut busypong, module, b"busypong\0".as_ptr()), "busypong symbol");
		check(cuModuleGetFunction(&mut stream, module, b"stream\0".as_ptr()), "stream symbol");
		check(cuModuleGetFunction(&mut pingpong, module, b"pingpong\0".as_ptr()), "pingpong symbol");
		let mut sms = 0;
		check(cuDeviceGetAttribute(&mut sms, 16, device), "sm count");
		Gpu { ctx, stream, pingpong, busypong, sms }
	}
}

fn bandwidth(gpu: &Gpu, bytes: usize) -> f64 {
	unsafe {
		check(cuCtxSetCurrent(gpu.ctx), "current");
		let (mut input, mut output) = (0u64, 0u64);
		check(cuMemAlloc_v2(&mut input, bytes), "alloc input");
		check(cuMemsetD8_v2(input, 1, bytes), "memset");
		let (grid, block) = (gpu.sms as u32 * 8, 256u32);
		check(cuMemAlloc_v2(&mut output, (grid * block) as usize * 4), "alloc output");
		let mut count = (bytes / 16) as u64;
		let mut params = [(&mut input as *mut u64).cast::<c_void>(), (&mut count as *mut u64).cast(), (&mut output as *mut u64).cast()];
		let mut best = f64::MAX;
		for _ in 0..6 {
			let started = Instant::now();
			check(cuLaunchKernel(gpu.stream, grid, 1, 1, block, 1, 1, 0, std::ptr::null_mut(), params.as_mut_ptr(), std::ptr::null_mut()), "launch");
			check(cuCtxSynchronize(), "sync");
			best = best.min(started.elapsed().as_secs_f64());
		}
		bytes as f64 / best / 1e9
	}
}

fn latency(a: &Gpu, b: &Gpu, rounds: u32) -> f64 {
	unsafe {
		check(cuCtxSetCurrent(a.ctx), "current a");
		let status = cuCtxEnablePeerAccess(b.ctx, 0);
		assert!(status == 0 || status == 704, "peer a->b {status}");
		let mut flag_a = 0u64;
		check(cuMemAlloc_v2(&mut flag_a, 256), "flag a");
		check(cuMemsetD8_v2(flag_a, 0, 256), "clear a");
		check(cuCtxSetCurrent(b.ctx), "current b");
		let status = cuCtxEnablePeerAccess(a.ctx, 0);
		assert!(status == 0 || status == 704, "peer b->a {status}");
		let mut flag_b = 0u64;
		check(cuMemAlloc_v2(&mut flag_b, 256), "flag b");
		check(cuMemsetD8_v2(flag_b, 0, 256), "clear b");
		check(cuCtxSynchronize(), "sync b");
		let (mut rounds, mut starter, mut other) = (rounds, 1u32, 0u32);
		let started = Instant::now();
		let mut params_b = [(&mut flag_b as *mut u64).cast::<c_void>(), (&mut flag_a as *mut u64).cast(), (&mut rounds as *mut u32).cast(), (&mut other as *mut u32).cast()];
		check(cuLaunchKernel(b.pingpong, 1, 1, 1, 1, 1, 1, 0, std::ptr::null_mut(), params_b.as_mut_ptr(), std::ptr::null_mut()), "launch b");
		check(cuCtxSetCurrent(a.ctx), "current a");
		let mut params_a = [(&mut flag_a as *mut u64).cast::<c_void>(), (&mut flag_b as *mut u64).cast(), (&mut rounds as *mut u32).cast(), (&mut starter as *mut u32).cast()];
		check(cuLaunchKernel(a.pingpong, 1, 1, 1, 1, 1, 1, 0, std::ptr::null_mut(), params_a.as_mut_ptr(), std::ptr::null_mut()), "launch a");
		check(cuCtxSynchronize(), "sync a");
		check(cuCtxSetCurrent(b.ctx), "current b");
		check(cuCtxSynchronize(), "sync b");
		started.elapsed().as_secs_f64() / (2.0 * rounds as f64) * 1e6
	}
}

fn host_latency(a: &Gpu, b: &Gpu, rounds: u32) -> f64 {
	unsafe {
		let mut host = std::ptr::null_mut();
		check(cuMemHostAlloc(&mut host, 256, 0x1 | 0x2), "host alloc");
		std::ptr::write_bytes(host.cast::<u8>(), 0, 256);
		let (mut device_a, mut device_b) = (0u64, 0u64);
		check(cuCtxSetCurrent(a.ctx), "current a");
		check(cuMemHostGetDevicePointer_v2(&mut device_a, host, 0), "map a");
		check(cuCtxSetCurrent(b.ctx), "current b");
		check(cuMemHostGetDevicePointer_v2(&mut device_b, host, 0), "map b");
		let (mut flag_a_on_a, mut flag_b_on_a) = (device_a, device_a + 128);
		let (mut flag_a_on_b, mut flag_b_on_b) = (device_b, device_b + 128);
		let (mut rounds, mut starter, mut other) = (rounds, 1u32, 0u32);
		let started = Instant::now();
		let mut params_b = [(&mut flag_b_on_b as *mut u64).cast::<c_void>(), (&mut flag_a_on_b as *mut u64).cast(), (&mut rounds as *mut u32).cast(), (&mut other as *mut u32).cast()];
		check(cuLaunchKernel(b.pingpong, 1, 1, 1, 1, 1, 1, 0, std::ptr::null_mut(), params_b.as_mut_ptr(), std::ptr::null_mut()), "launch b");
		check(cuCtxSetCurrent(a.ctx), "current a");
		let mut params_a = [(&mut flag_a_on_a as *mut u64).cast::<c_void>(), (&mut flag_b_on_a as *mut u64).cast(), (&mut rounds as *mut u32).cast(), (&mut starter as *mut u32).cast()];
		check(cuLaunchKernel(a.pingpong, 1, 1, 1, 1, 1, 1, 0, std::ptr::null_mut(), params_a.as_mut_ptr(), std::ptr::null_mut()), "launch a");
		check(cuCtxSynchronize(), "sync a");
		check(cuCtxSetCurrent(b.ctx), "current b");
		check(cuCtxSynchronize(), "sync b");
		started.elapsed().as_secs_f64() / (2.0 * rounds as f64) * 1e6
	}
}

fn busy_host_latency(a: &Gpu, b: &Gpu, rounds: u32, blocks: u32) -> f64 {
	unsafe {
		let mut host = std::ptr::null_mut();
		check(cuMemHostAlloc(&mut host, 256, 0x1 | 0x2), "host alloc");
		std::ptr::write_bytes(host.cast::<u8>(), 0, 256);
		let (mut device_a, mut device_b) = (0u64, 0u64);
		check(cuCtxSetCurrent(a.ctx), "current a");
		check(cuMemHostGetDevicePointer_v2(&mut device_a, host, 0), "map a");
		let mut spin_a = 0u64; check(cuMemAlloc_v2(&mut spin_a, 256), "spin a"); check(cuMemsetD8_v2(spin_a, 0, 256), "clear spin a");
		check(cuCtxSetCurrent(b.ctx), "current b");
		check(cuMemHostGetDevicePointer_v2(&mut device_b, host, 0), "map b");
		let mut spin_b = 0u64; check(cuMemAlloc_v2(&mut spin_b, 256), "spin b"); check(cuMemsetD8_v2(spin_b, 0, 256), "clear spin b");
		let (mut flag_a_on_a, mut flag_b_on_a) = (device_a, device_a + 128);
		let (mut flag_a_on_b, mut flag_b_on_b) = (device_b, device_b + 128);
		let (mut rounds, mut starter, mut other) = (rounds, 1u32, 0u32);
		let started = Instant::now();
		let mut params_b = [(&mut flag_b_on_b as *mut u64).cast::<c_void>(), (&mut flag_a_on_b as *mut u64).cast(), (&mut rounds as *mut u32).cast(), (&mut other as *mut u32).cast(), (&mut spin_b as *mut u64).cast()];
		check(cuLaunchKernel(b.busypong, blocks, 1, 1, 512, 1, 1, 0, std::ptr::null_mut(), params_b.as_mut_ptr(), std::ptr::null_mut()), "launch b");
		check(cuCtxSetCurrent(a.ctx), "current a");
		let mut params_a = [(&mut flag_a_on_a as *mut u64).cast::<c_void>(), (&mut flag_b_on_a as *mut u64).cast(), (&mut rounds as *mut u32).cast(), (&mut starter as *mut u32).cast(), (&mut spin_a as *mut u64).cast()];
		check(cuLaunchKernel(a.busypong, blocks, 1, 1, 512, 1, 1, 0, std::ptr::null_mut(), params_a.as_mut_ptr(), std::ptr::null_mut()), "launch a");
		check(cuCtxSynchronize(), "sync a");
		check(cuCtxSetCurrent(b.ctx), "current b");
		check(cuCtxSynchronize(), "sync b");
		started.elapsed().as_secs_f64() / (2.0 * rounds as f64) * 1e6
	}
}

fn main() {
	unsafe { check(cuInit(0), "init") };
	let gpus = (0..8).map(open).collect::<Vec<_>>();
	for (a, b) in [(1, 2), (6, 7), (1, 6)] {
		for blocks in [1u32, 16] {
			println!("nv{a}<->nv{b} machine RAM one-way, {blocks} blocks of 512 spinning: {:.2} us", busy_host_latency(&gpus[a], &gpus[b], 5000, blocks));
		}
	}
}
