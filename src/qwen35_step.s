	.intel_syntax noprefix
	.include "src/qwen35_run.inc"
	.macro PROJECT slot, input, output
	mov rdi, [r12 + R35_PLACE]
	lea rsi, [r13 + \slot*QT_SIZE]
	mov rdx, [r12 + \input]
	mov rcx, [r12 + \output]
	call qwen35_project
	test eax, eax
	jnz .Lstep_poison
	.endm
	.macro RESIDUAL
	mov rdi, [r12 + R35_HIDDEN]
	mov rsi, [r12 + R35_PROJECT]
	mov ecx, [r14 + C35_WIDTH]
	xor eax, eax
1:
	movss xmm0, [rdi + rax*4]
	addss xmm0, [rsi + rax*4]
	movss [rdi + rax*4], xmm0
	inc eax
	cmp eax, ecx
	jb 1b
	.endm
	.text
	.globl qwen35_step
	.type qwen35_step,@function
qwen35_step:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 136
	mov r12, rdi
	mov [rsp + 108], edx
	mov eax, [r12 + R35_ERROR]
	test eax, eax
	jnz .Lstep_done
	mov rax, [r12 + R35_MODEL]
	lea r14, [rax + Q35_CONFIG]
	cmp esi, [r14 + C35_VOCAB]
	jae .Lstep_bad
	mov edx, [r12 + R35_POSITION]
	cmp edx, [rax + Q35_CAPACITY]
	jae .Lstep_full
	mov [rsp + 104], edx
	lea rdi, [rax + Q35_EMBED]
	mov edx, 1
	lea rcx, [rsp]
	call qwen35_rows
	test eax, eax
	jnz .Lstep_poison
	mov rdi, [r12 + R35_HIDDEN]
	mov rsi, [rsp + QT_CPU]
	mov edx, [r14 + C35_WIDTH]
	mov ecx, [rsp + QT_TYPE]
	call qwen35_row_decode
	test eax, eax
	jnz .Lstep_poison
	mov rdi, [r12 + R35_COS]
	mov rsi, [r12 + R35_SIN]
	mov edx, [r14 + C35_ROPE]
	mov ecx, [rsp + 104]
	cvtss2sd xmm0, [r14 + C35_BASE]
	call rope_table
	xor ebp, ebp
.Lstep_layer:
	mov rax, [r12 + R35_MODEL]
	mov r13, [rax + Q35_BLOCKS]
	imul rax, rbp, B35_SIZE
	add r13, rax
	mov r15, [r12 + R35_LAYERS]
	imul rax, rbp, S35_SIZE
	add r15, rax
	mov rdi, [r12 + R35_NORM]
	mov rsi, [r12 + R35_HIDDEN]
	mov rdx, [r13 + B35_ATTN_NORM*QT_SIZE + QT_CPU]
	mov ecx, [r14 + C35_WIDTH]
	xor r8d, r8d
	movss xmm0, [r14 + C35_EPS]
	call qwen35_norm
	test eax, eax
	jnz .Lstep_poison
	mov eax, ebp
	inc eax
	xor edx, edx
	div dword ptr [r14 + C35_INTERVAL]
	test edx, edx
	jz .Lstep_attention
	PROJECT B35_QKV,R35_NORM,R35_QKV
	PROJECT B35_ALPHA,R35_NORM,R35_ALPHA
	PROJECT B35_BETA,R35_NORM,R35_BETA
	mov rdi, [r12 + R35_QKV]
	mov rsi, [r15 + S35_CONV]
	mov rdx, [r13 + B35_CONV*QT_SIZE + QT_CPU]
	mov ecx, [r14 + C35_KEY_HEADS]
	imul ecx, [r14 + C35_STATE]
	shl ecx, 1
	add ecx, [r14 + C35_INNER]
	mov r8d, [r14 + C35_CONV]
	call qwen35_conv
	test eax, eax
	jnz .Lstep_poison
	mov rdi, [r12 + R35_QKV]
	mov rsi, rdi
	mov edx, [r14 + C35_KEY_HEADS]
	imul edx, [r14 + C35_STATE]
	shl edx, 1
	add edx, [r14 + C35_INNER]
	call qwen35_silu
	test eax, eax
	jnz .Lstep_poison
	xor ebx, ebx
