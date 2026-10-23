include!("public-fixture.rs");
fn tie_model(keep: usize) -> Model {
	let a=attn(8).fp(32).kv(2).qk(rms).rope(neox,32,10000.0).index(2,16,32,keep).score(rms,16).gate();
	recipe.model().embed(V,W).fp(32).res([a]).fp(32).layer(V).fp(32)
}
fn main() {
	let root=std::env::var("RC62_WORK").unwrap(); let path=Path::new(&root).join("indexer.gguf"); fixture(&path);
	let file=Gguf::open(&path).unwrap();
	let patches=file.tensors().iter().map(|t| {
		let columns=t.shape[0] as usize; let values=(0..t.elements()).map(|i| {
			let row=i/columns; let col=i%columns;
			if t.name=="token_embd.weight" { if col==0 { row as f32/16.0 } else {0.0} }
			else if t.name.contains("norm") {1.0}
			else if t.name=="blk.0.attn_v.weight" || t.name=="blk.0.attn_output.weight" { if row==col {1.0} else {0.0} }
			else if t.name=="output.weight" { if row==0 && col==0 {1.0} else {0.0} }
			else {0.0}
		}).flat_map(f32::to_le_bytes).collect::<Vec<_>>();
		(t.name.clone(),values)
	}).collect::<Vec<_>>();
	let mut bytes=fs::read(&path).unwrap();
	for (name,values) in patches { let tensor=file.tensor(&name).unwrap(); let data=file.data(tensor);
		let before=bytes.windows(data.len()).position(|window| window==data).unwrap(); bytes[before..before+values.len()].copy_from_slice(&values);
	}
	drop(file); fs::write(&path,bytes).unwrap(); let file=Gguf::open(&path).unwrap();
	let ids=(0..160).map(|i|if i<128 {(i/32) as u32} else {16}).collect::<Vec<_>>(); let mut s=recipe.sampler().temperature(0.0);
	for keep in 1..=4 { let p=file.place(&tie_model(keep),160,&[]); p.decode(&ids[..8],&mut s,&[],0);
		for end in 9..160 { p.decode(&ids[..end],&mut s,&[],0); }
		let result=p.decode(&ids,&mut s,&[],0); let expected=1.0+(keep-1) as f64/64.0;
		assert_eq!(result.logits[0].to_bits(),expected.to_bits(),"keep {keep} earliest blocks"); println!("keep={keep} earliest-tie result={} exact",result.logits[0]);
	}
}
