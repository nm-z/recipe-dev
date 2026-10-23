	.intel_syntax noprefix
	.include "tests/test.inc"
	.include "src/qwen35_run.inc"
	.section .rodata
.Lopen: .asciz "graph scratch and state ownership"
.Lstep: .asciz "hybrid graph step and commit"
.Lcache: .asciz "full attention stores FP16 KV"
.Lcalls: .asciz "every hybrid contraction executes once"
.Lpoison: .asciz "failed graph cannot replay partial state"
.Lclose: .asciz "graph close releases only owned machine RAM"
.Lpass: .asciz "qwen35 CPU graph fixture: linear/full attention, FFN, FP16 caches, position commits, and poisoned-step cleanup passed"
.Lembedding: .float 1,2,3,4,2,3,4,5,3,4,5,6
.Lweights: .fill 32,4,0x3e000000
.Lnorm: .float 1,1,1,1
.La: .float -1,-1
.Lbias: .float 0,0
.Lembed_dims: .quad 4,3
.Lout_dims: .quad 4,3
.Lshapes:
	.long 4,0,4,0,4,8,4,8,8,4,4,8,4,4,4,2,4,2,2,0
	.long 2,0,2,8,2,0,4,4,4,8,4,2,4,2,2,0,2,0,4,4
	.data
.Lmodel:
	.quad 0,0
	.long 2,4,8,2,1,4,0x358637bd,0x4b189680,2,2,2,2,2,2,1,2,4,3
	.long 4,0
	.quad .Lblocks
	.zero QT_SIZE*3
.Lplacement:
	.zero P35_READY
	.long 1
	.zero P35_SIZE-P35_READY-4
	.bss
	.balign 8
.Lblocks: .zero B35_SIZE*2
.Ldimensions: .zero B35_COUNT*16
.Lrun: .zero 8
.Lproject_calls: .zero 8
.Lfail_after: .zero 8
	.text
	.globl main
main:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	call qwen35_fixture_model
	mov r12, rax
	jmp .Lgraph_checks
	.globl qwen35_fixture_model
qwen35_fixture_model:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	lea r12, [rip + .Lmodel]
	lea rax, [rip + .Lembedding]
	mov [r12 + Q35_EMBED + QT_CPU], rax
	mov qword ptr [r12 + Q35_EMBED + QT_BYTES], 48
	lea rax, [rip + .Lembed_dims]
	mov [r12 + Q35_EMBED + QT_DIMS], rax
	mov dword ptr [r12 + Q35_EMBED + QT_RANK], 2
	mov dword ptr [r12 + Q35_EMBED + QT_BLOCK], 1
	mov dword ptr [r12 + Q35_EMBED + QT_STRIDE], 4
	lea rax, [rip + .Lnorm]
	mov [r12 + Q35_NORM + QT_CPU], rax
	lea rax, [rip + .Lweights]
	mov [r12 + Q35_OUTPUT + QT_CPU], rax
	lea rax, [rip + .Lout_dims]
	mov [r12 + Q35_OUTPUT + QT_DIMS], rax
	mov dword ptr [r12 + Q35_OUTPUT + QT_RANK], 2
	mov dword ptr [r12 + Q35_OUTPUT + QT_BLOCK], 1
	mov dword ptr [r12 + Q35_OUTPUT + QT_STRIDE], 4
	mov qword ptr [r12 + Q35_OUTPUT + QT_BYTES], 48
	xor ebx, ebx
.Lshape:
	lea rax, [rip + .Lshapes]
	mov r8d, [rax + rbx*8]
	mov r9d, [rax + rbx*8 + 4]
	lea rax, [rip + .Ldimensions]
	mov edx, ebx
	shl edx, 4
	add rax, rdx
	mov [rax], r8
	mov [rax + 8], r9
	xor ebp, ebp
.Llayer:
	lea r13, [rip + .Lblocks]
	imul rdx, rbp, B35_SIZE
	add r13, rdx
	imul rdx, rbx, QT_SIZE
	add r13, rdx
	mov [r13 + QT_DIMS], rax
	mov dword ptr [r13 + QT_BLOCK], 1
	mov dword ptr [r13 + QT_STRIDE], 4
	mov dword ptr [r13 + QT_RANK], 1
	mov rdx, r8
	test r9d, r9d
	jz .Lfixture_bytes
	mov dword ptr [r13 + QT_RANK], 2
	imul rdx, r9
