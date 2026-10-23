	.intel_syntax noprefix
	.text
# qwen35_conv(inout, history, taps, channels, kernel) -> status.
# History is [channel][kernel-1], oldest first. The final tap reads this token.
# Every column uses the retained ascending tap sum, then advances its history.
	.globl qwen35_conv
	.type qwen35_conv,@function
qwen35_conv:
	push rbx
	push r12
	push r13
	test r8d, r8d
	jz .Lconv_bad
	mov r12d, ecx
	mov r13d, r8d
	xor ebx, ebx
.Lconv_channel:
	cmp ebx, r12d
	jae .Lconv_done
	movss xmm4, [rdi + rbx*4]
	pxor xmm0, xmm0
	xor r9d, r9d
.Lconv_tap:
	mov eax, ebx
	imul rax, r13
	add rax, r9
	movss xmm1, [rdx + rax*4]
	lea eax, [r13 - 1]
	cmp r9d, eax
	je .Lconv_current
	mov eax, ebx
	lea r10d, [r13 - 1]
	imul rax, r10
	add rax, r9
	movss xmm2, [rsi + rax*4]
	jmp .Lconv_product
.Lconv_current:
	movaps xmm2, xmm4
.Lconv_product:
	mulss xmm1, xmm2
	addss xmm0, xmm1
	inc r9d
	cmp r9d, r13d
	jb .Lconv_tap
	movss [rdi + rbx*4], xmm0
	xor r9d, r9d
.Lconv_shift:
	lea eax, [r13 - 1]
	cmp r9d, eax
	jae .Lconv_next
	mov eax, ebx
	lea r10d, [r13 - 1]
	imul rax, r10
	add rax, r9
	lea r10d, [r9 + 1]
	lea r11d, [r13 - 1]
	cmp r10d, r11d
	je .Lconv_append
	movss xmm1, [rsi + rax*4 + 4]
	jmp .Lconv_store
.Lconv_append:
	movaps xmm1, xmm4
.Lconv_store:
	movss [rsi + rax*4], xmm1
	inc r9d
	jmp .Lconv_shift
.Lconv_next:
	inc ebx
	jmp .Lconv_channel
.Lconv_bad:
	mov eax, -22
	jmp .Lconv_return
.Lconv_done:
	xor eax, eax
.Lconv_return:
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen35_conv,.-qwen35_conv
	.section .note.GNU-stack,"",@progbits
