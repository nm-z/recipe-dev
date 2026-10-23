	.intel_syntax noprefix
	.section .rodata
.Lq4_head:
	.asciz ".version 7.0\n.target sm_"
.Lq4_entry:
	.asciz "\n.address_size 64\n.visible .entry "
.Lq4_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<4>;\n.reg .b16 %h<3>;\n.reg .b32 %r<24>;\n.reg .b64 %a<18>;\n.reg .f32 %f<10>;\n"
	.ascii "ld.param.u64 %a1, [w];\nld.param.u64 %a2, [x];\nld.param.u64 %a3, [y];\nld.param.u32 %r1, [rows];\nld.param.u32 %r2, [cols];\n"
	.ascii "mov.u32 %r3, %ctaid.x;\nmov.u32 %r4, %ntid.x;\nmov.u32 %r5, %tid.x;\nmul.wide.u32 %a12, %r3, %r4;\ncvt.u64.u32 %a15, %r5;\nadd.u64 %a12, %a12, %a15;\nshr.u64 %a12, %a12, 5;\ncvt.u64.u32 %a14, %r1;\nand.b32 %r8, %r5, 31;\n"
	.ascii "setp.ge.u64 %p1, %a12, %a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a12;\nshr.u32 %r9, %r2, 8;\nmul.lo.u32 %r9, %r9, 144;\nmul.wide.u32 %a4, %r7, %r9;\nadd.u64 %a4, %a1, %a4;\n"
	.ascii "cvt.u64.u32 %a14, %r2;\nmov.f32 %f9, 0f00000000;\nmov.u64 %a17, 0;\nTILE:\nsetp.ge.u64 %p2, %a17, %a14;\n@%p2 bra STORE;\nmul.wide.u32 %a13, %r8, 256;\nadd.u64 %a13, %a13, %a17;\nadd.u64 %a16, %a13, 256;\nmov.f32 %f1, 0f00000000;\nLOOP:\nsetp.ge.u64 %p2, %a13, %a14;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r10, %a13;\nsetp.ge.u64 %p2, %a13, %a16;\n@%p2 bra REDUCE;\n"
	.ascii "shr.u32 %r11, %r10, 8;\nmul.wide.u32 %a5, %r11, 144;\nadd.u64 %a5, %a4, %a5;\nld.global.b16 %h1, [%a5];\nld.global.b16 %h2, [%a5+2];\ncvt.f32.f16 %f2, %h1;\ncvt.f32.f16 %f3, %h2;\n"
	.ascii "shr.u32 %r12, %r10, 5;\nand.b32 %r12, %r12, 7;\ncvt.u64.u32 %a6, %r12;\nadd.u64 %a6, %a5, %a6;\nsetp.lt.u32 %p3, %r12, 4;\n@!%p3 bra HIGH;\n"
	.ascii "ld.global.u8 %r13, [%a6+4];\nld.global.u8 %r14, [%a6+8];\nand.b32 %r13, %r13, 63;\nand.b32 %r14, %r14, 63;\nbra SCALE;\nHIGH:\n"
	.ascii "ld.global.u8 %r15, [%a6+8];\nld.global.u8 %r16, [%a6];\nld.global.u8 %r17, [%a6+4];\nand.b32 %r13, %r15, 15;\nshr.u32 %r16, %r16, 6;\nshl.b32 %r16, %r16, 4;\nor.b32 %r13, %r13, %r16;\n"
	.ascii "shr.u32 %r14, %r15, 4;\nshr.u32 %r17, %r17, 6;\nshl.b32 %r17, %r17, 4;\nor.b32 %r14, %r14, %r17;\nSCALE:\n"
	.ascii "and.b32 %r18, %r10, 255;\nshr.u32 %r18, %r18, 6;\nshl.b32 %r18, %r18, 5;\nand.b32 %r21, %r10, 31;\nadd.u32 %r18, %r18, %r21;\ncvt.u64.u32 %a7, %r18;\nadd.u64 %a7, %a5, %a7;\nld.global.u8 %r19, [%a7+16];\n"
	.ascii "and.b32 %r20, %r12, 1;\nshl.b32 %r20, %r20, 2;\nshr.u32 %r19, %r19, %r20;\nand.b32 %r19, %r19, 15;\n"
	.ascii "cvt.rn.f32.u32 %f4, %r13;\ncvt.rn.f32.u32 %f5, %r14;\ncvt.rn.f32.u32 %f6, %r19;\nmul.f32 %f4, %f4, %f2;\nmul.f32 %f4, %f4, %f6;\nmul.f32 %f5, %f5, %f3;\nsub.f32 %f4, %f4, %f5;\n"
	.ascii "mul.wide.u32 %a8, %r10, 4;\nadd.u64 %a8, %a2, %a8;\nld.global.f32 %f7, [%a8];\nfma.rn.f32 %f1, %f4, %f7, %f1;\nadd.u64 %a13, %a13, 1;\nbra LOOP;\nREDUCE:\n"
	.ascii "mov.u32 %r22, 0;\nGATHER:\nshfl.sync.idx.b32 %f8, %f1, %r22, 31, 0xffffffff;\nadd.rn.f32 %f9, %f9, %f8;\nadd.u32 %r22, %r22, 1;\nsetp.lt.u32 %p2, %r22, 32;\n@%p2 bra GATHER;\nadd.u64 %a17, %a17, 8192;\nbra TILE;\nSTORE:\nmov.f32 %f1, %f9;\n"
	.asciz "setp.ne.u32 %p3, %r8, 0;\n@%p3 bra DONE;\nmul.wide.u32 %a9, %r7, 4;\nadd.u64 %a9, %a3, %a9;\nst.global.f32 [%a9], %f1;\nDONE:\nret;\n}\n"
	.text
	.globl ptx_emit_matvec_q4_k
ptx_emit_matvec_q4_k:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	lea rsi, [rip + .Lq4_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Lq4_entry]
	call ptx_put
	mov rdi, rax
	mov rsi, r13
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Lq4_body]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	pop r13
	pop r12
	pop rbx
	ret
	.section .note.GNU-stack,"",@progbits
