	.intel_syntax noprefix
	.text

	.macro syscall_wrapper name, number, fourth=0
	.globl \name
	.type \name, @function
\name:
	mov eax, \number
	.if \fourth
	mov r10, rcx
	.endif
	syscall
	ret
	.size \name, . - \name
	.endm

	syscall_wrapper sys_read, 0
	syscall_wrapper sys_write, 1
	syscall_wrapper sys_close, 3
	syscall_wrapper sys_fstat, 5
	syscall_wrapper sys_lseek, 8
	syscall_wrapper sys_mmap, 9, 1
	syscall_wrapper sys_munmap, 11
	syscall_wrapper sys_openat, 257, 1

	.globl sys_exit
	.type sys_exit, @function
sys_exit:
	mov eax, 60
	syscall
	ud2
	.size sys_exit, . - sys_exit

	.globl sys_exit_group
	.type sys_exit_group, @function
sys_exit_group:
	mov eax, 231
	syscall
	ud2
	.size sys_exit_group, . - sys_exit_group

	.globl file_map
	.type file_map, @function
file_map:
	push r12
	push r13
	push r14
	sub rsp, 144
	mov rsi, rdi
	mov rdi, -100
	xor edx, edx
	xor ecx, ecx
	call sys_openat
	test rax, rax
	js .Lmap_return_error
	mov r12, rax
	mov rdi, rax
	mov rsi, rsp
	call sys_fstat
	test rax, rax
	js .Lmap_close_error
	mov eax, dword ptr [rsp + 24]
	and eax, 0xf000
	cmp eax, 0x8000
	jne .Lmap_not_regular
	mov r13, qword ptr [rsp + 48]
	test r13, r13
	js .Lmap_invalid_size
	jz .Lmap_empty
	xor edi, edi
	mov rsi, r13
	mov edx, 1
	mov ecx, 2
	mov r8, r12
	xor r9d, r9d
	call sys_mmap
	test rax, rax
	js .Lmap_close_error
	mov r14, rax
	mov rdi, r12
	call sys_close
	mov rax, r14
	mov rdx, r13
	jmp .Lmap_return
.Lmap_not_regular:
	mov rax, -19
	jmp .Lmap_close_error
.Lmap_invalid_size:
	mov rax, -22
	jmp .Lmap_close_error
.Lmap_empty:
	mov rdi, r12
	call sys_close
	xor eax, eax
	xor edx, edx
	jmp .Lmap_return
.Lmap_close_error:
	mov r14, rax
	mov rdi, r12
	call sys_close
	mov rax, r14
.Lmap_return_error:
	xor edx, edx
.Lmap_return:
	add rsp, 144
	pop r14
	pop r13
	pop r12
	ret
	.size file_map, . - file_map

	.globl file_unmap
	.type file_unmap, @function
file_unmap:
	test rsi, rsi
	jnz sys_munmap
	xor eax, eax
	ret
	.size file_unmap, . - file_unmap

	.section .note.GNU-stack,"",@progbits
