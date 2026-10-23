	.intel_syntax noprefix
	.section .rodata
.Lq_arch:
	.asciz "general.architecture"
.Lq_layers:
	.asciz "qwen2.block_count"
.Lq_width:
	.asciz "qwen2.embedding_length"
.Lq_ff:
	.asciz "qwen2.feed_forward_length"
.Lq_heads:
	.asciz "qwen2.attention.head_count"
.Lq_kv:
	.asciz "qwen2.attention.head_count_kv"
.Lq_context:
	.asciz "qwen2.context_length"
.Lq_eps:
	.asciz "qwen2.attention.layer_norm_rms_epsilon"
.Lq_base:
	.asciz "qwen2.rope.freq_base"
.Lq_rope:
	.asciz "qwen2.rope.dimension_count"
.Lq_embedding:
	.asciz "token_embd.weight"
	.balign 8
.Lq_fields:
	.quad .Lq_layers, .Lq_width, .Lq_ff, .Lq_heads, .Lq_kv, .Lq_context, .Lq_eps, .Lq_base
	.text
	.globl qwen_config
	.type qwen_config, @function
qwen_config:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 64
	mov r12, rdi
	mov r13, rsi
	mov r14, rdx
	xor eax, eax
	mov rdi, r14
	mov ecx, 6
	rep stosq
	mov rdi, r12
	mov rsi, r13
	lea rdx, [rip + .Lq_arch]
	call gguf_meta_lookup
	test rax, rax
	jle .Lq_bad
	cmp edx, 8
	jne .Lq_bad
	cmp rcx, 5
	jne .Lq_unsupported
	cmp dword ptr [rax], 0x6e657771
	jne .Lq_unsupported
	cmp byte ptr [rax + 4], '2'
	jne .Lq_unsupported
	xor r15d, r15d
	lea rbx, [rip + .Lq_fields]
.Lq_field:
	mov rdi, r12
	mov rsi, r13
	mov rdx, [rbx + r15 * 8]
	call gguf_meta_lookup
	test rax, rax
	js .Lq_bad
	jnz .Lq_present
	cmp r15d, 7
	jne .Lq_bad
	mov dword ptr [r14 + 28], 0x461c4000
	jmp .Lq_next
.Lq_present:
	cmp rcx, 1
	jne .Lq_bad
	cmp r15d, 6
	jae .Lq_float_type
	cmp edx, 4
	jne .Lq_bad
	jmp .Lq_payload
.Lq_float_type:
	cmp edx, 6
	jne .Lq_bad
.Lq_payload:
	mov rcx, rax
	sub rcx, r12
	jc .Lq_bad
	add rcx, 4
	jc .Lq_bad
	cmp rcx, r13
	ja .Lq_bad
	mov eax, [rax]
	test eax, eax
	jz .Lq_bad
	cmp r15d, 6
	jb .Lq_store
	test eax, eax
	js .Lq_bad
	cmp eax, 0x7f800000
	jae .Lq_bad
.Lq_store:
	mov [r14 + r15 * 4], eax
.Lq_next:
	inc r15d
	cmp r15d, 8
	jb .Lq_field
	cmp dword ptr [r14 + 28], 0x3f800000
	jb .Lq_bad
	mov eax, [r14 + 4]
	xor edx, edx
	div dword ptr [r14 + 12]
	test edx, edx
	jnz .Lq_bad
	test eax, eax
	jz .Lq_bad
	mov [r14 + 32], eax
	mov [r14 + 36], eax
	mov eax, [r14 + 12]
	xor edx, edx
	div dword ptr [r14 + 16]
	test edx, edx
	jnz .Lq_bad
	test eax, eax
	jz .Lq_bad
	mov rdi, r12
	mov rsi, r13
	lea rdx, [rip + .Lq_rope]
	call gguf_meta_lookup
	test rax, rax
	js .Lq_bad
	jz .Lq_rope_ready
	cmp edx, 4
	jne .Lq_bad
	cmp rcx, 1
	jne .Lq_bad
	mov rcx, rax
	sub rcx, r12
	jc .Lq_bad
	add rcx, 4
	jc .Lq_bad
	cmp rcx, r13
	ja .Lq_bad
	mov eax, [rax]
	mov [r14 + 36], eax
.Lq_rope_ready:
	mov eax, [r14 + 36]
	test eax, eax
	jz .Lq_bad
	test eax, 1
	jnz .Lq_bad
	cmp eax, [r14 + 32]
	ja .Lq_bad
	mov rdi, r12
	mov rsi, r13
	lea rdx, [rip + .Lq_embedding]
	mov rcx, rsp
	call gguf_tensor_lookup
	test rax, rax
	jnz .Lq_bad
	cmp dword ptr [rsp + 24], 2
	jne .Lq_bad
	mov rax, [rsp + 16]
	mov ecx, [r14 + 4]
	cmp [rax], rcx
	jne .Lq_bad
	mov rcx, [rax + 8]
	test rcx, rcx
	jz .Lq_bad
	mov edx, ecx
	cmp rcx, rdx
	jne .Lq_bad
	mov [r14 + 40], ecx
	xor eax, eax
	jmp .Lq_return
.Lq_bad:
	mov rax, -22
	jmp .Lq_return
.Lq_unsupported:
	mov rax, -95
.Lq_return:
	add rsp, 64
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen_config, . - qwen_config
	.section .note.GNU-stack,"",@progbits
