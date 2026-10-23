	.intel_syntax noprefix
	.include "tests/test.inc"
	.include "src/qwen35_run.inc"
	.section .rodata
.Lplan: .asciz "native tensor placement records"
.Lupload: .asciz "offline upload and event ownership"
.Lgraph: .asciz "production graph-to-placement projection"
.Lcleanup: .asciz "named allocations/modules/events and joined workers"
.Lretain: .asciz "failed release retains its owned handle"
.Lbudget: .asciz "reserve/headroom failure precedes allocation"
.Lpass: .asciz "qwen35 CPU placement fixture: production graph/transport, upload ownership, retained cleanup failure, and capacity rejection passed; GPU calls=0"
	.data
.Lfree_bytes: .quad 1073741824
	.bss
	.balign 8
.Lplan_pointer: .zero 8
.Lrun_pointer: .zero 8
.Ldies: .zero PD_SIZE*2
.Lallocations: .zero 8
.Lmodules: .zero 8
.Levents: .zero 8
.Lrelease_failure: .zero 4
	.globl cu
cu: .zero F_CU_TABLE_BYTES
	.text
	.globl main
main:
	push rbx
	push r12
	push r13
	lea rax, [rip + .Lzero]
	mov [rip + cu + F_CU_CTX_SET], rax
	mov [rip + cu + F_CU_EVENT_RECORD], rax
	mov [rip + cu + F_CU_EVENT_SYNC], rax
	mov [rip + cu + F_CU_STREAM_SYNC], rax
	mov [rip + cu + F_CU_ENABLE_PEER], rax
	lea rax, [rip + .Ldevice]
	mov [rip + cu + F_CU_CTX_DEVICE], rax
	lea rax, [rip + .Luuid]
	mov [rip + cu + F_CU_UUID], rax
	lea rax, [rip + .Lmemory]
	mov [rip + cu + F_CU_MEM_INFO], rax
	lea rax, [rip + .Lattribute]
	mov [rip + cu + F_CU_ATTRIBUTE], rax
	lea rax, [rip + .Lcan_peer]
	mov [rip + cu + F_CU_CAN_PEER], rax
	lea rax, [rip + .Lallocate]
	mov [rip + cu + F_CU_ALLOC], rax
	lea rax, [rip + .Lfree]
	mov [rip + cu + F_CU_FREE], rax
	lea rax, [rip + .Lcopy]
	mov [rip + cu + F_CU_HTOD], rax
	mov [rip + cu + F_CU_DTOH], rax
	lea rax, [rip + .Lpeer_copy]
	mov [rip + cu + F_CU_DTOD_ASYNC], rax
	lea rax, [rip + .Lload_module]
	mov [rip + cu + F_CU_MODULE_LOAD], rax
	lea rax, [rip + .Lfunction]
	mov [rip + cu + F_CU_FUNCTION], rax
	lea rax, [rip + .Lunload]
	mov [rip + cu + F_CU_MODULE_FREE], rax
	lea rax, [rip + .Levent_create]
	mov [rip + cu + F_CU_EVENT_CREATE], rax
	lea rax, [rip + .Levent_free]
	mov [rip + cu + F_CU_EVENT_FREE], rax
	lea rax, [rip + .Llaunch]
	mov [rip + cu + F_CU_LAUNCH], rax
	mov qword ptr [rip + .Ldies + PD_CONTEXT], 1
	mov qword ptr [rip + .Ldies + PD_SIZE + PD_CONTEXT], 2
	call qwen35_fixture_model
	mov r12, rax
	mov rdi, rax
	mov esi, 2
	mov edx, 1
	xor ecx, ecx
	lea r8, [rip + .Lplan_pointer]
	call qwen35_plan
	ZERO .Lplan
	mov r13, [rip + .Lplan_pointer]
	mov rax, [r13 + E35_COUNT]
	EXPECT 16, .Lplan
	mov rdi, r13
	lea rsi, [rip + .Ldies]
	mov edx, 1024
	call qwen35_upload
	ZERO .Lupload
	mov eax, [r13 + P35_READY]
	EXPECT 1, .Lupload
	mov rdi, r12
	mov rsi, r13
	lea rdx, [rip + .Lrun_pointer]
	call qwen35_run_open
	ZERO .Lgraph
	mov rbx, [rip + .Lrun_pointer]
	mov rdi, rbx
	xor esi, esi
	mov edx, 1
	call qwen35_step
	ZERO .Lgraph
	mov eax, [rbx + R35_NEXT]
	ZERO .Lgraph
	mov eax, [rbx + R35_POSITION]
	EXPECT 1, .Lgraph
	mov rdi, rbx
	call qwen35_run_close
	ZERO .Lcleanup
	mov dword ptr [rip + .Lrelease_failure], 1
	mov rdi, r13
	call qwen35_unplace
	EXPECT 17, .Lretain
	mov rax, [rip + .Lmodules]
	EXPECT 1, .Lretain
	mov rax, [rip + .Lallocations]
	ZERO .Lcleanup
	mov rax, [rip + .Levents]
	ZERO .Lcleanup
	mov rdi, r13
	call qwen35_unplace
	ZERO .Lcleanup
	mov rax, [rip + .Lmodules]
	ZERO .Lcleanup
	mov eax, [rip + .Ldies + PD_STARTED]
	ZERO .Lcleanup
	mov eax, [rip + .Ldies + PD_SIZE + PD_STARTED]
	ZERO .Lcleanup
	# Exercise the layer route with the same production graph and offline driver.
	mov rdi, r12
	mov esi, 2
	xor edx, edx
	xor ecx, ecx
	lea r8, [rip + .Lplan_pointer]
	call qwen35_plan
	ZERO .Lplan
	mov r13, [rip + .Lplan_pointer]
	mov rdi, r13
	lea rsi, [rip + .Ldies]
	mov edx, 1024
	call qwen35_upload
	ZERO .Lupload
	mov rdi, r12
	mov rsi, r13
	lea rdx, [rip + .Lrun_pointer]
	call qwen35_run_open
	ZERO .Lgraph
	mov rbx, [rip + .Lrun_pointer]
	mov rdi, rbx
	xor esi, esi
	mov edx, 1
	call qwen35_step
	ZERO .Lgraph
	mov eax, [rbx + R35_NEXT]
	ZERO .Lgraph
	mov rdi, rbx
	call qwen35_run_close
	ZERO .Lcleanup
	mov rdi, r13
	call qwen35_unplace
	ZERO .Lcleanup
	mov rax, [rip + .Lallocations]
	ZERO .Lcleanup
	mov rax, [rip + .Lmodules]
	ZERO .Lcleanup
	mov rax, [rip + .Levents]
	ZERO .Lcleanup
	mov rdi, r12
	mov esi, 2
	xor edx, edx
	xor ecx, ecx
	lea r8, [rip + .Lplan_pointer]
	call qwen35_plan
	ZERO .Lplan
	mov r13, [rip + .Lplan_pointer]
	mov qword ptr [rip + .Lfree_bytes], 1024
	mov rdi, r13
	lea rsi, [rip + .Ldies]
	mov edx, 1024
	call qwen35_upload
	EXPECT -12, .Lbudget
	mov rax, [rip + .Lallocations]
	ZERO .Lbudget
	mov rax, [rip + .Lmodules]
	ZERO .Lbudget
	mov rax, [rip + .Levents]
	ZERO .Lbudget
	mov rdi, r13
	call qwen35_unplace
	ZERO .Lcleanup
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	pop r13
	pop r12
	pop rbx
	ret