.Lstep_qk_l2:
	mov eax, ebx
	imul eax, [r14 + C35_STATE]
	mov rdi, [r12 + R35_QKV]
	lea rdi, [rdi + rax*4]
	mov rsi, rdi
	xor edx, edx
	mov ecx, [r14 + C35_STATE]
	mov r8d, 1
	movss xmm0, [r14 + C35_EPS]
	call qwen35_norm
	test eax, eax
	jnz .Lstep_poison
	inc ebx
	mov eax, [r14 + C35_KEY_HEADS]
	shl eax, 1
	cmp ebx, eax
	jb .Lstep_qk_l2
	xor ebx, ebx
.Lstep_gates:
	mov rax, [r12 + R35_ALPHA]
	movss xmm0, [rax + rbx*4]
	mov rax, [r13 + B35_DT*QT_SIZE + QT_CPU]
	addss xmm0, [rax + rbx*4]
	call qwen35_softplus
	mov rax, [r15 + S35_DECAY]
	mulss xmm0, [rax + rbx*4]
	movd eax, xmm0
	xor eax, 0x80000000
	movd xmm0, eax
	call expf@PLT
	mov rax, [r12 + R35_GATES]
	movss [rax + rbx*4], xmm0
	mov rax, [r12 + R35_BETA]
	movss xmm0, [rax + rbx*4]
	call qwen35_sigmoid
	mov eax, ebx
	add eax, [r14 + C35_VALUE_HEADS]
	mov rdx, [r12 + R35_GATES]
	movss [rdx + rax*4], xmm0
	inc ebx
	cmp ebx, [r14 + C35_VALUE_HEADS]
	jb .Lstep_gates
	mov rdi, r14
	mov rsi, [r12 + R35_QKV]
	mov rdx, [r15 + S35_DELTA]
	mov rcx, [r12 + R35_GDN]
	mov r8, [r12 + R35_GATES]
	xor r9d, r9d
	mov eax, [r14 + C35_VALUE_HEADS]
	mov [rsp], rax
	movss xmm0, [r12 + R35_QSCALE]
	call qwen35_delta
	test eax, eax
	jnz .Lstep_poison
	xor ebx, ebx
.Lstep_gdn_norm:
	mov eax, ebx
	imul eax, [r14 + C35_STATE]
	mov rdi, [r12 + R35_GDN]
	lea rdi, [rdi + rax*4]
	mov rsi, rdi
	mov rdx, [r13 + B35_SSM_NORM*QT_SIZE + QT_CPU]
	mov ecx, [r14 + C35_STATE]
	xor r8d, r8d
	movss xmm0, [r14 + C35_EPS]
	call qwen35_norm
	test eax, eax
	jnz .Lstep_poison
	inc ebx
	cmp ebx, [r14 + C35_VALUE_HEADS]
	jb .Lstep_gdn_norm
	PROJECT B35_ATTN_GATE,R35_NORM,R35_GATE
	mov rdi, [r12 + R35_GATE]
	mov rsi, rdi
	mov edx, [r14 + C35_INNER]
	call qwen35_silu
	test eax, eax
	jnz .Lstep_poison
	mov rdi, [r12 + R35_GDN]
	mov rsi, [r12 + R35_GATE]
	mov ecx, [r14 + C35_INNER]
	call .Lmultiply
	PROJECT B35_SSM_OUT,R35_GDN,R35_PROJECT
	jmp .Lstep_ffn
.Lstep_attention:
	PROJECT B35_Q,R35_NORM,R35_Q
	PROJECT B35_K,R35_NORM,R35_K
	PROJECT B35_V,R35_NORM,R35_V
	xor ebx, ebx
