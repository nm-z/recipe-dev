	.intel_syntax noprefix
	.section .rodata
	.p2align 4
.Lrope_sign_mask:
	.quad 0x8000000000000000, 0
.Lrope_one:
	.quad 0x3ff0000000000000
.Lrope_minus_one:
	.quad 0xbff0000000000000
.Lrope_minus_two:
	.long 0xc0000000
.Lrope_reduce_scale:
	.quad 0x41645f306dc9c883
.Lrope_pio2:
	.quad 0x3ff921fb54442d18
.Lrope_large_scale:
	.quad 0x3c1921fb54442d18
.Lrope_signs:
	.quad 0x3ff0000000000000, 0xbff0000000000000, 0xbff0000000000000, 0x3ff0000000000000
.Lrope_sin_c1:
	.quad 0xbf2994eb3774cf24
.Lrope_sin_c2:
	.quad 0x3f81107605230bc4
.Lrope_sin_c3:
	.quad 0xbfc555545995a603
.Lrope_cos_c1:
	.quad 0xbfdffffffd0c621c
.Lrope_cos_c2:
	.quad 0x3fa55553e1068f19
.Lrope_cos_c3:
	.quad 0xbf56c087e89a359d
.Lrope_cos_c4:
	.quad 0x3ef99343027bf8c3
.Lrope_inv_pio4:
	.long 162,41721,10680707,-1560706194,-108827058,-2089923004,1850622997,1313084713,1142237692,355073063,704390999,-64530479,660066805,1473377588,-772459299,-181084736,886948059,-574563486,-1059364203,-614296167,1653971260,-1785119677,-1724103792,1011060801
	.text
	.globl rope_table
	.type rope_table, @function
rope_table:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	sub rsp, 32
	mov rbx, rdi
	mov rbp, rsi
	mov r12d, edx
	shr r12d, 1
	xor r13d, r13d
	mov r14d, ecx
	cvtsd2ss xmm0, xmm0
	movss [rsp + 8], xmm0
	cvtsi2ss xmm1, edx
	movss xmm2, [rip + .Lrope_minus_two]
	divss xmm2, xmm1
	movss [rsp + 12], xmm2
	fld1
	fld dword ptr [rsp + 8]
	fyl2x
	fld dword ptr [rsp + 12]
	fmulp st(1), st(0)
	fld st(0)
	frndint
	fxch st(1)
	fsub st(0), st(1)
	f2xm1
	fld1
	faddp st(1), st(0)
	fscale
	fstp st(1)
	fstp dword ptr [rsp + 8]
	cvtsi2ss xmm0, r14
	movss [rsp], xmm0
.Lrope_loop:
	cmp r13d, r12d
	jae .Lrope_return
	movss xmm0, [rsp]
	mov esi, 1
	call .Lrope_sincos
	movss [rbx + r13 * 4], xmm0
	movss xmm0, [rsp]
	xor esi, esi
	call .Lrope_sincos
	movss [rbp + r13 * 4], xmm0
	movss xmm0, [rsp]
	mulss xmm0, [rsp + 8]
	movss [rsp], xmm0
	inc r13d
	jmp .Lrope_loop
.Lrope_return:
	vzeroupper
	add rsp, 32
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size rope_table, . - rope_table
.Lrope_sincos:
	movd eax, xmm0
	mov ecx, eax
	shr ecx, 20
	and ecx, 2047
	cmp ecx, 1012
	jae .Ltrig_mid_check
	cmp ecx, 920
	jb .Ltrig_tiny
	cvtss2sd xmm0, xmm0
	movapd xmm1, xmm0
	mulsd xmm1, xmm1
	xor edx, edx
	test esi, esi
	jnz .Ltrig_cos
	jmp .Ltrig_sin
.Ltrig_tiny:
	test esi, esi
	jz .Ltrig_return
	mov eax, 0x3f800000
	movd xmm0, eax
.Ltrig_return:
	ret
