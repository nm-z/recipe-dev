	.intel_syntax noprefix
	.section .rodata
.Lq6_head:
	.asciz ".version 7.0\n.target sm_"
.Lq6_entry:
	.asciz "\n.address_size 64\n.visible .entry "
.Lq6_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<4>;\n.reg .b16 %h<2>;\n.reg .b32 %r<26>;\n.reg .b64 %a<20>;\n.reg .f32 %f<10>;\n"
	.ascii "ld.param.u64 %a1,[w];\nld.param.u64 %a2,[x];\nld.param.u64 %a3,[y];\nld.param.u32 %r1,[rows];\nld.param.u32 %r2,[cols];\n"
	.ascii "mov.u32 %r3,%ctaid.x;\nmov.u32 %r4,%ntid.x;\nmov.u32 %r5,%tid.x;\nmul.wide.u32 %a12,%r3,%r4;\ncvt.u64.u32 %a15,%r5;\nadd.u64 %a12,%a12,%a15;\ncvt.u64.u32 %a14,%r1;\nsetp.ge.u64 %p1,%a12,%a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7,%a12;\n"
	.ascii "shr.u32 %r9,%r2,8;\nand.b32 %r10,%r2,255;\nsetp.ne.u32 %p3,%r10,0;\n@%p3 add.u32 %r9,%r9,1;\nmul.lo.u32 %r9,%r9,210;\nmul.wide.u32 %a4,%r7,%r9;\nadd.u64 %a4,%a1,%a4;\ncvt.u64.u32 %a14,%r2;\nmov.u64 %a13,0;\nmov.f32 %f1,0f00000000;\n"
	.ascii "BLOCK:\nsetp.ge.u64 %p2,%a13,%a14;\n@%p2 bra STORE;\ncvt.u32.u64 %r10,%a13;\nshr.u32 %r12,%r10,8;\nmul.wide.u32 %a5,%r12,210;\nadd.u64 %a5,%a4,%a5;\nld.global.b16 %h1,[%a5+208];\ncvt.f32.f16 %f2,%h1;\nadd.u64 %a15,%a13,256;\nsetp.gt.u64 %p3,%a15,%a14;\nselp.u64 %a15,%a14,%a15,%p3;\nmov.f32 %f8,0f00000000;\n"
	.ascii "GROUP:\nsetp.ge.u64 %p2,%a13,%a15;\n@%p2 bra BLOCK_END;\ncvt.u32.u64 %r10,%a13;\nand.b32 %r11,%r10,255;\nshr.u32 %r21,%r11,4;\ncvt.u64.u32 %a8,%r21;\nadd.u64 %a8,%a5,%a8;\nld.global.s8 %r22,[%a8+192];\ncvt.rn.f32.s32 %f3,%r22;\nmul.rn.f32 %f3,%f3,%f2;\nadd.u64 %a16,%a13,16;\nsetp.gt.u64 %p3,%a16,%a15;\nselp.u64 %a16,%a15,%a16,%p3;\n"
	.ascii "LOOP:\nsetp.ge.u64 %p2,%a13,%a16;\n@%p2 bra GROUP;\ncvt.u32.u64 %r10,%a13;\nand.b32 %r11,%r10,255;\nshr.u32 %r13,%r11,7;\nshr.u32 %r14,%r11,5;\nand.b32 %r14,%r14,3;\nand.b32 %r8,%r11,31;\n"
	.ascii "and.b32 %r15,%r14,1;\nshl.b32 %r15,%r15,5;\nshl.b32 %r16,%r13,6;\nadd.u32 %r16,%r16,%r15;\nadd.u32 %r16,%r16,%r8;\ncvt.u64.u32 %a6,%r16;\nadd.u64 %a6,%a5,%a6;\nld.global.u8 %r17,[%a6];\nshr.u32 %r18,%r14,1;\nshl.b32 %r18,%r18,2;\nshr.u32 %r17,%r17,%r18;\nand.b32 %r17,%r17,15;\n"
	.ascii "shl.b32 %r16,%r13,5;\nadd.u32 %r16,%r16,%r8;\ncvt.u64.u32 %a7,%r16;\nadd.u64 %a7,%a5,%a7;\nld.global.u8 %r19,[%a7+128];\nshl.b32 %r20,%r14,1;\nshr.u32 %r19,%r19,%r20;\nand.b32 %r19,%r19,3;\nshl.b32 %r19,%r19,4;\nor.b32 %r17,%r17,%r19;\nsub.s32 %r17,%r17,32;\ncvt.rn.f32.s32 %f4,%r17;\nmul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "mul.wide.u32 %a9,%r10,4;\nadd.u64 %a9,%a2,%a9;\nld.global.f32 %f5,[%a9];\nfma.rn.f32 %f8,%f4,%f5,%f8;\nadd.u64 %a13,%a13,1;\nbra LOOP;\nBLOCK_END:\nadd.rn.f32 %f1,%f1,%f8;\nbra BLOCK;\nSTORE:\nmul.wide.u32 %a10,%r7,4;\nadd.u64 %a10,%a3,%a10;\nst.global.f32 [%a10],%f1;\nDONE:\nret;\n}\n"
	.byte 0
	.text
	.globl ptx_emit_matvec_q6_k
ptx_emit_matvec_q6_k:
	push rbx
	push r12
	push r13
	mov rbx,rdi
	mov r12d,esi
	mov r13,rdx
	lea rsi,[rip+.Lq6_head]
	call ptx_put
	mov rdi,rax
	mov esi,r12d
	call ptx_put_u32
	mov rdi,rax
	lea rsi,[rip+.Lq6_entry]
	call ptx_put
	mov rdi,rax
	mov rsi,r13
	call ptx_put
	mov rdi,rax
	lea rsi,[rip+.Lq6_body]
	call ptx_put
	mov byte ptr [rax],0
	sub rax,rbx
	pop r13
	pop r12
	pop rbx
	ret
	.section .note.GNU-stack,"",@progbits
