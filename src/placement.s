	.intel_syntax noprefix
	.include "src/placement.inc"
	.text
# Futex waits tolerate interruptions and spurious wakes. Every unsuccessful
# condition check returns to a blocking native wait; no timer drives progress.
.Lwake:
	mov eax, 202
	mov esi, 129
	mov edx, 1
	xor r10d, r10d
	syscall
	ret
.Lwait_zero:
	mov eax, 202
	mov esi, 128
	xor edx, edx
	xor r10d, r10d
	syscall
	ret
	.globl qplace_die_start
	.type qplace_die_start,@function
qplace_die_start:
	push rbx
	mov rbx, rdi
	test rsi, rsi
	jz .Lstart_bad
	cmp dword ptr [rbx + PD_STARTED], 0
	jne .Lstart_busy
	mov [rbx + PD_CONTEXT], rsi
	mov [rbx + PD_STREAM], rdx
	mov qword ptr [rbx + PD_EVENT], 0
	mov qword ptr [rbx + PD_REQUEST], 0
	mov dword ptr [rbx + PD_DONE], 1
	mov dword ptr [rbx + PD_STATUS], 0
	mov rdi, rsi
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lstart_return
	lea rdi, [rbx + PD_EVENT]
	mov esi, 3
	call [rip + cu + F_CU_EVENT_CREATE]
	test eax, eax
	jnz .Lstart_return
	lea rdi, [rbx + PD_THREAD]
	xor esi, esi
	lea rdx, [rip + .Lpoller]
	mov rcx, rbx
	call pthread_create@PLT
	test eax, eax
	jnz .Lstart_destroy
	mov dword ptr [rbx + PD_STARTED], 1
	jmp .Lstart_return
.Lstart_destroy:
	push rax
	sub rsp, 8
	mov rdi, [rbx + PD_EVENT]
	call [rip + cu + F_CU_EVENT_FREE]
	mov qword ptr [rbx + PD_EVENT], 0
	add rsp, 8
	pop rax
	jmp .Lstart_return
.Lstart_bad:
	mov eax, -22
	jmp .Lstart_return
.Lstart_busy:
	mov eax, -16
.Lstart_return:
	pop rbx
	ret
	.size qplace_die_start,.-qplace_die_start
