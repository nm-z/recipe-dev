	.intel_syntax noprefix
	.section .rodata
.Ltransform_head:
	.asciz ".version 7.0\n.target sm_"
.Ltransform_body:
	.ascii "\n.address_size 64\n.visible .entry recipe_rmsnorm(.param .u64 x, .param .u64 w, .param .u64 y, .param .u32 n, .param .f32 eps)\n{\n"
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
	.ascii "mul.wide.u32 %a4,%r2,4;\nadd.u64 %a5,%a1,%a4;\nld.global.f32 %f1,[%a5];\nadd.u64 %a5,%a2,%a4;\nld.global.f32 %f2,[%a5];\nmul.f32 %f3,%f1,0fbfb8aa3b;\nex2.approx.f32 %f3,%f3;\nadd.f32 %f3,%f3,0f3f800000;\ndiv.rn.f32 %f4,%f1,%f3;\nmul.f32 %f5,%f4,%f2;\nadd.u64 %a5,%a3,%a4;\nst.global.f32 [%a5],%f5;\nDONE:\nret;\n}\n"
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
