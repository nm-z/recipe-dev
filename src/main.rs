fn main() {
	match std::env::args().nth(1).as_deref() {
		Some("ir") => print!("{}", recipe::MtpBatch::ir()),
		_ => print!("{}", recipe::MtpBatch::ptx().expect("MTP PTX")),
	}
}
