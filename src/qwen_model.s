	.intel_syntax noprefix
	.include "src/qwen_layout.inc"
	.section .rodata
.Lmodel_embedding:
	.asciz "token_embd.weight"
.Lmodel_norm:
	.asciz "output_norm.weight"
.Lmodel_output:
	.asciz "output.weight"
.Lblock_prefix:
	.asciz "blk."
.Lslot0: .asciz ".attn_norm.weight"
.Lslot1: .asciz ".attn_q.weight"
.Lslot2: .asciz ".attn_q.bias"
.Lslot3: .asciz ".attn_k.weight"
.Lslot4: .asciz ".attn_k.bias"
.Lslot5: .asciz ".attn_v.weight"
.Lslot6: .asciz ".attn_v.bias"
.Lslot7: .asciz ".attn_output.weight"
.Lslot8: .asciz ".ffn_norm.weight"
.Lslot9: .asciz ".ffn_gate.weight"
.Lslot10: .asciz ".ffn_up.weight"
.Lslot11: .asciz ".ffn_down.weight"
.Lkernel0: .asciz "recipe_matvec_f32"
.Lkernel1: .asciz "recipe_matvec_q8_0"
.Lkernel2: .asciz "recipe_matvec_q4_k"
.Lkernel3: .asciz "recipe_matvec_q6_k"
.Lkernel4: .asciz "recipe_add"
.Lkernel5: .asciz "recipe_rmsnorm"
.Lkernel6: .asciz "recipe_silu_mul"
.Lkernel7: .asciz "recipe_rope"
.Lkernel8: .asciz "recipe_attention_scores"
.Lkernel9: .asciz "recipe_attention_softmax"
.Lkernel10: .asciz "recipe_attention_values"
.Lmodel_add:
	.asciz "add.f32"
	.balign 8
.Lslot_names:
	.quad .Lslot0,.Lslot1,.Lslot2,.Lslot3,.Lslot4,.Lslot5,.Lslot6,.Lslot7,.Lslot8,.Lslot9,.Lslot10,.Lslot11
.Lkernel_emitters:
	.quad ptx_emit_matvec_f32,.Lkernel0
	.quad ptx_emit_matvec_q8_0,.Lkernel1
	.quad ptx_emit_matvec_q4_k,.Lkernel2
	.quad ptx_emit_matvec_q6_k_parallel,.Lkernel3
	.quad ptx_emit_elementwise,.Lkernel4
	.quad ptx_emit_transformer,.Lkernel5
	.quad ptx_emit_transformer,.Lkernel6
	.quad ptx_emit_transformer,.Lkernel7
	.quad ptx_emit_attention,.Lkernel8
	.quad ptx_emit_attention,.Lkernel9
	.quad ptx_emit_attention,.Lkernel10
.Lhost_buffer_sizes:
	.long 0,12,13,9
	.text
	.globl qwen_open_cpu
	.type qwen_open_cpu, @function
# (model path, capacity, emitted module path, out model)
qwen_open_cpu:
	mov r8, rdx
	mov edx, esi
	xor esi, esi
	mov r9d, 1
	jmp .Lmodel_construct
	.size qwen_open_cpu, . - qwen_open_cpu
	.globl qwen_open
	.type qwen_open, @function
qwen_open:
	xor r8d, r8d
	xor r9d, r9d
.Lmodel_construct:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 168
	mov r12, rdi
	mov r13d, esi
	mov r14d, edx
	mov r15, rcx
	mov [rsp + 16], r8
	mov [rsp + 24], r9d
	mov qword ptr [r15], 0
	mov qword ptr [rsp], 0
	mov edi, QM_SIZE
	call heap_alloc
	test rax, rax
	js .Lmodel_return
	mov rbx, rax
	mov rdi, rax
	xor eax, eax
	mov ecx, QM_SIZE / 8
	rep stosq
	mov [rbx + QM_CAPACITY], r14d
	mov eax, [rsp + 24]
	mov [rbx + QM_BACKEND], eax
	mov rdi, r12
	call file_map
	test rax, rax
	jle .Lmodel_error
	mov [rbx + QM_MAP], rax
	mov [rbx + QM_BYTES], rdx
	mov rdi, rax
	mov rsi, rdx
	lea rdx, [rbx + QM_CONFIG]
	call qwen_config
	test rax, rax
	jnz .Lmodel_error
	test r14d, r14d
	jz .Lmodel_shape
	cmp r14d, [rbx + QM_CONTEXT]
	ja .Lmodel_shape
	mov rdi, [rbx + QM_MAP]
	mov rsi, [rbx + QM_BYTES]
	lea rdx, [rip + .Lmodel_embedding]
	lea rcx, [rbx + QM_EMBED]
	call gguf_tensor_lookup
	test rax, rax
	jnz .Lmodel_error
	mov eax, [rbx + QM_LAYERS]
	imul rax, rax, QL_COUNT
	add rax, 3
	mov rcx, [rbx + QM_MAP]
	cmp rax, [rcx + 8]
	ja .Lmodel_shape
	cmp dword ptr [rbx + QM_BACKEND], 1
	jne .Lmodel_cuda
	mov rdi, rbx
	mov rsi, [rsp + 16]
	call cpu_open
	test eax, eax
	jnz .Lmodel_error
	jmp .Lmodel_weights