.Lfixture_bytes:
	shl rdx, 2
	mov [r13 + QT_BYTES], rdx
	lea rdx, [rip + .Lnorm]
	test r9d, r9d
	jz .Lsmall
	lea rdx, [rip + .Lweights]
.Lsmall:
	cmp ebx, B35_A
	jne .Lnot_decay
	lea rdx, [rip + .La]
.Lnot_decay:
	cmp ebx, B35_DT
	jne .Lnot_bias
	lea rdx, [rip + .Lbias]
.Lnot_bias:
	test ebp, ebp
	jnz .Lfixture_full
	cmp ebx, B35_Q
	jb .Lfixture_store
	xor edx, edx
	jmp .Lfixture_store
.Lfixture_full:
	cmp ebx, B35_QKV
	jb .Lfixture_store
	cmp ebx, B35_Q
	jae .Lfixture_store
	xor edx, edx
.Lfixture_store:
	mov [r13 + QT_CPU], rdx
	inc ebp
	cmp ebp, 2
	jb .Llayer
	inc ebx
	cmp ebx, B35_COUNT
	jb .Lshape
	mov rax, r12
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
.Lgraph_checks:
	mov rdi, r12
	lea rsi, [rip + .Lplacement]
	lea rdx, [rip + .Lrun]
	call qwen35_run_open
	ZERO .Lopen
	mov r14, [rip + .Lrun]
	mov rdi, r14
	xor esi, esi
	mov edx, 1
	call qwen35_step
	ZERO .Lstep
	mov eax, [r14 + R35_POSITION]
	EXPECT 1, .Lstep
	mov eax, [r14 + R35_NEXT]
	ZERO .Lstep
	mov rax, [r14 + R35_LAYERS]
	mov rax, [rax + S35_SIZE + S35_KCACHE]
	movzx eax, word ptr [rax]
	EXPECT 0x3c00, .Lcache
	mov rdi, r14
	mov esi, 1
	xor edx, edx
	call qwen35_step
	ZERO .Lstep
	mov rdi, r14
	mov esi, 2
	mov edx, 1
	call qwen35_step
	ZERO .Lstep
	mov rax, [rip + .Lproject_calls]
	EXPECT 47, .Lcalls
	add rax, 2
	mov [rip + .Lfail_after], rax
	mov rdi, r14
	xor esi, esi
	mov edx, 1
	call qwen35_step
	EXPECT 17, .Lpoison
	mov eax, [r14 + R35_POSITION]
	EXPECT 3, .Lpoison
	mov rdi, r14
	xor esi, esi
	mov edx, 1
	call qwen35_step
	EXPECT 17, .Lpoison
	mov rax, [rip + .Lproject_calls]
	EXPECT 49, .Lpoison
	mov rdi, r14
	call qwen35_run_close
	ZERO .Lclose
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
# Explicit CPU-only matrix fixture. Production links qwen35_project.s instead.
	.globl qwen35_project
qwen35_project:
	inc qword ptr [rip + .Lproject_calls]
	mov rax, [rip + .Lproject_calls]
	cmp rax, [rip + .Lfail_after]
	je .Lproject_fail
	mov r10, [rsi + QT_CPU]
	mov rax, [rsi + QT_DIMS]
	mov r8d, [rax]
	mov r9d, [rax + 8]
	xor edi, edi
.Lproject_row:
	pxor xmm0, xmm0
	xor esi, esi
.Lproject_column:
	movss xmm1, [r10 + rsi*4]
	mulss xmm1, [rdx + rsi*4]
	addss xmm0, xmm1
	inc esi
	cmp esi, r8d
	jb .Lproject_column
	movss [rcx + rdi*4], xmm0
	lea r10, [r10 + r8*4]
	inc edi
	cmp edi, r9d
	jb .Lproject_row
	xor eax, eax
	ret
.Lproject_fail:
	mov eax, 17
	ret
	.section .note.GNU-stack,"",@progbits
