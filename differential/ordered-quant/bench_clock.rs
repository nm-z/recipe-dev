use std::ffi::{c_void,c_char};
#[repr(C)]#[derive(Default)]struct Device{context:usize,ordinal:i32,sm:u32}
unsafe extern "C" {
	fn cuda_open(device:*mut Device,ordinal:i32)->i32;fn cuda_compile(program:*mut[usize;2],ptx:*const u8,name:*const u8)->i32;
	fn cuda_alloc(out:*mut u64,size:usize)->i32;fn cuda_upload(dst:u64,src:*const c_void,size:usize)->i32;fn cuda_download(dst:*mut c_void,src:u64,size:usize)->i32;
	fn cuda_launch(kernel:usize,blocks:u32,threads:u32,args:*mut*mut c_void)->i32;fn cuda_sync()->i32;fn cuda_free(ptr:u64)->i32;fn cuda_unload(module:usize)->i32;fn cuda_close(ctx:usize)->i32;
	fn ptx_emit_matvec_f32(out:*mut u8,sm:u32,name:*const u8)->usize;fn ptx_emit_matvec_q8_0(out:*mut u8,sm:u32,name:*const u8)->usize;
	fn ptx_emit_matvec_q4_k(out:*mut u8,sm:u32,name:*const u8)->usize;fn ptx_emit_matvec_q6_k(out:*mut u8,sm:u32,name:*const u8)->usize;
	fn ptx_emit_matvec_iq2_xxs(out:*mut u8,sm:u32,name:*const u8)->usize;fn ptx_emit_matvec_iq1_s(out:*mut u8,sm:u32,name:*const u8)->usize;fn ptx_emit_matvec_iq4_nl(out:*mut u8,sm:u32,name:*const u8)->usize;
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
	let emit:unsafe extern "C" fn(*mut u8,u32,*const u8)->usize=match kind.as_str(){"f32"=>ptx_emit_matvec_f32,"q8"=>ptx_emit_matvec_q8_0,"q4"=>ptx_emit_matvec_q4_k,"q6"=>ptx_emit_matvec_q6_k,"iq2"=>ptx_emit_matvec_iq2_xxs,"iq1"=>ptx_emit_matvec_iq1_s,"iq4"=>ptx_emit_matvec_iq4_nl,_=>panic!("unknown format")};
	let mut len=emit(ptx.as_mut_ptr(),dev.sm,name.as_ptr());assert!(len<ptx.len());
	let mut text=String::from_utf8(ptx[..len].to_vec()).unwrap();
	assert_eq!(text.matches(".param .u32 cols)").count(),1);
	text=text.replace(".param .u32 cols)",".param .u32 cols,.param .u64 timing)");
	let begin=concat!(
		".reg .b64 %stamp<4>;\n.reg .u32 %stamp_tid;\n.reg .pred %stamp_zero;\n",
		"ld.param.u64 %stamp1,[timing];\nmov.u32 %stamp_tid,%tid.x;\nsetp.eq.u32 %stamp_zero,%stamp_tid,0;\n",
		"@%stamp_zero mov.u64 %stamp2,%globaltimer;\n@%stamp_zero atom.global.min.u64 %stamp3,[%stamp1],%stamp2;\n"
	);
	assert_eq!(text.matches("ld.param.u64 %a1,[w];").count(),1);
	text=text.replace("ld.param.u64 %a1,[w];",&format!("{begin}ld.param.u64 %a1,[w];"));
	let end=concat!(
		"DONE:\nbar.sync 0;\n@%stamp_zero mov.u64 %stamp2,%globaltimer;\nadd.u64 %stamp1,%stamp1,8;\n",
		"@%stamp_zero atom.global.max.u64 %stamp3,[%stamp1],%stamp2;\nret;"
	);
	assert_eq!(text.matches("DONE:\nret;").count(),1);text=text.replace("DONE:\nret;",end);
	ptx=text.into_bytes();len=ptx.len();ptx.push(0);
std::fs::write(format!("{root}/assembly.ptx"),&ptx[..len]).unwrap();let mut program=[0usize;2];ck(cuda_compile(&mut program,ptx.as_ptr(),name.as_ptr()));
	let mut y=vec![f32::from_bits(0x7fc00001);rows as usize+64];let(mut dw,mut dx,mut dy)=(0,0,0);ck(cuda_alloc(&mut dw,weights.len()));ck(cuda_alloc(&mut dx,x.len()));ck(cuda_alloc(&mut dy,y.len()*4));
	ck(cuda_upload(dw,weights.as_ptr().cast(),weights.len()));ck(cuda_upload(dx,x.as_ptr().cast(),x.len()));ck(cuda_upload(dy,y.as_ptr().cast(),y.len()*4));
	let mut clock=[u64::MAX,0];let mut dt=0;ck(cuda_alloc(&mut dt,16));ck(cuda_upload(dt,clock.as_ptr().cast(),16));let mut params=[(&mut dw as*mut u64).cast(),(&mut dx as*mut u64).cast(),(&mut dy as*mut u64).cast(),(&mut rows as*mut u32).cast(),(&mut cols as*mut u32).cast(),(&mut dt as*mut u64).cast()];for _ in 0..64{ck(cuda_launch(program[1],rows.div_ceil(256),256,params.as_mut_ptr()));}ck(cuda_sync());ck(cuda_download(y.as_mut_ptr().cast(),dy,y.len()*4));
	ck(cuda_download(clock.as_mut_ptr().cast(),dt,16));assert!(clock[1]>clock[0]);std::fs::write(format!("{root}/clock.bin"),clock.iter().flat_map(|v|v.to_le_bytes()).collect::<Vec<_>>()).unwrap();let rate=64e9/(clock[1]-clock[0])as f64;println!("measured_units=64 kernel_rate_per_s={rate:.9e} clock=globaltimer reduction=atomic_min_max");ck(cuda_free(dt));let guard=y[rows as usize..].iter().filter(|v|v.to_bits()!=0x7fc00001).count();std::fs::write(format!("{root}/assembly-output.bin"),y[..rows as usize].iter().flat_map(|v|v.to_bits().to_le_bytes()).collect::<Vec<_>>()).unwrap();
	println!("format={kind} rows={rows} cols={cols} values={} guard_mismatches={guard} ptx_bytes={len}",rows);
	ck(cuda_free(dw));ck(cuda_free(dx));ck(cuda_free(dy));ck(cuda_unload(program[0]));ck(cuda_close(dev.context));assert_eq!(guard,0);
}}
