unsafe extern "C" {
	fn ptx_emit_matvec_q6_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn ptx_emit_matvec_iq2_xxs(out: *mut u8, sm: u32, name: *const u8) -> usize;
}

fn main() {
	for (kind, emit, stride, row, cursor, cols, temporary, block_end, group_end, subgroup_end) in [
		("q6", ptx_emit_matvec_q6_k as unsafe extern "C" fn(*mut u8, u32, *const u8) -> usize, 210u128, 12, 13, 14, 15, 15, 16, None),
		("iq2", ptx_emit_matvec_iq2_xxs as unsafe extern "C" fn(*mut u8, u32, *const u8) -> usize, 66u128, 16, 17, 18, 19, 19, 14, Some(15)),
	] {
		let mut bytes = vec![0u8; 131072];
		let length = unsafe { emit(bytes.as_mut_ptr(), 52, b"ordered_boundary\0".as_ptr()) };
		let ptx = std::str::from_utf8(&bytes[..length]).unwrap();
		let sequences = [
			format!("mul.wide.u32 %a{row},%r3,%r4;\ncvt.u64.u32 %a{temporary},%r5;\nadd.u64 %a{row},%a{row},%a{temporary};"),
			format!("setp.ge.u64 %p1,%a{row},%a{cols};\n@%p1 bra DONE;\ncvt.u32.u64 %r7,%a{row};"),
			format!("BLOCK:\nsetp.ge.u64 %p2,%a{cursor},%a{cols};\n@%p2 bra STORE;\ncvt.u32.u64 %r10,%a{cursor};"),
			format!("add.u64 %a{block_end},%a{cursor},256;\nsetp.gt.u64 %p3,%a{block_end},%a{cols};\nselp.u64 %a{block_end},%a{cols},%a{block_end},%p3;"),
			format!("LOOP:\nsetp.ge.u64 %p2,%a{cursor},%a{};", subgroup_end.unwrap_or(group_end)),
			format!("add.u64 %a{cursor},%a{cursor},1;\nbra LOOP;"),
		];
		for sequence in sequences {
			assert_eq!(ptx.matches(&sequence).count(), 1, "format={kind}, sequence={sequence}");
		}
		assert!(!ptx.contains("shr.u64"));
		assert!(!ptx.contains("mad.lo.u32"));
		assert!(!ptx.contains("shfl.sync"));
		let maximum = u32::MAX as u128;
		let mut row_checks = 0;
		for threads in [32u32, 64, 256, 1024] {
			for block in [0u32, 1, (1 << 24) - 1, 1 << 24, (1 << 24) + 1, 536870911, u32::MAX] {
				for tid in [0, threads / 2, threads - 1] {
					let exact = block as u128 * threads as u128 + tid as u128;
					let widened = block as u64 * threads as u64 + tid as u64;
					assert_eq!(widened as u128, exact);
					for rows in [0u32, 1, 7, 8, 9, 134217727, 134217728, 134217729, u32::MAX] {
						assert_eq!(widened < rows as u64, exact < rows as u128);
						if widened < rows as u64 {
							assert!(exact < maximum);
							assert_eq!(widened as u32 as u128, exact);
						}
						row_checks += 1;
					}
				}
			}
		}
		let mut cursor_checks = 0;
		for columns in [0u32, 1, 7, 8, 15, 16, 17, 31, 32, 33, 255, 256, 257, u32::MAX - 255, u32::MAX - 31, u32::MAX - 1, u32::MAX] {
			if columns == 0 { continue; }
			let last_block = (columns as u64 - 1) / 256;
			for block in [0, last_block.saturating_sub(1), last_block] {
				let start = block * 256;
				let end = (start + 256).min(columns as u64);
				assert_eq!(end as u128, (block as u128 * 256 + 256).min(columns as u128));
				let width = if kind == "q6" { 16 } else { 32 };
				let mut position = start;
				while position < end {
					assert!(position < columns as u64);
					assert_eq!(position as u32 as u64, position);
					let group_end = (position + width).min(end);
					assert!(group_end > position && group_end <= columns as u64);
					if kind == "iq2" {
						let mut sub = position;
						while sub < group_end {
							let sub_end = (sub + 8).min(group_end);
							assert!(sub_end > sub && sub_end <= group_end);
							sub = sub_end;
							cursor_checks += 1;
						}
					}
					position = group_end;
					cursor_checks += 1;
				}
				assert_eq!(position, end);
			}
		}
		let row_stride = maximum.div_ceil(256) * stride;
		let weight_extent = maximum * row_stride;
		assert!(row_stride <= maximum && weight_extent <= u64::MAX as u128);
		assert!(maximum * 4 <= u64::MAX as u128);
		std::fs::write(format!("{kind}-boundary.ptx"), ptx).unwrap();
		println!("format={kind} row_boundary_cases={row_checks} cursor_boundary_cases={cursor_checks} emitted_sequences=6 max_row_stride={row_stride} max_weight_extent={weight_extent} giant_allocations=0 GPU_launches=0");
	}
}
