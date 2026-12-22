//! Run branch, never merged: separates a wrong narrow gradient from the limits of a
//! format and from an unsuited training setup. Every case has an fp32 control.
use recipe::*;
use std::path::{Path, PathBuf};

fn at(model: Model, format: &str) -> Model {
	match format { "bf16" => model.bf(16), "fp16" => model.fp(16), _ => model.fp(32) }
}
fn delta_model(formats: [&str; 3]) -> Model {
	let first = at(recipe.model().layer(32), formats[0]);
	let delta = at(first.delta(1, 2), formats[1]).keys(1, 32).values(32).delta_norms(l2, rms).delta_activations(Activation::Silu, Activation::Sigmoid).delta_gates(Activation::Softplus, Activation::Sigmoid);
	at(delta.layer(1), formats[2]).loss(mse)
}
fn norm_model(formats: [&str; 3]) -> Model {
	at(at(at(recipe.model().layer(32), formats[0]).norm(rms), formats[1]).layer(1), formats[2]).scale(1.0 / 1024.0).fp(32).loss(mse)
}
fn field(bundle: &Path, name: &str) -> Vec<String> {
	std::fs::read_to_string(bundle).unwrap().lines().filter_map(|line| line.trim().strip_prefix(name)?.strip_prefix(' ')).map(str::to_owned).collect()
}
fn size(values: &[f64]) -> f64 { values.iter().map(|value| value * value).sum::<f64>().sqrt() }
fn gradient(model: &Model, data: &Data, rate: f64, bundle: &Path) -> Vec<Vec<f64>> {
	std::fs::remove_file(bundle).ok();
	recipe.train().seed(17).lr(rate).epochs(1).save(bundle).run(model, data);
	let mut moments = field(bundle, "moments").iter().flat_map(|line| line.split_whitespace()).map(|value| value.parse::<f64>().unwrap()).collect::<Vec<_>>();
	field(bundle, "tensor").iter().map(|tensor| moments.drain(..tensor.split(' ').nth(1).unwrap().parse::<usize>().unwrap()).collect::<Vec<_>>()).collect()
}
fn errors(got: &[Vec<f64>], want: &[Vec<f64>]) -> String {
	got.iter().zip(want).map(|(got, want)| format!("{:.2e}", size(&got.iter().zip(want).map(|(got, want)| got - want).collect::<Vec<_>>()) / size(want))).collect::<Vec<_>>().join(" ")
}
fn curve(report: &TrainingReport) -> String {
	let losses = report.loss.iter().flatten().copied().collect::<Vec<f64>>();
	let step = (losses.len() / 10).max(1);
	format!("epochs={} curve={}", losses.len(), losses.iter().step_by(step).map(|loss| format!("{loss:.3e}")).collect::<Vec<_>>().join(","))
}
fn main() {
	let root = PathBuf::from(std::env::var("RECIPE_SUITE_ROOT").unwrap());
	let work = PathBuf::from(std::env::var("RECIPE_SUITE_WORK").unwrap());
	let bundle = work.join("diagnosis.ogdl");
	let open = |path: &Path| recipe.data(path.to_str().unwrap()).target("target");
	let triples = [["fp32"; 3], ["fp16"; 3], ["bf16"; 3], ["fp16", "fp32", "fp32"], ["fp32", "fp16", "fp32"], ["fp32", "fp32", "fp16"], ["bf16", "fp32", "fp32"], ["fp32", "bf16", "fp32"], ["fp32", "fp32", "bf16"]];

	let multi = open(&root.join("data/multi.csv"));
	let mut wide = Vec::new();
	for formats in triples {
		let first = gradient(&delta_model(formats), &multi, 0.01, &bundle);
		if wide.is_empty() { wide = first.clone(); }
		let losses = [20, 80, 320].map(|epochs| format!("{epochs}:{:.6}", recipe.train().seed(17).lr(0.01).stop(0.0).epochs(epochs).run(&delta_model(formats), &multi).final_loss()));
		println!("diagnosis delta {} losses {} gradient_errors {}", formats.join("/"), losses.join(" "), errors(&first, &wide));
	}

	let sequence = work.join("sequence.csv");
	let mut csv = "x0,x1,x2,x3,target\n".to_owned();
	for row in 0..256 {
		let inputs = (0..4).map(|column| (row >> (2 * column) & 3) as f64 / 2.0 - 0.75).collect::<Vec<_>>();
		csv.push_str(&format!("{},{},{},{},{}\n", inputs[0], inputs[1], inputs[2], inputs[3], inputs.iter().sum::<f64>() / 1024.0));
	}
	std::fs::write(&sequence, csv).unwrap();
	let sequence = open(&sequence);
	wide.clear();
	for formats in triples {
		let first = gradient(&norm_model(formats), &sequence, 0.02, &bundle);
		if wide.is_empty() { wide = first.clone(); }
		let remaining = [(0.02, 200), (0.02, 800), (0.005, 800)].map(|(rate, epochs)| {
			let report = recipe.train().seed(17).lr(rate).stop(0.0).epochs(epochs).run(&norm_model(formats), &sequence);
			format!("{rate}x{epochs}:{:.6}", report.final_loss() / report.initial_loss())
		});
		println!("diagnosis norm {} remaining {} gradient_errors {}", formats.join("/"), remaining.join(" "), errors(&first, &wide));
	}

	for scale in [1.0, 256.0] {
		let path = work.join(format!("linear-{scale}.csv"));
		let rows = (-64..64).map(|index| f64::from(index) / 8.0).map(|x| format!("{},{}\n", x * scale, (3.0 * x + 7.0) * scale)).collect::<String>();
		std::fs::write(&path, format!("x,target\n{rows}")).unwrap();
		let data = open(&path);
		wide.clear();
		for format in ["fp32", "fp16", "bf16"] {
			let model = at(recipe.model().layer(1), format).loss(mse);
			let first = gradient(&model, &data, 0.5, &bundle);
			if wide.is_empty() { wide = first.clone(); }
			for stop in [1.0, 0.0] {
				std::fs::remove_file(&bundle).ok();
				let report = recipe.train().seed(17).lr(0.5).stop(stop).epochs(400).save(&bundle).run(&model, &data);
				let mut worst = 0.0f64;
				for x in [-8.0, 0.0, 7.875] { worst = worst.max((recipe.predict(&bundle, &[x * scale])[0] / scale - 3.0 * x - 7.0).abs()); }
				println!("diagnosis linear scale={scale} {format} stop={stop} worst_in_y={worst:.6} final_loss_in_y={:.6e} gradient_errors {} {}", report.final_loss() / scale / scale, errors(&first, &wide), curve(&report));
			}
		}
	}
}
