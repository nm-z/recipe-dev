	.intel_syntax noprefix
	.include "src/qwen35_layout.inc"
	.section .rodata
.Larch: .asciz "general.architecture"
.Lfields:
	.quad .Llayers,.Lwidth,.Lff,.Lheads,.Lkv,.Lcontext,.Leps,.Lbase
	.quad .Lhd,.Lvd,.Lrope,.Linterval,.Lconv,.Lstate,.Lkh,.Lvh,.Linner
.Llayers: .asciz "qwen35.block_count"
.Lwidth: .asciz "qwen35.embedding_length"
.Lff: .asciz "qwen35.feed_forward_length"
.Lheads: .asciz "qwen35.attention.head_count"
.Lkv: .asciz "qwen35.attention.head_count_kv"
.Lcontext: .asciz "qwen35.context_length"
.Leps: .asciz "qwen35.attention.layer_norm_rms_epsilon"
.Lbase: .asciz "qwen35.rope.freq_base"
.Lhd: .asciz "qwen35.attention.key_length"
.Lvd: .asciz "qwen35.attention.value_length"
.Lrope: .asciz "qwen35.rope.dimension_count"
.Linterval: .asciz "qwen35.full_attention_interval"
.Lconv: .asciz "qwen35.ssm.conv_kernel"
.Lstate: .asciz "qwen35.ssm.state_size"
.Lkh: .asciz "qwen35.ssm.group_count"
.Lvh: .asciz "qwen35.ssm.time_step_rank"
.Linner: .asciz "qwen35.ssm.inner_size"
.Lembed: .asciz "token_embd.weight"
.Lnorm: .asciz "output_norm.weight"
.Loutput: .asciz "output.weight"
.Lprefix: .asciz "blk."
.Lslot_names:
	.quad .Ls0,.Ls1,.Ls2,.Ls3,.Ls4,.Ls5,.Ls6,.Ls7,.Ls8,.Ls9
	.quad .Ls10,.Ls11,.Ls12,.Ls13,.Ls14,.Ls15,.Ls16,.Ls17,.Ls18,.Ls19
.Ls0: .asciz ".attn_norm.weight"
.Ls1: .asciz ".post_attention_norm.weight"
.Ls2: .asciz ".ffn_gate.weight"
.Ls3: .asciz ".ffn_up.weight"
.Ls4: .asciz ".ffn_down.weight"
.Ls5: .asciz ".attn_qkv.weight"
.Ls6: .asciz ".attn_gate.weight"
.Ls7: .asciz ".ssm_alpha.weight"
.Ls8: .asciz ".ssm_beta.weight"
.Ls9: .asciz ".ssm_dt.bias"
.Ls10: .asciz ".ssm_a"
.Ls11: .asciz ".ssm_conv1d.weight"
.Ls12: .asciz ".ssm_norm.weight"
.Ls13: .asciz ".ssm_out.weight"
.Ls14: .asciz ".attn_q.weight"
.Ls15: .asciz ".attn_k.weight"
.Ls16: .asciz ".attn_v.weight"
.Ls17: .asciz ".attn_q_norm.weight"
.Ls18: .asciz ".attn_k_norm.weight"
.Ls19: .asciz ".attn_output.weight"
	.text
	.globl qwen35_config
	.type qwen35_config,@function
qwen35_config:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, QT_SIZE
	mov r12, rdi
	mov r13, rsi
	mov r14, rdx
	xor eax, eax
	mov rdi, r14
	mov ecx, C35_SIZE/8
	rep stosq
	mov rdi, r12
	mov rsi, r13
	lea rdx, [rip + .Larch]
	call gguf_meta_lookup
	test rax, rax
	jle .Lconfig_bad
	cmp edx, 8
	jne .Lconfig_bad
	cmp rcx, 6
	jne .Lconfig_unsupported
	cmp dword ptr [rax], 0x6e657771
	jne .Lconfig_unsupported
	cmp word ptr [rax + 4], 0x3533
	jne .Lconfig_unsupported
	xor r15d, r15d
	lea rbx, [rip + .Lfields]
