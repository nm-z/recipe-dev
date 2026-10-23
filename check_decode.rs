use std::ffi::{CString,c_char};
unsafe extern "C" {
	fn qwen_open(path:*const c_char,device:i32,capacity:u32,out:*mut usize)->isize;
	fn qwen_close(ctx:usize)->i32;
	fn qwen_step(ctx:usize,token:u32,want_logits:u32)->i32;
}
fn next(ctx:usize)->u32 { unsafe{((ctx+656)as*const u32).read()} }
fn position(ctx:usize)->u32 { unsafe{((ctx+332)as*const u32).read()} }
fn main(){
	let args=std::env::args().collect::<Vec<_>>();
	let model=CString::new(args[1].as_str()).unwrap();
	let prompt=std::fs::read_to_string(&args[2]).unwrap().split(',').map(|s|s.trim().parse::<u32>().unwrap()).collect::<Vec<_>>();
	let mut ctx=0usize;
	let opened=unsafe{qwen_open(model.as_ptr(),0,128,&mut ctx)};
	println!("model_open={opened}");
	assert_eq!(opened,0);
	for (index,token) in prompt.iter().enumerate(){
		let status=unsafe{qwen_step(ctx,*token,u32::from(index+1==prompt.len()))};
		if status!=0 { println!("step_failure phase=prefill index={index} status={status} position={}",position(ctx)); unsafe{qwen_close(ctx)}; std::process::exit(1); }
		assert_eq!(position(ctx),index as u32+1);
	}
	println!("prefill_position={}",position(ctx));
	let begin=std::time::Instant::now();let mut ids=Vec::new();
	for index in 0..24 {
		let id=next(ctx);ids.push(id);
		if index+1<24{
			let status=unsafe{qwen_step(ctx,id,1)};
			if status!=0 {println!("step_failure phase=decode index={index} status={status} position={}",position(ctx));unsafe{qwen_close(ctx)};std::process::exit(1);}
		}
	}
	let seconds=begin.elapsed().as_secs_f64();
	println!("ids={ids:?}");
	println!("decode_tokens=24 generation_seconds={seconds:.9} tok_s={:.6} position={}",24.0/seconds,position(ctx));
	let closed=unsafe{qwen_close(ctx)};println!("model_close={closed}");assert_eq!(closed,0);
}
