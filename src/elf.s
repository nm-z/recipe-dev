	.intel_syntax noprefix
	.section .rodata
	.balign 8
.Lso_image:
	.byte 0x7f, 'E', 'L', 'F', 2, 1, 1, 0
	.zero 8
	.short 3, 0x3e
	.long 1
	.quad 0, 64, .Lso_sections-.Lso_image
	.long 0
	.short 64, 56, 3, 64, 7, 6
.Lso_load:
	.long 1, 5
	.quad 0, 0, 0
	.quad 0, 0, 0x1000
	.long 2, 4
	.quad .Lso_dynamic-.Lso_image, .Lso_dynamic-.Lso_image, .Lso_dynamic-.Lso_image
	.quad 96, 96, 8
	.long 0x6474e551, 6
	.quad 0, 0, 0, 0, 0, 16
	.balign 8
.Lso_hash:
	.long 1, 2, 1, 0, 0
	.balign 8
.Lso_dynsym:
	.zero 24
	.long 1
	.byte 0x12, 0
	.short 4
	.quad .Lso_header_size, 0
.Lso_dynstr:
	.byte 0
	.asciz "recipe_kernel"
.Lso_dynstr_end:
	.balign 8
.Lso_dynamic:
	.quad 4, .Lso_hash-.Lso_image
	.quad 5, .Lso_dynstr-.Lso_image
	.quad 6, .Lso_dynsym-.Lso_image
	.quad 10, .Lso_dynstr_end-.Lso_dynstr
	.quad 11, 24
	.quad 0, 0
.Lso_names:
	.byte 0
.Lso_hash_name: .asciz ".hash"
.Lso_sym_name: .asciz ".dynsym"
.Lso_str_name: .asciz ".dynstr"
.Lso_text_name: .asciz ".text"
.Lso_dynamic_name: .asciz ".dynamic"
.Lso_names_name: .asciz ".shstrtab"
.Lso_names_end:
	.balign 8
.Lso_sections:
	.zero 64
	.long .Lso_hash_name-.Lso_names, 5
	.quad 2, .Lso_hash-.Lso_image, .Lso_hash-.Lso_image, 20
	.long 2, 0
	.quad 4, 4
	.long .Lso_sym_name-.Lso_names, 11
	.quad 2, .Lso_dynsym-.Lso_image, .Lso_dynsym-.Lso_image, 48
	.long 3, 1
	.quad 8, 24
	.long .Lso_str_name-.Lso_names, 3
	.quad 2, .Lso_dynstr-.Lso_image, .Lso_dynstr-.Lso_image, .Lso_dynstr_end-.Lso_dynstr
	.long 0, 0
	.quad 1, 0
.Lso_text_section:
	.long .Lso_text_name-.Lso_names, 1
	.quad 6, .Lso_header_size, .Lso_header_size, 0
	.long 0, 0
	.quad 16, 0
	.long .Lso_dynamic_name-.Lso_names, 6
	.quad 2, .Lso_dynamic-.Lso_image, .Lso_dynamic-.Lso_image, 96
	.long 3, 0
	.quad 8, 16
	.long .Lso_names_name-.Lso_names, 3
	.quad 0, 0, .Lso_names-.Lso_image, .Lso_names_end-.Lso_names
	.long 0, 0
	.quad 1, 0
	.balign 16
.Lso_header_end:
	.set .Lso_header_size, .Lso_header_end-.Lso_image
	.text
	.globl elf_write_so
	.type elf_write_so, @function
elf_write_so:
	push rbx
	sub rsp, 65536
	mov rbx, rdi
	mov rdi, rsp
	mov esi, 65536
	call x86_emit_kernels
	test rax, rax
	js 1f
	mov rdx, rax
	mov rdi, rbx
	mov rsi, rsp
	call elf_write_kernel
1:
	add rsp, 65536
	pop rbx
	ret
	.size elf_write_so, .-elf_write_so

# rdi: output path; rsi: position-independent code; rdx: nonzero byte count.
# Returns complete file size or -errno. A failed write can leave a partial file.
	.globl elf_write_kernel
	.type elf_write_kernel, @function
elf_write_kernel:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, .Lso_header_size
	mov r15, rdi
	mov r12, rsi
	mov r13, rdx
	test rdi, rdi
	jz .Lso_invalid
	test rsi, rsi
	jz .Lso_invalid
	test rdx, rdx
	jz .Lso_invalid
	movabs rax, 0x7fffffffffffffff-.Lso_header_size
	cmp rdx, rax
	ja .Lso_overflow
	mov rdi, rsp
	lea rsi, [rip + .Lso_image]
	mov ecx, .Lso_header_size
	rep movsb
	lea rax, [r13 + .Lso_header_size]
	mov [rsp + .Lso_load-.Lso_image + 32], rax
	mov [rsp + .Lso_load-.Lso_image + 40], rax
	mov [rsp + .Lso_dynsym-.Lso_image + 40], r13
	mov [rsp + .Lso_text_section-.Lso_image + 32], r13
	mov rdi, r15
	mov eax, 2
	mov esi, 0x80241
	mov edx, 0x1a4
	syscall
	test rax, rax
	js .Lso_return
	mov r14, rax
	mov rdi, r14
	mov rsi, rsp
	mov edx, .Lso_header_size
	call .Lso_write_all
	test rax, rax
	js .Lso_close
	mov rdi, r14
	mov rsi, r12
	mov rdx, r13
	call .Lso_write_all
.Lso_close:
	mov rbx, rax
	mov eax, 3
	mov rdi, r14
	syscall
	test rbx, rbx
	js .Lso_write_error
	test rax, rax
	js .Lso_return
	lea rax, [r13 + .Lso_header_size]
	jmp .Lso_return
.Lso_write_error:
	mov rax, rbx
	jmp .Lso_return
.Lso_invalid:
	mov rax, -22
	jmp .Lso_return
.Lso_overflow:
	mov rax, -75
.Lso_return:
	add rsp, .Lso_header_size
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size elf_write_kernel, .-elf_write_kernel

.Lso_write_all:
	mov eax, 1
	syscall
	cmp rax, -4
	je .Lso_write_all
	test rax, rax
	js .Lso_write_return
	jz .Lso_write_zero
	add rsi, rax
	sub rdx, rax
	jnz .Lso_write_all
	xor eax, eax
.Lso_write_return:
	ret
.Lso_write_zero:
	mov rax, -5
	ret
	.section .note.GNU-stack,"",@progbits
