use std::fs;
fn main(){let root=std::env::args().nth(1).unwrap();let path=format!("{root}/src/ptx_transformer.s");let mut s=fs::read_to_string(&path).unwrap();
	let f=fs::read_to_string(format!("{root}/tanh53.ptx-function")).unwrap();let mut asm=String::new();for line in f.split_inclusive('\n'){asm.push_str(&format!("\t.ascii {:?}\n",line));}
	let before="\t.ascii \"\\n.address_size 64\\n.visible .entry recipe_rmsnorm";assert!(s.contains(before));s=s.replacen(before,&format!("\t.ascii \"\\n.address_size 64\\n\"\n{asm}\t.ascii \".visible .entry recipe_rmsnorm"),1);
	let old="mul.f32 %f3,%f1,0fbfb8aa3b;\\nex2.approx.f32 %f3,%f3;\\nadd.f32 %f3,%f3,0f3f800000;\\ndiv.rn.f32 %f4,%f1,%f3;\\nmul.f32 %f5,%f4,%f2;";
	let new="mul.rn.f32 %f3,%f1,0f3f000000;\\n{\\n.param .f32 ti;\\n.param .f32 to;\\nst.param.f32 [ti],%f3;\\ncall.uni (to),recipe_tanh_f32,(ti);\\nld.param.f32 %f3,[to];\\n}\\nadd.rn.f32 %f3,%f3,0f3f800000;\\nmul.rn.f32 %f3,%f3,0f3f000000;\\nmul.rn.f32 %f4,%f1,%f3;\\nmul.rn.f32 %f5,%f4,%f2;";
	assert!(s.contains(old));s=s.replacen(old,new,1);fs::write(path,s).unwrap();
}
