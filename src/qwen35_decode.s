	.intel_syntax noprefix
	.section .rodata
	.balign 4
.Lhalf: .float 0.5
.Lquarter: .float 0.25
.Ldelta: .float 0.125
.Lminus_delta: .float -0.125
.Liq2_levels: .long 8,25,43,0
.Liq3_levels: .long 4,12,20,28,36,44,52,62
.Liq4_levels: .byte -127,-104,-83,-65,-49,-35,-22,-10,1,13,25,38,53,69,89,113
	.balign 2
	.include "src/qwen35_codebooks.inc"
	.text
# qwen35_row_decode(output, packed, columns, ggml_type) -> status.
# Existing native decoders own their supported layouts. The additional layouts
# follow the retained recipe-exch-raw-src quantized dequantization expressions.
	.globl qwen35_row_decode
	.type qwen35_row_decode,@function
qwen35_row_decode:
	cmp ecx, 0
	je weight_row_decode
	cmp ecx, 1
	je weight_row_decode
	cmp ecx, 8
	je weight_row_decode
	cmp ecx, 12
	je weight_row_decode
	cmp ecx, 14
	je weight_row_decode
	cmp ecx, 30
	je weight_row_decode
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov r12, rdi
	mov r13, rsi
	mov r14d, edx
	mov r15d, ecx
	test edx, 255
	jnz .Ldecode_bad
	mov edx, 84
	cmp ecx, 10
	je .Ldecode_stride
	mov edx, 110
	cmp ecx, 11
	je .Ldecode_stride
	cmp ecx, 21
	je .Ldecode_stride
	mov edx, 66
	cmp ecx, 16
	je .Ldecode_stride
	mov edx, 74
	cmp ecx, 17
	je .Ldecode_stride
	mov edx, 98
	cmp ecx, 18
	je .Ldecode_stride
	mov edx, 50
	cmp ecx, 19
	je .Ldecode_stride
	mov edx, 82
	cmp ecx, 22
	je .Ldecode_stride
	mov edx, 136
	cmp ecx, 23
	je .Ldecode_stride
	mov edx, 56
	cmp ecx, 29
	jne .Ldecode_unsupported
.Ldecode_stride:
	xor ebx, ebx
	sub rsp, 16
	mov [rsp], edx
.Ldecode_loop:
	cmp ebx, r14d
	jae .Ldecode_ok
	mov eax, ebx
	shr eax, 8
	imul eax, [rsp]
	lea rdi, [r13 + rax]
	mov esi, ebx
	and esi, 255
	mov edx, r15d
	call .Lvalue
	movss [r12 + rbx*4], xmm0
	inc ebx
	jmp .Ldecode_loop
.Ldecode_ok:
	add rsp, 16
	xor eax, eax
	jmp .Ldecode_return
.Ldecode_bad:
	mov rax, -22
	jmp .Ldecode_return
.Ldecode_unsupported:
	mov rax, -95
.Ldecode_return:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen35_row_decode,.-qwen35_row_decode
# One complete quantization block and a local column, with no allocation.
.Lvalue:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov rbx, rdi
	mov r12d, esi
	mov r13d, edx
	cmp edx, 29
	je .Liq1m_half
	cmp edx, 10
	je .Lq2_half
	cmp edx, 11
	je .Lq3_half
	movzx edi, word ptr [rbx]
	jmp .Lhalf_convert
.Lq2_half:
	movzx edi, word ptr [rbx + 80]
	jmp .Lhalf_convert
.Lq3_half:
	movzx edi, word ptr [rbx + 108]
	jmp .Lhalf_convert
.Liq1m_half:
	mov rax, [rbx + 48]
	mov rdi, rax
	shr rdi, 12
	and edi, 15
	mov rdx, rax
	shr rdx, 24
	and edx, 240
	or edi, edx
	mov rdx, rax
	shr rdx, 36
	and edx, 3840
	or edi, edx
	shr rax, 48
	and eax, 61440
	or edi, eax
