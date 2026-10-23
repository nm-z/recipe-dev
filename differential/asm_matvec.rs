use std::ffi::{c_void,c_char};
#[repr(C)]#[derive(Default)]struct Device{context:usize,ordinal:i32,sm:u32}
unsafe extern "C" {
	fn cuda_open(device:*mut Device,ordinal:i32)->i32;fn cuda_compile(program:*mut[usize;2],ptx:*const u8,name:*const u8)->i32;
	fn cuda_alloc(out:*mut u64,size:usize)->i32;fn cuda_upload(dst:u64,src:*const c_void,size:usize)->i32;fn cuda_download(dst:*mut c_void,src:u64,size:usize)->i32;
	fn cuda_launch(kernel:usize,blocks:u32,threads:u32,args:*mut*mut c_void)->i32;fn cuda_sync()->i32;fn cuda_free(ptr:u64)->i32;fn cuda_unload(module:usize)->i32;fn cuda_close(ctx:usize)->i32;
	fn ptx_emit_matvec_q5_k(out:*mut u8,sm:u32,name:*const u8)->usize;fn ptx_emit_matvec_q3_k(out:*mut u8,sm:u32,name:*const u8)->usize;
	fn ptx_emit_matvec_f16(out:*mut u8,sm:u32,name:*const u8)->usize;fn ptx_emit_matvec_bf16(out:*mut u8,sm:u32,name:*const u8)->usize;
	fn dlopen(name:*const c_char,flags:i32)->*mut c_void;fn dlsym(lib:*mut c_void,name:*const c_char)->*mut c_void;fn dlclose(lib:*mut c_void)->i32;
}
fn ck(code:i32){assert_eq!(code,0,"CUDA status");}
unsafe fn uuid(device:i32)->String{unsafe{let lib=dlopen(c"libcuda.so.1".as_ptr(),2);assert!(!lib.is_null());let f=dlsym(lib,c"cuDeviceGetUuid_v2".as_ptr());assert!(!f.is_null());let call:extern "C" fn(*mut u8,i32)->i32=std::mem::transmute(f);let mut bytes=[0u8;16];ck(call(bytes.as_mut_ptr(),device));ck(dlclose(lib));let s:String=bytes.iter().map(|b|format!("{b:02x}")).collect();format!("GPU-{}-{}-{}-{}-{}",&s[..8],&s[8..12],&s[12..16],&s[16..20],&s[20..])}}
fn main(){unsafe{run()}}
unsafe fn run(){unsafe{
	let args:Vec<_>=std::env::args().collect();assert_eq!(args.len(),3);let kind=&args[1];let root=&args[2];
	let shape=std::fs::read_to_string(format!("{root}/shape.txt")).unwrap();let shape:Vec<u32>=shape.split_whitespace().map(|s|s.parse().unwrap()).collect();let(mut rows,mut cols)=(shape[0],shape[1]);
	let weights=std::fs::read(format!("{root}/weights.bin")).unwrap();let x=std::fs::read(format!("{root}/input.bin")).unwrap();assert_eq!(x.len(),cols as usize*4);
	let mut dev=Device::default();ck(cuda_open(&mut dev,0));let id=uuid(dev.ordinal);assert_eq!(id,"GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d");println!("device=nv4 ordinal={} sm={} uuid={id}",dev.ordinal,dev.sm);
	let mut ptx=vec![0u8;131072];let name=b"differential_matvec\0";
	let emit:unsafe extern "C" fn(*mut u8,u32,*const u8)->usize=match kind.as_str(){"q5"=>ptx_emit_matvec_q5_k,"q3"=>ptx_emit_matvec_q3_k,"f16"=>ptx_emit_matvec_f16,"bf16"=>ptx_emit_matvec_bf16,_=>panic!("unknown format")};
	let len=emit(ptx.as_mut_ptr(),dev.sm,name.as_ptr());assert!(len<ptx.len());std::fs::write(format!("{root}/assembly.ptx"),&ptx[..len]).unwrap();let mut program=[0usize;2];ck(cuda_compile(&mut program,ptx.as_ptr(),name.as_ptr()));
	let mut y=vec![f32::from_bits(0x7fc00001);rows as usize+64];let(mut dw,mut dx,mut dy)=(0,0,0);ck(cuda_alloc(&mut dw,weights.len()));ck(cuda_alloc(&mut dx,x.len()));ck(cuda_alloc(&mut dy,y.len()*4));
	ck(cuda_upload(dw,weights.as_ptr().cast(),weights.len()));ck(cuda_upload(dx,x.as_ptr().cast(),x.len()));ck(cuda_upload(dy,y.as_ptr().cast(),y.len()*4));
	let mut read_weights=vec![0u8;weights.len()];let mut read_input=vec![0u8;x.len()];ck(cuda_download(read_weights.as_mut_ptr().cast(),dw,weights.len()));ck(cuda_download(read_input.as_mut_ptr().cast(),dx,x.len()));assert_eq!(read_weights,weights,"weight upload bytes");assert_eq!(read_input,x,"input upload bytes");println!("weight_upload_mismatches=0 input_upload_mismatches=0");
	let mut params=[(&mut dw as*mut u64).cast(),(&mut dx as*mut u64).cast(),(&mut dy as*mut u64).cast(),(&mut rows as*mut u32).cast(),(&mut cols as*mut u32).cast()];ck(cuda_launch(program[1],rows.div_ceil(8),256,params.as_mut_ptr()));ck(cuda_sync());ck(cuda_download(y.as_mut_ptr().cast(),dy,y.len()*4));
	let guard=y[rows as usize..].iter().filter(|v|v.to_bits()!=0x7fc00001).count();std::fs::write(format!("{root}/assembly-output.bin"),y[..rows as usize].iter().flat_map(|v|v.to_bits().to_le_bytes()).collect::<Vec<_>>()).unwrap();
	println!("format={kind} rows={rows} cols={cols} values={} guard_mismatches={guard} ptx_bytes={len}",rows);
	ck(cuda_free(dw));ck(cuda_free(dx));ck(cuda_free(dy));ck(cuda_unload(program[0]));ck(cuda_close(dev.context));assert_eq!(guard,0);
}}
