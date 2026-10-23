use std::ffi::{CStr, c_char, c_void};

unsafe extern "C" {
    fn dlopen(name: *const c_char, flags: i32) -> *mut c_void;
    fn dlsym(handle: *mut c_void, name: *const c_char) -> *mut c_void;
    fn dlclose(handle: *mut c_void) -> i32;
}

pub fn report() {
    unsafe {
        let library = dlopen(c"libcuda.so.1".as_ptr(), 2);
        assert!(!library.is_null());
        let uuid_symbol = dlsym(library, c"cuDeviceGetUuid".as_ptr());
        let name_symbol = dlsym(library, c"cuDeviceGetName".as_ptr());
        let driver_symbol = dlsym(library, c"cuDriverGetVersion".as_ptr());
        assert!(!uuid_symbol.is_null() && !name_symbol.is_null() && !driver_symbol.is_null());
        let uuid_fn: unsafe extern "C" fn(*mut u8, i32) -> i32 = std::mem::transmute(uuid_symbol);
        let name_fn: unsafe extern "C" fn(*mut c_char, i32, i32) -> i32 =
            std::mem::transmute(name_symbol);
        let driver_fn: unsafe extern "C" fn(*mut i32) -> i32 = std::mem::transmute(driver_symbol);
        let mut uuid = [0u8; 16];
        let mut name = [0i8; 128];
        let mut driver = 0;
        assert_eq!(uuid_fn(uuid.as_mut_ptr(), 0), 0);
        assert_eq!(name_fn(name.as_mut_ptr(), 128, 0), 0);
        assert_eq!(driver_fn(&mut driver), 0);
        let uuid = uuid.iter().map(|b| format!("{b:02x}")).collect::<String>();
        println!(
            "visible_ordinal=0 device_name={} uuid={uuid} driver_api={driver}",
            CStr::from_ptr(name.as_ptr()).to_string_lossy()
        );
        if let Ok(expected) = std::env::var("EXPECTED_GPU_UUID") {
            assert_eq!(uuid, expected.trim_start_matches("GPU-").replace('-', ""));
        }
        assert_eq!(dlclose(library), 0);
    }
}
