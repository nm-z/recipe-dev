	.intel_syntax noprefix
	.section .rodata
.Lq6_head:
	.asciz ".version 7.0\n.target sm_"
.Lq6_entry:
	.asciz "\n.address_size 64\n.visible .entry "
.Lq6_body:
	.ascii "(.param .u64 w, .param .u64 x, .param .u64 y, .param .u32 rows, .param .u32 cols)\n{\n"
	.ascii ".reg .pred %p<4>;\n.reg .b16 %h<4>;\n.reg .b32 %r<30>;\n.reg .b64 %a<20>;\n.reg .f32 %f<25>;\n"
	.ascii "ld.param.u64 %a1,[w];\nld.param.u64 %a2,[x];\nld.param.u64 %a3,[y];\nld.param.u32 %r1,[rows];\nld.param.u32 %r2,[cols];\n"
	.byte 0
.Lq6_scalar_setup:
	.ascii "mov.u32 %r3,%ctaid.x;\nmov.u32 %r4,%ntid.x;\nmov.u32 %r5,%tid.x;\nmul.wide.u32 %a12,%r3,%r4;\ncvt.u64.u32 %a15,%r5;\nadd.u64 %a12,%a12,%a15;\ncvt.u64.u32 %a14,%r1;\nsetp.ge.u64 %p1,%a12,%a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7,%a12;\n"
	.ascii "shr.u32 %r9,%r2,8;\nand.b32 %r10,%r2,255;\nsetp.ne.u32 %p3,%r10,0;\n@%p3 add.u32 %r9,%r9,1;\nmul.lo.u32 %r9,%r9,210;\nmul.wide.u32 %a4,%r7,%r9;\nadd.u64 %a4,%a1,%a4;\ncvt.u64.u32 %a14,%r2;\nmov.u64 %a13,0;\nmov.f32 %f1,0f00000000;\n"
	.asciz "BLOCK:\nsetp.ge.u64 %p2,%a13,%a14;\n@%p2 bra STORE;\n"
