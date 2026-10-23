type Emitter = unsafe extern "C" fn(*mut u8, u32, *const u8) -> usize;
unsafe extern "C" {
	fn ptx_emit_matvec_q5_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn ptx_emit_matvec_q3_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn ptx_emit_matvec_f16(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn ptx_emit_matvec_bf16(out: *mut u8, sm: u32, name: *const u8) -> usize;
}
const ROW: &str = "mul.wide.u32 %a12, %r3, %r4;\ncvt.u64.u32 %a15, %r5;\nadd.u64 %a12, %a12, %a15;\nshr.u64 %a12, %a12, 5;\ncvt.u64.u32 %a14, %r1;";
const ROW_GUARD: &str = "setp.ge.u64 %p1, %a12, %a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a12;";
const CURSOR: &str = "cvt.u64.u32 %a13, %r8;\ncvt.u64.u32 %a14, %r2;";
const STEP: &str = "add.u64 %a13, %a13, 32;\nbra LOOP;";
const SPAN: &str = "mul.wide.u32 %a8, %r1, %r2;\nsetp.gt.u64 %p2, %a8, 0x7fffffffffffffff;\n@%p2 bra DONE;";
fn audit(ptx: &str, dense: bool) -> bool {
	let column = if dense { 9 } else { 10 };
	let guard = format!("LOOP:\nsetp.ge.u64 %p2, %a13, %a14;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r{column}, %a13;");
	let sequences = [ROW, ROW_GUARD, CURSOR, STEP, &guard];
	if sequences.iter().any(|s| ptx.matches(s).count() != 1) {
		return false;
	}
	if ptx.contains("mad.lo.u32 %r6") || ptx.contains("add.u32 %r10, %r10, 32;") || ptx.contains("add.u32 %r9,%r9,32;") {
		return false;
	}
	if dense {
		if ptx.matches(SPAN).count() != 1 {
			return false;
		}
		let span = ptx.find(SPAN).unwrap();
		let offset = ptx.find("mul.wide.u32 %a4,%r7,%r2;").unwrap();
		let shift = ptx.find("shl.b64 %a4,%a4,1;").unwrap();
		if !(span < offset && offset < shift) {
			return false;
		}
	}
	true
}
fn main() {
	for (name, emitter, bytes) in [
		("q5", ptx_emit_matvec_q5_k as Emitter, 176u128),
		("q3", ptx_emit_matvec_q3_k as Emitter, 110),
		("f16", ptx_emit_matvec_f16 as Emitter, 2),
		("bf16", ptx_emit_matvec_bf16 as Emitter, 2),
	] {
		let dense = bytes == 2;
		let mut output = vec![0xa5; 65536];
		let len = unsafe { emitter(output.as_mut_ptr(), 52, c"arithmetic_bounds".as_ptr().cast()) };
		assert!(len < output.len());
		assert_eq!(output[len], 0);
		assert!(output[len + 1..].iter().all(|b| *b == 0xa5));
		let ptx = std::str::from_utf8(&output[..len]).unwrap();
		assert!(audit(ptx, dense), "emitted wide arithmetic");
		assert!(!audit(&ptx.replace("mul.wide.u32 %a12, %r3, %r4;", "mad.lo.u32 %r6, %r3, %r4, %r5;"), dense));
		assert!(!audit(&ptx.replace("add.u64 %a13, %a13, 32;", "add.u32 %r10, %r10, 32;"), dense));
		if dense {
			assert!(!audit(&ptx.replace("0x7fffffffffffffff", "0xffffffffffffffff"), dense));
		}
		let maximum = u32::MAX as u128;
		let mut row_cases = 0;
		let mut old_row_aliases = 0;
		for threads in [32u32, 64, 256, 1024] {
			for block in [0u32, 1, (1 << 24) - 1, 1 << 24, (1 << 24) + 1, 536870911, u32::MAX] {
				for tid in [0, threads / 2, threads - 1] {
					let exact = block as u128 * threads as u128 + tid as u128;
					let widened = block as u64 * threads as u64 + tid as u64;
					assert_eq!(widened as u128, exact);
					let exact_row = block as u128 * (threads as u128 / 32) + tid as u128 / 32;
					assert_eq!((widened >> 5) as u128, exact_row);
					let old = block.wrapping_mul(threads).wrapping_add(tid) >> 5;
					old_row_aliases += usize::from(old as u128 != exact_row);
					for rows in [0u32, 1, 7, 8, 9, 134217727, 134217728, 134217729, u32::MAX] {
						let accepted = widened >> 5 < rows as u64;
						assert_eq!(accepted, exact_row < rows as u128);
						if accepted {
							assert!(exact_row < maximum);
							assert_eq!((widened >> 5) as u32 as u128, exact_row);
						}
						row_cases += 1;
					}
				}
			}
		}
		let old_alias_row = ((1u32 << 24).wrapping_mul(256)) >> 5;
		let wide_row = ((1u64 << 24) * 256) >> 5;
		assert_eq!(old_alias_row, 0);
		assert_eq!(wide_row, 134217728);
		assert!(old_row_aliases > 0);
		let mut cursor_cases = 0;
		let mut old_wraps = 0;
		for cols in [0u32, 1, 31, 32, 33, 255, 256, 257, u32::MAX - 63, u32::MAX - 32, u32::MAX - 31, u32::MAX - 1, u32::MAX] {
			for lane in 0u64..32 {
				let count = if lane < cols as u64 { 1 + (cols as u64 - 1 - lane) / 32 } else { 0 };
				let next = lane + count * 32;
				assert!(next >= cols as u64 && next <= u32::MAX as u64 + 31);
				if count > 0 {
					let last = next - 32;
					assert!(last < cols as u64);
					assert!(last < u32::MAX as u64);
				}
				if next > u32::MAX as u64 {
					assert!((next as u32) < cols);
					old_wraps += 1;
				}
				cursor_cases += 1;
			}
		}
		assert!(old_wraps > 0);
		if dense {
			let mut span_cases = 0;
			let mut rejected = 0;
			for rows in [0u32, 1, 7, 134217728, 1 << 31, (1 << 31) + 1, u32::MAX] {
				for cols in [0u32, 1, 31, 32, 257, u32::MAX - 1, u32::MAX] {
					let exact = rows as u128 * cols as u128;
					let widened = rows as u64 * cols as u64;
					assert_eq!(widened as u128, exact);
					let supported = widened <= 0x7fffffffffffffff;
					assert_eq!(supported, exact * 2 <= u64::MAX as u128);
					if supported && rows > 0 && cols > 0 {
						let last = (rows as u128 - 1) * cols as u128 * 2 + cols as u128 * 2 - 1;
						assert!(last < exact * 2 && last < u64::MAX as u128);
					}
					rejected += usize::from(!supported);
					span_cases += 1;
				}
			}
			assert!(rejected > 0);
			println!(
				"{name} span_cases={span_cases} rejected={rejected} max_row_stride={} supported_elements_max={} span_guard_before_access=true",
				maximum * 2,
				u64::MAX / 2
			);
		} else {
			let stride = maximum.div_ceil(256) * bytes;
			let extent = maximum * stride;
			assert!(stride <= maximum && extent <= u64::MAX as u128);
			assert!((maximum - 1) * stride + stride - 1 < extent);
			println!("{name} max_row_stride={stride} max_weight_extent={extent} fit_u64=true");
		}
		assert!(maximum * 4 <= u64::MAX as u128);
		println!(
			"{name} row_cases={row_cases} old_row_aliases={old_row_aliases} old_alias_row={old_alias_row} wide_row={wide_row} cursor_cases={cursor_cases} old_cursor_wraps={old_wraps} widest_next_cursor={} sequence_mutants_rejected=true giant_allocations=0 GPU_launches=0",
			u32::MAX as u64 + 31
		);
		std::fs::write(format!("bounds-{name}.ptx"), ptx).unwrap();
	}
}
