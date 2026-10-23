	.intel_syntax noprefix
	.include "src/qwen35_run.inc"
	.section .rodata
.Lslots: .long 2,3,4,5,6,7,8,13,14,15,16,19
	.text
	.globl qwen35_plan
	.type qwen35_plan,@function
qwen35_plan:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 104
	mov [rsp + 32], rdi
	mov [rsp + 40], esi
	mov [rsp + 44], edx
	mov [rsp + 48], rcx
	mov [rsp + 56], r8
	mov qword ptr [r8], 0
	test esi, esi
	jz .Lplan_bad
	cmp esi, 4
	ja .Lplan_bad
	cmp edx, 1
	ja .Lplan_bad
	mov eax, [rdi + Q35_CONFIG + C35_LAYERS]
	lea eax, [rax*2 + 2]
	mov [rsp + 64], eax
	test edx, edx
	jnz .Lplan_counts_done
	test rcx, rcx
	jz .Lplan_balanced
	xor eax, eax
	xor edx, edx
.Lplan_count:
	add eax, [rcx + rdx*4]
	jc .Lplan_bad
	inc edx
	cmp edx, esi
	jb .Lplan_count
	cmp eax, [rsp + 64]
	jne .Lplan_bad
	jmp .Lplan_counts_done
.Lplan_balanced:
	mov eax, [rsp + 64]
	xor edx, edx
	div esi
	xor ecx, ecx
.Lplan_balance_count:
	mov r9d, eax
	cmp ecx, edx
	jae .Lplan_balance_store
	inc r9d
.Lplan_balance_store:
	mov [rsp + rcx*4], r9d
	inc ecx
	cmp ecx, esi
	jb .Lplan_balance_count
	lea rax, [rsp]
	mov [rsp + 48], rax
.Lplan_counts_done:
	mov edi, P35_SIZE
	call heap_alloc
	test rax, rax
	js .Lplan_done
	mov rbx, rax
	mov rdi, rax
	xor eax, eax
	mov ecx, P35_SIZE/8
	rep stosq
	mov rax, [rsp + 32]
	mov [rbx + P35_MODEL], rax
	mov eax, [rsp + 40]
	mov [rbx + P35_N], eax
	mov eax, [rsp + 44]
	mov [rbx + P35_MODE], eax
	mov rax, [rsp + 32]
	mov eax, [rax + Q35_CONFIG + C35_LAYERS]
	imul rax, rax, 12
	inc rax
	mov [rsp + 72], rax
	imul rdi, rax, M35_SIZE
	call .Lplan_alloc_zero
	test rax, rax
	js .Lplan_fail
	mov [rbx + E35_MATRICES], rax
	mov rdi, [rsp + 72]
	mov eax, [rbx + P35_N]
	imul rdi, rax
	imul rdi, rdi, PS_SIZE
	call .Lplan_alloc_zero
	test rax, rax
	js .Lplan_fail
	mov [rbx + P35_SLICES], rax
	mov rdi, [rsp + 72]
	mov eax, [rbx + P35_N]
	imul rdi, rax
	imul rdi, rdi, Q35_VIEW_SIZE
	call .Lplan_alloc_zero
	test rax, rax
	js .Lplan_fail
	mov [rbx + P35_VIEWS], rax
	mov edi, [rbx + P35_N]
	imul rdi, rdi, 31*16
	call .Lplan_alloc_zero
	test rax, rax
	js .Lplan_fail
	mov [rbx + P35_MODULES], rax
	mov edi, [rbx + P35_N]
	shl rdi, 4
	call .Lplan_alloc_zero
	test rax, rax
	js .Lplan_fail
	mov [rbx + P35_BUFFERS], rax
	mov edi, [rbx + P35_N]
	shl rdi, 3
	call .Lplan_alloc_zero
	test rax, rax
	js .Lplan_fail
	mov [rbx + P35_RANK_BYTES], rax
	xor ebp, ebp
.Lplan_layer:
	xor r12d, r12d
.Lplan_slot:
	lea rax, [rip + .Lslots]
	mov r14d, [rax + r12*4]
	mov rax, [rbx + P35_MODEL]
	mov r13, [rax + Q35_BLOCKS]
	imul rax, rbp, B35_SIZE
	add r13, rax
	imul rax, r14, QT_SIZE
	add r13, rax
	cmp qword ptr [r13 + QT_CPU], 0
	je .Lplan_next_slot
	lea r15d, [rbp*2 + 1]
	cmp r14d, 4
	ja .Lplan_append_slot
	inc r15d
.Lplan_append_slot:
	call .Lplan_matrix
	test rax, rax
	jnz .Lplan_fail
.Lplan_next_slot:
	inc r12d
	cmp r12d, 12
	jb .Lplan_slot
	inc ebp
	mov rax, [rbx + P35_MODEL]
	cmp ebp, [rax + Q35_CONFIG + C35_LAYERS]
	jb .Lplan_layer
	mov r13, [rbx + P35_MODEL]
	mov eax, [r13 + Q35_CONFIG + C35_LAYERS]
	lea r15d, [rax*2 + 1]
	add r13, Q35_OUTPUT
	call .Lplan_matrix
	test rax, rax
	jnz .Lplan_fail
	mov rax, [rsp + 56]
	mov [rax], rbx
	xor eax, eax
	jmp .Lplan_done
.Lplan_bad:
	mov rax, -22
	jmp .Lplan_done