.Lmodel_cuda:
	lea rdi, [rbx + QM_CUDA]
	mov esi, r13d
	call cuda_open
	test eax, eax
	jnz .Lmodel_error
	mov edi, 65536
	call heap_alloc
	test rax, rax
	js .Lmodel_error
	mov [rsp], rax
	xor r12d, r12d
.Lmodel_kernel:
	mov rdi, [rsp]
	mov esi, [rbx + QM_SM]
	lea r13, [rip + .Lkernel_emitters]
	mov eax, r12d
	shl eax, 4
	add r13, rax
	mov rdx, [r13 + 8]
	lea rcx, [rip + .Lmodel_add]
	call [r13]
	mov eax, r12d
	shl eax, 4
	lea rdi, [rbx + rax + QM_KERNELS]
	mov rsi, [rsp]
	mov rdx, [r13 + 8]
	call cuda_compile
	test eax, eax
	jnz .Lmodel_error
	inc r12d
	cmp r12d, QK_COUNT
	jb .Lmodel_kernel
	mov rdi, [rsp]
	call heap_free
	mov qword ptr [rsp], 0
.Lmodel_weights:
	mov rdi, [rbx + QM_MAP]
	mov rsi, [rbx + QM_BYTES]
	lea rdx, [rip + .Lmodel_norm]
	lea rcx, [rbx + QM_OUTPUT_NORM]
	mov r8d, [rbx + QM_WIDTH]
	xor r9d, r9d
	call .Lmodel_bind_tensor
	test rax, rax
	jnz .Lmodel_error
	mov rdi, [rbx + QM_MAP]
	mov rsi, [rbx + QM_BYTES]
	lea rdx, [rip + .Lmodel_output]
	lea rcx, [rbx + QM_OUTPUT]
	mov r8d, [rbx + QM_WIDTH]
	mov r9d, [rbx + QM_VOCAB]
	call .Lmodel_bind_tensor
	test rax, rax
	jnz .Lmodel_error
	mov edi, [rbx + QM_LAYERS]
	imul rdi, rdi, QL_SIZE
	call heap_alloc
	test rax, rax
	js .Lmodel_error
	mov [rbx + QM_BLOCKS], rax
	mov rdi, rax
	mov ecx, [rbx + QM_LAYERS]
	imul rcx, rcx, QL_SIZE / 8
	xor eax, eax
	rep stosq
	xor ebp, ebp
.Lmodel_layer:
	mov eax, ebp
	imul rax, rax, QL_SIZE
	add rax, [rbx + QM_BLOCKS]
	mov r14, rax
	xor r12d, r12d
.Lmodel_tensor:
	lea rdi, [rsp + 32]
	lea rsi, [rip + .Lblock_prefix]
	call ptx_put
	mov rdi, rax
	mov esi, ebp
	call ptx_put_u32
	mov rdi, rax
	lea rax, [rip + .Lslot_names]
	mov rsi, [rax + r12 * 8]
	call ptx_put
	mov byte ptr [rax], 0
	mov r8d, [rbx + QM_WIDTH]
	mov r9d, r8d
	cmp r12d, 0
	je .Lmodel_vector
	cmp r12d, 2
	je .Lmodel_vector
	cmp r12d, 8
	je .Lmodel_vector
	cmp r12d, 4
	je .Lmodel_kv_vector
	cmp r12d, 6
	je .Lmodel_kv_vector
	cmp r12d, 3
	je .Lmodel_kv_matrix
	cmp r12d, 5
	je .Lmodel_kv_matrix
	cmp r12d, 9
	je .Lmodel_ff_matrix
	cmp r12d, 10
	je .Lmodel_ff_matrix
	cmp r12d, 11
	jne .Lmodel_upload
	mov r8d, [rbx + QM_FF]
	jmp .Lmodel_upload