# Both schedules use the same ordered 256-column contraction.
.Lq6_block:
	.ascii "cvt.u32.u64 %r10,%a13;\nshr.u32 %r12,%r10,8;\nmul.wide.u32 %a5,%r12,210;\nadd.u64 %a5,%a4,%a5;\nld.global.b16 %h1,[%a5+208];\ncvt.f32.f16 %f2,%h1;\nadd.u64 %a15,%a13,256;\nsetp.gt.u64 %p3,%a15,%a14;\nselp.u64 %a15,%a14,%a15,%p3;\nmov.f32 %f8,0f00000000;\n"
	.ascii "GROUP:\nsetp.ge.u64 %p2,%a13,%a15;\n@%p2 bra BLOCK_END;\ncvt.u32.u64 %r10,%a13;\nand.b32 %r11,%r10,255;\nshr.u32 %r21,%r11,4;\ncvt.u64.u32 %a8,%r21;\nadd.u64 %a8,%a5,%a8;\nld.global.s8 %r22,[%a8+192];\ncvt.rn.f32.s32 %f3,%r22;\nmul.rn.f32 %f3,%f3,%f2;\nadd.u64 %a16,%a13,16;\nsetp.gt.u64 %p3,%a16,%a15;\nselp.u64 %a16,%a15,%a16,%p3;\n"
	.ascii "sub.u64 %a17,%a16,%a13;\n"
	.ascii "setp.lt.u64 %p2,%a17,16;\n"
	.ascii "@%p2 bra LOOP;\n"
	.ascii "cvt.u32.u64 %r10,%a13;\n"
	.ascii "and.b32 %r11,%r10,255;\n"
	.ascii "shr.u32 %r13,%r11,7;\n"
	.ascii "shr.u32 %r14,%r11,5;\n"
	.ascii "and.b32 %r14,%r14,3;\n"
	.ascii "and.b32 %r8,%r11,31;\n"
	.ascii "and.b32 %r15,%r14,1;\n"
	.ascii "shl.b32 %r15,%r15,5;\n"
	.ascii "shl.b32 %r16,%r13,6;\n"
	.ascii "add.u32 %r16,%r16,%r15;\n"
	.ascii "add.u32 %r16,%r16,%r8;\n"
	.ascii "cvt.u64.u32 %a6,%r16;\n"
	.ascii "add.u64 %a6,%a5,%a6;\n"
	.ascii "shl.b32 %r16,%r13,5;\n"
	.ascii "add.u32 %r16,%r16,%r8;\n"
	.ascii "cvt.u64.u32 %a7,%r16;\n"
	.ascii "add.u64 %a7,%a5,%a7;\n"
	.ascii "shr.u32 %r18,%r14,1;\n"
	.ascii "shl.b32 %r18,%r18,2;\n"
	.ascii "shl.b32 %r20,%r14,1;\n"
	.ascii "add.u32 %r23,%r18,8;\n"
	.ascii "add.u32 %r24,%r20,8;\n"
	.ascii "mul.wide.u32 %a9,%r10,4;\n"
	.ascii "add.u64 %a9,%a2,%a9;\n"
	.ascii "ld.global.v4.f32 {%f9,%f10,%f11,%f12},[%a9+0];\n"
	.ascii "ld.global.v4.f32 {%f13,%f14,%f15,%f16},[%a9+16];\n"
	.ascii "ld.global.v4.f32 {%f17,%f18,%f19,%f20},[%a9+32];\n"
	.ascii "ld.global.v4.f32 {%f21,%f22,%f23,%f24},[%a9+48];\n"
	.ascii "ld.global.b16 %h2,[%a6+0];\n"
	.ascii "ld.global.b16 %h3,[%a7+128];\n"
	.ascii "cvt.u32.u16 %r26,%h2;\n"
	.ascii "cvt.u32.u16 %r27,%h3;\n"
	.ascii "shr.u32 %r17,%r26,%r18;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r20;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f9,%f8;\n"
	.ascii "shr.u32 %r17,%r26,%r23;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r24;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f10,%f8;\n"
	.ascii "ld.global.b16 %h2,[%a6+2];\n"
	.ascii "ld.global.b16 %h3,[%a7+130];\n"
	.ascii "cvt.u32.u16 %r26,%h2;\n"
	.ascii "cvt.u32.u16 %r27,%h3;\n"
	.ascii "shr.u32 %r17,%r26,%r18;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r20;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f11,%f8;\n"
	.ascii "shr.u32 %r17,%r26,%r23;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r24;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f12,%f8;\n"
	.ascii "ld.global.b16 %h2,[%a6+4];\n"
	.ascii "ld.global.b16 %h3,[%a7+132];\n"
	.ascii "cvt.u32.u16 %r26,%h2;\n"
	.ascii "cvt.u32.u16 %r27,%h3;\n"
	.ascii "shr.u32 %r17,%r26,%r18;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r20;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f13,%f8;\n"
	.ascii "shr.u32 %r17,%r26,%r23;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r24;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f14,%f8;\n"
	.ascii "ld.global.b16 %h2,[%a6+6];\n"
	.ascii "ld.global.b16 %h3,[%a7+134];\n"
	.ascii "cvt.u32.u16 %r26,%h2;\n"
	.ascii "cvt.u32.u16 %r27,%h3;\n"
	.ascii "shr.u32 %r17,%r26,%r18;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r20;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f15,%f8;\n"
	.ascii "shr.u32 %r17,%r26,%r23;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r24;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f16,%f8;\n"
	.ascii "ld.global.b16 %h2,[%a6+8];\n"
	.ascii "ld.global.b16 %h3,[%a7+136];\n"
	.ascii "cvt.u32.u16 %r26,%h2;\n"
	.ascii "cvt.u32.u16 %r27,%h3;\n"
	.ascii "shr.u32 %r17,%r26,%r18;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r20;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f17,%f8;\n"
	.ascii "shr.u32 %r17,%r26,%r23;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r24;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f18,%f8;\n"
	.ascii "ld.global.b16 %h2,[%a6+10];\n"
	.ascii "ld.global.b16 %h3,[%a7+138];\n"
	.ascii "cvt.u32.u16 %r26,%h2;\n"
	.ascii "cvt.u32.u16 %r27,%h3;\n"
	.ascii "shr.u32 %r17,%r26,%r18;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r20;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f19,%f8;\n"
	.ascii "shr.u32 %r17,%r26,%r23;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r24;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f20,%f8;\n"
	.ascii "ld.global.b16 %h2,[%a6+12];\n"
	.ascii "ld.global.b16 %h3,[%a7+140];\n"
	.ascii "cvt.u32.u16 %r26,%h2;\n"
	.ascii "cvt.u32.u16 %r27,%h3;\n"
	.ascii "shr.u32 %r17,%r26,%r18;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r20;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f21,%f8;\n"
	.ascii "shr.u32 %r17,%r26,%r23;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r24;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f22,%f8;\n"
	.ascii "ld.global.b16 %h2,[%a6+14];\n"
	.ascii "ld.global.b16 %h3,[%a7+142];\n"
	.ascii "cvt.u32.u16 %r26,%h2;\n"
	.ascii "cvt.u32.u16 %r27,%h3;\n"
	.ascii "shr.u32 %r17,%r26,%r18;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r20;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f23,%f8;\n"
	.ascii "shr.u32 %r17,%r26,%r23;\n"
	.ascii "and.b32 %r17,%r17,15;\n"
	.ascii "shr.u32 %r19,%r27,%r24;\n"
	.ascii "and.b32 %r19,%r19,3;\n"
	.ascii "shl.b32 %r19,%r19,4;\n"
	.ascii "or.b32 %r17,%r17,%r19;\n"
	.ascii "sub.s32 %r17,%r17,32;\n"
	.ascii "cvt.rn.f32.s32 %f4,%r17;\n"
	.ascii "mul.rn.f32 %f4,%f3,%f4;\n"
	.ascii "fma.rn.f32 %f8,%f4,%f24,%f8;\n"
	.ascii "add.u64 %a13,%a13,16;\n"
	.ascii "bra GROUP;\n"
	.ascii "LOOP:\nsetp.ge.u64 %p2,%a13,%a16;\n@%p2 bra GROUP;\ncvt.u32.u64 %r10,%a13;\nand.b32 %r11,%r10,255;\nshr.u32 %r13,%r11,7;\nshr.u32 %r14,%r11,5;\nand.b32 %r14,%r14,3;\nand.b32 %r8,%r11,31;\n"
	.ascii "and.b32 %r15,%r14,1;\nshl.b32 %r15,%r15,5;\nshl.b32 %r16,%r13,6;\nadd.u32 %r16,%r16,%r15;\nadd.u32 %r16,%r16,%r8;\ncvt.u64.u32 %a6,%r16;\nadd.u64 %a6,%a5,%a6;\nld.global.u8 %r17,[%a6];\nshr.u32 %r18,%r14,1;\nshl.b32 %r18,%r18,2;\nshr.u32 %r17,%r17,%r18;\nand.b32 %r17,%r17,15;\n"
	.ascii "shl.b32 %r16,%r13,5;\nadd.u32 %r16,%r16,%r8;\ncvt.u64.u32 %a7,%r16;\nadd.u64 %a7,%a5,%a7;\nld.global.u8 %r19,[%a7+128];\nshl.b32 %r20,%r14,1;\nshr.u32 %r19,%r19,%r20;\nand.b32 %r19,%r19,3;\nshl.b32 %r19,%r19,4;\nor.b32 %r17,%r17,%r19;\nsub.s32 %r17,%r17,32;\ncvt.rn.f32.s32 %f4,%r17;\nmul.rn.f32 %f4,%f3,%f4;\n"
	.asciz "mul.wide.u32 %a9,%r10,4;\nadd.u64 %a9,%a2,%a9;\nld.global.f32 %f5,[%a9];\nfma.rn.f32 %f8,%f4,%f5,%f8;\nadd.u64 %a13,%a13,1;\nbra LOOP;\n"
