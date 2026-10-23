	.intel_syntax noprefix
	.globl _start

	.section .rodata
version:
	.ascii "recipe-asm 0.0.0\n"
	.set version_length, . - version

	.text
_start:
	mov rdi, rsp
	and rsp, -16
	xor ebp, ebp
	cld
	call args_init
	lea rdi, [rip + version]
	mov esi, version_length
	call args_dispatch
	mov edi, eax
	call sys_exit_group
