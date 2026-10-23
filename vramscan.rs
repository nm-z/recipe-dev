// Fill all allocatable VRAM of one GPU with address-derived patterns and report chunks that read back wrong.
// Build: rustc -O --edition 2024 vramscan.rs -l cuda ; run: vramscan <ordinal>
use std::ffi::c_void;

#[link(name = "cuda")]
unsafe extern "C" {
	fn cuInit(flags: u32) -> i32;
	fn cuDeviceGet(device: *mut i32, ordinal: i32) -> i32;
	fn cuCtxCreate_v2(ctx: *mut *mut c_void, flags: u32, device: i32) -> i32;
	fn cuCtxSynchronize() -> i32;
	fn cuModuleLoadData(module: *mut *mut c_void, image: *const c_void) -> i32;
	fn cuModuleGetFunction(function: *mut *mut c_void, module: *mut c_void, name: *const u8) -> i32;
	fn cuMemAlloc_v2(pointer: *mut u64, bytes: usize) -> i32;
	fn cuMemcpyDtoH_v2(host: *mut c_void, device: u64, bytes: usize) -> i32;
	fn cuMemsetD8_v2(pointer: u64, value: u8, bytes: usize) -> i32;
	fn cuMemGetInfo_v2(free: *mut usize, total: *mut usize) -> i32;
	fn cuLaunchKernel(f: *mut c_void, gx: u32, gy: u32, gz: u32, bx: u32, by: u32, bz: u32, shared: u32, stream: *mut c_void, params: *mut *mut c_void, extra: *mut *mut c_void) -> i32;
}

const PTX: &str = r#"
.version 6.0
.target sm_37
.address_size 64
.visible .entry fill(.param .u64 base, .param .u64 words, .param .u32 flip) {
	.reg .u64 %rd<8>; .reg .u32 %r<8>; .reg .pred %p;
	ld.param.u64 %rd1, [base]; ld.param.u64 %rd2, [words]; ld.param.u32 %r1, [flip];
	mov.u32 %r2, %ctaid.x; mov.u32 %r3, %ntid.x; mov.u32 %r4, %tid.x; mov.u32 %r5, %nctaid.x;
	mad.wide.u32 %rd3, %r2, %r3, 0; cvt.u64.u32 %rd4, %r4; add.u64 %rd3, %rd3, %rd4; mul.wide.u32 %rd5, %r5, %r3;
LOOP: setp.ge.u64 %p, %rd3, %rd2; @%p bra DONE;
	shl.b64 %rd6, %rd3, 2; add.u64 %rd7, %rd1, %rd6;
	cvt.u32.u64 %r6, %rd7; mul.lo.u32 %r6, %r6, -1640531535; xor.b32 %r6, %r6, %r1;
	st.global.u32 [%rd7], %r6; add.u64 %rd3, %rd3, %rd5; bra LOOP;
DONE: ret;
}
.visible .entry check(.param .u64 base, .param .u64 words, .param .u32 flip, .param .u64 errors) {
	.reg .u64 %rd<9>; .reg .u32 %r<9>; .reg .pred %p<2>;
	ld.param.u64 %rd1, [base]; ld.param.u64 %rd2, [words]; ld.param.u32 %r1, [flip]; ld.param.u64 %rd8, [errors];
	mov.u32 %r2, %ctaid.x; mov.u32 %r3, %ntid.x; mov.u32 %r4, %tid.x; mov.u32 %r5, %nctaid.x;
	mad.wide.u32 %rd3, %r2, %r3, 0; cvt.u64.u32 %rd4, %r4; add.u64 %rd3, %rd3, %rd4; mul.wide.u32 %rd5, %r5, %r3;
LOOP: setp.ge.u64 %p0, %rd3, %rd2; @%p0 bra DONE;
	shl.b64 %rd6, %rd3, 2; add.u64 %rd7, %rd1, %rd6;
	cvt.u32.u64 %r6, %rd7; mul.lo.u32 %r6, %r6, -1640531535; xor.b32 %r6, %r6, %r1;
	ld.global.cg.u32 %r7, [%rd7]; setp.ne.u32 %p1, %r6, %r7; @%p1 atom.global.add.u32 %r8, [%rd8], 1;
	add.u64 %rd3, %rd3, %rd5; bra LOOP;
DONE: ret;
}
"#;

fn check(status: i32, what: &str) {
	assert!(status == 0, "{what} failed: {status}");
}

fn main() {
	let ordinal: i32 = std::env::args().nth(1).expect("ordinal").parse().unwrap();
	let chunk: usize = 32 << 20;
	unsafe {
		check(cuInit(0), "init");
		let mut device = 0;
		check(cuDeviceGet(&mut device, ordinal), "device");
		let mut ctx = std::ptr::null_mut();
		check(cuCtxCreate_v2(&mut ctx, 0, device), "context");
		let source = format!("{PTX}\0");
		let mut module = std::ptr::null_mut();
		check(cuModuleLoadData(&mut module, source.as_ptr().cast()), "module");
		let (mut fill, mut verify) = (std::ptr::null_mut(), std::ptr::null_mut());
		check(cuModuleGetFunction(&mut fill, module, b"fill\0".as_ptr()), "fill");
		check(cuModuleGetFunction(&mut verify, module, b"check\0".as_ptr()), "check");
		let mut errors = 0u64;
		check(cuMemAlloc_v2(&mut errors, 8), "errors");
		let mut chunks = Vec::new();
		loop {
			let mut pointer = 0u64;
			if cuMemAlloc_v2(&mut pointer, chunk) != 0 { break; }
			chunks.push(pointer);
		}
		let (mut free, mut total) = (0, 0);
		check(cuMemGetInfo_v2(&mut free, &mut total), "info");
		println!("nv{ordinal} chunks {} ({} MiB) free after {} MiB of {} MiB", chunks.len(), chunks.len() * 32, free >> 20, total >> 20);
		let words = (chunk / 4) as u64;
		let mut bad = 0;
		for &base in &chunks {
			let mut count = 0u64;
			for flip in [0u32, u32::MAX] {
				let (mut base, mut words, mut flip) = (base, words, flip);
				let mut params = [(&mut base as *mut u64).cast::<c_void>(), (&mut words as *mut u64).cast(), (&mut flip as *mut u32).cast()];
				check(cuLaunchKernel(fill, 256, 1, 1, 256, 1, 1, 0, std::ptr::null_mut(), params.as_mut_ptr(), std::ptr::null_mut()), "fill launch");
				check(cuCtxSynchronize(), "fill sync");
				check(cuMemsetD8_v2(errors, 0, 8), "clear");
				let mut params = [(&mut base as *mut u64).cast::<c_void>(), (&mut words as *mut u64).cast(), (&mut flip as *mut u32).cast(), (&mut errors as *mut u64).cast()];
				check(cuLaunchKernel(verify, 256, 1, 1, 256, 1, 1, 0, std::ptr::null_mut(), params.as_mut_ptr(), std::ptr::null_mut()), "check launch");
				check(cuCtxSynchronize(), "check sync");
				let mut found = 0u32;
				check(cuMemcpyDtoH_v2((&mut found as *mut u32).cast(), errors, 4), "read errors");
				count += u64::from(found);
			}
			if count != 0 {
				bad += 1;
				println!("bad chunk {base:#x} +{} MiB errors {count}", (base - chunks[0]) >> 20);
			}
		}
		println!("nv{ordinal} bad chunks {bad}");
	}
}
