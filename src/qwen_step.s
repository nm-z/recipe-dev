	.intel_syntax noprefix
	.include "src/qwen_layout.inc"
	.text
	.macro QS_PARAM index, offset
	lea rax, [rsp + \offset]
	mov qword ptr [rsp + 64 + \index*8], rax
	.endm
.Lqs_launch:
	cmp dword ptr [rdi + QM_BACKEND], 1
	je qwen_cpu_launch
	mov eax, esi
	shl rax, 4
	mov rdi, qword ptr [rdi + rax + QM_KERNELS + 8]
	mov esi, edx
	mov edx, ecx
	mov rcx, r8
	jmp cuda_launch
.Lqs_matvec:
	push rbx
	sub rsp, 128
	mov rbx, rdi
	mov rax, qword ptr [rsi + QT_GPU]
	mov qword ptr [rsp], rax
	mov qword ptr [rsp + 8], rdx
	mov qword ptr [rsp + 16], rcx
	mov rax, qword ptr [rsi + QT_DIMS]
	mov edx, dword ptr [rax + 8]
	mov dword ptr [rsp + 24], edx
	mov edx, dword ptr [rax]
	mov dword ptr [rsp + 28], edx
	mov eax, dword ptr [rsi + QT_TYPE]
	mov esi, QK_F32
	test eax, eax
	jz .Lmatvec_args
	mov esi, QK_Q8
	cmp eax, 8
	je .Lmatvec_args
	mov esi, QK_Q4
	cmp eax, 12
	je .Lmatvec_args
	mov esi, QK_Q6
	cmp eax, 14
	je .Lmatvec_args
	mov eax, -95
	jmp .Lmatvec_return
.Lmatvec_args:
	QS_PARAM 0, 0
	QS_PARAM 1, 8
	QS_PARAM 2, 16
	QS_PARAM 3, 24
	QS_PARAM 4, 28
	mov rdi, rbx
	mov edx, dword ptr [rsp + 24]
	cmp esi, QK_Q8
	je .Lmatvec_scalar
	cmp esi, QK_Q4
	je .Lmatvec_scalar
	cmp esi, QK_Q6
	je .Lmatvec_q6
	add rdx, 7
	shr rdx, 3
	jmp .Lmatvec_grid_ready
.Lmatvec_q6:
	add rdx, 31
	shr rdx, 5
	jmp .Lmatvec_grid_ready
.Lmatvec_scalar:
	add rdx, 255
	shr rdx, 8
.Lmatvec_grid_ready:
	mov ecx, 256
	lea r8, [rsp + 64]
	call .Lqs_launch
.Lmatvec_return:
	add rsp, 128
	pop rbx
	ret
.Lqs_norm:
	push rbx
	sub rsp, 128
	mov rbx, rdi
	mov qword ptr [rsp], rsi
	mov rax, qword ptr [rdx + QT_GPU]
	mov qword ptr [rsp + 8], rax
	mov qword ptr [rsp + 16], rcx
	mov eax, dword ptr [rbx + QM_WIDTH]
	mov dword ptr [rsp + 24], eax
	mov eax, dword ptr [rbx + QM_EPS]
	mov dword ptr [rsp + 28], eax
	QS_PARAM 0, 0
	QS_PARAM 1, 8
	QS_PARAM 2, 16
	QS_PARAM 3, 24
	QS_PARAM 4, 28
	mov rdi, rbx
	mov esi, QK_NORM
	mov edx, 1
	mov ecx, 32
	lea r8, [rsp + 64]
	call .Lqs_launch
	add rsp, 128
	pop rbx
	ret
.Lqs_add:
	push rbx
	sub rsp, 128
	mov rbx, rdi
	mov qword ptr [rsp], rsi
	mov qword ptr [rsp + 8], rdx
	mov qword ptr [rsp + 16], rcx
	mov dword ptr [rsp + 24], r8d
	QS_PARAM 0, 0
	QS_PARAM 1, 8
	QS_PARAM 2, 16
	QS_PARAM 3, 24
	mov rdi, rbx
	mov esi, QK_ADD
	mov edx, dword ptr [rsp + 24]
	add edx, 255
	shr edx, 8
	mov ecx, 256
	lea r8, [rsp + 64]
	call .Lqs_launch
	add rsp, 128
	pop rbx
	ret
