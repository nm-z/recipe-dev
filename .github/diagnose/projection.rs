//! Issue 1141: conv(18, 8) over eight rows of 20 features and the generated 18x13 to 1 projection, REPEAT times.
use recipe::*;
fn main() {
	let work = std::path::PathBuf::from(std::env::args().nth(1).expect("a folder for the rows and the checkpoint"));
	let repeat: usize = std::env::var("REPEAT").ok().and_then(|text| text.parse().ok()).unwrap_or(1);
	let feature = |row: usize, column: usize| ((row * 7 + column * 3) % 11) as f64 / 11.0 - 0.4;
	let mut table = (0..20).map(|column| format!("f{column}")).chain(["target".to_owned()]).collect::<Vec<_>>().join(",");
	for row in 0..8 {
		let values = (0..20).map(|column| feature(row, column)).collect::<Vec<_>>();
		let target = values.iter().enumerate().map(|(column, value)| value * (column % 3) as f64).sum::<f64>() / 20.0;
		table.push('\n');
		table.push_str(&values.iter().chain([&target]).map(|value| format!("{value:.8}")).collect::<Vec<_>>().join(","));
	}
	table.push('\n');
	let rows = work.join("rows.csv");
	std::fs::write(&rows, table).expect("cannot write the rows");
	let data = recipe.data(rows.to_str().unwrap()).target("target");
	let model = recipe.model().conv(18, 8).fp(32).loss(mse);
	let input = (0..20).map(|column| feature(0, column)).collect::<Vec<_>>();
	for run in 0..repeat {
		let bundle = work.join(format!("model-{run}.ogdl"));
		let report = recipe.train().seed(17).lr(0.0005).epochs(16).save(&bundle).run(&model, &data);
		println!("run {run} initial {:.9} final {:.9} predictions {:?}", report.initial_loss(), report.final_loss(), report.predictions());
		println!("run {run} reopened {:?}", recipe.predict(&bundle, &input));
	}
}
