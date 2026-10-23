fn main() {
	let text = recipe::expert_worker_ptx().expect("worker PTX");
	std::fs::write("/home/nate/claude/transport-scratch/worker.ptx", &text).expect("write worker PTX");
	println!("worker bytes {}", text.len());
}
