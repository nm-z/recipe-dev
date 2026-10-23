use std::alloc::{alloc,dealloc,Layout};
use std::collections::HashMap;
use std::sync::{Mutex,LazyLock};
use std::sync::atomic::{AtomicUsize,Ordering};
static LIVE: LazyLock<Mutex<HashMap<usize,Layout>>> = LazyLock::new(||Mutex::new(HashMap::new()));
static CALLS: AtomicUsize=AtomicUsize::new(0);
static FAIL: AtomicUsize=AtomicUsize::new(0);
#[unsafe(no_mangle)]
unsafe extern "C" fn heap_alloc(bytes:usize)->isize {
	let call=CALLS.fetch_add(1,Ordering::SeqCst)+1;
	if FAIL.load(Ordering::SeqCst)==call{return -12}
	let Some(size)=bytes.max(1).checked_add(15).map(|n|n&!15) else{return -12};
	let Ok(layout)=Layout::from_size_align(size,16) else{return -12};
	let ptr=unsafe{alloc(layout)};if ptr.is_null(){return -12}
	LIVE.lock().unwrap().insert(ptr as usize,layout);ptr as isize
}
#[unsafe(no_mangle)]
unsafe extern "C" fn heap_free(ptr:usize)->isize {
	if ptr!=0{let layout=LIVE.lock().unwrap().remove(&ptr).expect("unknown/double free");unsafe{dealloc(ptr as *mut u8,layout)}}
	0
}
unsafe extern "C" {
	fn bpe_init(base:*const u8,len:usize)->isize;
	fn bpe_encode(ctx:usize,text:*const u8,len:usize)->Pair;
	fn bpe_decode(ctx:usize,ids:*const u32,len:usize)->Pair;
	fn bpe_destroy(ctx:usize)->isize;
}
#[repr(C)]struct Pair{ptr:isize,len:usize}
fn snapshot()->(usize,usize){let m=LIVE.lock().unwrap();(m.len(),m.values().map(Layout::size).sum())}
fn injection(n:usize){CALLS.store(0,Ordering::SeqCst);FAIL.store(n,Ordering::SeqCst)}
fn string(s:&[u8])->Vec<u8>{let mut b=(s.len()as u64).to_le_bytes().to_vec();b.extend(s);b}
fn array(ty:u32,items:&[Vec<u8>])->Vec<u8>{let mut b=ty.to_le_bytes().to_vec();b.extend((items.len()as u64).to_le_bytes());for i in items{b.extend(i)}b}
fn fixture(bad_token:bool,bad_merge:bool)->Vec<u8>{
	let mut cp=256;let mut tokens=Vec::new();
	for byte in 0..=255u32{let c=if(33..=126).contains(&byte)||(161..=172).contains(&byte)||byte>=174{byte}else{let c=cp;cp+=1;c};tokens.push(string(char::from_u32(c).unwrap().to_string().as_bytes()))}
	if bad_token{tokens.push(string(&[255]))}
	let merges=if bad_merge{vec![string(b"absent absent")]}else{Vec::new()};
	let types=(0..tokens.len()).map(|_|1i32.to_le_bytes().to_vec()).collect::<Vec<_>>();
	let meta=[("tokenizer.ggml.tokens",9u32,array(8,&tokens)),("tokenizer.ggml.merges",9,array(8,&merges)),("tokenizer.ggml.token_type",9,array(5,&types))];
	let mut b=0x46554747u32.to_le_bytes().to_vec();b.extend(3u32.to_le_bytes());b.extend(0u64.to_le_bytes());b.extend((meta.len()as u64).to_le_bytes());
	for(k,t,v)in meta{b.extend(string(k.as_bytes()));b.extend(t.to_le_bytes());b.extend(v)}b
}
fn main(){
	let sentinel=unsafe{heap_alloc(64)} as usize;assert!(sentinel>0);unsafe{std::ptr::write_bytes(sentinel as *mut u8,0xa5,64)}
	let base=snapshot();let valid=fixture(false,false);
	for n in 1..=6{injection(n);let r=unsafe{bpe_init(valid.as_ptr(),valid.len())};assert_eq!(r,-12,"init allocation {n}");assert_eq!(snapshot(),base,"init retention {n}")}
	println!("init_allocation_failures=6 retained_allocations=0 error=-12");
	injection(0);let broken=fixture(false,true);for _ in 0..64{assert_eq!(unsafe{bpe_init(broken.as_ptr(),broken.len())},-22);assert_eq!(snapshot(),base)}
	println!("init_rejected_repetitions=64 retained_allocations=0 error=-22");
	injection(0);let ctx=unsafe{bpe_init(valid.as_ptr(),valid.len())};assert!(ctx>0);let current=snapshot();let invalid=[255u8];
	for _ in 0..128{let r=unsafe{bpe_encode(ctx as usize,invalid.as_ptr(),1)};assert_eq!(r.ptr,-22);assert_eq!(snapshot(),current)}
	for n in 1..=2{injection(n);let r=unsafe{bpe_encode(ctx as usize,b"A".as_ptr(),1)};assert_eq!(r.ptr,-12);assert_eq!(snapshot(),current)}
	println!("encode_rejected_repetitions=128 allocation_failures=2 retained_allocations=0");
	injection(1);let r=unsafe{bpe_decode(ctx as usize,[65u32].as_ptr(),1)};assert_eq!(r.ptr,-12);assert_eq!(snapshot(),current);
	injection(0);unsafe{bpe_destroy(ctx as usize)};assert_eq!(snapshot(),base);
	let malformed=fixture(true,false);let ctx=unsafe{bpe_init(malformed.as_ptr(),malformed.len())};assert!(ctx>0);let current=snapshot();
	for _ in 0..128{let r=unsafe{bpe_decode(ctx as usize,[256u32].as_ptr(),1)};assert_eq!(r.ptr,-22);assert_eq!(snapshot(),current)}
	println!("decode_rejected_repetitions=128 allocation_failures=1 retained_allocations=0");
	unsafe{bpe_destroy(ctx as usize)};assert_eq!(snapshot(),base);
	assert!(unsafe{std::slice::from_raw_parts(sentinel as *const u8,64)}.iter().all(|b|*b==0xa5));unsafe{heap_free(sentinel)};assert_eq!(snapshot(),(0,0));println!("other_live_allocation=preserved final_allocations=0 final_bytes=0");
}