.Lstep_query_split:
	mov eax, ebx
	imul eax, [r14 + C35_HEAD_DIM]
	mov rdi, [r12 + R35_GATE]
	lea rdi, [rdi + rax*4]
	mov rsi, [r12 + R35_Q]
	shl eax, 1
	add eax, [r14 + C35_HEAD_DIM]
	lea rsi, [rsi + rax*4]
	mov ecx, [r14 + C35_HEAD_DIM]
	rep movsd
	mov eax, ebx
	imul eax, [r14 + C35_HEAD_DIM]
	mov rdi, [r12 + R35_Q]
	lea rdi, [rdi + rax*4]
	mov rsi, [r12 + R35_Q]
	shl eax, 1
	lea rsi, [rsi + rax*4]
	mov ecx, [r14 + C35_HEAD_DIM]
	rep movsd
	inc ebx
	cmp ebx, [r14 + C35_HEADS]
	jb .Lstep_query_split
	xor ebx, ebx
.Lstep_query_norm:
	mov eax, ebx
	imul eax, [r14 + C35_HEAD_DIM]
	mov rdi, [r12 + R35_Q]
	lea rdi, [rdi + rax*4]
	mov rsi, rdi
	mov rdx, [r13 + B35_Q_NORM*QT_SIZE + QT_CPU]
	mov ecx, [r14 + C35_HEAD_DIM]
	xor r8d, r8d
	movss xmm0, [r14 + C35_EPS]
	call qwen35_norm
	test eax, eax
	jnz .Lstep_poison
	inc ebx
	cmp ebx, [r14 + C35_HEADS]
	jb .Lstep_query_norm
	xor ebx, ebx
.Lstep_key_norm:
	mov eax, ebx
	imul eax, [r14 + C35_HEAD_DIM]
	mov rdi, [r12 + R35_K]
	lea rdi, [rdi + rax*4]
	mov rsi, rdi
	mov rdx, [r13 + B35_K_NORM*QT_SIZE + QT_CPU]
	mov ecx, [r14 + C35_HEAD_DIM]
	xor r8d, r8d
	movss xmm0, [r14 + C35_EPS]
	call qwen35_norm
	test eax, eax
	jnz .Lstep_poison
	inc ebx
	cmp ebx, [r14 + C35_KV_HEADS]
	jb .Lstep_key_norm
	mov rdi, [r12 + R35_Q]
	mov esi, [r14 + C35_HEADS]
	mov edx, [r14 + C35_HEAD_DIM]
	mov ecx, [r14 + C35_ROPE]
	mov r8, [r12 + R35_COS]
	mov r9, [r12 + R35_SIN]
	call qwen35_rope
	test eax, eax
	jnz .Lstep_poison
	mov rdi, [r12 + R35_K]
	mov esi, [r14 + C35_KV_HEADS]
	mov edx, [r14 + C35_HEAD_DIM]
	mov ecx, [r14 + C35_ROPE]
	mov r8, [r12 + R35_COS]
	mov r9, [r12 + R35_SIN]
	call qwen35_rope
	test eax, eax
	jnz .Lstep_poison
	mov eax, [rsp + 104]
	mov edx, [r14 + C35_KV_HEADS]
	imul edx, [r14 + C35_HEAD_DIM]
	imul rax, rdx
	lea rdi, [rax*2]
	add rdi, [r15 + S35_KCACHE]
	mov rsi, [r12 + R35_K]
	call qwen35_store_f16
	mov eax, [rsp + 104]
	mov edx, [r14 + C35_KV_HEADS]
	imul edx, [r14 + C35_HEAD_DIM]
	imul rax, rdx
	lea rdi, [rax*2]
	add rdi, [r15 + S35_VCACHE]
	mov rsi, [r12 + R35_V]
	call qwen35_store_f16
	mov rdi, r14
	mov rsi, [r12 + R35_Q]
	mov rdx, [r15 + S35_KCACHE]
	mov rcx, [r15 + S35_VCACHE]
	mov r8, [r12 + R35_GDN]
	mov r9d, [rsp + 104]
	inc r9d
	mov rax, [r12 + R35_SCORES]
	mov [rsp], rax
	call qwen35_attention
	test eax, eax
	jnz .Lstep_poison
	xor ebx, ebx
