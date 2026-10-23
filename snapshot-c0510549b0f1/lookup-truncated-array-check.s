	.intel_syntax noprefix
	.globl _start

	.section .rodata
fixture_path:
	.asciz "/home/nate/codex/asm-port/recipe-predict/snapshot-c0510549b0f1/results/truncated-array.gguf"
lookup_key:
	.asciz "test.array"

	.text
_start:
	lea rdi, [rip + fixture_path]
	call file_map
	test rax, rax
	js .fail
	mov r12, rax
	mov r13, rdx
	mov rdi, r12
	mov rsi, r13
	lea rdx, [rip + lookup_key]
	call gguf_meta_lookup
	cmp rax, -22
	je .expected_error
	mov rbx, r12
	add rbx, r13
	cmp rax, rbx
	je .end_pointer
	mov r14d, 43
	jmp .unmap
.end_pointer:
	mov r14d, 42
	jmp .unmap
.expected_error:
	mov r14d, 0
.unmap:
	mov rdi, r12
	mov rsi, r13
	call file_unmap
	mov edi, r14d
	jmp .exit
.fail:
	mov edi, 44
.exit:
	mov eax, 60
	syscall
