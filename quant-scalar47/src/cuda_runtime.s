	.intel_syntax noprefix
	.section .rodata
.Llimited_uuid:
	.byte 0xc7,0x67,0xd2,0x50,0x44,0x54,0xd1,0x81,0xd6,0x48,0x87,0x06,0xb5,0xf2,0xfb,0x64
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
	cuda_tail cuda_upload, 56
	cuda_tail cuda_download, 64
	cuda_tail cuda_sync, 80
	cuda_tail cuda_free, 88
	cuda_tail cuda_unload, 96
	cuda_tail cuda_close, 104

	.globl cuda_alloc
	.type cuda_alloc, @function
cuda_alloc:
	push rbx
	push r12
	sub rsp, 40
	mov rbx, rdi
	mov r12, rsi
	mov qword ptr [rbx], 0
	mov rdi, rsp
	call [rip + cu + 112]
	test eax, eax
	jnz .Lalloc_return
	mov esi, dword ptr [rsp]
	lea rdi, [rsp + 8]
	call [rip + cu + 120]
	test eax, eax
	jnz .Lalloc_return
	mov rax, qword ptr [rsp + 8]
	cmp rax, qword ptr [rip + .Llimited_uuid]
	jne .Lalloc_driver
	mov rax, qword ptr [rsp + 16]
	cmp rax, qword ptr [rip + .Llimited_uuid + 8]
	jne .Lalloc_driver
	lea rdi, [rsp + 8]
	lea rsi, [rsp + 16]
	call [rip + cu + 128]
	test eax, eax
	jnz .Lalloc_return
	mov rax, qword ptr [rsp + 16]
	sub rax, qword ptr [rsp + 8]
	jc .Lalloc_budget
	mov rdx, 6186598400
	sub rdx, rax
	jc .Lalloc_budget
	cmp r12, rdx
	ja .Lalloc_budget
.Lalloc_driver:
	mov rdi, rbx
	mov rsi, r12
	call [rip + cu + 48]
	jmp .Lalloc_return
.Lalloc_budget:
	mov eax, 2
.Lalloc_return:
	add rsp, 40
	pop r12
	pop rbx
	ret
	.size cuda_alloc, . - cuda_alloc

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
