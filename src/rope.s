	.intel_syntax noprefix
	.text
	.globl rope_table
	.type rope_table, @function
rope_table:
	sub rsp, 40
	shr edx, 1
	mov ecx, ecx
	mov [rsp + 24], rcx
	movsd [rsp], xmm0
	fld1
	fld qword ptr [rsp]
	fyl2x
	fstp qword ptr [rsp + 8]
	xor r8d, r8d
	cvtsi2sd xmm2, edx
.Lrope_loop:
	cmp r8d, edx
	jae .Lrope_return
	cvtsi2sd xmm1, r8d
	divsd xmm1, xmm2
	mulsd xmm1, [rsp + 8]
	movsd [rsp + 16], xmm1
	fld qword ptr [rsp + 16]
	fchs
	fld st(0)
	frndint
	fxch st(1)
	fsub st(0), st(1)
	f2xm1
	fld1
	faddp st(1), st(0)
	fscale
	fstp st(1)
	fild qword ptr [rsp + 24]
	fmulp st(1), st(0)
	fsincos
	fstp dword ptr [rdi + r8 * 4]
	fstp dword ptr [rsi + r8 * 4]
	inc r8d
	jmp .Lrope_loop
.Lrope_return:
	add rsp, 40
	ret
	.size rope_table, . - rope_table
	.section .note.GNU-stack,"",@progbits