.Lhalf_convert:
	call weight_half
	movaps xmm2, xmm0
	cmp r13d, 10
	je .Lq2
	cmp r13d, 11
	je .Lq3
	cmp r13d, 19
	je .Liq1s
	cmp r13d, 29
	je .Liq1m
	cmp r13d, 23
	je .Liq4xs
	# General IQ2/IQ3 grids share the archived scale/exponent/level sequence.
	mov eax, r12d
	shr eax, 3
	mov r14d, r12d
	and r14d, 7
	cmp r13d, 17
	je .Liq2xs
	cmp r13d, 22
	je .Liq2s
	cmp r13d, 21
	je .Liq3s
	cmp r13d, 18
	je .Liq3xxs
	# IQ2_XXS: four grids and one sign/scale word for every 32 values.
	mov eax, r12d
	shr eax, 5
	lea eax, [rax*8 + 2]
	mov ecx, r12d
	shr ecx, 3
	and ecx, 3
	mov edx, [rbx + rax + 4]
	add eax, ecx
	movzx r15d, byte ptr [rbx + rax]
	mov eax, edx
	mov edx, eax
	shr eax, 28
	movd xmm3, eax
	cvtdq2ps xmm3, xmm3
	addss xmm3, [rip + .Lhalf]
	mulss xmm2, xmm3
	mulss xmm2, [rip + .Lquarter]
	imul ecx, ecx, 7
	shr edx, cl
	and edx, 127
	mov ecx, edx
	call .Lparity
	lea rax, [rip + q35_iq2xxs]
	jmp .Liq2_level
.Liq2xs:
	movzx eax, word ptr [rbx + rax*2 + 2]
	mov r15d, eax
	and r15d, 511
	shr eax, 9
	mov ecx, eax
	call .Lparity
	mov eax, r12d
	shr eax, 5
	movzx eax, byte ptr [rbx + rax + 66]
	jmp .Liq2_factor
.Liq2s:
	movzx r15d, byte ptr [rbx + rax + 2]
	mov edx, eax
	shr edx, 2
	movzx edx, byte ptr [rbx + rdx + 66]
	mov ecx, eax
	and ecx, 3
	shl ecx, 1
	shr edx, cl
	and edx, 3
	shl edx, 8
	or r15d, edx
	movzx edx, byte ptr [rbx + rax + 34]
	mov eax, r12d
	shr eax, 5
	movzx eax, byte ptr [rbx + rax + 74]
.Liq2_factor:
	mov ecx, r12d
	shr ecx, 4
	and ecx, 1
	shl ecx, 2
	shr eax, cl
	and eax, 15
	cvtsi2ss xmm3, eax
	addss xmm3, [rip + .Lhalf]
	mulss xmm2, xmm3
	mulss xmm2, [rip + .Lquarter]
	lea rax, [rip + q35_iq2xs]
	cmp r13d, 17
	je .Liq2_level
	lea rax, [rip + q35_iq2s]
.Liq2_level:
	movzx eax, word ptr [rax + r15*2]
	lea ecx, [r14*2]
	shr eax, cl
	and eax, 3
	lea rcx, [rip + .Liq2_levels]
	mov eax, [rcx + rax*4]
	jmp .Liq_magnitude
.Liq3xxs:
	mov eax, r12d
	shr eax, 2
	movzx r15d, byte ptr [rbx + rax + 2]
	mov eax, r12d
	shr eax, 5
	mov eax, [rbx + rax*4 + 66]
	mov edx, eax
	shr eax, 28
	cvtsi2ss xmm3, eax
	addss xmm3, [rip + .Lhalf]
	mulss xmm2, xmm3
	mulss xmm2, [rip + .Lhalf]
	mov ecx, r12d
	shr ecx, 3
	and ecx, 3
	imul ecx, ecx, 7
	shr edx, cl
	and edx, 127
	mov ecx, edx
	call .Lparity
	lea rax, [rip + q35_iq3xxs]
	jmp .Liq3_level
