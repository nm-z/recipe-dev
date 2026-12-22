use recipe::*;

// Decodes a fixed prompt with a model file's own declaration, so a run under
// RECIPE_TRACE=1 leaves one line per weighted node and one clock line per window.
fn main() {
	let path = std::env::var("RECIPE_INPUT").expect("RECIPE_INPUT names a model file");
	let steps = std::env::var("STEPS").expect("STEPS counts the generated ids").parse::<usize>().expect("STEPS is a number");
	let prompt = (0..33_u32).map(|place| 1000 + 37 * place).collect::<Vec<_>>();
	let bound = recipe.gguf(&path).model();
	let made = bound.decode(64, &[], &prompt, &mut recipe.sampler().temperature(0.0), &[], steps);
	println!("ids {:?}", made.ids);
	println!("prefill {:.3} s, generation {:.3} s", made.prefill_seconds, made.generation_seconds);
}
