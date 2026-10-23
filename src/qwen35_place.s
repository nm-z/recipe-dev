	.intel_syntax noprefix
	.include "src/qwen35_run.inc"
	.section .rodata
.Lkernel_name: .asciz "qwen35_matvec"
	.text
	.macro SAVE_ERROR
	test eax, eax
	jz 1f
	test r14d, r14d
	cmovz r14d, eax
1:
	.endm
# qwen35_unplace(plan) stops owned event workers before releasing owned device
# allocations. Contexts, streams, model mappings, and tensor bytes are borrowed.
# A failed device release retains the plan and that handle for explicit cleanup.
	.globl qwen35_unplace
	.type qwen35_unplace,@function
qwen35_unplace:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 24
	mov rbx, rdi
	xor r14d, r14d
	mov qword ptr [rsp], 0
	test rdi, rdi
	jz .Lunplace_done
	mov dword ptr [rbx + P35_READY], 0
	xor ebp, ebp
.Lunplace_worker:
	cmp ebp, [rbx + P35_STARTED]
	jae .Lunplace_weights
	mov rdi, [rbx + P35_DIES]
	imul rax, rbp, PD_SIZE
	add rdi, rax
	mov r15, rdi
	call qplace_die_stop
	SAVE_ERROR
	cmp dword ptr [r15 + PD_STARTED], 0
	je .Lunplace_worker_next
	mov qword ptr [rsp], 1
.Lunplace_worker_next:
	inc ebp
	jmp .Lunplace_worker
.Lunplace_weights:
	xor ebp, ebp
	cmp qword ptr [rbx + P35_DIES], 0
	je .Lunplace_cpu
