	.intel_syntax noprefix
	.globl _start

	.section .rodata
version:
	.ascii "recipe-asm 0.0.0\n"
	.set version_length, . - version
run_command:
	.asciz "run"
bpe_command:
	.asciz "tokenize"
cpu_command:
	.asciz "cpu"

	.text
_start:
	mov r12, qword ptr [rsp]
	lea r13, [rsp + 8]
	mov rdi, rsp
	and rsp, -16
	xor ebp, ebp
	cld
	call args_init
	cmp r12, 2
	jb .train_not_command
	mov rdi, qword ptr [r13 + 8]
	lea rsi, [rip + run_command]
	xor ecx, ecx
.train_compare:
	mov al, byte ptr [rdi + rcx]
	cmp al, byte ptr [rsi + rcx]
	jne .train_not_command
	test al, al
	jz .train_run
	inc rcx
	jmp .train_compare
.train_run:
	lea rdi, [r13 + 16]
	lea rsi, [r12 - 2]
	call train_main
	mov ebx, eax
	xor edi, edi
	call fflush@PLT
	mov edi, ebx
	call sys_exit_group
.train_not_command:
	cmp r12, 2
	jb .cpu_not_command
	mov rdi, [r13 + 8]
	lea rsi, [rip + cpu_command]
	call args_equal
	test eax, eax
	jz .cpu_not_command
	lea rdi, [r13 + 16]
	lea rsi, [r12 - 2]
	call cpu_main
	mov ebx, eax
	xor edi, edi
	call fflush@PLT
	mov edi, ebx
	call sys_exit_group
.cpu_not_command:
	cmp r12, 2
	jb .bpe_not_command
	mov rdi, qword ptr [r13 + 8]
	lea rsi, [rip + bpe_command]
	xor ecx, ecx
.bpe_command_compare:
	mov al, byte ptr [rdi + rcx]
	cmp al, byte ptr [rsi + rcx]
	jne .bpe_not_command
	test al, al
	jz .bpe_command_run
	inc rcx
	jmp .bpe_command_compare
.bpe_command_run:
	lea rdi, [r13 + 16]
	lea rsi, [r12 - 2]
	call bpe_main
	mov edi, eax
	call sys_exit_group
.bpe_not_command:
	lea rdi, [rip + version]
	mov esi, version_length
	call args_dispatch
	mov edi, eax
	call sys_exit_group
