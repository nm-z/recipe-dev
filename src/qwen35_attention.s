	.intel_syntax noprefix
	.include "src/qwen35_layout.inc"
	.section .rodata
.Lone: .float 1.0
.Lminimum: .long 0xff7fffff
	.text
# qwen35_attention(config, query, key_cache_f16, value_cache_f16, output,
# positions, score_scratch) -> status. Caches are [position][kv_head][column].
# A completed position stores FP16 once; every score/value uses that boundary.
# The archived stored profile uses 16 score accumulators and a 256-thread
# denominator reduction. Value columns use four sums per lane, then the fixed
# 32-lane butterfly. These are arithmetic boundaries, not host thread counts.
	.globl qwen35_attention
	.type qwen35_attention,@function
qwen35_attention:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 1176
	mov r12, rdi
	mov r13, rsi
	mov r14, rdx
	mov r15, rcx
	mov [rsp], r8
	mov [rsp + 8], r9d
	mov rax, [rsp + 1232]
	mov [rsp + 16], rax
	test r9d, r9d
	jz .Lat_bad
	cmp r9d, [r12 + C35_CONTEXT]
	ja .Lat_bad
	mov eax, [r12 + C35_HEADS]
	xor edx, edx
	div dword ptr [r12 + C35_KV_HEADS]
	mov [rsp + 24], eax
	mov eax, [r12 + C35_KV_HEADS]
	imul eax, [r12 + C35_HEAD_DIM]
	mov [rsp + 28], eax
	mov eax, [r12 + C35_HEAD_DIM]
	cvtsi2ss xmm0, eax
	sqrtss xmm0, xmm0
	movss [rsp + 32], xmm0
	xor ebx, ebx
.Lat_head:
	mov eax, ebx
	xor edx, edx
	div dword ptr [rsp + 24]
	imul eax, [r12 + C35_HEAD_DIM]
	mov [rsp + 36], eax
	mov eax, ebx
	imul eax, [r12 + C35_HEAD_DIM]
	lea rax, [r13 + rax*4]
	mov [rsp + 40], rax
	movss xmm4, [rip + .Lminimum]
	xor ebp, ebp
.Lat_position:
	mov eax, ebp
	imul eax, [rsp + 28]
	add eax, [rsp + 36]
	lea rax, [r14 + rax*2]
	mov [rsp + 48], rax
	lea rdi, [rsp + 80]
	xor eax, eax
	mov ecx, 16
	rep stosd
	mov dword ptr [rsp + 56], 0
.Lat_dot:
	mov eax, [rsp + 56]
	mov rdx, [rsp + 48]
	movzx edi, word ptr [rdx + rax*2]
	call weight_half
	mov eax, [rsp + 56]
	mov rdx, [rsp + 40]
	movss xmm1, [rdx + rax*4]
	and eax, 15
	movss xmm5, [rsp + rax*4 + 80]
	vfmadd231ss xmm5, xmm0, xmm1
	movss [rsp + rax*4 + 80], xmm5
	inc dword ptr [rsp + 56]
	mov eax, [rsp + 56]
	cmp eax, [r12 + C35_HEAD_DIM]
	jb .Lat_dot
	lea rdi, [rsp + 80]
	call .Lat_reduce16
	movaps xmm5, xmm0
	divss xmm5, [rsp + 32]
	ucomiss xmm5, xmm5
	jp .Lat_bad
	mov rax, [rsp + 16]
	movss [rax + rbp*4], xmm5
	maxss xmm4, xmm5
	inc ebp
	cmp ebp, [rsp + 8]
	jb .Lat_position
	movss [rsp + 60], xmm4
	mov dword ptr [rsp + 64], 0
	lea rdi, [rsp + 144]
	xor eax, eax
	mov ecx, 256
	rep stosd
	xor ebp, ebp
.Lat_exp:
	mov rax, [rsp + 16]
	movss xmm0, [rax + rbp*4]
	subss xmm0, [rsp + 60]
	call expf@PLT
	mov rax, [rsp + 16]
	movss [rax + rbp*4], xmm0
	mov eax, ebp
	and eax, 255
	addss xmm0, [rsp + rax*4 + 144]
	movss [rsp + rax*4 + 144], xmm0
	inc ebp
	cmp ebp, [rsp + 8]
	jb .Lat_exp
	xor ebp, ebp
.Lat_denominator:
	mov eax, ebp
	shl eax, 7
	lea rdi, [rsp + rax + 144]
	call .Lat_reduce32
	addss xmm0, [rsp + 64]
	movss [rsp + 64], xmm0
	inc ebp
	cmp ebp, 8
	jb .Lat_denominator
	xor ebp, ebp
