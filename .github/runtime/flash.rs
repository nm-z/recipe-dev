//! Decodes the Flash-Next graph greedily on the selected dies and holds the
//! logits against those of one die. A run on one die comes first and writes them.
use recipe::*;
#[path = "../../qwen4exp.rs"]
#[allow(dead_code)]
mod graph;

fn main() {
	let environment = |name: &str| std::env::var(name).unwrap_or_else(|_| panic!("{name} is absent"));
	let (path, steps) = (environment("GGUF"), environment("FLASH_STEPS").parse::<usize>().expect("FLASH_STEPS is a number"));
	let devices = environment("RECIPE_DEVICE");
	let data = recipe.data(path.as_str());
	let prompt = Gguf::open(std::path::Path::new(&path)).expect("cannot open the model").tokenizer().encode(&environment("FLASH_PROMPT"));
	let started = std::time::Instant::now();
	let placed = recipe.infer().place(&graph::model(), &data, prompt.len() + steps, &[]);
	println!("devices {devices} prompt {prompt:?} placed in {:.1} s", started.elapsed().as_secs_f64());
	for memory in placed.memory() { println!("{memory}"); }
	let started = std::time::Instant::now();
	let mut logits = placed.prefill(&prompt);
	let prefill = started.elapsed().as_secs_f64();
	let (mut ids, mut rows) = (Vec::new(), Vec::new());
	let started = std::time::Instant::now();
	for step in 0..steps {
		rows.push(logits.clone());
		let id = (0..logits.len()).max_by(|left, right| logits[*left].total_cmp(&logits[*right])).expect("no logits") as u32;
		ids.push(id);
		if step + 1 < steps { logits = placed.step(id); }
	}
	let seconds = started.elapsed().as_secs_f64();
	println!("ids {ids:?} prefill {prefill:.3} s steps {seconds:.3} s, {:.3} steps a second", (steps - 1) as f64 / seconds);
	let status = std::fs::read_to_string("/proc/self/status").unwrap_or_default();
	for field in ["VmHWM", "RssAnon", "RssFile"] { if let Some(line) = status.lines().find(|line| line.starts_with(field)) { println!("{line}"); } }
	let reference = format!("{path}.logits");
	if !devices.contains('.') {
		let bytes = ids.iter().flat_map(|id| id.to_le_bytes()).chain(rows.iter().flatten().flat_map(|value| value.to_le_bytes())).collect::<Vec<_>>();
		std::fs::write(reference, bytes).expect("cannot write the logits");
		return;
	}
	let bytes = std::fs::read(reference).expect("cannot read the logits of one die");
	let whole = bytes[4 * steps..].chunks_exact(8).map(|value| f64::from_le_bytes(value.try_into().unwrap())).collect::<Vec<_>>();
	let same = bytes[..4 * steps].chunks_exact(4).zip(&ids).all(|(left, right)| left == right.to_le_bytes());
	let split = rows.concat();
	assert_eq!(whole.len(), split.len());
	let worst = whole.iter().zip(&split).map(|(left, right)| (left - right).abs()).fold(0.0, f64::max);
	let range = whole.iter().copied().fold(f64::MIN, f64::max) - whole.iter().copied().fold(f64::MAX, f64::min);
	println!("devices {devices} ids_equal {same} worst_abs_err {worst:.6} logit_range {range:.6}");
	assert!(same && worst <= 0.1 * range, "{devices} differs from one die");
}
