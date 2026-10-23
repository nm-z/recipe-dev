	.intel_syntax noprefix
	.include "tests/test.inc"
	.section .rodata
.Ltypes: .long 0,8,10,11,12,16,17,18,19,21,22,23,29
.Lname: .asciz "qwen35_matvec"
.Llabel: .asciz "native packed kernel emission"
.Lpass: .asciz "qwen35 static kernel fixture: all 13 model formats emit bounded native PTX; no driver calls"
	.bss
	.balign 8
.Ltext: .zero 65536
.Lguard: .quad 0
	.text
	.globl main
main:
	push rbx
	xor ebx, ebx
.Ltype:
	mov qword ptr [rip + .Lguard], 0x12345678
	lea rdi, [rip + .Ltext]
	mov esi, 52
	lea rax, [rip + .Ltypes]
	mov edx, [rax + rbx*4]
	lea rcx, [rip + .Lname]
	call qwen35_emit_matvec
	test rax, rax
	jle .Lbad
	cmp rax, 65536
	jae .Lbad
	lea rdx, [rip + .Ltext]
	movzx eax, byte ptr [rdx + rax]
	ZERO .Llabel
	mov rax, [rip + .Lguard]
	EXPECT 0x12345678, .Llabel
	inc ebx
	cmp ebx, 13
	jb .Ltype
	lea rdi, [rip + .Ltext]
	mov esi, 52
	mov edx, 255
	lea rcx, [rip + .Lname]
	call qwen35_emit_matvec
	EXPECT -95, .Llabel
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	pop rbx
	ret
.Lbad:
	mov rdi, rax
	mov esi, 1
	lea rdx, [rip + .Llabel]
	call test_fail
	.section .note.GNU-stack,"",@progbits
