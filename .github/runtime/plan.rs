//! Prints the memory one processor die plans for a Flash-Next file, and what the planning itself took.
use recipe::*;
#[path = "../../qwen4exp.rs"]
#[allow(dead_code)]
mod graph;

fn main() {
	let path = std::env::var("GGUF").expect("GGUF is absent");
	let data = recipe.data(path.as_str());
	let model = graph::model();
	for positions in [13, 64, 512] {
		let memory = model.memory(&data, positions).unwrap_or_else(|error| panic!("{error}"));
		println!("positions {positions}: {memory}, bytes: weights {} values {} contexts {} input {} scratch {} total {}", memory.weights, memory.values, memory.contexts, memory.input, memory.scratch, memory.total().expect("no total"));
	}
	let status = std::fs::read_to_string("/proc/self/status").unwrap_or_default();
	for field in ["VmHWM", "RssAnon"] { if let Some(line) = status.lines().find(|line| line.starts_with(field)) { println!("{line}"); } }
}