.Lpoller:
	push rbx
	push r12
	sub rsp, 8
	mov rbx, rdi
	mov rdi, [rbx + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	mov r12d, eax
.Lpoller_request:
	mov eax, [rbx + PD_REQUEST]
	test eax, eax
	jnz .Lpoller_work
	lea rdi, [rbx + PD_REQUEST]
	call .Lwait_zero
	jmp .Lpoller_request
.Lpoller_work:
	cmp eax, -1
	je .Lpoller_stop
	mov eax, r12d
	test eax, eax
	jnz .Lpoller_complete
	mov rdi, [rbx + PD_EVENT]
	call [rip + cu + F_CU_EVENT_SYNC]
.Lpoller_complete:
	mov [rbx + PD_STATUS], eax
	mov dword ptr [rbx + PD_REQUEST], 0
	mov dword ptr [rbx + PD_DONE], 1
	lea rdi, [rbx + PD_DONE]
	call .Lwake
	jmp .Lpoller_request
.Lpoller_stop:
	xor eax, eax
	add rsp, 8
	pop r12
	pop rbx
	ret
	.globl qplace_record
	.type qplace_record,@function
qplace_record:
	push rbx
	mov rbx, rdi
	cmp dword ptr [rbx + PD_STARTED], 1
	jne .Lrecord_bad
	cmp dword ptr [rbx + PD_DONE], 1
	jne .Lrecord_busy
	# A failed completion is sticky until the die is stopped.
	mov eax, [rbx + PD_STATUS]
	test eax, eax
	jnz .Lrecord_return
	mov rdi, [rbx + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lrecord_return
	mov rdi, [rbx + PD_EVENT]
	mov rsi, [rbx + PD_STREAM]
	call [rip + cu + F_CU_EVENT_RECORD]
	test eax, eax
	jnz .Lrecord_error
	mov dword ptr [rbx + PD_DONE], 0
	mov dword ptr [rbx + PD_REQUEST], 1
	lea rdi, [rbx + PD_REQUEST]
	call .Lwake
	xor eax, eax
	jmp .Lrecord_return
.Lrecord_error:
	mov [rbx + PD_STATUS], eax
	mov rdi, [rbx + PD_STREAM]
	call [rip + cu + F_CU_STREAM_SYNC]
	mov eax, [rbx + PD_STATUS]
	jmp .Lrecord_return
.Lrecord_bad:
	mov eax, -22
	jmp .Lrecord_return
.Lrecord_busy:
	mov eax, -16
.Lrecord_return:
	pop rbx
	ret
	.size qplace_record,.-qplace_record
	.globl qplace_wait
	.type qplace_wait,@function
qplace_wait:
	push rbx
	mov rbx, rdi
	cmp dword ptr [rbx + PD_STARTED], 1
	jne .Lwait_bad
.Lcompletion:
	cmp dword ptr [rbx + PD_DONE], 1
	je .Lwait_done
	lea rdi, [rbx + PD_DONE]
	call .Lwait_zero
	jmp .Lcompletion
.Lwait_done:
	mov eax, [rbx + PD_STATUS]
	pop rbx
	ret
.Lwait_bad:
	mov eax, -22
	pop rbx
	ret
	.size qplace_wait,.-qplace_wait
	.globl qplace_die_stop
	.type qplace_die_stop,@function
qplace_die_stop:
	push rbx
	push r12
	sub rsp, 8
	mov rbx, rdi
	xor r12d, r12d
	cmp dword ptr [rbx + PD_STARTED], 0
	je .Lstop_return
	cmp dword ptr [rbx + PD_STARTED], 2
	je .Lstop_destroy
	call qplace_wait
	mov r12d, eax
	mov dword ptr [rbx + PD_REQUEST], -1
	lea rdi, [rbx + PD_REQUEST]
	call .Lwake
	mov rdi, [rbx + PD_THREAD]
	xor esi, esi
	call pthread_join@PLT
	test eax, eax
	jnz .Lstop_error
	mov dword ptr [rbx + PD_STARTED], 2
.Lstop_destroy:
	mov rdi, [rbx + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lstop_error
	mov rdi, [rbx + PD_STREAM]
	call [rip + cu + F_CU_STREAM_SYNC]
	test r12d, r12d
	cmovz r12d, eax
	mov rdi, [rbx + PD_EVENT]
	call [rip + cu + F_CU_EVENT_FREE]
	test eax, eax
	jnz .Lstop_error
	mov qword ptr [rbx + PD_EVENT], 0
	mov dword ptr [rbx + PD_STARTED], 0
	jmp .Lstop_return
.Lstop_error:
	test r12d, r12d
	cmovz r12d, eax
.Lstop_return:
	mov eax, r12d
	add rsp, 8
	pop r12
	pop rbx
	ret
	.size qplace_die_stop,.-qplace_die_stop
	.globl qplace_hop
	.type qplace_hop,@function
qplace_hop:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 16
	mov rbx, rdi
	mov r12, rsi
	mov r13, rdx
	mov r14, rcx
	mov r15, r8
	mov [rsp], r9
	test r8, r8
	jz .Lhop_bad
	test r9, r9
	jz .Lhop_bad
	mov rdi, r13
	call qplace_wait
	test eax, eax
	jnz .Lhop_return
	mov rdi, rbx
	call qplace_wait
	test eax, eax
	jnz .Lhop_return
	mov rdi, [r13 + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lhop_return
	mov rdi, [rsp]
	mov rsi, r14
	mov rdx, r15
	call [rip + cu + F_CU_DTOH]
	test eax, eax
	jnz .Lhop_return
	mov rdi, [rbx + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lhop_return
	mov rdi, r12
	mov rsi, [rsp]
	mov rdx, r15
	call [rip + cu + F_CU_HTOD]
	test eax, eax
	jnz .Lhop_return
	mov rdi, rbx
	call qplace_record
	jmp .Lhop_return
.Lhop_bad:
	mov eax, -22
.Lhop_return:
	add rsp, 16
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qplace_hop,.-qplace_hop
	.globl qplace_peer
	.type qplace_peer,@function
qplace_peer:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov rbx, rdi
	mov r12, rsi
	mov r13, rdx
	mov r14, rcx
	mov r15, r8
	test r8, r8
	jz .Lpeer_bad
	mov rdi, r13
	call qplace_wait
	test eax, eax
	jnz .Lpeer_return
	mov rdi, rbx
	call qplace_wait
	test eax, eax
	jnz .Lpeer_return
	# The home slice already occupies its final buffer. CUDA copies require
	# nonoverlapping regions, so retain the completed value without a self-copy.
	cmp rbx, r13
	jne .Lpeer_copy
	cmp r12, r14
	jne .Lpeer_copy
	xor eax, eax
	jmp .Lpeer_return
.Lpeer_copy:
	mov rdi, [rbx + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lpeer_return
	mov rdi, r12
	mov rsi, r14
	mov rdx, r15
	mov rcx, [rbx + PD_STREAM]
	call [rip + cu + F_CU_DTOD_ASYNC]
	test eax, eax
	jnz .Lpeer_return
	mov rdi, rbx
	call qplace_record
	jmp .Lpeer_return
.Lpeer_bad:
	mov eax, -22
.Lpeer_return:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qplace_peer,.-qplace_peer
	.globl qplace_peer_enable
	.type qplace_peer_enable,@function
qplace_peer_enable:
	push rbx
	push r12
	sub rsp, 24
	mov rbx, rdi
	mov r12, rsi
	cmp dword ptr [rbx + PD_STARTED], 1
	jne .Lenable_bad
	cmp dword ptr [r12 + PD_STARTED], 1
	jne .Lenable_bad
	cmp rbx, r12
	je .Lenable_ok
	mov rdi, [rbx + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lenable_return
	mov rdi, rsp
	call [rip + cu + F_CU_CTX_DEVICE]
	test eax, eax
	jnz .Lenable_return
	mov rdi, [r12 + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lenable_return
	lea rdi, [rsp + 4]
	call [rip + cu + F_CU_CTX_DEVICE]
	test eax, eax
	jnz .Lenable_return
	lea rdi, [rsp + 8]
	mov esi, [rsp]
	mov edx, [rsp + 4]
	call [rip + cu + F_CU_CAN_PEER]
	test eax, eax
	jnz .Lenable_return
	cmp dword ptr [rsp + 8], 1
	jne .Lenable_unsupported
	mov rdi, [rbx + PD_CONTEXT]
	call [rip + cu + F_CU_CTX_SET]
	test eax, eax
	jnz .Lenable_return
	mov rdi, [r12 + PD_CONTEXT]
	xor esi, esi
	call [rip + cu + F_CU_ENABLE_PEER]
	cmp eax, 704
	jne .Lenable_return
.Lenable_ok:
	xor eax, eax
	jmp .Lenable_return
.Lenable_unsupported:
	mov eax, -95
	jmp .Lenable_return
.Lenable_bad:
	mov eax, -22
.Lenable_return:
	add rsp, 24
	pop r12
	pop rbx
	ret
	.size qplace_peer_enable,.-qplace_peer_enable
	.section .note.GNU-stack,"",@progbits
