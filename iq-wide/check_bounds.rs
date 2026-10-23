unsafe extern "C" { fn ptx_emit_matvec_iq2_xxs(out:*mut u8,sm:u32,name:*const u8)->usize; }

fn main() {
	let mut bytes=vec![0u8;65536];let length=unsafe{ptx_emit_matvec_iq2_xxs(bytes.as_mut_ptr(),52,b"iq2_boundary\0".as_ptr())};
	let ptx=std::str::from_utf8(&bytes[..length]).unwrap();
	for sequence in [
		"mul.wide.u32 %a16, %r3, %r4;\ncvt.u64.u32 %a19, %r5;\nadd.u64 %a16, %a16, %a19;\nshr.u64 %a16, %a16, 5;\ncvt.u64.u32 %a18, %r1;",
		"setp.ge.u64 %p1, %a16, %a18;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a16;",
		"cvt.u64.u32 %a17, %r8;\ncvt.u64.u32 %a18, %r2;",
		"LOOP:\nsetp.ge.u64 %p2, %a17, %a18;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r10, %a17;",
		"add.u64 %a17, %a17, 32;\nbra LOOP;",
	] {assert_eq!(ptx.matches(sequence).count(),1,"emitted arithmetic sequence");}
	assert!(!ptx.contains("mad.lo.u32 %r6"));assert!(!ptx.contains("add.u32 %r10, %r10, 32;"));
	let maximum=u32::MAX as u128;
	let mut row_checks=0;
	for threads in [32u32,64,256,1024] {
		for block in [0u32,1,(1<<24)-1,1<<24,(1<<24)+1,536870911,u32::MAX] {
			for tid in [0,threads/2,threads-1] {
				let exact=(block as u128)*(threads as u128)+tid as u128;
				let widened=(block as u64)*(threads as u64)+tid as u64;
				assert_eq!(widened as u128,exact);
				let expected_row=(block as u128)*(threads as u128/32)+(tid as u128/32);
				assert_eq!((widened>>5)as u128,expected_row);
				for rows in [0u32,1,7,8,9,134217727,134217728,134217729,u32::MAX] {
					let accepted=(widened>>5)<rows as u64;
					assert_eq!(accepted,expected_row<rows as u128);
					if accepted {assert!(expected_row<maximum);assert_eq!((widened>>5)as u32 as u128,expected_row);}
					row_checks+=1;
				}
			}
		}
	}
	let old_row=((1u32<<24).wrapping_mul(256))>>5;
	let new_row=((1u64<<24)*256)>>5;
	assert_eq!(old_row,0);assert_eq!(new_row,134217728);
	println!("rows boundary_cases={row_checks} old_alias_row={old_row} wide_row={new_row} rows_1_guard_rejects={}",new_row>=1);
	let mut cursor_checks=0;let mut wrapping_cases=0;
	for cols in [0u32,1,31,32,33,255,256,257,u32::MAX-63,u32::MAX-32,u32::MAX-31,u32::MAX-1,u32::MAX] {
		for lane in 0u64..32 {
			let count=if lane<cols as u64 {((cols as u64-1-lane)/32)+1}else{0};
			let next=lane+count*32;
			assert!(next>=cols as u64);assert!(next<=u32::MAX as u64+31);
			if count>0 {let last=next-32;assert!(last<cols as u64);assert!(last< u32::MAX as u64);}
			if next>u32::MAX as u64 {assert!((next as u32)<cols);wrapping_cases+=1;}
			cursor_checks+=1;
		}
	}
	assert!(wrapping_cases>0);
	println!("columns boundary_cases={cursor_checks} old_wrap_cases={wrapping_cases} widest_next_cursor={}",u32::MAX as u64+31);
	let stride=(maximum+255)/256*66;
	assert!(stride<=maximum);
	let weight_bytes=maximum*stride;assert!(weight_bytes<=u64::MAX as u128);
	let x_bytes=maximum*4;assert!(x_bytes<=u64::MAX as u128);
	assert!((maximum-1)*stride+stride-1<weight_bytes);
	assert!((maximum-1)*4+3<x_bytes);
	println!("offsets max_row_stride={stride} max_weight_extent={weight_bytes} max_x_y_extent={x_bytes} fit_u64=true");
	println!("proof emitted_sequences=5 giant_allocations=0 GPU_launches=0");
	std::fs::write("boundary.ptx",ptx).unwrap();
}
