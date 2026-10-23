use std::{fs, path::{Path, PathBuf}, process::Command};

struct Checks {
	binary: PathBuf,
	root: PathBuf,
	count: usize,
	rejections: usize,
	mismatches: usize,
}

impl Checks {
	fn run(&mut self, name: &str, kind: &str, shape: &str, reference: &[u8], actual: &[u8], expected: i32) {
		let root = self.root.join(name);
		fs::create_dir_all(&root).unwrap();
		fs::write(root.join("shape.txt"), shape).unwrap();
		fs::write(root.join("recipe-output.bin"), reference).unwrap();
		fs::write(root.join("assembly-output.bin"), actual).unwrap();
		let output = Command::new(&self.binary).arg(kind).arg(&root).output().unwrap();
		fs::write(root.join("stdout.log"), &output.stdout).unwrap();
		fs::write(root.join("stderr.log"), &output.stderr).unwrap();
		let code = output.status.code().unwrap();
		fs::write(root.join("exit.txt"), format!("{code}\n")).unwrap();
		assert_eq!(code, expected, "case={name}, stdout={}, stderr={}", String::from_utf8_lossy(&output.stdout), String::from_utf8_lossy(&output.stderr));
		self.count += 1;
		self.rejections += usize::from(expected == 2);
		self.mismatches += usize::from(expected == 1);
		println!("case={name} expected_exit={expected} actual_exit={code}");
	}
}

fn floats(values: &[f32]) -> Vec<u8> {
	values.iter().flat_map(|value| value.to_bits().to_le_bytes()).collect()
}

fn main() {
	let args: Vec<_> = std::env::args().collect();
	assert_eq!(args.len(), 3);
	let mut checks = Checks { binary: fs::canonicalize(&args[1]).unwrap(), root: Path::new(&args[2]).to_path_buf(), count: 0, rejections: 0, mismatches: 0 };
	let valid = floats(&[1.0, -2.0, 3.0, 0.0, -0.5, 8.0, 0.25]);
	for kind in ["f32", "q8", "q4", "q6", "iq1", "iq2", "iq4", "q5", "q3", "f16", "bf16"] {
		checks.run(&format!("valid-{kind}"), kind, "7 256\n", &valid, &valid, 0);
		checks.run(&format!("empty-{kind}"), kind, "7 256\n", &[], &[], 2);
		checks.run(&format!("short-{kind}"), kind, "7 256\n", &valid[..4], &valid[..4], 2);
	}
	for (name, count) in [("one", 1), ("six", 6), ("eight", 8)] {
		let bytes = floats(&vec![1.0; count]);
		checks.run(&format!("length-both-{name}"), "q6", "7 256\n", &bytes, &bytes, 2);
		checks.run(&format!("length-reference-{name}"), "q6", "7 256\n", &bytes, &valid, 2);
		checks.run(&format!("length-assembly-{name}"), "q6", "7 256\n", &valid, &bytes, 2);
	}
	for length in [1, 3, 27, 29, 31] {
		let bytes = vec![0; length];
		checks.run(&format!("malformed-both-{length}"), "q5", "7 256\n", &bytes, &bytes, 2);
		checks.run(&format!("malformed-reference-{length}"), "q5", "7 256\n", &bytes, &valid, 2);
		checks.run(&format!("malformed-assembly-{length}"), "q5", "7 256\n", &valid, &bytes, 2);
	}
	for (index, kind) in ["", "unknown", "Q6", "q4_k", "f32x", "fp16"].into_iter().enumerate() {
		checks.run(&format!("invalid-format-{index}"), kind, "7 256\n", &valid, &valid, 2);
	}
	for (index, shape) in ["", "7", "7 256 1", "seven 256", "7 abc", "-7 256", "+7 256", "0 256", "7 0", "4294967296 256", "7 4294967296"].into_iter().enumerate() {
		checks.run(&format!("invalid-shape-{index}"), "q3", shape, &valid, &valid, 2);
	}
	let one = floats(&[1.0]);
	let one_ulp = floats(&[f32::from_bits(1.0f32.to_bits() + 1)]);
	let eight_ulps = floats(&[f32::from_bits(1.0f32.to_bits() + 8)]);
	let nine_ulps = floats(&[f32::from_bits(1.0f32.to_bits() + 9)]);
	checks.run("f32-one-ulp", "f32", "1 1\n", &one, &one_ulp, 1);
	for kind in ["q8", "q4", "q6", "iq1", "iq2", "iq4", "q5", "q3", "f16", "bf16"] {
		checks.run(&format!("relative-pass-{kind}"), kind, "1 1\n", &one, &eight_ulps, 0);
		checks.run(&format!("relative-fail-{kind}"), kind, "1 1\n", &one, &nine_ulps, 1);
	}
	checks.run("zero-nonzero", "q6", "1 1\n", &floats(&[0.0]), &floats(&[f32::from_bits(1)]), 1);
	checks.run("zero-negative-zero-quant", "q6", "1 1\n", &floats(&[0.0]), &floats(&[-0.0]), 0);
	checks.run("zero-negative-zero-f32", "f32", "1 1\n", &floats(&[0.0]), &floats(&[-0.0]), 1);
	checks.run("nonfinite-nan", "q6", "1 1\n", &floats(&[f32::NAN]), &floats(&[f32::NAN]), 1);
	checks.run("nonfinite-infinity", "f16", "1 1\n", &floats(&[f32::INFINITY]), &floats(&[f32::INFINITY]), 1);
	checks.run("nonfinite-actual", "bf16", "1 1\n", &one, &floats(&[f32::INFINITY]), 1);
	println!("checks={} rejected_inputs={} numerical_mismatches={} failed_checks=0 formats=11", checks.count, checks.rejections, checks.mismatches);
}
