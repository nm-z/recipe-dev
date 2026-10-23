use std::{fs, path::Path};
fn put_u32(b: &mut Vec<u8>, x: u32) {
	b.extend(x.to_le_bytes());
}
fn put_u64(b: &mut Vec<u8>, x: u64) {
	b.extend(x.to_le_bytes());
}
fn string(b: &mut Vec<u8>, x: &str) {
	put_u64(b, x.len() as u64);
	b.extend(x.as_bytes());
}
fn write_values(path: &Path, values: &[f32]) {
	fs::write(path, values.iter().flat_map(|v| v.to_le_bytes()).collect::<Vec<_>>()).unwrap();
}
fn gguf(path: &Path, tensors: &[(&str, Vec<u64>, Vec<f32>)]) {
	let mut b = b"GGUF".to_vec();
	put_u32(&mut b, 3);
	put_u64(&mut b, tensors.len() as u64);
	put_u64(&mut b, 0);
	let mut data = Vec::new();
	for (name, dims, values) in tensors {
		while data.len() % 32 != 0 {
			data.push(0);
		}
		string(&mut b, name);
		put_u32(&mut b, dims.len() as u32);
		for d in dims {
			put_u64(&mut b, *d);
		}
		put_u32(&mut b, 0);
		put_u64(&mut b, data.len() as u64);
		assert_eq!(dims.iter().product::<u64>() as usize, values.len());
		for v in values {
			data.extend(v.to_le_bytes());
		}
	}
	while b.len() % 32 != 0 {
		b.push(0);
	}
	b.extend(data);
	fs::write(path, b).unwrap();
}
fn sample(i: usize, seed: usize) -> f32 {
	(((i * 37 + seed * 13 + i / 7) % 107) as i32 - 53) as f32 / (7 + seed) as f32
}
fn main() {
	let root = std::env::args().nth(1).unwrap();
	let root = Path::new(&root);
	fs::create_dir_all(root).unwrap();
	let mut cases = String::new();
	for op in ["rmsnorm", "silu", "add"] {
		let sizes = if op == "rmsnorm" { [1, 31, 33, 257, 1536] } else { [1, 31, 33, 127, 128] };
		for (case, n) in sizes.into_iter().enumerate() {
			let id = if op == "rmsnorm" { format!("{op}-{n}") } else { format!("{op}-direct-{n}") };
			let p = root.join(&id);
			fs::create_dir_all(&p).unwrap();
			let a: Vec<f32> = (0..n).map(|i| sample(i, 1)).collect();
			let scalar = [0.125f32, -0.75, 1.3333334, -0.1875, 0.625][case];
			let b: Vec<f32> = match op {
				"rmsnorm" => (0..n).map(|i| sample(i, 4)).collect(),
				"silu" => vec![scalar; n],
				"add" => a.iter().map(|a| *a * scalar).collect(),
				_ => unreachable!(),
			};
			write_values(&p.join("a.bin"), &a);
			write_values(&p.join("b.bin"), &b);
			let input = a.clone();
			write_values(&p.join("input.bin"), &input);
			if op == "rmsnorm" {
				gguf(&p.join("weights.gguf"), &[("scale", vec![n as u64], b)]);
			} else {
				gguf(&p.join("weights.gguf"), &[]);
			}
			fs::write(p.join("shape.txt"), format!("{op} {n} 0 0 0 1 {n} 0 10000 {scalar}\n")).unwrap();
			cases.push_str(&format!("{id}\n"));
			println!("fixture={id} input_values={} seed={case}", input.len());
		}
	}
	for (op, heads, kv, dim, tokens, rd, base) in [
		("attention", 3, 1, 8, 1, 0, 10000.0),
		("attention", 6, 2, 32, 7, 0, 10000.0),
		("attention", 4, 4, 33, 33, 0, 10000.0),
		("attention", 12, 2, 128, 17, 0, 10000.0),
		("rope", 3, 1, 8, 8, 8, 10000.0),
		("rope", 4, 2, 32, 34, 16, 1000000.0),
		("rope", 6, 2, 64, 8, 64, 1000000.0),
	] {
		let channels = (heads + 2 * kv) * dim;
		let id = format!("{op}-h{heads}-kv{kv}-d{dim}-t{tokens}-r{rd}");
		let p = root.join(&id);
		fs::create_dir_all(&p).unwrap();
		let input: Vec<f32> = (0..channels * tokens).map(|i| sample(i, 3) / 8.0).collect();
		write_values(&p.join("input.bin"), &input);
		let mut w = vec![0f32; channels * channels];
		for i in 0..channels {
			w[i * channels + i] = 1.0;
		}
		gguf(&p.join("weights.gguf"), &[("qkv", vec![channels as u64, channels as u64], w)]);
		fs::write(p.join("shape.txt"), format!("{op} {} {heads} {kv} {dim} {tokens} {channels} {rd} {base}\n", heads * dim)).unwrap();
		cases.push_str(&format!("{id}\n"));
		println!("fixture={id} input_values={} weight_bytes={}", input.len(), channels * channels * 4);
	}
	fs::write(root.join("cases.txt"), cases).unwrap();
}