.Lqs_bias:
	mov rax, qword ptr [rsi + QT_GPU]
	test rax, rax
	jz .Lbias_none
	mov r8d, ecx
	mov rsi, rdx
	mov rcx, rdx
	mov rdx, rax
	jmp .Lqs_add
.Lbias_none:
	xor eax, eax
	ret
.Lqs_rope:
	push rbx
	sub rsp, 128
	mov rbx, rdi
	mov qword ptr [rsp], rsi
	mov rax, qword ptr [rbx + QB_COS]
	mov qword ptr [rsp + 8], rax
	mov rax, qword ptr [rbx + QB_SIN]
	mov qword ptr [rsp + 16], rax
	mov qword ptr [rsp + 24], rdx
	mov dword ptr [rsp + 32], ecx
	mov eax, dword ptr [rbx + QM_HEAD_DIM]
	mov dword ptr [rsp + 36], eax
	mov eax, dword ptr [rbx + QM_ROPE_DIM]
	mov dword ptr [rsp + 40], eax
	QS_PARAM 0, 0
	QS_PARAM 1, 8
	QS_PARAM 2, 16
	QS_PARAM 3, 24
	QS_PARAM 4, 32
	QS_PARAM 5, 36
	QS_PARAM 6, 40
	mov rdi, rbx
	mov esi, QK_ROPE
	mov edx, dword ptr [rsp + 32]
	add edx, 255
	shr edx, 8
	mov ecx, 256
	lea r8, [rsp + 64]
	call .Lqs_launch
	add rsp, 128
	pop rbx
	ret
.Lqs_attention:
	push rbx
	push r12
	sub rsp, 136
	mov rbx, rdi
	mov r12d, r9d
	mov qword ptr [rsp], rsi
	mov qword ptr [rsp + 8], rdx
	mov qword ptr [rsp + 16], rcx
	mov eax, dword ptr [rbx + QM_HEADS]
	mov dword ptr [rsp + 24], eax
	mov eax, dword ptr [rbx + QM_KV_HEADS]
	mov dword ptr [rsp + 28], eax
	mov eax, dword ptr [rbx + QM_HEAD_DIM]
	mov dword ptr [rsp + 32], eax
	mov dword ptr [rsp + 36], r8d
	mov dword ptr [rsp + 40], r8d
	QS_PARAM 0, 0
	QS_PARAM 1, 8
	QS_PARAM 2, 16
	QS_PARAM 3, 24
	QS_PARAM 4, 28
	QS_PARAM 5, 32
	QS_PARAM 6, 36
	QS_PARAM 7, 40
	mov rdi, rbx
	mov esi, r12d
	mov edx, dword ptr [rbx + QM_HEADS]
	mov ecx, 32
	cmp r12d, QK_SCORES
	je .Lattention_launch
	imul edx, dword ptr [rbx + QM_HEAD_DIM]
	add edx, 255
	shr edx, 8
	mov ecx, 256
.Lattention_launch:
	lea r8, [rsp + 64]
	call .Lqs_launch
	add rsp, 136
	pop r12
	pop rbx
	ret
.Lqs_softmax:
	push rbx
	sub rsp, 128
	mov rbx, rdi
	mov qword ptr [rsp], rsi
	mov dword ptr [rsp + 8], edx
	mov dword ptr [rsp + 12], edx
	QS_PARAM 0, 0
	QS_PARAM 1, 8
	QS_PARAM 2, 12
	mov rdi, rbx
	mov esi, QK_SOFTMAX
	mov edx, dword ptr [rbx + QM_HEADS]
	mov ecx, 32
	lea r8, [rsp + 64]
	call .Lqs_launch
	add rsp, 128
	pop rbx
	ret
.Lqs_silu:
	push rbx
	sub rsp, 128
	mov rbx, rdi
	mov rax, qword ptr [rbx + QB_GATE]
	mov qword ptr [rsp], rax
	mov qword ptr [rsp + 16], rax
	mov rax, qword ptr [rbx + QB_UP]
	mov qword ptr [rsp + 8], rax
	mov eax, dword ptr [rbx + QM_FF]
	mov dword ptr [rsp + 24], eax
	QS_PARAM 0, 0
	QS_PARAM 1, 8
	QS_PARAM 2, 16
	QS_PARAM 3, 24
	mov rdi, rbx
	mov esi, QK_SILU
	mov edx, dword ptr [rbx + QM_FF]
	add edx, 255
	shr edx, 8
	mov ecx, 256
	lea r8, [rsp + 64]
	call .Lqs_launch
	add rsp, 128
	pop rbx
	ret