.Lconfig_field:
	mov rdi, r12
	mov rsi, r13
	mov rdx, [rbx + r15*8]
	call gguf_meta_lookup
	test rax, rax
	jle .Lconfig_bad
	cmp rcx, 1
	jne .Lconfig_bad
	cmp r15d, 6
	je .Lconfig_float
	cmp r15d, 7
	je .Lconfig_float
	cmp edx, 4
	jne .Lconfig_bad
	mov eax, [rax]
	test eax, eax
	jz .Lconfig_bad
	jmp .Lconfig_store
.Lconfig_float:
	cmp edx, 6
	jne .Lconfig_bad
	mov eax, [rax]
	test eax, eax
	jle .Lconfig_bad
	cmp eax, 0x7f800000
	jae .Lconfig_bad
.Lconfig_store:
	mov [r14 + r15*4], eax
	inc r15d
	cmp r15d, 17
	jb .Lconfig_field
	mov eax, [r14 + C35_HEAD_DIM]
	cmp eax, [r14 + C35_VALUE_DIM]
	jne .Lconfig_unsupported
	cmp eax, [r14 + C35_ROPE]
	jb .Lconfig_bad
	test dword ptr [r14 + C35_ROPE], 1
	jnz .Lconfig_bad
	mov eax, [r14 + C35_HEADS]
	xor edx, edx
	div dword ptr [r14 + C35_KV_HEADS]
	test edx, edx
	jnz .Lconfig_bad
	mov eax, [r14 + C35_VALUE_HEADS]
	xor edx, edx
	div dword ptr [r14 + C35_KEY_HEADS]
	test edx, edx
	jnz .Lconfig_bad
	mov eax, [r14 + C35_VALUE_HEADS]
	mov edx, [r14 + C35_STATE]
	imul rax, rdx
	mov edx, [r14 + C35_INNER]
	cmp rax, rdx
	jne .Lconfig_unsupported
	mov rdi, r12
	mov rsi, r13
	lea rdx, [rip + .Lembed]
	mov rcx, rsp
	call gguf_tensor_lookup
	test rax, rax
	jnz .Lconfig_bad
	cmp dword ptr [rsp + QT_RANK], 2
	jne .Lconfig_bad
	mov rax, [rsp + QT_DIMS]
	mov edx, [r14 + C35_WIDTH]
	cmp [rax], rdx
	jne .Lconfig_bad
	mov rcx, [rax + 8]
	test rcx, rcx
	jz .Lconfig_bad
	mov edx, ecx
	cmp rcx, rdx
	jne .Lconfig_bad
	mov [r14 + C35_VOCAB], ecx
	xor eax, eax
	jmp .Lconfig_return
.Lconfig_unsupported:
	mov rax, -95
	jmp .Lconfig_return
.Lconfig_bad:
	mov rax, -22
.Lconfig_return:
	add rsp, QT_SIZE
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen35_config,.-qwen35_config
# Bind one tensor: model, name, tensor, columns, rows (zero means vector).
.Lbind:
	push rbx
	push r12
	push r13
	mov rbx, rdx
	mov r12d, ecx
	mov r13d, r8d
	mov rdx, rsi
	mov rsi, [rdi + Q35_BYTES]
	mov rdi, [rdi + Q35_MAP]
	mov rcx, rbx
	call gguf_tensor_lookup
	test rax, rax
	jnz .Lbind_done
	mov rax, [rbx + QT_DIMS]
	cmp [rax], r12
	jne .Lbind_bad
	test r13d, r13d
	jz .Lbind_vector
	cmp dword ptr [rbx + QT_RANK], 2
	jne .Lbind_bad
	cmp [rax + 8], r13
	jne .Lbind_bad
	jmp .Lbind_ok
.Lbind_vector:
	cmp dword ptr [rbx + QT_RANK], 1
	jne .Lbind_bad
	cmp dword ptr [rbx + QT_TYPE], 0
	jne .Lbind_bad
.Lbind_ok:
	xor eax, eax
	jmp .Lbind_done
.Lbind_bad:
	mov rax, -22
