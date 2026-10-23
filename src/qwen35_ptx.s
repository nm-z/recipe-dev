	.intel_syntax noprefix
	.section .rodata
.Lhead: .asciz ".version 7.0\n.target sm_"
.Laddress: .asciz "\n.address_size 64\n"
.Ltable_head: .asciz ".const .align 2 .u16 "
.Ltable_open: .asciz "["
.Ltable_values: .asciz "] = {"
.Lcomma: .asciz ","
.Ltable_end: .asciz "};\n"
.Lt0: .asciz "q35_iq2xxs"
.Lt1: .asciz "q35_iq1"
.Lt2: .asciz "q35_iq2xs"
.Lt3: .asciz "q35_iq2s"
.Lt4: .asciz "q35_iq3xxs"
.Lt5: .asciz "q35_iq3s"
	.balign 8
.Ltables:
	.quad .Lt0,q35_iq2xxs,256,.Lt1,q35_iq1,2048
	.quad .Lt2,q35_iq2xs,512,.Lt3,q35_iq2s,1024
	.quad .Lt4,q35_iq3xxs,256,.Lt5,q35_iq3s,512
.Lentry: .asciz ".visible .entry "
.Lentry_args:
	.ascii "(.param .u64 w,.param .u64 x,.param .u64 y,.param .u32 rows,.param .u32 cols) {\n"
	.ascii ".reg .u64 %a<12>; .reg .u32 %r<12>; .reg .f32 %f<6>; .reg .pred %p<3>;\n"
	.ascii "ld.param.u64 %a0,[w]; ld.param.u64 %a1,[x]; ld.param.u64 %a2,[y]; ld.param.u32 %r0,[rows]; ld.param.u32 %r1,[cols];\n"
	.ascii "mov.u32 %r2,%ctaid.x; mov.u32 %r3,%ntid.x; mov.u32 %r4,%tid.x; mad.lo.u32 %r2,%r2,%r3,%r4; setp.ge.u32 %p0,%r2,%r0; @%p0 bra DONE;\n"
	.asciz "mov.u32 %r3,"
.Lstride: .asciz "; shr.u32 %r4,%r1,8; mul.lo.u32 %r4,%r4,%r3; mul.wide.u32 %a3,%r2,%r4; add.u64 %a3,%a0,%a3; mov.u32 %r5,0; mov.f32 %f0,0f00000000; BLOCK: setp.ge.u32 %p0,%r5,%r1; @%p0 bra STORE; mov.u32 %r6,0; mov.f32 %f1,0f00000000; COLUMN: { .param .u64 rp; .param .u32 cp; .param .u32 tp; .param .f32 value; st.param.u64 [rp],%a3; st.param.u32 [cp],%r6; mov.u32 %r7,"
.Lcall:
	.ascii "; st.param.u32 [tp],%r7; call (value),q35_weight,(rp,cp,tp); ld.param.f32 %f2,[value]; }\n"
	.ascii "add.u32 %r7,%r5,%r6; mul.wide.u32 %a4,%r7,4; add.u64 %a4,%a1,%a4; ld.global.f32 %f3,[%a4]; fma.rn.f32 %f1,%f2,%f3,%f1; add.u32 %r6,%r6,1; setp.lt.u32 %p0,%r6,256; @%p0 bra COLUMN;\n"
	.ascii "add.rn.f32 %f0,%f0,%f1; add.u32 %r5,%r5,256; cvt.u64.u32 %a4,%r3; add.u64 %a3,%a3,%a4; bra BLOCK; STORE: mul.wide.u32 %a4,%r2,4; add.u64 %a4,%a2,%a4; st.global.f32 [%a4],%f0; DONE: ret; }\n"
	.byte 0