.Lq6_scalar_tail:
	.ascii "BLOCK_END:\nadd.rn.f32 %f1,%f1,%f8;\nbra BLOCK;\nSTORE:\nmul.wide.u32 %a10,%r7,4;\nadd.u64 %a10,%a3,%a10;\nst.global.f32 [%a10],%f1;\nDONE:\nret;\n}\n"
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
	mov rdi,rax
	lea rsi,[rip+.Lq6_scalar_setup]
	call ptx_put
	mov rdi,rax
	lea rsi,[rip+.Lq6_block]
	call ptx_put
	mov rdi,rax
	lea rsi,[rip+.Lq6_scalar_tail]
	call ptx_put
	mov byte ptr [rax],0
	sub rax,rbx
	pop r13
	pop r12
	pop rbx
	ret
	.section .rodata
# A 256-thread CTA computes 32 rows and eight independent blocks at once.
# Only slot zero adds block results, in the original increasing order.
.Lq6_parallel_setup:
	.ascii ".reg .b32 %lane,%slot,%phase,%blocks,%sum_slot,%sum_limit,%shared_offset;\n"
	.ascii ".reg .b64 %shared_ptr,%shared_delta;\n.shared .align 4 .b8 partials[1024];\n"
	.ascii "mov.u32 %r3,%ctaid.x;\nmov.u32 %r5,%tid.x;\nand.b32 %lane,%r5,31;\nshr.u32 %slot,%r5,5;\nmul.wide.u32 %a12,%r3,32;\ncvt.u64.u32 %a15,%lane;\nadd.u64 %a12,%a12,%a15;\ncvt.u32.u64 %r7,%a12;\ncvt.u64.u32 %a18,%r1;\n"
	.ascii "shr.u32 %blocks,%r2,8;\nand.b32 %r10,%r2,255;\nsetp.ne.u32 %p3,%r10,0;\n@%p3 add.u32 %blocks,%blocks,1;\nmul.lo.u32 %r9,%blocks,210;\nmul.wide.u32 %a4,%r7,%r9;\nadd.u64 %a4,%a1,%a4;\ncvt.u64.u32 %a14,%r2;\nmov.f32 %f1,0f00000000;\nmov.u32 %phase,0;\n"
	.ascii "PHASE:\nadd.u32 %r12,%phase,%slot;\nmul.wide.u32 %a13,%r12,256;\nmov.f32 %f8,0f00000000;\nsetp.ge.u64 %p1,%a12,%a18;\n@%p1 bra BLOCK_END;\nsetp.ge.u64 %p2,%a13,%a14;\n@%p2 bra BLOCK_END;\n"
	.byte 0
