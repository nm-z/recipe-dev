//! The case of issue 1155: y = 3x + 7 over 128 rows, seed 17, rate 0.5, 400 epochs, the default stop.
use recipe::*;
fn main() {
	let work = std::env::args().nth(1).unwrap();
	let rows = (-64..64).map(|index| f64::from(index) / 8.0).map(|x| format!("{x},{}\n", 3.0 * x + 7.0)).collect::<String>();
	let (path, bundle) = (format!("{work}/linear.csv"), format!("{work}/case.ogdl"));
	std::fs::write(&path, format!("x,target\n{rows}")).unwrap();
	let data = recipe.data(path.as_str()).target("target");
	for (format, model) in [("fp32", recipe.model().layer(1).fp(32)), ("fp16", recipe.model().layer(1).fp(16)), ("bf16", recipe.model().layer(1).bf(16))] {
		let model = model.loss(mse);
		std::fs::remove_file(&bundle).ok();
		let run = recipe.train().seed(17).lr(0.5).epochs(400).save(&bundle).run(&model, &data);
		let stored = std::fs::read_to_string(&bundle).unwrap().lines().find_map(|line| line.trim().strip_prefix("best_loss ")?.split(' ').next()?.parse::<f64>().ok()).unwrap();
		let worst = [-8.0, 0.0, 7.875].map(|x| (recipe.predict(&bundle, &[x])[0] - 3.0 * x - 7.0).abs()).into_iter().fold(0.0f64, f64::max);
		let resumed = recipe.train().seed(17).lr(0.5).epochs(1).resume(&bundle).run(&model, &data).initial_loss();
		println!("case 1155 {format} reported_loss={:.6e} stored_loss={stored:.6e} resumed_loss={resumed:.6e} bundle_error={worst:.6}", run.final_loss());
	}
}
