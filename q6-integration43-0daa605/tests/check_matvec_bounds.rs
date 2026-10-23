unsafe extern "C" {
    fn ptx_emit_matvec_f32(out: *mut u8, sm: u32, name: *const u8) -> usize;
}
fn main() {
    let mut out = vec![0u8; 65536];
    let n = unsafe { ptx_emit_matvec_f32(out.as_mut_ptr(), 52, c"bounds".as_ptr().cast()) };
    let ptx = std::str::from_utf8(&out[..n]).unwrap();
    assert!(ptx.contains("mul.wide.u32 %rd14, %r3, %r4;\ncvt.u64.u32 %rd15, %r5;\nadd.u64 %rd14, %rd14, %rd15;\nshr.u64 %rd14, %rd14, 5;\ncvt.u64.u32 %rd16, %r1;"));
    assert!(ptx.contains("setp.ge.u64 %p1, %rd14, %rd16;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %rd14;"));
    assert!(ptx.contains("setp.ge.u64 %p2, %rd17, %rd16;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r9, %rd17;"));
    assert!(ptx.contains("mul.wide.u32 %rd17, %r8, 32;"));
    assert!(ptx.contains("add.u64 %rd17, %rd17, 1;"));
    assert!(ptx.contains("add.u64 %rd18, %rd18, 1024;"));
    assert!(ptx.contains("mul.wide.u32 %rd14, %r1, %r2;\nshr.u64 %rd15, %rd14, 62;\nsetp.ne.u64 %p1, %rd15, 0;\n@%p1 bra DONE;"));
    std::fs::write("bounds-f32.ptx", ptx).unwrap();
    let mut row_cases = 0;
    for threads in [32u64, 256, 1024] {
        for group in [0u64, 1, (1<<24)-1, 1<<24, (1<<24)+1, u32::MAX as u64] {
            for lane in [0, threads/2, threads-1] {
                let row = (group*threads+lane)>>5;
                let exact = group as u128*(threads as u128/32)+lane as u128/32;
                assert_eq!(row as u128, exact);
                for rows in [0u64,1,7,134217727,134217728,134217729,u32::MAX as u64] {
                    assert_eq!(row<rows, exact<rows as u128);
                    if row<rows { assert_eq!(row as u32 as u64, row); }
                    row_cases += 1;
                }
            }
        }
    }
    let mut extent_cases = 0;
    let mut rejected = 0;
    for rows in [0u32,1,1<<30,1<<31,u32::MAX-1,u32::MAX] {
        for cols in [0u32,1,32,1<<30,1<<31,u32::MAX-31,u32::MAX] {
            let elements = rows as u64*cols as u64;
            let fits = (elements>>62)==0;
            assert_eq!(fits, rows as u128*cols as u128*4<=u64::MAX as u128);
            rejected += usize::from(!fits);
            extent_cases += 1;
        }
    }
    assert!(rejected>0);
    let mut run_cases = 0;
    for cols in [0u64,1,31,32,33,255,256,257,1023,1024,1025,u32::MAX as u64] {
        let tiles = cols.div_ceil(1024);
        for tile in [0,tiles.saturating_sub(1),tiles] {
            let base = tile*1024;
            let mut covered = 0;
            let mut previous = base;
            for lane in 0..32 {
                let begin = base+lane*32;
                let end = (begin+32).min(cols).max(begin);
                assert_eq!(begin, previous);
                assert!(end<=u32::MAX as u64+1024);
                covered += end-begin;
                previous = begin+32;
                run_cases += 1;
            }
            assert_eq!(covered, cols.saturating_sub(base).min(1024));
        }
    }
    println!("format=f32 row_cases={row_cases} extent_cases={extent_cases} rejected={rejected} run_cases={run_cases} giant_allocations=0 gpu_launches=0");
}