.Lq6_parallel_tail:
	.ascii "BLOCK_END:\nmov.u64 %shared_ptr,partials;\nmul.wide.u32 %shared_delta,%r5,4;\nadd.u64 %shared_ptr,%shared_ptr,%shared_delta;\nst.shared.f32 [%shared_ptr],%f8;\nbar.sync 0;\n"
	.ascii "setp.ne.u32 %p2,%slot,0;\n@%p2 bra NEXT_PHASE;\nsetp.ge.u64 %p1,%a12,%a18;\n@%p1 bra NEXT_PHASE;\nsub.u32 %sum_limit,%blocks,%phase;\nmin.u32 %sum_limit,%sum_limit,8;\nmov.u32 %sum_slot,0;\n"
	.ascii "SUM:\nsetp.ge.u32 %p2,%sum_slot,%sum_limit;\n@%p2 bra NEXT_PHASE;\nmad.lo.u32 %shared_offset,%sum_slot,32,%lane;\nmul.wide.u32 %shared_delta,%shared_offset,4;\nmov.u64 %shared_ptr,partials;\nadd.u64 %shared_ptr,%shared_ptr,%shared_delta;\nld.shared.f32 %f8,[%shared_ptr];\nadd.rn.f32 %f1,%f1,%f8;\nadd.u32 %sum_slot,%sum_slot,1;\nbra SUM;\n"
	.ascii "NEXT_PHASE:\nbar.sync 0;\nadd.u32 %phase,%phase,8;\nsetp.lt.u32 %p2,%phase,%blocks;\n@%p2 bra PHASE;\nsetp.ne.u32 %p2,%slot,0;\n@%p2 bra DONE;\nsetp.ge.u64 %p1,%a12,%a18;\n@%p1 bra DONE;\nmul.wide.u32 %a10,%r7,4;\nadd.u64 %a10,%a3,%a10;\nst.global.f32 [%a10],%f1;\nDONE:\nret;\n}\n"
	.byte 0
	.text
	.globl ptx_emit_matvec_q6_k_parallel
	.type ptx_emit_matvec_q6_k_parallel,@function
ptx_emit_matvec_q6_k_parallel:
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
	mov rdi,rax
	lea rsi,[rip+.Lq6_parallel_setup]
	call ptx_put
	mov rdi,rax
	lea rsi,[rip+.Lq6_block]
	call ptx_put
	mov rdi,rax
	lea rsi,[rip+.Lq6_parallel_tail]
	call ptx_put
	mov byte ptr [rax],0
	sub rax,rbx
	pop r13
	pop r12
	pop rbx
	ret
	.size ptx_emit_matvec_q6_k_parallel,.-ptx_emit_matvec_q6_k_parallel
	.section .rodata
