use std::fs;
fn floats(path: &str) -> Vec<f32> { fs::read(path).unwrap().chunks_exact(4).map(|b| f32::from_le_bytes(b.try_into().unwrap())).collect() }
fn main() {
	let root = std::env::args().nth(1).unwrap();
	let shape = fs::read_to_string(format!("{root}/shape.txt")).unwrap();
	let dims = shape.split_whitespace().map(|x| x.parse::<usize>().unwrap()).collect::<Vec<_>>();
	let bytes = fs::read(format!("{root}/weights.bin")).unwrap();
	let weights = bytes.chunks_exact(2).map(|b| {
		let bits = u16::from_le_bytes(b.try_into().unwrap());
		let sign = (bits as u32 & 0x8000) << 16;
		let exp = (bits >> 10) & 31;
		let mut frac = (bits & 1023) as u32;
		f32::from_bits(if exp == 0 { if frac == 0 { sign } else { let mut e = 113u32; while frac & 1024 == 0 { frac <<= 1; e -= 1 } sign | e << 23 | (frac & 1023) << 13 } } else if exp == 31 { sign | 0x7f800000 | frac << 13 } else { sign | (exp as u32 + 112) << 23 | frac << 13 })
	}).collect::<Vec<_>>();
	let x = floats(&format!("{root}/input.bin"));
	let reference = floats(&format!("{root}/recipe-output.bin"));
	let assembly = floats(&format!("{root}/assembly-output.bin"));
	assert_eq!(reference.len(), dims[0]); assert_eq!(assembly.len(), dims[0]);
	for model in ["strided_fma_butterfly", "strided_mul_add_butterfly", "consecutive_fma_ordered"] {
		let mut output = Vec::new();
		for row in 0..dims[0] {
			let mut total = 0f32;
			if model == "consecutive_fma_ordered" {
				for tile in (0..dims[1]).step_by(1024) {
					for lane in 0..32 {
						let mut partial = 0f32;
						for k in tile + lane * 32..(tile + (lane + 1) * 32).min(dims[1]) { partial = weights[row * dims[1] + k].mul_add(x[k], partial) }
						total += partial;
					}
				}
			} else {
				let mut lanes = [0f32; 32];
				for lane in 0..32 {
					for k in (lane..dims[1]).step_by(32) {
						let w = weights[row * dims[1] + k];
						lanes[lane] = if model == "strided_fma_butterfly" { w.mul_add(x[k], lanes[lane]) } else { let product = std::hint::black_box(w * x[k]); lanes[lane] + product };
					}
				}
				for offset in [16, 8, 4, 2, 1] { let previous = lanes; for lane in 0..32 { lanes[lane] = previous[lane] + previous[lane ^ offset] } }
				total = lanes[0];
			}
			output.push(total);
		}
		let count = |other: &[f32]| output.iter().zip(other).filter(|(a, b)| a.to_bits() != b.to_bits()).count();
		println!("model={model} values={} reference_bit_mismatches={} assembly_bit_mismatches={}", output.len(), count(&reference), count(&assembly));
	}
}
