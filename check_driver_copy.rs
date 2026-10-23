use std::collections::HashMap;
use std::ffi::{c_char, c_void, CString};
unsafe extern "C" {
    fn dlopen(name: *const c_char, flags: i32) -> *mut c_void;
    fn dlsym(handle: *mut c_void, name: *const c_char) -> *mut c_void;
}
unsafe fn sym<T: Copy>(h: *mut c_void, name: &str) -> T {
    let name = CString::new(name).unwrap();
    let p = unsafe { dlsym(h, name.as_ptr()) };
    assert!(!p.is_null());
    unsafe { std::mem::transmute_copy(&p) }
}
fn main() { unsafe { run() } }
unsafe fn run() { unsafe {
    let args: Vec<_> = std::env::args().collect();
    let text = std::fs::read_to_string(&args[1]).unwrap();
    let mut sizes = HashMap::new();
    for line in text.lines() {
        let f: Vec<_> = line.split_whitespace().collect();
        let kind: usize = f[2].parse().unwrap();
        let n: usize = f[3].trim_matches(['[', ']']).split(',').map(|v| v.parse::<usize>().unwrap()).product();
        let bytes = match kind { 0 => n*4, 12 => n/256*144, 14 => n/256*210, _ => panic!("type {kind}") };
        sizes.insert(f[1].to_string(), bytes);
    }
    let mut names = vec!["output_norm.weight".to_string(), "output.weight".to_string()];
    for layer in 0..28 {
        for suffix in ["attn_norm.weight","attn_q.weight","attn_q.bias","attn_k.weight","attn_k.bias","attn_v.weight","attn_v.bias","attn_output.weight","ffn_norm.weight","ffn_gate.weight","ffn_up.weight","ffn_down.weight"] {
            names.push(format!("blk.{layer}.{suffix}"));
        }
    }
    if args.iter().any(|a| a == "--reverse") { names.reverse(); }
    let h = dlopen(c"libcuda.so.1".as_ptr(), 2); assert!(!h.is_null());
    let init: unsafe extern "C" fn(u32)->i32 = sym(h,"cuInit");
    let create: unsafe extern "C" fn(*mut usize,u32,i32)->i32 = sym(h,"cuCtxCreate_v2");
    let alloc: unsafe extern "C" fn(*mut u64,usize)->i32 = sym(h,"cuMemAlloc_v2");
    let upload: unsafe extern "C" fn(u64,*const u8,usize)->i32 = sym(h,"cuMemcpyHtoD_v2");
    let download: unsafe extern "C" fn(*mut u8,u64,usize)->i32 = sym(h,"cuMemcpyDtoH_v2");
    let free: unsafe extern "C" fn(u64)->i32 = sym(h,"cuMemFree_v2");
    let sync: unsafe extern "C" fn()->i32 = sym(h,"cuCtxSynchronize");
    let destroy: unsafe extern "C" fn(usize)->i32 = sym(h,"cuCtxDestroy_v2");
    assert_eq!(init(0),0);
    let uuid_fn: unsafe extern "C" fn(*mut u8,i32)->i32 = sym(h,"cuDeviceGetUuid");
    let name_fn: unsafe extern "C" fn(*mut c_char,i32,i32)->i32 = sym(h,"cuDeviceGetName");
    let driver_fn: unsafe extern "C" fn(*mut i32)->i32 = sym(h,"cuDriverGetVersion");
    let mut uuid=[0u8;16]; let mut name=[0i8;128]; let mut driver=0;
    assert_eq!(uuid_fn(uuid.as_mut_ptr(),0),0); assert_eq!(name_fn(name.as_mut_ptr(),128,0),0); assert_eq!(driver_fn(&mut driver),0);
    println!("visible_ordinal=0 device_name={} uuid={} driver_api={driver} reverse={}",std::ffi::CStr::from_ptr(name.as_ptr()).to_string_lossy(),uuid.iter().map(|v|format!("{v:02x}")).collect::<String>(),args.iter().any(|a| a=="--reverse"));
    let mut ctx=0; assert_eq!(create(&mut ctx,0,0),0);
    let mut allocations = Vec::new();
    for (index,name) in names.iter().enumerate() {
        let bytes=sizes[name]; let mut gpu=0; assert_eq!(alloc(&mut gpu,bytes),0);
        let data: Vec<u8>=(0..bytes).map(|i| ((i.wrapping_mul(73) ^ (i>>8) ^ (index*31)) & 255) as u8).collect();
        let before = checksum(&data);
        assert_eq!(upload(gpu,data.as_ptr(),bytes),0);
        assert_eq!(sync(),0);
        let after = checksum(&data); assert_eq!(before,after);
        println!("upload={index} bytes={bytes} gpu={gpu:x} source_before={before:016x} source_after={after:016x} sync=0");
        allocations.push((gpu, bytes, data[..64].to_vec(),data[bytes-64..].to_vec()));
    }
    let mut mismatches=0;
    for (index,(gpu,bytes,head,tail)) in allocations.iter().enumerate() {
        for (offset,expected) in [(0,head), (bytes-64,tail)] {
            let mut actual=[0u8;64]; assert_eq!(download(actual.as_mut_ptr(),gpu+offset as u64,64),0);
            let bad=actual.iter().zip(expected).filter(|(a,b)| a!=b).count();
            if bad>0 { println!("index={index} name={} offset={offset} gpu={gpu:x} bad_bytes={bad}",names[index]); }
            mismatches+=bad;
        }
    }
    for (gpu,_,_,_) in &allocations { assert_eq!(free(*gpu),0); }
    assert_eq!(destroy(ctx),0);
    println!("direct_driver=1 assembly_calls=0 kernel_launches=0 allocations={} checked_bytes={} mismatched_bytes={mismatches} cleanup=0",allocations.len(),allocations.len()*128);
    assert_eq!(mismatches,0);
} }

fn checksum(bytes: &[u8]) -> u64 {
    bytes.chunks_exact(8).fold(0xcbf29ce484222325u64, |h,c| (h ^ u64::from_le_bytes(c.try_into().unwrap())).wrapping_mul(0x100000001b3))
}
