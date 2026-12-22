use recipe::*;
use std::time::Instant;
fn main() {
	let arguments = std::env::args().skip(1).collect::<Vec<_>>();
	let bound = Gguf::open(std::path::Path::new("Qwen3-0.6B-Q8_0.gguf")).expect("cannot open the model").model();
	if arguments[0] == "derive" {
		let costs: DieCosts = std::fs::read_to_string(&arguments[1]).unwrap().parse().unwrap();
		let started = Instant::now();
		let plan = bound.derive(256, &costs);
		let seconds = started.elapsed().as_secs_f64();
		let tables = (0..plan.dies.len()).map(|die| plan.nodes(die)).collect::<Vec<_>>();
		for (die, table) in tables.iter().enumerate() { std::fs::write(format!("{}.die{die}.tsv", arguments[2]), table).unwrap(); }
		let nodes = tables.iter().map(|table| table.lines().count() - 1).collect::<Vec<_>>();
		println!("derived {} dies={} window_us={:.3} replayed_us={:.3} nodes={nodes:?} derivation_seconds={seconds:.3}", arguments[2], plan.dies.join("."), plan.derived * 1e6, plan.replayed * 1e6);
		return;
	}
	let started = Instant::now();
	let placed = bound.place(256, &[]);
	let loaded = started.elapsed().as_secs_f64();
	let mut logits = placed.prefill(&[785, 6722, 315, 9625, 374]);
	let (mut ids, mut kept, started) = (Vec::new(), Vec::new(), Instant::now());
	for _ in 0..32 {
		let id = (0..logits.len()).max_by(|a, b| logits[*a].total_cmp(&logits[*b])).unwrap() as u32;
		kept.extend_from_slice(&logits);
		ids.push(id);
		logits = placed.step(id);
	}
	println!("decode {} dies={} moved_bytes={} load_seconds={loaded:.1} token_us={:.0} ids={ids:?}", arguments[1], placed.resident_bytes().len(), placed.moved_bytes(), started.elapsed().as_secs_f64() / 32.0 * 1e6);
	if let Some(reference) = arguments.get(2) {
		let one = std::fs::read(reference).unwrap().chunks_exact(8).map(|value| f64::from_le_bytes(value.try_into().unwrap())).collect::<Vec<_>>();
		let worst = one.iter().zip(&kept).map(|(a, b)| (a - b).abs()).fold(0.0, f64::max);
		let range = one.iter().copied().fold(f64::MIN, f64::max) - one.iter().copied().fold(f64::MAX, f64::min);
		println!("compared {} values={} of {} worst_abs_err={worst:.6} logit_range={range:.3}", arguments[1], kept.len(), one.len());
	} else {
		std::fs::write(&arguments[1], kept.iter().flat_map(|value| value.to_le_bytes()).collect::<Vec<_>>()).unwrap();
	}
}
