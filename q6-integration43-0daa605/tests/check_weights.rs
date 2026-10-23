unsafe extern "C" {
	fn weight_half(bits: u32) -> f32;
	fn weight_row_decode(out: *mut f32, input: *const u8, columns: u32, kind: u32) -> isize;
}

const CANARY: u32 = 0x7fc12345;
const GUARD: usize = 16;

unsafe fn syscall3(number: usize, a: usize, b: usize, c: usize) -> isize {
	let result: isize;
	unsafe { std::arch::asm!("syscall", inlateout("rax") number => result, in("rdi") a, in("rsi") b, in("rdx") c, lateout("rcx") _, lateout("r11") _, options(nostack)); }
	result
}

struct GuardedInput { mapping: usize, bytes: usize, pointer: *const u8 }
impl GuardedInput {
	fn new(data: &[u8]) -> Self {
		let payload = data.len().max(1).div_ceil(4096) * 4096;
		let bytes = payload + 8192;
		let address: isize;
		unsafe {
			std::arch::asm!("syscall", inlateout("rax") 9usize => address, in("rdi") 0usize, in("rsi") bytes, in("rdx") 3usize, in("r10") 34usize, in("r8") usize::MAX, in("r9") 0usize, lateout("rcx") _, lateout("r11") _, options(nostack));
			assert!(address > 0);
			let mapping = address as usize;
			assert_eq!(syscall3(10, mapping, 4096, 0), 0);
			assert_eq!(syscall3(10, mapping + 4096 + payload, 4096, 0), 0);
			let pointer = (mapping + 4096 + payload - data.len()) as *mut u8;
			if !data.is_empty() { std::ptr::copy_nonoverlapping(data.as_ptr(), pointer, data.len()); }
			assert_eq!(syscall3(10, mapping + 4096, payload, 1), 0);
			Self { mapping, bytes, pointer }
		}
	}
}
impl Drop for GuardedInput {
	fn drop(&mut self) { assert_eq!(unsafe { syscall3(11, self.mapping, self.bytes, 0) }, 0); }
}

#[derive(Clone, Copy)]
enum Expected { Bits(u32), Nan(bool) }
fn ieee_value(sign: bool, exponent: u32, mantissa: u32, fraction_bits: u32, bias: i32) -> Expected {
	if exponent == (2 * bias + 1) as u32 {
		if mantissa != 0 { return Expected::Nan(sign); }
		return Expected::Bits(if sign { f32::NEG_INFINITY.to_bits() } else { f32::INFINITY.to_bits() });
	}
	let fraction = mantissa as f64 / (2f64).powi(fraction_bits as i32);
	let magnitude = if exponent == 0 { fraction * (2f64).powi(1 - bias) } else { (1.0 + fraction) * (2f64).powi(exponent as i32 - bias) };
	let signed = if sign { -magnitude } else { magnitude };
	Expected::Bits((signed as f32).to_bits())
}
fn half(bits: u16) -> Expected { ieee_value(bits & 0x8000 != 0, ((bits >> 10) & 31) as u32, (bits & 1023) as u32, 10, 15) }
fn bf16(bits: u16) -> Expected { ieee_value(bits & 0x8000 != 0, ((bits >> 7) & 255) as u32, (bits & 127) as u32, 7, 127) }
fn half_finite(bits: u16) -> f64 {
	let sign = if bits & 0x8000 == 0 { 1.0 } else { -1.0 };
	let exponent = ((bits >> 10) & 31) as i32;
	let mantissa = (bits & 1023) as f64;
	assert_ne!(exponent, 31);
	if exponent == 0 { sign * mantissa * (2f64).powi(-24) } else { sign * (1.0 + mantissa / 1024.0) * (2f64).powi(exponent - 15) }
}
fn matches(actual: f32, expected: Expected) -> bool {
	match expected {
		Expected::Bits(bits) => actual.to_bits() == bits,
		Expected::Nan(sign) => actual.is_nan() && (actual.to_bits() >> 31 != 0) == sign,
	}
}
fn check_row(label: &str, input: &[u8], expected: &[Expected], kind: u32) {
	let protected = GuardedInput::new(input);
	let mut out = vec![f32::from_bits(CANARY); expected.len() + 2 * GUARD];
	let status = unsafe { weight_row_decode(out.as_mut_ptr().add(GUARD), protected.pointer, expected.len() as u32, kind) };
	assert_eq!(status, 0, "{label}: return status");
	assert!(out[..GUARD].iter().chain(&out[GUARD + expected.len()..]).all(|v| v.to_bits() == CANARY), "{label}: output guards");
	for (index, (actual, expected)) in out[GUARD..GUARD + expected.len()].iter().zip(expected).enumerate() {
		assert!(matches(*actual, *expected), "{label}: index={index} actual_bits={:08x}", actual.to_bits());
	}
}
fn invalid(columns: u32, kind: u32, status: isize) {
	let mut out = [f32::from_bits(CANARY); 32];
	let actual = unsafe { weight_row_decode(out.as_mut_ptr().add(GUARD), std::ptr::null(), columns, kind) };
	assert_eq!(actual, status, "invalid columns={columns} kind={kind}");
	assert!(out.iter().all(|v| v.to_bits() == CANARY), "invalid call wrote output");
}

