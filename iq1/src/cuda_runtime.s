	.intel_syntax noprefix
	.text
	.globl cuda_open
	.type cuda_open, @function
cuda_open:
	push rbx
	push r12
	push r13
	sub rsp, 16
	mov rbx, rdi
	mov r12d, esi
	mov qword ptr [rbx], 0
	mov qword ptr [rbx + 8], 0
	call cuda_load
	test eax, eax
	jnz .Lopen_return
	lea r13, [rip + cu]
	xor edi, edi
	call [r13]
	test eax, eax
	jnz .Lopen_return
	lea rdi, [rbx + 8]
	mov esi, r12d
	call [r13 + 8]
	test eax, eax
	jnz .Lopen_return
	mov rdi, rsp
	mov esi, 75
	mov edx, [rbx + 8]
	call [r13 + 16]
	test eax, eax
	jnz .Lopen_return
	lea rdi, [rsp + 4]
	mov esi, 76
	mov edx, [rbx + 8]
	call [r13 + 16]
	test eax, eax
	jnz .Lopen_return
	mov eax, [rsp]
	imul eax, eax, 10
	add eax, [rsp + 4]
	mov [rbx + 12], eax
	mov rdi, rbx
	xor esi, esi
	mov edx, [rbx + 8]
	call [r13 + 24]
.Lopen_return:
	add rsp, 16
	pop r13
	pop r12
	pop rbx
	ret
	.size cuda_open, . - cuda_open

	.globl cuda_compile
	.type cuda_compile, @function
cuda_compile:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12, rdx
	lea r13, [rip + cu]
	mov qword ptr [rbx], 0
	mov qword ptr [rbx + 8], 0
	call [r13 + 32]
	test eax, eax
	jnz .Lcompile_return
	lea rdi, [rbx + 8]
	mov rsi, [rbx]
	mov rdx, r12
	call [r13 + 40]
	test eax, eax
	jz .Lcompile_return
	mov r12d, eax
	mov rdi, [rbx]
	call [r13 + 96]
	mov qword ptr [rbx], 0
	mov eax, r12d
.Lcompile_return:
	pop r13
	pop r12
	pop rbx
	ret
	.size cuda_compile, . - cuda_compile

	.macro cuda_tail name, offset
	.globl \name
	.type \name, @function
\name:
	jmp [rip + cu + \offset]
	.size \name, . - \name
	.endm
	cuda_tail cuda_alloc, 48
	cuda_tail cuda_upload, 56
	cuda_tail cuda_download, 64
	cuda_tail cuda_sync, 80
	cuda_tail cuda_free, 88
	cuda_tail cuda_unload, 96
	cuda_tail cuda_close, 104

	.globl cuda_launch
	.type cuda_launch, @function
cuda_launch:
	sub rsp, 56
	mov qword ptr [rsp], 1
	mov qword ptr [rsp + 8], 0
	mov qword ptr [rsp + 16], 0
	mov qword ptr [rsp + 24], rcx
	mov qword ptr [rsp + 32], 0
	mov r8d, edx
	mov edx, 1
	mov ecx, 1
	mov r9d, 1
	call [rip + cu + 72]
	add rsp, 56
	ret
	.size cuda_launch, . - cuda_launch
	.section .note.GNU-stack,"",@progbits