.Lweight:
	.ascii ".func (.param .f32 result) q35_weight(.param .u64 row,.param .u32 column,.param .u32 type) {\n"
	.ascii ".reg .u64 %a<10>; .reg .u32 %r<24>; .reg .b16 %h<2>; .reg .f32 %f<6>; .reg .pred %p<3>;\n"
	.ascii "ld.param.u64 %a0,[row]; ld.param.u32 %r0,[column]; ld.param.u32 %r1,[type]; mov.u32 %r2,0;\n"
	.ascii "setp.eq.u32 %p0,%r1,10; @%p0 mov.u32 %r2,80; setp.eq.u32 %p0,%r1,11; @%p0 mov.u32 %r2,108;\n"
	.ascii "setp.eq.u32 %p0,%r1,29; @%p0 bra IQ1M_HALF; cvt.u64.u32 %a1,%r2; add.u64 %a1,%a0,%a1; ld.global.b16 %h0,[%a1]; cvt.f32.f16 %f0,%h0; bra SELECT;\n"
	.ascii "IQ1M_HALF: ld.global.u16 %r2,[%a0+48]; ld.global.u16 %r3,[%a0+50]; ld.global.u16 %r4,[%a0+52]; ld.global.u16 %r5,[%a0+54]; shr.u32 %r2,%r2,12; shr.u32 %r3,%r3,8; and.b32 %r3,%r3,240; shr.u32 %r4,%r4,4; and.b32 %r4,%r4,3840; and.b32 %r5,%r5,61440; or.b32 %r2,%r2,%r3; or.b32 %r2,%r2,%r4; or.b32 %r2,%r2,%r5; cvt.u16.u32 %h0,%r2; cvt.f32.f16 %f0,%h0;\n"
	.ascii "SELECT: setp.eq.u32 %p0,%r1,10; @%p0 bra Q2; setp.eq.u32 %p0,%r1,11; @%p0 bra Q3; setp.eq.u32 %p0,%r1,19; @%p0 bra IQ1S; setp.eq.u32 %p0,%r1,29; @%p0 bra IQ1M; setp.eq.u32 %p0,%r1,23; @%p0 bra IQ4XS; and.b32 %r2,%r0,7;\n"
	.ascii "setp.eq.u32 %p0,%r1,17; @%p0 bra IQ2XS; setp.eq.u32 %p0,%r1,22; @%p0 bra IQ2S; setp.eq.u32 %p0,%r1,18; @%p0 bra IQ3XXS; setp.eq.u32 %p0,%r1,21; @%p0 bra IQ3S;\n"
	.ascii "IQ2XXS: shr.u32 %r3,%r0,5; mad.lo.u32 %r3,%r3,8,2; shr.u32 %r4,%r0,3; and.b32 %r4,%r4,3; add.u32 %r5,%r3,%r4; cvt.u64.u32 %a1,%r5; add.u64 %a1,%a0,%a1; ld.global.u8 %r5,[%a1]; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u16 %r6,[%a1+4]; ld.global.u16 %r7,[%a1+6]; shl.b32 %r7,%r7,16; or.b32 %r6,%r6,%r7; shr.u32 %r7,%r6,28; cvt.rn.f32.u32 %f1,%r7; add.rn.f32 %f1,%f1,0f3f000000; mul.rn.f32 %f0,%f0,%f1; mul.rn.f32 %f0,%f0,0f3e800000; mul.lo.u32 %r4,%r4,7; shr.u32 %r6,%r6,%r4; and.b32 %r6,%r6,127; mov.u64 %a2,q35_iq2xxs; bra IQ2_PARITY;\n"
	.ascii "IQ2XS: shr.u32 %r3,%r0,3; mad.lo.u32 %r3,%r3,2,2; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u16 %r5,[%a1]; shr.u32 %r6,%r5,9; and.b32 %r5,%r5,511; popc.b32 %r7,%r6; and.b32 %r7,%r7,1; shl.b32 %r7,%r7,7; or.b32 %r6,%r6,%r7; shr.u32 %r3,%r0,5; add.u32 %r3,%r3,66; mov.u64 %a2,q35_iq2xs; bra IQ2_FACTOR;\n"
	.ascii "IQ2S: shr.u32 %r3,%r0,3; add.u32 %r4,%r3,2; cvt.u64.u32 %a1,%r4; add.u64 %a1,%a0,%a1; ld.global.u8 %r5,[%a1]; shr.u32 %r4,%r3,2; add.u32 %r4,%r4,66; cvt.u64.u32 %a1,%r4; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1]; and.b32 %r4,%r3,3; shl.b32 %r4,%r4,1; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,3; shl.b32 %r7,%r7,8; or.b32 %r5,%r5,%r7; add.u32 %r4,%r3,34; cvt.u64.u32 %a1,%r4; add.u64 %a1,%a0,%a1; ld.global.u8 %r6,[%a1]; shr.u32 %r3,%r0,5; add.u32 %r3,%r3,74; mov.u64 %a2,q35_iq2s;\n"
	.ascii "IQ2_FACTOR: cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1]; shr.u32 %r4,%r0,4; and.b32 %r4,%r4,1; shl.b32 %r4,%r4,2; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,15; cvt.rn.f32.u32 %f1,%r7; add.rn.f32 %f1,%f1,0f3f000000; mul.rn.f32 %f0,%f0,%f1; mul.rn.f32 %f0,%f0,0f3e800000; bra IQ2_LEVEL;\n"
	.ascii "IQ2_PARITY: popc.b32 %r7,%r6; and.b32 %r7,%r7,1; shl.b32 %r7,%r7,7; or.b32 %r6,%r6,%r7;\n"
	.ascii "IQ2_LEVEL: mul.wide.u32 %a1,%r5,2; add.u64 %a1,%a2,%a1; ld.const.u16 %r7,[%a1]; shl.b32 %r4,%r2,1; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,3; setp.eq.u32 %p0,%r7,0; setp.eq.u32 %p1,%r7,1; selp.u32 %r7,25,43,%p1; selp.u32 %r7,8,%r7,%p0; bra SIGN;\n"
	.ascii "IQ3XXS: shr.u32 %r3,%r0,2; add.u32 %r3,%r3,2; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r5,[%a1]; shr.u32 %r3,%r0,5; mad.lo.u32 %r3,%r3,4,66; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u16 %r6,[%a1]; ld.global.u16 %r7,[%a1+2]; shl.b32 %r7,%r7,16; or.b32 %r6,%r6,%r7; shr.u32 %r7,%r6,28; cvt.rn.f32.u32 %f1,%r7; add.rn.f32 %f1,%f1,0f3f000000; mul.rn.f32 %f0,%f0,%f1; mul.rn.f32 %f0,%f0,0f3f000000; shr.u32 %r4,%r0,3; and.b32 %r4,%r4,3; mul.lo.u32 %r4,%r4,7; shr.u32 %r6,%r6,%r4; and.b32 %r6,%r6,127; popc.b32 %r7,%r6; and.b32 %r7,%r7,1; shl.b32 %r7,%r7,7; or.b32 %r6,%r6,%r7; mov.u64 %a2,q35_iq3xxs; bra IQ3_LEVEL;\n"
	.ascii "IQ3S: shr.u32 %r3,%r0,2; add.u32 %r4,%r3,2; cvt.u64.u32 %a1,%r4; add.u64 %a1,%a0,%a1; ld.global.u8 %r5,[%a1]; shr.u32 %r4,%r3,3; add.u32 %r4,%r4,66; cvt.u64.u32 %a1,%r4; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1]; and.b32 %r4,%r3,7; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,1; shl.b32 %r7,%r7,8; or.b32 %r5,%r5,%r7; shr.u32 %r3,%r0,3; add.u32 %r3,%r3,74; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r6,[%a1]; shr.u32 %r3,%r0,6; add.u32 %r3,%r3,106; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1]; shr.u32 %r4,%r0,5; and.b32 %r4,%r4,1; shl.b32 %r4,%r4,2; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,15; mad.lo.u32 %r7,%r7,2,1; cvt.rn.f32.u32 %f1,%r7; mul.rn.f32 %f0,%f0,%f1; mov.u64 %a2,q35_iq3s;\n"
	.ascii "IQ3_LEVEL: mul.wide.u32 %a1,%r5,2; add.u64 %a1,%a2,%a1; ld.const.u16 %r7,[%a1]; and.b32 %r4,%r0,3; mul.lo.u32 %r4,%r4,3; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,7; setp.eq.u32 %p0,%r1,21; @%p0 bra IQ3_ODD; setp.eq.u32 %p0,%r7,7; mad.lo.u32 %r7,%r7,8,4; @%p0 mov.u32 %r7,62; bra SIGN; IQ3_ODD: mad.lo.u32 %r7,%r7,2,1;\n"
	.ascii "SIGN: cvt.rn.f32.u32 %f1,%r7; mul.rn.f32 %f0,%f0,%f1; shr.u32 %r6,%r6,%r2; and.b32 %r6,%r6,1; setp.ne.u32 %p0,%r6,0; @%p0 neg.f32 %f0,%f0; bra RETURN;\n"
	.ascii "IQ1S: shr.u32 %r3,%r0,5; mad.lo.u32 %r3,%r3,2,34; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u16 %r6,[%a1]; shr.u32 %r4,%r0,3; and.b32 %r4,%r4,3; mul.lo.u32 %r4,%r4,3; shr.u32 %r5,%r6,%r4; and.b32 %r5,%r5,7; shl.b32 %r5,%r5,8; shr.u32 %r3,%r0,3; add.u32 %r3,%r3,2; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1]; or.b32 %r5,%r5,%r7; shr.u32 %r7,%r6,12; and.b32 %r7,%r7,7; shr.u32 %r6,%r6,15; bra IQ1_FACTOR;\n"
	.ascii "IQ1M: shr.u32 %r3,%r0,4; add.u32 %r3,%r3,32; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r6,[%a1]; shr.u32 %r4,%r0,3; and.b32 %r4,%r4,1; shl.b32 %r4,%r4,2; shr.u32 %r6,%r6,%r4; and.b32 %r5,%r6,7; shl.b32 %r5,%r5,8; shr.u32 %r6,%r6,3; and.b32 %r6,%r6,1; shr.u32 %r3,%r0,3; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1]; or.b32 %r5,%r5,%r7; shr.u32 %r3,%r0,6; mad.lo.u32 %r3,%r3,2,48; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u16 %r7,[%a1]; shr.u32 %r4,%r0,4; and.b32 %r4,%r4,3; mul.lo.u32 %r4,%r4,3; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,7;\n"
	.ascii "IQ1_FACTOR: mad.lo.u32 %r7,%r7,2,1; cvt.rn.f32.u32 %f1,%r7; mul.rn.f32 %f0,%f0,%f1; mul.wide.u32 %a1,%r5,2; mov.u64 %a2,q35_iq1; add.u64 %a1,%a2,%a1; ld.const.u16 %r7,[%a1]; and.b32 %r4,%r0,7; shl.b32 %r4,%r4,1; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,3; sub.s32 %r7,%r7,1; cvt.rn.f32.s32 %f1,%r7; setp.ne.u32 %p0,%r6,0; selp.f32 %f2,0fbe000000,0f3e000000,%p0; add.rn.f32 %f1,%f1,%f2; mul.rn.f32 %f0,%f0,%f1; bra RETURN;\n"
	.ascii "IQ4XS: shr.u32 %r3,%r0,5; ld.global.u16 %r6,[%a0+2]; shl.b32 %r4,%r3,1; shr.u32 %r6,%r6,%r4; and.b32 %r6,%r6,3; shl.b32 %r6,%r6,4; shr.u32 %r4,%r3,1; add.u32 %r4,%r4,4; cvt.u64.u32 %a1,%r4; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1]; and.b32 %r4,%r3,1; shl.b32 %r4,%r4,2; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,15; or.b32 %r7,%r7,%r6; sub.s32 %r7,%r7,32; cvt.rn.f32.s32 %f1,%r7; mul.rn.f32 %f0,%f0,%f1; shl.b32 %r3,%r3,4; and.b32 %r4,%r0,15; add.u32 %r3,%r3,%r4; add.u32 %r3,%r3,8; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1]; and.b32 %r4,%r0,16; shr.u32 %r4,%r4,2; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,15; mov.u64 %a2,q35_iq4; cvt.u64.u32 %a1,%r7; add.u64 %a1,%a2,%a1; ld.const.s8 %r7,[%a1]; cvt.rn.f32.s32 %f1,%r7; mul.rn.f32 %f0,%f0,%f1; bra RETURN;\n"
	.ascii "Q2: shr.u32 %r3,%r0,7; shl.b32 %r3,%r3,5; and.b32 %r4,%r0,31; add.u32 %r3,%r3,%r4; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r5,[%a1+16]; shr.u32 %r4,%r0,5; and.b32 %r4,%r4,3; shl.b32 %r4,%r4,1; shr.u32 %r5,%r5,%r4; and.b32 %r5,%r5,3; shr.u32 %r3,%r0,4; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r6,[%a1]; and.b32 %r7,%r6,15; cvt.rn.f32.u32 %f1,%r7; mul.rn.f32 %f0,%f0,%f1; cvt.rn.f32.u32 %f1,%r5; mul.rn.f32 %f0,%f0,%f1; ld.global.b16 %h0,[%a0+82]; cvt.f32.f16 %f2,%h0; shr.u32 %r6,%r6,4; cvt.rn.f32.u32 %f1,%r6; mul.rn.f32 %f2,%f2,%f1; sub.rn.f32 %f0,%f0,%f2; bra RETURN;\n"
	.ascii "Q3: shr.u32 %r3,%r0,7; shl.b32 %r3,%r3,5; and.b32 %r4,%r0,31; add.u32 %r3,%r3,%r4; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r5,[%a1+32]; shr.u32 %r4,%r0,5; and.b32 %r6,%r4,3; shl.b32 %r6,%r6,1; shr.u32 %r5,%r5,%r6; and.b32 %r5,%r5,3; and.b32 %r3,%r0,31; cvt.u64.u32 %a1,%r3; add.u64 %a1,%a0,%a1; ld.global.u8 %r6,[%a1]; shr.u32 %r6,%r6,%r4; and.b32 %r6,%r6,1; sub.u32 %r6,1,%r6; shl.b32 %r6,%r6,2; sub.s32 %r5,%r5,%r6; shr.u32 %r3,%r0,4; and.b32 %r4,%r3,7; cvt.u64.u32 %a1,%r4; add.u64 %a1,%a0,%a1; ld.global.u8 %r6,[%a1+96]; shr.u32 %r4,%r3,3; shl.b32 %r4,%r4,2; shr.u32 %r6,%r6,%r4; and.b32 %r6,%r6,15; and.b32 %r4,%r3,3; cvt.u64.u32 %a1,%r4; add.u64 %a1,%a0,%a1; ld.global.u8 %r7,[%a1+104]; shr.u32 %r4,%r3,2; shl.b32 %r4,%r4,1; shr.u32 %r7,%r7,%r4; and.b32 %r7,%r7,3; shl.b32 %r7,%r7,4; or.b32 %r7,%r7,%r6; sub.s32 %r7,%r7,32; cvt.rn.f32.s32 %f1,%r7; mul.rn.f32 %f0,%f0,%f1; cvt.rn.f32.s32 %f1,%r5; mul.rn.f32 %f0,%f0,%f1;\n"
	.asciz "RETURN: st.param.f32 [result],%f0; ret; }\n.const .align 1 .s8 q35_iq4[16]={-127,-104,-83,-65,-49,-35,-22,-10,1,13,25,38,53,69,89,113};\n"
	.text
