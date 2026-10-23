	.intel_syntax noprefix
	.include "src/placement.inc"
	.text
# All source columns go to every participating die. Complete output rows return
# to their original offsets. No reduction across dies changes F32 arithmetic.
	.globl qplace_matvec
	.type qplace_matvec,@function
qplace_matvec:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 160
	mov rbx, rdi
	mov r12, rsi
	mov r13, rdx
	mov r14, rcx
	mov r15, r8
	mov [rsp + 128], rdi
	mov [rsp + 136], rsi
	test r12, r12
	jz .Lmv_bad
	cmp r12, 4
	ja .Lmv_bad
	# Check the entire partition before copying or launching any slice.
	xor r9d, r9d
	mov r10d, [rbx + PS_COLS]
	test r10d, r10d
	jz .Lmv_bad
.Lmv_shape:
	cmp [rbx + PS_FIRST], r9d
	jne .Lmv_bad
	mov eax, [rbx + PS_ROWS]
	test eax, eax
	jz .Lmv_bad
	add r9d, eax
	jc .Lmv_bad
	cmp [rbx + PS_COLS], r10d
	jne .Lmv_bad
	cmp qword ptr [rbx + PS_DIE], 0
	je .Lmv_bad
	mov rax, [rbx + PS_DIE]
	cmp dword ptr [rax + PD_STARTED], 1
	jne .Lmv_bad
	cmp qword ptr [rbx + PS_FUNCTION], 0
	je .Lmv_bad
	cmp qword ptr [rbx + PS_WEIGHTS], 0
	je .Lmv_bad
	cmp qword ptr [rbx + PS_INPUT], 0
	je .Lmv_bad
	cmp qword ptr [rbx + PS_OUTPUT], 0
	je .Lmv_bad
	cmp dword ptr [rbx + PS_THREADS], 0
	je .Lmv_bad
	cmp dword ptr [rbx + PS_THREADS], 1024
	ja .Lmv_bad
	cmp dword ptr [rbx + PS_GRID], 0
	je .Lmv_bad
	# Each die has one completion worker and one slice of this tensor.
	mov rax, [rsp + 128]
.Lmv_unique:
	cmp rax, rbx
	je .Lmv_shape_next
	mov rcx, [rax + PS_DIE]
	cmp rcx, [rbx + PS_DIE]
	je .Lmv_bad
	add rax, PS_SIZE
	jmp .Lmv_unique
.Lmv_shape_next:
	add rbx, PS_SIZE
	dec r12
	jnz .Lmv_shape
	mov rbx, [rsp + 128]
	mov r12, [rsp + 136]
	# Establish both input and output directions before launching any work.
.Lmv_enable:
	mov rdi, [rbx + PS_DIE]
	mov rsi, r13
	call qplace_peer_enable
	test eax, eax
	jnz .Lmv_return
	mov rdi, r13
	mov rsi, [rbx + PS_DIE]
	call qplace_peer_enable
	test eax, eax
	jnz .Lmv_return
	add rbx, PS_SIZE
	dec r12
	jnz .Lmv_enable
	mov rbx, [rsp + 128]
	mov r12, [rsp + 136]
	mov rdi, r13
	call qplace_wait
	test eax, eax
	jnz .Lmv_return
.Lmv_launch:
	mov rdi, [rbx + PS_DIE]
	mov rsi, [rbx + PS_INPUT]
	mov rdx, r13
	mov rcx, r14
	mov r8d, [rbx + PS_COLS]
	shl r8, 2
	call qplace_peer
	test eax, eax
	jnz .Lmv_drain
	mov rdi, [rbx + PS_DIE]
	call qplace_wait
	test eax, eax
	jnz .Lmv_drain
	mov rax, [rbx + PS_DIE]
	mov rdi, [rax + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lmv_drain
	# Five-parameter ABI shared by the existing native matvec emitters.
	mov rax, [rbx + PS_WEIGHTS]
	mov [rsp + 48], rax
	mov rax, [rbx + PS_INPUT]
	mov [rsp + 56], rax
	mov rax, [rbx + PS_OUTPUT]
	mov [rsp + 64], rax
	mov eax, [rbx + PS_ROWS]
	mov [rsp + 72], eax
	mov eax, [rbx + PS_COLS]
	mov [rsp + 76], eax
	lea rax, [rsp + 48]
	mov [rsp + 80], rax
	lea rax, [rsp + 56]
	mov [rsp + 88], rax
	lea rax, [rsp + 64]
	mov [rsp + 96], rax
	lea rax, [rsp + 72]
	mov [rsp + 104], rax
	lea rax, [rsp + 76]
	mov [rsp + 112], rax
	# Stack arguments: blockZ, shared bytes, stream, params, extra.
	mov qword ptr [rsp], 1
	mov qword ptr [rsp + 8], 0
	mov rax, [rbx + PS_DIE]
	mov rax, [rax + PD_STREAM]
	mov [rsp + 16], rax
	lea rax, [rsp + 80]
	mov [rsp + 24], rax
	mov qword ptr [rsp + 32], 0
	mov rdi, [rbx + PS_FUNCTION]
	mov esi, [rbx + PS_GRID]
	mov edx, 1
	mov ecx, 1
	mov r8d, [rbx + PS_THREADS]
	mov r9d, 1
	call [rip + cu + F_CU_LAUNCH]
	test eax, eax
	jnz .Lmv_drain
	mov rdi, [rbx + PS_DIE]
	call qplace_record
	test eax, eax
	jnz .Lmv_drain
	add rbx, PS_SIZE
	dec r12
	jnz .Lmv_launch
	mov rbx, [rsp + 128]
	mov r12, [rsp + 136]
.Lmv_gather:
	mov rdi, r13
	mov esi, [rbx + PS_FIRST]
	lea rsi, [r15 + rsi*4]
	mov rdx, [rbx + PS_DIE]
	mov rcx, [rbx + PS_OUTPUT]
	mov r8d, [rbx + PS_ROWS]
	shl r8, 2
	call qplace_peer
	test eax, eax
	jnz .Lmv_drain
	add rbx, PS_SIZE
	dec r12
	jnz .Lmv_gather
	mov rdi, r13
	call qplace_wait
	jmp .Lmv_return
.Lmv_drain:
	# Preserve the failure and drain submitted work before buffers can be freed.
	mov [rsp + 144], eax
	mov rbx, [rsp + 128]
	mov r12, [rsp + 136]
.Lmv_drain_slice:
	mov rdi, [rbx + PS_DIE]
	call qplace_wait
	mov rax, [rbx + PS_DIE]
	mov rdi, [rax + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lmv_drain_next
	mov rax, [rbx + PS_DIE]
	mov rdi, [rax + PD_STREAM]
	call [rip + cu + F_CU_STREAM_SYNC]
.Lmv_drain_next:
	add rbx, PS_SIZE
	dec r12
	jnz .Lmv_drain_slice
	mov eax, [rsp + 144]
	jmp .Lmv_return
.Lmv_bad:
	mov eax, -22
.Lmv_return:
	add rsp, 160
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qplace_matvec,.-qplace_matvec
	.section .note.GNU-stack,"",@progbits
