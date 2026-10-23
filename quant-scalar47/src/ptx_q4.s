	.intel_syntax noprefix
	.section .rodata
.Lq4_head:
	.asciz ".version 7.0\n.target sm_"
.Lq4_entry:
	.asciz "\n.address_size 64\n.visible .entry "
.Lq4_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n"
	.ascii "{\n"
	.ascii ".reg .pred %p<4>;\n"
	.ascii ".reg .b16 %h<3>;\n"
	.ascii ".reg .b32 %r<24>;\n"
	.ascii ".reg .b64 %a<18>;\n"
	.ascii ".reg .f32 %f<10>;\n"
	.ascii "ld.param.u64 %a1, [w];\n"
	.ascii "ld.param.u64 %a2, [x];\n"
	.ascii "ld.param.u64 %a3, [y];\n"
	.ascii "ld.param.u32 %r1, [rows];\n"
	.ascii "ld.param.u32 %r2, [cols];\n"
	.ascii "mov.u32 %r3, %ctaid.x;\n"
	.ascii "mov.u32 %r4, %ntid.x;\n"
	.ascii "mov.u32 %r5, %tid.x;\n"
	.ascii "mul.wide.u32 %a12, %r3, %r4;\n"
	.ascii "cvt.u64.u32 %a15, %r5;\n"
	.ascii "add.u64 %a12, %a12, %a15;\n"
	.ascii "cvt.u64.u32 %a14, %r1;\n"
	.ascii "setp.ge.u64 %p1, %a12, %a14;\n"
	.ascii "@%p1 bra DONE;\n"
	.ascii "cvt.u32.u64 %r7, %a12;\n"
	.ascii "shr.u32 %r8, %r2, 8;\n"
	.ascii "mul.wide.u32 %a16, %r8, 144;\n"
	.ascii "mul.lo.u64 %a4, %a12, %a16;\n"
	.ascii "add.u64 %a4, %a1, %a4;\n"
	.ascii "mov.f32 %f9, 0f00000000;\n"
	.ascii "mov.u32 %r9, 0;\n"
	.ascii "BLOCK:\n"
	.ascii "setp.ge.u32 %p2, %r9, %r8;\n"
	.ascii "@%p2 bra STORE;\n"
	.ascii "mul.wide.u32 %a5, %r9, 144;\n"
	.ascii "add.u64 %a5, %a4, %a5;\n"
	.ascii "ld.global.b16 %h1, [%a5];\n"
	.ascii "ld.global.b16 %h2, [%a5+2];\n"
	.ascii "cvt.f32.f16 %f2, %h1;\n"
	.ascii "cvt.f32.f16 %f3, %h2;\n"
	.ascii "mov.f32 %f1, 0f00000000;\n"
	.ascii "mov.u32 %r11, 0;\n"
	.ascii "GROUP:\n"
	.ascii "cvt.u64.u32 %a6, %r11;\n"
	.ascii "add.u64 %a6, %a5, %a6;\n"
	.ascii "setp.lt.u32 %p3, %r11, 4;\n"
	.ascii "@!%p3 bra HIGH;\n"
	.ascii "ld.global.u8 %r13, [%a6+4];\n"
	.ascii "ld.global.u8 %r14, [%a6+8];\n"
	.ascii "and.b32 %r13, %r13, 63;\n"
	.ascii "and.b32 %r14, %r14, 63;\n"
	.ascii "bra SCALE;\n"
	.ascii "HIGH:\n"
	.ascii "ld.global.u8 %r15, [%a6+8];\n"
	.ascii "ld.global.u8 %r16, [%a6];\n"
	.ascii "ld.global.u8 %r17, [%a6+4];\n"
	.ascii "and.b32 %r13, %r15, 15;\n"
	.ascii "shr.u32 %r16, %r16, 6;\n"
	.ascii "shl.b32 %r16, %r16, 4;\n"
	.ascii "or.b32 %r13, %r13, %r16;\n"
	.ascii "shr.u32 %r14, %r15, 4;\n"
	.ascii "shr.u32 %r17, %r17, 6;\n"
	.ascii "shl.b32 %r17, %r17, 4;\n"
	.ascii "or.b32 %r14, %r14, %r17;\n"
	.ascii "SCALE:\n"
	.ascii "cvt.rn.f32.u32 %f4, %r13;\n"
	.ascii "cvt.rn.f32.u32 %f5, %r14;\n"
	.ascii "mul.rn.f32 %f4, %f4, %f2;\n"
	.ascii "mul.rn.f32 %f5, %f5, %f3;\n"
	.ascii "and.b32 %r20, %r11, 1;\n"
	.ascii "shl.b32 %r20, %r20, 2;\n"
	.ascii "shr.u32 %r18, %r11, 1;\n"
	.ascii "shl.b32 %r18, %r18, 5;\n"
	.ascii "cvt.u64.u32 %a7, %r18;\n"
	.ascii "add.u64 %a7, %a5, %a7;\n"
	.ascii "shl.b32 %r21, %r11, 5;\n"
	.ascii "shl.b32 %r22, %r9, 8;\n"
	.ascii "add.u32 %r10, %r22, %r21;\n"
	.ascii "mul.wide.u32 %a8, %r10, 4;\n"
	.ascii "add.u64 %a8, %a2, %a8;\n"
	.ascii "mov.u32 %r12, 0;\n"
	.ascii "COLUMN:\n"
	.ascii "ld.global.u8 %r19, [%a7+16];\n"
	.ascii "shr.u32 %r19, %r19, %r20;\n"
	.ascii "and.b32 %r19, %r19, 15;\n"
	.ascii "cvt.rn.f32.u32 %f6, %r19;\n"
	.ascii "mul.rn.f32 %f6, %f4, %f6;\n"
	.ascii "sub.rn.f32 %f6, %f6, %f5;\n"
	.ascii "ld.global.f32 %f8, [%a8];\n"
	.ascii "fma.rn.f32 %f1, %f6, %f8, %f1;\n"
	.ascii "add.u64 %a7, %a7, 1;\n"
	.ascii "add.u64 %a8, %a8, 4;\n"
	.ascii "add.u32 %r12, %r12, 1;\n"
	.ascii "setp.lt.u32 %p2, %r12, 32;\n"
	.ascii "@%p2 bra COLUMN;\n"
	.ascii "add.u32 %r11, %r11, 1;\n"
	.ascii "setp.lt.u32 %p2, %r11, 8;\n"
	.ascii "@%p2 bra GROUP;\n"
	.ascii "add.rn.f32 %f9, %f9, %f1;\n"
	.ascii "add.u32 %r9, %r9, 1;\n"
	.ascii "bra BLOCK;\n"
	.ascii "STORE:\n"
	.ascii "mul.wide.u32 %a9, %r7, 4;\n"
	.ascii "add.u64 %a9, %a3, %a9;\n"
	.ascii "st.global.f32 [%a9], %f9;\n"
	.ascii "DONE:\n"
	.ascii "ret;\n"
	.ascii "}\n"
	.byte 0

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
