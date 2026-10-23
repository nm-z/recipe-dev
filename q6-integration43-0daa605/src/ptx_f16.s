	.intel_syntax noprefix
	.section .rodata
.Lf16_head:
	.asciz ".version 7.0\n.target sm_"
.Lf16_entry:
	.asciz "\n.address_size 64\n.visible .entry "
.Lf16_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<3>;\n.reg .b16 %h;\n.reg .b32 %r<11>;\n.reg .b64 %a<16>;\n.reg .f32 %f<5>;\n"
	.ascii "ld.param.u64 %a1,[w];\nld.param.u64 %a2,[x];\nld.param.u64 %a3,[y];\nld.param.u32 %r1,[rows];\nld.param.u32 %r2,[cols];\nmov.u32 %r3,%ctaid.x;\nmov.u32 %r4,%ntid.x;\nmov.u32 %r5,%tid.x;\nmul.wide.u32 %a12, %r3, %r4;\ncvt.u64.u32 %a15, %r5;\nadd.u64 %a12, %a12, %a15;\nshr.u64 %a12, %a12, 5;\ncvt.u64.u32 %a14, %r1;\nand.b32 %r8, %r5, 31;\nsetp.ge.u64 %p1, %a12, %a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a12;\n"
	.ascii "mul.wide.u32 %a8, %r1, %r2;\nsetp.gt.u64 %p2, %a8, 0x7fffffffffffffff;\n@%p2 bra DONE;\nmul.wide.u32 %a4,%r7,%r2;\nshl.b64 %a4,%a4,1;\nadd.u64 %a4,%a1,%a4;\ncvt.u64.u32 %a13, %r8;\ncvt.u64.u32 %a14, %r2;\nmov.f32 %f1,0f00000000;\nLOOP:\nsetp.ge.u64 %p2, %a13, %a14;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r9, %a13;\nmul.wide.u32 %a5,%r9,2;\nadd.u64 %a5,%a4,%a5;\n"
	.byte 0
.Lf16_convert:
	.asciz "ld.global.b16 %h,[%a5];\ncvt.f32.f16 %f2,%h;\n"
.Lbf16_convert:
	.asciz "ld.global.u16 %r10,[%a5];\nshl.b32 %r10,%r10,16;\nmov.b32 %f2,%r10;\n"
.Lf16_tail:
	.ascii "mul.wide.u32 %a6,%r9,4;\nadd.u64 %a6,%a2,%a6;\nld.global.f32 %f3,[%a6];\nmul.rn.f32 %f4,%f2,%f3;\nadd.rn.f32 %f1,%f1,%f4;\nadd.u64 %a13, %a13, 32;\nbra LOOP;\nREDUCE:\n"
	.ascii "shfl.sync.bfly.b32 %f4,%f1,16,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\nshfl.sync.bfly.b32 %f4,%f1,8,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\nshfl.sync.bfly.b32 %f4,%f1,4,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\nshfl.sync.bfly.b32 %f4,%f1,2,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\nshfl.sync.bfly.b32 %f4,%f1,1,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\n"
	.asciz "setp.ne.u32 %p2,%r8,0;\n@%p2 bra DONE;\nmul.wide.u32 %a7,%r7,4;\nadd.u64 %a7,%a3,%a7;\nst.global.f32 [%a7],%f1;\nDONE:\nret;\n}\n"
	.text
	.globl ptx_emit_matvec_f16, ptx_emit_matvec_bf16
	.type ptx_emit_matvec_f16, @function
ptx_emit_matvec_f16:
	xor ecx, ecx
	jmp .Lf16_emit
	.type ptx_emit_matvec_bf16, @function
ptx_emit_matvec_bf16:
	mov ecx, 1
.Lf16_emit:
	push rbx
	push r12
	push r13
	push r14
	sub rsp, 8
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	mov r14d, ecx
	lea rsi, [rip + .Lf16_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Lf16_entry]
	call ptx_put
	mov rdi, rax
	mov rsi, r13
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Lf16_body]
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Lf16_convert]
	test r14d, r14d
	jz .Lf16_conversion
	lea rsi, [rip + .Lbf16_convert]
.Lf16_conversion:
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Lf16_tail]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	add rsp, 8
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size ptx_emit_matvec_f16, . - ptx_emit_matvec_f16
	.size ptx_emit_matvec_bf16, . - ptx_emit_matvec_bf16
	.section .note.GNU-stack,"",@progbits