# qwen35_emit_matvec(output, sm, ggml_type, kernel_name) -> bytes or -95.
# Every scalar instruction explicitly selects its model rounding. A complete
# stored block is an ascending FMA run; block sums retain their source order.
	.globl qwen35_emit_matvec
	.type qwen35_emit_matvec,@function
qwen35_emit_matvec:
	cmp edx, 0
	je .Lemit_f32
	cmp edx, 8
	je .Lemit_q8
	cmp edx, 12
	je .Lemit_q4
	cmp edx, 14
	je .Lemit_q6
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 24
	mov rbx, rdi
	mov [rsp], esi
	mov [rsp + 4], edx
	mov [rsp + 8], rcx
	mov eax, 84
	cmp edx, 10
	je .Lemit_valid
	mov eax, 110
	cmp edx, 11
	je .Lemit_valid
	cmp edx, 21
	je .Lemit_valid
	mov eax, 66
	cmp edx, 16
	je .Lemit_valid
	mov eax, 74
	cmp edx, 17
	je .Lemit_valid
	mov eax, 98
	cmp edx, 18
	je .Lemit_valid
	mov eax, 50
	cmp edx, 19
	je .Lemit_valid
	mov eax, 82
	cmp edx, 22
	je .Lemit_valid
	mov eax, 136
	cmp edx, 23
	je .Lemit_valid
	mov eax, 56
	cmp edx, 29
	jne .Lemit_bad
