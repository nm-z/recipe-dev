type Emitter = unsafe extern "C" fn(*mut u8,u32,*const u8)->usize;
unsafe extern "C" {
    fn ptx_emit_matvec_f32(out:*mut u8,sm:u32,name:*const u8)->usize;
    fn ptx_emit_matvec_q8_0(out:*mut u8,sm:u32,name:*const u8)->usize;
    fn ptx_emit_matvec_q4_k(out:*mut u8,sm:u32,name:*const u8)->usize;
}
fn main() {
    for (name,emit,bank,row,temp,bound,cursor,col) in [
        ("f32",ptx_emit_matvec_f32 as Emitter,"rd",14,15,16,17,9),
        ("q8",ptx_emit_matvec_q8_0 as Emitter,"rd",14,15,16,17,9),
        ("q4",ptx_emit_matvec_q4_k as Emitter,"a",12,15,14,13,10),
    ] {
        let mut out=vec![0u8;65536];
        let n=unsafe {emit(out.as_mut_ptr(),52,c"bounds".as_ptr().cast())};
        let ptx=std::str::from_utf8(&out[..n]).unwrap();
        let sequence=format!("mul.wide.u32 %{bank}{row}, %r3, %r4;\ncvt.u64.u32 %{bank}{temp}, %r5;\nadd.u64 %{bank}{row}, %{bank}{row}, %{bank}{temp};\nshr.u64 %{bank}{row}, %{bank}{row}, 5;\ncvt.u64.u32 %{bank}{bound}, %r1;");
        assert!(ptx.contains(&sequence));
        assert!(ptx.contains(&format!("setp.ge.u64 %p1, %{bank}{row}, %{bank}{bound};\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %{bank}{row};")));
        if name != "q8" {
            assert!(ptx.contains(&format!("setp.ge.u64 %p2, %{bank}{cursor}, %{bank}{bound};\n@%p2 bra REDUCE;\ncvt.u32.u64 %r{col}, %{bank}{cursor};")));
            let step=1;
            assert!(ptx.contains(&format!("add.u64 %{bank}{cursor}, %{bank}{cursor}, {step};")));
        } else {
            assert!(ptx.contains("mul.wide.u32 %rd15, %r10, 34;\ncvt.u64.u32 %rd16, %r1;\nmul.hi.u64 %rd17, %rd16, %rd15;\nsetp.ne.u64 %p1, %rd17, 0;\n@%p1 bra DONE;\nmul.lo.u64 %rd7, %rd14, %rd15;"));
            assert!(ptx.contains("setp.ge.u64 %p2, %rd17, %rd16;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r9, %rd17;"));
            assert!(ptx.contains("add.u64 %rd18, %rd18, 32;"));
        }
        if name == "q4" {
            assert!(ptx.contains("mul.wide.u32 %a13, %r8, 256;"));
            assert!(ptx.contains("add.u64 %a17, %a17, 8192;"));
        }
        if name == "f32" {
            assert!(ptx.contains("mul.wide.u32 %rd17, %r8, 32;"));
            assert!(ptx.contains("add.u64 %rd18, %rd18, 1024;"));
            assert!(ptx.contains("mul.wide.u32 %rd14, %r1, %r2;\nshr.u64 %rd15, %rd14, 62;\nsetp.ne.u64 %p1, %rd15, 0;\n@%p1 bra DONE;"));
        }
        std::fs::write(format!("bounds-{name}.ptx"),ptx).unwrap();
    }
    let mut rows_checked=0;
    for threads in [32u32,256,1024] {
        for block in [0u32,1,(1<<24)-1,1<<24,(1<<24)+1,u32::MAX] {
            for lane in [0,threads/2,threads-1] {
                let row=(block as u64*threads as u64+lane as u64)>>5;
                let exact=block as u128*(threads as u128/32)+lane as u128/32;
                assert_eq!(row as u128,exact);
                for rows in [0u32,1,7,134217727,134217728,134217729,u32::MAX] {
                    assert_eq!(row<rows as u64,exact<rows as u128);
                    if row<rows as u64 {assert_eq!(row as u32 as u64,row);}
                    rows_checked+=1;
                }
            }
        }
    }
    assert_eq!(((1u32<<24).wrapping_mul(256))>>5,0);
    assert_eq!(((1u64<<24)*256)>>5,134217728);
    let mut cursor_cases=0;
    let mut old_wraps=0;
    for cols in [0u32,1,31,32,33,255,256,257,u32::MAX-32,u32::MAX-31,u32::MAX] {
        for lane in 0u64..32 {
            let count=if lane<cols as u64 {1+(cols as u64-1-lane)/32}else{0};
            let next=lane+count*32;
            assert!(next>=cols as u64 && next<=u32::MAX as u64+31);
            if count>0 {assert!(next-32<cols as u64);}
            old_wraps+=usize::from(next>u32::MAX as u64);
            cursor_cases+=1;
        }
    }
    let blocks=(u32::MAX/32) as u64;
    assert_eq!(blocks*34,4_563_402_718);
    assert_eq!((blocks-1)*32+31,4_294_967_263);
    let mut extent_cases=0;
    let mut rejected=0;
    for rows in [0u32,1,1<<30,1<<31,u32::MAX-1,u32::MAX] {
        for cols in [0u32,1,32,1<<30,1<<31,u32::MAX-31,u32::MAX] {
            let elements=rows as u64*cols as u64;
            let dense_ok=(elements>>62)==0;
            assert_eq!(dense_ok,rows as u128*cols as u128*4<=u64::MAX as u128);
            let stride=(cols as u64/32)*34;
            let quant_extent=rows as u128*stride as u128;
            let high=quant_extent>>64;
            assert_eq!(high==0,quant_extent<=u64::MAX as u128);
            rejected+=usize::from(!dense_ok)+usize::from(high!=0);
            extent_cases+=2;
        }
    }
    assert!(rejected>0);
    for (format, run_length) in [("f32",32u64),("q4",256)] {
    let tile_length = run_length * 32;
    let mut run_cases = 0;
    for cols in [0u64, 1, 31, 32, 33, 255, 256, 257, 1023, 1024, 1025, u32::MAX as u64] {
        let tiles = cols.div_ceil(tile_length);
        for tile in [0, tiles.saturating_sub(1), tiles] {
            let base = tile * tile_length;
            let mut covered = 0;
            let mut previous = base;
            for lane in 0..32 {
                let begin = base + lane * run_length;
                let end = (begin + run_length).min(cols).max(begin);
                assert_eq!(begin, previous);
                assert!(end <= u32::MAX as u64 + tile_length);
                covered += end - begin;
                previous = begin + run_length;
                run_cases += 1;
            }
            assert_eq!(covered, cols.saturating_sub(base).min(tile_length));
        }
    }
    println!("format={format} run_cases={run_cases} run_elements={run_length} tile_elements={tile_length}");
    }
    println!("extent_cases={extent_cases} rejected_unrepresentable_extents={rejected}");
    println!("emitters=3 row_cases={rows_checked} cursor_cases={cursor_cases} old_cursor_wraps={old_wraps} q8_max_row_stride={} giant_allocations=0 gpu_launches=0",blocks*34);
}
