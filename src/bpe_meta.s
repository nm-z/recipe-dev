	.intel_syntax noprefix
	.section .rodata
.Lbpe_sizes:
	.byte 1,1,2,2,4,4,4,1,0,0,8,8,8
	.text
	.globl bpe_meta_lookup
	.type bpe_meta_lookup,@function
bpe_meta_lookup:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov rbx, rdi
	lea r12, [rdi+rsi]
	jc .Lm_bad
	mov r13, rdx
	xor r14d, r14d
.Lm_keylen:
	cmp byte ptr [r13+r14], 0
	je .Lm_header
	inc r14
	jmp .Lm_keylen
.Lm_header:
	cmp rsi, 24
	jb .Lm_bad
	cmp dword ptr [rbx], 0x46554747
	jne .Lm_bad
	mov eax, dword ptr [rbx+4]
	cmp eax, 2
	jb .Lm_bad
	cmp eax, 3
	ja .Lm_bad
	mov r15, qword ptr [rbx+16]
	add rbx, 24
.Lm_next:
	test r15, r15
	jz .Lm_missing
	mov rax, r12
	sub rax, rbx
	cmp rax, 8
	jb .Lm_bad
	mov rdx, qword ptr [rbx]
	add rbx, 8
	mov rax, r12
	sub rax, rbx
	cmp rdx, rax
	ja .Lm_bad
	lea r8, [rbx+rdx]
	cmp rdx, r14
	jne .Lm_skipkey
	mov rdi, rbx
	mov rsi, r13
	mov rcx, r14
	repe cmpsb
	jne .Lm_skipkey
	mov rax, r12
	sub rax, r8
	cmp rax, 4
	jb .Lm_bad
	mov eax, dword ptr [r8]
	lea rcx, [r8+4]
	cmp eax, 9
	je .Lm_array
	cmp eax, 8
	je .Lm_string
	cmp eax, 12
	ja .Lm_bad
	lea rdi, [rip+.Lbpe_sizes]
	movzx edx, byte ptr [rdi+rax]
	mov rdi, r12
	sub rdi, rcx
	cmp rdi, rdx
	jb .Lm_bad
	mov edx, 1
	xor r8d, r8d
	jmp .Lm_return
.Lm_array:
	mov rdi, r12
	sub rdi, rcx
	cmp rdi, 12
	jb .Lm_bad
	mov r8d, dword ptr [rcx]
	mov rdx, qword ptr [rcx+4]
	add rcx, 12
	cmp r8d, 12
	ja .Lm_bad
	jmp .Lm_return
.Lm_string:
	mov rdi, r12
	sub rdi, rcx
	cmp rdi, 8
	jb .Lm_bad
	mov rdx, qword ptr [rcx]
	add rcx, 8
	mov rdi, r12
	sub rdi, rcx
	cmp rdx, rdi
	ja .Lm_bad
	xor r8d, r8d
	jmp .Lm_return
.Lm_skipkey:
	mov rbx, r8
	mov rax, r12
	sub rax, rbx
	cmp rax, 4
	jb .Lm_bad
	mov eax, dword ptr [rbx]
	lea rdi, [rbx+4]
	mov rsi, r12
	call .Lbpe_skip
	test rax, rax
	js .Lm_return
	mov rbx, rax
	dec r15
	jmp .Lm_next
.Lm_bad:
	mov rax, -22
	jmp .Lm_return
.Lm_missing:
	mov rax, -2
.Lm_return:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size bpe_meta_lookup,.-bpe_meta_lookup
.Lbpe_skip:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12, rsi
	cmp eax, 12
	ja .Ls_bad
	cmp eax, 8
	je .Ls_string
	cmp eax, 9
	je .Ls_array
	lea rdx, [rip+.Lbpe_sizes]
	movzx edx, byte ptr [rdx+rax]
	jmp .Ls_add
.Ls_string:
	mov rax, r12
	sub rax, rbx
	cmp rax, 8
	jb .Ls_bad
	mov rdx, qword ptr [rbx]
	add rbx, 8
.Ls_add:
	mov rax, r12
	sub rax, rbx
	cmp rdx, rax
	ja .Ls_bad
	lea rax, [rbx+rdx]
	jmp .Ls_return
.Ls_array:
	mov rax, r12
	sub rax, rbx
	cmp rax, 12
	jb .Ls_bad
	mov r13d, dword ptr [rbx]
	mov rcx, qword ptr [rbx+4]
	add rbx, 12
	cmp r13d, 12
	ja .Ls_bad
	cmp r13d, 8
	je .Ls_vary
	cmp r13d, 9
	je .Ls_bad
	lea rax, [rip+.Lbpe_sizes]
	movzx edi, byte ptr [rax+r13]
	mov rax, rcx
	mul rdi
	test rdx, rdx
	jnz .Ls_bad
	mov rdx, rax
	jmp .Ls_add
.Ls_vary:
	mov r13, rcx
.Ls_strings:
	test r13, r13
	jz .Ls_done
	mov eax, 8
	mov rdi, rbx
	mov rsi, r12
	call .Lbpe_skip
	test rax, rax
	js .Ls_return
	mov rbx, rax
	dec r13
	jmp .Ls_strings
.Ls_done:
	mov rax, rbx
	jmp .Ls_return
.Ls_bad:
	mov rax, -22
.Ls_return:
	pop r13
	pop r12
	pop rbx
	ret
	.section .note.GNU-stack,"",@progbits
