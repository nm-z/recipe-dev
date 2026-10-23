	.intel_syntax noprefix
	.include "src/qwen35_run.inc"
	.text
	.globl qwen35_run_open
	.type qwen35_run_open,@function
qwen35_run_open:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 24
	mov r12, rdi
	mov r13, rsi
	mov r14, rdx
	mov qword ptr [rdx], 0
	test r13, r13
	jz .Lrun_bad
	cmp dword ptr [r13 + P35_READY], 1
	jne .Lrun_bad
	# Native RoPE FMA and FP16 cache conversion require OS-managed AVX state.
	mov eax, 1
	cpuid
	and ecx, 0x38001000
	cmp ecx, 0x38001000
	jne .Lrun_unsupported
	xor ecx, ecx
	xgetbv
	and eax, 6
	cmp eax, 6
	jne .Lrun_unsupported
	mov edi, R35_SIZE
	call heap_alloc
	test rax, rax
	js .Lrun_done
	mov rbx, rax
	mov rdi, rax
	xor eax, eax
	mov ecx, R35_SIZE/8
	rep stosq
	mov [rbx + R35_MODEL], r12
	mov [rbx + R35_PLACE], r13
	lea r15, [r12 + Q35_CONFIG]
	mov eax, [r15 + C35_STATE]
	cvtsi2sd xmm0, rax
	sqrtsd xmm0, xmm0
	mov eax, 0x3f800000
	movd xmm1, eax
	cvtss2sd xmm1, xmm1
	divsd xmm1, xmm0
	cvtsd2ss xmm1, xmm1
	movss [rbx + R35_QSCALE], xmm1
	xor ebp, ebp
.Lrun_buffer:
	mov eax, [r15 + C35_WIDTH]
	cmp ebp, 2
	je .Lrun_query
	cmp ebp, 3
	je .Lrun_kv
	cmp ebp, 4
	je .Lrun_kv
	cmp ebp, 5
	je .Lrun_gate_buffer
	cmp ebp, 6
	je .Lrun_ff
	cmp ebp, 8
	je .Lrun_qkv
	cmp ebp, 9
	je .Lrun_gate
	cmp ebp, 10
	je .Lrun_gate
	cmp ebp, 11
	je .Lrun_gates
	cmp ebp, 12
	je .Lrun_inner
	cmp ebp, 13
	je .Lrun_logits
	cmp ebp, 14
	je .Lrun_rope
	cmp ebp, 15
	je .Lrun_rope
	cmp ebp, 16
	je .Lrun_scores
	jmp .Lrun_allocate
.Lrun_query:
	mov eax, [r15 + C35_HEADS]
	mov ecx, [r15 + C35_HEAD_DIM]
	imul rax, rcx
	shl rax, 1
	jmp .Lrun_allocate
.Lrun_kv:
	mov eax, [r15 + C35_KV_HEADS]
	mov ecx, [r15 + C35_HEAD_DIM]
	imul rax, rcx
	jmp .Lrun_allocate
.Lrun_ff:
	mov eax, [r15 + C35_FF]
	jmp .Lrun_allocate
.Lrun_gate_buffer:
	mov eax, [r15 + C35_HEADS]
	mov ecx, [r15 + C35_HEAD_DIM]
	imul rax, rcx
	mov ecx, [r15 + C35_INNER]
	cmp rax, rcx
	cmovb rax, rcx
	mov ecx, [r15 + C35_FF]
	cmp rax, rcx
	cmovb rax, rcx
	jmp .Lrun_allocate
.Lrun_qkv:
	mov eax, [r15 + C35_KEY_HEADS]
	mov ecx, [r15 + C35_STATE]
	imul rax, rcx
	shl rax, 1
	mov ecx, [r15 + C35_INNER]
	add rax, rcx
	jmp .Lrun_allocate
.Lrun_gate:
	mov eax, [r15 + C35_VALUE_HEADS]
	jmp .Lrun_allocate
.Lrun_gates:
	mov eax, [r15 + C35_VALUE_HEADS]
	shl rax, 1
	jmp .Lrun_allocate
.Lrun_inner:
	mov eax, [r15 + C35_INNER]
	jmp .Lrun_allocate
.Lrun_logits:
	mov eax, [r15 + C35_VOCAB]
	jmp .Lrun_allocate
.Lrun_rope:
	mov eax, [r15 + C35_ROPE]
	shr eax, 1
	jmp .Lrun_allocate
.Lrun_scores:
	mov eax, [r12 + Q35_CAPACITY]
.Lrun_allocate:
	shl rax, 2
	mov rdi, rax
	call heap_alloc
	test rax, rax
	js .Lrun_fail
	mov [rbx + rbp*8 + R35_HIDDEN], rax
	inc ebp
	cmp ebp, R35_BUFFER_COUNT
	jb .Lrun_buffer
	mov edi, [r15 + C35_LAYERS]
	imul rdi, rdi, S35_SIZE
	call heap_alloc
	test rax, rax
	js .Lrun_fail
	mov [rbx + R35_LAYERS], rax
	mov rdi, rax
	xor eax, eax
	mov ecx, [r15 + C35_LAYERS]
	imul rcx, rcx, S35_SIZE/8
	rep stosq
	xor ebp, ebp