.Liq3s:
	mov eax, r12d
	shr eax, 2
	movzx r15d, byte ptr [rbx + rax + 2]
	mov edx, eax
	shr edx, 3
	movzx edx, byte ptr [rbx + rdx + 66]
	mov ecx, eax
	and ecx, 7
	shr edx, cl
	and edx, 1
	shl edx, 8
	or r15d, edx
	mov eax, r12d
	shr eax, 3
	movzx edx, byte ptr [rbx + rax + 74]
	mov eax, r12d
	shr eax, 6
	movzx eax, byte ptr [rbx + rax + 106]
	mov ecx, r12d
	shr ecx, 5
	and ecx, 1
	shl ecx, 2
	shr eax, cl
	and eax, 15
	lea eax, [rax*2 + 1]
	cvtsi2ss xmm3, eax
	mulss xmm2, xmm3
	lea rax, [rip + q35_iq3s]
.Liq3_level:
	movzx eax, word ptr [rax + r15*2]
	mov ecx, r14d
	and ecx, 3
	imul ecx, ecx, 3
	shr eax, cl
	and eax, 7
	cmp r13d, 21
	je .Liq3s_level
	lea rcx, [rip + .Liq3_levels]
	mov eax, [rcx + rax*4]
	jmp .Liq_magnitude
.Liq3s_level:
	lea eax, [rax*2 + 1]
.Liq_magnitude:
	cvtsi2ss xmm0, eax
	mulss xmm0, xmm2
	mov ecx, r14d
	shr edx, cl
	test edx, 1
	jz .Lvalue_done
	movd eax, xmm0
	xor eax, 0x80000000
	movd xmm0, eax
	jmp .Lvalue_done
.Liq1s:
	mov eax, r12d
	shr eax, 5
	movzx edx, word ptr [rbx + rax*2 + 34]
	mov ecx, r12d
	shr ecx, 3
	and ecx, 3
	lea r8d, [rcx + rcx*2]
	mov eax, edx
	mov ecx, r8d
	shr eax, cl
	and eax, 7
	shl eax, 8
	mov ecx, r12d
	shr ecx, 3
	movzx ecx, byte ptr [rbx + rcx + 2]
	or eax, ecx
	mov r15d, eax
	mov r14d, edx
	shr r14d, 15
	shr edx, 12
	and edx, 7
	jmp .Liq1_factor
.Liq1m:
	mov eax, r12d
	shr eax, 4
	movzx r14d, byte ptr [rbx + rax + 32]
	mov ecx, r12d
	shr ecx, 3
	and ecx, 1
	shl ecx, 2
	shr r14d, cl
	mov edx, r14d
	and edx, 7
	shl edx, 8
	mov ecx, r12d
	shr ecx, 3
	movzx r15d, byte ptr [rbx + rcx]
	or r15d, edx
	shr r14d, 3
	and r14d, 1
	mov eax, r12d
	shr eax, 6
	movzx edx, word ptr [rbx + rax*2 + 48]
	mov ecx, r12d
	shr ecx, 4
	and ecx, 3
	imul ecx, ecx, 3
	shr edx, cl
	and edx, 7
.Liq1_factor:
	lea eax, [rdx*2 + 1]
	cvtsi2ss xmm3, eax
	mulss xmm2, xmm3
	lea rax, [rip + q35_iq1]
	movzx eax, word ptr [rax + r15*2]
	mov ecx, r12d
	and ecx, 7
	shl ecx, 1
	shr eax, cl
	and eax, 3
	sub eax, 1
	cvtsi2ss xmm0, eax
	test r14d, r14d
	jnz .Liq1_negative
	addss xmm0, [rip + .Ldelta]
	jmp .Liq1_scaled