.Ltrig_mid_check:
	cmp ecx, 1071
	jae .Ltrig_large_check
	cvtss2sd xmm0, xmm0
	movapd xmm1, xmm0
	mulsd xmm1, [rip + .Lrope_reduce_scale]
	cvttsd2si ecx, xmm1
	add ecx, 8388608
	sar ecx, 24
	cvtsi2sd xmm1, ecx
	xorpd xmm1, [rip + .Lrope_sign_mask]
	movsd xmm2, [rip + .Lrope_pio2]
	vfmadd213sd xmm1, xmm2, xmm0
	movapd xmm0, xmm1
	mov edx, ecx
	and edx, 2
	mov r8d, ecx
	and r8d, 3
	and ecx, 1
	jmp .Ltrig_reduced
.Ltrig_large_check:
	cmp ecx, 2040
	jae .Ltrig_invalid
	mov r8d, eax
	shr r8d, 26
	and r8d, 15
	mov ecx, eax
	shr ecx, 23
	and ecx, 7
	mov r9d, eax
	and r9d, 16777215
	or r9d, 8388608
	shl r9d, cl
	lea r11, [rip + .Lrope_inv_pio4]
	mov ecx, [r11 + r8 * 4]
	imul ecx, r9d
	shl rcx, 32
	mov r10d, [r11 + r8 * 4 + 32]
	imul r10, r9
	shr r10, 32
	or rcx, r10
	mov r10d, [r11 + r8 * 4 + 16]
	imul r10, r9
	add rcx, r10
	mov r10, 0x2000000000000000
	add r10, rcx
	shr r10, 62
	mov r9, r10
	shl r9, 62
	sub rcx, r9
	cvtsi2sd xmm0, rcx
	mulsd xmm0, [rip + .Lrope_large_scale]
	shr eax, 31
	add eax, r10d
	mov edx, eax
	and edx, 2
	mov r8d, eax
	and r8d, 3
	mov ecx, r10d
	and ecx, 1
.Ltrig_reduced:
	movapd xmm1, xmm0
	mulsd xmm1, xmm1
	xor ecx, esi
	test ecx, ecx
	jnz .Ltrig_cos
	lea r11, [rip + .Lrope_signs]
	mulsd xmm0, [r11 + r8 * 8]
.Ltrig_sin:
	movapd xmm2, xmm1
	movsd xmm5, [rip + .Lrope_sin_c1]
	movsd xmm6, [rip + .Lrope_sin_c2]
	vfmadd213sd xmm2, xmm5, xmm6
	movapd xmm3, xmm1
	mulsd xmm3, xmm0
	movapd xmm4, xmm1
	mulsd xmm4, xmm3
	movsd xmm5, [rip + .Lrope_sin_c3]
	vfmadd213sd xmm3, xmm5, xmm0
	vfmadd213sd xmm2, xmm4, xmm3
	cvtsd2ss xmm0, xmm2
	ret
.Ltrig_cos:
	movsd xmm2, [rip + .Lrope_cos_c1]
	movsd xmm3, [rip + .Lrope_cos_c2]
	movsd xmm4, [rip + .Lrope_cos_c3]
	movsd xmm5, [rip + .Lrope_cos_c4]
	movsd xmm6, [rip + .Lrope_one]
	test edx, edx
	jz .Ltrig_cos_coefficients
	xorpd xmm2, [rip + .Lrope_sign_mask]
	xorpd xmm3, [rip + .Lrope_sign_mask]
	xorpd xmm4, [rip + .Lrope_sign_mask]
	xorpd xmm5, [rip + .Lrope_sign_mask]
	xorpd xmm6, [rip + .Lrope_sign_mask]
.Ltrig_cos_coefficients:
	vfmadd213sd xmm5, xmm1, xmm4
	vfmadd213sd xmm2, xmm1, xmm6
	movapd xmm7, xmm1
	mulsd xmm7, xmm1
	movapd xmm8, xmm1
	mulsd xmm8, xmm7
	vfmadd213sd xmm7, xmm3, xmm2
	vfmadd213sd xmm5, xmm8, xmm7
	cvtsd2ss xmm0, xmm5
	ret
.Ltrig_invalid:
	subss xmm0, xmm0
	divss xmm0, xmm0
	ret
	.section .note.GNU-stack,"",@progbits