.Lbind_done:
	pop r13
	pop r12
	pop rbx
	ret
	.globl qwen35_prepare
	.type qwen35_prepare,@function
qwen35_prepare:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 152
	mov [rsp + 128], rdi
	mov [rsp + 136], esi
	mov [rsp + 144], rdx
	mov qword ptr [rdx], 0
	mov edi, Q35_SIZE
	call heap_alloc
	test rax, rax
	js .Lprepare_done
	mov rbx, rax
	mov rdi, rax
	xor eax, eax
	mov ecx, Q35_SIZE/8
	rep stosq
	mov rdi, [rsp + 128]
	call file_map
	test rax, rax
	jle .Lprepare_fail
	mov [rbx + Q35_MAP], rax
	mov [rbx + Q35_BYTES], rdx
	mov rdi, rax
	mov rsi, rdx
	lea rdx, [rbx + Q35_CONFIG]
	call qwen35_config
	test rax, rax
	jnz .Lprepare_fail
	lea r13, [rbx + Q35_CONFIG]
	mov eax, [r13 + C35_LAYERS]
	imul rax, rax, 11
	add rax, 3
	mov rcx, [rbx + Q35_MAP]
	cmp rax, [rcx + 8]
	ja .Lprepare_bad
	mov eax, [rsp + 136]
	test eax, eax
	jz .Lprepare_bad
	cmp eax, [r13 + C35_CONTEXT]
	ja .Lprepare_bad
	mov [rbx + Q35_CAPACITY], eax
	mov rdi, rbx
	lea rsi, [rip + .Lembed]
	lea rdx, [rbx + Q35_EMBED]
	mov ecx, [r13 + C35_WIDTH]
	mov r8d, [r13 + C35_VOCAB]
	call .Lbind
	test rax, rax
	jnz .Lprepare_fail
	mov rdi, rbx
	lea rsi, [rip + .Lnorm]
	lea rdx, [rbx + Q35_NORM]
	mov ecx, [r13 + C35_WIDTH]
	xor r8d, r8d
	call .Lbind
	test rax, rax
	jnz .Lprepare_fail
	mov rdi, rbx
	lea rsi, [rip + .Loutput]
	lea rdx, [rbx + Q35_OUTPUT]
	mov ecx, [r13 + C35_WIDTH]
	mov r8d, [r13 + C35_VOCAB]
	call .Lbind
	test rax, rax
	jnz .Lprepare_fail
	mov edi, [r13 + C35_LAYERS]
	imul rdi, rdi, B35_SIZE
	call heap_alloc
	test rax, rax
	js .Lprepare_fail
	mov [rbx + Q35_BLOCKS], rax
	mov rdi, rax
	mov ecx, [r13 + C35_LAYERS]
	imul rcx, rcx, B35_SIZE/8
	xor eax, eax
	rep stosq
	xor ebp, ebp
.Lprepare_layer:
	mov eax, ebp
	inc eax
	xor edx, edx
	div dword ptr [r13 + C35_INTERVAL]
	mov [rsp + 120], edx
	mov eax, ebp
	imul rax, rax, B35_SIZE
	add rax, [rbx + Q35_BLOCKS]
	mov r14, rax
	xor r12d, r12d
.Lprepare_slot:
	cmp r12d, B35_QKV
	jb .Lprepare_name
	cmp dword ptr [rsp + 120], 0
	je .Lprepare_full
	cmp r12d, B35_Q
	jae .Lprepare_next_slot
	jmp .Lprepare_name
.Lprepare_full:
	cmp r12d, B35_Q
	jb .Lprepare_next_slot
