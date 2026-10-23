	.intel_syntax noprefix
	.text
	.globl qwen_upload_tensor
	.type qwen_upload_tensor, @function
qwen_upload_tensor:
	xor r10d, r10d
	.globl qwen_bind_tensor
qwen_bind_tensor:
	push rbx
	push r12
	push r13
	push r14
	sub rsp, 8
	mov r14d, r10d
	mov rbx, rcx
	mov r12d, r8d
	mov r13d, r9d
	mov qword ptr [rbx + 64], 0
	call gguf_tensor_lookup
	test rax, rax
	jnz .Lupload_return
	test r12d, r12d
	jz .Lupload_shape
	mov rax, [rbx + 16]
	cmp [rax], r12
	jne .Lupload_shape
	test r13d, r13d
	jz .Lupload_vector
	cmp dword ptr [rbx + 24], 2
	jne .Lupload_shape
	cmp [rax + 8], r13
	jne .Lupload_shape
	mov eax, [rbx + 28]
	cmp eax, 0
	je .Lupload_allocate
	cmp eax, 8
	je .Lupload_blocked
	cmp eax, 12
	je .Lupload_blocked
	cmp eax, 14
	je .Lupload_blocked
	mov rax, -95
	jmp .Lupload_return
.Lupload_blocked:
	mov eax, r12d
	xor edx, edx
	mov ecx, [rbx + 32]
	test ecx, ecx
	jz .Lupload_shape
	div ecx
	test edx, edx
	jnz .Lupload_shape
	jmp .Lupload_allocate
.Lupload_vector:
	cmp dword ptr [rbx + 24], 1
	jne .Lupload_shape
	cmp dword ptr [rbx + 28], 0
	jne .Lupload_shape
.Lupload_allocate:
	mov [rbx + 72], r14d
	cmp r14d, 1
	jne .Lupload_device
	mov rax, [rbx + 48]
	mov [rbx + 64], rax
	xor eax, eax
	jmp .Lupload_return
.Lupload_device:
	lea rdi, [rbx + 64]
	mov rsi, [rbx + 56]
	call cuda_alloc
	test eax, eax
	jnz .Lupload_return
	mov rdi, [rbx + 64]
	mov rsi, [rbx + 48]
	mov rdx, [rbx + 56]
	call cuda_upload
	test eax, eax
	jz .Lupload_return
	push rax
	sub rsp, 8
	mov rdi, [rbx + 64]
	call cuda_free
	add rsp, 8
	pop rax
	mov qword ptr [rbx + 64], 0
	jmp .Lupload_return
.Lupload_shape:
	mov rax, -22
.Lupload_return:
	movsxd rax, eax
	add rsp, 8
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen_upload_tensor, . - qwen_upload_tensor

	.globl qwen_release_tensor
	.type qwen_release_tensor, @function
qwen_release_tensor:
	push rbx
	mov rbx, rdi
	mov rdi, [rbx + 64]
	xor eax, eax
	test rdi, rdi
	jz .Lrelease_return
	cmp dword ptr [rbx + 72], 1
	jne .Lrelease_device
	mov qword ptr [rbx + 64], 0
	xor eax, eax
	jmp .Lrelease_return
.Lrelease_device:
	call cuda_free
	test eax, eax
	jnz .Lrelease_return
	mov qword ptr [rbx + 64], 0
.Lrelease_return:
	pop rbx
	ret
	.size qwen_release_tensor, . - qwen_release_tensor

	.globl qwen_embedding_row
	.type qwen_embedding_row, @function
qwen_embedding_row:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12d, esi
	mov r13, rdx
	cmp dword ptr [rbx + 24], 2
	jne .Lembedding_bad
	mov r8, [rbx + 16]
	cmp r12, [r8 + 8]
	jae .Lembedding_range
	mov r9, [r8]
	test r9, r9
	jz .Lembedding_bad
	mov eax, r9d
	cmp rax, r9
	jne .Lembedding_bad
	mov ecx, [rbx + 32]
	test ecx, ecx
	jz .Lembedding_bad
	xor edx, edx
	div rcx
	test rdx, rdx
	jnz .Lembedding_bad
	mov ecx, [rbx + 36]
	test ecx, ecx
	jz .Lembedding_bad
	mul rcx
	test rdx, rdx
	jnz .Lembedding_bad
	mov r10, rax
	mul r12
	test rdx, rdx
	jnz .Lembedding_bad
	mov rcx, rax
	add rcx, r10
	jc .Lembedding_bad
	cmp rcx, [rbx + 56]
	ja .Lembedding_bad
	add rax, [rbx + 48]
	jc .Lembedding_bad
	mov rsi, rax
	mov rdi, r13
	mov edx, r9d
	mov ecx, [rbx + 28]
	call weight_row_decode
	jmp .Lembedding_return
.Lembedding_range:
	mov rax, -34
	jmp .Lembedding_return
.Lembedding_bad:
	mov rax, -22
.Lembedding_return:
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen_embedding_row, . - qwen_embedding_row
	.section .note.GNU-stack,"",@progbits