const HALF_SCALES: [u16; 12] = [0x3555, 0x2e66, 0x3c01, 0xb955, 0x0001, 0x03ff, 0x0400, 0x7bff, 0x8001, 0xfbff, 0x0000, 0x8000];
fn q4_quant(block: usize, k: usize, seed: usize) -> u8 { ((k * 11 + (k / 32) * 5 + block * 3 + seed * 7) % 16) as u8 }
fn q4_scale(block: usize, group: usize, seed: usize) -> u8 { ((group * 13 + block * 7 + seed * 19) % 64) as u8 }
fn q4_min(block: usize, group: usize, seed: usize) -> u8 { ((group * 23 + block * 11 + seed * 3 + 9) % 64) as u8 }
fn q6_quant(block: usize, k: usize, seed: usize) -> u8 { ((k * 13 + (k / 16) * 7 + (k / 128) * 9 + block * 19 + seed * 11) % 64) as u8 }
fn q6_scale(block: usize, group: usize, seed: usize) -> i8 {
	[-128, -127, -65, -33, -2, -1, 0, 1, 2, 5, 17, 31, 63, 64, 126, 127][(group + block * 3 + seed) % 16]
}
fn q4_fixture(blocks: usize, seed: usize) -> (Vec<u8>, Vec<Expected>) {
	let mut input = vec![0u8; blocks * 144]; let mut expected = Vec::with_capacity(blocks * 256);
	for b in 0..blocks {
		let raw = &mut input[b * 144..][..144];
		let dh = HALF_SCALES[(seed + b) % HALF_SCALES.len()]; let mh = HALF_SCALES[(seed * 3 + b + 1) % HALF_SCALES.len()];
		raw[..2].copy_from_slice(&dh.to_le_bytes()); raw[2..4].copy_from_slice(&mh.to_le_bytes());
		for g in 0..4 {
			raw[4 + g] = q4_scale(b,g,seed) | ((q4_scale(b,g+4,seed) / 16) * 64);
			raw[8 + g] = q4_min(b,g,seed) | ((q4_min(b,g+4,seed) / 16) * 64);
			raw[12 + g] = (q4_scale(b,g+4,seed) % 16) | ((q4_min(b,g+4,seed) % 16) * 16);
		}
		for pair in 0..4 {
			for lane in 0..32 { raw[16 + pair*32 + lane] = q4_quant(b,pair*64+lane,seed) | (q4_quant(b,pair*64+lane+32,seed) * 16); }
		}
		for k in 0..256 {
			let value = half_finite(dh) * q4_scale(b,k/32,seed) as f64 * q4_quant(b,k,seed) as f64 - half_finite(mh) * q4_min(b,k/32,seed) as f64;
			expected.push(Expected::Bits((value as f32).to_bits()));
		}
	}
	(input,expected)
}
fn q6_fixture(blocks: usize, seed: usize) -> (Vec<u8>, Vec<Expected>) {
	let mut input = vec![0u8; blocks * 210]; let mut expected = Vec::with_capacity(blocks * 256);
	for b in 0..blocks {
		let raw = &mut input[b * 210..][..210]; let dh = HALF_SCALES[(seed+b) % HALF_SCALES.len()];
		for g in 0..16 { raw[192+g] = q6_scale(b,g,seed) as u8; }
		raw[208..].copy_from_slice(&dh.to_le_bytes());
		for half in 0..2 {
			for lane in 0..32 {
				let k=half*128+lane;let a=q6_quant(b,k,seed);let bb=q6_quant(b,k+32,seed);let c=q6_quant(b,k+64,seed);let d=q6_quant(b,k+96,seed);
				raw[half*64+lane]=(a%16)|((c%16)*16);raw[half*64+lane+32]=(bb%16)|((d%16)*16);
				raw[128+half*32+lane]=(a/16)|((bb/16)*4)|((c/16)*16)|((d/16)*64);
			}
		}
		for k in 0..256 {
			let value=half_finite(dh)*q6_scale(b,k/16,seed) as f64*(q6_quant(b,k,seed) as i32-32) as f64;
			expected.push(Expected::Bits((value as f32).to_bits()));
		}
	}
	(input,expected)
}
fn q8_fixture(blocks: usize, seed: usize) -> (Vec<u8>, Vec<Expected>) {
	let mut input=vec![0u8;blocks*34];let mut expected=Vec::with_capacity(blocks*32);
	for b in 0..blocks {
		let raw=&mut input[b*34..][..34];let dh=HALF_SCALES[(seed+b)%HALF_SCALES.len()];raw[..2].copy_from_slice(&dh.to_le_bytes());
		for k in 0..32 {
			let q=((k*29+b*13+seed*7)%256) as u8 as i8;
			raw[2+k]=q as u8;
			expected.push(Expected::Bits(((half_finite(dh)*q as f64) as f32).to_bits()));
		}
	}
	(input,expected)
}

