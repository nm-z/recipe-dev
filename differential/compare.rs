use std::{fs, path::Path};

fn dimensions(root: &Path) -> Result<(u32, u32), String> {
	let path = root.join("shape.txt");
	let text = fs::read_to_string(&path).map_err(|error| format!("{}: {error}", path.display()))?;
	let fields: Vec<_> = text.split_whitespace().collect();
	if fields.len() != 2 {
		return Err(format!("{}: expected two dimensions, found {}", path.display(), fields.len()));
	}
	let parse = |field: &str| -> Result<u32, String> {
		if !field.bytes().all(|byte| byte.is_ascii_digit()) {
			return Err(format!("{}: invalid dimension {field:?}", path.display()));
		}
		let value = field.parse::<u32>().map_err(|_| format!("{}: dimension exceeds u32: {field}", path.display()))?;
		if value == 0 {
			return Err(format!("{}: dimensions must be positive", path.display()));
		}
		Ok(value)
	};
	Ok((parse(fields[0])?, parse(fields[1])?))
}

fn values(path: &Path, rows: u32) -> Result<Vec<f32>, String> {
	let bytes = fs::read(path).map_err(|error| format!("{}: {error}", path.display()))?;
	let expected = usize::try_from(rows).ok().and_then(|count| count.checked_mul(4)).ok_or_else(|| "output byte count exceeds usize".to_string())?;
	if bytes.len() != expected {
		return Err(format!("{}: expected {expected} bytes for {rows} rows, found {}", path.display(), bytes.len()));
	}
	Ok(bytes.chunks_exact(4).map(|bytes| f32::from_le_bytes(bytes.try_into().unwrap())).collect())
}

fn compare(kind: &str, root: &Path) -> Result<i32, String> {
	if !matches!(kind, "f32" | "q8" | "q4" | "q6" | "iq1" | "iq2" | "iq4" | "q5" | "q3" | "f16" | "bf16") {
		return Err(format!("unsupported format {kind:?}"));
	}
	let (rows, cols) = dimensions(root)?;
	let reference = values(&root.join("recipe-output.bin"), rows)?;
	let actual = values(&root.join("assembly-output.bin"), rows)?;
	let mut bad = 0;
	let mut bit_bad = 0;
	let mut zero_bad = 0;
	let mut nonfinite_bad = 0;
	let mut max_relative = 0f64;
	for (index, (&r, &a)) in reference.iter().zip(&actual).enumerate() {
		let bits = r.to_bits() != a.to_bits();
		bit_bad += usize::from(bits);
		let error = (a as f64 - r as f64).abs();
		let nonfinite = !r.is_finite() || !a.is_finite();
		let zero = r == 0.0 && a != 0.0;
		zero_bad += usize::from(zero);
		nonfinite_bad += usize::from(nonfinite);
		let relative = if r == 0.0 { 0.0 } else { error / (r as f64).abs() };
		if relative.is_finite() {
			max_relative = max_relative.max(relative);
		}
		let mismatch = if kind == "f32" { bits } else { nonfinite || zero || relative > 1e-6 };
		if mismatch {
			bad += 1;
			println!("index={index} reference={r:.9e} actual={a:.9e} reference_bits={:08x} actual_bits={:08x} relative_error={relative:.9e}", r.to_bits(), a.to_bits());
		}
	}
	println!(
		"format={kind} rows={rows} cols={cols} values={} mismatches={bad} bit_mismatches={bit_bad} \
		zero_reference_mismatches={zero_bad} nonfinite_mismatches={nonfinite_bad} max_relative_error={max_relative:.9e}",
		reference.len()
	);
	Ok(i32::from(bad != 0))
}

fn main() {
	let args: Vec<_> = std::env::args().collect();
	let result = if args.len() == 3 { compare(&args[1], Path::new(&args[2])) } else { Err("usage: compare FORMAT CASE_DIRECTORY".to_string()) };
	match result {
		Ok(code) => std::process::exit(code),
		Err(error) => {
			eprintln!("comparison rejected: {error}");
			std::process::exit(2);
		}
	}
}
