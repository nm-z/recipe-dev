//! FP8 storage codecs shared by the runtime and template generator.

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Encoding {
	E4M3,
	E5M2,
}

impl Encoding {
	fn layout(self) -> (u32, i32, u64, u64, u64) {
		const E4M3: ([u8; 3], [u8; 3]) = (crate::encoding::fields("fp8-e4m3"), crate::encoding::fields("fp8-e4m3-special"));
		const E5M2: ([u8; 3], [u8; 3]) = (crate::encoding::fields("fp8-e5m2"), crate::encoding::fields("fp8-e5m2-special"));
		let ([sign, exponent, fraction], [largest, nan, infinity]) = match self {
			Self::E4M3 => E4M3,
			Self::E5M2 => E5M2,
		};
		assert!(sign == 1 && exponent + fraction == 7, "FP8 encoding must occupy eight bits");
		(u32::from(fraction), (1 << (exponent - 1)) - 1, u64::from(largest), u64::from(nan), u64::from(infinity))
	}
	pub(crate) fn pack(self, value: f64) -> u64 {
		let sign = (value.to_bits() >> 63) << 7;
		let (man, bias, largest, nan, infinity) = self.layout();
		if value.is_nan() { return sign | nan; }
		if value.is_infinite() {
			return sign | infinity;
		}
		let magnitude = value.abs();
		if magnitude == 0.0 { return sign; }
		if magnitude >= self.unpack(largest) { return sign | largest; }
		let exponent = ((magnitude.to_bits() >> 52) & 2047) as i32 - 1023;
		let target = exponent + bias;
		let bits = if target <= 0 {
			(magnitude * 2.0_f64.powi(bias + man as i32 - 1)).round_ties_even() as u64
		} else {
			let significand = (magnitude * 2.0_f64.powi(man as i32 - exponent)).round_ties_even() as u64;
			(((target - 1) as u64) << man) + significand
		};
		sign | bits.min(largest)
	}

	pub(crate) fn unpack(self, bits: u64) -> f64 {
		let (man, bias, largest, _, infinity) = self.layout();
		let mask = (1 << (7 - man)) - 1;
		let magnitude = bits & 127;
		if magnitude > largest && magnitude != infinity { return f64::NAN; }
		let exponent = ((bits >> man) & mask) as i32;
		let fraction = bits & ((1 << man) - 1);
		let value = if infinity > largest && magnitude == infinity {
			f64::INFINITY
		} else if exponent == 0 {
			fraction as f64 * 2.0_f64.powi(1 - bias - man as i32)
		} else {
			((1 << man) + fraction) as f64 * 2.0_f64.powi(exponent - bias - man as i32)
		};
		if bits & 128 != 0 { -value } else { value }
	}
}

#[cfg(test)]
mod tests {
	use super::Encoding::*;
	#[test]
	fn all_finite_codes_round_trip() {
		for format in [E4M3, E5M2] {
			for bits in 0..256 {
				let value = format.unpack(bits);
				if !value.is_nan() { assert_eq!(format.pack(value), bits, "{format:?} {bits}"); }
			}
		}
	}
	#[test]
	fn range_subnormals_and_even_ties() {
		assert_eq!(E4M3.unpack(126), 448.0);
		assert_eq!(E4M3.pack(500.0), 126);
		assert_eq!(E4M3.unpack(1), 2.0_f64.powi(-9));
		assert_eq!(E4M3.pack(1.0625), 56);
		assert_eq!(E4M3.pack(1.1875), 58);
		assert_eq!(E5M2.unpack(123), 57344.0);
		assert_eq!(E5M2.unpack(1), 2.0_f64.powi(-16));
		assert_eq!(E5M2.pack(1.125), 60);
		assert_eq!(E5M2.pack(1.375), 62);
	}
}