.Lprepare_name:
	lea rdi, [rsp]
	lea rsi, [rip + .Lprefix]
	call ptx_put
	mov rdi, rax
	mov esi, ebp
	call ptx_put_u32
	mov rdi, rax
	lea rax, [rip + .Lslot_names]
	mov rsi, [rax + r12*8]
	call ptx_put
	mov byte ptr [rax], 0
	mov ecx, [r13 + C35_WIDTH]
	xor r8d, r8d
	cmp r12d, B35_GATE
	jb .Lprepare_bind
	cmp r12d, B35_UP
	jbe .Lprepare_ff
	cmp r12d, B35_DOWN
	je .Lprepare_down
	cmp r12d, B35_QKV
	je .Lprepare_qkv
	cmp r12d, B35_ATTN_GATE
	je .Lprepare_gate
	cmp r12d, B35_BETA
	jbe .Lprepare_alpha
	cmp r12d, B35_A
	jbe .Lprepare_decay
	cmp r12d, B35_CONV
	je .Lprepare_conv
	cmp r12d, B35_SSM_NORM
	je .Lprepare_ssm_norm
	cmp r12d, B35_SSM_OUT
	je .Lprepare_ssm_out
	cmp r12d, B35_Q
	je .Lprepare_q
	cmp r12d, B35_V
	jbe .Lprepare_kv
	cmp r12d, B35_K_NORM
	jbe .Lprepare_qk_norm
	mov r8d, ecx
	mov eax, [r13 + C35_HEADS]
	mul dword ptr [r13 + C35_HEAD_DIM]
	test edx, edx
	jnz .Lprepare_bad
	mov ecx, eax
	jmp .Lprepare_bind
.Lprepare_ff:
	mov r8d, [r13 + C35_FF]
	jmp .Lprepare_bind
.Lprepare_down:
	mov r8d, ecx
	mov ecx, [r13 + C35_FF]
	jmp .Lprepare_bind
.Lprepare_qkv:
	mov eax, [r13 + C35_KEY_HEADS]
	mul dword ptr [r13 + C35_STATE]
	test edx, edx
	jnz .Lprepare_bad
	add eax, eax
	jc .Lprepare_bad
	add eax, [r13 + C35_INNER]
	jc .Lprepare_bad
	mov r8d, eax
	jmp .Lprepare_bind
.Lprepare_gate:
	mov r8d, [r13 + C35_INNER]
	jmp .Lprepare_bind
.Lprepare_alpha:
	mov r8d, [r13 + C35_VALUE_HEADS]
	jmp .Lprepare_bind
.Lprepare_decay:
	mov ecx, [r13 + C35_VALUE_HEADS]
	jmp .Lprepare_bind
.Lprepare_conv:
	mov eax, [r13 + C35_KEY_HEADS]
	mul dword ptr [r13 + C35_STATE]
	test edx, edx
	jnz .Lprepare_bad
	add eax, eax
	jc .Lprepare_bad
	add eax, [r13 + C35_INNER]
	jc .Lprepare_bad
	mov r8d, eax
	mov ecx, [r13 + C35_CONV]
	jmp .Lprepare_bind
.Lprepare_ssm_norm:
	mov ecx, [r13 + C35_STATE]
	jmp .Lprepare_bind
.Lprepare_ssm_out:
	mov r8d, ecx
	mov ecx, [r13 + C35_INNER]
	jmp .Lprepare_bind
.Lprepare_q:
	mov eax, [r13 + C35_HEADS]
	mul dword ptr [r13 + C35_HEAD_DIM]
	test edx, edx
	jnz .Lprepare_bad
	add eax, eax
	jc .Lprepare_bad
	mov r8d, eax
	jmp .Lprepare_bind
.Lprepare_kv:
	mov eax, [r13 + C35_KV_HEADS]
	mul dword ptr [r13 + C35_HEAD_DIM]
	test edx, edx
	jnz .Lprepare_bad
	mov r8d, eax
	jmp .Lprepare_bind
.Lprepare_qk_norm:
	mov ecx, [r13 + C35_HEAD_DIM]
.Lprepare_bind:
	mov rdi, rbx
	lea rsi, [rsp]
	mov eax, r12d
	imul eax, eax, QT_SIZE
	lea rdx, [r14 + rax]
	call .Lbind
	test rax, rax
	jnz .Lprepare_fail
	cmp r12d, B35_A
	jne .Lprepare_next_slot
	mov rax, [r14 + B35_A*QT_SIZE + QT_CPU]
	xor ecx, ecx
