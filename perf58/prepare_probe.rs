use std::fs;

fn main() {
	let mut source = fs::read_to_string("../differential/ordered-unroll/bench_clock.rs").unwrap();
	source = source.replace("assert_eq!(args.len(),3);", "assert_eq!(args.len(),4);let lanes:u32=args[3].parse().unwrap();assert!(matches!(lanes,1|32));");
	source = source.replace("let kind=&args[1];let root=&args[2];", "let kind=&args[1];assert_eq!(kind,\"q6\");let root=&args[2];");
	let begin = source.find("let emit:unsafe extern").unwrap();
	let end = source[begin..].find(";\n\tlet mut len").unwrap() + begin + 1;
	source.replace_range(begin..end, "let emit=ptx_emit_matvec_q6_k;");
	let mut lines = Vec::new();
	for line in source.lines() {
		if line.contains("fn ptx_emit_matvec") { continue; }
		lines.push(line.to_string());
	}
	source = lines.join("\n");
	source = source.replace("unsafe extern \"C\" {", "unsafe extern \"C\" {\n\tfn ptx_emit_matvec_q6_k(out:*mut u8,sm:u32,name:*const u8)->usize;");
	source = source.replace("String::from_utf8(ptx[..len].to_vec()).unwrap()", "String::from_utf8(ptx[..len].to_vec()).unwrap().replace(\", \",\",\")");
	source = source.replace("let mut clock=[u64::MAX,0];", "let mut clock=vec![0u64;64];for record in clock.chunks_exact_mut(2){record[0]=u64::MAX;}");
	source = source.replace("ck(cuda_alloc(&mut dt,16));ck(cuda_upload(dt,clock.as_ptr().cast(),16));", "ck(cuda_alloc(&mut dt,clock.len()*8));let timing_base=dt;ck(cuda_upload(dt,clock.as_ptr().cast(),clock.len()*8));");
	source = source.replace(
		"for _ in 0..64{ck(cuda_launch(program[1],rows.div_ceil(256),256,params.as_mut_ptr()));}",
		"for iteration in 0..32{dt=timing_base+iteration*16;ck(cuda_launch(program[1],rows.div_ceil(256/lanes),256,params.as_mut_ptr()));}"
	);
	let begin = source.find("ck(cuda_download(clock.as_mut_ptr().cast(),dt,16));").unwrap();
	let end = source[begin..].find("let guard=y[").unwrap() + begin;
	source.replace_range(begin..end, concat!(
		"ck(cuda_download(clock.as_mut_ptr().cast(),timing_base,clock.len()*8));let mut total=0u128;",
		"for pair in clock.chunks_exact(2){assert!(pair[1]>pair[0]);total+=(pair[1]-pair[0])as u128;}",
		"std::fs::write(format!(\"{root}/clock-per-dispatch.bin\"),clock.iter().flat_map(|v|v.to_le_bytes()).collect::<Vec<_>>()).unwrap();",
		"let rate=32e9/total as f64;println!(\"measured_units=32 instrumented_device_span_rate_per_s={rate:.9e} lanes_per_row={lanes} clock=globaltimer reduction=atomic_min_max\");ck(cuda_free(timing_base));"
	));
	fs::write("probe_q6.rs", source).unwrap();
}
