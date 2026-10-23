	.intel_syntax noprefix
	.include "tests/test.inc"
	.include "src/qwen35_layout.inc"
	.section .rodata
.Ldelta: .asciz "ordered tiled GDN and independent head ownership"
.Lnorm: .asciz "wide norm and model rounding"
.Lmath: .asciz "stored activation operation boundaries"
.Lpass: .asciz "qwen35 CPU math fixture: tiled GDN, carried state, head splits, FP64 norm sums, and stored activations passed"
.Lqkv: .float 1,0,0,1,1,0,0,1,2,4,6,8,10,12
.Lgates: .float 0.5,0.5,0.5,0.25,0.25,0.25
.Lexpected: .float 0.5,1.0,1.5,2.0,2.5,3.0
.Lnorm_input: .float 1.0,-1.0,1.0,-1.0
.Lnorm_scale: .float 1.0,1.0,1.0,1.0
.Lzero: .float 0.0
.Lone: .float 1.0
.Leps: .float 0.000001
.Lhalf: .float 0.5
.Lquarter: .float 0.25
.Lconfig:
	.long 0,0,0,0,0,0,0,0,0,0,0,0,0,2,2,3,6,0
	.bss
	.balign 8
.Lstate: .zero 48
.Lsplit_state: .zero 48
.Loutput: .zero 24
.Lsplit_output: .zero 24
.Lnorm_output: .zero 16
	.text
	.globl main
main:
	sub rsp, 24
	mov qword ptr [rsp], 3
	lea rdi, [rip + .Lconfig]
	lea rsi, [rip + .Lqkv]
	lea rdx, [rip + .Lstate]
	lea rcx, [rip + .Loutput]
	lea r8, [rip + .Lgates]
	xor r9d, r9d
	movss xmm0, [rip + .Lone]
	call qwen35_delta
	ZERO .Ldelta
	lea rdi, [rip + .Loutput]
	lea rsi, [rip + .Lexpected]
	mov edx, 24
	call memcmp@PLT
	ZERO .Ldelta
	mov qword ptr [rsp], 1
	lea rdi, [rip + .Lconfig]
	lea rsi, [rip + .Lqkv]
	lea rdx, [rip + .Lsplit_state]
	lea rcx, [rip + .Lsplit_output]
	lea r8, [rip + .Lgates]
	xor r9d, r9d
	movss xmm0, [rip + .Lone]
	call qwen35_delta
	ZERO .Ldelta
	mov qword ptr [rsp], 2
	lea rdi, [rip + .Lconfig]
	lea rsi, [rip + .Lqkv]
	lea rdx, [rip + .Lsplit_state + 16]
	lea rcx, [rip + .Lsplit_output + 8]
	lea r8, [rip + .Lgates]
	mov r9d, 1
	movss xmm0, [rip + .Lone]
	call qwen35_delta
	ZERO .Ldelta
	lea rdi, [rip + .Loutput]
	lea rsi, [rip + .Lsplit_output]
	mov edx, 24
	call memcmp@PLT
	ZERO .Ldelta
	lea rdi, [rip + .Lstate]
	lea rsi, [rip + .Lsplit_state]
	mov edx, 48
	call memcmp@PLT
	ZERO .Ldelta
	# The second position consumes the carried state, rather than zeroing it.
	mov qword ptr [rsp], 3
	lea rdi, [rip + .Lconfig]
	lea rsi, [rip + .Lqkv]
	lea rdx, [rip + .Lstate]
	lea rcx, [rip + .Loutput]
	lea r8, [rip + .Lgates]
	xor r9d, r9d
	movss xmm0, [rip + .Lone]
	call qwen35_delta
	ZERO .Ldelta
	mov eax, [rip + .Loutput]
	EXPECT 0x3f300000, .Ldelta
	# RMS of +/-1 with zero epsilon is exactly one.
	lea rdi, [rip + .Lnorm_output]
	lea rsi, [rip + .Lnorm_input]
	lea rdx, [rip + .Lnorm_scale]
	mov ecx, 4
	xor r8d, r8d
	pxor xmm0, xmm0
	call qwen35_norm
	ZERO .Lnorm
	lea rdi, [rip + .Lnorm_output]
	lea rsi, [rip + .Lnorm_input]
	mov edx, 16
	call memcmp@PLT
	ZERO .Lnorm
	lea rdi, [rip + .Lnorm_output]
	lea rsi, [rip + .Lnorm_input]
	xor edx, edx
	mov ecx, 4
	mov r8d, 1
	movss xmm0, [rip + .Leps]
	call qwen35_norm
	ZERO .Lnorm
	mov eax, [rip + .Lnorm_output]
	EXPECT 0x3f000000, .Lnorm
	pxor xmm0, xmm0
	call qwen35_sigmoid
	movd eax, xmm0
	EXPECT 0x3f000000, .Lmath
	pxor xmm0, xmm0
	call qwen35_softplus
	movd eax, xmm0
	EXPECT 0x3f317218, .Lmath
	lea rdi, [rip + .Lnorm_output]
	lea rsi, [rip + .Lzero]
	mov edx, 1
	call qwen35_silu
	ZERO .Lmath
	mov eax, [rip + .Lnorm_output]
	ZERO .Lmath
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	add rsp, 24
	ret
	.section .note.GNU-stack,"",@progbits