.Lprepare_negative_decay:
	mov edx, [rax + rcx*4]
	test edx, edx
	jns .Lprepare_bad
	and edx, 0x7fffffff
	jz .Lprepare_bad
	cmp edx, 0x7f800000
	jae .Lprepare_bad
	inc ecx
	cmp ecx, [r13 + C35_VALUE_HEADS]
	jb .Lprepare_negative_decay
.Lprepare_next_slot:
	inc r12d
	cmp r12d, B35_COUNT
	jb .Lprepare_slot
	inc ebp
	cmp ebp, [r13 + C35_LAYERS]
	jb .Lprepare_layer
	mov rax, [rsp + 144]
	mov [rax], rbx
	xor eax, eax
	jmp .Lprepare_done
.Lprepare_bad:
	mov rax, -22
.Lprepare_fail:
	test rax, rax
	jnz .Lprepare_save
	mov rax, -22
.Lprepare_save:
	mov [rsp + 128], rax
	mov rdi, rbx
	call qwen35_release
	mov rax, [rsp + 128]
.Lprepare_done:
	add rsp, 152
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen35_prepare,.-qwen35_prepare
	.globl qwen35_release
	.type qwen35_release,@function
qwen35_release:
	push rbx
	push r12
	sub rsp, 8
	mov rbx, rdi
	xor r12d, r12d
	test rdi, rdi
	jz .Lrelease_done
	mov rdi, [rbx + Q35_BLOCKS]
	call heap_free
	mov rdi, [rbx + Q35_MAP]
	test rdi, rdi
	jz .Lrelease_model
	mov rsi, [rbx + Q35_BYTES]
	call file_unmap
	mov r12, rax
.Lrelease_model:
	mov rdi, rbx
	call heap_free
.Lrelease_done:
	mov rax, r12
	add rsp, 8
	pop r12
	pop rbx
	ret
	.size qwen35_release,.-qwen35_release
	.globl qwen35_rows
	.type qwen35_rows,@function
qwen35_rows:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12d, esi
	mov r13d, edx
	mov r8, rcx
	cmp rcx, rdi
	je .Lrows_bad
	mov rdi, rcx
	xor eax, eax
	mov ecx, Q35_VIEW_SIZE/8
	rep stosq
	cmp dword ptr [rbx + QT_RANK], 2
	jne .Lrows_bad
	test r13d, r13d
	jz .Lrows_bad
	mov rax, [rbx + QT_DIMS]
	mov r9, [rax]
	lea rdx, [r12 + r13]
	cmp rdx, [rax + 8]
	ja .Lrows_range
	mov ecx, [rbx + QT_BLOCK]
	test ecx, ecx
	jz .Lrows_bad
	mov rax, r9
	xor edx, edx
	div rcx
	test rdx, rdx
	jnz .Lrows_bad
	mov ecx, [rbx + QT_STRIDE]
	test ecx, ecx
	jz .Lrows_bad
	mul rcx
	test rdx, rdx
	jnz .Lrows_bad
	mov r10, rax
	mul r12
	test rdx, rdx
	jnz .Lrows_bad
	mov r11, rax
	mov rax, r10
	mul r13
	test rdx, rdx
	jnz .Lrows_bad
	mov rcx, r11
	add rcx, rax
	jc .Lrows_bad
	cmp rcx, [rbx + QT_BYTES]
	ja .Lrows_bad
	mov [r8 + QT_BYTES], rax
	add r11, [rbx + QT_CPU]
	jc .Lrows_bad
	mov [r8 + QT_CPU], r11
	mov rax, [rbx + QT_RANK]
	mov [r8 + QT_RANK], rax
	mov rax, [rbx + QT_BLOCK]
	mov [r8 + QT_BLOCK], rax
	lea rax, [r8 + QT_SIZE]
	mov [r8 + QT_DIMS], rax
	mov [r8 + QT_SIZE], r9
	mov [r8 + QT_SIZE + 8], r13
	xor eax, eax
	jmp .Lrows_return
.Lrows_bad:
	mov rax, -22
	jmp .Lrows_return
.Lrows_range:
	mov rax, -34
.Lrows_return:
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen35_rows,.-qwen35_rows
	.section .note.GNU-stack,"",@progbits
