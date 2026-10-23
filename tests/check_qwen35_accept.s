	.intel_syntax noprefix
	.include "tests/test.inc"
	.include "src/qwen35_run.inc"
	.section .rodata
.Lprompt_path: .asciz "tests/fixtures/qwen35-multidie/prompt.ids"
.Lexpected_path: .asciz "tests/fixtures/qwen35-multidie/expected.ids"
.Lparse: .asciz "archived fixture loading"
.Lgate: .asciz "native acceptance boundary with an explicit CPU step stub"
.Lpass: .asciz "qwen35 acceptance CPU fixture: valid boundary, wrong IDs, wrong position, step failure, and wrong counts checked; no model/driver execution"
.Lmapping: .quad 0,851,0
	.data
.Lmodel:
	.quad .Lmapping,7266070528
	.long 64,5120,17408,24,4,262144,0x358637bd,0x4b189680
	.long 256,256,64,4,4,128,16,48,6144,248320
	.long 80,0
	.zero Q35_SIZE-96
.Lplacement:
	.quad 0,497
	.zero P35_N-16
	.long 2,1
	.zero P35_READY-32
	.long 1
	.zero P35_SIZE-P35_READY-4
.Lrun:
	.quad .Lmodel,.Lplacement,0
	.zero R35_SIZE-24
	.bss
	.balign 8
.Lprompt: .zero 8
.Lexpected: .zero 8
.Lactual: .zero 128
.Lfault: .zero 4
	.text
	.globl main
main:
	push rbx
	lea rdi, [rip + .Lprompt_path]
	call token_ids_load
	mov [rip + .Lprompt], rdx
	ZERO .Lparse
	lea rdi, [rip + .Lexpected_path]
	call token_ids_load
	mov [rip + .Lexpected], rdx
	ZERO .Lparse
	xor ebx, ebx
.Lcase:
	mov dword ptr [rip + .Lrun + R35_POSITION], 0
	mov dword ptr [rip + .Lrun + R35_NEXT], 0
	mov [rip + .Lfault], ebx
	lea rdi, [rip + .Lrun]
	mov rsi, [rip + .Lprompt]
	mov edx, 40
	cmp ebx, 4
	jne .Lcount_ready
	dec edx
.Lcount_ready:
	mov rcx, [rip + .Lexpected]
	mov r8d, 32
	lea r9, [rip + .Lactual]
	call qwen35_accept
	movsxd rax, eax
	xor esi, esi
	test ebx, ebx
	jz .Lcompare
	mov rsi, -84
	cmp ebx, 1
	je .Lcompare
	mov rsi, -74
	cmp ebx, 2
	je .Lcompare
	mov esi, 17
	cmp ebx, 3
	je .Lcompare
	mov rsi, -22
.Lcompare:
	mov rdi, rax
	lea rdx, [rip + .Lgate]
	call test_equal
	inc ebx
	cmp ebx, 5
	jb .Lcase
	mov rdi, [rip + .Lprompt]
	call heap_free
	mov rdi, [rip + .Lexpected]
	call heap_free
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	pop rbx
	ret
	.globl qwen35_step
qwen35_step:
	cmp dword ptr [rip + .Lfault], 3
	jne .Lstep
	cmp dword ptr [rdi + R35_POSITION], 3
	jne .Lstep
	mov eax, 17
	ret
.Lstep:
	inc dword ptr [rdi + R35_POSITION]
	test edx, edx
	jz .Lstep_done
	mov eax, [rdi + R35_POSITION]
	sub eax, 40
	mov rcx, [rip + .Lexpected]
	mov eax, [rcx + rax*4]
	cmp dword ptr [rip + .Lfault], 1
	jne .Lstep_id
	xor eax, 1
.Lstep_id:
	mov [rdi + R35_NEXT], eax
	cmp dword ptr [rip + .Lfault], 2
	jne .Lstep_done
	cmp dword ptr [rdi + R35_POSITION], 71
	jne .Lstep_done
	dec dword ptr [rdi + R35_POSITION]
.Lstep_done:
	xor eax, eax
	ret
	.section .note.GNU-stack,"",@progbits