.Lqs_argmax:
	mov eax, dword ptr [rdi]
	mov edx, eax
	sar edx, 31
	shr edx, 1
	xor eax, edx
	mov r8d, eax
	xor r9d, r9d
	mov ecx, 1
.Largmax_loop:
	cmp ecx, esi
	jae .Largmax_done
	mov eax, dword ptr [rdi + rcx*4]
	mov edx, eax
	sar edx, 31
	shr edx, 1
	xor eax, edx
	cmp eax, r8d
	jle .Largmax_next
	mov r8d, eax
	mov r9d, ecx
.Largmax_next:
	inc ecx
	jmp .Largmax_loop
.Largmax_done:
	mov eax, r9d
	ret
	.globl qwen_step
	.type qwen_step, @function
qwen_step:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 64
	mov r12, rdi
	mov dword ptr [rsp], esi
	mov dword ptr [rsp + 4], edx
	mov eax, dword ptr [r12 + QM_POSITION]
	mov dword ptr [rsp + 8], eax
	cmp eax, dword ptr [r12 + QM_CAPACITY]
	jae .Lstep_capacity
	cmp esi, dword ptr [r12 + QM_VOCAB]
	jae .Lstep_invalid
	mov eax, dword ptr [r12 + QM_KV_HEADS]
	mov ecx, dword ptr [r12 + QM_HEAD_DIM]
	imul rax, rcx
	shl rax, 2
	mov qword ptr [rsp + 16], rax
	mov ecx, dword ptr [r12 + QM_CAPACITY]
	imul rax, rcx
	mov qword ptr [rsp + 24], rax
	lea rdi, [r12 + QM_EMBED]
	mov esi, dword ptr [rsp]
	mov rdx, qword ptr [r12 + QH_EMBED]
	call qwen_embedding_row
	test eax, eax
	jnz .Lstep_return
	mov rdi, qword ptr [r12 + QB_HIDDEN]
	mov rsi, qword ptr [r12 + QH_EMBED]
	mov edx, dword ptr [r12 + QM_WIDTH]
	shl rdx, 2
	mov rcx, rdx
	mov rdx, rsi
	mov rsi, rdi
	mov rdi, r12
	call qwen_copy_to
	test eax, eax
	jnz .Lstep_error
	mov rdi, qword ptr [r12 + QH_COS]
	mov rsi, qword ptr [r12 + QH_SIN]
	mov edx, dword ptr [r12 + QM_ROPE_DIM]
	mov ecx, dword ptr [rsp + 8]
	cvtss2sd xmm0, dword ptr [r12 + QM_ROPE_BASE]
	call rope_table
	mov rdi, qword ptr [r12 + QB_COS]
	mov rsi, qword ptr [r12 + QH_COS]
	mov edx, dword ptr [r12 + QM_ROPE_DIM]
	shl rdx, 1
	mov rcx, rdx
	mov rdx, rsi
	mov rsi, rdi
	mov rdi, r12
	call qwen_copy_to
	test eax, eax
	jnz .Lstep_error
	mov rdi, qword ptr [r12 + QB_SIN]
	mov rsi, qword ptr [r12 + QH_SIN]
	mov edx, dword ptr [r12 + QM_ROPE_DIM]
	shl rdx, 1
	mov rcx, rdx
	mov rdx, rsi
	mov rsi, rdi
	mov rdi, r12
	call qwen_copy_to
	test eax, eax
	jnz .Lstep_error
	mov r13, qword ptr [r12 + QM_BLOCKS]
	xor r14d, r14d
