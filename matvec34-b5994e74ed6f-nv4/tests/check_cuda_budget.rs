use std::sync::atomic::{AtomicBool, AtomicI32, AtomicU64, AtomicUsize, Ordering::SeqCst};

unsafe extern "C" {
    static mut cu: [usize; 17];
    fn cuda_alloc(output: *mut u64, bytes: usize) -> i32;
}
const LIMIT: u64 = 6_186_598_400;
const TOTAL: u64 = 8 * 1024 * 1024 * 1024;
static USED: AtomicU64 = AtomicU64::new(0);
static LIMITED: AtomicBool = AtomicBool::new(true);
static ORDINAL: AtomicI32 = AtomicI32::new(0);
static CALLS: AtomicUsize = AtomicUsize::new(0);
static CONTEXT_STATUS: AtomicI32 = AtomicI32::new(0);

unsafe extern "C" fn context(device: *mut i32) -> i32 {
    unsafe { *device = ORDINAL.load(SeqCst); }
    CONTEXT_STATUS.load(SeqCst)
}
unsafe extern "C" fn uuid(output: *mut u8, device: i32) -> i32 {
    assert_eq!(device, ORDINAL.load(SeqCst));
    let bytes = if LIMITED.load(SeqCst) {
        [0xc7,0x67,0xd2,0x50,0x44,0x54,0xd1,0x81,0xd6,0x48,0x87,0x06,0xb5,0xf2,0xfb,0x64]
    } else { [0; 16] };
    unsafe { std::ptr::copy_nonoverlapping(bytes.as_ptr(), output, 16); }
    0
}
unsafe extern "C" fn memory(free: *mut u64, total: *mut u64) -> i32 {
    unsafe { *free = TOTAL - USED.load(SeqCst); *total = TOTAL; }
    0
}
unsafe extern "C" fn allocate(output: *mut u64, _: usize) -> i32 {
    CALLS.fetch_add(1, SeqCst);
    unsafe { *output = 0x12340000; }
    0
}

fn main() {
    unsafe {
        cu[6] = allocate as *const () as usize;
        cu[14] = context as *const () as usize;
        cu[15] = uuid as *const () as usize;
        cu[16] = memory as *const () as usize;
        let mut cases = 0;
        for ordinal in [0, 4, 7] {
            ORDINAL.store(ordinal, SeqCst);
            for (used, request, expected) in [
                (LIMIT - 64, 64usize, 0), (LIMIT - 64, 65, 2),
                (LIMIT, 1, 2), (LIMIT + 1, 1, 2),
                (0, LIMIT as usize, 0), (0, usize::MAX, 2),
            ] {
                USED.store(used, SeqCst);
                let before = CALLS.load(SeqCst);
                let mut pointer = 1;
                assert_eq!(cuda_alloc(&mut pointer, request), expected);
                assert_eq!(CALLS.load(SeqCst) - before, usize::from(expected == 0));
                assert_eq!(pointer, if expected == 0 { 0x12340000 } else { 0 });
                cases += 1;
            }
        }
        LIMITED.store(false, SeqCst);
        let mut pointer = 0;
        assert_eq!(cuda_alloc(&mut pointer, 64), 0);
        assert_eq!(pointer, 0x12340000);
        CONTEXT_STATUS.store(201, SeqCst);
        let before = CALLS.load(SeqCst);
        assert_eq!(cuda_alloc(&mut pointer, 64), 201);
        assert_eq!(pointer, 0);
        assert_eq!(CALLS.load(SeqCst), before);
        println!("budget_cases={cases} remapped_ordinals=3 unlisted_uuid_delegated=1 context_error_propagated=1 rejected_driver_allocations=0 gpu_calls=0");
    }
}
