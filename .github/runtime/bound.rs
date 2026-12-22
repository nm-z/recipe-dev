//! Issue #674: models bound to a file, an embedding with an output head, and the same with attention between them.
use recipe::*;
use std::fmt::Write as _;
use std::path::Path;

include!("fixture.rs");

fn main() {
	let words = std::env::args().skip(1).collect::<Vec<_>>();
	let checkpoint = Path::new(&words[1]).with_extension("gguf");
	write_stepper_checkpoint(&checkpoint, 160, 0.5, 0.25);
	let data = recipe.data(checkpoint.to_str().unwrap());
	let stream = recipe.model().no(bias).embed(2, 1).fp(64);
	let model = if words[0] == "embed" { stream.layer(2).fp(64) } else { stream.res([attn(1).fp(64)]).fp(64).layer(2).fp(64) };
	let report = recipe.infer().run(&model, &data);
	let mut text = String::new();
	for id in &report.output_ids { writeln!(text, "{id:016x}").unwrap(); }
	for value in &report.logits { writeln!(text, "{:016x}", value.to_bits()).unwrap(); }
	println!("prompt {:?} output {:?} logits {}", report.input_ids, report.output_ids, report.logits.len());
	std::fs::write(&words[1], text).unwrap();
}
