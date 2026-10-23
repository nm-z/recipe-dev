use std::fs;
fn text(out:&mut Vec<u8>,s:&str){out.extend_from_slice(&(s.len()as u64).to_le_bytes());out.extend_from_slice(s.as_bytes());}
fn keys(source:&str,name:&str)->Vec<u16>{let at=source.find(&format!("const {name}:")).unwrap();let rest=&source[at..];let begin=rest.find("= [").unwrap()+3;let end=rest[begin..].find("];").unwrap()+begin;rest[begin..end].split(',').map(str::trim).filter(|s|!s.is_empty()).map(|s|s.parse().unwrap()).collect()}
fn main(){let root=std::env::args().nth(1).unwrap();let args:Vec<_>=std::env::args().collect();let rows:usize=args[2].parse().unwrap();let cols:usize=args[3].parse().unwrap();let archive=fs::read_to_string("../iq-tables/recipe-cdac5019.rs").unwrap();let _iq2=keys(&archive,"IQ2_XXS");let _iq1=keys(&archive,"IQ1");
	for variant in ["dyadic","general"] {for(kind,ty,block,stride)in[("q6",14,256,210),("iq2",16,256,66)] {
		let dir=format!("{root}/{kind}-{variant}");fs::create_dir_all(&dir).unwrap();let blocks=cols/block;let mut weights=vec![0u8;rows*blocks*stride];
		for r in 0..rows {for b in 0..blocks {let raw=&mut weights[(r*blocks+b)*stride..][..stride];let dh:u16=if variant=="general"{[0x3555,0xb955,0x2e66,0x3c01][(r+b)%4]}else{[0x3000,0xb000,0x2c00,0x3400][(r+b)%4]};
			match kind {
				"f32"=>{let v=if variant=="general"{(((r*cols+b)*17+r*3)%97)as f32*0.0137-48.0*0.0137}else{(((r*cols+b)*17+r*3)%97)as f32/8.0-6.0};raw.copy_from_slice(&v.to_bits().to_le_bytes());}
				"q8"=>{raw[..2].copy_from_slice(&dh.to_le_bytes());for k in 0..32{raw[2+k]=((r*19+b*13+k*29)%256)as u8;}}
				"q4"=>{raw[..2].copy_from_slice(&dh.to_le_bytes());raw[2..4].copy_from_slice(&if variant=="general"{0x2e66u16}else{0x2c00u16}.to_le_bytes());let s:Vec<u8>=(0..8).map(|g|((r*11+b*7+g*13)%64)as u8).collect();let m:Vec<u8>=(0..8).map(|g|((r*19+b*3+g*23)%64)as u8).collect();for g in 0..4{raw[4+g]=s[g]|((s[g+4]>>4)<<6);raw[8+g]=m[g]|((m[g+4]>>4)<<6);raw[12+g]=(s[g+4]&15)|((m[g+4]&15)<<4);}for k in 0..256{let q=((r*3+b*11+k*7+(k/32)*5)%16)as u8;raw[16+k/64*32+k%32]|=q<<((k/32%2)*4);}}
				"q6"=>{raw[208..].copy_from_slice(&dh.to_le_bytes());for g in 0..16{raw[192+g]=((r*19+b*29+g*17)%256)as u8;}for half in 0..2{for l in 0..32{let q=|k:usize|((r*11+b*7+k*13+(k/16)*3)%64)as u8;let k=half*128+l;let(a,bb,c,d)=(q(k),q(k+32),q(k+64),q(k+96));raw[half*64+l]=(a&15)|((c&15)<<4);raw[half*64+l+32]=(bb&15)|((d&15)<<4);raw[128+half*32+l]=(a>>4)|((bb>>4)<<2)|((c>>4)<<4)|((d>>4)<<6);}}}
				"iq2"=>{raw[..2].copy_from_slice(&dh.to_le_bytes());for g in 0..8{let mut word=(((r*3+b*5+g*7)%16)as u32)<<28;for l in 0..4{raw[2+g*8+l]=((r*37+b*17+g*13+l*71)%256)as u8;word|=(((r*29+b*31+g*11+l*23)%128)as u32)<<(7*l);}raw[6+g*8..10+g*8].copy_from_slice(&word.to_le_bytes());}}
				"iq1"=>{raw[..2].copy_from_slice(&dh.to_le_bytes());for g in 0..8{let mut word=(((r*3+b*5+g*7)%8)as u16)<<12;if(r+b+g)%2!=0{word|=0x8000;}for l in 0..4{let index=(r*97+b*389+g*193+l*503)%2048;raw[2+g*4+l]=index as u8;word|=((index>>8)as u16)<<(3*l);}raw[34+g*2..36+g*2].copy_from_slice(&word.to_le_bytes());}}
				"iq4"=>{raw[..2].copy_from_slice(&dh.to_le_bytes());for k in 0..16{let code=|k:usize|((r*7+b*11+k*5+(k/16)*3)%16)as u8;raw[2+k]=code(k)|(code(k+16)<<4);}}
				_=>unreachable!(),
			}
		}}
		let x:Vec<f32>=(0..cols).map(|k|if variant=="general"{((k*13%53)as i32-26)as f32*0.0311}else{((k*5%3)as i32-1)as f32/8.0}).collect();
		let mut gguf=Vec::new();gguf.extend_from_slice(b"GGUF");gguf.extend_from_slice(&3u32.to_le_bytes());gguf.extend_from_slice(&1u64.to_le_bytes());gguf.extend_from_slice(&0u64.to_le_bytes());text(&mut gguf,"weights");gguf.extend_from_slice(&2u32.to_le_bytes());gguf.extend_from_slice(&(cols as u64).to_le_bytes());gguf.extend_from_slice(&(rows as u64).to_le_bytes());gguf.extend_from_slice(&(ty as u32).to_le_bytes());gguf.extend_from_slice(&0u64.to_le_bytes());while gguf.len()%32!=0{gguf.push(0);}gguf.extend_from_slice(&weights);
		fs::write(format!("{dir}/weights.gguf"),gguf).unwrap();fs::write(format!("{dir}/weights.bin"),weights).unwrap();fs::write(format!("{dir}/input.bin"),x.iter().flat_map(|v|v.to_bits().to_le_bytes()).collect::<Vec<_>>()).unwrap();fs::write(format!("{dir}/shape.txt"),format!("{rows} {cols}\n")).unwrap();
		println!("fixture={kind}-{variant} type={ty} rows={rows} cols={cols}");
	}}
}