.Lplan_fail:
	mov [rsp + 88], rax
	mov rdi, rbx
	call qwen35_unplace
	mov rax, [rsp + 88]
.Lplan_done:
	add rsp, 104
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_plan,.-qwen35_plan
.Lplan_alloc_zero:
	push rbx
	mov rbx, rdi
	call heap_alloc
	test rax, rax
	js .Lplan_alloc_done
	mov rdx, rax
	mov rdi, rax
	mov rcx, rbx
	xor eax, eax
	rep stosb
	mov rax, rdx
.Lplan_alloc_done:
	pop rbx
	ret
# Append r13's tensor; r15d is its model block. The owner counts are in the
# caller's stack, so the matrix helper receives that frame explicitly below.
.Lplan_matrix:
	push rbp
	push r12
	push r14
	push r15
	sub rsp, 40
	lea rax, [rsp + 80]
	mov [rsp + 24], rax
	mov rax, [rbx + E35_COUNT]
	imul rdx, rax, M35_SIZE
	add rdx, [rbx + E35_MATRICES]
	mov r14, rdx
	mov [r14 + M35_TENSOR], r13
	mov edx, [rbx + P35_N]
	imul rax, rdx
	imul rdx, rax, PS_SIZE
	add rdx, [rbx + P35_SLICES]
	mov [r14 + M35_SLICES], rdx
	imul rax, rax, Q35_VIEW_SIZE
	add rax, [rbx + P35_VIEWS]
	mov [rsp + 16], rax
	mov rax, [r13 + QT_DIMS]
	mov rax, [rax + 8]
	mov [rsp + 8], eax
	mov ecx, [rbx + P35_N]
	cmp eax, ecx
	cmovb ecx, eax
	cmp dword ptr [rbx + P35_MODE], 0
	jne .Lmatrix_tensor
	mov ecx, 1
	xor r12d, r12d
	mov rax, [rsp + 24]
	mov rax, [rax + 48]
.Lmatrix_owner:
	mov edx, [rax + r12*4]
	cmp r15d, edx
	jb .Lmatrix_owner_done
	sub r15d, edx
	inc r12d
	cmp r12d, [rbx + P35_N]
	jb .Lmatrix_owner
	mov rax, -22
	jmp .Lmatrix_done
.Lmatrix_tensor:
	xor r12d, r12d
.Lmatrix_owner_done:
	mov [r14 + M35_COUNT], rcx
	mov [rsp], ecx
	xor ebp, ebp
	xor r15d, r15d
.Lmatrix_slice:
	mov rdi, r13
	mov esi, r15d
	mov eax, [rsp + 8]
	xor edx, edx
	div dword ptr [rsp]
	cmp ebp, edx
	jae .Lmatrix_share
	inc eax
.Lmatrix_share:
	mov edx, eax
	mov [rsp + 4], edx
	mov rcx, [rsp + 16]
	call qwen35_rows
	test rax, rax
	jnz .Lmatrix_done
	mov rax, [r14 + M35_SLICES]
	mov edx, ebp
	shl rdx, 6
	add rax, rdx
	mov [rax + PS_FIRST], r15d
	mov edx, [rsp + 4]
	mov [rax + PS_ROWS], edx
	add r15d, edx
	mov rdx, [r13 + QT_DIMS]
	mov edx, [rdx]
	mov [rax + PS_COLS], edx
	mov dword ptr [rax + PS_THREADS], 256
	mov edx, [rsp + 4]
	cmp dword ptr [r13 + QT_TYPE], 0
	je .Lmatrix_f32_grid
	cmp dword ptr [r13 + QT_TYPE], 14
	je .Lmatrix_q6_grid
	add rdx, 255
	shr rdx, 8
	jmp .Lmatrix_grid
.Lmatrix_f32_grid:
	add rdx, 7
	shr rdx, 3
	jmp .Lmatrix_grid
.Lmatrix_q6_grid:
	add rdx, 31
	shr rdx, 5
.Lmatrix_grid:
	mov [rax + PS_GRID], edx
	mov [rax + PS_RANK], r12d
	mov rax, [rsp + 16]
	mov rax, [rax + QT_BYTES]
	mov rdx, [rbx + P35_RANK_BYTES]
	add [rdx + r12*8], rax
	jc .Lmatrix_bad
	add qword ptr [rsp + 16], Q35_VIEW_SIZE
	inc ebp
	cmp dword ptr [rbx + P35_MODE], 0
	je .Lmatrix_rank_done
	inc r12d
.Lmatrix_rank_done:
	cmp ebp, [rsp]
	jb .Lmatrix_slice
	mov rax, [r13 + QT_DIMS]
	mov rdx, [rax]
	shl rdx, 2
	cmp rdx, [rbx + P35_INPUT_BYTES]
	cmovb rdx, [rbx + P35_INPUT_BYTES]
	mov [rbx + P35_INPUT_BYTES], rdx
	mov rdx, [rax + 8]
	shl rdx, 2
	cmp rdx, [rbx + P35_OUTPUT_BYTES]
	cmovb rdx, [rbx + P35_OUTPUT_BYTES]
	mov [rbx + P35_OUTPUT_BYTES], rdx
	inc qword ptr [rbx + E35_COUNT]
	xor eax, eax
	jmp .Lmatrix_done
.Lmatrix_bad:
	mov rax, -22
.Lmatrix_done:
	add rsp, 40
	pop r15
	pop r14
	pop r12
	pop rbp
	ret
	.section .note.GNU-stack,"",@progbits
