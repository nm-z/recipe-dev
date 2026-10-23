use std::{fs, path::Path, process::Command};

fn hash(path: &Path) -> String {
	let output = Command::new("sha256sum").arg(path).output().unwrap();
	assert!(output.status.success());
	String::from_utf8(output.stdout).unwrap().split_whitespace().next().unwrap().to_string()
}

fn main() {
	let root = Path::new("/home/nate/codex/asm-port/recipe-exch/differential");
	let packet = root.join("ordered-unroll");
	for (format, issue) in [("q6", 43), ("iq2", 44)] {
		let mut intervals = [0u128; 2];
		let mut rates = [0f64; 4];
		for (index, candidate) in ["ordered-quant", "ordered-unroll", "ordered-unroll", "ordered-quant"].into_iter().enumerate() {
			let case = packet.join(format!("performance-clock/{format}/{}-{candidate}", index + 1));
			let clock = fs::read(case.join("clock.bin")).unwrap();
			assert_eq!(clock.len(), 16);
			let begin = u64::from_le_bytes(clock[..8].try_into().unwrap());
			let end = u64::from_le_bytes(clock[8..].try_into().unwrap());
			let interval = end.checked_sub(begin).unwrap();
			assert!(interval > 0);
			intervals[usize::from(candidate == "ordered-unroll")] += interval as u128;
			rates[index] = 64e9 / interval as f64;
			assert_eq!(fs::read_to_string(case.join("assembly.exit")).unwrap().trim(), "0");
			assert_eq!(fs::read_to_string(case.join("comparison.exit")).unwrap().trim(), "0");
			let comparison = fs::read_to_string(case.join("comparison.log")).unwrap();
			assert!(comparison.contains("rows=1024 cols=1536 values=1024 mismatches=0 bit_mismatches=0"));
			assert!(fs::read_to_string(case.join("assembly.stdout")).unwrap().contains("guard_mismatches=0"));
			assert_eq!(fs::read(case.join("recipe-output.bin")).unwrap(), fs::read(case.join("assembly-output.bin")).unwrap());
		}
		let before = 128e9 / intervals[0] as f64;
		let after = 128e9 / intervals[1] as f64;
		let gain = (after / before - 1.0) * 100.0;
		let source = packet.join(format!("src/ptx_{format}.s"));
		let source_hash = hash(&source);
		let benchmark_hash = hash(&packet.join("bench_clock"));
		let line = format!(
			"{{\"issue\":{issue},\"related_issues\":[31,34,47,55],\"format\":\"{format}\",\"rows\":1024,\"cols\":1536,\"order\":\"ABBA\",\"units_per_run\":64,\
			\"before_rate_per_s\":{before:.9},\"after_rate_per_s\":{after:.9},\"gain_percent\":{gain:.6},\"raw_rates_per_s\":[{:.9},{:.9},{:.9},{:.9}],\
			\"bit_mismatches\":0,\"guard_mismatches\":0,\"comparison_exits\":[0,0,0,0],\"clock\":\"kernel globaltimer; CTA barrier; device atomic min/max\",\
			\"uuid\":\"GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d\",\"lock\":\"/home/nate/codex/asm-port/nv4.lock\",\
			\"source\":\"archy:{}\",\"source_sha256\":\"{source_hash}\",\"benchmark_sha256\":\"{benchmark_hash}\",\
			\"proof_root\":\"archy:{}/performance-clock/{format}\",\"shared_source_changed\":false,\"commits\":0}}",
			rates[0], rates[1], rates[2], rates[3], source.display(), packet.display()
		);
		fs::write(packet.join(format!("rate-{format}.json")), format!("{line}\n")).unwrap();
		println!("{line}");
	}
}
