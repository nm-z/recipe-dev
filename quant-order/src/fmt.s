	.intel_syntax noprefix
	.section .rodata
.Lhex_digits:
	.ascii "0123456789abcdef"
.Lnewline:
	.byte 10

	.text
	.globl fmt_write
	.type fmt_write, @function
fmt_write:
	push rbx
	push r12
	push r13
	mov rbx, rsi
	mov r12, rdi
	mov r13, rsi
.Lwrite_loop:
	test r13, r13
	jz .Lwrite_complete
	mov edi, 2
	mov rsi, r12
	mov rdx, r13
	call sys_write
	cmp rax, -4
	je .Lwrite_loop
	test rax, rax
	js .Lwrite_return
	jz .Lwrite_zero
	add r12, rax
	sub r13, rax
	jmp .Lwrite_loop
.Lwrite_zero:
	mov rax, -5
	jmp .Lwrite_return
.Lwrite_complete:
	mov rax, rbx
.Lwrite_return:
	pop r13
	pop r12
	pop rbx
	ret
	.size fmt_write, . - fmt_write

	.globl fmt_str
	.type fmt_str, @function
fmt_str:
	xor esi, esi
.Lstr_length:
	cmp byte ptr [rdi + rsi], 0
	je fmt_write
	inc rsi
	jmp .Lstr_length
	.size fmt_str, . - fmt_str

	.globl fmt_newline
	.type fmt_newline, @function
fmt_newline:
	lea rdi, [rip + .Lnewline]
	mov esi, 1
	jmp fmt_write
	.size fmt_newline, . - fmt_newline

	.globl fmt_u64
	.type fmt_u64, @function
fmt_u64:
	mov rax, rdi
	xor r8d, r8d
	jmp .Ldecimal
	.size fmt_u64, . - fmt_u64

	.globl fmt_i64
	.type fmt_i64, @function
fmt_i64:
	mov rax, rdi
	xor r8d, r8d
	test rax, rax
	jns .Ldecimal
	neg rax
	mov r8d, 1
	.size fmt_i64, . - fmt_i64
.Ldecimal:
	sub rsp, 72
	lea rsi, [rsp + 64]
	xor ecx, ecx
	mov r9d, 10
.Ldecimal_digit:
	xor edx, edx
	div r9
	add dl, '0'
	dec rsi
	mov byte ptr [rsi], dl
	inc ecx
	test rax, rax
	jnz .Ldecimal_digit
	test r8d, r8d
	jz .Ldecimal_write
	dec rsi
	mov byte ptr [rsi], '-'
	inc ecx
.Ldecimal_write:
	mov rdi, rsi
	mov esi, ecx
	call fmt_write
	add rsp, 72
	ret

	.globl fmt_hex
	.type fmt_hex, @function
fmt_hex:
	sub rsp, 24
	mov word ptr [rsp], 0x7830
	lea r8, [rip + .Lhex_digits]
	xor r9d, r9d
.Lhex_digit:
	rol rdi, 4
	mov rax, rdi
	and eax, 15
	mov al, byte ptr [r8 + rax]
	mov byte ptr [rsp + r9 + 2], al
	inc r9d
	cmp r9d, 16
	jb .Lhex_digit
	mov rdi, rsp
	mov esi, 18
	call fmt_write
	add rsp, 24
	ret
	.size fmt_hex, . - fmt_hex

	.globl fmt_f32
	.type fmt_f32, @function
fmt_f32:
	cvtss2sd xmm0, xmm0
	mov r8d, 9
	jmp .Lfloat
	.size fmt_f32, . - fmt_f32

	.globl fmt_f64
	.type fmt_f64, @function
fmt_f64:
	mov r8d, 17
	.size fmt_f64, . - fmt_f64
.Lfloat:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 1032
	mov r13d, r8d
	movq rbx, xmm0
	bt rbx, 63
	setc byte ptr [rsp + 896]
	btr rbx, 63
	mov rax, rbx
	shr rax, 52
	and eax, 2047
	cmp eax, 2047
	je .Lfloat_special
	mov r14d, eax
	mov rax, 0x000fffffffffffff
	and rax, rbx
	test r14d, r14d
	jz .Lfloat_subnormal
	bts rax, 52
	sub r14d, 1075
	jmp .Lfloat_significand
.Lfloat_subnormal:
	mov r14d, -1074
.Lfloat_significand:
	test rax, rax
	jz .Lfloat_zero
	bsf rcx, rax
	shr rax, cl
	add r14d, ecx
	xor r15d, r15d
	mov r11d, 10
.Lfloat_initial_digit:
	xor edx, edx
	div r11
	mov byte ptr [rsp + r15], dl
	inc r15d
	test rax, rax
	jnz .Lfloat_initial_digit
	mov dword ptr [rsp + 888], 0
	mov r12d, 2
	test r14d, r14d
	jns .Lfloat_power_loop
	neg r14d
	mov dword ptr [rsp + 888], r14d
	mov r12d, 5
.Lfloat_power_loop:
	test r14d, r14d
	jz .Lfloat_exponent
	xor r10d, r10d
	xor ebx, ebx
