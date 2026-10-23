use std::ffi::c_void;
mod cuda_identity;

unsafe extern "C" {
	fn ptx_emit_matvec_q4_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn cuda_open(state: *mut Device, ordinal: i32) -> i32;
	fn cuda_compile(out: *mut [usize; 2], ptx: *const u8, name: *const u8) -> i32;
	fn cuda_alloc(out: *mut u64, bytes: usize) -> i32;
	fn cuda_upload(dst: u64, src: *const c_void, bytes: usize) -> i32;
	fn cuda_download(dst: *mut c_void, src: u64, bytes: usize) -> i32;
	fn cuda_launch(kernel: usize, blocks: u32, threads: u32, args: *mut *mut c_void) -> i32;
	fn cuda_sync() -> i32;
	fn cuda_free(buffer: u64) -> i32;
	fn cuda_unload(module: usize) -> i32;
	fn cuda_close(context: usize) -> i32;
}

#[repr(C)]
#[derive(Default)]
struct Device {
	context: usize,
	ordinal: i32,
	sm: u32,
}

fn check(code: i32) {
	assert_eq!(code, 0, "CUDA status");
}

fn main() {
	unsafe { run() }
}

unsafe fn run() {
	unsafe {
		let mut device = Device::default();
		assert_ne!(cuda_open(&mut device, i32::MAX), 0);
		assert_eq!(device.context, 0);
		check(cuda_open(&mut device, 0));
		cuda_identity::report();
		let mut ptx = vec![0u8; 65536];
		let name = b"q4_test\0";
		let len = ptx_emit_matvec_q4_k(ptx.as_mut_ptr(), device.sm, name.as_ptr());
		assert!(len < ptx.len());
		if std::env::args().any(|s| s == "--negative") {
			let text = String::from_utf8(ptx[..len].to_vec()).unwrap();
			let broken = text.replace("[%a7+16]", "[%a7+20]");
			assert_ne!(text, broken);
			ptx = broken.into_bytes();
			ptx.push(0);
		}
		if std::env::args().any(|s| s == "--negative-nibble") {
			let text = String::from_utf8(ptx[..len].to_vec()).unwrap();
			let broken = text.replace("shr.u32 %r19, %r19, %r20;", "shr.u32 %r19, %r19, 0;");
			assert_ne!(text, broken);
			ptx = broken.into_bytes();
			ptx.push(0);
		}
		let mut compiled = [0usize; 2];
		assert_ne!(cuda_compile(&mut compiled, ptx.as_ptr(), b"missing_entry\0".as_ptr()), 0);
		assert_eq!(compiled, [0, 0]);
		check(cuda_compile(&mut compiled, ptx.as_ptr(), name.as_ptr()));
		let mut total_bad = 0;
		for (mut rows, mut cols) in [(1u32, 256u32), (7, 512), (9, 768), (33, 4096), (1024, 4096), (9, 8192), (9, 8448)] {
			let blocks = cols as usize / 256;
			let mut weights = vec![0u8; rows as usize * blocks * 144];
			let x: Vec<f32> = (0..cols).map(|k| ((k * 3 % 5) as i32 - 2) as f32 / 4.0).collect();
			let mut expected = vec![0f32; rows as usize];
			for r in 0..rows as usize {
				let mut sum = 0i64;
				for b in 0..blocks {
					let raw = &mut weights[(r * blocks + b) * 144..][..144];
					raw[..2].copy_from_slice(&0x3000u16.to_le_bytes());
					raw[2..4].copy_from_slice(&0x2c00u16.to_le_bytes());
					let scales: Vec<u8> = (0..8).map(|g| ((r * 11 + b * 7 + g * 13) % 64) as u8).collect();
					let mins: Vec<u8> = (0..8).map(|g| ((r * 19 + b * 3 + g * 23) % 64) as u8).collect();
					for g in 0..4 {
						raw[4 + g] = scales[g] | ((scales[g + 4] >> 4) << 6);
						raw[8 + g] = mins[g] | ((mins[g + 4] >> 4) << 6);
						raw[12 + g] = (scales[g + 4] & 15) | ((mins[g + 4] & 15) << 4);
					}
					for k in 0..256 {
						let g = k / 32;
						let q = ((r * 3 + b * 11 + k * 7 + g * 5) % 16) as u8;
						raw[16 + k / 64 * 32 + k % 32] |= q << ((g % 2) * 4);
						let w = 2 * scales[g] as i64 * q as i64 - mins[g] as i64;
						let xi = (x[b * 256 + k] * 4.0) as i64;
						sum += w * xi;
					}
				}
				expected[r] = sum as f32 / 64.0;
			}
			let mut y = vec![f32::from_bits(0x7fc00001); rows as usize + 64];
			let mut dw = 0;
			let mut dx = 0;
			let mut dy = 0;
			check(cuda_alloc(&mut dw, weights.len()));
			check(cuda_alloc(&mut dx, x.len() * 4));
			check(cuda_alloc(&mut dy, y.len() * 4));
			check(cuda_upload(dw, weights.as_ptr().cast(), weights.len()));
			check(cuda_upload(dx, x.as_ptr().cast(), x.len() * 4));
			check(cuda_upload(dy, y.as_ptr().cast(), y.len() * 4));
			let mut args: [*mut c_void; 5] = [(&mut dw as *mut u64).cast(), (&mut dx as *mut u64).cast(), (&mut dy as *mut u64).cast(), (&mut rows as *mut u32).cast(), (&mut cols as *mut u32).cast()];
			check(cuda_launch(compiled[1], rows.div_ceil(8), 256, args.as_mut_ptr()));
			check(cuda_sync());
			check(cuda_download(y.as_mut_ptr().cast(), dy, y.len() * 4));
			let bad = y[..rows as usize].iter().zip(&expected).filter(|(a,b)| a.to_bits() != b.to_bits()).count();
			let guard_bad = y[rows as usize..].iter().filter(|v| v.to_bits() != 0x7fc00001).count();
			total_bad += bad + guard_bad;
			println!("q4_k rows={rows} cols={cols} mismatches={bad} guard_mismatches={guard_bad} ptx_bytes={len}");
			check(cuda_free(dw));
			check(cuda_free(dx));
			check(cuda_free(dy));
		}
		check(cuda_unload(compiled[0]));
		check(cuda_close(device.context));
		println!("runtime invalid_device=rejected missing_entry=rejected resources=released target=sm_{}", device.sm);
		std::process::exit(i32::from(total_bad != 0));
	}
}