fn main() {
	let mut bits=Vec::with_capacity(131072);let mut half_expected=Vec::with_capacity(65536);let mut bfloat_expected=Vec::with_capacity(65536);
	for raw in 0..=u16::MAX {
		let direct=unsafe{weight_half(raw as u32)};assert!(matches(direct,half(raw)),"weight_half bits={raw:04x} got={:08x}",direct.to_bits());
		bits.extend_from_slice(&raw.to_le_bytes());half_expected.push(half(raw));bfloat_expected.push(bf16(raw));
	}
	check_row("f16_all_patterns",&bits,&half_expected,1);check_row("bf16_all_patterns",&bits,&bfloat_expected,30);
	println!("f16 patterns=65536 direct=0 row=0 guards=0");println!("bf16 patterns=65536 mismatches=0 guards=0");
	let mut f32_input=Vec::new();let mut f32_expected=Vec::new();let mut seed=0x234abc01u32;
	for raw in [0,0x80000000,1,0x007fffff,0x00800000,0x7f7fffff,0x7f800000,0xff800000,0x7fc12345,0x7f812345] {
		f32_input.extend_from_slice(&u32::to_le_bytes(raw));f32_expected.push(Expected::Bits(raw));
	}
	for _ in 0..512 { seed^=seed<<13;seed^=seed>>17;seed^=seed<<5;f32_input.extend_from_slice(&seed.to_le_bytes());f32_expected.push(Expected::Bits(seed)); }
	check_row("f32_copy",&f32_input,&f32_expected,0);println!("f32 values=522 mismatches=0 guards=0");
	let mut cases=0;
	for seed in 0..HALF_SCALES.len() {
		for blocks in [1,2,5,6] {
			let (input,expected)=q4_fixture(blocks,seed);check_row("q4_K",&input,&expected,12);
			let (input,expected)=q6_fixture(blocks,seed);check_row("q6_K",&input,&expected,14);
			cases+=2;
		}
		for blocks in [1,2,5,48] {
			let (input,expected)=q8_fixture(blocks,seed);check_row("q8_0",&input,&expected,8);cases+=1;
		}
	}
	println!("quantized cases={cases} q4_K=48 q6_K=48 q8_0=48 mismatches=0 guards=0 embedding_columns=1536");
	for kind in [0,1,8,12,14,30] { check_row("zero_length",&[],&[],kind); }
	let mut invalid_cases=0;
	for columns in [1,2,31,33,63,65,255,257,u32::MAX] { invalid(columns,8,-22);invalid_cases+=1; }
	for kind in [12,14] {for columns in [1,31,32,128,255,257,511,513,u32::MAX]{invalid(columns,kind,-22);invalid_cases+=1;}}
	for kind in [2,3,7,9,11,13,15,16,29,31,u32::MAX] {for columns in [0,1,32,256]{invalid(columns,kind,-95);invalid_cases+=1;}}
	println!("invalid cases={invalid_cases} wrong_status=0 output_writes=0 zero_length=6");
}