.Lat_probability:
	mov rax, [rsp + 16]
	movss xmm0, [rax + rbp*4]
	divss xmm0, [rsp + 64]
	movss [rax + rbp*4], xmm0
	inc ebp
	cmp ebp, [rsp + 8]
	jb .Lat_probability
	xor ebp, ebp
.Lat_column:
	lea rdi, [rsp + 144]
	xor eax, eax
	mov ecx, 128
	rep stosd
	mov dword ptr [rsp + 72], 0
.Lat_value:
	mov eax, [rsp + 72]
	imul eax, [rsp + 28]
	add eax, [rsp + 36]
	add eax, ebp
	movzx edi, word ptr [r15 + rax*2]
	call weight_half
	mov eax, [rsp + 72]
	mov rdx, [rsp + 16]
	movss xmm1, [rdx + rax*4]
	and eax, 127
	movss xmm4, [rsp + rax*4 + 144]
	vfmadd231ss xmm4, xmm0, xmm1
	movss [rsp + rax*4 + 144], xmm4
	inc dword ptr [rsp + 72]
	mov eax, [rsp + 72]
	cmp eax, [rsp + 8]
	jb .Lat_value
	xor ecx, ecx
.Lat_four_sums:
	mov eax, ecx
	shl eax, 4
	movss xmm0, [rsp + rax + 144]
	addss xmm0, [rsp + rax + 148]
	movss xmm1, [rsp + rax + 152]
	addss xmm1, [rsp + rax + 156]
	addss xmm0, xmm1
	movss [rsp + rcx*4 + 144], xmm0
	inc ecx
	cmp ecx, 32
	jb .Lat_four_sums
	lea rdi, [rsp + 144]
	call .Lat_reduce32
	movaps xmm4, xmm0
	mov eax, ebx
	imul eax, [r12 + C35_HEAD_DIM]
	add eax, ebp
	mov rdx, [rsp]
	movss [rdx + rax*4], xmm4
	inc ebp
	cmp ebp, [r12 + C35_HEAD_DIM]
	jb .Lat_column
	inc ebx
	cmp ebx, [r12 + C35_HEADS]
	jb .Lat_head
	xor eax, eax
	jmp .Lat_done
.Lat_bad:
	mov eax, -22
.Lat_done:
	vzeroupper
	add rsp, 1176
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_attention,.-qwen35_attention
.Lat_reduce16:
	mov r8d, 1
1:
	xor r9d, r9d
2:
	mov r10d, r9d
	add r10d, r8d
	movss xmm0, [rdi + r9*4]
	addss xmm0, [rdi + r10*4]
	movss [rdi + r9*4], xmm0
	lea r9d, [r9 + r8*2]
	cmp r9d, 16
	jb 2b
	shl r8d, 1
	cmp r8d, 16
	jb 1b
	movss xmm0, [rdi]
	ret
.Lat_reduce32:
	mov r8d, 16
1:
	xor r9d, r9d
2:
	mov r10d, r9d
	add r10d, r8d
	movss xmm0, [rdi + r9*4]
	addss xmm0, [rdi + r10*4]
	movss [rdi + r9*4], xmm0
	inc r9d
	cmp r9d, r8d
	jb 2b
	shr r8d, 1
	jnz 1b
	movss xmm0, [rdi]
	ret
# qwen35_rope(values, heads, head_dim, rope_dim, cosine, sine) -> status.
# The caller builds the shared chained angle table once with native rope_table.
	.globl qwen35_rope
	.type qwen35_rope,@function
qwen35_rope:
	test esi, esi
	jz .Lrope_bad
	test ecx, ecx
	jz .Lrope_bad
	test ecx, 1
	jnz .Lrope_bad
	cmp ecx, edx
	ja .Lrope_bad
	shr ecx, 1
	xor r10d, r10d
.Lrope_head:
	xor r11d, r11d
.Lrope_pair:
	movss xmm0, [rdi + r11*4]
	lea rax, [r11 + rcx]
	movss xmm1, [rdi + rax*4]
	movss xmm2, [r8 + r11*4]
	movss xmm3, [r9 + r11*4]
	movaps xmm4, xmm1
	mulss xmm4, xmm3
	movd eax, xmm4
	xor eax, 0x80000000
	movd xmm4, eax
	vfmadd231ss xmm4, xmm0, xmm2
	mulss xmm1, xmm2
	vfmadd231ss xmm1, xmm0, xmm3
	movss [rdi + r11*4], xmm4
	lea rax, [r11 + rcx]
	movss [rdi + rax*4], xmm1
	inc r11d
	cmp r11d, ecx
	jb .Lrope_pair
	lea rdi, [rdi + rdx*4]
	inc r10d
	cmp r10d, esi
	jb .Lrope_head
	vzeroupper
	xor eax, eax
	ret
.Lrope_bad:
	mov eax, -22
	ret
	.size qwen35_rope,.-qwen35_rope
	.section .note.GNU-stack,"",@progbits
