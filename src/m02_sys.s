	.intel_syntax noprefix
	.globl m02_map_file
	.globl m02_unmap_file
	.globl m02_write_all

	.text
# m02_map_file: rdi = path; returns rax = mapping, rdx = length, or rax = -errno.
m02_map_file:
	push rbx
	push r12
	mov rsi, rdi
	mov eax, 257
	mov rdi, -100
	xor edx, edx
	xor r10d, r10d
	syscall
	test rax, rax
	js .map_return
	mov ebx, eax
	mov eax, 8
	mov edi, ebx
	xor esi, esi
	mov edx, 2
	syscall
	test rax, rax
	js .map_close_error
	mov r12, rax
	test r12, r12
	jz .map_empty
	xor edi, edi
	mov rsi, r12
	mov edx, 1
	mov r10d, 2
	mov r8d, ebx
	xor r9d, r9d
	mov eax, 9
	syscall
	test rax, rax
	js .map_close_error
	mov rdi, rbx
	mov rbx, rax
	mov eax, 3
	syscall
	mov rax, rbx
	mov rdx, r12
	jmp .map_return
.map_empty:
	mov r12, -22
	jmp .map_close_saved
.map_close_error:
	mov r12, rax
.map_close_saved:
	mov rdi, rbx
	mov eax, 3
	syscall
	mov rax, r12
	jmp .map_return
.map_return:
	pop r12
	pop rbx
	ret

# m02_unmap_file: rdi = mapping; rsi = length.
m02_unmap_file:
	mov eax, 11
	syscall
	ret

# m02_write_all: rdi = fd; rsi = buffer; rdx = byte count; returns zero or -errno.
m02_write_all:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12, rsi
	mov r13, rdx
.write_loop:
	test r13, r13
	jz .write_done
	mov eax, 1
	mov rdi, rbx
	mov rsi, r12
	mov rdx, r13
	syscall
	cmp rax, -4
	je .write_loop
	test rax, rax
	js .write_return
	jz .write_zero
	add r12, rax
	sub r13, rax
	jmp .write_loop
.write_done:
	xor eax, eax
	jmp .write_return
.write_zero:
	mov rax, -5
.write_return:
	pop r13
	pop r12
	pop rbx
	ret
