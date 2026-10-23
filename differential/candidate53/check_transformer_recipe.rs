mod transformer_fixture;
use std::{
	ffi::{CStr, c_char, c_void},
	fs,
	path::Path,
};
unsafe extern "C" {
	fn cuda_open(state: *mut u64, ordinal: i32) -> i32;
	fn cuda_compile(out: *mut [usize; 2], ptx: *const u8, name: *const u8) -> i32;
	fn cuda_alloc(out: *mut u64, bytes: usize) -> i32;
	fn cuda_upload(dst: u64, src: *const c_void, bytes: usize) -> i32;
	fn cuda_download(dst: *mut c_void, src: u64, bytes: usize) -> i32;
	fn cuda_launch(kernel: usize, blocks: u32, threads: u32, args: *mut *mut c_void) -> i32;
	fn cuda_sync() -> i32;
	fn cuda_free(buffer: u64) -> i32;
	fn cuda_unload(module: usize) -> i32;
	fn cuda_close(context: usize) -> i32;
	fn ptx_emit_transformer(out: *mut u8, sm: u32) -> usize;
	fn ptx_emit_attention(out: *mut u8, sm: u32) -> usize;
	fn ptx_emit_elementwise(out: *mut u8, sm: u32, name: *const u8, instruction: *const u8) -> usize;
	fn rope_table(cosine: *mut f32, sine: *mut f32, dims: u32, pos: u32, base: f64);
	fn dlopen(name: *const c_char, flags: i32) -> *mut c_void;
	fn dlsym(handle: *mut c_void, name: *const c_char) -> *mut c_void;
	fn dlclose(handle: *mut c_void) -> i32;
}
fn ck(x: i32) {
	assert_eq!(x, 0, "CUDA status");
}
fn arg<T>(x: &mut T) -> *mut c_void {
	(x as *mut T).cast()
}
fn read(p: &Path) -> Vec<f32> {
	let b = fs::read(p).unwrap();
	assert_eq!(b.len() % 4, 0);
	b.chunks_exact(4).map(|b| f32::from_le_bytes(b.try_into().unwrap())).collect()
}
fn write(p: &Path, values: &[f32]) {
	fs::write(p, values.iter().flat_map(|v| v.to_le_bytes()).collect::<Vec<_>>()).unwrap();
}
unsafe fn buffer(v: &[f32]) -> u64 {
	let mut p = 0;
	unsafe {
		ck(cuda_alloc(&mut p, v.len() * 4));
		ck(cuda_upload(p, v.as_ptr().cast(), v.len() * 4));
	}
	p
}
unsafe fn download(p: u64, n: usize) -> Vec<f32> {
	let mut v = vec![0f32; n];
	unsafe {
		ck(cuda_download(v.as_mut_ptr().cast(), p, n * 4));
	}
	v
}
unsafe fn identity() -> i32 {
	unsafe {
		let lib = dlopen(c"libcuda.so.1".as_ptr(), 2);
		assert!(!lib.is_null());
		let init: unsafe extern "C" fn(u32) -> i32 = std::mem::transmute(dlsym(lib, c"cuInit".as_ptr()));
		ck(init(0));
		let count: unsafe extern "C" fn(*mut i32) -> i32 = std::mem::transmute(dlsym(lib, c"cuDeviceGetCount".as_ptr()));
		let get: unsafe extern "C" fn(*mut i32, i32) -> i32 = std::mem::transmute(dlsym(lib, c"cuDeviceGet".as_ptr()));
		let uuid: unsafe extern "C" fn(*mut u8, i32) -> i32 = std::mem::transmute(dlsym(lib, c"cuDeviceGetUuid".as_ptr()));
		let expected = std::env::var("EXPECTED_GPU_UUID").unwrap().trim_start_matches("GPU-").replace('-', "");
		let mut n = 0;
		ck(count(&mut n));
		let mut selected = None;
		for ordinal in 0..n {
			let mut device = 0;
			ck(get(&mut device, ordinal));
			let mut bytes = [0; 16];
			ck(uuid(bytes.as_mut_ptr(), device));
			let actual = bytes.iter().map(|b| format!("{b:02x}")).collect::<String>();
			if actual == expected {
				selected = Some(ordinal);
				println!(
					"device=nv4 visible_ordinal={ordinal} driver_device={device} uuid={actual} CUDA_DEVICE_ORDER={} CUDA_VISIBLE_DEVICES={}",
					std::env::var("CUDA_DEVICE_ORDER").unwrap(),
					std::env::var("CUDA_VISIBLE_DEVICES").unwrap_or_else(|_| "unset".to_string())
				);
			}
		}
		ck(dlclose(lib));
		selected.unwrap()
	}
}
fn rows(line: &str, channels: usize, tokens: usize) -> Vec<f32> {
	let mut values = vec![0f32; channels * tokens];
	for t in 0..tokens {
		let marker = format!(" row {t} [");
		let start = line.find(&marker).unwrap() + marker.len();
		let end = line[start..].find(']').unwrap() + start;
		let row: Vec<f32> = line[start..end].split(',').map(|s| s.trim().parse::<f64>().unwrap() as f32).collect();
		assert_eq!(row.len(), channels);
		for c in 0..channels {
			values[c * tokens + t] = row[c];
		}
	}
	values
}
fn bit_mismatches(a: &[f32], b: &[f32]) -> usize {
	assert_eq!(a.len(), b.len());
	a.iter().zip(b).filter(|(a, b)| a.to_bits() != b.to_bits()).count()
}
fn compare(path: &Path, label: &str, actual: &[f32], reference: &[f32], guards: usize, uploads: usize) -> usize {
	assert_eq!(actual.len(), reference.len());
	let mut bits = 0;
	let mut relative_bad = 0;
	let mut max_relative = 0f64;
	let mut max_absolute = 0f64;
	let mut csv = String::from("index,actual_bits,Recipe_bits,actual,Recipe,absolute_error,relative_error\n");
	for (i, (&a, &r)) in actual.iter().zip(reference).enumerate() {
		let absolute = (a as f64 - r as f64).abs();
		let relative = if a == r {
			0.0
		} else if r == 0.0 {
			f64::INFINITY
		} else {
			absolute / (r as f64).abs()
		};
		if a.to_bits() != r.to_bits() {
			bits += 1;
			csv.push_str(&format!("{i},{:08x},{:08x},{a:.9e},{r:.9e},{absolute:.12e},{relative:.12e}\n", a.to_bits(), r.to_bits()));
		}
		relative_bad += usize::from(!a.is_finite() || !r.is_finite() || relative > 1e-6);
		max_relative = max_relative.max(relative);
		max_absolute = max_absolute.max(absolute);
	}
	fs::write(path.join(format!("{label}-differences.csv")), csv).unwrap();
	write(&path.join(format!("{label}-assembly.bin")), actual);
	write(&path.join(format!("{label}-Recipe.bin")), reference);
	println!(
		"case={} mode={label} values={} criterion=bitwise_F32 bit_mismatches={bits} relative_gt_1e-6={relative_bad} max_relative_error={max_relative:.12e} max_absolute_error={max_absolute:.12e} guard_mismatches={guards} upload_mismatches={uploads}",
		path.file_name().unwrap().to_string_lossy(),
		actual.len()
	);
	bits + guards + uploads
}
unsafe fn compile(ptx: &str, name: &str) -> [usize; 2] {
	let mut bytes = ptx.as_bytes().to_vec();
	bytes.push(0);
	let mut symbol = name.as_bytes().to_vec();
	symbol.push(0);
	let mut module = [0; 2];
	unsafe {
		ck(cuda_compile(&mut module, bytes.as_ptr(), symbol.as_ptr()));
	}
	module
}
fn main() {
	let args: Vec<String> = std::env::args().collect();
	if args.get(1).map(String::as_str) == Some("--identity") {
		assert_eq!(args.len(), 3);
		unsafe {
			assert_eq!(identity(), args[2].parse::<i32>().unwrap());
		}
		return;
	}
	let validation_only = args.get(1).map(String::as_str) == Some("--validate-fixtures");
	let offset = usize::from(validation_only);
	assert!((2 + offset..=3 + offset).contains(&args.len()), "usage: check [--validate-fixtures] ROOT [MODE]");
	let root = Path::new(&args[1 + offset]);
	let mode = args.get(2 + offset).map(String::as_str).unwrap_or("positive");
	let cases = transformer_fixture::validate(root, mode).unwrap_or_else(|error| {
		eprintln!("{error}");
		std::process::exit(2)
	});
	if let Ok(value) = std::env::var("ATTENTION_KEY_TILE") {
		assert!(value.parse::<u32>().unwrap() > 0, "key_tile must be positive");
	}
	if validation_only {
		println!("fixture_cases={} mode={mode} gpu_calls=0", cases.len());
		return;
	}
	let proof_label = std::env::var("PROOF_LABEL").unwrap_or_else(|_| mode.to_owned());
	unsafe {
		let ordinal = identity();
		let mut state = [0u64; 2];
		ck(cuda_open(state.as_mut_ptr(), ordinal));
		let sm = (state[1] >> 32) as u32;
		let mut raw = vec![0; 65536];
		ptx_emit_transformer(raw.as_mut_ptr(), sm);
		let transformer = CStr::from_ptr(raw.as_ptr().cast()).to_str().unwrap().to_owned();
		ptx_emit_attention(raw.as_mut_ptr(), sm);
		let attention = CStr::from_ptr(raw.as_ptr().cast()).to_str().unwrap().to_owned();
		ptx_emit_elementwise(raw.as_mut_ptr(), sm, c"recipe_add".as_ptr().cast(), c"add.f32".as_ptr().cast());
		let add = CStr::from_ptr(raw.as_ptr().cast()).to_str().unwrap().to_owned();
		let mut bad = 0;
		let mut tested = 0;
		for id in &cases {
			let path = root.join(id);
			let shape = fs::read_to_string(path.join("shape.txt")).unwrap();
			let f: Vec<&str> = shape.split_whitespace().collect();
			let op = f[0];
			if mode != "positive" && mode != format!("negative-{op}") && !(mode == "negative-rmsnorm-legacy" && op == "rmsnorm") {
				continue;
			}
			let n: usize = f[1].parse().unwrap();
			let h: usize = f[2].parse().unwrap();
			let kv: usize = f[3].parse().unwrap();
			let d: usize = f[4].parse().unwrap();
			let tokens: usize = f[5].parse().unwrap();
			let channels: usize = f[6].parse().unwrap();
			let rd: usize = f[7].parse().unwrap();
			let base: f64 = f[8].parse().unwrap();
			let input = read(&path.join("input.bin"));
			let recipe = read(&path.join("recipe-output.bin"));
			let trace = fs::read_to_string(path.join("recipe-trace.log")).unwrap();
			let project: Vec<&str> = trace.lines().filter(|l| l.contains("values node ") && l.contains(" Contraction,")).collect();
			let mut projection_bad = 0;
			if op == "attention" || op == "rope" {
				assert_eq!(project.len(), 1);
				projection_bad = bit_mismatches(&rows(project[0], channels, tokens), &input);
			} else if op == "silu" {
				assert!(project.is_empty());
				let identity = trace.lines().find(|l| l.contains("values node ") && l.contains(" Elementwise,")).unwrap();
				projection_bad = bit_mismatches(&input, &read(&path.join("a.bin"))) + bit_mismatches(&rows(identity, n, 1), &input);
				let scalar = f[9].parse::<f32>().unwrap();
				assert!(read(&path.join("b.bin")).iter().all(|b| b.to_bits() == scalar.to_bits()));
			} else if op == "add" {
				assert!(project.is_empty());
				let branches: Vec<&str> = trace.lines().filter(|l| l.contains("values node ") && l.contains(" Elementwise,")).collect();
				assert_eq!(branches.len(), 3);
				projection_bad = bit_mismatches(&rows(branches[0], n, 1), &read(&path.join("a.bin"))) + bit_mismatches(&rows(branches[1], n, 1), &read(&path.join("b.bin")));
			}
			assert_eq!(projection_bad, 0, "Recipe input projection differs from supplied operator input");
			let mut ptx = if op == "attention" {
				attention.clone()
			} else if op == "add" {
				add.clone()
			} else {
				transformer.clone()
			};
			if mode == "negative-rmsnorm-legacy" {
				ptx = fs::read_to_string(root.parent().unwrap().join("original-src/transformer.ptx")).unwrap();
			} else if mode != "positive" {
				let (from, to) = match op {
					"rmsnorm" => ("sqrt.rn.f64 %fd1,%fd1;", "mov.f64 %fd1,0d3ff0000000000000;"),
					"silu" => ("add.rn.f32 %f3,%f3,0f3f800000;", "add.rn.f32 %f3,%f3,0f40000000;"),
					"rope" => ("neg.f32 %f12,%f12;", "mov.f32 %f12,%f12;"),
					"attention" => ("div.u32 %r6,%r5,%r6;", "mov.u32 %r6,0;"),
					"add" => ("add.f32 %f3, %f1, %f2;", "sub.f32 %f3, %f1, %f2;"),
					_ => unreachable!(),
				};
				assert!(ptx.contains(from));
				ptx = ptx.replace(from, to);
			}
			fs::write(path.join(format!("{proof_label}.ptx")), &ptx).unwrap();
			let mut modules = Vec::new();
			let mut buffers = Vec::new();
			let mut upload_bad = 0;
			let mut make = |values: &[f32]| {
				let pointer = buffer(values);
				upload_bad += bit_mismatches(&download(pointer, values.len()), values);
				buffers.push(pointer);
				pointer
			};
			if op == "attention" {
				let schedule = trace.lines().find(|line| line.contains("native schedule") && line.contains("attention=")).unwrap();
				let plan_key_tile: u32 = schedule.split("attention=").nth(1).unwrap().split("n: ").nth(1).unwrap().split(',').next().unwrap().parse().unwrap();
				let key_tile = std::env::var("ATTENTION_KEY_TILE").map(|s| s.parse::<u32>().unwrap()).unwrap_or(plan_key_tile);
				assert!(key_tile > 0);
				let tile_count = tokens / key_tile as usize + usize::from(tokens % key_tile as usize != 0);
				let score_count = h.checked_mul(tokens.checked_add(tile_count).unwrap().checked_add(1).unwrap()).unwrap();
				assert_eq!(score_count, h * tokens + h * tile_count + h);
				println!("retained_plan_key_tile={plan_key_tile} effective_key_tile={key_tile}");
				println!(
					"case={id} key_tile={key_tile} tile_count={tile_count} score_values={} rescale_values={} denominator_values={h} total_f32={score_count} total_bytes={}",
					h * tokens,
					h * tile_count,
					score_count * 4
				);
				for name in ["recipe_attention_scores", "recipe_attention_softmax", "recipe_attention_values"] {
					modules.push(compile(&ptx, name));
				}
				let q: Vec<f32> = (0..h * d).map(|c| input[c * tokens + tokens - 1]).collect();
				let k: Vec<f32> = (0..tokens).flat_map(|t| (0..kv * d).map(move |c| (t, c))).map(|(t, c)| input[(h * d + c) * tokens + t]).collect();
				let v: Vec<f32> = (0..tokens)
					.flat_map(|t| (0..kv * d).map(move |c| (t, c)))
					.map(|(t, c)| input[((h + kv) * d + c) * tokens + t])
					.collect();
				let mut dq = make(&q);
				let mut dk = make(&k);
				let mut dv = make(&v);
				let mut ds = make(&vec![f32::from_bits(0x7fc00001); score_count + 64]);
				let mut dy = make(&vec![f32::from_bits(0x7fc00001); n + 64]);
				let (mut hu, mut ku, mut du, mut tu) = (h as u32, kv as u32, d as u32, tokens as u32);
				let mut a = [arg(&mut dq), arg(&mut dk), arg(&mut ds), arg(&mut hu), arg(&mut ku), arg(&mut du), arg(&mut tu)];
				ck(cuda_launch(modules[0][1], hu, 32, a.as_mut_ptr()));
				let mut tile_u32 = key_tile;
				let mut a = [arg(&mut ds), arg(&mut tu), arg(&mut tile_u32)];
				ck(cuda_launch(modules[1][1], hu, 32, a.as_mut_ptr()));
				let mut a = [arg(&mut ds), arg(&mut dv), arg(&mut dy), arg(&mut hu), arg(&mut ku), arg(&mut du), arg(&mut tu), arg(&mut tile_u32)];
				ck(cuda_launch(modules[2][1], (n as u32).div_ceil(256), 256, a.as_mut_ptr()));
				ck(cuda_sync());
				let output = download(dy, n + 64);
				let scores = download(ds, score_count + 64);
				let guards = output[n..].iter().chain(&scores[score_count..]).filter(|v| v.to_bits() != 0x7fc00001).count();
				assert!(scores[..score_count].iter().all(|v| v.is_finite()));
				assert!(scores[score_count - h..score_count].iter().all(|v| *v > 0.0));
				write(&path.join(format!("{proof_label}-score-layout.bin")), &scores[..score_count]);
				let reference: Vec<f32> = (0..n).map(|c| recipe[c * tokens + tokens - 1]).collect();
				bad += compare(&path, &proof_label, &output[..n], &reference, guards, upload_bad);
				tested += 1;
			} else if op == "rope" {
				modules.push(compile(&ptx, "recipe_rope"));
				let line = trace.lines().find(|l| l.contains("values node ") && l.contains(" Rope,")).unwrap();
				let rotated = rows(line, channels, tokens);
				let size = (h + kv) * d;
				let mut output = Vec::new();
				let mut reference = Vec::new();
				let mut guards = 0;
				for t in 0..tokens {
					let x: Vec<f32> = (0..size).map(|c| input[c * tokens + t]).collect();
					let mut cosine = vec![0f32; rd / 2];
					let mut sine = cosine.clone();
					rope_table(cosine.as_mut_ptr(), sine.as_mut_ptr(), rd as u32, t as u32, base);
					let mut dx = make(&x);
					let mut dc = make(&cosine);
					let mut ds = make(&sine);
					let mut dy = make(&vec![f32::from_bits(0x7fc00001); size + 64]);
					let (mut nu, mut du, mut ru) = (size as u32, d as u32, rd as u32);
					let mut a = [arg(&mut dx), arg(&mut dc), arg(&mut ds), arg(&mut dy), arg(&mut nu), arg(&mut du), arg(&mut ru)];
					ck(cuda_launch(modules[0][1], nu.div_ceil(256), 256, a.as_mut_ptr()));
					ck(cuda_sync());
					let y = download(dy, size + 64);
					guards += y[size..].iter().filter(|v| v.to_bits() != 0x7fc00001).count();
					output.extend_from_slice(&y[..size]);
					reference.extend((0..size).map(|c| rotated[c * tokens + t]));
					for c in size..channels {
						assert_eq!(rotated[c * tokens + t].to_bits(), input[c * tokens + t].to_bits(), "Recipe value plane changed under RoPE");
					}
				}
				bad += compare(&path, &proof_label, &output, &reference, guards, upload_bad);
				tested += 1;
			} else {
				let name = match op {
					"rmsnorm" => "recipe_rmsnorm",
					"silu" => "recipe_silu_mul",
					"add" => "recipe_add",
					_ => unreachable!(),
				};
				modules.push(compile(&ptx, name));
				let mut dx = make(&read(&path.join("a.bin")));
				let mut dw = make(&read(&path.join("b.bin")));
				let mut dy = make(&vec![f32::from_bits(0x7fc00001); n + 64]);
				let mut nu = n as u32;
				let mut eps = 1e-6f32;
				let mut a = vec![arg(&mut dx), arg(&mut dw), arg(&mut dy), arg(&mut nu)];
				if op == "rmsnorm" {
					a.push(arg(&mut eps));
				}
				let (blocks, threads) = if op == "rmsnorm" { (1, 32) } else { (nu.div_ceil(256), 256) };
				ck(cuda_launch(modules[0][1], blocks, threads, a.as_mut_ptr()));
				ck(cuda_sync());
				let y = download(dy, n + 64);
				let guards = y[n..].iter().filter(|v| v.to_bits() != 0x7fc00001).count();
				bad += compare(&path, &proof_label, &y[..n], &recipe, guards, upload_bad);
				tested += 1;
			}
			for b in buffers {
				ck(cuda_free(b));
			}
			for m in modules {
				ck(cuda_unload(m[0]));
			}
		}
		assert!(tested > 0, "No cases executed");
		ck(cuda_close(state[0] as usize));
		println!("mode={mode} cases={tested} criterion=bitwise_F32 total_mismatches={bad}");
		std::process::exit(i32::from(bad != 0));
	}
}
