//! Ctrl-C during training: `train STOP EPOCHS` saves to the bundle, `resume` prints the loss it holds and the loss it resumes from.
use recipe::*;
fn main() {
	let arguments = std::env::args().skip(1).collect::<Vec<_>>();
	let (work, mode) = (arguments[0].as_str(), arguments[1].as_str());
	let rows = (-64..64).map(|index| f64::from(index) / 8.0).map(|x| format!("{x},{}\n", 3.0 * x + 7.0)).collect::<String>();
	let (path, bundle) = (format!("{work}/linear.csv"), format!("{work}/case.ogdl"));
	std::fs::write(&path, format!("x,target\n{rows}")).unwrap();
	let data = recipe.data(path.as_str()).target("target");
	let model = recipe.model().layer(1).fp(16).loss(mse);
	if mode == "train" {
		let (stop, epochs, rate) = (arguments[2].parse::<f64>().unwrap(), arguments[3].parse::<usize>().unwrap(), arguments[4].parse::<f64>().unwrap());
		std::fs::write(format!("{work}/started"), "").unwrap();
		let run = recipe.train().seed(17).lr(rate).stop(stop).epochs(epochs).save(&bundle).run(&model, &data);
		println!("ended without an interrupt, loss {:.6e}", run.final_loss());
	} else {
		let stored = std::fs::read_to_string(&bundle).unwrap().lines().find_map(|line| line.trim().strip_prefix("best_loss ")?.split(' ').next().map(str::to_owned)).unwrap();
		let resumed = recipe.train().seed(17).lr(0.5).epochs(1).resume(&bundle).run(&model, &data).initial_loss();
		println!("stored_loss={stored} resumed_loss={resumed:e}");
	}
}
