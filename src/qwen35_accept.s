	.intel_syntax noprefix
	.include "src/qwen35_run.inc"
	.section .rodata
.Larchived_config:
	.long 64,5120,17408,24,4,262144,0x358637bd,0x4b189680
	.long 256,256,64,4,4,128,16,48,6144,248320
	.text
# qwen35_accept(run, prompt, prompt_count, expected, expected_count, actual)
# checks the fixed archived 40-prompt/32-greedy/context-80 outcome. The placement
# owner provisions approved hardware and closes every resource after this call.
# This function does not provision a context, release a hold, or retry a run.
# Returns status in eax and the number of stored actual IDs in edx.
	.globl qwen35_accept
	.type qwen35_accept,@function
qwen35_accept:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 24
	mov r12, rdi
	mov r13, rsi
	mov r14, rcx
	mov r15, r9
	mov qword ptr [rsp], 0
	cmp edx, 40
	jne .Laccept_bad
	cmp r8d, 32
	jne .Laccept_bad
	cmp dword ptr [r12 + R35_POSITION], 0
	jne .Laccept_bad
	mov rdi, [r12 + R35_MODEL]
	call qwen35_accept_model
	test eax, eax
	jnz .Laccept_done
	mov rax, [r12 + R35_PLACE]
	cmp dword ptr [rax + P35_READY], 1
	jne .Laccept_bad
	cmp qword ptr [rax + E35_COUNT], 497
	jne .Laccept_bad
	cmp dword ptr [rax + P35_N], 2
	jb .Laccept_bad
	cmp dword ptr [rax + P35_N], 4
	ja .Laccept_bad
	xor ebp, ebp
	xor ebx, ebx
.Laccept_prefill:
	mov rdi, r12
	mov esi, [r13 + rbp*4]
	xor edx, edx
	cmp ebp, 39
	sete dl
	call qwen35_step
	test eax, eax
	jnz .Laccept_done
	inc ebp
	cmp ebp, 40
	jb .Laccept_prefill
	xor ebp, ebp
.Laccept_id:
	mov eax, [r12 + R35_NEXT]
	mov [r15 + rbp*4], eax
	inc qword ptr [rsp]
	cmp eax, [r14 + rbp*4]
	je .Laccept_next
	inc ebx
.Laccept_next:
	inc ebp
	cmp ebp, 32
	je .Laccept_position
	mov rdi, r12
	mov esi, eax
	mov edx, 1
	call qwen35_step
	test eax, eax
	jnz .Laccept_done
	jmp .Laccept_id
.Laccept_position:
	cmp dword ptr [r12 + R35_POSITION], 71
	jne .Laccept_position_bad
	test ebx, ebx
	jnz .Laccept_ids_bad
	xor eax, eax
	jmp .Laccept_done
.Laccept_bad:
	mov eax, -22
	jmp .Laccept_done
.Laccept_position_bad:
	mov eax, -74
	jmp .Laccept_done
.Laccept_ids_bad:
	mov eax, -84
.Laccept_done:
	mov edx, [rsp]
	add rsp, 24
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_accept,.-qwen35_accept
	.globl qwen35_accept_model
	.type qwen35_accept_model,@function
qwen35_accept_model:
	test rdi, rdi
	jz .Lmodel_bad
	mov rdx, 7266070528
	cmp [rdi + Q35_BYTES], rdx
	jne .Lmodel_bad
	cmp dword ptr [rdi + Q35_CAPACITY], 80
	jne .Lmodel_bad
	cmp dword ptr [rdi + Q35_CONFIG + C35_LAYERS], 64
	jne .Lmodel_bad
	cmp dword ptr [rdi + Q35_CONFIG + C35_WIDTH], 5120
	jne .Lmodel_bad
	cmp dword ptr [rdi + Q35_CONFIG + C35_VOCAB], 248320
	jne .Lmodel_bad
	mov rax, [rdi + Q35_MAP]
	cmp qword ptr [rax + 8], 851
	jne .Lmodel_bad
	sub rsp, 8
	add rdi, Q35_CONFIG
	lea rsi, [rip + .Larchived_config]
	mov edx, C35_SIZE
	call memcmp@PLT
	add rsp, 8
	test eax, eax
	jnz .Lmodel_bad
	xor eax, eax
	ret
.Lmodel_bad:
	mov eax, -22
	ret
	.size qwen35_accept_model,.-qwen35_accept_model
	.section .note.GNU-stack,"",@progbits