.Lzero:
	xor eax, eax
	ret
	.globl cuda_load
cuda_load:
	mov eax, -95
	ret
.Ldevice:
	mov dword ptr [rdi], 0
	xor eax, eax
	ret
.Luuid:
	mov qword ptr [rdi], 0
	mov qword ptr [rdi + 8], 0
	xor eax, eax
	ret
.Lmemory:
	mov rax, [rip + .Lfree_bytes]
	mov [rdi], rax
	mov [rsi], rax
	xor eax, eax
	ret
.Lattribute:
	mov eax, 5
	cmp esi, 75
	je .Lattribute_store
	mov eax, 2
.Lattribute_store:
	mov [rdi], eax
	xor eax, eax
	ret
.Lcan_peer:
	mov dword ptr [rdi], 1
	xor eax, eax
	ret
.Lallocate:
	push rbx
	mov rbx, rdi
	mov rdi, 1
	call calloc@PLT
	mov [rbx], rax
	inc qword ptr [rip + .Lallocations]
	xor eax, eax
	pop rbx
	ret
.Lfree:
	sub rsp, 8
	call free@PLT
	dec qword ptr [rip + .Lallocations]
	xor eax, eax
	add rsp, 8
	ret
.Lcopy:
	sub rsp, 8
	call memcpy@PLT
	xor eax, eax
	add rsp, 8
	ret
.Lpeer_copy:
	cmp rdi, rsi
	je .Lpeer_overlap
	jmp .Lcopy
.Lpeer_overlap:
	mov eax, 17
	ret
.Lload_module:
	push rbx
	mov rbx, rdi
	mov edi, 8
	call malloc@PLT
	mov [rbx], rax
	inc qword ptr [rip + .Lmodules]
	xor eax, eax
	pop rbx
	ret
.Lfunction:
	mov qword ptr [rdi], 1
	xor eax, eax
	ret
.Lunload:
	cmp dword ptr [rip + .Lrelease_failure], 0
	je .Lunload_free
	mov dword ptr [rip + .Lrelease_failure], 0
	mov eax, 17
	ret
.Lunload_free:
	sub rsp, 8
	call free@PLT
	dec qword ptr [rip + .Lmodules]
	xor eax, eax
	add rsp, 8
	ret
.Levent_create:
	push rbx
	mov rbx, rdi
	mov edi, 8
	call malloc@PLT
	mov [rbx], rax
	inc qword ptr [rip + .Levents]
	xor eax, eax
	pop rbx
	ret
.Levent_free:
	sub rsp, 8
	call free@PLT
	dec qword ptr [rip + .Levents]
	xor eax, eax
	add rsp, 8
	ret
.Llaunch:
	push rbx
	push r12
	push r13
	mov rax, [rsp + 56]
	mov rdx, [rax]
	mov r10, [rdx]
	mov rdx, [rax + 8]
	mov r11, [rdx]
	mov rdx, [rax + 16]
	mov rbx, [rdx]
	mov rdx, [rax + 24]
	mov r12d, [rdx]
	mov rdx, [rax + 32]
	mov r13d, [rdx]
	xor r8d, r8d
.Ldot_row:
	pxor xmm0, xmm0
	xor ecx, ecx
.Ldot_column:
	movss xmm1, [r10 + rcx*4]
	mulss xmm1, [r11 + rcx*4]
	addss xmm0, xmm1
	inc ecx
	cmp ecx, r13d
	jb .Ldot_column
	movss [rbx + r8*4], xmm0
	lea r10, [r10 + r13*4]
	inc r8d
	cmp r8d, r12d
	jb .Ldot_row
	xor eax, eax
	pop r13
	pop r12
	pop rbx
	ret
	.section .note.GNU-stack,"",@progbits
