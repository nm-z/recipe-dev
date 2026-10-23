mod cuda_identity;
use std::ffi::c_void;
#[repr(C)]
#[derive(Default)]
struct Device { context: usize, ordinal: i32, sm: u32 }
unsafe extern "C" {
    fn cuda_open(device: *mut Device, ordinal: i32) -> i32;
    fn cuda_compile(program: *mut [usize; 2], ptx: *const u8, name: *const u8) -> i32;
    fn cuda_alloc(out: *mut u64, size: usize) -> i32;
    fn cuda_upload(dst: u64, src: *const c_void, size: usize) -> i32;
    fn cuda_download(dst: *mut c_void, src: u64, size: usize) -> i32;
    fn cuda_launch(kernel: usize, blocks: u32, threads: u32, args: *mut *mut c_void) -> i32;
    fn cuda_sync() -> i32;
    fn cuda_free(ptr: u64) -> i32;
    fn cuda_unload(module: usize) -> i32;
    fn cuda_close(ctx: usize) -> i32;
    fn ptx_emit_matvec_f32(out: *mut u8, sm: u32, name: *const u8) -> usize;
}
fn ck(code: i32) { assert_eq!(code, 0, "CUDA status"); }
fn main() { unsafe { run() } }
unsafe fn run() { unsafe {
    let negative = match std::env::args().nth(1).as_deref() {
        None => false,
        Some("--old-reduction") => true,
        _ => panic!("Expected --old-reduction or no arguments"),
    };
    let weights = include_bytes!("fixtures/f32-order/weights.bin");
    let input = include_bytes!("fixtures/f32-order/input.bin");
    let expected = include_bytes!("fixtures/f32-order/recipe-output.bin");
    let (rows, cols) = (7u32, 256u32);
    assert_eq!(weights.len(), (rows * cols * 4) as usize);
    assert_eq!(input.len(), (cols * 4) as usize);
    assert_eq!(expected.len(), (rows * 4) as usize);
    let mut dev = Device::default();
    ck(cuda_open(&mut dev, 0));
    cuda_identity::report();
    let name = c"differential_matvec";
    let mut ptx = vec![0u8; 65536];
    let len = if negative {
        let old = include_bytes!("fixtures/f32-order/old-reduction.ptx");
        ptx[..old.len()].copy_from_slice(old);
        old.len()
    } else { ptx_emit_matvec_f32(ptx.as_mut_ptr(), dev.sm, name.as_ptr().cast()) };
    assert!(len < ptx.len());
    let mut program = [0usize; 2];
    ck(cuda_compile(&mut program, ptx.as_ptr(), name.as_ptr().cast()));
    let (mismatches, guards) = execute(program[1], weights, input, expected, rows, cols);
    println!("old_reduction={negative} rows={rows} cols={cols} bit_mismatches={mismatches} guard_mismatches={guards}");
    let mut failures = mismatches + guards;
    if !negative {
        for (rows, cols) in [(0,1),(1,0),(1,1),(3,31),(7,33),(9,1023),(9,1024),(9,1025),(9,2049)] {
            let w: Vec<f32> = (0..rows*cols).map(|i| ((i%17) as i32-8) as f32/32.0).collect();
            let x: Vec<f32> = (0..cols).map(|i| ((i%13) as i32-6) as f32/16.0).collect();
            let expected: Vec<u8> = (0..rows as usize).flat_map(|r| {
                let total: f64 = (0..cols as usize).map(|k| w[r*cols as usize+k] as f64*x[k] as f64).fold(0.0, |sum, term| sum + term);
                (total as f32).to_le_bytes()
            }).collect();
            let weights: Vec<u8> = w.iter().flat_map(|v| v.to_le_bytes()).collect();
            let input: Vec<u8> = x.iter().flat_map(|v| v.to_le_bytes()).collect();
            let (mismatches, guards) = execute(program[1], &weights, &input, &expected, rows, cols);
            println!("boundary_rows={rows} cols={cols} bit_mismatches={mismatches} guard_mismatches={guards}");
            failures += mismatches + guards;
        }
    }
    ck(cuda_unload(program[0])); ck(cuda_close(dev.context));
    std::process::exit(if failures == 0 { 0 } else { 1 });
} }

unsafe fn execute(kernel: usize, weights: &[u8], input: &[u8], expected: &[u8], mut rows: u32, mut cols: u32) -> (usize, usize) { unsafe {
    let mut y = vec![0x7fc00001u32; rows as usize + 64];
    let (mut dw, mut dx, mut dy) = (0u64, 0u64, 0u64);
    ck(cuda_alloc(&mut dw, weights.len().max(4)));
    ck(cuda_alloc(&mut dx, input.len().max(4)));
    ck(cuda_alloc(&mut dy, y.len() * 4));
    if !weights.is_empty() { ck(cuda_upload(dw, weights.as_ptr().cast(), weights.len())); }
    if !input.is_empty() { ck(cuda_upload(dx, input.as_ptr().cast(), input.len())); }
    ck(cuda_upload(dy, y.as_ptr().cast(), y.len() * 4));
    let mut params = [(&mut dw as *mut u64).cast(), (&mut dx as *mut u64).cast(),
        (&mut dy as *mut u64).cast(), (&mut rows as *mut u32).cast(), (&mut cols as *mut u32).cast()];
    ck(cuda_launch(kernel, rows.div_ceil(8).max(1), 256, params.as_mut_ptr()));
    ck(cuda_sync());
    ck(cuda_download(y.as_mut_ptr().cast(), dy, y.len() * 4));
    let mut mismatches = 0;
    for (row, bytes) in expected.chunks_exact(4).enumerate() {
        let expected = u32::from_le_bytes(bytes.try_into().unwrap());
        if y[row] != expected {
            mismatches += 1;
            println!("row={row} expected_bits={expected:08x} actual_bits={:08x}", y[row]);
        }
    }
    let guards = y[rows as usize..].iter().filter(|v| **v != 0x7fc00001).count();
    ck(cuda_free(dw)); ck(cuda_free(dx)); ck(cuda_free(dy));
    (mismatches, guards)
} }
