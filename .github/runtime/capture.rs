use recipe::*;

// Decodes a fixed prompt with a model file's own declaration and prints every stored sum with its held-out prediction.
fn main() {
	let path = std::env::var("RECIPE_INPUT").expect("RECIPE_INPUT names a model file");
	let bound = recipe.gguf(&path).model();
	let data = recipe.data(path.as_str());
	let prompt = (0..33_u32).map(|place| 1000 + 37 * place).collect::<Vec<_>>();
	let report = recipe.infer().tokens(17).prompt_ids(&prompt).run(bound.model(), &data);
	println!("prompt {:.2} tokens/s, generation {:.2} tokens/s, out {}", report.pp(), report.tg(), report.out);
	for sum in &report.sums {
		println!("sum\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{:.9}", sum.device, sum.node, sum.op, sum.formats, sum.rows, sum.terms, if sum.window { "window" } else { "step" }, sum.predicted_seconds.map_or_else(|| "none".to_owned(), |seconds| format!("{seconds:.9}")), sum.measured_seconds);
	}
	for error in report.format_errors() {
		println!("error\t{}\t{}\t{}\t{}\t{}\t{}\t{}", error.device, error.formats, if error.window { "window" } else { "step" }, error.shapes, error.sums, error.predicted, error.median.map_or_else(|| "none".to_owned(), |median| format!("{:.2}", median * 100.0)));
	}
}
