fn row(name: &str, index: usize) -> Vec<f64> {
	let width = if name == "ngram" { 64 } else { 8 };
	(0..width).map(|column| ((index * 7 + column * column * 3 + index * column) % 16) as f64).collect()
}
