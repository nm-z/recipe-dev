	.intel_syntax noprefix
	.section .rodata
.Liq4_head:
	.asciz ".version 7.0\n.target sm_"
.Liq4_entry:
	.asciz "\n.address_size 64\n.const .align 1 .b8 iq4_levels[16] = {129,152,173,191,207,221,234,246,1,13,25,38,53,69,89,113};\n.visible .entry "
.Liq4_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<4>;\n.reg .b16 %h<2>;\n.reg .b32 %r<20>;\n.reg .b64 %a<20>;\n.reg .f32 %f<8>;\n"
	.ascii "ld.param.u64 %a1, [w];\nld.param.u64 %a2, [x];\nld.param.u64 %a3, [y];\nld.param.u32 %r1, [rows];\nld.param.u32 %r2, [cols];\n"
	.ascii "mov.u32 %r3, %ctaid.x;\nmov.u32 %r4, %ntid.x;\nmov.u32 %r5, %tid.x;\nmul.wide.u32 %a16, %r3, %r4;\ncvt.u64.u32 %a19, %r5;\nadd.u64 %a16, %a16, %a19;\nshr.u64 %a16, %a16, 5;\ncvt.u64.u32 %a18, %r1;\nand.b32 %r8, %r5, 31;\n"
	.ascii "setp.ge.u64 %p1, %a16, %a18;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a16;\nshr.u32 %r9, %r2, 5;\nand.b32 %r10, %r2, 31;\nsetp.ne.u32 %p3, %r10, 0;\n@%p3 add.u32 %r9, %r9, 1;\nmul.lo.u32 %r9, %r9, 18;\nmul.wide.u32 %a4, %r7, %r9;\nadd.u64 %a4, %a1, %a4;\nmov.u64 %a11, iq4_levels;\n"
	.ascii "cvt.u64.u32 %a17, %r8;\ncvt.u64.u32 %a18, %r2;\nmov.f32 %f1, 0f00000000;\nLOOP:\nsetp.ge.u64 %p2, %a17, %a18;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r10, %a17;\n"
	.ascii "shr.u32 %r11, %r10, 5;\nmul.wide.u32 %a5, %r11, 18;\nadd.u64 %a5, %a4, %a5;\nand.b32 %r12, %r10, 15;\ncvt.u64.u32 %a6, %r12;\nadd.u64 %a6, %a5, %a6;\nld.global.u8 %r13, [%a6+2];\n"
	.ascii "and.b32 %r14, %r10, 31;\nshr.u32 %r14, %r14, 4;\nshl.b32 %r14, %r14, 2;\nshr.u32 %r13, %r13, %r14;\nand.b32 %r13, %r13, 15;\ncvt.u64.u32 %a7, %r13;\nadd.u64 %a7, %a11, %a7;\nld.const.s8 %r15, [%a7];\n"
	.ascii "ld.global.b16 %h1, [%a5];\ncvt.f32.f16 %f2, %h1;\ncvt.rn.f32.s32 %f3, %r15;\nmul.f32 %f3, %f3, %f2;\nmul.wide.u32 %a8, %r10, 4;\nadd.u64 %a8, %a2, %a8;\nld.global.f32 %f4, [%a8];\nfma.rn.f32 %f1, %f3, %f4, %f1;\nadd.u64 %a17, %a17, 32;\nbra LOOP;\nREDUCE:\n"
	.ascii "shfl.sync.bfly.b32 %f5, %f1, 16, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f5;\nshfl.sync.bfly.b32 %f5, %f1, 8, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f5;\n"
	.ascii "shfl.sync.bfly.b32 %f5, %f1, 4, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f5;\nshfl.sync.bfly.b32 %f5, %f1, 2, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f5;\nshfl.sync.bfly.b32 %f5, %f1, 1, 31, 0xffffffff;\nadd.f32 %f1, %f1, %f5;\n"
	.asciz "setp.ne.u32 %p3, %r8, 0;\n@%p3 bra DONE;\nmul.wide.u32 %a9, %r7, 4;\nadd.u64 %a9, %a3, %a9;\nst.global.f32 [%a9], %f1;\nDONE:\nret;\n}\n"

	.text
	.globl ptx_emit_matvec_iq4_nl
	.type ptx_emit_matvec_iq4_nl, @function
ptx_emit_matvec_iq4_nl:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	lea rsi, [rip + .Liq4_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Liq4_entry]
	call ptx_put
	mov rdi, rax
	mov rsi, r13
	call ptx_put
	lea rsi, [rip + .Liq4_body]
	mov rdi, rax
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	pop r13
	pop r12
	pop rbx
	ret
	.size ptx_emit_matvec_iq4_nl, . - ptx_emit_matvec_iq4_nl
	.section .note.GNU-stack,"",@progbits
