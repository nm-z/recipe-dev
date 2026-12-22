//! Issue #674: the decode state of one placement, a process for each cut of the blocks.
//! rx OUT CUT...	place the stepper model with this cut, step from eight prefills, write the logits of every position
//! rx compare A B	compare two such files
use recipe::*;
use std::path::Path;

include!("fixture.rs");

fn main() {
	let words = std::env::args().skip(1).collect::<Vec<_>>();
	if words[0] == "compare" {
		let read = |path: &str| std::fs::read(path).unwrap().chunks_exact(8).map(|bytes| f64::from_le_bytes(bytes.try_into().unwrap())).collect::<Vec<_>>();
		let (left, right) = (read(&words[1]), read(&words[2]));
		assert_eq!(left.len(), right.len());
		let range = left.iter().copied().fold(f64::NEG_INFINITY, f64::max) - left.iter().copied().fold(f64::INFINITY, f64::min);
		let worst = left.iter().zip(&right).map(|(a, b)| (a - b).abs()).fold(0.0, f64::max);
		println!("compare {} {} logits={} bits_equal={} worst_of_range={:.3e}", words[1], words[2], left.len(), prediction_bits(&left) == prediction_bits(&right), worst / range);
		return;
	}
	let cut = words[1..].iter().map(|word| word.parse::<usize>().unwrap()).collect::<Vec<_>>();
	let checkpoint = Path::new(&words[0]).with_extension("gguf");
	write_stepper_checkpoint(&checkpoint, 160, 0.5, 0.25);
	let file = recipe.gguf(checkpoint.to_str().unwrap());
	let ids = stepper_ids();
	let placed = file.place(&stepper_model(&file, 64), ids.len(), &cut);
	let whole = (1..=ids.len()).map(|length| placed.prefill(&ids[..length])).collect::<Vec<_>>();
	let (mut steps, mut differ, mut worst) = (0, 0, 0.0_f64);
	for split in [1usize, 2, 4, 8, 16, 32, 64, 128] {
		placed.prefill(&ids[..split]);
		for position in split..ids.len() {
			let logits = placed.step(ids[position]);
			steps += 1;
			if prediction_bits(&logits) != prediction_bits(&whole[position]) {
				differ += 1;
				worst = logits.iter().zip(&whole[position]).map(|(a, b)| (a - b).abs()).fold(worst, f64::max);
			}
		}
	}
	let devices = placed.memory().iter().map(|part| part.device.clone()).collect::<Vec<_>>();
	std::fs::write(&words[0], whole.iter().flatten().flat_map(|value| value.to_le_bytes()).collect::<Vec<_>>()).unwrap();
	println!("placement devices={devices:?} cut={:?} steps={steps} steps_with_other_bits={differ} worst_abs={worst:.3e}", placed.split());
}