.Lstep_layer:
	cmp r14d, dword ptr [r12 + QM_LAYERS]
	jae .Lstep_output
	mov eax, r14d
	imul rax, qword ptr [rsp + 24]
	mov rdx, qword ptr [r12 + QB_K_CACHE]
	add rdx, rax
	mov qword ptr [rsp + 32], rdx
	mov rdx, qword ptr [r12 + QB_V_CACHE]
	add rdx, rax
	mov qword ptr [rsp + 40], rdx
	mov ecx, dword ptr [rsp + 8]
	imul rcx, qword ptr [rsp + 16]
	mov rdx, qword ptr [rsp + 32]
	add rdx, rcx
	mov qword ptr [rsp + 48], rdx
	mov rdx, qword ptr [rsp + 40]
	add rdx, rcx
	mov qword ptr [rsp + 56], rdx
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_HIDDEN]
	lea rdx, [r13 + QL_ATTN_NORM]
	mov rcx, qword ptr [r12 + QB_NORM]
	call .Lqs_norm
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_Q]
	mov rdx, qword ptr [r12 + QB_NORM]
	mov rcx, qword ptr [r12 + QB_Q]
	call .Lqs_matvec
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_Q_BIAS]
	mov rdx, qword ptr [r12 + QB_Q]
	mov ecx, dword ptr [r12 + QM_HEADS]
	imul ecx, dword ptr [r12 + QM_HEAD_DIM]
	call .Lqs_bias
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_K]
	mov rdx, qword ptr [r12 + QB_NORM]
	mov rcx, qword ptr [r12 + QB_K]
	call .Lqs_matvec
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_K_BIAS]
	mov rdx, qword ptr [r12 + QB_K]
	mov ecx, dword ptr [r12 + QM_KV_HEADS]
	imul ecx, dword ptr [r12 + QM_HEAD_DIM]
	call .Lqs_bias
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_V]
	mov rdx, qword ptr [r12 + QB_NORM]
	mov rcx, qword ptr [rsp + 56]
	call .Lqs_matvec
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_V_BIAS]
	mov rdx, qword ptr [rsp + 56]
	mov ecx, dword ptr [r12 + QM_KV_HEADS]
	imul ecx, dword ptr [r12 + QM_HEAD_DIM]
	call .Lqs_bias
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_Q]
	mov rdx, qword ptr [r12 + QB_ATTN]
	mov ecx, dword ptr [r12 + QM_HEADS]
	imul ecx, dword ptr [r12 + QM_HEAD_DIM]
	call .Lqs_rope
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_K]
	mov rdx, qword ptr [rsp + 48]
	mov ecx, dword ptr [r12 + QM_KV_HEADS]
	imul ecx, dword ptr [r12 + QM_HEAD_DIM]
	call .Lqs_rope
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_ATTN]
	mov rdx, qword ptr [rsp + 32]
	mov rcx, qword ptr [r12 + QB_SCORES]
	mov r8d, dword ptr [rsp + 8]
	inc r8d
	mov r9d, QK_SCORES
	call .Lqs_attention
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_SCORES]
	mov edx, dword ptr [rsp + 8]
	inc edx
	call .Lqs_softmax
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_SCORES]
	mov rdx, qword ptr [rsp + 40]
	mov rcx, qword ptr [r12 + QB_ATTN]
	mov r8d, dword ptr [rsp + 8]
	inc r8d
	mov r9d, QK_VALUES
	call .Lqs_attention
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_ATTN_OUTPUT]
	mov rdx, qword ptr [r12 + QB_ATTN]
	mov rcx, qword ptr [r12 + QB_PROJECT]
	call .Lqs_matvec
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_HIDDEN]
	mov rdx, qword ptr [r12 + QB_PROJECT]
	mov rcx, rsi
	mov r8d, dword ptr [r12 + QM_WIDTH]
	call .Lqs_add
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_HIDDEN]
	lea rdx, [r13 + QL_FFN_NORM]
	mov rcx, qword ptr [r12 + QB_NORM]
	call .Lqs_norm
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_GATE]
	mov rdx, qword ptr [r12 + QB_NORM]
	mov rcx, qword ptr [r12 + QB_GATE]
	call .Lqs_matvec
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_UP]
	mov rdx, qword ptr [r12 + QB_NORM]
	mov rcx, qword ptr [r12 + QB_UP]
	call .Lqs_matvec
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	call .Lqs_silu
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r13 + QL_DOWN]
	mov rdx, qword ptr [r12 + QB_GATE]
	mov rcx, qword ptr [r12 + QB_PROJECT]
	call .Lqs_matvec
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_HIDDEN]
	mov rdx, qword ptr [r12 + QB_PROJECT]
	mov rcx, rsi
	mov r8d, dword ptr [r12 + QM_WIDTH]
	call .Lqs_add
	test eax, eax
	jnz .Lstep_error
	add r13, QL_SIZE
	inc r14d
	jmp .Lstep_layer
