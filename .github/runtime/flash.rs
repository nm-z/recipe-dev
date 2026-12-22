//! Derives the parts of the Flash-Next graph for the dies of a costs file. The
//! weights of the file may be holes: a derivation reads their sizes alone.
use recipe::*;
#[path = "../../qwen4exp.rs"]
#[allow(dead_code)]
mod graph;
fn main() {
	let arguments = std::env::args().skip(1).collect::<Vec<_>>();
	let costs: DieCosts = std::fs::read_to_string(&arguments[1]).unwrap().parse().unwrap();
	let data = recipe.data(arguments[0].as_str());
	let started = std::time::Instant::now();
	let plan = recipe.infer().derive(&graph::model(), &data, 128, &costs);
	let seconds = started.elapsed().as_secs_f64();
	let tables = (0..plan.dies.len()).map(|die| plan.nodes(die)).collect::<Vec<_>>();
	let held = tables.iter().map(|table| table.lines().skip(1).map(|line| line.split('\t').nth(12).unwrap().parse::<u64>().unwrap()).sum::<u64>()).collect::<Vec<_>>();
	let sent = tables.iter().map(|table| table.lines().filter(|line| line.split('\t').nth(1) == Some("Send")).count()).collect::<Vec<_>>();
	for (die, table) in tables.iter().enumerate() { std::fs::write(format!("{}.die{die}.tsv", arguments[2]), table).unwrap(); }
	println!("derived {} dies={} window_us={:.3} replayed_us={:.3} nodes={:?} sends={sent:?} weight_bytes={held:?} derivation_seconds={seconds:.1}",
		arguments[2], plan.dies.join("."), plan.derived * 1e6, plan.replayed * 1e6, tables.iter().map(|table| table.lines().count() - 1).collect::<Vec<_>>());
	let status = std::fs::read_to_string("/proc/self/status").unwrap_or_default();
	if let Some(line) = status.lines().find(|line| line.starts_with("VmHWM")) { println!("{line}"); }
}
