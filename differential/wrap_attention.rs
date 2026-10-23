use std::fs;
fn main() {
	let root=std::env::args().nth(1).unwrap();let body=fs::read_to_string(format!("{root}/attention49.ptx-body")).unwrap();
	let mut out=String::from("\t.intel_syntax noprefix\n\t.section .rodata\n.Lattn_head:\n\t.asciz \".version 7.0\\n.target sm_\"\n.Lattn_body:\n");
	for part in body.split_inclusive('\n'){out.push_str(&format!("\t.ascii {:?}\n",part));}
	out.push_str("\t.byte 0\n\t.text\n\t.globl ptx_emit_attention\n\t.type ptx_emit_attention, @function\nptx_emit_attention:\n\tpush rbx\n\tpush r12\n\tsub rsp, 8\n\tmov rbx, rdi\n\tmov r12d, esi\n\tlea rsi, [rip + .Lattn_head]\n\tcall ptx_put\n\tmov rdi, rax\n\tmov esi, r12d\n\tcall ptx_put_u32\n\tmov rdi, rax\n\tlea rsi, [rip + .Lattn_body]\n\tcall ptx_put\n\tmov byte ptr [rax], 0\n\tsub rax, rbx\n\tadd rsp, 8\n\tpop r12\n\tpop rbx\n\tret\n\t.size ptx_emit_attention, . - ptx_emit_attention\n\t.section .note.GNU-stack,\"\",@progbits\n");
	fs::write(format!("{root}/src/ptx_attention.s"),out).unwrap();
}
