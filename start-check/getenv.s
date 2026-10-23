	.intel_syntax noprefix
	.section .rodata
key:
	.asciz "RECIPE_ENV_CHECK"
	.text
	.globl _start
_start:
	and rsp, -16
	lea rdi, [rip + key]
	call getenv@PLT
	xor edi, edi
	test rax, rax
	setz dil
	mov eax, 231
	syscall
	.section .note.GNU-stack,"",@progbits
