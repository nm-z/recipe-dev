use std::ffi::c_void;

unsafe extern "C" {
	fn cuda_check_add() -> i32;
	fn ptx_emit_matvec_q4_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	static cu: [usize; 11];
}

fn check(code: i32) {
	assert_eq!(code, 0, "CUDA status");
}

fn main() {
	unsafe { run() }
}

unsafe fn run() {
	unsafe {
		check(cuda_check_add());
		let attribute: extern "C" fn(*mut i32, i32, i32) -> i32 = std::mem::transmute(cu[2]);
		let load: extern "C" fn(*mut usize, *const u8) -> i32 = std::mem::transmute(cu[4]);
		let function: extern "C" fn(*mut usize, usize, *const u8) -> i32 = std::mem::transmute(cu[5]);
		let alloc: extern "C" fn(*mut u64, usize) -> i32 = std::mem::transmute(cu[6]);
		let htod: extern "C" fn(u64, *const c_void, usize) -> i32 = std::mem::transmute(cu[7]);
		let dtoh: extern "C" fn(*mut c_void, u64, usize) -> i32 = std::mem::transmute(cu[8]);
		let launch: extern "C" fn(usize, u32, u32, u32, u32, u32, u32, u32, usize, *mut *mut c_void, *mut *mut c_void) -> i32 = std::mem::transmute(cu[9]);
		let sync: extern "C" fn() -> i32 = std::mem::transmute(cu[10]);
		let mut major = 0;
		let mut minor = 0;
		check(attribute(&mut major, 75, 0));
		check(attribute(&mut minor, 76, 0));
		let mut ptx = vec![0u8; 65536];
		let name = b"q4_test\0";
		let len = ptx_emit_matvec_q4_k(ptx.as_mut_ptr(), (major * 10 + minor) as u32, name.as_ptr());
		assert!(len < ptx.len());
		if std::env::args().any(|s| s == "--negative") {
			let text = String::from_utf8(ptx[..len].to_vec()).unwrap();
			let broken = text.replace("[%a7+16]", "[%a7+15]");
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
		let mut module = 0;
		let mut kernel = 0;
		check(load(&mut module, ptx.as_ptr()));
		check(function(&mut kernel, module, name.as_ptr()));
		let mut total_bad = 0;
		for (mut rows, mut cols) in [(1u32, 256u32), (7, 512), (9, 768), (33, 4096), (1024, 4096)] {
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
			check(alloc(&mut dw, weights.len()));
			check(alloc(&mut dx, x.len() * 4));
			check(alloc(&mut dy, y.len() * 4));
			check(htod(dw, weights.as_ptr().cast(), weights.len()));
			check(htod(dx, x.as_ptr().cast(), x.len() * 4));
			check(htod(dy, y.as_ptr().cast(), y.len() * 4));
			let mut args: [*mut c_void; 5] = [(&mut dw as *mut u64).cast(), (&mut dx as *mut u64).cast(), (&mut dy as *mut u64).cast(), (&mut rows as *mut u32).cast(), (&mut cols as *mut u32).cast()];
			check(launch(kernel, rows.div_ceil(8), 1, 1, 256, 1, 1, 0, 0, args.as_mut_ptr(), std::ptr::null_mut()));
			check(sync());
			check(dtoh(y.as_mut_ptr().cast(), dy, y.len() * 4));
			let bad = y[..rows as usize].iter().zip(&expected).filter(|(a,b)| a.to_bits() != b.to_bits()).count();
			let guard_bad = y[rows as usize..].iter().filter(|v| v.to_bits() != 0x7fc00001).count();
			total_bad += bad + guard_bad;
			println!("q4_k rows={rows} cols={cols} mismatches={bad} guard_mismatches={guard_bad} ptx_bytes={len}");
		}
		std::process::exit(i32::from(total_bad != 0));
	}
}
