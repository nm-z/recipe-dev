	.intel_syntax noprefix
	.globl _start

	.text
_start:
	call cuda_check_add
	mov ebx, eax
	test eax, eax
	jnz 1f
	xor edi, edi
	call cuda_check_matvec
	mov ebx, eax
	test eax, eax
	jnz 1f
	mov edi, 1
	call cuda_check_matvec
	mov ebx, eax
1:
	xor edi, edi
	test ebx, ebx
	setnz dil
	mov eax, 231
	syscall
