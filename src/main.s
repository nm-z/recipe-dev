	.intel_syntax noprefix
	.globl _start

	.section .rodata
version:
	.ascii "recipe-asm 0.0.0\n"
	.set version_length, . - version
so_path:
	.asciz "kernel.so"

	.text
_start:
	mov eax, 1
	mov edi, 2
	lea rsi, [rip + version]
	mov edx, version_length
	syscall
	lea rdi, [rip + so_path]
	call elf_write_so
	xor edi, edi
	test rax, rax
	jns 1f
	mov edi, 1
1:
	mov eax, 60
	syscall
