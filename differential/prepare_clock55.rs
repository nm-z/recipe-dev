use std::fs;

fn main() {
	let root = "/home/nate/codex/asm-port/recipe-exch/differential";
	let mut source = fs::read_to_string(format!("{root}/ordered-quant/asm_matvec.rs")).unwrap();
	source = source.replace("let len=emit", "let mut len=emit");
	let instrument = r#"
	let mut text=String::from_utf8(ptx[..len].to_vec()).unwrap();
	assert_eq!(text.matches(".param .u32 cols)").count(),1);
	text=text.replace(".param .u32 cols)",".param .u32 cols,.param .u64 timing)");
	let begin=concat!(
		".reg .b64 %stamp<4>;\n.reg .u32 %stamp_tid;\n.reg .pred %stamp_zero;\n",
		"ld.param.u64 %stamp1,[timing];\nmov.u32 %stamp_tid,%tid.x;\nsetp.eq.u32 %stamp_zero,%stamp_tid,0;\n",
		"@%stamp_zero mov.u64 %stamp2,%globaltimer;\n@%stamp_zero atom.global.min.u64 %stamp3,[%stamp1],%stamp2;\n"
	);
	assert_eq!(text.matches("ld.param.u64 %a1,[w];").count(),1);
	text=text.replace("ld.param.u64 %a1,[w];",&format!("{begin}ld.param.u64 %a1,[w];"));
	let end=concat!(
		"DONE:\nbar.sync 0;\n@%stamp_zero mov.u64 %stamp2,%globaltimer;\nadd.u64 %stamp1,%stamp1,8;\n",
		"@%stamp_zero atom.global.max.u64 %stamp3,[%stamp1],%stamp2;\nret;"
	);
	assert_eq!(text.matches("DONE:\nret;").count(),1);text=text.replace("DONE:\nret;",end);
	ptx=text.into_bytes();len=ptx.len();ptx.push(0);
"#;
	source = source.replace("assert!(len<ptx.len());", &format!("assert!(len<ptx.len());{instrument}"));
	source = source.replace("let mut params=", "let mut clock=[u64::MAX,0];let mut dt=0;ck(cuda_alloc(&mut dt,16));ck(cuda_upload(dt,clock.as_ptr().cast(),16));let mut params=");
	source = source.replace("(&mut cols as*mut u32).cast()]", "(&mut cols as*mut u32).cast(),(&mut dt as*mut u64).cast()]");
	source = source.replace(
		"ck(cuda_launch(program[1],rows.div_ceil(256),256,params.as_mut_ptr()));ck(cuda_sync());",
		"for _ in 0..64{ck(cuda_launch(program[1],rows.div_ceil(256),256,params.as_mut_ptr()));}ck(cuda_sync());"
	);
	let measure = concat!(
		"ck(cuda_download(clock.as_mut_ptr().cast(),dt,16));assert!(clock[1]>clock[0]);",
		"std::fs::write(format!(\"{root}/clock.bin\"),clock.iter().flat_map(|v|v.to_le_bytes()).collect::<Vec<_>>()).unwrap();",
		"let rate=64e9/(clock[1]-clock[0])as f64;println!(\"measured_units=64 kernel_rate_per_s={rate:.9e} clock=globaltimer reduction=atomic_min_max\");ck(cuda_free(dt));"
	);
	source = source.replace("let guard=y[", &format!("{measure}let guard=y["));
	for packet in ["ordered-quant", "ordered-unroll"] {
		fs::write(format!("{root}/{packet}/bench_clock.rs"), &source).unwrap();
	}
}
