use std::ffi::c_void;
use std::sync::Mutex;
#[derive(Clone, Debug)]
struct Launch { slot: usize, grid: u32, block: u32, args: Vec<u64> }
static LOG: Mutex<Vec<Launch>> = Mutex::new(Vec::new());
static FAIL: Mutex<usize> = Mutex::new(0);
static SYNCS: Mutex<usize> = Mutex::new(0);
unsafe extern "C" { fn qwen_step(ctx: *mut u8, token: u32, logits: u32) -> i32; }
#[unsafe(no_mangle)]
unsafe extern "C" fn cuda_launch(slot: usize, grid: u32, block: u32, params: *const *const c_void) -> i32 {
	let sizes: &[usize] = match slot { 1..=4 => &[8,8,8,4,4], 5|7 => &[8,8,8,4], 6 => &[8,8,8,4,4], 8 => &[8,8,8,8,4,4,4], 9 => &[8,8,8,4,4,4,4], 11 => &[8,8,8,4,4,4,4], 10 => &[8,4], _ => panic!("slot {slot}") };
	let args = sizes.iter().enumerate().map(|(i,n)| { let p=unsafe{*params.add(i)}; if *n==8 {unsafe{p.cast::<u64>().read_unaligned()}} else {(unsafe{p.cast::<u32>().read_unaligned()}) as u64} }).collect();
	let mut log=LOG.lock().unwrap(); log.push(Launch{slot,grid,block,args});
	if *FAIL.lock().unwrap()==log.len(){77}else{0}
}
#[unsafe(no_mangle)] unsafe extern "C" fn cuda_sync() -> i32 { *SYNCS.lock().unwrap()+=1; 0 }
#[unsafe(no_mangle)] unsafe extern "C" fn cuda_upload(_:u64,_:*const u8,_:usize)->i32{0}
#[unsafe(no_mangle)] unsafe extern "C" fn cuda_download(_:*mut u8,_:u64,_:usize)->i32{0}
#[unsafe(no_mangle)] unsafe extern "C" fn qwen_embedding_row(_:*const u8,_:u32,_:*mut f32)->i32{0}
#[unsafe(no_mangle)] unsafe extern "C" fn rope_table(_: *mut f32,_:*mut f32,_:u32,_:u32,_:f64){}
fn u32at(c:&[u8],o:usize)->u32{u32::from_ne_bytes(c[o..o+4].try_into().unwrap())}
fn put32(c:&mut[u8],o:usize,v:u32){c[o..o+4].copy_from_slice(&v.to_ne_bytes())}
fn put64(c:&mut[u8],o:usize,v:u64){c[o..o+8].copy_from_slice(&v.to_ne_bytes())}
fn reset(){LOG.lock().unwrap().clear();*FAIL.lock().unwrap()=0;*SYNCS.lock().unwrap()=0;}
fn main(){
	let mut c=[0u8;672]; let mut layers=vec![0u8;1920]; let mut dims=Vec::new();
	for i in 0..24{dims.push(Box::new([4u64,4u64]));put64(&mut layers,i*80+16,dims[i].as_ptr() as u64);put32(&mut layers,i*80+28,0);put64(&mut layers,i*80+64,0x800000+i as u64*256);}
	let mut final_dims=Box::new([4u64,4u64]);put64(&mut c,240+16,final_dims.as_ptr() as u64);put64(&mut c,240+64,0x900000);
	put64(&mut c,160+64,0x910000);put64(&mut c,320,layers.as_ptr() as u64);
	for (o,v) in [(32,2),(36,4),(40,4),(44,2),(48,1),(52,3),(64,2),(68,2),(72,4),(328,3),(332,1),(656,99)]{put32(&mut c,o,v)}
	put32(&mut c,56,0.00001f32.to_bits());put32(&mut c,60,10000f32.to_bits());
	for i in 0..11{put64(&mut c,336+i*16+8,(i+1)as u64)}
	for i in 0..14{put64(&mut c,512+i*8,0x100000+i as u64*0x1000)}
	put64(&mut c,592,0x400000);put64(&mut c,600,0x500000);
	let mut embed=[0f32;4];let mut cos=[0f32;1];let mut sin=[0f32;1];let mut logits=[-1f32,2.,2.,1.];
	for (o,p) in [(624,embed.as_mut_ptr()),(632,cos.as_mut_ptr()),(640,sin.as_mut_ptr()),(648,logits.as_mut_ptr())]{put64(&mut c,o,p as u64)}
	reset();let status=unsafe{qwen_step(c.as_mut_ptr(),1,1)};assert_eq!(status,0);assert_eq!(u32at(&c,332),2);assert_eq!(u32at(&c,656),1);assert_eq!(*SYNCS.lock().unwrap(),1);
	let log=LOG.lock().unwrap().clone();assert_eq!(log.len(),42);
	for layer in 0..2{let start=layer*20;assert_eq!(log[start+5].args[2],0x500000+layer as u64*24+8);assert_eq!(log[start+8].args[3],0x400000+layer as u64*24+8);assert_eq!(log[start+9].args[1],0x400000+layer as u64*24);assert_eq!(log[start+9].args[6],2);assert_eq!(log[start+9].slot,9);assert_eq!(log[start+9].grid,2);assert_eq!(log[start+9].block,32);assert_eq!(log[start+10].slot,10);assert_eq!(log[start+10].args[1],2);assert_eq!(log[start+10].grid,2);assert_eq!(log[start+11].slot,11);assert_eq!(log[start+11].args[6],2);assert_eq!(log[start+11].args[1],0x500000+layer as u64*24);}
	println!("success_status=0 position=2 next_id=1 launches=42 syncs=1 cache_offsets=match");
	put32(&mut c,332,1);put32(&mut c,656,99);reset();let status=unsafe{qwen_step(c.as_mut_ptr(),1,0)};assert_eq!(status,0);assert_eq!(u32at(&c,332),2);assert_eq!(u32at(&c,656),99);assert_eq!(LOG.lock().unwrap().len(),40);println!("prefill_status=0 position=2 next_id=99 launches=40");
	put32(&mut c,332,1);put32(&mut c,656,99);reset();*FAIL.lock().unwrap()=9;let status=unsafe{qwen_step(c.as_mut_ptr(),1,1)};assert_eq!(status,77);assert_eq!(u32at(&c,332),1);assert_eq!(u32at(&c,656),99);assert_eq!(*SYNCS.lock().unwrap(),1);println!("launch_failure_status=77 position=1 next_id=99 syncs=1");
	put32(&mut c,332,3);reset();assert_eq!(unsafe{qwen_step(c.as_mut_ptr(),1,1)},-28);assert!(LOG.lock().unwrap().is_empty());println!("capacity_status=-28 launches=0");
	put32(&mut c,332,1);reset();assert_eq!(unsafe{qwen_step(c.as_mut_ptr(),4,1)},-22);assert!(LOG.lock().unwrap().is_empty());println!("token_status=-22 launches=0");
	let mut dispatch_cases = 0;
	for (kind, slot, rows_per_block) in [(0u32,1usize,8u64),(8,2,256),(12,3,256),(14,4,256)] {
		put32(&mut c,240+28,kind);
		for rows in [1u32,7,8,9,255,256,257,u32::MAX] {
			final_dims[1]=rows as u64;
			put32(&mut c,332,1);
			reset();
			assert_eq!(unsafe{qwen_step(c.as_mut_ptr(),1,1)},0);
			let log=LOG.lock().unwrap();
			let last=log.last().unwrap();
			assert_eq!(last.slot,slot,"type={kind} rows={rows}");
			assert_eq!(last.block,256);
			assert_eq!(last.grid,(rows as u64).div_ceil(rows_per_block) as u32,"type={kind} rows={rows}");
			assert_eq!(last.args[3],rows as u64);
			dispatch_cases+=1;
		}
	}
	println!("matvec_dispatch_cases={dispatch_cases} types=0,8,12,14 gpu_calls=0 giant_allocations=0");

}
