.macro WEIGHT_DECODER prefix
\prefix\()half_subnormal:
	.long 0x33800000
\prefix\()half:
	mov eax, edi
	and eax, 0x8000
	shl eax, 16
	mov edx, edi
	and edx, 0x7c00
	mov ecx, edi
	and ecx, 0x03ff
	test edx, edx
	jz \prefix\()half_small
	cmp edx, 0x7c00
	je \prefix\()half_special
	add edx, 0x1c000
	shl edx, 13
	shl ecx, 13
	or eax, edx
	or eax, ecx
	movd xmm0, eax
	ret
\prefix\()half_special:
	or eax, 0x7f800000
	shl ecx, 13
	or eax, ecx
	movd xmm0, eax
	ret
\prefix\()half_small:
	cvtsi2ss xmm0, ecx
	mulss xmm0, [rip + \prefix\()half_subnormal]
	movd xmm1, eax
	por xmm0, xmm1
	ret

\prefix\()row_decode:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov r12, rdi
	mov r13, rsi
	mov r14d, edx
	mov r15d, ecx
	xor ebx, ebx
	cmp r15d, 0
	je \prefix\()decode_f32
	cmp r15d, 1
	je \prefix\()decode_f16
	cmp r15d, 30
	je \prefix\()decode_bf16
	cmp r15d, 8
	je \prefix\()decode_q8_check
	cmp r15d, 12
	je \prefix\()decode_k_check
	cmp r15d, 14
	je \prefix\()decode_k_check
	mov rax, -95
	jmp \prefix\()decode_return
\prefix\()decode_q8_check:
	test r14d, 31
	jnz \prefix\()decode_bad
	jmp \prefix\()decode_quant
\prefix\()decode_k_check:
	test r14d, 255
	jnz \prefix\()decode_bad
\prefix\()decode_quant:
	cmp ebx, r14d
	jae \prefix\()decode_ok
	cmp r15d, 8
	je \prefix\()decode_q8
	mov eax, ebx
	shr eax, 8
	cmp r15d, 14
	je \prefix\()decode_q6
	imul eax, eax, 144
	lea r8, [r13 + rax]
	movzx edi, word ptr [r8]
	call \prefix\()half
	movaps xmm2, xmm0
	movzx edi, word ptr [r8 + 2]
	call \prefix\()half
	movaps xmm3, xmm0
	mov r9d, ebx
	shr r9d, 5
	and r9d, 7
	cmp r9d, 4
	jae \prefix\()decode_q4_high
	movzx eax, byte ptr [r8 + r9 + 4]
	and eax, 63
	movzx edx, byte ptr [r8 + r9 + 8]
	and edx, 63
	jmp \prefix\()decode_q4_scales
\prefix\()decode_q4_high:
	movzx eax, byte ptr [r8 + r9 + 8]
	mov edx, eax
	and eax, 15
	shr edx, 4
	movzx ecx, byte ptr [r8 + r9]
	shr ecx, 6
	shl ecx, 4
	or eax, ecx
	movzx ecx, byte ptr [r8 + r9 + 4]
	shr ecx, 6
	shl ecx, 4
	or edx, ecx
\prefix\()decode_q4_scales:
	cvtsi2ss xmm4, eax
	mulss xmm4, xmm2
	cvtsi2ss xmm5, edx
	mulss xmm5, xmm3
	mov eax, ebx
	and eax, 255
	shr eax, 6
	shl eax, 5
	mov edx, ebx
	and edx, 31
	add eax, edx
	movzx eax, byte ptr [r8 + rax + 16]
	mov ecx, r9d
	and ecx, 1
	shl ecx, 2
	shr eax, cl
	and eax, 15
	cvtsi2ss xmm0, eax
	mulss xmm0, xmm4
	subss xmm0, xmm5
	jmp \prefix\()decode_store
\prefix\()decode_q6:
	imul eax, eax, 210
	lea r8, [r13 + rax]
	movzx edi, word ptr [r8 + 208]
	call \prefix\()half
	movaps xmm2, xmm0
	mov r9d, ebx
	shr r9d, 7
	and r9d, 1
	mov r10d, ebx
	shr r10d, 5
	and r10d, 3
	mov r11d, ebx
	and r11d, 31
	mov eax, r9d
	shl eax, 6
	mov edx, r10d
	and edx, 1
	shl edx, 5
	add eax, edx
	add eax, r11d
	movzx eax, byte ptr [r8 + rax]
	mov ecx, r10d
	shr ecx, 1
	shl ecx, 2
	shr eax, cl
	and eax, 15
	mov edx, r9d
	shl edx, 5
	add edx, r11d
	movzx edx, byte ptr [r8 + rdx + 128]
	lea ecx, [r10 * 2]
	shr edx, cl
	and edx, 3
	shl edx, 4
	or eax, edx
	sub eax, 32
	cvtsi2ss xmm0, eax
	lea eax, [r10 * 2]
	lea eax, [rax + r9 * 8]
	shr r11d, 4
	add eax, r11d
	movsx edx, byte ptr [r8 + rax + 192]
	cvtsi2ss xmm3, edx
	mulss xmm3, xmm2
	mulss xmm0, xmm3
	jmp \prefix\()decode_store
\prefix\()decode_q8:
	mov eax, ebx
	shr eax, 5
	imul rax, rax, 34
	lea r8, [r13 + rax]
	movzx edi, word ptr [r8]
	call \prefix\()half
	mov eax, ebx
	and eax, 31
	movsx eax, byte ptr [r8 + rax + 2]
	cvtsi2ss xmm2, eax
	mulss xmm0, xmm2
\prefix\()decode_store:
	movss [r12 + rbx * 4], xmm0
	inc ebx
	jmp \prefix\()decode_quant
\prefix\()decode_f32:
	cmp ebx, r14d
	jae \prefix\()decode_ok
	mov eax, [r13 + rbx * 4]
	mov [r12 + rbx * 4], eax
	inc ebx
	jmp \prefix\()decode_f32
\prefix\()decode_f16:
	cmp ebx, r14d
	jae \prefix\()decode_ok
	movzx edi, word ptr [r13 + rbx * 2]
	call \prefix\()half
	movss [r12 + rbx * 4], xmm0
	inc ebx
	jmp \prefix\()decode_f16
\prefix\()decode_bf16:
	cmp ebx, r14d
	jae \prefix\()decode_ok
	movzx eax, word ptr [r13 + rbx * 2]
	shl eax, 16
	mov [r12 + rbx * 4], eax
	inc ebx
	jmp \prefix\()decode_bf16
\prefix\()decode_bad:
	mov rax, -22
	jmp \prefix\()decode_return
\prefix\()decode_ok:
	xor eax, eax
\prefix\()decode_return:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
.endm
