use std::fs;
fn string(out:&mut Vec<u8>,text:&str){out.extend_from_slice(&(text.len()as u64).to_le_bytes());out.extend_from_slice(text.as_bytes());}
fn main(){let args:Vec<_>=std::env::args().collect();let root=&args[1];fs::create_dir_all(root).unwrap();let rows=args.get(2).map_or(7usize,|v|v.parse().unwrap());let cols=args.get(3).map_or(256usize,|v|v.parse().unwrap());
	let w:Vec<f32>=(0..rows*cols).map(|i|(((i*17+i/cols*3)%97)as i32-48)as f32*0.0137).collect();
	let x:Vec<f32>=(0..cols).map(|i|(((i*13)%53)as i32-26)as f32*0.0311).collect();
	let mut gguf=Vec::new();gguf.extend_from_slice(b"GGUF");gguf.extend_from_slice(&3u32.to_le_bytes());gguf.extend_from_slice(&1u64.to_le_bytes());gguf.extend_from_slice(&0u64.to_le_bytes());
	string(&mut gguf,"weights");gguf.extend_from_slice(&2u32.to_le_bytes());gguf.extend_from_slice(&(cols as u64).to_le_bytes());gguf.extend_from_slice(&(rows as u64).to_le_bytes());gguf.extend_from_slice(&0u32.to_le_bytes());gguf.extend_from_slice(&0u64.to_le_bytes());
	while gguf.len()%32!=0{gguf.push(0);}for value in &w{gguf.extend_from_slice(&value.to_bits().to_le_bytes());}
	fs::write(format!("{root}/weights.gguf"),gguf).unwrap();fs::write(format!("{root}/weights.bin"),w.iter().flat_map(|v|v.to_bits().to_le_bytes()).collect::<Vec<_>>()).unwrap();fs::write(format!("{root}/input.bin"),x.iter().flat_map(|v|v.to_bits().to_le_bytes()).collect::<Vec<_>>()).unwrap();fs::write(format!("{root}/shape.txt"),format!("{rows} {cols}\n")).unwrap();
	println!("format=f32 rows={rows} cols={cols} fixture_bytes={}",w.len()*4+x.len()*4);
}