.Lfloat_multiply_digit:
	movzx eax, byte ptr [rsp + r10]
	imul eax, r12d
	add eax, ebx
	xor edx, edx
	div r11d
	mov byte ptr [rsp + r10], dl
	mov ebx, eax
	inc r10d
	cmp r10d, r15d
	jb .Lfloat_multiply_digit
	test ebx, ebx
	jz .Lfloat_next_power
	mov byte ptr [rsp + r15], bl
	inc r15d
.Lfloat_next_power:
	dec r14d
	jmp .Lfloat_power_loop
.Lfloat_exponent:
	mov r14d, r15d
	sub r14d, dword ptr [rsp + 888]
	dec r14d
	mov r9d, r15d
	dec r9d
	xor r10d, r10d
.Lfloat_copy_digits:
	xor eax, eax
	test r9d, r9d
	js .Lfloat_copy_digit
	movzx eax, byte ptr [rsp + r9]
.Lfloat_copy_digit:
	mov byte ptr [rsp + r10 + 920], al
	dec r9d
	inc r10d
	cmp r10d, r13d
	jb .Lfloat_copy_digits
	cmp r15d, r13d
	jbe .Lfloat_emit
	mov r9d, r15d
	sub r9d, r13d
	dec r9d
	movzx eax, byte ptr [rsp + r9]
	cmp eax, 5
	ja .Lfloat_round
	jb .Lfloat_emit
	dec r9d
.Lfloat_round_tie_scan:
	test r9d, r9d
	js .Lfloat_round_even
	cmp byte ptr [rsp + r9], 0
	jne .Lfloat_round
	dec r9d
	jmp .Lfloat_round_tie_scan
.Lfloat_round_even:
	mov r9d, r13d
	dec r9d
	test byte ptr [rsp + r9 + 920], 1
	jz .Lfloat_emit
.Lfloat_round:
	mov r9d, r13d
	dec r9d
.Lfloat_round_carry:
	inc byte ptr [rsp + r9 + 920]
	cmp byte ptr [rsp + r9 + 920], 10
	jb .Lfloat_emit
	mov byte ptr [rsp + r9 + 920], 0
	dec r9d
	jns .Lfloat_round_carry
	mov byte ptr [rsp + 920], 1
	inc r14d
.Lfloat_emit:
	xor ebx, ebx
	cmp byte ptr [rsp + 896], 0
	je .Lfloat_emit_digits
	mov byte ptr [rsp + 800], '-'
	inc ebx
.Lfloat_emit_digits:
	xor r10d, r10d
.Lfloat_emit_digit:
	mov al, byte ptr [rsp + r10 + 920]
	add al, '0'
	mov byte ptr [rsp + rbx + 800], al
	inc ebx
	inc r10d
	cmp r10d, 1
	jne .Lfloat_emit_next_digit
	mov byte ptr [rsp + rbx + 800], '.'
	inc ebx
.Lfloat_emit_next_digit:
	cmp r10d, r13d
	jb .Lfloat_emit_digit
	mov byte ptr [rsp + rbx + 800], 'e'
	inc ebx
	mov eax, r14d
	mov dl, '+'
	test eax, eax
	jns .Lfloat_emit_exponent_sign
	neg eax
	mov dl, '-'
.Lfloat_emit_exponent_sign:
	mov byte ptr [rsp + rbx + 800], dl
	inc ebx
	xor r15d, r15d
	mov r11d, 10
.Lfloat_exponent_digit:
	xor edx, edx
	div r11d
	add dl, '0'
	mov byte ptr [rsp + r15 + 960], dl
	inc r15d
	test eax, eax
	jnz .Lfloat_exponent_digit
.Lfloat_exponent_copy:
	dec r15d
	mov al, byte ptr [rsp + r15 + 960]
	mov byte ptr [rsp + rbx + 800], al
	inc ebx
	test r15d, r15d
	jnz .Lfloat_exponent_copy
	jmp .Lfloat_write
.Lfloat_special:
	mov rax, 0x000fffffffffffff
	and rax, rbx
	xor ebx, ebx
	cmp byte ptr [rsp + 896], 0
	je .Lfloat_special_word
	mov byte ptr [rsp + 800], '-'
	inc ebx
.Lfloat_special_word:
	test rax, rax
	jnz .Lfloat_nan
	mov word ptr [rsp + rbx + 800], 0x6e69
	mov byte ptr [rsp + rbx + 802], 'f'
	jmp .Lfloat_special_length
.Lfloat_nan:
	mov word ptr [rsp + rbx + 800], 0x616e
	mov byte ptr [rsp + rbx + 802], 'n'
.Lfloat_special_length:
	add ebx, 3
	jmp .Lfloat_write
.Lfloat_zero:
	xor ebx, ebx
	cmp byte ptr [rsp + 896], 0
	je .Lfloat_zero_digit
	mov byte ptr [rsp + 800], '-'
	inc ebx
.Lfloat_zero_digit:
	mov byte ptr [rsp + rbx + 800], '0'
	inc ebx
.Lfloat_write:
	lea rdi, [rsp + 800]
	mov rsi, rbx
	call fmt_write
	add rsp, 1032
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	ret

	.section .note.GNU-stack,"",@progbits