.Lmodel_ff_matrix:
	mov r9d, [rbx + QM_FF]
	jmp .Lmodel_upload
.Lmodel_kv_matrix:
	mov r9d, [rbx + QM_KV_HEADS]
	imul r9d, [rbx + QM_HEAD_DIM]
	jmp .Lmodel_upload
.Lmodel_kv_vector:
	mov r8d, [rbx + QM_KV_HEADS]
	imul r8d, [rbx + QM_HEAD_DIM]
.Lmodel_vector:
	xor r9d, r9d
.Lmodel_upload:
	mov rdi, [rbx + QM_MAP]
	mov rsi, [rbx + QM_BYTES]
	lea rdx, [rsp + 32]
	mov eax, r12d
	imul eax, eax, QT_SIZE
	lea rcx, [r14 + rax]
	call .Lmodel_bind_tensor
	test rax, rax
	jnz .Lmodel_error
	inc r12d
	cmp r12d, QL_COUNT
	jb .Lmodel_tensor
	inc ebp
	cmp ebp, [rbx + QM_LAYERS]
	jb .Lmodel_layer
	xor r12d, r12d
.Lmodel_buffer:
	mov rdi, rbx
	mov esi, r12d
	call qwen_buffer_bytes
	test rax, rax
	js .Lmodel_error
	mov rsi, rax
	cmp dword ptr [rbx + QM_BACKEND], 1
	jne .Lmodel_device_buffer
	mov rdi, rax
	call heap_alloc
	test rax, rax
	js .Lmodel_error
	mov [rbx + r12 * 8 + QB_HIDDEN], rax
	jmp .Lmodel_buffer_next
.Lmodel_device_buffer:
	lea rdi, [rbx + r12 * 8 + QB_HIDDEN]
	call cuda_alloc
	test eax, eax
	jnz .Lmodel_error
.Lmodel_buffer_next:
	inc r12d
	cmp r12d, QB_COUNT
	jb .Lmodel_buffer
	xor r12d, r12d
.Lmodel_cpu_buffer:
	lea rax, [rip + .Lhost_buffer_sizes]
	mov esi, [rax + r12 * 4]
	mov rdi, rbx
	call qwen_buffer_bytes
	test rax, rax
	js .Lmodel_error
	mov rdi, rax
	call heap_alloc
	test rax, rax
	js .Lmodel_error
	mov [rbx + r12 * 8 + QH_EMBED], rax
	inc r12d
	cmp r12d, 4
	jb .Lmodel_cpu_buffer
	mov [r15], rbx
	xor eax, eax
	jmp .Lmodel_return
.Lmodel_shape:
	mov rax, -22
.Lmodel_error:
	movsxd rax, eax
	test rax, rax
	jnz .Lmodel_error_saved
	mov rax, -22
.Lmodel_error_saved:
	mov [rsp + 8], rax
	mov rdi, [rsp]
	call heap_free
	mov rdi, rbx
	call qwen_close
	mov rax, [rsp + 8]
.Lmodel_return:
	add rsp, 168
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
	.size qwen_open, . - qwen_open
.Lmodel_bind_tensor:
	mov r10d, [rbx + QM_BACKEND]
	jmp qwen_bind_tensor

	.globl qwen_buffer_bytes
	.type qwen_buffer_bytes, @function
qwen_buffer_bytes:
	mov eax, [rdi + QM_WIDTH]
	cmp esi, 3
	je .Lsize_kv
	cmp esi, 6
	je .Lsize_ff
	cmp esi, 7
	je .Lsize_ff
	cmp esi, 8
	je .Lsize_scores
	cmp esi, 9
	je .Lsize_logits
	cmp esi, 10
	je .Lsize_cache
	cmp esi, 11
	je .Lsize_cache
	cmp esi, 12
	jae .Lsize_rope
	jmp .Lsize_bytes
.Lsize_kv:
	mov eax, [rdi + QM_KV_HEADS]
	mov ecx, [rdi + QM_HEAD_DIM]
	imul rax, rcx
	jo .Lsize_bad
	jmp .Lsize_bytes
.Lsize_ff:
	mov eax, [rdi + QM_FF]
	jmp .Lsize_bytes
