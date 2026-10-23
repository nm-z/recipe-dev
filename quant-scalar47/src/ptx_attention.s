	.intel_syntax noprefix
	.section .rodata
.Lattn_head:
	.asciz ".version 7.0\n.target sm_"
.Lattn_body:
	.ascii "\n.address_size 64\n.visible .entry recipe_attention_scores(.param .u64 q, .param .u64 k, .param .u64 scores, .param .u32 heads, .param .u32 kv_heads, .param .u32 dim, .param .u32 tokens)\n{\n"
	.ascii ".reg .pred %p<3>;\n.reg .b32 %r<15>;\n.reg .b64 %a<9>;\n.reg .f32 %f<7>;\n"
	.ascii "ld.param.u64 %a1,[q];\nld.param.u64 %a2,[k];\nld.param.u64 %a3,[scores];\nld.param.u32 %r1,[heads];\nld.param.u32 %r2,[kv_heads];\nld.param.u32 %r3,[dim];\nld.param.u32 %r4,[tokens];\nmov.u32 %r5,%ctaid.x;\nmov.u32 %r6,%tid.x;\ndiv.u32 %r7,%r1,%r2;\ndiv.u32 %r7,%r5,%r7;\nmul.lo.u32 %r8,%r2,%r3;\nmul.lo.u32 %r9,%r5,%r3;\nmul.lo.u32 %r7,%r7,%r3;\nmov.u32 %r10,0;\n"
	.ascii "TOKEN:\nsetp.ge.u32 %p1,%r10,%r4;\n@%p1 bra DONE;\nmov.f32 %f1,0f00000000;\nmov.u32 %r11,%r6;\nDOT:\nsetp.ge.u32 %p1,%r11,%r3;\n@%p1 bra REDUCE;\nadd.u32 %r12,%r9,%r11;\nmul.wide.u32 %a4,%r12,4;\nadd.u64 %a4,%a1,%a4;\nld.global.f32 %f2,[%a4];\nmad.lo.u32 %r12,%r10,%r8,%r7;\nadd.u32 %r12,%r12,%r11;\nmul.wide.u32 %a5,%r12,4;\nadd.u64 %a5,%a2,%a5;\nld.global.f32 %f3,[%a5];\nfma.rn.f32 %f1,%f2,%f3,%f1;\nadd.u32 %r11,%r11,32;\nbra DOT;\nREDUCE:\n"
	.ascii "shfl.sync.bfly.b32 %f4,%f1,16,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\nshfl.sync.bfly.b32 %f4,%f1,8,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\nshfl.sync.bfly.b32 %f4,%f1,4,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\nshfl.sync.bfly.b32 %f4,%f1,2,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\nshfl.sync.bfly.b32 %f4,%f1,1,31,0xffffffff;\nadd.f32 %f1,%f1,%f4;\n"
	.ascii "setp.ne.u32 %p2,%r6,0;\n@%p2 bra NEXT;\ncvt.rn.f32.u32 %f5,%r3;\nrsqrt.approx.f32 %f5,%f5;\nmul.f32 %f1,%f1,%f5;\nmad.lo.u32 %r13,%r5,%r4,%r10;\nmul.wide.u32 %a6,%r13,4;\nadd.u64 %a6,%a3,%a6;\nst.global.f32 [%a6],%f1;\nNEXT:\nadd.u32 %r10,%r10,1;\nbra TOKEN;\nDONE:\nret;\n}\n"
	.ascii ".visible .entry recipe_attention_softmax(.param .u64 scores, .param .u32 tokens)\n{\n.reg .pred %p;\n.reg .b32 %r<6>;\n.reg .b64 %a<5>;\n.reg .f32 %f<7>;\n"
	.ascii "ld.param.u64 %a1,[scores];\nld.param.u32 %r1,[tokens];\nmov.u32 %r2,%ctaid.x;\nmov.u32 %r3,%tid.x;\nmul.lo.u32 %r2,%r2,%r1;\nmul.wide.u32 %a2,%r2,4;\nadd.u64 %a1,%a1,%a2;\nmov.u32 %r4,%r3;\nmov.f32 %f1,0fff800000;\nMAX:\nsetp.ge.u32 %p,%r4,%r1;\n@%p bra MAX_REDUCE;\nmul.wide.u32 %a2,%r4,4;\nadd.u64 %a3,%a1,%a2;\nld.global.f32 %f2,[%a3];\nmax.f32 %f1,%f1,%f2;\nadd.u32 %r4,%r4,32;\nbra MAX;\nMAX_REDUCE:\n"
	.ascii "shfl.sync.bfly.b32 %f2,%f1,16,31,0xffffffff;\nmax.f32 %f1,%f1,%f2;\nshfl.sync.bfly.b32 %f2,%f1,8,31,0xffffffff;\nmax.f32 %f1,%f1,%f2;\nshfl.sync.bfly.b32 %f2,%f1,4,31,0xffffffff;\nmax.f32 %f1,%f1,%f2;\nshfl.sync.bfly.b32 %f2,%f1,2,31,0xffffffff;\nmax.f32 %f1,%f1,%f2;\nshfl.sync.bfly.b32 %f2,%f1,1,31,0xffffffff;\nmax.f32 %f1,%f1,%f2;\nmov.u32 %r4,%r3;\nmov.f32 %f3,0f00000000;\n"
	.ascii "EXP:\nsetp.ge.u32 %p,%r4,%r1;\n@%p bra SUM_REDUCE;\nmul.wide.u32 %a2,%r4,4;\nadd.u64 %a3,%a1,%a2;\nld.global.f32 %f2,[%a3];\nsub.f32 %f2,%f2,%f1;\nmul.f32 %f2,%f2,0f3fb8aa3b;\nex2.approx.f32 %f2,%f2;\nst.global.f32 [%a3],%f2;\nadd.f32 %f3,%f3,%f2;\nadd.u32 %r4,%r4,32;\nbra EXP;\nSUM_REDUCE:\n"
	.ascii "shfl.sync.bfly.b32 %f2,%f3,16,31,0xffffffff;\nadd.f32 %f3,%f3,%f2;\nshfl.sync.bfly.b32 %f2,%f3,8,31,0xffffffff;\nadd.f32 %f3,%f3,%f2;\nshfl.sync.bfly.b32 %f2,%f3,4,31,0xffffffff;\nadd.f32 %f3,%f3,%f2;\nshfl.sync.bfly.b32 %f2,%f3,2,31,0xffffffff;\nadd.f32 %f3,%f3,%f2;\nshfl.sync.bfly.b32 %f2,%f3,1,31,0xffffffff;\nadd.f32 %f3,%f3,%f2;\nmov.u32 %r4,%r3;\n"
	.ascii "WRITE:\nsetp.ge.u32 %p,%r4,%r1;\n@%p bra DONE;\nmul.wide.u32 %a2,%r4,4;\nadd.u64 %a3,%a1,%a2;\nld.global.f32 %f2,[%a3];\ndiv.rn.f32 %f2,%f2,%f3;\nst.global.f32 [%a3],%f2;\nadd.u32 %r4,%r4,32;\nbra WRITE;\nDONE:\nret;\n}\n"
	.ascii ".visible .entry recipe_attention_values(.param .u64 scores, .param .u64 v, .param .u64 y, .param .u32 heads, .param .u32 kv_heads, .param .u32 dim, .param .u32 tokens)\n{\n"
	.ascii ".reg .pred %p;\n.reg .b32 %r<17>;\n.reg .b64 %a<7>;\n.reg .f32 %f<4>;\n"
	.ascii "ld.param.u64 %a1,[scores];\nld.param.u64 %a2,[v];\nld.param.u64 %a3,[y];\nld.param.u32 %r1,[heads];\nld.param.u32 %r2,[kv_heads];\nld.param.u32 %r3,[dim];\nld.param.u32 %r4,[tokens];\nmov.u32 %r5,%ctaid.x;\nmov.u32 %r6,%ntid.x;\nmov.u32 %r7,%tid.x;\nmad.lo.u32 %r5,%r5,%r6,%r7;\nmul.lo.u32 %r8,%r1,%r3;\nsetp.ge.u32 %p,%r5,%r8;\n@%p bra DONE;\ndiv.u32 %r9,%r5,%r3;\nrem.u32 %r10,%r5,%r3;\ndiv.u32 %r11,%r1,%r2;\ndiv.u32 %r11,%r9,%r11;\nmad.lo.u32 %r11,%r11,%r3,%r10;\nmul.lo.u32 %r12,%r2,%r3;\nmul.lo.u32 %r13,%r9,%r4;\nmov.u32 %r14,0;\nmov.f32 %f1,0f00000000;\n"
	.ascii "SUM:\nsetp.ge.u32 %p,%r14,%r4;\n@%p bra WRITE;\nadd.u32 %r15,%r13,%r14;\nmul.wide.u32 %a4,%r15,4;\nadd.u64 %a4,%a1,%a4;\nld.global.f32 %f2,[%a4];\nmad.lo.u32 %r16,%r14,%r12,%r11;\nmul.wide.u32 %a5,%r16,4;\nadd.u64 %a5,%a2,%a5;\nld.global.f32 %f3,[%a5];\nfma.rn.f32 %f1,%f2,%f3,%f1;\nadd.u32 %r14,%r14,1;\nbra SUM;\nWRITE:\nmul.wide.u32 %a6,%r5,4;\nadd.u64 %a6,%a3,%a6;\nst.global.f32 [%a6],%f1;\nDONE:\nret;\n}\n"
	.byte 0
	.text
	.globl ptx_emit_attention
	.type ptx_emit_attention, @function
ptx_emit_attention:
	push rbx
	push r12
	sub rsp, 8
	mov rbx, rdi
	mov r12d, esi
	lea rsi, [rip + .Lattn_head]
	call ptx_put
	mov rdi, rax
	mov esi, r12d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Lattn_body]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	add rsp, 8
	pop r12
	pop rbx
	ret
	.size ptx_emit_attention, . - ptx_emit_attention
	.section .note.GNU-stack,"",@progbits
