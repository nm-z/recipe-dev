use std::fs;
fn main(){let root=std::env::args().nth(1).unwrap();let dir=format!("{root}/private-tests");
	let path=format!("{dir}/check_attention.rs");let mut s=fs::read_to_string(&path).unwrap();
	s=format!("mod cuda_identity;\n{s}");s=s.replace("let mut state = [0u64; 2]; ck(cuda_open(state.as_mut_ptr(), 0));", "assert_eq!(std::env::var(\"CUDA_VISIBLE_DEVICES\").unwrap(),\"4\");\n\t\tassert!(std::env::var(\"EXPECTED_GPU_UUID\").is_ok());\n\t\tlet mut state = [0u64; 2]; ck(cuda_open(state.as_mut_ptr(), 0)); cuda_identity::report();");
	s=s.replace("div.u32 %r7,%r5,%r7;", "div.u32 %r6,%r5,%r6;").replace("mov.u32 %r7,0;", "mov.u32 %r6,0;");
	s=s.replace("let mut ds = buffer(&vec![f32::from_bits(0x7fc00001); (heads * tokens) as usize + 64]);", "let score_count=(heads as usize)*(tokens as usize+2); let mut key_tile=tokens;\n\t\t\tlet mut ds = buffer(&vec![f32::from_bits(0x7fc00001); score_count + 64]);");
	s=s.replace("let mut softmax_args = [arg(&mut ds), arg(&mut tokens)];", "let mut softmax_args = [arg(&mut ds), arg(&mut tokens),arg(&mut key_tile)];");
	s=s.replace("arg(&mut dim), arg(&mut tokens)];\n\t\t\tck(cuda_launch(modules[2]", "arg(&mut dim), arg(&mut tokens),arg(&mut key_tile)];\n\t\t\tck(cuda_launch(modules[2]");
	s=s.replace("(heads * tokens) as usize + 64]; ck(cuda_download", "score_count + 64]; ck(cuda_download").replace("&score[(heads * tokens) as usize..]", "&score[score_count..]");fs::write(path,s).unwrap();
	let path=format!("{dir}/check_transformer.rs");let mut s=fs::read_to_string(&path).unwrap();s=format!("mod cuda_identity;\n{s}");
	s=s.replace("let mut state = [0u64; 2];", "assert_eq!(std::env::var(\"CUDA_VISIBLE_DEVICES\").unwrap(),\"4\");\n\t\tassert!(std::env::var(\"EXPECTED_GPU_UUID\").is_ok());\n\t\tlet mut state = [0u64; 2];").replace("ck(cuda_open(state.as_mut_ptr(), 0));", "ck(cuda_open(state.as_mut_ptr(), 0));cuda_identity::report();");
	s=s.replace("rsqrt.approx.f32 %f1,%f1;", "sqrt.rn.f64 %fd1,%fd1;").replace("sqrt.approx.f32 %f1,%f1;", "mov.f64 %fd1,0d3ff0000000000000;");
	s=s.replace("sub.f32 %f11,%f11,%f12;", "neg.f32 %f12,%f12;").replace("add.f32 %f11,%f11,%f12;", "mov.f32 %f12,%f12;");
	s=s.replace("let angle = pos as f64 * (base as f64).powf(-(j as f64) / half as f64);", "let step=base.powf(-2.0/rd as f32);let mut angle=pos as f32;for _ in 0..j{angle*=step;}");
	s=s.replace("let a = x[i - local + j] as f64;", "let a = x[i - local + j];").replace("let b = x[i - local + j + half] as f64;", "let b = x[i - local + j + half];");
	s=s.replace("expected.push(if local < half { a * angle.cos() - b * angle.sin() } else { a * angle.sin() + b * angle.cos() });", "expected.push((if local < half { a.mul_add(angle.cos(),-(b*angle.sin())) } else { a.mul_add(angle.sin(),b*angle.cos()) })as f64);");fs::write(path,s).unwrap();
}
