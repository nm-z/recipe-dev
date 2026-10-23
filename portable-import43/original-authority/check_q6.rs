use std::ffi::{c_char, c_void};

#[repr(C)]
#[derive(Default)]
struct Device { context: usize, ordinal: i32, sm: u32 }

unsafe extern "C" {
	fn ptx_emit_matvec_q6_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn cuda_open(device: *mut Device, ordinal: i32) -> i32;
	fn cuda_compile(out: *mut [usize; 2], ptx: *const u8, name: *const u8) -> i32;
	fn cuda_alloc(out: *mut u64, bytes: usize) -> i32;
	fn cuda_upload(dst: u64, src: *const c_void, bytes: usize) -> i32;
	fn cuda_download(dst: *mut c_void, src: u64, bytes: usize) -> i32;
	fn cuda_launch(kernel: usize, blocks: u32, threads: u32, args: *mut *mut c_void) -> i32;
	fn cuda_sync() -> i32;
	fn cuda_free(buffer: u64) -> i32;
	fn cuda_unload(module: usize) -> i32;
	fn cuda_close(context: usize) -> i32;
	fn dlopen(path: *const c_char, flags: i32) -> *mut c_void;
	fn dlsym(library: *mut c_void, name: *const c_char) -> *mut c_void;
	fn dlclose(library: *mut c_void) -> i32;
}

fn check(code: i32) { assert_eq!(code, 0, "CUDA status"); }
fn quant(row: usize, block: usize, k: usize) -> u8 { ((row * 11 + block * 7 + k * 13 + (k / 16) * 3) % 64) as u8 }
fn scale(row: usize, block: usize, group: usize) -> i8 { ((row * 19 + block * 29 + group * 17) % 256) as u8 as i8 }
fn block_scale(row: usize, block: usize) -> (u16, i64) {
	[(0x3000, 2), (0xb000, -2), (0x2c00, 1), (0x3400, 4), (0x0000, 0)][(row + block) % 5]
}

fn packed(rows: usize, blocks: usize) -> Vec<u8> {
	let mut weights = vec![0u8; rows * blocks * 210];
	for r in 0..rows {
		for b in 0..blocks {
			let raw = &mut weights[(r * blocks + b) * 210..][..210];
			for g in 0..16 { raw[192 + g] = scale(r, b, g) as u8; }
			raw[208..210].copy_from_slice(&block_scale(r, b).0.to_le_bytes());
			for half in 0..2 {
				for lane in 0..32 {
					let k = half * 128 + lane;
					let a = quant(r, b, k); let c = quant(r, b, k + 64);
					let bb = quant(r, b, k + 32); let d = quant(r, b, k + 96);
					raw[half * 64 + lane] = (a & 15) | ((c & 15) << 4);
					raw[half * 64 + lane + 32] = (bb & 15) | ((d & 15) << 4);
					raw[128 + half * 32 + lane] = (a >> 4) | ((bb >> 4) << 2) | ((c >> 4) << 4) | ((d >> 4) << 6);
				}
			}
		}
	}
	weights
}

fn reference(row: usize, cols: usize) -> f32 {
	let mut sum = 0i64;
	for k in 0..cols {
		let b = k / 256; let local = k % 256;
		let q = quant(row, b, local) as i64 - 32;
		let s = scale(row, b, local / 16) as i64;
		let x = ((k * 5 % 9) as i64) - 4;
		sum += block_scale(row, b).1 * s * q * x;
	}
	sum as f32 / 128.0
}

unsafe fn identity(device: i32) -> String {
	unsafe {
		let library = dlopen(c"libcuda.so.1".as_ptr(), 2); assert!(!library.is_null());
		let mut symbol = dlsym(library, c"cuDeviceGetUuid_v2".as_ptr());
		if symbol.is_null() { symbol = dlsym(library, c"cuDeviceGetUuid".as_ptr()); }
		assert!(!symbol.is_null());
		let get_uuid: extern "C" fn(*mut u8, i32) -> i32 = std::mem::transmute(symbol);
		let mut uuid = [0u8; 16]; check(get_uuid(uuid.as_mut_ptr(), device));
		check(dlclose(library));
		let h: String = uuid.iter().map(|b| format!("{b:02x}")).collect();
		format!("GPU-{}-{}-{}-{}-{}", &h[..8], &h[8..12], &h[12..16], &h[16..20], &h[20..])
	}
}

