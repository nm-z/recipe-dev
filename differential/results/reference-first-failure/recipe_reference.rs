use recipe::*;
fn main() {
	let root = std::env::var("FIXTURE_ROOT").unwrap();
	let shape = std::fs::read_to_string(format!("{root}/shape.txt")).unwrap();
	let fields: Vec<&str> = shape.split_whitespace().collect();
	let op = fields[0];
	let n: usize = fields[1].parse().unwrap();
	let h: usize = fields[2].parse().unwrap();
	let kv: usize = fields[3].parse().unwrap();
	let d: usize = fields[4].parse().unwrap();
	let channels: usize = fields[6].parse().unwrap();
	let rd: usize = fields[7].parse().unwrap();
	let base: f64 = fields[8].parse().unwrap();
	let bytes = std::fs::read(format!("{root}/input.bin")).unwrap();
	let input: Vec<f64> = bytes.chunks_exact(4).map(|b| f32::from_le_bytes(b.try_into().unwrap()) as f64).collect();
	let data = recipe.data(format!("{root}/weights.gguf"));
	let file = data.gguf();
	let common = recipe.model().fp(32).no(bias).e(f64::from(1e-6f32));
	let (model, plan) = match op {
		"rmsnorm" => (common.norm(rms).fp(32), file.plan().named(file, "scale")),
		"silu" => (
			common.ensemble([(recipe.model().fp(32).no(bias).layer(1).silu() * recipe.model().fp(32).no(bias).layer(1))]),
			file.plan().named(file, "left").named(file, "right"),
		),
		"add" => (
			common.ensemble([(recipe.model().fp(32).no(bias).layer(1) + recipe.model().fp(32).no(bias).layer(1))]),
			file.plan().named(file, "left").named(file, "right"),
		),
		"attention" | "rope" => {
			let mut model = common.attn(h).fp(32).head(d).kv(kv).fp(32);
			if op == "rope" {
				model = model.rope(neox, rd, base).fp(32);
			}
			(model, file.plan().named(file, "qkv"))
		}
		_ => panic!("operation"),
	};
	let output = file.infer(&model, &plan, &input, channels);
	assert_eq!(output.len(), n * input.len() / channels);
	std::fs::write(format!("{root}/recipe-output.bin"), output.iter().flat_map(|v| (*v as f32).to_le_bytes()).collect::<Vec<_>>()).unwrap();
	println!(
		"reference=actual_Recipe_public_API operation={op} values={} arithmetic=fp32 cache=fp32 profile=stored forwards=1",
		output.len()
	);
}
