fn main() {
	let args = std::env::args().collect::<Vec<_>>();
	let file = recipe::Gguf::open(std::path::Path::new(&args[1])).unwrap();
	for name in &args[2..] {
		let tensor = file.tensor(name).unwrap().clone();
		let row = file.row(&tensor, 0).unwrap();
		println!("{name} kind={} host_row0[0..16]={:?}", tensor.kind, &row[..16]);
	}
}
