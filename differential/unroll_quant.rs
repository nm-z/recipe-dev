use std::fs;

fn main() {
	let root = "/home/nate/codex/asm-port/recipe-exch/differential";
	fs::create_dir_all(format!("{root}/ordered-unroll/src")).unwrap();
	for kind in ["q6", "iq2"] {
		let mut source = fs::read_to_string(format!("{root}/ordered-quant/src/ptx_{kind}.s")).unwrap();
		let mut fast = String::new();
		if kind == "q6" {
			source = source.replace("%h<2>", "%h<4>").replace("%r<26>", "%r<30>").replace("%f<10>", "%f<25>");
			fast.push_str(concat!(
				"sub.u64 %a17,%a16,%a13;\nsetp.lt.u64 %p2,%a17,16;\n@%p2 bra LOOP;\n",
				"cvt.u32.u64 %r10,%a13;\nand.b32 %r11,%r10,255;\nshr.u32 %r13,%r11,7;\nshr.u32 %r14,%r11,5;\nand.b32 %r14,%r14,3;\nand.b32 %r8,%r11,31;\n",
				"and.b32 %r15,%r14,1;\nshl.b32 %r15,%r15,5;\nshl.b32 %r16,%r13,6;\nadd.u32 %r16,%r16,%r15;\nadd.u32 %r16,%r16,%r8;\n",
				"cvt.u64.u32 %a6,%r16;\nadd.u64 %a6,%a5,%a6;\nshl.b32 %r16,%r13,5;\nadd.u32 %r16,%r16,%r8;\ncvt.u64.u32 %a7,%r16;\nadd.u64 %a7,%a5,%a7;\n",
				"shr.u32 %r18,%r14,1;\nshl.b32 %r18,%r18,2;\nshl.b32 %r20,%r14,1;\nadd.u32 %r23,%r18,8;\nadd.u32 %r24,%r20,8;\n",
				"mul.wide.u32 %a9,%r10,4;\nadd.u64 %a9,%a2,%a9;\n"
			));
			for vector in 0..4 {
				let f = 9 + vector * 4;
				fast.push_str(&format!("ld.global.v4.f32 {{%f{f},%f{},%f{},%f{}}},[%a9+{}];\n", f + 1, f + 2, f + 3, vector * 16));
			}
			for pair in 0..8 {
				fast.push_str(&format!("ld.global.b16 %h2,[%a6+{}];\nld.global.b16 %h3,[%a7+{}];\ncvt.u32.u16 %r26,%h2;\ncvt.u32.u16 %r27,%h3;\n", pair * 2, 128 + pair * 2));
				for byte in 0..2 {
					let (low, high) = if byte == 0 { (18, 20) } else { (23, 24) };
					fast.push_str(&format!("shr.u32 %r17,%r26,%r{low};\nand.b32 %r17,%r17,15;\nshr.u32 %r19,%r27,%r{high};\nand.b32 %r19,%r19,3;\n"));
					fast.push_str("shl.b32 %r19,%r19,4;\nor.b32 %r17,%r17,%r19;\nsub.s32 %r17,%r17,32;\ncvt.rn.f32.s32 %f4,%r17;\nmul.rn.f32 %f4,%f3,%f4;\n");
					fast.push_str(&format!("fma.rn.f32 %f8,%f4,%f{},%f8;\n", 9 + pair * 2 + byte));
				}
			}
			fast.push_str("add.u64 %a13,%a13,16;\nbra GROUP;\n");
		} else {
			source = source.replace("%f<8>", "%f<16>");
			fast.push_str("sub.u64 %a16,%a15,%a17;\nsetp.lt.u64 %p2,%a16,8;\n@%p2 bra LOOP;\ncvt.u32.u64 %r10,%a17;\nmul.wide.u32 %a10,%r10,4;\nadd.u64 %a10,%a2,%a10;\n");
			for vector in 0..2 {
				let f = 8 + vector * 4;
				fast.push_str(&format!("ld.global.v4.f32 {{%f{f},%f{},%f{},%f{}}},[%a10+{}];\n", f + 1, f + 2, f + 3, vector * 16));
			}
			for component in 0..8 {
				fast.push_str(&format!("ld.const.u8 %r21,[%a9+{component}];\ncvt.rn.f32.u32 %f4,%r21;\nmul.rn.f32 %f4,%f3,%f4;\nshr.u32 %r22,%r20,{component};\n"));
				fast.push_str("and.b32 %r22,%r22,1;\nsetp.ne.u32 %p3,%r22,0;\n@%p3 neg.f32 %f4,%f4;\n");
				fast.push_str(&format!("fma.rn.f32 %f6,%f4,%f{},%f6;\n", 8 + component));
			}
			fast.push_str("add.u64 %a17,%a17,8;\nbra SUBGROUP;\n");
		}
		let position = source.find("\t.ascii \"LOOP:\\n").unwrap();
		let assembly: String = fast.lines().map(|line| format!("\t.ascii {:?}\n", format!("{line}\n"))).collect();
		source.insert_str(position, &assembly);
		fs::write(format!("{root}/ordered-unroll/src/ptx_{kind}.s"), source).unwrap();
	}
	fs::copy(format!("{root}/ordered-quant/asm_matvec.rs"), format!("{root}/ordered-unroll/asm_matvec.rs")).unwrap();
}
