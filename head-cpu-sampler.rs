use recipe::*;
fn main() {
	let count = 248320_usize;
	let finite = (0..count).map(|id| ((id * 48271) % 2147483647) as f64 / 1000000.0 - 1000.0).collect::<Vec<_>>();
	let previous = (0..64).map(|i| (i * 3571 % count) as u32).collect::<Vec<_>>();
	let mut rows = Vec::new();
	for case in 0..6 {
		let mut logits = finite.clone();
		match case {
			1 => { logits[12] = 9000.0; logits[13] = 9000.0; }
			2 => { logits[0] = -0.0; logits[1] = 0.0; logits.fill(-0.0); logits[1] = 0.0; }
			3 => { logits[0] = f64::from_bits(0x7ff0000000000001); }
			4 => { logits[17] = f64::INFINITY; logits[18] = f64::NEG_INFINITY; }
			_ => {}
		}
		let mut sampler = recipe.sampler().temperature(0.0).repeat(if case == 5 { 1.2 } else { 1.0 }, 64);
		let mut ids = Vec::new();
		let started = std::time::Instant::now();
		for _ in 0..32 { ids.push(sampler.sample(std::hint::black_box(&logits), std::hint::black_box(&previous))); }
		let seconds = started.elapsed().as_secs_f64();
		rows.push(format!("{{\"case\":{case},\"calls\":32,\"seconds\":{seconds:.9},\"ids\":{ids:?}}}"));
	}
	std::fs::write(std::env::var("RESULT").unwrap(), format!("[{}]\n", rows.join(","))).unwrap();
}
