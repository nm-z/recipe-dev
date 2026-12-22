#!/usr/bin/env bash
# Verifies the file's canonical model on token windows from README.md. Vocabulary
# targets retain its pretrained output head. MSE is measured over one-hot targets.
# Usage: RECIPE_TRAIN_GGUF=/path/model.gguf RECIPE_TRAIN_DEVICE=cpu .github/runtime/train-check.sh
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
recipe=${RECIPE_BIN:-$root/target/release/recipe}
device=${RECIPE_TRAIN_DEVICE:-cpu}
gguf=${RECIPE_TRAIN_GGUF:?RECIPE_TRAIN_GGUF must name a GGUF file}
work=${RECIPE_TRAIN_WORK:-$(mktemp -d)}
mkdir -p "$work"
export RECIPE_TRAIN_GGUF="$gguf" RECIPE_TRAIN_WORK="$work" RECIPE_TRAIN_ROOT="$root"

script="$work/train.rs"
cat > "$script" <<'RECIPE'
use recipe::*;
use recipe::log::{epoch, loss};
use std::io::Write;

fn match_row(row: usize, distances: &[Vec<f64>], seen: &mut [bool], owner: &mut [Option<usize>], tolerance: f64) -> bool {
	for (reference, distance) in distances[row].iter().enumerate() {
		if *distance >= tolerance || seen[reference] { continue; }
		seen[reference] = true;
		let previous = owner[reference];
		if previous.is_none_or(|previous| match_row(previous, distances, seen, owner, tolerance)) {
			owner[reference] = Some(row);
			return true;
		}
	}
	false
}

fn main() {
	let path = std::env::var("RECIPE_TRAIN_GGUF").unwrap();
	let work = std::env::var("RECIPE_TRAIN_WORK").unwrap();
	std::fs::create_dir_all(&work).unwrap();
	let file = recipe.gguf(&path);
	let bound = file.model();
	let model = bound.model();
	let vocabulary = bound.vocabulary();
	let root = std::env::var("RECIPE_TRAIN_ROOT").unwrap();
	let text = std::fs::read_to_string(format!("{root}/README.md")).unwrap();
	let ids = file.tokenizer().encode(&text);
	let pairs = ids.windows(3).take(16).collect::<Vec<_>>();
	assert_eq!(pairs.len(), 16);
	let columns = (0..vocabulary).map(|id| format!("next_{id}")).collect::<Vec<_>>();
	let table = format!("{work}/rows.csv");
	let mut rows = std::fs::File::create(&table).unwrap();
	writeln!(rows, "token_0,token_1,{}", columns.join(",")).unwrap();
	let inference_data = recipe.data(path.as_str());
	let placed = recipe.infer().place(model, &inference_data, 2, &[]);
	let mut reference = Vec::new();
	let mut expected_loss = 0.0;
	for pair in &pairs {
		write!(rows, "{},{}", pair[0], pair[1]).unwrap();
		for id in 0..vocabulary {
			write!(rows, ",{}", usize::from(id == pair[2] as usize)).unwrap();
		}
		writeln!(rows).unwrap();
		let logits = placed.prefill(&pair[..2]);
		assert_eq!(logits.len(), vocabulary);
		for (id, value) in logits.iter().enumerate() {
			expected_loss += (value - f64::from(u8::from(id == pair[2] as usize))).powi(2);
		}
		reference.extend(logits);
	}
	drop(rows);
	drop(placed);
	expected_loss /= reference.len() as f64;
	let data = recipe.data([path.clone(), table]).target(columns);
	for line in model.binding(&data).unwrap().listing() {
		println!("binding {line}");
	}
	let reference = reference.chunks_exact(vocabulary).collect::<Vec<_>>();
	let minimum = reference.iter().flat_map(|row| row.iter()).copied().fold(f64::INFINITY, f64::min);
	let maximum = reference.iter().flat_map(|row| row.iter()).copied().fold(f64::NEG_INFINITY, f64::max);
	for (label, definition, tolerance) in [("canonical", model.clone(), 0.001 * (maximum - minimum)), ("integer fp32 fallback", model.int(8), 0.05 * (maximum - minimum))] {
		let trained = recipe.train().lr(0.0001).stop(0.0).epochs(4).log([epoch, loss]).run(&definition, &data);
		assert_eq!(trained.rows, pairs.len());
		assert_eq!(trained.loss.len(), 4);
		assert_eq!(trained.initial_predictions().len(), pairs.len() * vocabulary, "training must retain the vocabulary head");
		let distances = trained.initial_predictions().chunks_exact(vocabulary).map(|initial| reference.iter().map(|expected| {
			initial.iter().zip(*expected).map(|(left, right)| (left - right).abs()).fold(0.0_f64, f64::max)
		}).collect::<Vec<_>>()).collect::<Vec<_>>();
		let mut owner = vec![None; pairs.len()];
		for row in 0..pairs.len() {
			assert!(match_row(row, &distances, &mut vec![false; pairs.len()], &mut owner, tolerance),
				"{label}: no one-to-one pretrained logit match for row {row}, nearest reference {} logits away, tolerance {tolerance}", distances[row].iter().copied().fold(f64::INFINITY, f64::min));
		}
		let error = owner.iter().enumerate().map(|(reference, row)| distances[row.unwrap()][reference]).fold(0.0_f64, f64::max);
		let loss_tolerance = if label == "canonical" { 0.001 } else { 0.05 };
		assert!((trained.itl.loss - expected_loss).abs() < loss_tolerance * expected_loss, "initial loss differs from inference");
		assert!(trained.fnl.loss.is_finite() && trained.fnl.loss < trained.itl.loss);
		assert!(trained.fnl.loss < trained.loss[0][0], "loss must fall after the first epoch");
		assert!(trained.initial_predictions().iter().zip(trained.predictions()).any(|(left, right)| left.to_bits() != right.to_bits()),
			"the update must change predictions");
		println!("{label}: pretrained MSE {expected_loss:.9}, initial MSE {:.9}, first-epoch MSE {:.9}, final MSE {:.9}, maximum logit error {error:.9}",
			trained.itl.loss, trained.loss[0][0], trained.fnl.loss);
	}
	println!("train-check passed: pretrained vocabulary logits agree, updates change predictions, and loss decreases");
}
RECIPE

for run in 1 2; do
	code=0
	(
		cd "$work"
		if [ "$device" = cpu ]; then export RECIPE_FORCE_CPU=1; else unset RECIPE_FORCE_CPU; fi
		"$recipe" run "$script" --device "$device" --cfg stored
	) > "$work/run-$run.log" 2>&1 || code=$?
	if [ "$code" != 0 ]; then
		tail -n 20 "$work/run-$run.log" >&2
		echo "training ended with $code after the lines above, 137 is a kill for memory; $(awk '/^MemTotal|^MemAvailable/ { printf "%s %d MB  ", $1, $2 / 1024 }' /proc/meminfo)" >&2
		exit 1
	fi
	grep -E '^(canonical:|integer fp32 fallback:|train-check passed:)' "$work/run-$run.log"
	grep -q '^train-check passed:' "$work/run-$run.log"
done
