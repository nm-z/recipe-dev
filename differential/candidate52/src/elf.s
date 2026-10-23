	.intel_syntax noprefix
	.globl elf_write_so

	.section .rodata
	.balign 8
so_image:
so_ehdr:
	.byte 0x7f, 'E', 'L', 'F', 2, 1, 1, 0
	.zero 8
	.short 3
	.short 0x3e
	.long 1
	.quad 0
	.quad so_phdr - so_image
	.quad 0
	.long 0
	.short 64
	.short 56
	.short 3
	.short 64
	.short 0
	.short 0
so_phdr:
	.long 1
	.long 7
	.quad 0
	.quad 0
	.quad 0
	.quad so_end - so_image
	.quad so_end - so_image
	.quad 0x1000
	.long 2
	.long 6
	.quad so_dynamic - so_image
	.quad so_dynamic - so_image
	.quad so_dynamic - so_image
	.quad so_dynamic_end - so_dynamic
	.quad so_dynamic_end - so_dynamic
	.quad 8
	.long 0x6474e551
	.long 6
	.quad 0, 0, 0, 0, 0
	.quad 16
	.balign 8
so_hash:
	.long 1, 2, 1, 0, 0
	.balign 8
so_dynsym:
	.zero 24
	.long so_name - so_dynstr
	.byte 0x12, 0
	.short 1
	.quad so_code - so_image
	.quad so_code_end - so_code
so_dynstr:
	.byte 0
so_name:
	.asciz "recipe_kernel"
so_dynstr_end:
	.balign 8
so_code:
	mov eax, 42
	ret
so_code_end:
	.balign 8
so_dynamic:
	.quad 4, so_hash - so_image
	.quad 5, so_dynstr - so_image
	.quad 6, so_dynsym - so_image
	.quad 10, so_dynstr_end - so_dynstr
	.quad 11, 24
	.quad 0, 0
so_dynamic_end:
so_end:
	.set so_size, so_end - so_image

	.text
# elf_write_so: rdi = NUL-terminated path; returns rax = bytes written or -errno
elf_write_so:
	push rbx
	mov eax, 2
	mov esi, 0x241
	mov edx, 0x1ed
	syscall
	test rax, rax
	js 1f
	mov rbx, rax
	mov rdi, rax
	mov eax, 1
	lea rsi, [rip + so_image]
	mov edx, so_size
	syscall
	push rax
	mov rdi, rbx
	mov eax, 3
	syscall
	pop rax
1:
	pop rbx
	ret
