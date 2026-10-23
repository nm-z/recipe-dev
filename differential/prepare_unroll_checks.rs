use std::fs;

fn main() {
	let root = "/home/nate/codex/asm-port/recipe-exch/differential";
	for kind in ["q6", "iq2"] {
		let mut source = fs::read_to_string(format!("{root}/ordered-quant/check_{kind}.rs")).unwrap();
		let fast = if kind == "q6" {
			concat!(
				"\"negative-fast-high\" => Some((\"shr.u32 %r19,%r27,%r20;\", \"shr.u32 %r19,%r27,0;\")),\n",
				"\"negative-fast-low\" => Some((\"shr.u32 %r17,%r26,%r18;\", \"shr.u32 %r17,%r26,0;\")),\n",
				"\"negative-fast-input\" => Some((\"fma.rn.f32 %f8,%f4,%f9,%f8;\", \"fma.rn.f32 %f8,%f4,%f10,%f8;\")),\n"
			)
		} else {
			"\"negative-fast-input\" => Some((\"fma.rn.f32 %f6,%f4,%f8,%f6;\", \"fma.rn.f32 %f6,%f4,%f9,%f6;\")),\n"
		};
		source = source.replace("\"positive\" => None,", &format!("{fast}\t\t\t\"positive\" => None,"));
		source = source.replace(
			"assert_eq!(text.matches(a).count(), 1);",
			"let expected = if mode == \"negative-fast-high\" || mode == \"negative-fast-low\" { 8 } else { 1 }; assert_eq!(text.matches(a).count(), expected);"
		);
		fs::write(format!("{root}/ordered-unroll/check_{kind}.rs"), source).unwrap();
	}
	fs::copy(format!("{root}/ordered-quant/check_ordered_bounds.rs"), format!("{root}/ordered-unroll/check_ordered_bounds.rs")).unwrap();
	let source = fs::read_to_string(format!("{root}/ordered-quant/asm_matvec.rs")).unwrap();
	let launch = "ck(cuda_launch(program[1],rows.div_ceil(256),256,params.as_mut_ptr()));ck(cuda_sync());";
	assert_eq!(source.matches(launch).count(), 1);
	let mut source = source.replace(launch, "let rate=measure(program[1],rows.div_ceil(256),params.as_mut_ptr());println!(\"measured_units=64 kernel_rate_per_s={rate:.9e}\");ck(cuda_sync());");
	source.push_str(r#"
unsafe fn measure(kernel: usize, blocks: u32, args: *mut *mut c_void) -> f64 {
	unsafe {
		let lib = dlopen(c"libcuda.so.1".as_ptr(), 2); assert!(!lib.is_null());
		let create: extern "C" fn(*mut usize, u32) -> i32 = std::mem::transmute(dlsym(lib, c"cuEventCreate".as_ptr()));
		let record: extern "C" fn(usize, usize) -> i32 = std::mem::transmute(dlsym(lib, c"cuEventRecord".as_ptr()));
		let sync: extern "C" fn(usize) -> i32 = std::mem::transmute(dlsym(lib, c"cuEventSynchronize".as_ptr()));
		let elapsed: extern "C" fn(*mut f32, usize, usize) -> i32 = std::mem::transmute(dlsym(lib, c"cuEventElapsedTime".as_ptr()));
		let destroy: extern "C" fn(usize) -> i32 = std::mem::transmute(dlsym(lib, c"cuEventDestroy_v2".as_ptr()));
		let (mut begin, mut end) = (0usize, 0usize); ck(create(&mut begin, 0)); ck(create(&mut end, 0)); ck(record(begin, 0));
		for _ in 0..64 { ck(cuda_launch(kernel, blocks, 256, args)); }
		ck(record(end, 0)); ck(sync(end)); let mut ms = 0f32; ck(elapsed(&mut ms, begin, end)); assert!(ms.is_finite() && ms > 0.0);
		ck(destroy(begin)); ck(destroy(end)); ck(dlclose(lib)); 64.0 / (ms as f64 / 1000.0)
	}
}
"#);
	for packet in ["ordered-quant", "ordered-unroll"] {
		fs::write(format!("{root}/{packet}/bench_matvec.rs"), &source).unwrap();
	}
}
