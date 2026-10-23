	.intel_syntax noprefix
	.globl _start

	.section .rodata
model_path:
	.asciz "/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf"
key_arch:
	.asciz "general.architecture"
key_tokens:
	.asciz "tokenizer.ggml.tokens"
key_missing:
	.asciz "recipe_asm.absent"
tensor_name:
	.asciz "token_embd.weight"

	.section .bss
	.balign 8
map_base:
	.quad 0
map_len:
	.quad 0
payload:
	.quad 0
type:
	.long 0
subtype:
	.long 0
count:
	.quad 0
descriptor:
	.zero 64

	.text
_start:
	lea rdi, [rip + model_path]
	call file_map
	test rax, rax
	js .fail
	mov qword ptr [rip + map_base], rax
	mov qword ptr [rip + map_len], rdx
	mov rdi, rax
	mov rsi, rdx
	lea rdx, [rip + key_arch]
	call gguf_meta_lookup
	test rax, rax
	jz .fail_unmap
	cmp edx, 8
	jne .fail_unmap
	test rcx, rcx
	jz .fail_unmap
	mov rdi, qword ptr [rip + map_base]
	mov rsi, qword ptr [rip + map_len]
	lea rdx, [rip + key_tokens]
	call gguf_meta_lookup
	test rax, rax
	jz .fail_unmap
	cmp edx, 9
	jne .fail_unmap
	cmp r8d, 8
	jne .fail_unmap
	cmp rcx, 151936
	jne .fail_unmap
	mov qword ptr [rip + payload], rax
	cmp qword ptr [rax], 0
	jz .fail_unmap
	cmp qword ptr [rax], 64
	ja .fail_unmap
	mov rdi, qword ptr [rip + map_base]
	mov rsi, qword ptr [rip + map_len]
	lea rdx, [rip + tensor_name]
	lea rcx, [rip + descriptor]
	call gguf_tensor_lookup
	test rax, rax
	jnz .fail_unmap
	cmp dword ptr [rip + descriptor + 24], 2
	jne .fail_unmap
	cmp dword ptr [rip + descriptor + 28], 12
	jne .fail_unmap
	cmp dword ptr [rip + descriptor + 32], 256
	jne .fail_unmap
	cmp dword ptr [rip + descriptor + 36], 144
	jne .fail_unmap
	cmp qword ptr [rip + descriptor + 40], 191439360
	jne .fail_unmap
	cmp qword ptr [rip + descriptor + 56], 131272704
	jne .fail_unmap
	mov rax, qword ptr [rip + descriptor + 16]
	cmp qword ptr [rax], 1536
	jne .fail_unmap
	cmp qword ptr [rax + 8], 151936
	jne .fail_unmap
	mov rax, qword ptr [rip + descriptor + 48]
	mov rdx, qword ptr [rip + map_base]
	cmp rax, rdx
	jb .fail_unmap
	add rax, qword ptr [rip + descriptor + 56]
	jc .fail_unmap
	add rdx, qword ptr [rip + map_len]
	jc .fail_unmap
	cmp rax, rdx
	ja .fail_unmap
	mov rdi, qword ptr [rip + map_base]
	mov rsi, qword ptr [rip + map_len]
	lea rdx, [rip + key_missing]
	call gguf_meta_lookup
	test rax, rax
	jnz .fail_unmap
	mov rdi, qword ptr [rip + map_base]
	mov rsi, qword ptr [rip + map_len]
	lea rdx, [rip + key_missing]
	lea rcx, [rip + descriptor]
	call gguf_tensor_lookup
	cmp rax, -2
	jne .fail_unmap
	cmp qword ptr [rip + descriptor], 0
	jne .fail_unmap
	mov rdi, qword ptr [rip + map_base]
	mov rsi, qword ptr [rip + map_len]
	call file_unmap
	test rax, rax
	jnz .fail
	xor edi, edi
	jmp .exit
.fail_unmap:
	mov rdi, qword ptr [rip + map_base]
	mov rsi, qword ptr [rip + map_len]
	call file_unmap
.fail:
	mov edi, 1
.exit:
	mov eax, 60
	syscall
