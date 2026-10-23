	.intel_syntax noprefix
	.include "tests/test.inc"
	.section .rodata
.Lprompt: .asciz "tests/fixtures/qwen35-multidie/prompt.ids"
.Lexpected: .asciz "tests/fixtures/qwen35-multidie/expected.ids"
.Lparse: .asciz "archived token fixture parses without folding"
.Lcount: .asciz "exact archived token counts"
.Lrange: .asciz "archived token vocabulary bounds"
.Lpass: .asciz "qwen35 archived fixture: 40 raw prompt IDs and exactly 32 generated IDs load; this is reference preparation, not model execution"
	.text
	.globl main
main:
	push rbx
	push r12
	push r13
	lea rdi, [rip + .Lprompt]
	call token_ids_load
	mov r12, rdx
	mov r13, rcx
	ZERO .Lparse
	mov rax, r13
	EXPECT 40, .Lcount
	call .Lcheck_range
	mov rdi, r12
	call heap_free
	lea rdi, [rip + .Lexpected]
	call token_ids_load
	mov r12, rdx
	mov r13, rcx
	ZERO .Lparse
	mov rax, r13
	EXPECT 32, .Lcount
	call .Lcheck_range
	mov rdi, r12
	call heap_free
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	pop r13
	pop r12
	pop rbx
	ret
.Lcheck_range:
	sub rsp, 8
	xor ebx, ebx
1:
	mov edi, [r12 + rbx*4]
	cmp edi, 248320
	jb 2f
	mov esi, 248319
	lea rdx, [rip + .Lrange]
	call test_fail
2:
	inc ebx
	cmp rbx, r13
	jb 1b
	add rsp, 8
	ret
	.section .note.GNU-stack,"",@progbits