.Lstep_output:
	cmp dword ptr [rsp + 4], 0
	je .Lstep_sync
	mov rdi, r12
	mov rsi, qword ptr [r12 + QB_HIDDEN]
	lea rdx, [r12 + QM_OUTPUT_NORM]
	mov rcx, qword ptr [r12 + QB_NORM]
	call .Lqs_norm
	test eax, eax
	jnz .Lstep_error
	mov rdi, r12
	lea rsi, [r12 + QM_OUTPUT]
	mov rdx, qword ptr [r12 + QB_NORM]
	mov rcx, qword ptr [r12 + QB_LOGITS]
	call .Lqs_matvec
	test eax, eax
	jnz .Lstep_error
	mov rdi, qword ptr [r12 + QH_LOGITS]
	mov rsi, qword ptr [r12 + QB_LOGITS]
	mov edx, dword ptr [r12 + QM_VOCAB]
	shl rdx, 2
	mov rcx, rdx
	mov rdx, rsi
	mov rsi, rdi
	mov rdi, r12
	call qwen_copy_from
	test eax, eax
	jnz .Lstep_error
	mov rdi, qword ptr [r12 + QH_LOGITS]
	mov esi, dword ptr [r12 + QM_VOCAB]
	call .Lqs_argmax
	mov dword ptr [rsp + 12], eax
.Lstep_sync:
	mov rdi, r12
	call qwen_sync
	test eax, eax
	jnz .Lstep_return
	cmp dword ptr [rsp + 4], 0
	je .Lstep_commit
	mov edx, dword ptr [rsp + 12]
	mov dword ptr [r12 + QM_NEXT_ID], edx
.Lstep_commit:
	mov edx, dword ptr [rsp + 8]
	inc edx
	mov dword ptr [r12 + QM_POSITION], edx
	xor eax, eax
	jmp .Lstep_return
.Lstep_error:
	mov ebx, eax
	mov rdi, r12
	call qwen_sync
	mov eax, ebx
	jmp .Lstep_return
.Lstep_capacity:
	mov eax, -28
	jmp .Lstep_return
.Lstep_invalid:
	mov eax, -22
.Lstep_return:
	add rsp, 64
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen_step, . - qwen_step
.text
.globl qwen_cpu_launch
.type qwen_cpu_launch,@function
# Same graph parameter array as CUDA, with host pointers and CPU QK selection.
qwen_cpu_launch:
    mov eax, esi
    shl eax, 4
    mov rdx, rdi
    mov rdi, r8
    jmp qword ptr [rdx+rax+QM_KERNELS+8]
.size qwen_cpu_launch,.-qwen_cpu_launch

.globl qwen_copy_to, qwen_copy_from
.type qwen_copy_to,@function
# (model, destination, source, byte count)
qwen_copy_to:
    cmp dword ptr [rdi+QM_BACKEND], 1
    je .Lcpu_copy
    mov rdi, rsi
    mov rsi, rdx
    mov rdx, rcx
    jmp cuda_upload
.size qwen_copy_to,.-qwen_copy_to
.type qwen_copy_from,@function
qwen_copy_from:
    cmp dword ptr [rdi+QM_BACKEND], 1
    je .Lcpu_copy
    mov rdi, rsi
    mov rsi, rdx
    mov rdx, rcx
    jmp cuda_download
.size qwen_copy_from,.-qwen_copy_from
.Lcpu_copy:
    mov rdi, rsi
    mov rsi, rdx
    rep movsb
    xor eax, eax
    ret
.globl qwen_sync
.type qwen_sync,@function
qwen_sync:
    cmp dword ptr [rdi+QM_BACKEND], 1
    jne 1f
    xor eax, eax
    ret
1:  jmp cuda_sync
.size qwen_sync,.-qwen_sync
.section .note.GNU-stack,"",@progbits
