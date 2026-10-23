	.intel_syntax noprefix
	.section .rodata
.Lq6_head:
	.asciz ".version 7.0\n.target sm_"
.Lq6_entry:
	.asciz "\n.address_size 64\n.visible .entry "
.Lq6_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<4>;\n.reg .b16 %h<2>;\n.reg .b32 %r<26>;\n.reg .b64 %a<16>;\n.reg .f32 %f<10>;\n"
	.ascii "ld.param.u64 %a1, [w];\nld.param.u64 %a2, [x];\nld.param.u64 %a3, [y];\nld.param.u32 %r1, [rows];\nld.param.u32 %r2, [cols];\n"
	.ascii "mov.u32 %r3, %ctaid.x;\nmov.u32 %r4, %ntid.x;\nmov.u32 %r5, %tid.x;\nmul.wide.u32 %a12, %r3, %r4;\ncvt.u64.u32 %a15, %r5;\nadd.u64 %a12, %a12, %a15;\nshr.u64 %a12, %a12, 5;\ncvt.u64.u32 %a14, %r1;\nand.b32 %r8, %r5, 31;\n"
	.ascii "setp.ge.u64 %p1, %a12, %a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a12;\nshr.u32 %r9, %r2, 8;\nand.b32 %r10, %r2, 255;\nsetp.ne.u32 %p3, %r10, 0;\n@%p3 add.u32 %r9, %r9, 1;\nmul.lo.u32 %r9, %r9, 210;\nmul.wide.u32 %a4, %r7, %r9;\nadd.u64 %a4, %a1, %a4;\n"
	.ascii "cvt.u64.u32 %a13, %r8;\ncvt.u64.u32 %a14, %r2;\nmov.f32 %f1, 0f00000000;\nLOOP:\nsetp.ge.u64 %p2, %a13, %a14;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r10, %a13;\n"
	.ascii "shr.u32 %r12, %r10, 8;\nmul.wide.u32 %a5, %r12, 210;\nadd.u64 %a5, %a4, %a5;\nand.b32 %r11, %r10, 255;\nshr.u32 %r13, %r11, 7;\nshr.u32 %r14, %r11, 5;\nand.b32 %r14, %r14, 3;\n"
	.ascii "and.b32 %r15, %r14, 1;\nshl.b32 %r15, %r15, 5;\nshl.b32 %r16, %r13, 6;\nadd.u32 %r16, %r16, %r15;\nadd.u32 %r16, %r16, %r8;\ncvt.u64.u32 %a6, %r16;\nadd.u64 %a6, %a5, %a6;\nld.global.u8 %r17, [%a6];\n"
	.ascii "shr.u32 %r18, %r14, 1;\nshl.b32 %r18, %r18, 2;\nshr.u32 %r17, %r17, %r18;\nand.b32 %r17, %r17, 15;\n"
	.ascii "shl.b32 %r16, %r13, 5;\nadd.u32 %r16, %r16, %r8;\ncvt.u64.u32 %a7, %r16;\nadd.u64 %a7, %a5, %a7;\nld.global.u8 %r19, [%a7+128];\nshl.b32 %r20, %r14, 1;\nshr.u32 %r19, %r19, %r20;\nand.b32 %r19, %r19, 3;\nshl.b32 %r19, %r19, 4;\nor.b32 %r17, %r17, %r19;\nsub.s32 %r17, %r17, 32;\n"
	.ascii "shr.u32 %r21, %r11, 4;\ncvt.u64.u32 %a8, %r21;\nadd.u64 %a8, %a5, %a8;\nld.global.s8 %r22, [%a8+192];\nld.global.b16 %h1, [%a5+208];\ncvt.f32.f16 %f2, %h1;\ncvt.rn.f32.s32 %f3, %r22;\ncvt.rn.f32.s32 %f4, %r17;\nmul.f32 %f3, %f3, %f2;\nmul.f32 %f3, %f3, %f4;\n"
	.ascii "mul.wide.u32 %a9, %r10, 4;\nadd.u64 %a9, %a2, %a9;\nld.global.f32 %f5, [%a9];\nfma.rn.f32 %f1, %f3, %f5, %f1;\nadd.u64 %a13, %a13, 32;\nbra LOOP;\nREDUCE:\n"
	.ascii "shfl.sync.bfly.b32 %f6, %f1, 16, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\nshfl.sync.bfly.b32 %f6, %f1, 8, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\n"
	.ascii "shfl.sync.bfly.b32 %f6, %f1, 4, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\nshfl.sync.bfly.b32 %f6, %f1, 2, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\nshfl.sync.bfly.b32 %f6, %f1, 1, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\n"
	.asciz "setp.ne.u32 %p3, %r8, 0;\n@%p3 bra DONE;\nmul.wide.u32 %a10, %r7, 4;\nadd.u64 %a10, %a3, %a10;\nst.global.f32 [%a10], %f1;\nDONE:\nret;\n}\n"

	.text
	.globl ptx_emit_matvec_q6_k
	.type ptx_emit_matvec_q6_k, @function
ptx_emit_matvec_q6_k:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	lea rsi, [rip + .Lq6_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Lq6_entry]
	call ptx_put
	mov rdi, rax
	mov rsi, r13
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Lq6_body]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	pop r13
	pop r12
	pop rbx
	ret
	.size ptx_emit_matvec_q6_k, . - ptx_emit_matvec_q6_k
	.section .note.GNU-stack,"",@progbits