.Liq1_negative:
	addss xmm0, [rip + .Lminus_delta]
.Liq1_scaled:
	mulss xmm0, xmm2
	jmp .Lvalue_done
.Liq4xs:
	mov eax, r12d
	shr eax, 5
	movzx edx, word ptr [rbx + 2]
	lea ecx, [rax*2]
	shr edx, cl
	and edx, 3
	shl edx, 4
	mov ecx, eax
	shr ecx, 1
	movzx ecx, byte ptr [rbx + rcx + 4]
	and eax, 1
	shl eax, 2
	xchg eax, ecx
	shr eax, cl
	and eax, 15
	or eax, edx
	sub eax, 32
	cvtsi2ss xmm3, eax
	mulss xmm2, xmm3
	mov eax, r12d
	shr eax, 5
	shl eax, 4
	mov edx, r12d
	and edx, 15
	add eax, edx
	movzx eax, byte ptr [rbx + rax + 8]
	mov ecx, r12d
	and ecx, 16
	shr ecx, 2
	shr eax, cl
	and eax, 15
	lea rdx, [rip + .Liq4_levels]
	movsx eax, byte ptr [rdx + rax]
	cvtsi2ss xmm0, eax
	mulss xmm0, xmm2
	jmp .Lvalue_done
.Lq2:
	mov eax, r12d
	shr eax, 7
	shl eax, 5
	mov edx, r12d
	and edx, 31
	add eax, edx
	movzx eax, byte ptr [rbx + rax + 16]
	mov ecx, r12d
	shr ecx, 5
	and ecx, 3
	shl ecx, 1
	shr eax, cl
	and eax, 3
	cvtsi2ss xmm0, eax
	mov eax, r12d
	shr eax, 4
	movzx edx, byte ptr [rbx + rax]
	mov eax, edx
	and eax, 15
	cvtsi2ss xmm3, eax
	mulss xmm2, xmm3
	mulss xmm0, xmm2
	movaps xmm4, xmm0
	mov r14d, edx
	shr r14d, 4
	movzx edi, word ptr [rbx + 82]
	call weight_half
	cvtsi2ss xmm3, r14d
	mulss xmm0, xmm3
	subss xmm4, xmm0
	movaps xmm0, xmm4
	jmp .Lvalue_done
.Lq3:
	mov eax, r12d
	shr eax, 7
	shl eax, 5
	mov edx, r12d
	and edx, 31
	add eax, edx
	movzx r14d, byte ptr [rbx + rax + 32]
	mov ecx, r12d
	shr ecx, 5
	and ecx, 3
	shl ecx, 1
	shr r14d, cl
	and r14d, 3
	mov edx, r12d
	and edx, 31
	movzx eax, byte ptr [rbx + rdx]
	mov ecx, r12d
	shr ecx, 5
	shr eax, cl
	and eax, 1
	dec eax
	and eax, 4
	sub r14d, eax
	mov eax, r12d
	shr eax, 4
	mov ecx, eax
	and ecx, 7
	movzx edx, byte ptr [rbx + rcx + 96]
	mov ecx, eax
	shr ecx, 3
	shl ecx, 2
	shr edx, cl
	and edx, 15
	mov ecx, eax
	and ecx, 3
	movzx ecx, byte ptr [rbx + rcx + 104]
	xchg eax, ecx
	shr ecx, 2
	shl ecx, 1
	shr eax, cl
	and eax, 3
	shl eax, 4
	or eax, edx
	sub eax, 32
	cvtsi2ss xmm3, eax
	mulss xmm2, xmm3
	cvtsi2ss xmm0, r14d
	mulss xmm0, xmm2
.Lvalue_done:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
.Lparity:
	xor edx, edx
	test cl, cl
	setnp dl
	shl edx, 7
	or edx, ecx
	ret
	.section .note.GNU-stack,"",@progbits
