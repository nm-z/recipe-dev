use std::{fs,path::Path};
fn put(p:&Path,v:&[f32]){fs::write(p,v.iter().flat_map(|v|v.to_le_bytes()).collect::<Vec<_>>()).unwrap();}
fn main(){let root=std::env::args().nth(1).unwrap();let root=Path::new(&root);let mut a=Vec::new();
	for bits in [0u32,1,2,0x007fffff,0x00800000,0x00800001,0x33000000-1,0x33000000,0x33000000+1,0x39800000-1,0x39800000,0x39800000+1,1091579059-1,1091579059,1091579059+1,0x7f7fffff]{
		let x=f32::from_bits(bits);for y in [x,-x]{a.push(y);if y.abs()<f32::MAX/2.0{a.push(y*2.0);}}
	}
	for x in [-100f32,-40.0,-20.0,-18.0,-16.0,-8.0,-1.0,-0.5,0.5,1.0,8.0,16.0,18.0,20.0,40.0,100.0]{a.push(x);}
	let n=a.len();let mut cases=String::new();for (tag,scale) in [("positive",1f32),("negative",-1f32)]{
		let id=format!("silu-edge-{tag}");let p=root.join(&id);fs::create_dir_all(&p).unwrap();put(&p.join("a.bin"),&a);put(&p.join("input.bin"),&a);put(&p.join("b.bin"),&vec![scale;n]);
		let mut b=b"GGUF".to_vec();b.extend(3u32.to_le_bytes());b.extend(0u64.to_le_bytes());b.extend(0u64.to_le_bytes());b.resize(32,0);fs::write(p.join("weights.gguf"),b).unwrap();
		fs::write(p.join("shape.txt"),format!("silu {n} 0 0 0 1 {n} 0 10000 {scale}\n")).unwrap();cases.push_str(&format!("{id}\n"));println!("case={id} values={n} finite=true");
	}fs::write(root.join("edge-cases.txt"),cases).unwrap();}
