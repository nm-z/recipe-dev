	.intel_syntax noprefix
	.include "src/qwen35_layout.inc"
	.text
# qwen35_delta(config, qkv, state, output, gates, first_head, heads, scale).
# Q/K are already L2-normalized. Gates hold decay[all heads], write[all heads].
# State and output contain only the named contiguous value-head interval.
# All heads use tiled key ownership, h % key_heads, as delta_live_body specifies.
# Each value column walks key indices in ascending order. Decay follows the
# complete readout sum; scale follows the complete output sum. No FMA is used.
	.globl qwen35_delta
	.type qwen35_delta,@function
qwen35_delta:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 104
	mov r12, rdi
	mov r13, rsi
	mov r14, rdx
	mov r15, rcx
	mov [rsp], r8
	mov [rsp + 8], r9d
	mov eax, [rsp + 160]
	mov [rsp + 12], eax
	movss [rsp + 16], xmm0
	test eax, eax
	jz .Ldelta_bad
	mov ecx, [r12 + C35_STATE]
	test ecx, ecx
	jz .Ldelta_bad
	mov [rsp + 20], ecx
	cmp dword ptr [r12 + C35_KEY_HEADS], 0
	je .Ldelta_bad
	mov edx, r9d
	add edx, eax
	jc .Ldelta_bad
	cmp edx, [r12 + C35_VALUE_HEADS]
	ja .Ldelta_bad
	xor ebx, ebx
.Ldelta_head:
	mov eax, ebx
	add eax, [rsp + 8]
	mov [rsp + 24], eax
	xor edx, edx
	div dword ptr [r12 + C35_KEY_HEADS]
	mov eax, edx
	imul rax, rcx
	lea rdx, [r13 + rax*4]
	mov [rsp + 32], rdx
	mov eax, [r12 + C35_KEY_HEADS]
	imul rax, rcx
	lea rdx, [rdx + rax*4]
	mov [rsp + 40], rdx
	shl rax, 1
	mov edx, [rsp + 24]
	imul rdx, rcx
	add rax, rdx
	lea rax, [r13 + rax*4]
	mov [rsp + 48], rax
	mov rax, [rsp]
	mov edx, [rsp + 24]
	movss xmm4, [rax + rdx*4]
	add edx, [r12 + C35_VALUE_HEADS]
	movss xmm5, [rax + rdx*4]
	xor ebp, ebp
.Ldelta_column:
	pxor xmm0, xmm0
	xor r9d, r9d
.Ldelta_read:
	mov eax, ebx
	imul rax, rcx
	add rax, r9
	imul rax, rcx
	add rax, rbp
	movss xmm1, [r14 + rax*4]
	mov rdx, [rsp + 40]
	mulss xmm1, [rdx + r9*4]
	addss xmm0, xmm1
	inc r9d
	cmp r9d, ecx
	jb .Ldelta_read
	mulss xmm0, xmm4
	mov rdx, [rsp + 48]
	movss xmm2, [rdx + rbp*4]
	subss xmm2, xmm0
	mulss xmm2, xmm5
	pxor xmm0, xmm0
	xor r9d, r9d
.Ldelta_update:
	mov eax, ebx
	imul rax, rcx
	add rax, r9
	imul rax, rcx
	add rax, rbp
	movss xmm1, [r14 + rax*4]
	mulss xmm1, xmm4
	mov rdx, [rsp + 40]
	movss xmm3, [rdx + r9*4]
	mulss xmm3, xmm2
	addss xmm1, xmm3
	movss [r14 + rax*4], xmm1
	mov rdx, [rsp + 32]
	mulss xmm1, [rdx + r9*4]
	addss xmm0, xmm1
	inc r9d
	cmp r9d, ecx
	jb .Ldelta_update
	mulss xmm0, [rsp + 16]
	mov eax, ebx
	imul rax, rcx
	add rax, rbp
	movss [r15 + rax*4], xmm0
	inc ebp
	cmp ebp, ecx
	jb .Ldelta_column
	inc ebx
	cmp ebx, [rsp + 12]
	jb .Ldelta_head
	xor eax, eax
	jmp .Ldelta_done
.Ldelta_bad:
	mov eax, -22
.Ldelta_done:
	add rsp, 104
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_delta,.-qwen35_delta
	.section .note.GNU-stack,"",@progbits
