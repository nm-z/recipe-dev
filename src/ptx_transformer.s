	.intel_syntax noprefix
	.section .rodata
.Ltransform_head:
	.asciz ".version 7.0\n.target sm_"
.Ltransform_body:
# recipe_tanh_f32 follows the CORE-MATH binary32 rational evaluation and edge
# cases used by glibc tanhf. See docs/licenses/core-math-tanh.txt.
	.ascii "\n.address_size 64\n"
	.ascii ".func (.param .f32 result) recipe_tanh_f32(.param .f32 input)\n"
	.ascii "{\n"
	.ascii ".reg .pred %p;\n"
	.ascii ".reg .b32 %r<6>;\n"
	.ascii ".reg .f32 %f<5>;\n"
	.ascii ".reg .f64 %d<17>;\n"
	.ascii "ld.param.f32 %f1,[input];\n"
	.ascii "mov.b32 %r1,%f1;\n"
	.ascii "shr.u32 %r2,%r1,23;\n"
	.ascii "and.b32 %r2,%r2,255;\n"
	.ascii "shl.b32 %r3,%r1,1;\n"
	.ascii "setp.eq.u32 %p,%r2,255;\n"
	.ascii "@%p bra NONFINITE;\n"
	.ascii "setp.lt.u32 %p,%r2,115;\n"
	.ascii "@%p bra SMALL;\n"
	.ascii "setp.gt.u32 %p,%r3,2183158118;\n"
	.ascii "@%p bra SATURATE;\n"
	.ascii "cvt.f64.f32 %d1,%f1;\n"
	.ascii "mul.rn.f64 %d2,%d1,%d1;\n"
	.ascii "mul.rn.f64 %d3,%d2,%d2;\n"
	.ascii "mul.rn.f64 %d4,%d3,%d3;\n"
	.ascii "mul.rn.f64 %d5,%d2,0d3FC30877B8B72D33;\n"
	.ascii "add.rn.f64 %d5,%d5,0d3FF0000000000000;\n"
	.ascii "mul.rn.f64 %d6,%d2,0d3F14101377ABB729;\n"
	.ascii "add.rn.f64 %d6,%d6,0d3F7694AA09AE9E5E;\n"
	.ascii "mul.rn.f64 %d7,%d2,0d3E12533756E546F7;\n"
	.ascii "add.rn.f64 %d7,%d7,0d3E9E0392B1DB0018;\n"
	.ascii "mul.rn.f64 %d8,%d2,0d3C9B06BE534182DE;\n"
	.ascii "add.rn.f64 %d8,%d8,0d3D6D62E5ABE6AE8A;\n"
	.ascii "mul.rn.f64 %d9,%d3,%d6;\n"
	.ascii "add.rn.f64 %d5,%d5,%d9;\n"
	.ascii "mul.rn.f64 %d9,%d3,%d8;\n"
	.ascii "add.rn.f64 %d7,%d7,%d9;\n"
	.ascii "mul.rn.f64 %d9,%d4,%d7;\n"
	.ascii "add.rn.f64 %d5,%d5,%d9;\n"
	.ascii "mul.rn.f64 %d10,%d2,0d3FDED99131B0EBEA;\n"
	.ascii "add.rn.f64 %d10,%d10,0d3FF0000000000000;\n"
	.ascii "mul.rn.f64 %d11,%d2,0d3F47CBDACA0E9FCC;\n"
	.ascii "add.rn.f64 %d11,%d11,0d3FA0D27ED6C95A69;\n"
	.ascii "mul.rn.f64 %d12,%d2,0d3E5A6F707C5C71AB;\n"
	.ascii "add.rn.f64 %d12,%d12,0d3EDB4E60B892578E;\n"
	.ascii "mul.rn.f64 %d13,%d2,0d3D0CA8230677AA01;\n"
	.ascii "add.rn.f64 %d13,%d13,0d3DC35A8B6E2CD94C;\n"
	.ascii "mul.rn.f64 %d14,%d3,%d11;\n"
	.ascii "add.rn.f64 %d10,%d10,%d14;\n"
	.ascii "mul.rn.f64 %d14,%d3,%d13;\n"
	.ascii "add.rn.f64 %d12,%d12,%d14;\n"
	.ascii "mul.rn.f64 %d14,%d4,%d12;\n"
	.ascii "add.rn.f64 %d10,%d10,%d14;\n"
	.ascii "mul.rn.f64 %d15,%d1,%d5;\n"
	.ascii "div.rn.f64 %d16,%d15,%d10;\n"
	.ascii "cvt.rn.f32.f64 %f1,%d16;\n"
	.ascii "bra RETURN;\n"
	.ascii "NONFINITE:\n"
	.ascii "shl.b32 %r4,%r1,9;\n"
	.ascii "setp.eq.u32 %p,%r4,0;\n"
	.ascii "@%p bra UNIT;\n"
	.ascii "add.rn.f32 %f1,%f1,%f1;\n"
	.ascii "bra RETURN;\n"
	.ascii "SMALL:\n"
	.ascii "setp.lt.u32 %p,%r2,102;\n"
	.ascii "@%p bra TINY;\n"
	.ascii "mul.rn.f32 %f2,%f1,%f1;\n"
	.ascii "mul.rn.f32 %f2,%f2,0fbeaaaaab;\n"
	.ascii "fma.rn.f32 %f1,%f1,%f2,%f1;\n"
	.ascii "bra RETURN;\n"
	.ascii "TINY:\n"
	.ascii "setp.eq.u32 %p,%r3,0;\n"
	.ascii "@%p bra RETURN;\n"
	.ascii "neg.f32 %f2,%f1;\n"
	.ascii "abs.f32 %f3,%f1;\n"
	.ascii "fma.rn.f32 %f1,%f2,%f3,%f1;\n"
	.ascii "bra RETURN;\n"
	.ascii "SATURATE:\n"
	.ascii "and.b32 %r4,%r1,0x80000000;\n"
	.ascii "or.b32 %r5,%r4,0x3f800000;\n"
	.ascii "mov.b32 %f1,%r5;\n"
	.ascii "or.b32 %r5,%r4,0x33000000;\n"
	.ascii "mov.b32 %f2,%r5;\n"
	.ascii "sub.rn.f32 %f1,%f1,%f2;\n"
	.ascii "bra RETURN;\n"
	.ascii "UNIT:\n"
	.ascii "and.b32 %r4,%r1,0x80000000;\n"
	.ascii "or.b32 %r5,%r4,0x3f800000;\n"
	.ascii "mov.b32 %f1,%r5;\n"
	.ascii "RETURN:\n"
	.ascii "st.param.f32 [result],%f1;\n"
	.ascii "ret;\n"
	.ascii "}\n"
	.ascii ".visible .entry recipe_rmsnorm(.param .u64 x, .param .u64 w, .param .u64 y, .param .u32 n, .param .f32 eps)\n{\n"
	.ascii ".reg .pred %p;\n.reg .b32 %r<6>;\n.reg .b64 %a<7>;\n.reg .f32 %f<9>;\n.reg .f64 %fd<4>;\n"
	.ascii "ld.param.u64 %a1,[x];\nld.param.u64 %a2,[w];\nld.param.u64 %a3,[y];\nld.param.u32 %r1,[n];\nld.param.f32 %f2,[eps];\nmov.u32 %r2,%tid.x;\nmov.u32 %r3,%r2;\nmov.f64 %fd1,0d0000000000000000;\n"
	.ascii "SUM:\nsetp.ge.u32 %p,%r3,%r1;\n@%p bra REDUCE;\nmul.wide.u32 %a4,%r3,4;\nadd.u64 %a5,%a1,%a4;\nld.global.f32 %f3,[%a5];\nmul.rn.f32 %f3,%f3,%f3;\ncvt.f64.f32 %fd2,%f3;\nadd.rn.f64 %fd1,%fd1,%fd2;\nadd.u32 %r3,%r3,32;\nbra SUM;\nREDUCE:\n"
	.ascii "mov.b64 {%r4,%r5},%fd1;\nshfl.sync.bfly.b32 %r4,%r4,16,31,0xffffffff;\nshfl.sync.bfly.b32 %r5,%r5,16,31,0xffffffff;\nmov.b64 %fd2,{%r4,%r5};\nadd.rn.f64 %fd1,%fd1,%fd2;\n"
	.ascii "mov.b64 {%r4,%r5},%fd1;\nshfl.sync.bfly.b32 %r4,%r4,8,31,0xffffffff;\nshfl.sync.bfly.b32 %r5,%r5,8,31,0xffffffff;\nmov.b64 %fd2,{%r4,%r5};\nadd.rn.f64 %fd1,%fd1,%fd2;\n"
	.ascii "mov.b64 {%r4,%r5},%fd1;\nshfl.sync.bfly.b32 %r4,%r4,4,31,0xffffffff;\nshfl.sync.bfly.b32 %r5,%r5,4,31,0xffffffff;\nmov.b64 %fd2,{%r4,%r5};\nadd.rn.f64 %fd1,%fd1,%fd2;\n"
	.ascii "mov.b64 {%r4,%r5},%fd1;\nshfl.sync.bfly.b32 %r4,%r4,2,31,0xffffffff;\nshfl.sync.bfly.b32 %r5,%r5,2,31,0xffffffff;\nmov.b64 %fd2,{%r4,%r5};\nadd.rn.f64 %fd1,%fd1,%fd2;\n"
	.ascii "mov.b64 {%r4,%r5},%fd1;\nshfl.sync.bfly.b32 %r4,%r4,1,31,0xffffffff;\nshfl.sync.bfly.b32 %r5,%r5,1,31,0xffffffff;\nmov.b64 %fd2,{%r4,%r5};\nadd.rn.f64 %fd1,%fd1,%fd2;\n"
	.ascii "cvt.rn.f64.u32 %fd3,%r1;\ndiv.rn.f64 %fd1,%fd1,%fd3;\ncvt.rn.f32.f64 %f1,%fd1;\ncvt.f64.f32 %fd1,%f1;\ncvt.f64.f32 %fd2,%f2;\nadd.rn.f64 %fd1,%fd1,%fd2;\ncvt.rn.f32.f64 %f1,%fd1;\ncvt.f64.f32 %fd1,%f1;\nsqrt.rn.f64 %fd1,%fd1;\ncvt.rn.f32.f64 %f1,%fd1;\ncvt.f64.f32 %fd1,%f1;\nmov.f64 %fd2,0d3ff0000000000000;\ndiv.rn.f64 %fd1,%fd2,%fd1;\ncvt.rn.f32.f64 %f1,%fd1;\nmov.u32 %r3,%r2;\n"
	.ascii "WRITE:\nsetp.ge.u32 %p,%r3,%r1;\n@%p bra DONE;\nmul.wide.u32 %a4,%r3,4;\nadd.u64 %a5,%a1,%a4;\nadd.u64 %a6,%a2,%a4;\nld.global.f32 %f6,[%a5];\nld.global.f32 %f7,[%a6];\nmul.f32 %f8,%f6,%f1;\nmul.f32 %f8,%f8,%f7;\nadd.u64 %a5,%a3,%a4;\nst.global.f32 [%a5],%f8;\nadd.u32 %r3,%r3,32;\nbra WRITE;\nDONE:\nret;\n}\n"
	.ascii ".visible .entry recipe_silu_mul(.param .u64 gate, .param .u64 up, .param .u64 y, .param .u32 n)\n{\n"
	.ascii ".reg .pred %p;\n.reg .b32 %r<5>;\n.reg .b64 %a<6>;\n.reg .f32 %f<7>;\n"
	.ascii "ld.param.u64 %a1,[gate];\nld.param.u64 %a2,[up];\nld.param.u64 %a3,[y];\nld.param.u32 %r1,[n];\nmov.u32 %r2,%ctaid.x;\nmov.u32 %r3,%ntid.x;\nmov.u32 %r4,%tid.x;\nmad.lo.u32 %r2,%r2,%r3,%r4;\nsetp.ge.u32 %p,%r2,%r1;\n@%p bra DONE;\n"
	.ascii "mul.wide.u32 %a4,%r2,4;\nadd.u64 %a5,%a1,%a4;\nld.global.f32 %f1,[%a5];\nadd.u64 %a5,%a2,%a4;\nld.global.f32 %f2,[%a5];\nmul.rn.f32 %f3,%f1,0f3f000000;\n{\n.param .f32 ti;\n.param .f32 to;\nst.param.f32 [ti],%f3;\ncall.uni (to),recipe_tanh_f32,(ti);\nld.param.f32 %f3,[to];\n}\nadd.rn.f32 %f3,%f3,0f3f800000;\nmul.rn.f32 %f3,%f3,0f3f000000;\nmul.rn.f32 %f4,%f1,%f3;\nmul.rn.f32 %f5,%f4,%f2;\nadd.u64 %a5,%a3,%a4;\nst.global.f32 [%a5],%f5;\nDONE:\nret;\n}\n"
	.ascii ".visible .entry recipe_rope(.param .u64 x, .param .u64 cosine, .param .u64 sine, .param .u64 y, .param .u32 n, .param .u32 head_dim, .param .u32 rope_dim)\n{\n"
	.ascii ".reg .pred %p<3>;\n.reg .b32 %r<13>;\n.reg .b64 %a<9>;\n.reg .f32 %f<15>;\n"
	.ascii "ld.param.u64 %a1,[x];\nld.param.u64 %a2,[y];\nld.param.u64 %a6,[cosine];\nld.param.u64 %a7,[sine];\nld.param.u32 %r1,[n];\nld.param.u32 %r2,[head_dim];\nld.param.u32 %r3,[rope_dim];\n"
	.ascii "mov.u32 %r5,%ctaid.x;\nmov.u32 %r6,%ntid.x;\nmov.u32 %r7,%tid.x;\nmad.lo.u32 %r5,%r5,%r6,%r7;\nsetp.ge.u32 %p1,%r5,%r1;\n@%p1 bra DONE;\nrem.u32 %r8,%r5,%r2;\nmul.wide.u32 %a3,%r5,4;\nadd.u64 %a4,%a1,%a3;\nld.global.f32 %f2,[%a4];\nsetp.ge.u32 %p1,%r8,%r3;\n@%p1 bra WRITE;\n"
	.ascii "shr.u32 %r9,%r3,1;\nrem.u32 %r10,%r8,%r9;\nsetp.lt.u32 %p2,%r8,%r9;\nsub.u32 %r11,%r5,%r8;\nadd.u32 %r11,%r11,%r10;\nadd.u32 %r12,%r11,%r9;\nmul.wide.u32 %a4,%r11,4;\nadd.u64 %a4,%a1,%a4;\nld.global.f32 %f3,[%a4];\nmul.wide.u32 %a5,%r12,4;\nadd.u64 %a5,%a1,%a5;\nld.global.f32 %f4,[%a5];\n"
	.ascii "mul.wide.u32 %a8,%r10,4;\nadd.u64 %a4,%a6,%a8;\nld.global.f32 %f10,[%a4];\nadd.u64 %a5,%a7,%a8;\nld.global.f32 %f9,[%a5];\n"
	.ascii "mul.rn.f32 %f12,%f4,%f9;\nneg.f32 %f12,%f12;\nfma.rn.f32 %f11,%f3,%f10,%f12;\nmul.rn.f32 %f14,%f4,%f10;\nfma.rn.f32 %f13,%f3,%f9,%f14;\nselp.f32 %f2,%f11,%f13,%p2;\nWRITE:\nadd.u64 %a4,%a2,%a3;\nst.global.f32 [%a4],%f2;\nDONE:\nret;\n}\n"
	.byte 0
	.text
	.globl ptx_emit_transformer
	.type ptx_emit_transformer, @function
ptx_emit_transformer:
	push rbx
	push r12
	sub rsp, 8
	mov rbx, rdi
	mov r12d, esi
	lea rsi, [rip + .Ltransform_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Ltransform_body]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	add rsp, 8
	pop r12
	pop rbx
	ret
	.size ptx_emit_transformer, . - ptx_emit_transformer
	.section .note.GNU-stack,"",@progbits
