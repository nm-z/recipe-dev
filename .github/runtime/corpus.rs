//! One corpus model on one device: the greedy decode that `corpus.sh` holds against llama.cpp, and the predicted and
//! measured time of every node. The file describes the whole model, so no line here names an architecture.
//! Environment: RECIPE_CORPUS_GGUF, RECIPE_CORPUS_STEPS, and RECIPE_CORPUS_NODES, the file that receives the node table.
use recipe::*;
use std::collections::BTreeMap;
use std::io::Write;

fn environment(name: &str) -> String {
	std::env::var(name).unwrap_or_else(|_| panic!("{name} is absent"))
}

fn main() {
	let path = environment("RECIPE_CORPUS_GGUF");
	let steps = environment("RECIPE_CORPUS_STEPS").parse().expect("RECIPE_CORPUS_STEPS must be a number");
	let file = recipe.gguf(&path);
	let bound = file.model();
	let data = recipe.data(path.as_str());
	let report = recipe.infer().tokens(steps).run(bound.model(), &data);
	println!("recipe input ids {:?}", report.input_ids);
	println!("speed\tprompt {:.2} tokens/s\tgeneration {:.2} tokens/s\tout {}\tpeak resident bytes {}", report.pp(), report.tg(), report.out,
		report.peak_resident_bytes.map_or_else(|| "unknown".to_owned(), |bytes| bytes.to_string()));

	let mut table = std::fs::File::create(environment("RECIPE_CORPUS_NODES")).expect("cannot create the node table");
	writeln!(table, "device\tnode\tblock\tkind\top\toperations\tbytes\tpredicted seconds\tmeasured seconds\tforwards").expect("cannot write the node table");
	let mut kinds = BTreeMap::<(String, String), (usize, usize, f64, f64)>::new();
	for timing in &report.timings {
		let predicted = timing.predicted_seconds.map_or_else(|| "none".to_owned(), |seconds| format!("{seconds:.9}"));
		writeln!(table, "{}\t{}\t{}\t{}\t{}\t{}\t{}\t{predicted}\t{:.9}\t{}", timing.device, timing.node, timing.block, timing.kind, timing.op, timing.operations, timing.bytes,
			timing.measured_seconds, timing.forwards).expect("cannot write the node table");
		let sum = kinds.entry((timing.kind.to_string(), timing.op.to_string())).or_default();
		sum.0 += 1;
		sum.1 += usize::from(timing.predicted_seconds.is_none());
		sum.2 += timing.predicted_seconds.unwrap_or(0.0);
		sum.3 += timing.measured_seconds;
	}
	println!("nodes\tkind\top\twithout a prediction\tpredicted s\tmeasured s");
	for ((kind, op), (nodes, missing, predicted, measured)) in kinds {
		println!("{nodes}\t{kind}\t{op}\t{missing}\t{predicted:.4}\t{measured:.4}");
	}
	let gaps = report.gaps(2.0);
	println!("nodes over twice their prediction: {} of {}", gaps.len(), report.timings.len());
}
