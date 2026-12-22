//! Decodes a fixed set of prompts with a model alone and with its draft head.
//! GGUF names the model, MTP the head, OUT a folder, BUDGET the ids of a reply.
use recipe::*;
use std::fmt::Write;

const PROMPTS: [&str; 6] = [
	"What is the capital of France? Answer in one sentence.",
	"Write a C function that reverses a singly linked list in place.",
	"List the first twelve prime numbers, separated by commas.",
	"Translate to German: The train to Hamburg leaves at nine and arrives at noon.",
	"Explain in three sentences why the sky is blue.",
	"Return a JSON object with the keys name, age and city for a person you make up.",
];

fn main() {
	let get = |key: &str| std::env::var(key).unwrap_or_else(|_| panic!("{key} is absent"));
	let (path, head, out, budget) = (get("GGUF"), get("MTP"), get("OUT"), get("BUDGET").parse::<usize>().unwrap());
	let data = recipe.data(path.as_str());
	let file = recipe.gguf(&path);
	let coder = file.tokenizer();
	let stop = coder.stop_ids();
	// The turn this family's template renders without thinking, spelled out: the template itself uses macros.
	let prompts = PROMPTS.map(|text| coder.encode(&format!("<|im_start|>user\n{text}<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n")));
	let text = |ids: &[u32]| ids.iter().map(u32::to_string).collect::<Vec<_>>().join(",");
	std::fs::write(format!("{out}/prompts"), prompts.iter().map(|ids| text(ids) + "\n").collect::<String>()).unwrap();
	let bound = file.model();
	println!("blocks {} unread {}", bound.blocks(), bound.plan().unread().len());
	let run = |label: &str, placed: &Placed| {
		let mut table = String::new();
		let replies = prompts.iter().map(|prompt| {
			placed.clear();
			let reply = placed.decode(prompt, &mut recipe.sampler().temperature(0.0), &stop, budget);
			let new = &reply.ids[prompt.len()..];
			writeln!(table, "{label}\t{}\t{}\t{:.3}\t{:.3}\t{:.3}\t{}\t{}\t{}", prompt.len(), new.len(), reply.prefill_seconds, reply.generation_seconds, new.len() as f64 / reply.generation_seconds, reply.mtp.drafted, reply.mtp.accepted, reply.mtp.verifications).unwrap();
			println!("{label}: {:?}", coder.decode(new));
			reply
		}).collect::<Vec<_>>();
		print!("{table}");
		std::fs::write(format!("{out}/{label}.tsv"), &table).unwrap();
		std::fs::write(format!("{out}/{label}.ids"), replies.iter().zip(&prompts).map(|(reply, prompt)| text(&reply.ids[prompt.len()..]) + "\n").collect::<String>()).unwrap();
		replies
	};
	let plain = run("plain", &recipe.infer().place(bound.model(), &data, 1024, &[]));
	let drafted = run("drafted", &recipe.infer().mtp(&head).place(bound.model(), &data, 1024, &[]));
	for (index, (plain, drafted)) in plain.iter().zip(&drafted).enumerate() {
		let same = plain.ids.iter().zip(&drafted.ids).take_while(|(left, right)| left == right).count();
		let (low, high) = plain.logits.iter().fold((f64::MAX, f64::MIN), |(low, high), value| (low.min(*value), high.max(*value)));
		let worst = plain.logits.iter().zip(&drafted.logits).map(|(left, right)| (left - right).abs()).fold(0.0, f64::max);
		println!("compare {index}: ids_equal={} first_difference={same} of {} last_logits_worst={worst:.6} of_range={:.6}", plain.ids == drafted.ids, plain.ids.len(), worst / (high - low));
	}
}
