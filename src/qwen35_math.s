	.intel_syntax noprefix
	.section .rodata
	.balign 4
.Lone: .float 1.0
.Lhalf: .float 0.5
	.balign 16
.Lsign: .long 0x80000000,0,0,0
.Labs: .long 0x7fffffff,0xffffffff,0xffffffff,0xffffffff
	.text
# qwen35_norm(out, input, scale, count, mode, epsilon) uses the stored profile:
# F32 squares, 32 strided F64 sums, and the original butterfly reduction.
# mode 0 is RMS; mode 1 is L2 with a unit scale and an epsilon floor.
# Scale may be NULL for L2. Epsilon arrives in xmm0.
	.globl qwen35_norm
	.type qwen35_norm,@function
qwen35_norm:
	sub rsp, 520
	test ecx, ecx
	jz .Lnorm_bad
	cmp r8d, 1
	ja .Lnorm_bad
	movss xmm4, xmm0
	xor r9d, r9d
.Lnorm_lane:
	pxor xmm0, xmm0
	mov r10d, r9d
.Lnorm_square:
	cmp r10d, ecx
	jae .Lnorm_lane_done
	movss xmm1, [rsi + r10*4]
	mulss xmm1, xmm1
	cvtss2sd xmm1, xmm1
	addsd xmm0, xmm1
	add r10, 32
	jmp .Lnorm_square
.Lnorm_lane_done:
	movsd [rsp + r9*8], xmm0
	inc r9d
	cmp r9d, 32
	jb .Lnorm_lane
	mov r9d, 16
.Lnorm_reduce:
	xor r10d, r10d
.Lnorm_partner:
	mov r11d, r10d
	xor r11d, r9d
	movsd xmm0, [rsp + r10*8]
	addsd xmm0, [rsp + r11*8]
	movsd [rsp + r10*8 + 256], xmm0
	inc r10d
	cmp r10d, 32
	jb .Lnorm_partner
	xor r10d, r10d
.Lnorm_copy:
	movsd xmm0, [rsp + r10*8 + 256]
	movsd [rsp + r10*8], xmm0
	inc r10d
	cmp r10d, 32
	jb .Lnorm_copy
	shr r9d, 1
	jnz .Lnorm_reduce
	movsd xmm0, [rsp]
	test r8d, r8d
	jnz .Lnorm_l2
	cvtsi2sd xmm1, rcx
	divsd xmm0, xmm1
	cvtsd2ss xmm0, xmm0
	addss xmm0, xmm4
	sqrtss xmm0, xmm0
	movss xmm1, [rip + .Lone]
	divss xmm1, xmm0
	jmp .Lnorm_write_start
.Lnorm_l2:
	sqrtsd xmm0, xmm0
	cvtss2sd xmm4, xmm4
	maxsd xmm0, xmm4
	movss xmm1, [rip + .Lone]
	cvtss2sd xmm1, xmm1
	divsd xmm1, xmm0
	cvtsd2ss xmm1, xmm1
.Lnorm_write_start:
	xor r9d, r9d
.Lnorm_write:
	movss xmm0, [rsi + r9*4]
	mulss xmm0, xmm1
	test rdx, rdx
	jz .Lnorm_store
	mulss xmm0, [rdx + r9*4]
.Lnorm_store:
	movss [rdi + r9*4], xmm0
	inc r9d
	cmp r9d, ecx
	jb .Lnorm_write
	xor eax, eax
	jmp .Lnorm_done
.Lnorm_bad:
	mov eax, -22
.Lnorm_done:
	add rsp, 520
	ret
	.size qwen35_norm,.-qwen35_norm
# qwen35_silu(out, input, count) follows the existing Recipe tanh identity.
	.globl qwen35_silu
	.type qwen35_silu,@function
qwen35_silu:
	push rbx
	push r12
	push r13
	push r14
	sub rsp, 24
	mov r12, rdi
	mov r13, rsi
	mov r14d, edx
	xor ebx, ebx
.Lsilu_loop:
	cmp ebx, r14d
	jae .Lsilu_done
	movss xmm0, [r13 + rbx*4]
	movss [rsp], xmm0
	mulss xmm0, [rip + .Lhalf]
	call tanhf@PLT
	addss xmm0, [rip + .Lone]
	mulss xmm0, [rip + .Lhalf]
	mulss xmm0, [rsp]
	movss [r12 + rbx*4], xmm0
	inc ebx
	jmp .Lsilu_loop
.Lsilu_done:
	xor eax, eax
	add rsp, 24
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen35_silu,.-qwen35_silu
# qwen35_sigmoid(xmm0) -> xmm0. The caller selects each model rounding boundary.
	.globl qwen35_sigmoid
	.type qwen35_sigmoid,@function
qwen35_sigmoid:
	sub rsp, 8
	xorps xmm0, [rip + .Lsign]
	call expf@PLT
	addss xmm0, [rip + .Lone]
	movss xmm1, [rip + .Lone]
	divss xmm1, xmm0
	movaps xmm0, xmm1
	add rsp, 8
	ret
	.size qwen35_sigmoid,.-qwen35_sigmoid
# Stable softplus rounds exp, shifted input, log, and addition as model F32.
	.globl qwen35_softplus
	.type qwen35_softplus,@function
qwen35_softplus:
	sub rsp, 24
	movss [rsp], xmm0
	andps xmm0, [rip + .Labs]
	xorps xmm0, [rip + .Lsign]
	call expf@PLT
	addss xmm0, [rip + .Lone]
	call logf@PLT
	pxor xmm1, xmm1
	maxss xmm1, [rsp]
	addss xmm0, xmm1
	add rsp, 24
	ret
	.size qwen35_softplus,.-qwen35_softplus
	.section .note.GNU-stack,"",@progbits
