use std::sync::Mutex;
static WATCH: Mutex<(usize, u64, [u8; 64], bool)> = Mutex::new((0, 0, [0; 64], false));
unsafe extern "C" {
    fn __real_cuda_alloc(output: *mut u64, bytes: usize) -> i32;
    fn __real_cuda_upload(output: u64, input: *const u8, bytes: usize) -> i32;
}
#[unsafe(no_mangle)]
unsafe extern "C" fn __wrap_cuda_upload(output: u64, input: *const u8, bytes: usize) -> i32 {
    let copy = std::env::var_os("COPY_UPLOAD_SOURCE").is_some().then(|| unsafe { std::slice::from_raw_parts(input, bytes).to_vec() });
    let source = copy.as_ref().map_or(input, |v| v.as_ptr());
    let status = unsafe { __real_cuda_upload(output, source, bytes) };
    let mut watch = WATCH.lock().unwrap();
    let index = watch.0;
    if index == 171 {
        watch.1 = output;
        unsafe { std::ptr::copy_nonoverlapping(input, watch.2.as_mut_ptr(), 64); }
        println!("watch_upload={index} gpu={output:x} bytes={bytes}");
    }
    if watch.1 != 0 && !watch.3 {
        let mut actual = [0u8; 64];
        let read = unsafe { cuda_download(actual.as_mut_ptr(), watch.1, 64) };
        let bad = actual.iter().zip(watch.2).filter(|(a,b)| **a != *b).count();
        if read != 0 || bad != 0 {
            println!("first_changed_after_upload={index} dst={output:x} bytes={bytes} status={status} read={read} mismatches={bad}");
            watch.3 = true;
        }
    }
    watch.0 += 1;
    status
}
include!("/home/nate/codex/asm-port/recipe-lead/integration/tests/check_qwen_model.rs");

#[unsafe(no_mangle)]
unsafe extern "C" fn __wrap_cuda_alloc(output: *mut u64, bytes: usize) -> i32 {
    let status = unsafe { __real_cuda_alloc(output, bytes) };
    let mut watch = WATCH.lock().unwrap();
    if watch.1 != 0 && !watch.3 {
        let mut actual = [0u8; 64];
        let read = unsafe { cuda_download(actual.as_mut_ptr(), watch.1, 64) };
        let bad = actual.iter().zip(watch.2).filter(|(a,b)| **a != *b).count();
        if read != 0 || bad != 0 {
            println!("first_changed_after_alloc={} dst={:x} bytes={bytes} status={status} read={read} mismatches={bad}", watch.0, unsafe { *output });
            watch.3 = true;
        }
    }
    status
}
