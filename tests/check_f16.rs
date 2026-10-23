use std::ffi::{CString, c_char, c_void};
use std::fs::{self, File};
use std::io::{self, BufReader, Read, Seek, SeekFrom};

#[repr(C)]
#[derive(Default)]
struct Device {
	context: usize,
	ordinal: i32,
	sm: u32,
}
unsafe extern "C" {
	fn ptx_emit_matvec_f16(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn ptx_emit_matvec_bf16(out: *mut u8, sm: u32, name: *const u8) -> usize;
	fn cuda_open(device: *mut Device, ordinal: i32) -> i32;
	fn cuda_compile(out: *mut [usize; 2], ptx: *const u8, name: *const u8) -> i32;
	fn cuda_alloc(out: *mut u64, bytes: usize) -> i32;
	fn cuda_upload(dst: u64, src: *const c_void, bytes: usize) -> i32;
	fn cuda_download(dst: *mut c_void, src: u64, bytes: usize) -> i32;
	fn cuda_launch(kernel: usize, blocks: u32, threads: u32, args: *mut *mut c_void) -> i32;
	fn cuda_sync() -> i32;
	fn cuda_free(buffer: u64) -> i32;
	fn cuda_unload(module: usize) -> i32;
	fn cuda_close(context: usize) -> i32;
	fn dlopen(path: *const c_char, flags: i32) -> *mut c_void;
	fn dlsym(library: *mut c_void, name: *const c_char) -> *mut c_void;
	fn dlclose(library: *mut c_void) -> i32;
}
#[derive(Clone, Copy)]
enum Format {
	F16,
	Bf16,
}
impl Format {
	fn tag(self) -> &'static str {
		match self {
			Self::F16 => "f16",
			Self::Bf16 => "bf16",
		}
	}
	fn fraction(self) -> u32 {
		match self {
			Self::F16 => 10,
			Self::Bf16 => 7,
		}
	}
	fn bias(self) -> i32 {
		match self {
			Self::F16 => 15,
			Self::Bf16 => 127,
		}
	}
	fn exponent_mask(self) -> u16 {
		match self {
			Self::F16 => 31,
			Self::Bf16 => 255,
		}
	}
}
#[derive(Clone, Copy)]
enum Expected {
	Bits(u32),
	Nan,
}
fn ieee(bits: u16, format: Format) -> Expected {
	let fraction_bits = format.fraction();
	let exponent = (bits >> fraction_bits) & format.exponent_mask();
	let mantissa = (bits & ((1 << fraction_bits) - 1)) as u32;
	let negative = bits & 0x8000 != 0;
	if exponent == format.exponent_mask() {
		return if mantissa != 0 {
			Expected::Nan
		} else {
			Expected::Bits(if negative { f32::NEG_INFINITY.to_bits() } else { f32::INFINITY.to_bits() })
		};
	}
	let fraction = mantissa as f64 / 2f64.powi(fraction_bits as i32);
	let magnitude = if exponent == 0 {
		fraction * 2f64.powi(1 - format.bias())
	} else {
		(1.0 + fraction) * 2f64.powi(exponent as i32 - format.bias())
	};
	let value = if negative { -magnitude } else { magnitude };
	let result = value as f32;
	Expected::Bits(if result == 0.0 { 0 } else { result.to_bits() })
}
fn exact_encoding(value: f32, format: Format) -> u16 {
	let bits = value.to_bits();
	if value == 0.0 {
		return (bits >> 16) as u16 & 0x8000;
	}
	let raw = match format {
		Format::Bf16 => {
			assert_eq!(bits & 65535, 0);
			(bits >> 16) as u16
		}
		Format::F16 => {
			assert_eq!(bits & 8191, 0);
			let exponent = ((bits >> 23) & 255) as i32 - 112;
			assert!((1..31).contains(&exponent));
			(((bits >> 16) & 0x8000) | ((exponent as u32) << 10) | ((bits & 0x7fffff) >> 13)) as u16
		}
	};
	match ieee(raw, format) {
		Expected::Bits(decoded) => assert_eq!(decoded, bits),
		Expected::Nan => panic!("finite fixture encoding"),
	};
	raw
}
fn check(code: i32) {
	assert_eq!(code, 0, "CUDA status");
}
fn xnum(k: usize) -> i64 {
	(k * 5 % 7) as i64 - 3
}
fn normal_num(row: usize, column: usize) -> i64 {
	((row * 7 + column * 13 + column / 31 * 3) % 33) as i64 - 16
}
fn subnormal_num(row: usize, column: usize, format: Format) -> i64 {
	let largest = (1usize << format.fraction()) - 1;
	let mantissa = (row * 17 + column * 29 + column / 32 * 11) % largest + 1;
	if (row * 7 + column * 3) % 2 == 0 { mantissa as i64 } else { -(mantissa as i64) }
}
fn normal_fixture(format: Format, rows: usize, cols: usize) -> (Vec<u16>, Vec<Expected>) {
	let mut weights = vec![0u16; ((rows + 64) * cols).max(64)];
	for row in 0..rows + 64 {
		for k in 0..cols {
			weights[row * cols + k] = exact_encoding(normal_num(row, k) as f32 / 16.0, format);
		}
	}
	let expected = (0..rows)
		.map(|r| Expected::Bits(((0..cols).map(|k| normal_num(r, k) * xnum(k)).sum::<i64>() as f32 / 128.0).to_bits()))
		.collect();
	(weights, expected)
}
fn subnormal_fixture(format: Format, rows: usize, cols: usize) -> (Vec<u16>, Vec<Expected>) {
	let mut weights = vec![0u16; ((rows + 64) * cols).max(64)];
	for row in 0..rows + 64 {
		for k in 0..cols {
			let n = subnormal_num(row, k, format);
			weights[row * cols + k] = n.unsigned_abs() as u16 | if n < 0 { 0x8000 } else { 0 };
		}
	}
	let unit = match format {
		Format::F16 => -27,
		Format::Bf16 => -136,
	};
	let expected = (0..rows)
		.map(|r| {
			let n = (0..cols).map(|k| subnormal_num(r, k, format) * xnum(k)).sum::<i64>();
			Expected::Bits(((n as f64 * 2f64.powi(unit)) as f32).to_bits())
		})
		.collect();
	(weights, expected)
}
fn matches(actual: f32, expected: Expected) -> bool {
	match expected {
		Expected::Bits(bits) => actual.to_bits() == bits,
		Expected::Nan => actual.is_nan(),
	}
}
fn bytes16(v: &[u16]) -> Vec<u8> {
	v.iter().flat_map(|x| x.to_le_bytes()).collect()
}
fn bytes32(v: &[f32]) -> Vec<u8> {
	v.iter().flat_map(|x| x.to_le_bytes()).collect()
}
fn expected_bytes(v: &[Expected]) -> Vec<u8> {
	v.iter()
		.flat_map(|x| match x {
			Expected::Bits(b) => b.to_le_bytes(),
			Expected::Nan => 0x7fc00000u32.to_le_bytes(),
		})
		.collect()
}
unsafe fn identity(device: i32) -> String {
	unsafe {
		let library = dlopen(c"libcuda.so.1".as_ptr(), 2);
		assert!(!library.is_null());
		let mut symbol = dlsym(library, c"cuDeviceGetUuid_v2".as_ptr());
		if symbol.is_null() {
			symbol = dlsym(library, c"cuDeviceGetUuid".as_ptr());
		}
		assert!(!symbol.is_null());
		let get: extern "C" fn(*mut u8, i32) -> i32 = std::mem::transmute(symbol);
		let mut uuid = [0u8; 16];
		check(get(uuid.as_mut_ptr(), device));
		check(dlclose(library));
		let h: String = uuid.iter().map(|b| format!("{b:02x}")).collect();
		format!("GPU-{}-{}-{}-{}-{}", &h[..8], &h[8..12], &h[12..16], &h[16..20], &h[20..])
	}
}
unsafe fn select_ordinal(expected: &str) -> (i32, *mut c_void) {
	unsafe {
		let library = dlopen(c"libcuda.so.1".as_ptr(), 2);
		assert!(!library.is_null());
		let init_symbol = dlsym(library, c"cuInit".as_ptr());
		let count_symbol = dlsym(library, c"cuDeviceGetCount".as_ptr());
		let get_symbol = dlsym(library, c"cuDeviceGet".as_ptr());
		assert!(!init_symbol.is_null() && !count_symbol.is_null() && !get_symbol.is_null());
		let init: extern "C" fn(u32) -> i32 = std::mem::transmute(init_symbol);
		let count: extern "C" fn(*mut i32) -> i32 = std::mem::transmute(count_symbol);
		let get: extern "C" fn(*mut i32, i32) -> i32 = std::mem::transmute(get_symbol);
		let mut symbol = dlsym(library, c"cuDeviceGetUuid_v2".as_ptr());
		if symbol.is_null() {
			symbol = dlsym(library, c"cuDeviceGetUuid".as_ptr());
		}
		assert!(!symbol.is_null());
		let get_uuid: extern "C" fn(*mut u8, i32) -> i32 = std::mem::transmute(symbol);
		check(init(0));
		let mut n = 0;
		check(count(&mut n));
		let mut selected = None;
		for ordinal in 0..n {
			let mut device = 0;
			check(get(&mut device, ordinal));
			let mut uuid = [0u8; 16];
			check(get_uuid(uuid.as_mut_ptr(), device));
			let h: String = uuid.iter().map(|b| format!("{b:02x}")).collect();
			let value = format!("GPU-{}-{}-{}-{}-{}", &h[..8], &h[8..12], &h[12..16], &h[16..20], &h[20..]);
			if value == expected {
				assert!(selected.is_none());
				selected = Some(ordinal);
			}
		}
		(selected.expect("expected UUID is absent from driver enumeration"), library)
	}
}
unsafe fn gpu(kernel: usize, mut rows: u32, mut cols: u32, weights: &[u16], input: &[f32]) -> (Vec<f32>, usize) {
	unsafe {
		assert_eq!(input.len(), cols as usize);
		let mut x = input.to_vec();
		x.resize(x.len() + 32, f32::from_bits(0x7fc12345));
		let mut y = vec![f32::from_bits(0x7fc00001); rows as usize + 64];
		let (mut dw, mut dx, mut dy) = (0, 0, 0);
		check(cuda_alloc(&mut dw, (weights.len() * 2).max(16)));
		check(cuda_alloc(&mut dx, x.len() * 4));
		check(cuda_alloc(&mut dy, y.len() * 4));
		check(cuda_upload(dw, weights.as_ptr().cast(), weights.len() * 2));
		check(cuda_upload(dx, x.as_ptr().cast(), x.len() * 4));
		check(cuda_upload(dy, y.as_ptr().cast(), y.len() * 4));
		let mut wback = vec![0u16; weights.len()];
		let mut xback = vec![0f32; x.len()];
		check(cuda_download(wback.as_mut_ptr().cast(), dw, wback.len() * 2));
		check(cuda_download(xback.as_mut_ptr().cast(), dx, xback.len() * 4));
		let upload_bad = wback.iter().zip(weights).filter(|(a, b)| a != b).count() + xback.iter().zip(&x).filter(|(a, b)| a.to_bits() != b.to_bits()).count();
		if upload_bad != 0 {
			check(cuda_free(dw));
			check(cuda_free(dx));
			check(cuda_free(dy));
			panic!("prelaunch upload_mismatches={upload_bad}");
		}
		let mut args: [*mut c_void; 5] = [
			(&mut dw as *mut u64).cast(),
			(&mut dx as *mut u64).cast(),
			(&mut dy as *mut u64).cast(),
			(&mut rows as *mut u32).cast(),
			(&mut cols as *mut u32).cast(),
		];
		check(cuda_launch(kernel, rows.div_ceil(8).max(1), 256, args.as_mut_ptr()));
		check(cuda_sync());
		check(cuda_download(y.as_mut_ptr().cast(), dy, y.len() * 4));
		let guard = y[rows as usize..].iter().filter(|v| v.to_bits() != 0x7fc00001).count();
		check(cuda_free(dw));
		check(cuda_free(dx));
		check(cuda_free(dy));
		y.truncate(rows as usize);
		(y, guard)
	}
}
fn read32<R: Read>(r: &mut R) -> io::Result<u32> {
	let mut b = [0; 4];
	r.read_exact(&mut b)?;
	Ok(u32::from_le_bytes(b))
}
fn read64<R: Read>(r: &mut R) -> io::Result<u64> {
	let mut b = [0; 8];
	r.read_exact(&mut b)?;
	Ok(u64::from_le_bytes(b))
}
fn string<R: Read>(r: &mut R) -> io::Result<Vec<u8>> {
	let n = read64(r)? as usize;
	assert!(n < 16 << 20);
	let mut b = vec![0; n];
	r.read_exact(&mut b)?;
	Ok(b)
}
fn skip<R: Read + Seek>(r: &mut R, kind: u32) -> io::Result<()> {
	let n = match kind {
		0 | 1 | 7 => 1,
		2 | 3 => 2,
		4 | 5 | 6 => 4,
		10 | 11 | 12 => 8,
		8 => read64(r)?,
		9 => {
			let inner = read32(r)?;
			let n = read64(r)?;
			for _ in 0..n {
				skip(r, inner)?;
			}
			return Ok(());
		}
		_ => return Err(io::ErrorKind::InvalidData.into()),
	};
	r.seek(SeekFrom::Current(n as i64))?;
	Ok(())
}
fn bf16_real_rows() -> io::Result<(Vec<u16>, Vec<f32>, Vec<f32>, Vec<usize>, u64)> {
	let path = "/home/nate/mnt/sentry-models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-00003-of-00003.gguf";
	let mut r = BufReader::new(File::open(path)?);
	assert_eq!(read32(&mut r)?, 0x46554747);
	assert_eq!(read32(&mut r)?, 3);
	let tensors = read64(&mut r)?;
	let kvs = read64(&mut r)?;
	let mut align = 32;
	for _ in 0..kvs {
		let key = string(&mut r)?;
		let kind = read32(&mut r)?;
		if key == b"general.alignment" && kind == 4 {
			align = read32(&mut r)? as u64;
		} else {
			skip(&mut r, kind)?;
		}
	}
	let mut found = None;
	for _ in 0..tensors {
		let name = string(&mut r)?;
		let nd = read32(&mut r)?;
		let mut dims = Vec::new();
		for _ in 0..nd {
			dims.push(read64(&mut r)?);
		}
		let kind = read32(&mut r)?;
		let offset = read64(&mut r)?;
		if name == b"blk.47.indexer.q_proj.weight" {
			assert_eq!(kind, 30);
			found = Some((dims, offset));
		}
	}
	let at = r.stream_position()?;
	let data = at + (align - at % align) % align;
	let (dims, offset) = found.unwrap();
	assert_eq!(dims.len(), 2);
	let cols = dims[0] as usize;
	let rows = dims[1] as usize;
	let selected = vec![0, rows / 2, rows - 1];
	let mut weights = vec![0u16; (selected.len() + 64) * cols];
	for (i, row) in selected.iter().enumerate() {
		r.seek(SeekFrom::Start(data + offset + *row as u64 * cols as u64 * 2))?;
		for k in 0..cols {
			let mut b = [0; 2];
			r.read_exact(&mut b)?;
			weights[i * cols + k] = u16::from_le_bytes(b);
		}
	}
	let x: Vec<f32> = (0..cols).map(|k| xnum(k) as f32 / 8.0).collect();
	let mut expected = Vec::new();
	for row in 0..selected.len() {
		let mut sum = 0f64;
		for k in 0..cols {
			let w = match ieee(weights[row * cols + k], Format::Bf16) {
				Expected::Bits(bits) => f32::from_bits(bits),
				Expected::Nan => panic!("nonfinite real weight"),
			};
			assert!(w.is_finite());
			sum += w as f64 * x[k] as f64;
		}
		expected.push(sum as f32);
	}
	Ok((weights, x, expected, selected, data + offset))
}
fn mutation(format: Format, mode: &str) -> Option<(String, String)> {
	let convert = match format {
		Format::F16 => "cvt.f32.f16 %f2,%h;",
		Format::Bf16 => "mov.b32 %f2,%r10;",
	};
	match mode {
		"positive" | "real" | "recipe" => None,
		"negative-fused" => Some(("mul.rn.f32 %f4,%f2,%f3;\nadd.rn.f32 %f1,%f1,%f4;".into(), "fma.rn.f32 %f1,%f2,%f3,%f1;".into())),
		"negative-sign" => Some((convert.into(), format!("{convert}\nabs.f32 %f2,%f2;"))),
		"negative-convert" => Some(match format {
			Format::F16 => (convert.into(), "cvt.rn.f32.s16 %f2,%h;".into()),
			Format::Bf16 => ("shl.b32 %r10,%r10,16;".into(), "shl.b32 %r10,%r10,15;".into()),
		}),
		"negative-stride" => Some(("mul.wide.u32 %a4,%r7,%r2;".into(), "mul.wide.u32 %a4,%r7,1;".into())),
		"negative-column-guard" => Some(("setp.ge.u64 %p2, %a13, %a14;".into(), "setp.gt.u64 %p2, %a13, %a14;".into())),
		"negative-row-guard" => Some(("setp.ge.u64 %p1, %a12, %a14;".into(), "setp.gt.u64 %p1, %a12, %a14;".into())),
		"negative-subnormal" => Some(match format {
			Format::F16 => (
				"ld.global.b16 %h,[%a5];".into(),
				"ld.global.b16 %h,[%a5];\ncvt.u32.u16 %r10,%h;\nand.b32 %r10,%r10,31744;\nsetp.eq.u32 %p2,%r10,0;\n@%p2 mov.b16 %h,0;".into(),
			),
			Format::Bf16 => ("mul.rn.f32 %f4,%f2,%f3;\nadd.rn.f32 %f1,%f1,%f4;".into(), "mul.rn.ftz.f32 %f4,%f2,%f3;\nadd.rn.ftz.f32 %f1,%f1,%f4;".into()),
		}),
		_ => panic!("mode"),
	}
}
fn main() {
	unsafe {
		run();
	}
}
unsafe fn run() {
	unsafe {
		let args: Vec<_> = std::env::args().skip(1).collect();
		let format = match args[0].as_str() {
			"f16" => Format::F16,
			"bf16" => Format::Bf16,
			_ => panic!("format"),
		};
		let mode = &args[1];
		assert_eq!(std::env::var("CUDA_DEVICE_ORDER").unwrap(), "PCI_BUS_ID");
		assert_eq!(std::env::var("CUDA_VISIBLE_DEVICES").unwrap(), "4");
		let expected_uuid = std::env::var("NV4_UUID").unwrap();
		let (ordinal, selection_library) = select_ordinal(&expected_uuid);
		let mut device = Device::default();
		check(cuda_open(&mut device, ordinal));
		check(dlclose(selection_library));
		let uuid = identity(device.ordinal);
		assert_eq!(uuid, expected_uuid);
		assert_eq!(device.sm, 52);
		println!(
			"format={} mode={mode} device=nv4 selected_ordinal={ordinal} driver_device={} sm={} uuid={uuid}",
			format.tag(),
			device.ordinal,
			device.sm
		);
		let mut out = vec![0xa5u8; 65536];
		let name = CString::new(format!("{}_validation", format.tag())).unwrap();
		let len = match format {
			Format::F16 => ptx_emit_matvec_f16(out.as_mut_ptr(), device.sm, name.as_ptr().cast()),
			Format::Bf16 => ptx_emit_matvec_bf16(out.as_mut_ptr(), device.sm, name.as_ptr().cast()),
		};
		assert!(len < out.len());
		assert_eq!(out[len], 0);
		assert!(out[len + 1..].iter().all(|b| *b == 0xa5));
		let mut text = String::from_utf8(out[..len].to_vec()).unwrap();
		if let Some((from, to)) = mutation(format, mode) {
			assert_eq!(text.matches(&from).count(), 1);
			text = text.replace(&from, &to);
		}
		fs::write(format!("{}-{mode}.ptx", format.tag()), &text).unwrap();
		let mut ptx = text.into_bytes();
		ptx.push(0);
		let mut program = [0usize; 2];
		check(cuda_compile(&mut program, ptx.as_ptr(), name.as_ptr().cast()));
		fs::create_dir_all("fixtures").unwrap();
		let mut mismatches = 0;
		let mut guards = 0;
		if mode == "recipe" || mode == "negative-fused" {
			assert_eq!(args.len(), 3);
			let root = &args[2];
			let shape = fs::read_to_string(format!("{root}/shape.txt")).unwrap();
			let dims = shape.split_whitespace().map(|n| n.parse::<u32>().unwrap()).collect::<Vec<_>>();
			assert_eq!(dims.len(), 2);
			let (rows, cols) = (dims[0], dims[1]);
			assert!(rows > 0 && cols > 0);
			let weight_bytes = fs::read(format!("{root}/weights.bin")).unwrap();
			assert_eq!(weight_bytes.len(), rows as usize * cols as usize * 2);
			let weights = weight_bytes.chunks_exact(2).map(|b| u16::from_le_bytes(b.try_into().unwrap())).collect::<Vec<_>>();
			let input_bytes = fs::read(format!("{root}/input.bin")).unwrap();
			assert_eq!(input_bytes.len(), cols as usize * 4);
			let x = input_bytes.chunks_exact(4).map(|b| f32::from_le_bytes(b.try_into().unwrap())).collect::<Vec<_>>();
			let reference_bytes = fs::read(format!("{root}/recipe-output.bin")).unwrap();
			assert_eq!(reference_bytes.len(), rows as usize * 4);
			let expected = reference_bytes.chunks_exact(4).map(|b| f32::from_le_bytes(b.try_into().unwrap())).collect::<Vec<_>>();
			let (y, guard) = gpu(program[1], rows, cols, &weights, &x);
			assert_eq!(y.len(), rows as usize);
			guards += guard;
			let mut bits = 0;
			let mut worst = 0f64;
			for (&actual, &reference) in y.iter().zip(&expected) {
				bits += usize::from(actual.to_bits() != reference.to_bits());
				let relative = if reference == 0.0 { 0.0 } else { (actual as f64 - reference as f64).abs() / (reference as f64).abs() };
				if relative.is_finite() { worst = worst.max(relative); }
				mismatches += usize::from(!actual.is_finite() || !reference.is_finite() || reference == 0.0 && actual != 0.0 || relative > 1e-6);
			}
			fs::write(format!("{root}/assembly-output.bin"), bytes32(&y)).unwrap();
			println!("format={} mode={mode} case=archived_recipe rows={rows} cols={cols} values={} mismatches={mismatches} bit_mismatches={bits} max_relative_error={worst:.9e} guard_mismatches={guard} upload_mismatches=0", format.tag(), y.len());
		} else if mode == "real" {
			assert!(matches!(format, Format::Bf16));
			let (weights, x, expected, selected, offset) = bf16_real_rows().unwrap();
			let (y, guard) = gpu(program[1], selected.len() as u32, x.len() as u32, &weights, &x);
			guards += guard;
			let mut worst = 0f64;
			for i in 0..selected.len() {
				let relative = (y[i] as f64 - expected[i] as f64).abs() / (expected[i] as f64).abs().max(1e-12);
				worst = worst.max(relative);
				let bad = !y[i].is_finite() || relative > 1e-6;
				mismatches += usize::from(bad);
				println!(
					"format=bf16 case=real row={} cols={} actual={:.9e} reference={:.9e} relative_error={:.9e} mismatch={} upload_mismatches=0",
					selected[i],
					x.len(),
					y[i],
					expected[i],
					relative,
					usize::from(bad)
				);
			}
			println!(
				"format=bf16 case=real tensor=blk.47.indexer.q_proj.weight type=30 selected_rows={selected:?} tensor_file_offset={offset} max_relative_error={worst:.9e} guard_mismatches={guard}"
			);
			fs::write("fixtures/bf16-real.weights.bin", bytes16(&weights)).unwrap();
			fs::write("fixtures/bf16-real.x.bin", bytes32(&x)).unwrap();
			fs::write("fixtures/bf16-real.reference.bin", bytes32(&expected)).unwrap();
			fs::write("fixtures/bf16-real.y.bin", bytes32(&y)).unwrap();
		} else {
			let weights: Vec<u16> = (0..65536 + 64).map(|n| n as u16).collect();
			let expected: Vec<Expected> = (0..65536).map(|n| ieee(n as u16, format)).collect();
			let (y, guard) = gpu(program[1], 65536, 1, &weights, &[1.0]);
			let bad = y.iter().zip(&expected).filter(|(a, b)| !matches(**a, **b)).count();
			mismatches += bad;
			guards += guard;
			let nans = expected.iter().filter(|v| matches!(v, Expected::Nan)).count();
			let subnormals = ((1u32 << format.fraction()) - 1) * 2;
			println!(
				"format={} mode={mode} case=all_encodings rows=65536 cols=1 input_subnormals={subnormals} expected_nan={nans} mismatches={bad} guard_mismatches={guard} upload_mismatches=0 ptx_bytes={len}",
				format.tag()
			);
			if mode == "positive" {
				fs::write(format!("fixtures/{}-all-encodings.weights.bin", format.tag()), bytes16(&weights)).unwrap();
				fs::write(format!("fixtures/{}-all-encodings.reference.bin", format.tag()), expected_bytes(&expected)).unwrap();
				fs::write(format!("fixtures/{}-all-encodings.y.bin", format.tag()), bytes32(&y)).unwrap();
			}
			for (rows, cols) in [(0u32, 33u32), (1, 0), (1, 1), (3, 3), (7, 31), (9, 33), (17, 47), (33, 257), (65, 511), (129, 1003), (19, 6143)] {
				let (weights, expected) = normal_fixture(format, rows as usize, cols as usize);
				let x: Vec<f32> = (0..cols as usize).map(|k| xnum(k) as f32 / 8.0).collect();
				let (y, guard) = gpu(program[1], rows, cols, &weights, &x);
				let bad = y.iter().zip(&expected).filter(|(a, b)| !matches(**a, **b)).count();
				mismatches += bad;
				guards += guard;
				println!(
					"format={} mode={mode} case=normal rows={rows} cols={cols} mismatches={bad} guard_mismatches={guard} upload_mismatches=0",
					format.tag()
				);
				if mode == "positive" {
					let stem = format!("fixtures/{}-normal-{rows}x{cols}", format.tag());
					fs::write(format!("{stem}.weights.bin"), bytes16(&weights)).unwrap();
					fs::write(format!("{stem}.reference.bin"), expected_bytes(&expected)).unwrap();
					fs::write(format!("{stem}.y.bin"), bytes32(&y)).unwrap();
				}
			}
			for (rows, cols) in [(1u32, 1u32), (7, 17), (9, 33), (17, 257), (33, 1003)] {
				let (weights, expected) = subnormal_fixture(format, rows as usize, cols as usize);
				let x: Vec<f32> = (0..cols as usize).map(|k| xnum(k) as f32 / 8.0).collect();
				let (y, guard) = gpu(program[1], rows, cols, &weights, &x);
				let bad = y.iter().zip(&expected).filter(|(a, b)| !matches(**a, **b)).count();
				mismatches += bad;
				guards += guard;
				let expected_first = match expected[0] {
					Expected::Bits(bits) => bits,
					Expected::Nan => 0x7fc00000,
				};
				println!(
					"format={} mode={mode} case=subnormal rows={rows} cols={cols} mismatches={bad} guard_mismatches={guard} upload_mismatches=0 first_actual_bits={:08x} first_reference_bits={expected_first:08x}",
					format.tag(),
					y[0].to_bits()
				);
				if mode == "positive" {
					let stem = format!("fixtures/{}-subnormal-{rows}x{cols}", format.tag());
					fs::write(format!("{stem}.weights.bin"), bytes16(&weights)).unwrap();
					fs::write(format!("{stem}.reference.bin"), expected_bytes(&expected)).unwrap();
					fs::write(format!("{stem}.y.bin"), bytes32(&y)).unwrap();
				}
			}
		}
		check(cuda_unload(program[0]));
		check(cuda_close(device.context));
		println!("format={} mode={mode} total_mismatches={mismatches} total_guard_mismatches={guards}", format.tag());
		std::process::exit(i32::from(mismatches + guards != 0));
	}
}
