use std::fs;
fn replace(text:&mut String,old:&str,new:&str){assert_eq!(text.matches(old).count(),1,"{old}");*text=text.replace(old,new);}
fn main(){for file in std::env::args().skip(1){let mut text=fs::read_to_string(&file).unwrap();
	let regs=[12,14,16].into_iter().find(|n|text.contains(&format!(".reg .b64 %a<{n}>;"))).unwrap();
	replace(&mut text,&format!(".reg .b64 %a<{regs}>;"),".reg .b64 %a<20>;");
	replace(&mut text,r"mad.lo.u32 %r6, %r3, %r4, %r5;\nshr.u32 %r7, %r6, 5;\nand.b32 %r8, %r5, 31;",r"mul.wide.u32 %a16, %r3, %r4;\ncvt.u64.u32 %a19, %r5;\nadd.u64 %a16, %a16, %a19;\nshr.u64 %a16, %a16, 5;\ncvt.u64.u32 %a18, %r1;\nand.b32 %r8, %r5, 31;");
	replace(&mut text,r"setp.ge.u32 %p1, %r7, %r1;\n@%p1 bra DONE;",r"setp.ge.u64 %p1, %a16, %a18;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a16;");
	replace(&mut text,r"mov.u32 %r10, %r8;\nmov.f32 %f1, 0f00000000;\nLOOP:\nsetp.ge.u32 %p2, %r10, %r2;\n@%p2 bra REDUCE;",r"cvt.u64.u32 %a17, %r8;\ncvt.u64.u32 %a18, %r2;\nmov.f32 %f1, 0f00000000;\nLOOP:\nsetp.ge.u64 %p2, %a17, %a18;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r10, %a17;");
	replace(&mut text,r"add.u32 %r10, %r10, 32;",r"add.u64 %a17, %a17, 32;");
	fs::write(&file,text).unwrap();println!("widened={file}");
}}
