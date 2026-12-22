use recipe::*;

// A greedy decode after a prompt of 64 positions. RECIPE_REFERENCE_WRITE names the file that receives every logit.
fn main() {
	let model_path = std::env::var("MODEL").expect("MODEL names the checkpoint");
	let step_count = std::env::var("STEPS").expect("STEPS counts the tokens").parse::<usize>().expect("STEPS is a number");
	// "The capital of France is", again and again.
	let prompt_list = [785_u32, 6722, 315, 9625, 374].into_iter().cycle().take(64).collect::<Vec<_>>();
	let bound = recipe.gguf(&model_path).model();
	let data = recipe.data(model_path.as_str());
	let report = recipe.infer().prompt_ids(prompt_list).tokens(step_count).run(bound.model(), &data);
	println!("ids {:?}", report.output_ids);
	println!("steps_per_second {:.3}", report.tg());
}
