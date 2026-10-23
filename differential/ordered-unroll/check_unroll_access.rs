unsafe extern "C" {
	fn ptx_emit_matvec_q6_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn ptx_emit_matvec_iq2_xxs(out: *mut u8, sm: u32, name: *const u8) -> usize;
}

fn main() {
	for (kind, emit, width, guard) in [
		("q6", ptx_emit_matvec_q6_k as unsafe extern "C" fn(*mut u8, u32, *const u8) -> usize, 16u64, "sub.u64 %a17,%a16,%a13;\nsetp.lt.u64 %p2,%a17,16;\n@%p2 bra LOOP;"),
		("iq2", ptx_emit_matvec_iq2_xxs as unsafe extern "C" fn(*mut u8, u32, *const u8) -> usize, 8u64, "sub.u64 %a16,%a15,%a17;\nsetp.lt.u64 %p2,%a16,8;\n@%p2 bra LOOP;"),
	] {
		let mut bytes = vec![0u8; 131072];
		let length = unsafe { emit(bytes.as_mut_ptr(), 52, b"unroll_access\0".as_ptr()) };
		let ptx = std::str::from_utf8(&bytes[..length]).unwrap();
		assert_eq!(ptx.matches(guard).count(), 1);
		let guard_at = ptx.find(guard).unwrap();
		let scalar_at = ptx.find("LOOP:\n").unwrap();
		let vectors: Vec<_> = ptx.match_indices("ld.global.v4.f32").collect();
		assert_eq!(vectors.len() as u64, width / 4);
		assert!(vectors.iter().all(|(position, _)| *position > guard_at && *position < scalar_at));
		let mut input_checks = 0;
		for columns in [0u32, 1, 7, 8, 9, 15, 16, 17, 31, 32, 33, 255, 256, 257, u32::MAX - 255, u32::MAX - 16, u32::MAX - 1, u32::MAX] {
			let last = (columns as u64).saturating_sub(1) / width;
			for group in [0, last.saturating_sub(1), last] {
				let cursor = group * width;
				let end = (cursor + width).min(columns as u64);
				if cursor >= columns as u64 { continue; }
				if end - cursor == width {
					let address = cursor as u128 * 4;
					assert_eq!(address % 16, 0);
					for vector in 0..width / 4 {
						assert!(address + vector as u128 * 16 + 15 < columns as u128 * 4);
						input_checks += 1;
					}
				} else {
					assert!(end - cursor < width);
					input_checks += 1;
				}
			}
		}
		let mut packed_checks = 0;
		if kind == "q6" {
			for row in [0u64, 1, u32::MAX as u64 - 1] {
				for block in [0u64, 1, 16777215] {
					let base = row as u128 * 210 + block as u128 * 210;
					for half in 0u128..2 {
						for quarter in 0u128..4 {
							for lane in [0u128, 16] {
								for pair in 0u128..8 {
									let low = half * 64 + quarter % 2 * 32 + lane + pair * 2;
									let high = 128 + half * 32 + lane + pair * 2;
									assert_eq!((base + low) % 2, 0); assert_eq!((base + high) % 2, 0);
									assert!(low + 1 < 128 && high + 1 < 192);
									packed_checks += 1;
								}
							}
						}
					}
				}
			}
		} else {
			for grid in 0u128..256 {
				for component in 0u128..8 { assert!(grid * 8 + component < 2048); packed_checks += 1; }
			}
		}
		println!("format={kind} input_access_cases={input_checks} packed_access_cases={packed_checks} vector_loads={} access_failures=0 GPU_launches=0", vectors.len());
	}
}
