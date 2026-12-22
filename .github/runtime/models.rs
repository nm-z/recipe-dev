//! Issue #674: one saved model of each kind, trained once and inferred by several builds.
use recipe::*;
use std::fmt::Write as _;
use std::path::Path;

include!("rows.rs");

const ROWS: usize = 48;

fn main() {
	let words = std::env::args().skip(1).collect::<Vec<_>>();
	if words[0] == "compare" {
		let read = |path: &str| std::fs::read_to_string(path).unwrap().split_whitespace().map(|bits| f64::from_bits(u64::from_str_radix(bits, 16).unwrap())).collect::<Vec<_>>();
		let (left, right) = (read(&words[1]), read(&words[2]));
		assert_eq!(left.len(), right.len());
		let range = left.iter().copied().fold(f64::NEG_INFINITY, f64::max) - left.iter().copied().fold(f64::INFINITY, f64::min);
		let worst = left.iter().zip(&right).map(|(a, b)| (a - b).abs()).fold(0.0, f64::max);
		println!("values={} worst_abs={worst:.3e} range={range:.3e} worst_of_range={:.3e}", left.len(), worst / range);
		return;
	}
	let (name, folder) = (words[1].as_str(), Path::new(&words[2]));
	let bundle = folder.join(format!("{name}.ogdl"));
	if words[0] == "save" {
		let width = row(name, 0).len();
		let mut csv = (0..width).map(|column| format!("p{column}")).collect::<Vec<_>>().join(",") + ",target\n";
		for index in 0..ROWS {
			let values = row(name, index);
			let target = values.iter().enumerate().map(|(column, value)| value * (column as f64 - 3.0)).sum::<f64>() / 64.0;
			writeln!(csv, "{},{target}", values.iter().map(f64::to_string).collect::<Vec<_>>().join(",")).unwrap();
		}
		let source = folder.join(format!("{name}.csv"));
		std::fs::write(&source, csv).unwrap();
		let data = recipe.data(source.to_str().unwrap()).target("target");
		let start = recipe.model();
		let model = match name {
			"conv" => start.conv(8, 3).fp(32).relu().last().layer(1).fp(32),
			"attention" => start.conv(8, 1).fp(32).attn(2).fp(32).last().layer(1).fp(32),
			"delta" => start.conv(32, 1).fp(32).delta(1, 2).fp(32).keys(1, 32).values(32).delta_activations(Activation::Silu, Activation::Sigmoid).last().layer(1).fp(32),
			"dconv" => start.conv(8, 1).fp(32).dconv(3).fp(32).last().layer(1).fp(32),
			"ngram" => start.layer(4).fp(32).layer(1).fp(32),
			other => panic!("no model {other}"),
		}.loss(mse);
		let report = recipe.train().seed(17).lr(0.01).epochs(40).save(&bundle).run(&model, &data);
		println!("{name} initial_loss={} final_loss={}", report.initial_loss(), report.final_loss());
		return;
	}
	let mut text = String::new();
	for index in 0..ROWS { for value in recipe.predict(&bundle, &row(name, index)) { writeln!(text, "{:016x}", value.to_bits()).unwrap(); } }
	std::fs::write(&words[3], text).unwrap();
}
