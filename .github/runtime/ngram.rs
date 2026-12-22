//! Issue #674: a saved model with the rows of an n-gram table added into its stream.
use recipe::*;
use std::fmt::Write as _;
use std::path::Path;

include!("fixture.rs");
include!("rows.rs");

fn main() {
	let words = std::env::args().skip(1).collect::<Vec<_>>();
	let (name, folder) = (words[1].as_str(), Path::new(&words[2]));
	let checkpoint = folder.join("ngram.gguf");
	write_stepper_checkpoint(&checkpoint, 160, 0.0, 0.0);
	let file = Gguf::open(&checkpoint).expect("cannot open the checkpoint");
	let table = file.ngram();
	let mut text = String::new();
	for index in 0..8 {
		let ids = (0..=index as u32 + 2).map(|position| (position * position / 3) % 2).collect::<Vec<_>>();
		for value in table.infer(folder.join(format!("{name}.ogdl")), &row(name, index), &ids) { writeln!(text, "{:016x}", value.to_bits()).unwrap(); }
	}
	std::fs::write(&words[3], text).unwrap();
}
