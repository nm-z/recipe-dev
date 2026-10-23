include!("public-fixture.rs");
fn main() {
	let root=std::env::var("RC62_WORK").unwrap(); let path=Path::new(&root).join("indexer.gguf"); fixture(&path); let file=Gguf::open(&path).unwrap();
	let len=std::env::var("RC62_LENGTH").unwrap().parse::<usize>().unwrap(); let mut sampler=recipe.sampler().temperature(0.0); let p=(0..len).map(|i|(i%V) as u32).collect::<Vec<_>>();
	let sparse=file.place(&model(Some(100)),160,&[]); let a=sparse.decode(&p,&mut sampler,&[],0); println!("sparse {:?}",a.logits);
	let dense=file.place(&model(None),128,&[]); let b=dense.decode(&p,&mut sampler,&[],0); println!("dense {:?}",b.logits); bits(&a.logits,&b.logits,"covering dense");
}