.Lstep_attention_gate:
	mov rax, [r12 + R35_GATE]
	movss xmm0, [rax + rbx*4]
	call qwen35_sigmoid
	mov rax, [r12 + R35_GDN]
	mulss xmm0, [rax + rbx*4]
	movss [rax + rbx*4], xmm0
	inc ebx
	mov eax, [r14 + C35_HEADS]
	imul eax, [r14 + C35_HEAD_DIM]
	cmp ebx, eax
	jb .Lstep_attention_gate
	PROJECT B35_ATTN_OUT,R35_GDN,R35_PROJECT
.Lstep_ffn:
	RESIDUAL
	mov rdi, [r12 + R35_NORM]
	mov rsi, [r12 + R35_HIDDEN]
	mov rdx, [r13 + B35_FFN_NORM*QT_SIZE + QT_CPU]
	mov ecx, [r14 + C35_WIDTH]
	xor r8d, r8d
	movss xmm0, [r14 + C35_EPS]
	call qwen35_norm
	test eax, eax
	jnz .Lstep_poison
	PROJECT B35_GATE,R35_NORM,R35_GATE
	PROJECT B35_UP,R35_NORM,R35_UP
	mov rdi, [r12 + R35_GATE]
	mov rsi, rdi
	mov edx, [r14 + C35_FF]
	call qwen35_silu
	test eax, eax
	jnz .Lstep_poison
	mov rdi, [r12 + R35_GATE]
	mov rsi, [r12 + R35_UP]
	mov ecx, [r14 + C35_FF]
	call .Lmultiply
	PROJECT B35_DOWN,R35_GATE,R35_PROJECT
	RESIDUAL
	inc ebp
	cmp ebp, [r14 + C35_LAYERS]
	jb .Lstep_layer
	cmp dword ptr [rsp + 108], 0
	je .Lstep_commit
	mov rdi, [r12 + R35_NORM]
	mov rsi, [r12 + R35_HIDDEN]
	mov rax, [r12 + R35_MODEL]
	mov rdx, [rax + Q35_NORM + QT_CPU]
	mov ecx, [r14 + C35_WIDTH]
	xor r8d, r8d
	movss xmm0, [r14 + C35_EPS]
	call qwen35_norm
	test eax, eax
	jnz .Lstep_poison
	mov rdi, [r12 + R35_PLACE]
	mov rsi, [r12 + R35_MODEL]
	add rsi, Q35_OUTPUT
	mov rdx, [r12 + R35_NORM]
	mov rcx, [r12 + R35_LOGITS]
	call qwen35_project
	test eax, eax
	jnz .Lstep_poison
	mov rdi, [r12 + R35_LOGITS]
	mov esi, [r14 + C35_VOCAB]
	call .Largmax
	test eax, eax
	js .Lstep_poison
	mov [r12 + R35_NEXT], eax
.Lstep_commit:
	inc dword ptr [r12 + R35_POSITION]
	xor eax, eax
	jmp .Lstep_done
.Lstep_full:
	mov eax, -28
	jmp .Lstep_done
.Lstep_bad:
	mov eax, -22
	jmp .Lstep_done
.Lstep_poison:
	mov [r12 + R35_ERROR], eax
.Lstep_done:
	add rsp, 136
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_step,.-qwen35_step
.Lmultiply:
	xor eax, eax
1:
	movss xmm0, [rdi + rax*4]
	mulss xmm0, [rsi + rax*4]
	movss [rdi + rax*4], xmm0
	inc eax
	cmp eax, ecx
	jb 1b
	ret
.Largmax:
	xor eax, eax
	xor ecx, ecx
	movss xmm0, [rdi]
1:
	mov edx, [rdi + rcx*4]
	and edx, 0x7f800000
	cmp edx, 0x7f800000
	je .Largmax_bad
	movss xmm1, [rdi + rcx*4]
	ucomiss xmm1, xmm0
	jbe 2f
	movaps xmm0, xmm1
	mov eax, ecx
2:
	inc ecx
	cmp ecx, esi
	jb 1b
	ret
.Largmax_bad:
	mov eax, -33
	ret
	.section .note.GNU-stack,"",@progbits
