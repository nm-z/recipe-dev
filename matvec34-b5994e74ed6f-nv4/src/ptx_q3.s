	.intel_syntax noprefix
	.section .rodata
.Lq3_head:
	.asciz ".version 7.0\n.target sm_"
.Lq3_entry:
	.asciz "\n.address_size 64\n.visible .entry "
.Lq3_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<4>;\n.reg .b16 %h<2>;\n.reg .b32 %r<30>;\n.reg .b64 %a<16>;\n.reg .f32 %f<8>;\n"
	.ascii "ld.param.u64 %a1, [w];\nld.param.u64 %a2, [x];\nld.param.u64 %a3, [y];\nld.param.u32 %r1, [rows];\nld.param.u32 %r2, [cols];\n"
	.ascii "mov.u32 %r3, %ctaid.x;\nmov.u32 %r4, %ntid.x;\nmov.u32 %r5, %tid.x;\nmul.wide.u32 %a12, %r3, %r4;\ncvt.u64.u32 %a15, %r5;\nadd.u64 %a12, %a12, %a15;\nshr.u64 %a12, %a12, 5;\ncvt.u64.u32 %a14, %r1;\nand.b32 %r8, %r5, 31;\n"
	.ascii "setp.ge.u64 %p1, %a12, %a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a12;\nshr.u32 %r9, %r2, 8;\nand.b32 %r11, %r2, 255;\nsetp.ne.u32 %p3, %r11, 0;\n@%p3 add.u32 %r9, %r9, 1;\nmul.lo.u32 %r9, %r9, 110;\nmul.wide.u32 %a4, %r7, %r9;\nadd.u64 %a4, %a1, %a4;\n"
	.ascii "cvt.u64.u32 %a13, %r8;\ncvt.u64.u32 %a14, %r2;\nmov.f32 %f1, 0f00000000;\nLOOP:\nsetp.ge.u64 %p2, %a13, %a14;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r10, %a13;\n"
	.ascii "shr.u32 %r11, %r10, 8;\nmul.wide.u32 %a5, %r11, 110;\nadd.u64 %a5, %a4, %a5;\nand.b32 %r11, %r10, 255;\nshr.u32 %r12, %r11, 5;\n"
	.ascii "shr.u32 %r13, %r11, 7;\nshl.b32 %r14, %r13, 5;\nadd.u32 %r14, %r14, %r8;\ncvt.u64.u32 %a6, %r14;\nadd.u64 %a6, %a5, %a6;\nld.global.u8 %r15, [%a6+32];\nand.b32 %r16, %r12, 3;\nshl.b32 %r16, %r16, 1;\nshr.u32 %r15, %r15, %r16;\nand.b32 %r15, %r15, 3;\n"
	.ascii "cvt.u64.u32 %a7, %r8;\nadd.u64 %a7, %a5, %a7;\nld.global.u8 %r17, [%a7];\nshr.u32 %r17, %r17, %r12;\nand.b32 %r18, %r17, 1;\nsub.u32 %r19, 1, %r18;\nshl.b32 %r19, %r19, 2;\nsub.s32 %r15, %r15, %r19;\n"
	.ascii "shr.u32 %r20, %r11, 4;\nand.b32 %r21, %r20, 7;\ncvt.u64.u32 %a8, %r21;\nadd.u64 %a8, %a5, %a8;\nld.global.u8 %r22, [%a8+96];\nshr.u32 %r23, %r20, 3;\nshl.b32 %r23, %r23, 2;\nshr.u32 %r22, %r22, %r23;\nand.b32 %r22, %r22, 15;\n"
	.ascii "and.b32 %r24, %r20, 3;\ncvt.u64.u32 %a9, %r24;\nadd.u64 %a9, %a5, %a9;\nld.global.u8 %r25, [%a9+104];\nshr.u32 %r26, %r20, 2;\nshl.b32 %r26, %r26, 1;\nshr.u32 %r25, %r25, %r26;\nand.b32 %r25, %r25, 3;\nshl.b32 %r25, %r25, 4;\nor.b32 %r27, %r22, %r25;\nsub.s32 %r27, %r27, 32;\n"
	.ascii "ld.global.b16 %h1, [%a5+108];\ncvt.f32.f16 %f2, %h1;\ncvt.rn.f32.s32 %f3, %r27;\ncvt.rn.f32.s32 %f4, %r15;\nmul.f32 %f3, %f3, %f2;\nmul.f32 %f3, %f3, %f4;\n"
	.ascii "mul.wide.u32 %a10, %r10, 4;\nadd.u64 %a10, %a2, %a10;\nld.global.f32 %f5, [%a10];\nfma.rn.f32 %f1, %f3, %f5, %f1;\nadd.u64 %a13, %a13, 32;\nbra LOOP;\nREDUCE:\n"
	.ascii "shfl.sync.bfly.b32 %f6, %f1, 16, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\nshfl.sync.bfly.b32 %f6, %f1, 8, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\n"
	.ascii "shfl.sync.bfly.b32 %f6, %f1, 4, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\nshfl.sync.bfly.b32 %f6, %f1, 2, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\nshfl.sync.bfly.b32 %f6, %f1, 1, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f6;\n"
	.asciz "setp.ne.u32 %p3, %r8, 0;\n@%p3 bra DONE;\nmul.wide.u32 %a11, %r7, 4;\nadd.u64 %a11, %a3, %a11;\nst.global.f32 [%a11], %f1;\nDONE:\nret;\n}\n"

	.text
	.globl ptx_emit_matvec_q3_k
	.type ptx_emit_matvec_q3_k, @function
ptx_emit_matvec_q3_k:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	lea rsi, [rip + .Lq3_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Lq3_entry]
	call ptx_put
	mov rdi, rax
	mov rsi, r13
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Lq3_body]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	pop r13
	pop r12
	pop rbx
	ret
	.size ptx_emit_matvec_q3_k, . - ptx_emit_matvec_q3_k
	.section .note.GNU-stack,"",@progbits
