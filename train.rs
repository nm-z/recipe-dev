use recipe::*;
#[rustfmt::skip]
fn main() {
	let data = recipe.data("/home/nate/codex/flashnext/pr968/single_csv.csv").target(["target"]).split(0.8);
	let model = recipe.model().layer(32).gelu().layer(1).loss(mae);
	recipe.train().epochs(20).run(&model, &data);
}