.Ltimed_param_match: .asciz ".param .u32 cols"
.Ltimed_param: .asciz ", .param .u64 metrics"
.Ltimed_regs_match: .asciz ".reg .b32 %r<30>;\n"
.Ltimed_regs: .asciz ".reg .b32 %timed_terms;\n.reg .b64 %metrics_ptr,%start_ns,%end_ns,%metric_unused,%metric_offset,%terms64;\n"
.Ltimed_init_match: .asciz "cvt.u32.u64 %r7,%a12;\n"
.Ltimed_init: .asciz "ld.param.u64 %metrics_ptr,[metrics];\nmov.u64 %start_ns,%globaltimer;\nmov.u32 %timed_terms,0;\n"
.Ltimed_fma_match: .asciz "fma.rn.f32 %f8,"
.Ltimed_count: .asciz "\nadd.u32 %timed_terms,%timed_terms,1;"
.Ltimed_store_match: .asciz "st.global.f32 [%a10],%f1;\n"
.Ltimed_publish: .asciz "membar.gl;\nmov.u64 %end_ns,%globaltimer;\natom.global.min.u64 %metric_unused,[%metrics_ptr],%start_ns;\nadd.u64 %metric_offset,%metrics_ptr,8;\natom.global.max.u64 %metric_unused,[%metric_offset],%end_ns;\nadd.u64 %metric_offset,%metrics_ptr,16;\natom.global.add.u64 %metric_unused,[%metric_offset],1;\nadd.u64 %metric_offset,%metrics_ptr,24;\ncvt.u64.u32 %terms64,%timed_terms;\natom.global.add.u64 %metric_unused,[%metric_offset],%terms64;\n"
	.text
# Insert text at rdi and preserve the existing NUL-terminated suffix.
# The caller owns a buffer large enough for the emitted PTX.
.Lq6_insert:
	push rbx
	push r12
	push r13
	mov rbx,rdi
	mov r12,rsi
	mov rdi,rsi
	call strlen
	mov r13,rax
	mov rdi,rbx
	call strlen
	lea rdx,[rax+1]
	lea rdi,[rbx+r13]
	mov rsi,rbx
	call memmove
	mov rdi,rbx
	mov rsi,r12
	mov rdx,r13
	call memcpy
	lea rax,[rbx+r13]
	pop r13
	pop r12
	pop rbx
	ret
# rdi=PTX, rsi=unique instruction, rdx=inserted text.
.Lq6_insert_after:
	push rbx
	push r12
	push r13
	mov rbx,rsi
	mov r12,rdx
	call strstr
	mov r13,rax
	mov rdi,rbx
	call strlen
	lea rdi,[r13+rax]
	mov rsi,r12
	call .Lq6_insert
	pop r13
	pop r12
	pop rbx
	ret
	.globl ptx_emit_matvec_q6_k_timed
	.type ptx_emit_matvec_q6_k_timed,@function
ptx_emit_matvec_q6_k_timed:
	push rbx
	push r12
	push r13
	mov rbx,rdi
	call ptx_emit_matvec_q6_k
	mov rdi,rbx
	lea rsi,[rip+.Ltimed_param_match]
	lea rdx,[rip+.Ltimed_param]
	call .Lq6_insert_after
	mov rdi,rbx
	lea rsi,[rip+.Ltimed_regs_match]
	lea rdx,[rip+.Ltimed_regs]
	call .Lq6_insert_after
	mov rdi,rbx
	lea rsi,[rip+.Ltimed_init_match]
	lea rdx,[rip+.Ltimed_init]
	call .Lq6_insert_after
	mov r12,rbx
.Lq6_count_instruction:
	mov rdi,r12
	lea rsi,[rip+.Ltimed_fma_match]
	call strstr
	test rax,rax
	jz .Lq6_count_done
	mov rdi,rax
	mov esi,59
	call strchr
	lea rdi,[rax+1]
	lea rsi,[rip+.Ltimed_count]
	call .Lq6_insert
	mov r12,rax
	jmp .Lq6_count_instruction
.Lq6_count_done:
	mov rdi,rbx
	lea rsi,[rip+.Ltimed_store_match]
	lea rdx,[rip+.Ltimed_publish]
	call .Lq6_insert_after
	mov rdi,rbx
	call strlen
	pop r13
	pop r12
	pop rbx
	ret
	.size ptx_emit_matvec_q6_k_timed,.-ptx_emit_matvec_q6_k_timed
	.section .note.GNU-stack,"",@progbits
