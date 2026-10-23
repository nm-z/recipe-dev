	.intel_syntax noprefix
	.globl _start

	.section .rodata
fixture_path:
	.asciz "/home/nate/codex/asm-port/recipe-predict/snapshot-7b1c510aef0c/results/truncated-array.gguf"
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
	mov r15, rax
	mov rdi, rax
	call fmt_i64
	call fmt_newline
	mov rax, r15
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
