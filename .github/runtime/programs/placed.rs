//! A process that trains again and again for RUN_SECONDS and names no device. It prints where it ran and when it ended.
use recipe::*;
fn main() {
	let clock = || std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_secs_f64();
	let data = recipe.data("rows.csv").target("target");
	let model = recipe.model().layer(64).fp(32).relu().layer(1).fp(32).loss(mse);
	let seconds: f64 = std::env::var("RUN_SECONDS").unwrap().parse().unwrap();
	let (mut runs, mut began) = (0, None);
	loop {
		let report = recipe.train().seed(17).lr(0.01).epochs(200).run(&model, &data);
		let began = *began.get_or_insert_with(clock);
		runs += 1;
		if clock() - began >= seconds {
			let device = report.memory.first().and_then(|line| line.split_whitespace().next().map(str::to_owned)).unwrap();
			println!("device={device} first_result_at={began:.1} ended_at={:.1} trainings={runs} initial_loss={} final_loss={}", clock(), report.initial_loss(), report.final_loss());
			return;
		}
	}
}