.Lsize_scores:
	mov eax, [rdi + QM_HEADS]
	mov ecx, [rdi + QM_CAPACITY]
	test ecx, ecx
	jz .Lsize_bad
	add rcx, rcx
	add rcx, 1
	imul rax, rcx
	jo .Lsize_bad
	jmp .Lsize_bytes
.Lsize_logits:
	mov eax, [rdi + QM_VOCAB]
	jmp .Lsize_bytes
.Lsize_cache:
	mov eax, [rdi + QM_KV_HEADS]
	mov ecx, [rdi + QM_HEAD_DIM]
	imul rax, rcx
	jo .Lsize_bad
	mov ecx, [rdi + QM_CAPACITY]
	imul rax, rcx
	jo .Lsize_bad
	mov ecx, [rdi + QM_LAYERS]
	imul rax, rcx
	jo .Lsize_bad
	jmp .Lsize_bytes
.Lsize_rope:
	mov eax, [rdi + QM_ROPE_DIM]
	shr eax, 1
.Lsize_bytes:
	imul rax, rax, 4
	jo .Lsize_bad
	test rax, rax
	jz .Lsize_bad
	ret
.Lsize_bad:
	mov rax, -22
	ret
	.size qwen_buffer_bytes, . - qwen_buffer_bytes

	.globl qwen_close
	.type qwen_close, @function
	.macro close_status
	test eax, eax
	jz 1f
	test r14d, r14d
	cmovz r14d, eax
1:
	.endm
qwen_close:
	push rbx
	push r12
	push r13
	push r14
	sub rsp, 8
	xor r14d, r14d
	mov rbx, rdi
	test rbx, rbx
	jz .Lclose_done
	lea rdi, [rbx + QM_OUTPUT_NORM]
	call qwen_release_tensor
	close_status
	lea rdi, [rbx + QM_OUTPUT]
	call qwen_release_tensor
	close_status
	mov r13, [rbx + QM_BLOCKS]
	test r13, r13
	jz .Lclose_buffers_start
	mov r12d, [rbx + QM_LAYERS]
	imul r12, r12, QL_COUNT
.Lclose_tensor:
	test r12, r12
	jz .Lclose_blocks
	mov rdi, r13
	call qwen_release_tensor
	close_status
	add r13, QT_SIZE
	dec r12
	jmp .Lclose_tensor
.Lclose_blocks:
	mov rdi, [rbx + QM_BLOCKS]
	call heap_free
.Lclose_buffers_start:
	xor r12d, r12d
.Lclose_buffers:
	mov rdi, [rbx + r12 * 8 + QB_HIDDEN]
	test rdi, rdi
	jz .Lclose_buffer_next
	cmp dword ptr [rbx + QM_BACKEND], 1
	jne .Lclose_device_buffer
	call heap_free
	jmp .Lclose_buffer_next
.Lclose_device_buffer:
	call cuda_free
	close_status
.Lclose_buffer_next:
	inc r12d
	cmp r12d, QB_COUNT
	jb .Lclose_buffers
	xor r12d, r12d
.Lclose_kernels:
	mov eax, r12d
	shl eax, 4
	mov rdi, [rbx + rax + QM_KERNELS]
	test rdi, rdi
	jz .Lclose_kernel_next
	cmp dword ptr [rbx + QM_BACKEND], 1
	jne .Lclose_device_kernel
	call dlclose@PLT
	close_status
	jmp .Lclose_cpu_start
.Lclose_device_kernel:
	call cuda_unload
	close_status
.Lclose_kernel_next:
	inc r12d
	cmp r12d, QK_COUNT
	jb .Lclose_kernels
	mov rdi, [rbx + QM_CUDA]
	test rdi, rdi
	jz .Lclose_cpu_start
	call cuda_close
	close_status
.Lclose_cpu_start:
	xor r12d, r12d
.Lclose_cpu:
	mov rdi, [rbx + r12 * 8 + QH_EMBED]
	call heap_free
	inc r12d
	cmp r12d, 4
	jb .Lclose_cpu
	mov rdi, [rbx + QM_MAP]
	mov rsi, [rbx + QM_BYTES]
	call file_unmap
	close_status
	mov rdi, rbx
	call heap_free
.Lclose_done:
	mov eax, r14d
	add rsp, 8
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size qwen_close, . - qwen_close
	.section .note.GNU-stack,"",@progbits
