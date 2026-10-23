include!("public-fixture.rs");
fn main() {
	let root=std::env::var("RC62_WORK").unwrap(); let path=Path::new(&root).join("indexer.gguf"); fixture(&path); let file=Gguf::open(&path).unwrap();
	let m=model(Some(4)); let p=file.place(&m,512,&[]); let mut s=recipe.sampler().temperature(0.0); let ids=(0..512).map(|i|((i*13+3)%V) as u32).collect::<Vec<_>>();
	let first=p.decode(&ids[..8],&mut s,&[],0); println!("prefill_tokens=8 prefill_rate={:.9}",8.0/first.prefill_seconds);
	let mut early=0.0; let mut late=0.0;
	for step in 1..=504 { let g=p.decode(&ids[..8+step],&mut s,&[],0); assert_eq!(g.cached,7+step);
		if step<=32 { early+=g.prefill_seconds; } if step>=473 { late+=g.prefill_seconds; }
	}
	println!("steps1_32_rate={:.9} steps473_504_rate={:.9} late_over_early={:.9}",32.0/early,32.0/late,early/late);
	for mem in p.memory() { println!("node={} weights={} values={} contexts={} input={}",mem.device,mem.weights,mem.values,mem.contexts,mem.input); }
}