.Lunplace_rank:
	cmp ebp, [rbx + P35_N]
	jae .Lunplace_cpu
	mov rax, [rbx + P35_DIES]
	imul rdx, rbp, PD_SIZE
	mov rdi, [rax + rdx + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	SAVE_ERROR
	test eax, eax
	jnz .Lunplace_rank_failed
	mov r12, [rbx + E35_MATRICES]
	mov r13, [rbx + E35_COUNT]
.Lunplace_matrix:
	test r13, r13
	jz .Lunplace_buffers
	mov r15, [r12 + M35_SLICES]
	mov rax, [r12 + M35_COUNT]
	mov [rsp + 8], rax
.Lunplace_slice:
	cmp [r15 + PS_RANK], ebp
	jne .Lunplace_slice_next
	mov rdi, [r15 + PS_WEIGHTS]
	test rdi, rdi
	jz .Lunplace_slice_next
	call cuda_free
	SAVE_ERROR
	test eax, eax
	jnz .Lunplace_slice_failed
	mov qword ptr [r15 + PS_WEIGHTS], 0
	jmp .Lunplace_slice_next
.Lunplace_slice_failed:
	mov qword ptr [rsp], 1
.Lunplace_slice_next:
	add r15, PS_SIZE
	dec qword ptr [rsp + 8]
	jnz .Lunplace_slice
	add r12, M35_SIZE
	dec r13
	jmp .Lunplace_matrix
.Lunplace_buffers:
	mov r15, [rbx + P35_BUFFERS]
	mov eax, ebp
	shl rax, 4
	add r15, rax
	mov r13d, 2
.Lunplace_buffer:
	mov rdi, [r15]
	test rdi, rdi
	jz .Lunplace_buffer_next
	call cuda_free
	SAVE_ERROR
	test eax, eax
	jnz .Lunplace_buffer_failed
	mov qword ptr [r15], 0
	jmp .Lunplace_buffer_next
.Lunplace_buffer_failed:
	mov qword ptr [rsp], 1
.Lunplace_buffer_next:
	add r15, 8
	dec r13d
	jnz .Lunplace_buffer
	mov r15, [rbx + P35_MODULES]
	imul rax, rbp, 31*16
	add r15, rax
	mov r13d, 31
.Lunplace_module:
	mov rdi, [r15]
	test rdi, rdi
	jz .Lunplace_module_next
	call cuda_unload
	SAVE_ERROR
	test eax, eax
	jnz .Lunplace_module_failed
	mov qword ptr [r15], 0
	mov qword ptr [r15 + 8], 0
	jmp .Lunplace_module_next
.Lunplace_module_failed:
	mov qword ptr [rsp], 1
.Lunplace_module_next:
	add r15, 16
	dec r13d
	jnz .Lunplace_module
	jmp .Lunplace_rank_next
.Lunplace_rank_failed:
	mov qword ptr [rsp], 1
.Lunplace_rank_next:
	inc ebp
	jmp .Lunplace_rank
.Lunplace_cpu:
	cmp qword ptr [rsp], 0
	jne .Lunplace_done
	# Every remaining field below is owned machine RAM, never a borrowed model.
	mov rdi, [rbx + E35_MATRICES]
	call heap_free
	mov rdi, [rbx + P35_VIEWS]
	call heap_free
	mov rdi, [rbx + P35_SLICES]
	call heap_free
	mov rdi, [rbx + P35_MODULES]
	call heap_free
	mov rdi, [rbx + P35_BUFFERS]
	call heap_free
	mov rdi, [rbx + P35_RANK_BYTES]
	call heap_free
	mov rdi, rbx
	call heap_free
.Lunplace_done:
	mov eax, r14d
	add rsp, 24
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_unplace,.-qwen35_unplace
# qwen35_upload(plan, approved_die_records, launch_reserve_bytes) -> status.
# The gate owner must establish UUID mapping, ordered locks, actual device
# locks, and allocation exclusion before this call. This function opens no
# context and cannot authorize hardware use. No caller invokes it during hold.
	.globl qwen35_upload
	.type qwen35_upload,@function
qwen35_upload:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 72
	mov rbx, rdi
	mov r12, rsi
	mov [rsp + 40], rdx
	mov qword ptr [rsp + 48], 0
	cmp dword ptr [rbx + P35_READY], 0
	jne .Lupload_busy
	cmp qword ptr [rbx + P35_DIES], 0
	jne .Lupload_busy
	test rdx, rdx
	jz .Lupload_bad
	xor ebp, ebp
.Lupload_budget:
	imul rax, rbp, PD_SIZE
	lea r15, [r12 + rax]
	cmp qword ptr [r15 + PD_CONTEXT], 0
	je .Lupload_bad
	cmp dword ptr [r15 + PD_STARTED], 0
	jne .Lupload_busy
	mov rdi, [r15 + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lupload_done
	mov rdi, rsp
	lea rsi, [rsp + 8]
	call [rip + cu + F_CU_MEM_INFO]
	test eax, eax
	jnz .Lupload_done
	mov rax, [rsp]
	sub rax, [rsp + 40]
	jc .Lupload_capacity
	mov rdx, rax
	shr rdx, 6
	sub rax, rdx
	mov rdx, [rbx + P35_RANK_BYTES]
	mov rdx, [rdx + rbp*8]
	add rdx, [rbx + P35_INPUT_BYTES]
	jc .Lupload_capacity
	add rdx, [rbx + P35_OUTPUT_BYTES]
	jc .Lupload_capacity
	cmp rdx, rax
	ja .Lupload_capacity
	inc ebp
	cmp ebp, [rbx + P35_N]
	jb .Lupload_budget
	mov [rbx + P35_DIES], r12
	mov rax, [rsp + 40]
	mov [rbx + P35_RESERVE], rax
	mov edi, 65536
	call heap_alloc
	test rax, rax
	js .Lupload_done
	mov [rsp + 48], rax
	xor ebp, ebp
.Lupload_rank:
	imul rax, rbp, PD_SIZE
	lea r15, [r12 + rax]
	mov rdi, r15
	mov rsi, [r15 + PD_CONTEXT]
	mov rdx, [r15 + PD_STREAM]
	call qplace_die_start
	test eax, eax
	jnz .Lupload_error
	inc dword ptr [rbx + P35_STARTED]
	mov rdi, [r15 + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lupload_error
	mov r14, [rbx + P35_BUFFERS]
	mov eax, ebp
	shl rax, 4
	add r14, rax
	mov rdi, r14
	mov rsi, [rbx + P35_INPUT_BYTES]
	call cuda_alloc
	test eax, eax
	jnz .Lupload_error
	lea rdi, [r14 + 8]
	mov rsi, [rbx + P35_OUTPUT_BYTES]
	call cuda_alloc
	test eax, eax
	jnz .Lupload_error
	inc ebp
	cmp ebp, [rbx + P35_N]
	jb .Lupload_rank
	mov qword ptr [rsp + 32], 0
	mov r13, [rbx + E35_MATRICES]
.Lupload_matrix:
	xor ebp, ebp
	mov r14, [r13 + M35_SLICES]
.Lupload_slice:
	mov eax, [r14 + PS_RANK]
	imul rax, rax, PD_SIZE
	lea r15, [r12 + rax]
	mov [r14 + PS_DIE], r15
	mov rdi, [r15 + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lupload_error
	mov eax, [r14 + PS_RANK]
	shl rax, 4
	add rax, [rbx + P35_BUFFERS]
	mov rdx, [rax]
	mov [r14 + PS_INPUT], rdx
	mov rdx, [rax + 8]
	mov [r14 + PS_OUTPUT], rdx
	test ebp, ebp
	jnz .Lupload_module
	mov [r13 + M35_HOME], r15
	mov rdx, [rax]
	mov [r13 + M35_INPUT], rdx
	mov rdx, [rax + 8]
	mov [r13 + M35_OUTPUT], rdx
.Lupload_module:
	mov rax, [r13 + M35_TENSOR]
	mov eax, [rax + QT_TYPE]
	mov [rsp + 24], eax
	mov edx, [r14 + PS_RANK]
	imul edx, edx, 31
	add eax, edx
	shl rax, 4
	add rax, [rbx + P35_MODULES]
	mov [rsp + 16], rax
	cmp qword ptr [rax], 0
	jne .Lupload_module_ready
	mov rdi, rsp
	call [rip + cu + F_CU_CTX_DEVICE]
	test eax, eax
	jnz .Lupload_error
	lea rdi, [rsp + 4]
	mov esi, 75
	mov edx, [rsp]
	call [rip + cu + F_CU_ATTRIBUTE]
	test eax, eax
	jnz .Lupload_error
	lea rdi, [rsp + 8]
	mov esi, 76
	mov edx, [rsp]
	call [rip + cu + F_CU_ATTRIBUTE]
	test eax, eax
	jnz .Lupload_error
	mov esi, [rsp + 4]
	imul esi, esi, 10
	add esi, [rsp + 8]
	mov rdi, [rsp + 48]
	mov edx, [rsp + 24]
	lea rcx, [rip + .Lkernel_name]
	call qwen35_emit_matvec
	test rax, rax
	js .Lupload_error
	mov rdi, [rsp + 16]
	mov rsi, [rsp + 48]
	lea rdx, [rip + .Lkernel_name]
	call cuda_compile
	test eax, eax
	jnz .Lupload_error
.Lupload_module_ready:
	mov rax, [rsp + 16]
	mov rax, [rax + 8]
	mov [r14 + PS_FUNCTION], rax
	mov rax, [rsp + 32]
	mov edx, [rbx + P35_N]
	imul rax, rdx
	add rax, rbp
	imul rax, rax, Q35_VIEW_SIZE
	add rax, [rbx + P35_VIEWS]
	mov [rsp + 56], rax
	lea rdi, [r14 + PS_WEIGHTS]
	mov rsi, [rax + QT_BYTES]
	call cuda_alloc
	test eax, eax
	jnz .Lupload_error
	mov rax, [rsp + 56]
	mov rdi, [r14 + PS_WEIGHTS]
	mov rsi, [rax + QT_CPU]
	mov rdx, [rax + QT_BYTES]
	call cuda_upload
	test eax, eax
	jnz .Lupload_error
	add r14, PS_SIZE
	inc ebp
	cmp rbp, [r13 + M35_COUNT]
	jb .Lupload_slice
	add r13, M35_SIZE
	inc qword ptr [rsp + 32]
	mov rax, [rsp + 32]
	cmp rax, [rbx + E35_COUNT]
	jb .Lupload_matrix
	mov dword ptr [rbx + P35_READY], 1
	xor eax, eax
	jmp .Lupload_free_text
.Lupload_error:
	movsxd rax, eax
.Lupload_free_text:
	mov [rsp + 64], rax
	mov rdi, [rsp + 48]
	call heap_free
	mov rax, [rsp + 64]
	jmp .Lupload_done
.Lupload_capacity:
	mov rax, -12
	jmp .Lupload_done
.Lupload_bad:
	mov rax, -22
	jmp .Lupload_done
.Lupload_busy:
	mov rax, -16
.Lupload_done:
	add rsp, 72
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_upload,.-qwen35_upload
	.section .note.GNU-stack,"",@progbits
