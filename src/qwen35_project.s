	.intel_syntax noprefix
	.include "src/qwen35_run.inc"
	.text
# qwen35_project(placement, tensor, input_f32, output_f32) -> status.
# All model contractions use their bound native packed kernels and die slices.
# Upload/download boundaries carry the model F32 operands of native scalar ops.
	.globl qwen35_project
	.type qwen35_project,@function
qwen35_project:
	push rbx
	push r12
	push r13
	push r14
	push r15
	test rdi, rdi
	jz .Lproject_bad
	cmp dword ptr [rdi + P35_READY], 1
	jne .Lproject_bad
	mov rbx, [rdi + E35_MATRICES]
	mov rax, [rdi + E35_COUNT]
	mov r12, rsi
	mov r13, rdx
	mov r14, rcx
.Lfind:
	test rax, rax
	jz .Lproject_bad
	cmp [rbx + M35_TENSOR], r12
	je .Lfound
	add rbx, M35_SIZE
	dec rax
	jmp .Lfind
.Lfound:
	mov r15, [rbx + M35_HOME]
	mov rdi, r15
	call qplace_wait
	test eax, eax
	jnz .Lproject_done
	mov rdi, [r15 + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lproject_done
	mov rdi, [rbx + M35_INPUT]
	mov rsi, r13
	mov rax, [r12 + QT_DIMS]
	mov rdx, [rax]
	shl rdx, 2
	call cuda_upload
	test eax, eax
	jnz .Lproject_done
	mov rdi, r15
	call qplace_record
	test eax, eax
	jnz .Lproject_done
	mov rdi, [rbx + M35_SLICES]
	mov rsi, [rbx + M35_COUNT]
	mov rdx, r15
	mov rcx, [rbx + M35_INPUT]
	mov r8, [rbx + M35_OUTPUT]
	call qplace_matvec
	test eax, eax
	jnz .Lproject_done
	mov rdi, [r15 + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lproject_done
	mov rdi, r14
	mov rsi, [rbx + M35_OUTPUT]
	mov rax, [r12 + QT_DIMS]
	mov rdx, [rax + 8]
	shl rdx, 2
	call cuda_download
	jmp .Lproject_done
.Lproject_bad:
	mov eax, -22
.Lproject_done:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen35_project,.-qwen35_project
	.section .note.GNU-stack,"",@progbits
