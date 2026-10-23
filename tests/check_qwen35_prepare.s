	.intel_syntax noprefix
	.include "tests/test.inc"
.include "src/qwen35_run.inc"
	.section .rodata
.Lusage: .asciz "usage: check-qwen35-prepare MODEL"
.Lprepare: .asciz "bind archived qwen35 tensors"
.Lconfig: .asciz "archived qwen35 configuration"
.Ltensors: .asciz "hybrid layer tensor ownership"
.Lrelease: .asciz "release CPU metadata"
.Lcapacity: .asciz "reject invalid capacity before placement"
.Lrows: .asciz "packed tensor row views preserve storage and borrowed ownership"
.Lplan: .asciz "complete model layer and tensor placement preparation"
.Lcounts: .long 129,1
.Lpass: .asciz "qwen35 static metadata: 64 hybrid layers, 851 required tensors, and context 80 bound; no device calls"
	.bss
	.balign 8
.Lmodel: .zero 8
.Lview: .zero Q35_VIEW_SIZE
.Lplacement: .zero 8
	.text
	.globl main
main:
	push rbx
	push r12
	push r13
	cmp edi, 2
	jne .Lusage_exit
	mov r13, [rsi + 8]
	mov rdi, r13
	mov esi, 80
	lea rdx, [rip + .Lmodel]
	call qwen35_prepare
	ZERO .Lprepare
	mov rbx, [rip + .Lmodel]
	mov rdi, rbx
	call qwen35_accept_model
	ZERO .Lconfig
	mov eax, [rbx + Q35_CONFIG + C35_LAYERS]
	EXPECT 64, .Lconfig
	mov eax, [rbx + Q35_CONFIG + C35_WIDTH]
	EXPECT 5120, .Lconfig
	mov eax, [rbx + Q35_CONFIG + C35_FF]
	EXPECT 17408, .Lconfig
	mov eax, [rbx + Q35_CONFIG + C35_VOCAB]
	EXPECT 248320, .Lconfig
	mov eax, [rbx + Q35_CAPACITY]
	EXPECT 80, .Lconfig
	mov r12, [rbx + Q35_BLOCKS]
	xor r8d, r8d
	xor r9d, r9d
.Llayer:
	xor ecx, ecx
.Lslot:
	mov eax, ecx
	imul eax, eax, QT_SIZE
	cmp qword ptr [r12 + rax + QT_CPU], 0
	je .Lslot_next
	inc r9d
.Lslot_next:
	inc ecx
	cmp ecx, B35_COUNT
	jb .Lslot
	add r12, B35_SIZE
	inc r8d
	cmp r8d, 64
	jb .Llayer
	# 48 linear layers with 14 tensors, 16 full-attention layers with 11.
	mov eax, r9d
	EXPECT 848, .Ltensors
	mov eax, [rbx + Q35_EMBED + QT_TYPE]
	EXPECT 10, .Ltensors
	mov eax, [rbx + Q35_OUTPUT + QT_TYPE]
	EXPECT 11, .Ltensors
	lea rdi, [rbx + Q35_OUTPUT]
	mov esi, 124160
	mov edx, 124160
	lea rcx, [rip + .Lview]
	call qwen35_rows
	ZERO .Lrows
	mov rax, [rip + .Lview + QT_BYTES]
	EXPECT 273152000, .Lrows
	mov rax, [rbx + Q35_OUTPUT + QT_CPU]
	add rax, 273152000
	mov rsi, rax
	mov rdi, [rip + .Lview + QT_CPU]
	lea rdx, [rip + .Lrows]
	call test_equal
	mov rax, [rip + .Lview + QT_GPU]
	ZERO .Lrows
	mov rax, [rip + .Lview + 72]
	ZERO .Lrows
	lea rdi, [rbx + Q35_OUTPUT]
	mov esi, 248320
	mov edx, 1
	lea rcx, [rip + .Lview]
	call qwen35_rows
	EXPECT -34, .Lrows
	mov rdi, rbx
	mov esi, 2
	xor edx, edx
	lea rcx, [rip + .Lcounts]
	lea r8, [rip + .Lplacement]
	call qwen35_plan
	ZERO .Lplan
	mov r12, [rip + .Lplacement]
	mov rax, [r12 + E35_COUNT]
	EXPECT 497, .Lplan
	mov rax, [r12 + E35_MATRICES]
	add rax, 496*M35_SIZE
	mov rax, [rax + M35_SLICES]
	mov eax, [rax + PS_RANK]
	EXPECT 1, .Lplan
	mov rdi, r12
	call qwen35_unplace
	ZERO .Lplan
	mov rdi, rbx
	mov esi, 4
	mov edx, 1
	xor ecx, ecx
	lea r8, [rip + .Lplacement]
	call qwen35_plan
	ZERO .Lplan
	mov r12, [rip + .Lplacement]
	mov rax, [r12 + E35_COUNT]
	EXPECT 497, .Lplan
	mov rax, [r12 + E35_MATRICES]
	mov rax, [rax + M35_COUNT]
	EXPECT 4, .Lplan
	mov eax, [r12 + P35_READY]
	ZERO .Lplan
	mov rax, [r12 + E35_MATRICES]
	mov rax, [rax + M35_SLICES]
	mov rax, [rax + PS_WEIGHTS]
	ZERO .Lplan
	mov rdi, r12
	call qwen35_unplace
	ZERO .Lplan
	mov rdi, rbx
	call qwen35_release
	ZERO .Lrelease
	mov rdi, r13
	xor esi, esi
	lea rdx, [rip + .Lmodel]
	call qwen35_prepare
	EXPECT -22, .Lcapacity
	mov rax, [rip + .Lmodel]
	ZERO .Lcapacity
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	jmp .Ldone
.Lusage_exit:
	lea rdi, [rip + .Lusage]
	call puts@PLT
	mov eax, 2
.Ldone:
	pop r13
	pop r12
	pop rbx
	ret
	.section .note.GNU-stack,"",@progbits
