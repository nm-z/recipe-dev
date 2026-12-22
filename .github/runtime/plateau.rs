//! Run branch, never merged: the lowest loss of the suite's normalization model by format and seed.
use recipe::*;
fn main() {
	let (path, lowest_input) = (std::env::args().nth(1).unwrap(), std::env::args().nth(2).unwrap().parse::<f64>().unwrap());
	let mut csv = "x0,x1,x2,x3,target\n".to_owned();
	for row in 0..256 {
		let inputs = (0..4).map(|column| (row >> (2 * column) & 3) as f64 / 2.0 + lowest_input).collect::<Vec<_>>();
		csv.push_str(&format!("{},{},{},{},{}\n", inputs[0], inputs[1], inputs[2], inputs[3], inputs.iter().sum::<f64>() / 1024.0));
	}
	std::fs::write(&path, csv).unwrap();
	let data = recipe.data(path.as_str()).target("target");
	for format in ["fp32", "fp16", "bf16"] {
		let at = |model: Model| match format { "bf16" => model.bf(16), "fp16" => model.fp(16), _ => model.fp(32) };
		for seed in [17, 1, 2, 3, 4, 5, 6, 7] {
			let model = at(at(at(recipe.model().layer(32)).norm(rms)).layer(1)).scale(1.0 / 1024.0).fp(32).loss(mse);
			let run = recipe.train().seed(seed).lr(0.02).stop(0.0).epochs(801).run(&model, &data);
			let losses = run.loss.iter().flatten().copied().collect::<Vec<f64>>();
			let lowest = [200, 400, 800].map(|epoch| format!("{epoch}:{:.6}", losses[..=epoch].iter().copied().fold(f64::INFINITY, f64::min) / losses[0]));
			println!("plateau recipe inputs={lowest_input}.. weights={format} activations={format} seed={seed} lowest {}", lowest.join(" "));
		}
	}
}
