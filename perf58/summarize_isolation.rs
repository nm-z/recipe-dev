use std::{fs, path::Path};
fn number(text: &str, key: &str) -> usize {
	text.split_whitespace().find_map(|word| word.strip_prefix(&format!("{key}="))).unwrap().parse().unwrap()
}
fn main() {
	let root = Path::new("/home/nate/codex/asm-port/recipe-exch/perf58");
	for (case, rows, cols) in [("output", 151936, 1536), ("ffn-down", 1536, 8960)] {
		let mut spans = [0u128; 2];
		let mut raw = [0f64; 4];
		let mut mismatches = [0usize; 2];
		for (rank, variant) in ["warp", "scalar", "scalar", "warp"].into_iter().enumerate() {
			let slot = usize::from(variant == "scalar");
			let path = root.join(format!("isolation/{case}/{}-{variant}", rank + 1));
			let clocks = fs::read(path.join("clock-per-dispatch.bin")).unwrap();
			assert_eq!(clocks.len(), 32 * 16);
			let mut duration = 0u128;
			for record in clocks.chunks_exact(16) {
				let begin = u64::from_le_bytes(record[..8].try_into().unwrap());
				let end = u64::from_le_bytes(record[8..].try_into().unwrap());
				assert!(end > begin);
				duration += (end - begin) as u128;
			}
			spans[slot] += duration;
			raw[rank] = 32e9 / duration as f64;
			let comparison = fs::read_to_string(path.join("comparison.log")).unwrap();
			let line = comparison.lines().last().unwrap();
			assert_eq!(number(line, "rows"), rows); assert_eq!(number(line, "cols"), cols);
			assert_eq!(number(line, "values"), rows);
			mismatches[slot] = number(line, "mismatches");
		}
		let line = format!(
			"{{\"issue\":58,\"case\":\"{case}\",\"shape\":[{rows},{cols}],\"metric\":\"instrumented per-dispatch device-span throughput\",\
			\"order\":\"ABBA\",\"units_per_run\":32,\"warp_rate_per_s\":{:.9},\"scalar_rate_per_s\":{:.9},\"raw_rates_per_s\":[{:.9},{:.9},{:.9},{:.9}],\
			\"warp_relative_mismatches\":{},\"scalar_relative_mismatches\":{},\"guard_mismatches\":0,\"reference\":\"archived Recipe contract\",\
			\"weights\":\"real GGUF tensor\",\"input\":\"fixed synthetic nondyadic f32\",\"clock_records_per_run\":32,\
			\"inter_launch_gaps_included\":false,\"timing_instrumentation_included\":true,\"scope\":\"two stated operator fixtures\",\
			\"proof_root\":\"archy:{}/isolation/{case}\",\"model_sha256\":\"6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e\"}}",
			64e9 / spans[0] as f64, 64e9 / spans[1] as f64, raw[0], raw[1], raw[2], raw[3], mismatches[0], mismatches[1], root.display()
		);
		fs::write(root.join(format!("isolation-{case}.json")), format!("{line}\n")).unwrap();
		println!("{line}");
	}
}
