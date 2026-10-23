	.intel_syntax noprefix
	.bss
	.balign 8
.Lheap_chunks:
	.zero 8
.Lheap_cursor:
	.zero 8
.Lheap_end:
	.zero 8
.Lheap_free:
	.zero 8
.Lheap_lock:
	.zero 4

	.text
	.globl heap_alloc
	.type heap_alloc, @function
heap_alloc:
	push rbx
	push r12
	push r13
	mov r12, rdi
	test r12, r12
	jnz .Lalloc_align
	mov r12d, 1
.Lalloc_align:
	add r12, 15
	jc .Lalloc_failed_unlocked
	and r12, -16
	mov r13, r12
	add r13, 16
	jc .Lalloc_failed_unlocked
.Lalloc_lock:
	mov r10d, 1
	xchg dword ptr [rip + .Lheap_lock], r10d
	test r10d, r10d
	jz .Lalloc_search
	pause
	jmp .Lalloc_lock
.Lalloc_search:
	lea rbx, [rip + .Lheap_free]
	mov rax, qword ptr [rbx]
.Lalloc_free_loop:
	test rax, rax
	jz .Lalloc_bump
	cmp qword ptr [rax], r12
	jae .Lalloc_reuse
	lea rbx, [rax + 8]
	mov rax, qword ptr [rbx]
	jmp .Lalloc_free_loop
.Lalloc_reuse:
	mov rdx, qword ptr [rax + 8]
	mov qword ptr [rbx], rdx
	add rax, 16
	jmp .Lalloc_unlock
.Lalloc_bump:
	mov rax, qword ptr [rip + .Lheap_cursor]
	mov rdx, qword ptr [rip + .Lheap_end]
	sub rdx, rax
	cmp rdx, r13
	jae .Lalloc_take
	mov rbx, r13
	add rbx, 32
	jc .Lalloc_failed_locked
	cmp rbx, 65536
	jae .Lalloc_pages
	mov ebx, 65536
.Lalloc_pages:
	add rbx, 4095
	jc .Lalloc_failed_locked
	and rbx, -4096
	xor edi, edi
	mov rsi, rbx
	mov edx, 3
	mov ecx, 34
	mov r8, -1
	xor r9d, r9d
	call sys_mmap
	test rax, rax
	js .Lalloc_unlock
	mov rdx, qword ptr [rip + .Lheap_chunks]
	mov qword ptr [rax], rdx
	mov qword ptr [rax + 8], rbx
	mov qword ptr [rip + .Lheap_chunks], rax
	lea rdx, [rax + rbx]
	mov qword ptr [rip + .Lheap_end], rdx
	add rax, 32
.Lalloc_take:
	lea rdx, [rax + r13]
	mov qword ptr [rip + .Lheap_cursor], rdx
	mov qword ptr [rax], r12
	mov qword ptr [rax + 8], 0
	add rax, 16
.Lalloc_unlock:
	mov dword ptr [rip + .Lheap_lock], 0
.Lalloc_return:
	pop r13
	pop r12
	pop rbx
	ret
.Lalloc_failed_locked:
	mov rax, -12
	jmp .Lalloc_unlock
.Lalloc_failed_unlocked:
	mov rax, -12
	jmp .Lalloc_return
	.size heap_alloc, . - heap_alloc

	.globl heap_free
	.type heap_free, @function
heap_free:
	test rdi, rdi
	jz .Lfree_return
.Lfree_lock:
	mov r10d, 1
	xchg dword ptr [rip + .Lheap_lock], r10d
	test r10d, r10d
	jz .Lfree_link
	pause
	jmp .Lfree_lock
.Lfree_link:
	sub rdi, 16
	mov rax, qword ptr [rip + .Lheap_free]
	mov qword ptr [rdi + 8], rax
	mov qword ptr [rip + .Lheap_free], rdi
	mov dword ptr [rip + .Lheap_lock], 0
.Lfree_return:
	xor eax, eax
	ret
	.size heap_free, . - heap_free

	.globl heap_reset
	.type heap_reset, @function
heap_reset:
	push r12
	push r13
	push r14
	xor r14d, r14d
.Lreset_lock:
	mov r10d, 1
	xchg dword ptr [rip + .Lheap_lock], r10d
	test r10d, r10d
	jz .Lreset_start
	pause
	jmp .Lreset_lock
.Lreset_start:
	mov r12, qword ptr [rip + .Lheap_chunks]
	mov qword ptr [rip + .Lheap_chunks], 0
	mov qword ptr [rip + .Lheap_cursor], 0
	mov qword ptr [rip + .Lheap_end], 0
	mov qword ptr [rip + .Lheap_free], 0
.Lreset_loop:
	test r12, r12
	jz .Lreset_done
	mov r13, qword ptr [r12]
	mov rsi, qword ptr [r12 + 8]
	mov rdi, r12
	call sys_munmap
	test rax, rax
	jns .Lreset_next
	test r14, r14
	jnz .Lreset_next
	mov r14, rax
.Lreset_next:
	mov r12, r13
	jmp .Lreset_loop
.Lreset_done:
	mov dword ptr [rip + .Lheap_lock], 0
	mov rax, r14
	pop r14
	pop r13
	pop r12
	ret
	.size heap_reset, . - heap_reset

	.section .note.GNU-stack,"",@progbits