fn main() { unsafe { run(); } }
unsafe fn run() {
	unsafe {
		let mode = std::env::args().nth(1).unwrap_or_else(|| "positive".into());
		let mut device = Device::default(); check(cuda_open(&mut device, 0));
		let uuid = identity(device.ordinal);
		let expected_uuid = std::env::var("EXPECTED_GPU_UUID").unwrap(); assert_eq!(uuid, expected_uuid);
		println!("device=nv4 ordinal={} sm={} uuid={uuid}", device.ordinal, device.sm);
		let mut ptx = vec![0xa5u8; 65536]; let name = b"q6_test\0";
		let len = ptx_emit_matvec_q6_k(ptx.as_mut_ptr(), device.sm, name.as_ptr());
		assert!(len < ptx.len()); assert_eq!(ptx[len], 0); assert!(ptx[len + 1..].iter().all(|b| *b == 0xa5));
		let mut text = String::from_utf8(ptx[..len].to_vec()).unwrap();
		let replacement = match mode.as_str() {
			"negative-high" => Some(("shr.u32 %r19,%r19,%r20;","shr.u32 %r19,%r19,0;")),
			"negative-low" => Some(("shr.u32 %r17,%r17,%r18;","shr.u32 %r17,%r17,0;")),
			"negative-scale" => Some(("ld.global.s8 %r22,[%a8+192];","ld.global.u8 %r22,[%a8+192];")),
			"negative-guard" => Some(("setp.ge.u64 %p1,%a12,%a14;","setp.gt.u64 %p1,%a12,%a14;")),
			"negative-fast-high" => Some(("shr.u32 %r19,%r27,%r20;", "shr.u32 %r19,%r27,0;")),
"negative-fast-low" => Some(("shr.u32 %r17,%r26,%r18;", "shr.u32 %r17,%r26,0;")),
"negative-fast-input" => Some(("fma.rn.f32 %f8,%f4,%f9,%f8;", "fma.rn.f32 %f8,%f4,%f10,%f8;")),
			"positive" => None,
			_ => panic!("unknown check mode"),
		};
		if let Some((a,b)) = replacement { let expected = if mode == "negative-fast-high" || mode == "negative-fast-low" { 8 } else { 1 }; assert_eq!(text.matches(a).count(), expected); text = text.replace(a,b); }
		std::fs::write(format!("{mode}.ptx"), &text).unwrap();
		ptx = text.into_bytes(); ptx.push(0);
		let mut program = [0usize; 2]; check(cuda_compile(&mut program, ptx.as_ptr(), name.as_ptr()));
		let mut total_bad = 0;
		for (mut rows, mut cols) in [(0u32,256u32), (1,0), (1,1), (3,255), (7,256), (9,257), (17,511), (33,768), (129,4096), (1024,4096)] {
			let blocks = (cols as usize).div_ceil(256);
			let weights = packed(rows as usize + 64, blocks);
			let x: Vec<f32> = (0..cols as usize).map(|k| ((k * 5 % 9) as i32 - 4) as f32 / 8.0).collect();
			let expected: Vec<f32> = (0..rows as usize).map(|r| reference(r, cols as usize)).collect();
			let mut y = vec![f32::from_bits(0x7fc00001); rows as usize + 64];
			let (mut dw,mut dx,mut dy) = (0,0,0);
			check(cuda_alloc(&mut dw, weights.len().max(16))); check(cuda_alloc(&mut dx, (x.len()*4).max(16))); check(cuda_alloc(&mut dy, y.len()*4));
			if !weights.is_empty() { check(cuda_upload(dw, weights.as_ptr().cast(), weights.len())); }
			if !x.is_empty() { check(cuda_upload(dx, x.as_ptr().cast(), x.len()*4)); }
			check(cuda_upload(dy, y.as_ptr().cast(), y.len()*4));
			let mut args: [*mut c_void; 5] = [(&mut dw as *mut u64).cast(), (&mut dx as *mut u64).cast(), (&mut dy as *mut u64).cast(), (&mut rows as *mut u32).cast(), (&mut cols as *mut u32).cast()];
			check(cuda_launch(program[1], rows.div_ceil(256).max(1), 256, args.as_mut_ptr())); check(cuda_sync());
			check(cuda_download(y.as_mut_ptr().cast(), dy, y.len()*4));
			let bad = y[..rows as usize].iter().zip(&expected).filter(|(a,b)| a.to_bits()!=b.to_bits()).count();
			let guard_bad = y[rows as usize..].iter().filter(|v| v.to_bits()!=0x7fc00001).count();
			total_bad += bad + guard_bad;
			println!("mode={mode} rows={rows} cols={cols} mismatches={bad} guard_mismatches={guard_bad} ptx_bytes={len}");
			check(cuda_free(dw)); check(cuda_free(dx)); check(cuda_free(dy));
		}
		check(cuda_unload(program[0])); check(cuda_close(device.context));
		println!("mode={mode} total_mismatches={total_bad}");
		std::process::exit(i32::from(total_bad!=0));
	}
}
