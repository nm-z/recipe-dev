	.intel_syntax noprefix
	.include "tests/test.inc"
	.section .rodata
.Lcases:
	.long 10,80,0x00000000
	.long 11,108,0x43000000
	.long 16,0,0x3f800000
	.long 17,0,0x3f800000
	.long 18,0,0x3f800000
	.long 19,0,0xbf600000
	.long 21,0,0x3f800000
	.long 22,0,0x3f800000
	.long 23,0,0x457e0000
	.long 29,0,0xbf600000
.Llabel: .asciz "additional GGUF layouts and model F32 decode boundaries"
.Loracle: .asciz "retained native independent IQ oracle"
.Lpass: .asciz "qwen35 CPU decode fixture: ten additional layouts and retained independent IQ1/IQ2 oracle rows passed"
.Liq1_weights: .asciz "tests/fixtures/m04/iq1-general/weights.bin"
.Liq2_weights: .asciz "tests/fixtures/iq2-recipe/general/weights.bin"
	.bss
	.balign 8
.Lblock: .zero 256
.Lrow: .zero 1024
	.text
	.globl main
main:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	lea rbx, [rip + .Lcases]
	mov r12d, 10
.Lcase:
	lea rdi, [rip + .Lblock]
	xor eax, eax
	mov ecx, 32
	rep stosq
	mov eax, [rbx + 4]
	lea rdx, [rip + .Lblock]
	mov word ptr [rdx + rax], 0x3c00
	cmp dword ptr [rbx], 29
	jne .Ldecode
	mov word ptr [rdx], 0
	mov rax, 0x3000c00000000000
	mov [rdx + 48], rax
.Ldecode:
	lea rdi, [rip + .Lrow]
	lea rsi, [rip + .Lblock]
	mov edx, 256
	mov ecx, [rbx]
	call qwen35_row_decode
	ZERO .Llabel
	xor ebp, ebp
.Llane:
	lea rax, [rip + .Lrow]
	mov edi, [rax + rbp*4]
	mov esi, [rbx + 8]
	lea rdx, [rip + .Llabel]
	call test_equal
	inc ebp
	cmp ebp, 256
	jb .Llane
	add rbx, 12
	dec r12d
	jnz .Lcase
	# Reuse the independent native packed-row oracle on nonzero/sign-bearing
	# IQ fixtures. This runs no archived reference executable or GPU code.
	lea rdi, [rip + .Liq1_weights]
	mov r14d, 19
	call .Lcompare_oracle
	lea rdi, [rip + .Liq2_weights]
	mov r14d, 16
	call .Lcompare_oracle
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
.Lcompare_oracle:
	sub rsp, 8
	call test_load
	mov r13, rax
	lea rdi, [rip + .Lrow]
	mov rsi, r13
	mov edx, 256
	mov ecx, r14d
	call qwen35_row_decode
	ZERO .Loracle
	xor ebp, ebp
.Loracle_lane:
	mov edi, r14d
	mov rsi, r13
	mov edx, ebp
	call oracle_value
	movd edi, xmm0
	lea rax, [rip + .Lrow]
	mov esi, [rax + rbp*4]
	lea rdx, [rip + .Loracle]
	call test_equal
	inc ebp
	cmp ebp, 256
	jb .Loracle_lane
	mov rdi, r13
	call free@PLT
	add rsp, 8
	ret
	.section .note.GNU-stack,"",@progbits