.Lemit_valid:
	mov [rsp + 16], eax
	lea rsi, [rip + .Lhead]
	call ptx_put
	mov rdi, rax
	mov esi, [rsp]
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Laddress]
	call ptx_put
	mov r12, rax
	lea r13, [rip + .Ltables]
	xor r14d, r14d
.Lemit_table:
	mov rdi, r12
	lea rsi, [rip + .Ltable_head]
	call ptx_put
	mov rdi, rax
	mov rsi, [r13]
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Ltable_open]
	call ptx_put
	mov rdi, rax
	mov esi, [r13 + 16]
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Ltable_values]
	call ptx_put
	mov r12, rax
	xor ebp, ebp
.Lemit_word:
	test ebp, ebp
	jz .Lemit_number
	mov rdi, r12
	lea rsi, [rip + .Lcomma]
	call ptx_put
	mov r12, rax
.Lemit_number:
	mov rax, [r13 + 8]
	movzx esi, word ptr [rax + rbp*2]
	mov rdi, r12
	call ptx_put_u32
	mov r12, rax
	inc ebp
	cmp rbp, [r13 + 16]
	jb .Lemit_word
	mov rdi, r12
	lea rsi, [rip + .Ltable_end]
	call ptx_put
	mov r12, rax
	add r13, 24
	inc r14d
	cmp r14d, 6
	jb .Lemit_table
	mov rdi, r12
	lea rsi, [rip + .Lweight]
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Lentry]
	call ptx_put
	mov rdi, rax
	mov rsi, [rsp + 8]
	call ptx_put
	mov rdi, rax
	lea rsi, [rip + .Lentry_args]
	call ptx_put
	mov rdi, rax
	mov esi, [rsp + 16]
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Lstride]
	call ptx_put
	mov rdi, rax
	mov esi, [rsp + 4]
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + .Lcall]
	call ptx_put
	mov byte ptr [rax], 0
	sub rax, rbx
	jmp .Lemit_done
.Lemit_bad:
	mov rax, -95
.Lemit_done:
	add rsp, 24
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
.Lemit_f32:
	mov rdx, rcx
	jmp ptx_emit_matvec_f32
.Lemit_q8:
	mov rdx, rcx
	jmp ptx_emit_matvec_q8_0
.Lemit_q4:
	mov rdx, rcx
	jmp ptx_emit_matvec_q4_k
.Lemit_q6:
	mov rdx, rcx
	jmp ptx_emit_matvec_q6_k_parallel
	.size qwen35_emit_matvec,.-qwen35_emit_matvec
	.section .note.GNU-stack,"",@progbits
