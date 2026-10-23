use std::ffi::{c_char, c_void};
#[repr(C)] #[derive(Default)] struct Device { context: usize, ordinal: i32, sm: u32 }
unsafe extern "C" {
	fn ptx_emit_matvec_q6_k(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn cuda_open(device: *mut Device, ordinal: i32) -> i32;
	fn cuda_compile(program: *mut [usize; 2], ptx: *const u8, name: *const u8) -> i32;
	fn cuda_unload(module: usize) -> i32;
	fn cuda_close(context: usize) -> i32;
	fn dlopen(name: *const c_char, flags: i32) -> *mut c_void;
	fn dlsym(lib: *mut c_void, name: *const c_char) -> *mut c_void;
	fn dlclose(lib: *mut c_void) -> i32;
}
fn check(code: i32) { assert_eq!(code, 0); }
fn main() { unsafe {
	let mut device = Device::default(); check(cuda_open(&mut device, 0));
	let lib = dlopen(c"libcuda.so.1".as_ptr(), 2); assert!(!lib.is_null());
	let lookup = |name: &std::ffi::CStr| { let pointer = dlsym(lib, name.as_ptr()); assert!(!pointer.is_null()); pointer };
	let uuid: extern "C" fn(*mut u8, i32) -> i32 = std::mem::transmute(lookup(c"cuDeviceGetUuid_v2"));
	let get_device: extern "C" fn(*mut i32, i32, i32) -> i32 = std::mem::transmute(lookup(c"cuDeviceGetAttribute"));
	let get_function: extern "C" fn(*mut i32, i32, usize) -> i32 = std::mem::transmute(lookup(c"cuFuncGetAttribute"));
	let occupancy: extern "C" fn(*mut i32, usize, i32, usize) -> i32 = std::mem::transmute(lookup(c"cuOccupancyMaxActiveBlocksPerMultiprocessor"));
	let mut id = [0u8; 16]; check(uuid(id.as_mut_ptr(), device.ordinal));
	let hex: String = id.iter().map(|value| format!("{value:02x}")).collect();
	assert_eq!(hex, "906e6ede6cded0dd5110d1bb8bf2458d");
	let mut ptx = vec![0u8; 131072]; let name = b"q6_properties\0";
	let length = ptx_emit_matvec_q6_k(ptx.as_mut_ptr(), device.sm, name.as_ptr());
	std::fs::write("attributes.ptx", &ptx[..length]).unwrap();
	let mut program = [0usize; 2]; check(cuda_compile(&mut program, ptx.as_ptr(), name.as_ptr()));
	let mut sms = 0; check(get_device(&mut sms, 16, device.ordinal));
	let mut fields = [0i32; 8];
	for (attribute, field) in fields.iter_mut().enumerate() { check(get_function(field, attribute as i32, program[1])); }
	let mut active = 0; check(occupancy(&mut active, program[1], 256, 0));
	println!("uuid=GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d sm_count={sms} max_threads={} shared_bytes={} const_bytes={} local_bytes={} registers_per_thread={} ptx_version={} binary_version={} cache_mode_ca={} occupancy_blocks_per_sm_256={active} GPU_launches=0", fields[0], fields[1], fields[2], fields[3], fields[4], fields[5], fields[6], fields[7]);
	check(cuda_unload(program[0])); check(cuda_close(device.context)); check(dlclose(lib));
} }
