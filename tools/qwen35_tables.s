	.intel_syntax noprefix
	.section .rodata
.Lmode: .asciz "w"
.Larray: .asciz " = ["
.Lword: .asciz "\t.word %u\n"
.Llabel: .asciz "\t.globl %s\n%s:\n"
.Lusage: .asciz "usage: qwen35-tables ARCHIVED_CODEBOOK_SOURCE OUTPUT_ASSEMBLY"
.Ltables:
	.quad .Lm0,.Ln0,256,.Lm1,.Ln1,2048,.Lm2,.Ln2,512
	.quad .Lm3,.Ln3,1024,.Lm4,.Ln4,256,.Lm5,.Ln5,512
.Lm0: .asciz "const IQ2_XXS:"
.Lm1: .asciz "const IQ1:"
.Lm2: .asciz "const IQ2_XS:"
.Lm3: .asciz "const IQ2_S:"
.Lm4: .asciz "const IQ3_XXS:"
.Lm5: .asciz "const IQ3_S:"
.Ln0: .asciz "q35_iq2xxs"
.Ln1: .asciz "q35_iq1"
.Ln2: .asciz "q35_iq2xs"
.Ln3: .asciz "q35_iq2s"
.Ln4: .asciz "q35_iq3xxs"
.Ln5: .asciz "q35_iq3s"
	.text
	.globl main
main:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 24
	cmp edi, 3
	jne .Lusage_exit
	mov r12, rsi
	mov rdi, [rsi + 8]
	call test_load
	mov r13, rax
	mov rdi, [r12 + 16]
	lea rsi, [rip + .Lmode]
	call fopen@PLT
	test rax, rax
	jz .Lbad
	mov r12, rax
	lea rbx, [rip + .Ltables]
	xor r14d, r14d
.Ltable:
	mov rdi, r13
	mov rsi, [rbx]
	call strstr@PLT
	test rax, rax
	jz .Lclose_bad
	mov rdi, rax
	lea rsi, [rip + .Larray]
	call strstr@PLT
	test rax, rax
	jz .Lclose_bad
	lea r15, [rax + 4]
	mov rdi, r12
	lea rsi, [rip + .Llabel]
	mov rdx, [rbx + 8]
	mov rcx, rdx
	xor eax, eax
	call fprintf@PLT
	xor ebp, ebp
.Lvalue:
	movzx eax, byte ptr [r15]
	cmp eax, ' '
	je .Lskip
	cmp eax, 9
	je .Lskip
	cmp eax, 10
	je .Lskip
	cmp eax, 13
	je .Lskip
	cmp eax, ','
	je .Lskip
	cmp eax, ']'
	je .Lend
	sub eax, '0'
	cmp eax, 9
	ja .Lclose_bad
	cmp rbp, [rbx + 16]
	jae .Lclose_bad
	mov rdi, r15
	mov rsi, rsp
	mov edx, 10
	call strtoul@PLT
	cmp rax, 65535
	ja .Lclose_bad
	mov r15, [rsp]
	mov rdi, r12
	lea rsi, [rip + .Lword]
	mov edx, eax
	xor eax, eax
	call fprintf@PLT
	test eax, eax
	js .Lclose_bad
	inc rbp
	jmp .Lvalue
.Lskip:
	inc r15
	jmp .Lvalue
.Lend:
	cmp rbp, [rbx + 16]
	jne .Lclose_bad
	add rbx, 24
	inc r14d
	cmp r14d, 6
	jb .Ltable
	mov rdi, r12
	call fclose@PLT
	test eax, eax
	jnz .Lbad
	mov rdi, r13
	call free@PLT
	xor eax, eax
	jmp .Ldone
.Lclose_bad:
	mov rdi, r12
	call fclose@PLT
.Lbad:
	mov eax, 1
	jmp .Ldone
.Lusage_exit:
	lea rdi, [rip + .Lusage]
	call puts@PLT
	mov eax, 2
.Ldone:
	add rsp, 24
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.section .note.GNU-stack,"",@progbits
