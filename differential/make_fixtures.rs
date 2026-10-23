use std::fs;
use std::path::Path;

fn text(out: &mut Vec<u8>, value: &str) {
	out.extend((value.len() as u64).to_le_bytes());
	out.extend(value.as_bytes());
}
fn write_case(root: &Path, source: &Path, format: &str, stem: &str, rows: usize, cols: usize, input: &str, label: &str) {
	let (ty, block, stride) = match format { "q5" => (13u32, 256, 176), "q3" => (11, 256, 110), "f16" => (1, 1, 2), "bf16" => (30, 1, 2), _ => panic!("format") };
	assert!(rows > 0 && cols > 0 && cols % block == 0);
	let original = fs::read(source.join(format!("{stem}.weights.bin"))).unwrap();
	let weight_bytes = rows * (cols / block) * stride;
	assert!(original.len() >= weight_bytes);
	let weights = &original[..weight_bytes];
	let x = if input == "saved" {
		let bytes = fs::read(source.join(format!("{stem}.x.bin"))).unwrap();
		assert_eq!(bytes.len(), cols * 4);
		bytes
	} else {
		(0..cols).flat_map(|k| {
			let value = if input == "general" { ((k * 13 % 53) as i32 - 26) as f32 * 0.0311 } else { ((k * 5 % 7) as i32 - 3) as f32 / 8.0 };
			value.to_bits().to_le_bytes()
		}).collect::<Vec<_>>()
	};
	let mut gguf = b"GGUF".to_vec();
	gguf.extend(3u32.to_le_bytes());
	gguf.extend(1u64.to_le_bytes());
	gguf.extend(0u64.to_le_bytes());
	text(&mut gguf, "weights");
	gguf.extend(2u32.to_le_bytes());
	gguf.extend((cols as u64).to_le_bytes());
	gguf.extend((rows as u64).to_le_bytes());
	gguf.extend(ty.to_le_bytes());
	gguf.extend(0u64.to_le_bytes());
	while gguf.len() % 32 != 0 { gguf.push(0) }
	let offset = gguf.len();
	gguf.extend(weights);
	assert_eq!(&gguf[offset..], weights);
	let dir = root.join(label);
	fs::create_dir_all(&dir).unwrap();
	fs::write(dir.join("weights.gguf"), gguf).unwrap();
	fs::write(dir.join("weights.bin"), weights).unwrap();
	fs::write(dir.join("input.bin"), x).unwrap();
	fs::write(dir.join("source-weights.bin"), &original).unwrap();
	fs::write(dir.join("shape.txt"), format!("{rows} {cols}\n")).unwrap();
	fs::write(dir.join("case.txt"), format!("format={format}\nsource={}/{}.weights.bin\ninput_mode={input}\nrows={rows}\ncols={cols}\nGGUF_type={ty}\nGGUF_payload_offset={offset}\nused_weight_bytes={weight_bytes}\noriginal_weight_bytes={}\n", source.display(), stem, original.len())).unwrap();
	println!("fixture={label} format={format} rows={rows} cols={cols} payload_equal=1");
}
fn main() {
	let root = std::env::args().nth(1).unwrap();
	let root = Path::new(&root);
	let source = Path::new("/home/nate/codex/asm-port/recipe-predict/matvec34-b5994e74ed6f-nv4/fixtures");
	for (format, tag) in [("q5", "q5_k"), ("q3", "q3_k")] {
		write_case(root, source, format, &format!("{tag}-7x256"), 7, 256, "saved", &format!("{format}-dyadic"));
		write_case(root, source, format, &format!("{tag}-7x256"), 7, 256, "general", &format!("{format}-general"));
		let x = fs::read(source.join(format!("{tag}-real.x.bin"))).unwrap();
		write_case(root, source, format, &format!("{tag}-real"), 3, x.len() / 4, "saved", &format!("{format}-real"));
	}
	for format in ["f16", "bf16"] {
		write_case(root, source, format, &format!("{format}-normal-33x257"), 33, 257, "normal", &format!("{format}-dyadic"));
		write_case(root, source, format, &format!("{format}-normal-33x257"), 33, 257, "general", &format!("{format}-general"));
		write_case(root, source, format, &format!("{format}-subnormal-17x257"), 17, 257, "normal", &format!("{format}-subnormal"));
	}
	let x = fs::read(source.join("bf16-real.x.bin")).unwrap();
	write_case(root, source, "bf16", "bf16-real", 3, x.len() / 4, "saved", "bf16-real");
}
