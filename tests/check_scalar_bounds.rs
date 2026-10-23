type Emitter = unsafe extern "C" fn(*mut u8, u32, *const u8) -> usize;
unsafe extern "C" {
    fn ptx_emit_matvec_q8_0(out: *mut u8, sm: u32, name: *const u8) -> usize;
    fn ptx_emit_matvec_q4_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
}
fn main() {
    for (name, emit, bank, row, temp, bound, block, bytes) in [
        ("q8", ptx_emit_matvec_q8_0 as Emitter, "rd", 14, 15, 16, 32u64, 34u64),
        ("q4", ptx_emit_matvec_q4_k as Emitter, "a", 12, 15, 14, 256, 144),
    ] {
        let mut text = vec![0u8; 65536];
        let len = unsafe { emit(text.as_mut_ptr(), 52, c"bounds".as_ptr().cast()) };
        let ptx = std::str::from_utf8(&text[..len]).unwrap();
        assert!(ptx.contains(&format!("mul.wide.u32 %{bank}{row}, %r3, %r4;\ncvt.u64.u32 %{bank}{temp}, %r5;\nadd.u64 %{bank}{row}, %{bank}{row}, %{bank}{temp};\ncvt.u64.u32 %{bank}{bound}, %r1;")));
        assert!(ptx.contains(&format!("setp.ge.u64 %p1, %{bank}{row}, %{bank}{bound};\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %{bank}{row};")));
        assert!(!ptx.contains("shfl.sync"));
        assert_eq!(ptx.matches("fma.rn.f32").count(), 32);
        if name == "q8" {
            assert!(ptx.contains("mul.hi.u64 %rd17, %rd16, %rd15;\nsetp.ne.u64 %p1, %rd17, 0;\n@%p1 bra DONE;"));
            assert!(ptx.contains("add.u64 %rd18, %rd18, 1;"));
        } else {
            assert!(ptx.contains("setp.ge.u32 %p2, %r9, %r8;\n@%p2 bra STORE;"));
            assert_eq!(ptx.matches("fma.rn.f32").count(), 32);
            assert!(ptx.contains("setp.lt.u32 %p2, %r11, 8;"));
        }
        let mut row_cases = 0;
        for threads in [32u64, 256, 1024] {
            for group in [0u64,1,(1<<24)-1,1<<24,(1<<24)+1,u32::MAX as u64] {
                for thread in [0,threads/2,threads-1] {
                    let global = group * threads + thread;
                    let exact = group as u128 * threads as u128 + thread as u128;
                    assert_eq!(global as u128, exact);
                    for rows in [0u64,1,7,32,33,1024,u32::MAX as u64] {
                        assert_eq!(global < rows, exact < rows as u128);
                        if global < rows { assert_eq!(global as u32 as u64, global); }
                        row_cases += 1;
                    }
                }
            }
        }
        let mut extent_cases = 0;
        let mut rejected = 0;
        for rows in [0u64,1,7,1<<30,1<<31,u32::MAX as u64] {
            for cols in [0u64,block,block*31,block*32,block*33,(u32::MAX as u64/block)*block] {
                let blocks = cols/block;
                let stride = blocks*bytes;
                let exact = rows as u128 * stride as u128;
                let fits = exact <= u64::MAX as u128;
                assert_eq!(rows.checked_mul(stride).is_some(), fits);
                rejected += usize::from(!fits);
                if blocks != 0 {
                    let last_column = (blocks-1)*block+(block-1);
                    assert_eq!(last_column, cols-1);
                    assert!(last_column <= u32::MAX as u64);
                    assert!((blocks-1)*bytes+(bytes-1) < stride);
                    assert!(blocks+1 <= u32::MAX as u64);
                }
                extent_cases += 1;
            }
        }
        if name == "q8" { assert!(rejected > 0); } else { assert_eq!(rejected, 0); }
        println!("format={name} row_cases={row_cases} extent_cases={extent_cases} rejected={rejected} rows_per_thread=1 giant_allocations=0 gpu_launches=0");
    }
}