.Lrun_state:
	mov eax, ebp
	imul rax, rax, S35_SIZE
	add rax, [rbx + R35_LAYERS]
	mov r13, rax
	mov eax, ebp
	inc eax
	xor edx, edx
	div dword ptr [r15 + C35_INTERVAL]
	test edx, edx
	jz .Lrun_attention_state
	mov eax, [r15 + C35_KEY_HEADS]
	mov ecx, [r15 + C35_STATE]
	imul rax, rcx
	shl rax, 1
	mov ecx, [r15 + C35_INNER]
	add rax, rcx
	mov ecx, [r15 + C35_CONV]
	dec ecx
	imul rax, rcx
	shl rax, 2
	mov [rsp], rax
	mov rdi, rax
	call heap_alloc
	test rax, rax
	js .Lrun_fail
	mov [r13 + S35_CONV], rax
	mov rdi, rax
	mov rcx, [rsp]
	xor eax, eax
	rep stosb
	mov eax, [r15 + C35_STATE]
	mov ecx, eax
	imul rax, rcx
	mov ecx, [r15 + C35_VALUE_HEADS]
	imul rax, rcx
	shl rax, 2
	mov [rsp], rax
	mov rdi, rax
	call heap_alloc
	test rax, rax
	js .Lrun_fail
	mov [r13 + S35_DELTA], rax
	mov rdi, rax
	mov rcx, [rsp]
	xor eax, eax
	rep stosb
	mov edi, [r15 + C35_VALUE_HEADS]
	shl rdi, 2
	call heap_alloc
	test rax, rax
	js .Lrun_fail
	mov [r13 + S35_DECAY], rax
	mov [rsp + 16], ebp
	xor ebp, ebp
.Lrun_decay:
	mov eax, [rsp + 16]
	imul rax, rax, B35_SIZE
	add rax, [r12 + Q35_BLOCKS]
	mov rax, [rax + B35_A*QT_SIZE + QT_CPU]
	movss xmm0, [rax + rbp*4]
	movd eax, xmm0
	xor eax, 0x80000000
	movd xmm0, eax
	cvtss2sd xmm0, xmm0
	call log@PLT
	cvtsd2ss xmm0, xmm0
	call expf@PLT
	mov rax, [r13 + S35_DECAY]
	movss [rax + rbp*4], xmm0
	inc ebp
	cmp ebp, [r15 + C35_VALUE_HEADS]
	jb .Lrun_decay
	mov ebp, [rsp + 16]
	jmp .Lrun_state_next
.Lrun_attention_state:
	mov eax, [r15 + C35_KV_HEADS]
	mov ecx, [r15 + C35_HEAD_DIM]
	imul rax, rcx
	mov ecx, [r12 + Q35_CAPACITY]
	imul rax, rcx
	shl rax, 1
	mov [rsp], rax
	mov rdi, rax
	call heap_alloc
	test rax, rax
	js .Lrun_fail
	mov [r13 + S35_KCACHE], rax
	mov rdi, [rsp]
	call heap_alloc
	test rax, rax
	js .Lrun_fail
	mov [r13 + S35_VCACHE], rax
.Lrun_state_next:
	inc ebp
	cmp ebp, [r15 + C35_LAYERS]
	jb .Lrun_state
	mov [r14], rbx
	xor eax, eax
	jmp .Lrun_done
.Lrun_unsupported:
	mov rax, -95
	jmp .Lrun_done
.Lrun_bad:
	mov rax, -22
	jmp .Lrun_done
.Lrun_fail:
	mov [rsp + 8], rax
	mov rdi, rbx
	call qwen35_run_close
	mov rax, [rsp + 8]
.Lrun_done:
	add rsp, 24
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_run_open,.-qwen35_run_open
	.globl qwen35_run_close
	.type qwen35_run_close,@function
qwen35_run_close:
	push rbx
	push rbp
	push r12
	push r13
	sub rsp, 8
	mov rbx, rdi
	test rdi, rdi
	jz .Lrun_close_done
	xor ebp, ebp
.Lrun_close_buffer:
	mov rdi, [rbx + rbp*8 + R35_HIDDEN]
	call heap_free
	inc ebp
	cmp ebp, R35_BUFFER_COUNT
	jb .Lrun_close_buffer
	mov r12, [rbx + R35_LAYERS]
	test r12, r12
	jz .Lrun_close_object
	mov rax, [rbx + R35_MODEL]
	mov r13d, [rax + Q35_CONFIG + C35_LAYERS]
.Lrun_close_state:
	xor ebp, ebp
.Lrun_close_field:
	mov rdi, [r12 + rbp*8]
	call heap_free
	inc ebp
	cmp ebp, 5
	jb .Lrun_close_field
	add r12, S35_SIZE
	dec r13d
	jnz .Lrun_close_state
	mov rdi, [rbx + R35_LAYERS]
	call heap_free
.Lrun_close_object:
	mov rdi, rbx
	call heap_free
.Lrun_close_done:
	xor eax, eax
	add rsp, 8
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_run_close,.-qwen35_run_close
	.globl qwen35_store_f16
	.type qwen35_store_f16,@function
qwen35_store_f16:
	xor ecx, ecx
.Lhalf_loop:
	cmp ecx, edx
	jae .Lhalf_done
	movss xmm0, [rsi + rcx*4]
	vcvtps2ph xmm0, xmm0, 0
	movd eax, xmm0
	mov [rdi + rcx*2], ax
	inc ecx
	jmp .Lhalf_loop
.Lhalf_done:
	vzeroupper
	xor eax, eax
	ret
	.size qwen35_store_f16,.-qwen35_store_f16
	.section .note.GNU-stack,"",@progbits
