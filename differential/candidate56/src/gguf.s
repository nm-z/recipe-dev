	.intel_syntax noprefix
	.globl gguf_main
	.globl gguf_meta_lookup
	.globl gguf_tensor_lookup

	.section .rodata
gguf_bad_magic:
	.ascii "gguf: invalid GGUF file\n"
	.set gguf_bad_magic_len, . - gguf_bad_magic
gguf_map_error:
	.ascii "gguf: cannot map input file\n"
	.set gguf_map_error_len, . - gguf_map_error
gguf_usage_error:
	.ascii "usage: recipe gguf PATH...\n"
	.set gguf_usage_error_len, . - gguf_usage_error
gguf_shard_error:
	.ascii "gguf: split count requires a numbered shard path or explicit paths\n"
	.set gguf_shard_error_len, . - gguf_shard_error
gguf_size_label:
	.asciz "file_size="
gguf_key_alignment:
	.ascii "general.alignment"
gguf_key_split_count:
	.ascii "split.count"
gguf_key_split_no:
	.ascii "split.no"

	.section .bss
	.balign 8
gguf_path:
	.quad 0
gguf_map:
	.quad 0
gguf_size:
	.quad 0
gguf_end:
	.quad 0
gguf_cursor:
	.quad 0
gguf_tensor_count:
	.quad 0
gguf_kv_count:
	.quad 0
gguf_name_ptr:
	.quad 0
gguf_name_len:
	.quad 0
gguf_meta_ptr:
	.quad 0
gguf_meta_len:
	.quad 0
gguf_offset:
	.quad 0
gguf_data_start:
	.quad 0
gguf_dims_ptr:
	.quad 0
gguf_lookup_name_len:
	.quad 0
gguf_lookup_array_count:
	.quad 0
gguf_lookup_found:
	.long 0
gguf_api_lock_word:
	.long 0
gguf_data_bytes:
	.quad 0
gguf_elements:
	.quad 0
gguf_alignment:
	.quad 0
gguf_split_count:
	.quad 0
gguf_split_no:
	.quad 0
gguf_block_size:
	.quad 0
gguf_type_size:
	.quad 0
gguf_num_buf:
	.zero 32
gguf_dims:
	.zero 128
gguf_dims_count:
	.long 0
gguf_meta_type:
	.long 0
gguf_depth:
	.long 0
gguf_char:
	.byte 0
gguf_path_buffer:
	.zero 4096
gguf_path_length:
	.quad 0
gguf_shard_count:
	.quad 0
gguf_shard_digits:
	.quad 0

	.text
# gguf_main receives argv[0] of PATH... in rdi and the path count in rsi.
gguf_main:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov r12, rdi
	mov r13, rsi
	mov r15, rsi
	test r13, r13
	jz .gguf_usage
	cmp r15, 1
	jne .gguf_path_loop
	mov rdi, qword ptr [r12]
	call gguf_discover_shards
	test rax, rax
	jz .gguf_path_loop
	mov qword ptr [rip + gguf_shard_count], rdx
	mov qword ptr [rip + gguf_shard_digits], rcx
	mov rsi, qword ptr [r12]
	lea rdi, [rip + gguf_path_buffer]
	mov rcx, qword ptr [rip + gguf_path_length]
	inc rcx
	cld
	rep movsb
	mov r14d, 1
.gguf_discovered_loop:
	mov edi, r14d
	call gguf_make_shard_path
	test rax, rax
	jz .gguf_shard_error
	mov qword ptr [rip + gguf_path], rax
	call gguf_process_path
	test eax, eax
	jnz .gguf_exit
	mov rax, qword ptr [rip + gguf_split_count]
	cmp rax, qword ptr [rip + gguf_shard_count]
	jne .gguf_shard_error
	inc r14
	cmp r14, qword ptr [rip + gguf_shard_count]
	jbe .gguf_discovered_loop
	xor eax, eax
	jmp .gguf_exit
.gguf_path_loop:
	mov rdi, qword ptr [r12]
	mov qword ptr [rip + gguf_path], rdi
	call gguf_process_path
	test eax, eax
	jnz .gguf_exit
	cmp r15, 1
	jne .gguf_next_path
	cmp qword ptr [rip + gguf_split_count], 1
	ja .gguf_shard_error
.gguf_next_path:
	add r12, 8
	dec r13
	jnz .gguf_path_loop
	xor eax, eax
	jmp .gguf_exit
.gguf_shard_error:
	mov edi, 2
	lea rsi, [rip + gguf_shard_error]
	mov edx, gguf_shard_error_len
	call gguf_write_all
	mov eax, 1
	jmp .gguf_exit
.gguf_usage:
	mov edi, 2
	lea rsi, [rip + gguf_usage_error]
	mov edx, gguf_usage_error_len
	call gguf_write_all
	mov eax, 2
.gguf_exit:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret

gguf_discover_shards:
	push rbx
	mov rbx, rdi
	xor r8d, r8d
.gguf_discover_length:
	cmp byte ptr [rbx + r8], 0
	je .gguf_discover_length_done
	inc r8
	cmp r8, 4095
	ja .gguf_discover_none
	jmp .gguf_discover_length
.gguf_discover_length_done:
	mov qword ptr [rip + gguf_path_length], r8
	xor r9d, r9d
.gguf_discover_scan:
	lea rax, [r9 + 9]
	cmp rax, r8
	ja .gguf_discover_none
	cmp byte ptr [rbx + r9], '-'
	jne .gguf_discover_next
	cmp byte ptr [rbx + r9 + 1], 'o'
	jne .gguf_discover_next
	cmp byte ptr [rbx + r9 + 2], 'f'
	jne .gguf_discover_next
	cmp byte ptr [rbx + r9 + 3], '-'
	jne .gguf_discover_next
	cmp r9, 5
	jb .gguf_discover_next
	cmp byte ptr [rbx + r9 + 9], '.'
	je .gguf_discover_digits
	cmp byte ptr [rbx + r9 + 9], 0
	jne .gguf_discover_next
.gguf_discover_digits:
	mov rax, r9
	sub rax, 5
	mov ecx, 5
	xor r10d, r10d
.gguf_discover_shard_digit:
	movzx edx, byte ptr [rbx + rax]
	cmp dl, '0'
	jb .gguf_discover_next
	cmp dl, '9'
	ja .gguf_discover_next
	imul r10d, r10d, 10
	sub edx, '0'
	add r10d, edx
	inc rax
	loop .gguf_discover_shard_digit
	lea rax, [r9 + 4]
	mov ecx, 5
	xor r11d, r11d
.gguf_discover_count_digit:
	movzx edx, byte ptr [rbx + rax]
	cmp dl, '0'
	jb .gguf_discover_next
	cmp dl, '9'
	ja .gguf_discover_next
	imul r11d, r11d, 10
	sub edx, '0'
	add r11d, edx
	inc rax
	loop .gguf_discover_count_digit
	cmp r11d, 2
	jb .gguf_discover_next
	cmp r10d, 1
	jb .gguf_discover_next
	cmp r10d, r11d
	ja .gguf_discover_next
	mov eax, 1
	mov edx, r11d
	lea rcx, [r9 - 5]
	pop rbx
	ret
.gguf_discover_next:
	inc r9
	jmp .gguf_discover_scan
.gguf_discover_none:
	xor eax, eax
	xor edx, edx
	xor ecx, ecx
	pop rbx
	ret

gguf_make_shard_path:
	push rbx
	mov rax, rdi
	mov rbx, 10
	lea rsi, [rip + gguf_path_buffer]
	add rsi, qword ptr [rip + gguf_shard_digits]
	add rsi, 5
	mov ecx, 5
.gguf_make_shard_digit:
	xor edx, edx
	div rbx
	add dl, '0'
	dec rsi
	mov byte ptr [rsi], dl
	loop .gguf_make_shard_digit
	test rax, rax
	jnz .gguf_make_shard_bad
	lea rax, [rip + gguf_path_buffer]
	pop rbx
	ret
.gguf_make_shard_bad:
	xor eax, eax
	pop rbx
	ret

gguf_process_path:
	push rbx
	mov rdi, qword ptr [rip + gguf_path]
	call file_map
	test rax, rax
	js .gguf_process_map_error
	test rdx, rdx
	jz .gguf_process_map_error
	mov qword ptr [rip + gguf_map], rax
	mov qword ptr [rip + gguf_size], rdx
	lea rdi, [rip + gguf_size_label]
	call fmt_str
	mov rdi, qword ptr [rip + gguf_size]
	call fmt_u64
	call fmt_newline
	mov rax, qword ptr [rip + gguf_map]
	mov rdx, qword ptr [rip + gguf_size]
	mov rcx, rax
	add rcx, rdx
	jc .gguf_process_unmap_bad
	mov qword ptr [rip + gguf_end], rcx
	mov qword ptr [rip + gguf_cursor], rax
	call gguf_parse_file
	test eax, eax
	jnz .gguf_process_parse_bad
	mov rdi, qword ptr [rip + gguf_map]
	mov rsi, qword ptr [rip + gguf_size]
	call file_unmap
	xor eax, eax
	jmp .gguf_process_return
.gguf_process_unmap_bad:
	mov rdi, rax
	mov rsi, rdx
	call file_unmap
.gguf_process_parse_bad:
	mov edi, 2
	lea rsi, [rip + gguf_bad_magic]
	mov edx, gguf_bad_magic_len
	call gguf_write_all
	mov eax, 1
	jmp .gguf_process_return
.gguf_process_map_error:
	mov edi, 2
	lea rsi, [rip + gguf_map_error]
	mov edx, gguf_map_error_len
	call gguf_write_all
	mov eax, 1
.gguf_process_return:
	pop rbx
	ret

gguf_parse_file:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov qword ptr [rip + gguf_alignment], 32
	mov qword ptr [rip + gguf_split_count], 1
	mov qword ptr [rip + gguf_split_no], 0
	mov dword ptr [rip + gguf_depth], 0
	mov rax, qword ptr [rip + gguf_cursor]
	cmp dword ptr [rax], 0x46554747
	jne .gguf_parse_bad
	add rax, 4
	mov qword ptr [rip + gguf_cursor], rax
	mov edi, 4
	call gguf_take_width
	jc .gguf_parse_bad
	cmp eax, 3
	jne .gguf_parse_bad
	mov edi, 8
	call gguf_take_width
	jc .gguf_parse_bad
	mov qword ptr [rip + gguf_tensor_count], rax
	mov edi, 8
	call gguf_take_width
	jc .gguf_parse_bad
	mov qword ptr [rip + gguf_kv_count], rax
.gguf_meta_loop:
	mov r14, qword ptr [rip + gguf_kv_count]
	test r14, r14
	jz .gguf_meta_done
	call gguf_take_string
	jc .gguf_parse_bad
	mov qword ptr [rip + gguf_meta_ptr], rax
	mov qword ptr [rip + gguf_meta_len], rdx
	mov edi, 4
	call gguf_take_width
	jc .gguf_parse_bad
	mov dword ptr [rip + gguf_meta_type], eax
	lea rdx, [rip + gguf_key_alignment]
	mov rdi, qword ptr [rip + gguf_meta_ptr]
	mov rsi, qword ptr [rip + gguf_meta_len]
	mov ecx, 17
	call gguf_key_equal
	test eax, eax
	jnz .gguf_meta_alignment
	lea rdx, [rip + gguf_key_split_count]
	mov rdi, qword ptr [rip + gguf_meta_ptr]
	mov rsi, qword ptr [rip + gguf_meta_len]
	mov ecx, 11
	call gguf_key_equal
	test eax, eax
	jnz .gguf_meta_split_count
	lea rdx, [rip + gguf_key_split_no]
	mov rdi, qword ptr [rip + gguf_meta_ptr]
	mov rsi, qword ptr [rip + gguf_meta_len]
	mov ecx, 8
	call gguf_key_equal
	test eax, eax
	jnz .gguf_meta_split_no
	mov edi, dword ptr [rip + gguf_meta_type]
	call gguf_skip_value
	jc .gguf_parse_bad
	jmp .gguf_meta_next
.gguf_meta_alignment:
	mov edi, dword ptr [rip + gguf_meta_type]
	call gguf_read_integer
	jc .gguf_parse_bad
	call gguf_validate_alignment
	jc .gguf_parse_bad
	mov qword ptr [rip + gguf_alignment], rax
	jmp .gguf_meta_next
.gguf_meta_split_count:
	mov edi, dword ptr [rip + gguf_meta_type]
	call gguf_read_integer
	jc .gguf_parse_bad
	test rax, rax
	jz .gguf_parse_bad
	cmp rax, 99999
	ja .gguf_parse_bad
	mov qword ptr [rip + gguf_split_count], rax
	jmp .gguf_meta_next
.gguf_meta_split_no:
	mov edi, dword ptr [rip + gguf_meta_type]
	call gguf_read_integer
	jc .gguf_parse_bad
	mov qword ptr [rip + gguf_split_no], rax
.gguf_meta_next:
	dec qword ptr [rip + gguf_kv_count]
	jmp .gguf_meta_loop
.gguf_meta_done:
	call gguf_prepare_tensor_table
	jc .gguf_parse_bad
.gguf_tensor_loop:
	mov r15, qword ptr [rip + gguf_tensor_count]
	test r15, r15
	jz .gguf_parse_success
	call gguf_take_string
	jc .gguf_parse_bad
	mov qword ptr [rip + gguf_name_ptr], rax
	mov qword ptr [rip + gguf_name_len], rdx
	mov edi, 4
	call gguf_take_width
	jc .gguf_parse_bad
	cmp eax, 16
	ja .gguf_parse_bad
	mov dword ptr [rip + gguf_dims_count], eax
	test eax, eax
	jz .gguf_parse_bad
	xor r12d, r12d
.gguf_dims_loop:
	cmp r12d, dword ptr [rip + gguf_dims_count]
	jae .gguf_dims_done
	mov edi, 8
	call gguf_take_width
	jc .gguf_parse_bad
	lea rbx, [rip + gguf_dims]
	mov qword ptr [rbx + r12*8], rax
	inc r12d
	jmp .gguf_dims_loop
.gguf_dims_done:
	mov edi, 4
	call gguf_take_width
	jc .gguf_parse_bad
	mov ebx, eax
	mov edi, eax
	call gguf_type_layout
	jc .gguf_parse_bad
	mov qword ptr [rip + gguf_block_size], rax
	mov qword ptr [rip + gguf_type_size], rdx
	mov dword ptr [rip + gguf_meta_type], ebx
	mov edi, 8
	call gguf_take_width
	jc .gguf_parse_bad
	mov qword ptr [rip + gguf_offset], rax
	call gguf_validate_tensor
	test eax, eax
	jnz .gguf_parse_bad
	call gguf_emit_tensor
	test eax, eax
	jnz .gguf_parse_bad
	dec qword ptr [rip + gguf_tensor_count]
	jmp .gguf_tensor_loop
.gguf_parse_success:
	xor eax, eax
	jmp .gguf_parse_return
.gguf_parse_bad:
	mov eax, 1
.gguf_parse_return:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret

# gguf_meta_lookup: rdi=map, rsi=length, rdx=NUL key; rax=payload/-errno/0, edx=type, rcx=count, r8d=array subtype.
gguf_meta_lookup:
	push rbx
	push r12
	push r13
	push r14
	push r15
	call gguf_api_lock
	mov r12, rdi
	mov r13, rsi
	mov r14, rdx
	xor r15d, r15d
.gguf_lookup_key_length:
	cmp r15, 4096
	jae .gguf_lookup_bad
	cmp byte ptr [r14 + r15], 0
	je .gguf_lookup_key_done
	inc r15
	jmp .gguf_lookup_key_length
.gguf_lookup_key_done:
	mov rcx, r12
	add rcx, r13
	jc .gguf_lookup_bad
	mov qword ptr [rip + gguf_map], r12
	mov qword ptr [rip + gguf_size], r13
	mov qword ptr [rip + gguf_end], rcx
	mov qword ptr [rip + gguf_cursor], r12
	cmp r13, 4
	jb .gguf_lookup_bad
	cmp dword ptr [r12], 0x46554747
	jne .gguf_lookup_bad
	add qword ptr [rip + gguf_cursor], 4
	mov edi, 4
	call gguf_take_width
	jc .gguf_lookup_bad
	cmp eax, 3
	jne .gguf_lookup_bad
	mov edi, 8
	call gguf_take_width
	jc .gguf_lookup_bad
	mov edi, 8
	call gguf_take_width
	jc .gguf_lookup_bad
	mov rbx, rax
.gguf_lookup_meta_loop:
	test rbx, rbx
	jz .gguf_lookup_missing
	call gguf_take_string
	jc .gguf_lookup_bad
	mov qword ptr [rip + gguf_meta_ptr], rax
	mov qword ptr [rip + gguf_meta_len], rdx
	mov edi, 4
	call gguf_take_width
	jc .gguf_lookup_bad
	mov dword ptr [rip + gguf_meta_type], eax
	mov rdi, qword ptr [rip + gguf_meta_ptr]
	mov rsi, qword ptr [rip + gguf_meta_len]
	mov rdx, r14
	mov rcx, r15
	call gguf_key_equal
	test eax, eax
	jnz .gguf_lookup_found
	mov edi, dword ptr [rip + gguf_meta_type]
	call gguf_skip_value
	jc .gguf_lookup_bad
	dec rbx
	jmp .gguf_lookup_meta_loop
.gguf_lookup_found:
	mov edx, dword ptr [rip + gguf_meta_type]
	cmp edx, 8
	je .gguf_lookup_string
	cmp edx, 9
	je .gguf_lookup_array
	mov r13, qword ptr [rip + gguf_cursor]
	mov edi, edx
	call gguf_skip_value
	jc .gguf_lookup_bad
	mov rax, r13
	mov edx, dword ptr [rip + gguf_meta_type]
	mov ecx, 1
	xor r8d, r8d
	jmp .gguf_lookup_return
.gguf_lookup_string:
	call gguf_take_string
	jc .gguf_lookup_bad
	mov rcx, rdx
	mov edx, 8
	xor r8d, r8d
	jmp .gguf_lookup_return
.gguf_lookup_array:
	mov edi, 4
	call gguf_take_width
	jc .gguf_lookup_bad
	mov r8d, eax
	cmp r8d, 12
	ja .gguf_lookup_bad
	mov edi, 8
	call gguf_take_width
	jc .gguf_lookup_bad
	cmp rax, qword ptr [rip + gguf_size]
	ja .gguf_lookup_bad
	mov qword ptr [rip + gguf_lookup_array_count], rax
	mov r15, rax
	mov r13, qword ptr [rip + gguf_cursor]
.gguf_lookup_array_validate:
	test r15, r15
	jz .gguf_lookup_array_valid
	mov edi, r8d
	call gguf_skip_value
	jc .gguf_lookup_bad
	dec r15
	jmp .gguf_lookup_array_validate
.gguf_lookup_array_valid:
	mov rax, r13
	mov rcx, qword ptr [rip + gguf_lookup_array_count]
	mov edx, 9
	jmp .gguf_lookup_return
.gguf_lookup_missing:
	xor eax, eax
	xor edx, edx
	xor ecx, ecx
	xor r8d, r8d
	jmp .gguf_lookup_return
.gguf_lookup_bad:
	mov rax, -22
	xor edx, edx
	xor ecx, ecx
	xor r8d, r8d
.gguf_lookup_return:
	call gguf_api_unlock
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret

gguf_api_lock:
	mov r10d, 1
	xchg dword ptr [rip + gguf_api_lock_word], r10d
	test r10d, r10d
	jz .gguf_api_lock_done
	pause
	jmp gguf_api_lock
.gguf_api_lock_done:
	ret

gguf_api_unlock:
	mov dword ptr [rip + gguf_api_lock_word], 0
	ret

# gguf_tensor_lookup: rdi=map, rsi=length, rdx=NUL name, rcx=aligned 64-byte descriptor.
# Returns zero, -2 if absent, or -22 for a malformed table or tensor range.
gguf_tensor_lookup:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov r12, rdi
	mov r13, rsi
	mov r14, rdx
	mov r15, rcx
	call gguf_api_lock
	mov rdi, r15
	call gguf_clear_tensor_descriptor
	xor ebx, ebx
.gguf_tensor_key_length:
	cmp rbx, 4096
	jae .gguf_tensor_lookup_bad
	cmp byte ptr [r14 + rbx], 0
	je .gguf_tensor_key_done
	inc rbx
	jmp .gguf_tensor_key_length
.gguf_tensor_key_done:
	mov qword ptr [rip + gguf_lookup_name_len], rbx
	mov rcx, r12
	add rcx, r13
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rip + gguf_map], r12
	mov qword ptr [rip + gguf_size], r13
	mov qword ptr [rip + gguf_end], rcx
	mov qword ptr [rip + gguf_cursor], r12
	mov qword ptr [rip + gguf_alignment], 32
	mov dword ptr [rip + gguf_depth], 0
	cmp r13, 4
	jb .gguf_tensor_lookup_bad
	cmp dword ptr [r12], 0x46554747
	jne .gguf_tensor_lookup_bad
	add qword ptr [rip + gguf_cursor], 4
	mov edi, 4
	call gguf_take_width
	jc .gguf_tensor_lookup_bad
	cmp eax, 3
	jne .gguf_tensor_lookup_bad
	mov edi, 8
	call gguf_take_width
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rip + gguf_tensor_count], rax
	mov edi, 8
	call gguf_take_width
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rip + gguf_kv_count], rax
.gguf_tensor_meta_loop:
	cmp qword ptr [rip + gguf_kv_count], 0
	je .gguf_tensor_meta_done
	call gguf_take_string
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rip + gguf_meta_ptr], rax
	mov qword ptr [rip + gguf_meta_len], rdx
	mov edi, 4
	call gguf_take_width
	jc .gguf_tensor_lookup_bad
	mov dword ptr [rip + gguf_meta_type], eax
	lea rdx, [rip + gguf_key_alignment]
	mov rdi, qword ptr [rip + gguf_meta_ptr]
	mov rsi, qword ptr [rip + gguf_meta_len]
	mov ecx, 17
	call gguf_key_equal
	test eax, eax
	jnz .gguf_tensor_meta_alignment
	mov edi, dword ptr [rip + gguf_meta_type]
	call gguf_skip_value
	jc .gguf_tensor_lookup_bad
	dec qword ptr [rip + gguf_kv_count]
	jmp .gguf_tensor_meta_loop
.gguf_tensor_meta_alignment:
	mov edi, dword ptr [rip + gguf_meta_type]
	call gguf_read_integer
	jc .gguf_tensor_lookup_bad
	call gguf_validate_alignment
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rip + gguf_alignment], rax
	dec qword ptr [rip + gguf_kv_count]
	jmp .gguf_tensor_meta_loop
.gguf_tensor_meta_done:
	call gguf_prepare_tensor_table
	jc .gguf_tensor_lookup_bad
	mov dword ptr [rip + gguf_lookup_found], 0
.gguf_tensor_table_loop:
	cmp qword ptr [rip + gguf_tensor_count], 0
	je .gguf_tensor_table_done
	call gguf_take_string
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rip + gguf_name_ptr], rax
	mov qword ptr [rip + gguf_name_len], rdx
	mov edi, 4
	call gguf_take_width
	jc .gguf_tensor_lookup_bad
	cmp eax, 16
	ja .gguf_tensor_lookup_bad
	test eax, eax
	jz .gguf_tensor_lookup_bad
	mov dword ptr [rip + gguf_dims_count], eax
	mov rax, qword ptr [rip + gguf_cursor]
	mov qword ptr [rip + gguf_dims_ptr], rax
	xor r12d, r12d
.gguf_tensor_dims_loop:
	cmp r12d, dword ptr [rip + gguf_dims_count]
	jae .gguf_tensor_dims_done
	mov edi, 8
	call gguf_take_width
	jc .gguf_tensor_lookup_bad
	lea rbx, [rip + gguf_dims]
	mov qword ptr [rbx + r12*8], rax
	inc r12d
	jmp .gguf_tensor_dims_loop
.gguf_tensor_dims_done:
	mov edi, 4
	call gguf_take_width
	jc .gguf_tensor_lookup_bad
	mov dword ptr [rip + gguf_meta_type], eax
	mov edi, eax
	call gguf_type_layout
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rip + gguf_block_size], rax
	mov qword ptr [rip + gguf_type_size], rdx
	mov edi, 8
	call gguf_take_width
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rip + gguf_offset], rax
	call gguf_validate_tensor
	test eax, eax
	jnz .gguf_tensor_lookup_bad
	mov rdi, qword ptr [rip + gguf_name_ptr]
	mov rsi, qword ptr [rip + gguf_name_len]
	mov rdx, r14
	mov rcx, qword ptr [rip + gguf_lookup_name_len]
	call gguf_key_equal
	test eax, eax
	jz .gguf_tensor_next
	cmp dword ptr [rip + gguf_lookup_found], 0
	jne .gguf_tensor_lookup_bad
	mov dword ptr [rip + gguf_lookup_found], 1
	mov rcx, r15
	mov rax, qword ptr [rip + gguf_name_ptr]
	mov qword ptr [rcx], rax
	mov rax, qword ptr [rip + gguf_name_len]
	mov qword ptr [rcx + 8], rax
	mov rax, qword ptr [rip + gguf_dims_ptr]
	mov qword ptr [rcx + 16], rax
	mov eax, dword ptr [rip + gguf_dims_count]
	mov dword ptr [rcx + 24], eax
	mov eax, dword ptr [rip + gguf_meta_type]
	mov dword ptr [rcx + 28], eax
	mov eax, dword ptr [rip + gguf_block_size]
	mov dword ptr [rcx + 32], eax
	mov eax, dword ptr [rip + gguf_type_size]
	mov dword ptr [rcx + 36], eax
	mov rax, qword ptr [rip + gguf_offset]
	mov qword ptr [rcx + 40], rax
	mov rax, qword ptr [rip + gguf_data_start]
	add rax, qword ptr [rip + gguf_offset]
	jc .gguf_tensor_lookup_bad
	mov qword ptr [rcx + 48], rax
	mov rax, qword ptr [rip + gguf_data_bytes]
	mov qword ptr [rcx + 56], rax
.gguf_tensor_next:
	dec qword ptr [rip + gguf_tensor_count]
	jmp .gguf_tensor_table_loop
.gguf_tensor_table_done:
	cmp dword ptr [rip + gguf_lookup_found], 0
	je .gguf_tensor_lookup_missing
	xor eax, eax
	jmp .gguf_tensor_lookup_return
.gguf_tensor_lookup_missing:
	mov rdi, r15
	call gguf_clear_tensor_descriptor
	mov rax, -2
	jmp .gguf_tensor_lookup_return
.gguf_tensor_lookup_bad:
	mov rdi, r15
	call gguf_clear_tensor_descriptor
	mov rax, -22
.gguf_tensor_lookup_return:
	call gguf_api_unlock
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret

gguf_clear_tensor_descriptor:
	mov qword ptr [rdi], 0
	mov qword ptr [rdi + 8], 0
	mov qword ptr [rdi + 16], 0
	mov qword ptr [rdi + 24], 0
	mov qword ptr [rdi + 32], 0
	mov qword ptr [rdi + 40], 0
	mov qword ptr [rdi + 48], 0
	mov qword ptr [rdi + 56], 0
	ret

# gguf_write_all: rdi = fd; rsi = bytes; rdx = length; uses M01 sys_write.
gguf_write_all:
	push rbx
	push r12
	push r13
	mov rbx, rdi
	mov r12, rsi
	mov r13, rdx
.gguf_write_loop:
	test r13, r13
	jz .gguf_write_done
	mov rdi, rbx
	mov rsi, r12
	mov rdx, r13
	call sys_write
	cmp rax, -4
	je .gguf_write_loop
	test rax, rax
	js .gguf_write_return
	jz .gguf_write_zero
	add r12, rax
	sub r13, rax
	jmp .gguf_write_loop
.gguf_write_done:
	xor eax, eax
	jmp .gguf_write_return
.gguf_write_zero:
	mov rax, -5
.gguf_write_return:
	pop r13
	pop r12
	pop rbx
	ret

# gguf_take_width: edi = width in bytes (1, 2, 4, or 8); returns value in rax and CF.
gguf_take_width:
	mov rax, qword ptr [rip + gguf_cursor]
	mov rcx, rax
	add rcx, rdi
	jc .gguf_take_width_bad
	cmp rcx, qword ptr [rip + gguf_end]
	ja .gguf_take_width_bad
	cmp edi, 1
	je .gguf_take_width_1
	cmp edi, 2
	je .gguf_take_width_2
	cmp edi, 4
	je .gguf_take_width_4
	cmp edi, 8
	jne .gguf_take_width_bad
	mov rax, qword ptr [rax]
	jmp .gguf_take_width_done
.gguf_take_width_1:
	movzx eax, byte ptr [rax]
	jmp .gguf_take_width_done
.gguf_take_width_2:
	movzx eax, word ptr [rax]
	jmp .gguf_take_width_done
.gguf_take_width_4:
	mov eax, dword ptr [rax]
.gguf_take_width_done:
	mov qword ptr [rip + gguf_cursor], rcx
	clc
	ret
.gguf_take_width_bad:
	stc
	ret

gguf_take_string:
	push rbx
	mov edi, 8
	call gguf_take_width
	jc .gguf_take_string_bad
	mov rbx, rax
	mov rax, qword ptr [rip + gguf_cursor]
	mov rcx, qword ptr [rip + gguf_end]
	cmp rax, rcx
	ja .gguf_take_string_bad
	sub rcx, rax
	cmp rbx, rcx
	ja .gguf_take_string_bad
	lea rcx, [rax + rbx]
	mov qword ptr [rip + gguf_cursor], rcx
	mov rdx, rbx
	clc
	pop rbx
	ret
.gguf_take_string_bad:
	stc
	pop rbx
	ret

gguf_read_integer:
	cmp edi, 0
	je .gguf_integer_u8
	cmp edi, 1
	je .gguf_integer_u8
	cmp edi, 2
	je .gguf_integer_u16
	cmp edi, 3
	je .gguf_integer_u16
	cmp edi, 4
	je .gguf_integer_u32
	cmp edi, 5
	je .gguf_integer_u32
	cmp edi, 10
	je .gguf_integer_u64
	cmp edi, 11
	je .gguf_integer_u64
	stc
	ret
.gguf_integer_u8:
	mov edi, 1
	jmp gguf_take_width
.gguf_integer_u16:
	mov edi, 2
	jmp gguf_take_width
.gguf_integer_u32:
	mov edi, 4
	jmp gguf_take_width
.gguf_integer_u64:
	mov edi, 8
	jmp gguf_take_width

gguf_advance:
	mov rax, qword ptr [rip + gguf_cursor]
	mov rcx, qword ptr [rip + gguf_end]
	cmp rax, rcx
	ja .gguf_advance_bad
	sub rcx, rax
	cmp rdi, rcx
	ja .gguf_advance_bad
	add rax, rdi
	jc .gguf_advance_bad
	mov qword ptr [rip + gguf_cursor], rax
	clc
	ret
.gguf_advance_bad:
	stc
	ret

gguf_skip_value:
	push rbx
	push r12
	push r13
	mov ebx, edi
	xor r13d, r13d
	cmp ebx, 8
	je .gguf_skip_string
	cmp ebx, 9
	je .gguf_skip_array
	cmp ebx, 0
	je .gguf_skip_1
	cmp ebx, 1
	je .gguf_skip_1
	cmp ebx, 7
	je .gguf_skip_1
	cmp ebx, 2
	je .gguf_skip_2
	cmp ebx, 3
	je .gguf_skip_2
	cmp ebx, 4
	je .gguf_skip_4
	cmp ebx, 5
	je .gguf_skip_4
	cmp ebx, 6
	je .gguf_skip_4
	cmp ebx, 10
	je .gguf_skip_8
	cmp ebx, 11
	je .gguf_skip_8
	cmp ebx, 12
	je .gguf_skip_8
	jmp .gguf_skip_bad
.gguf_skip_1:
	mov edi, 1
	jmp .gguf_skip_advance
.gguf_skip_2:
	mov edi, 2
	jmp .gguf_skip_advance
.gguf_skip_4:
	mov edi, 4
	jmp .gguf_skip_advance
.gguf_skip_8:
	mov edi, 8
.gguf_skip_advance:
	call gguf_advance
	jmp .gguf_skip_finish
.gguf_skip_string:
	call gguf_take_string
	jmp .gguf_skip_finish
.gguf_skip_array:
	mov edi, 4
	call gguf_take_width
	jc .gguf_skip_bad
	mov r12d, eax
	mov edi, 8
	call gguf_take_width
	jc .gguf_skip_bad
	cmp rax, qword ptr [rip + gguf_size]
	ja .gguf_skip_bad
	mov rbx, rax
	mov eax, dword ptr [rip + gguf_depth]
	inc eax
	cmp eax, 64
	ja .gguf_skip_bad
	mov dword ptr [rip + gguf_depth], eax
	mov r13d, 1
.gguf_skip_array_loop:
	test rbx, rbx
	jz .gguf_skip_array_done
	mov edi, r12d
	call gguf_skip_value
	jc .gguf_skip_bad
	dec rbx
	jmp .gguf_skip_array_loop
.gguf_skip_array_done:
	dec dword ptr [rip + gguf_depth]
	xor r13d, r13d
	clc
	jmp .gguf_skip_finish
.gguf_skip_bad:
	test r13d, r13d
	jz .gguf_skip_carry
	dec dword ptr [rip + gguf_depth]
.gguf_skip_carry:
	stc
.gguf_skip_finish:
	pop r13
	pop r12
	pop rbx
	ret

gguf_key_equal:
	cmp rsi, rcx
	jne .gguf_key_no
	mov r8, rsi
.gguf_key_loop:
	test r8, r8
	jz .gguf_key_yes
	mov al, byte ptr [rdi]
	cmp al, byte ptr [rdx]
	jne .gguf_key_no
	inc rdi
	inc rdx
	dec r8
	jmp .gguf_key_loop
.gguf_key_yes:
	mov eax, 1
	ret
.gguf_key_no:
	xor eax, eax
	ret

# gguf_type_layout: edi = ggml type; returns eax = block size, edx = bytes per block.
gguf_type_layout:
	cmp edi, 0
	je .gguf_type_f32
	cmp edi, 1
	je .gguf_type_f16
	cmp edi, 2
	je .gguf_type_q4_0
	cmp edi, 3
	je .gguf_type_q4_1
	cmp edi, 6
	je .gguf_type_q5_0
	cmp edi, 7
	je .gguf_type_q5_1
	cmp edi, 8
	je .gguf_type_q8_0
	cmp edi, 10
	je .gguf_type_q2_k
	cmp edi, 11
	je .gguf_type_q3_k
	cmp edi, 12
	je .gguf_type_q4_k
	cmp edi, 13
	je .gguf_type_q5_k
	cmp edi, 14
	je .gguf_type_q6_k
	cmp edi, 15
	je .gguf_type_q8_k
	cmp edi, 16
	je .gguf_type_iq2_xxs
	cmp edi, 17
	je .gguf_type_iq2_xs
	cmp edi, 18
	je .gguf_type_iq3_xxs
	cmp edi, 19
	je .gguf_type_iq1_s
	cmp edi, 20
	je .gguf_type_iq4_nl
	cmp edi, 21
	je .gguf_type_iq3_s
	cmp edi, 22
	je .gguf_type_iq2_s
	cmp edi, 23
	je .gguf_type_iq4_xs
	cmp edi, 24
	je .gguf_type_i8
	cmp edi, 25
	je .gguf_type_i16
	cmp edi, 26
	je .gguf_type_i32
	cmp edi, 27
	je .gguf_type_i64
	cmp edi, 28
	je .gguf_type_i64
	cmp edi, 29
	je .gguf_type_iq1_m
	cmp edi, 30
	je .gguf_type_f16
	stc
	ret
.gguf_type_f32:
	mov eax, 1
	mov edx, 4
	clc
	ret
.gguf_type_f16:
	mov eax, 1
	mov edx, 2
	clc
	ret
.gguf_type_q4_0:
	mov eax, 32
	mov edx, 18
	clc
	ret
.gguf_type_q4_1:
	mov eax, 32
	mov edx, 20
	clc
	ret
.gguf_type_q5_0:
	mov eax, 32
	mov edx, 22
	clc
	ret
.gguf_type_q5_1:
	mov eax, 32
	mov edx, 24
	clc
	ret
.gguf_type_q8_0:
	mov eax, 32
	mov edx, 34
	clc
	ret
.gguf_type_q2_k:
	mov eax, 256
	mov edx, 84
	clc
	ret
.gguf_type_q3_k:
	mov eax, 256
	mov edx, 110
	clc
	ret
.gguf_type_q4_k:
	mov eax, 256
	mov edx, 144
	clc
	ret
.gguf_type_q5_k:
	mov eax, 256
	mov edx, 176
	clc
	ret
.gguf_type_q6_k:
	mov eax, 256
	mov edx, 210
	clc
	ret
.gguf_type_q8_k:
	mov eax, 256
	mov edx, 292
	clc
	ret
.gguf_type_iq2_xxs:
	mov eax, 256
	mov edx, 66
	clc
	ret
.gguf_type_iq2_xs:
	mov eax, 256
	mov edx, 74
	clc
	ret
.gguf_type_iq3_xxs:
	mov eax, 256
	mov edx, 98
	clc
	ret
.gguf_type_iq1_s:
	mov eax, 256
	mov edx, 50
	clc
	ret
.gguf_type_iq4_nl:
	mov eax, 32
	mov edx, 18
	clc
	ret
.gguf_type_iq3_s:
	mov eax, 256
	mov edx, 110
	clc
	ret
.gguf_type_iq2_s:
	mov eax, 256
	mov edx, 82
	clc
	ret
.gguf_type_iq4_xs:
	mov eax, 256
	mov edx, 136
	clc
	ret
.gguf_type_i8:
	mov eax, 1
	mov edx, 1
	clc
	ret
.gguf_type_i16:
	mov eax, 1
	mov edx, 2
	clc
	ret
.gguf_type_i32:
	mov eax, 1
	mov edx, 4
	clc
	ret
.gguf_type_i64:
	mov eax, 1
	mov edx, 8
	clc
	ret
.gguf_type_iq1_m:
	mov eax, 256
	mov edx, 56
	clc
	ret

gguf_validate_alignment:
	test rax, rax
	jz .gguf_alignment_bad
	test rax, 7
	jnz .gguf_alignment_bad
	mov ecx, -1
	cmp rax, rcx
	ja .gguf_alignment_bad
	clc
	ret
.gguf_alignment_bad:
	stc
	ret

# Scan tensor infos to locate the file-relative aligned payload, then restore the table cursor.
gguf_prepare_tensor_table:
	push rbx
	push r12
	push r13
	mov r12, qword ptr [rip + gguf_cursor]
	mov r13, qword ptr [rip + gguf_tensor_count]
	mov rax, qword ptr [rip + gguf_alignment]
	call gguf_validate_alignment
	jc .gguf_prepare_bad
.gguf_prepare_info:
	test r13, r13
	jz .gguf_prepare_align
	call gguf_take_string
	jc .gguf_prepare_bad
	mov edi, 4
	call gguf_take_width
	jc .gguf_prepare_bad
	test eax, eax
	jz .gguf_prepare_bad
	cmp eax, 16
	ja .gguf_prepare_bad
	mov rdi, rax
	shl rdi, 3
	call gguf_advance
	jc .gguf_prepare_bad
	mov edi, 12
	call gguf_advance
	jc .gguf_prepare_bad
	dec r13
	jmp .gguf_prepare_info
.gguf_prepare_align:
	mov rbx, qword ptr [rip + gguf_cursor]
	sub rbx, qword ptr [rip + gguf_map]
	jc .gguf_prepare_bad
	mov rax, rbx
	xor edx, edx
	div qword ptr [rip + gguf_alignment]
	test rdx, rdx
	jz .gguf_prepare_aligned
	mov rcx, qword ptr [rip + gguf_alignment]
	sub rcx, rdx
	add rbx, rcx
	jc .gguf_prepare_bad
.gguf_prepare_aligned:
	cmp rbx, qword ptr [rip + gguf_size]
	ja .gguf_prepare_bad
	add rbx, qword ptr [rip + gguf_map]
	jc .gguf_prepare_bad
	mov qword ptr [rip + gguf_data_start], rbx
	mov qword ptr [rip + gguf_cursor], r12
	clc
	jmp .gguf_prepare_return
.gguf_prepare_bad:
	stc
.gguf_prepare_return:
	pop r13
	pop r12
	pop rbx
	ret

gguf_validate_tensor:
	push rbx
	push r12
	push r13
	mov rax, qword ptr [rip + gguf_offset]
	xor edx, edx
	div qword ptr [rip + gguf_alignment]
	test rdx, rdx
	jnz .gguf_validate_bad
	mov rax, qword ptr [rip + gguf_dims]
	mov rbx, qword ptr [rip + gguf_block_size]
	xor edx, edx
	div rbx
	test rdx, rdx
	jnz .gguf_validate_bad
	mov qword ptr [rip + gguf_elements], 1
	xor r12d, r12d
.gguf_validate_elements:
	cmp r12d, dword ptr [rip + gguf_dims_count]
	jae .gguf_validate_size
	mov rax, qword ptr [rip + gguf_elements]
	lea rbx, [rip + gguf_dims]
	mul qword ptr [rbx + r12*8]
	test rdx, rdx
	jnz .gguf_validate_bad
	mov qword ptr [rip + gguf_elements], rax
	inc r12d
	jmp .gguf_validate_elements
.gguf_validate_size:
	mov rax, qword ptr [rip + gguf_elements]
	xor edx, edx
	div qword ptr [rip + gguf_block_size]
	mov rbx, rax
	mov rax, rbx
	mul qword ptr [rip + gguf_type_size]
	test rdx, rdx
	jnz .gguf_validate_bad
	mov qword ptr [rip + gguf_data_bytes], rax
	mov rax, qword ptr [rip + gguf_data_start]
	add rax, qword ptr [rip + gguf_offset]
	jc .gguf_validate_bad
	add rax, qword ptr [rip + gguf_data_bytes]
	jc .gguf_validate_bad
	cmp rax, qword ptr [rip + gguf_end]
	ja .gguf_validate_bad
	xor eax, eax
	jmp .gguf_validate_return
.gguf_validate_bad:
	mov eax, 1
.gguf_validate_return:
	pop r13
	pop r12
	pop rbx
	ret

gguf_emit_tensor:
	push rbx
	push r12
	sub rsp, 8
	mov rdi, qword ptr [rip + gguf_path]
	call gguf_basename
	mov rsi, rax
	mov edi, 1
	call gguf_write_all
	test rax, rax
	js .gguf_emit_bad
	mov dil, ' '
	call gguf_emit_char
	test rax, rax
	js .gguf_emit_bad
	mov rsi, qword ptr [rip + gguf_name_ptr]
	mov rdx, qword ptr [rip + gguf_name_len]
	mov edi, 1
	call gguf_write_all
	test rax, rax
	js .gguf_emit_bad
	mov dil, ' '
	call gguf_emit_char
	test rax, rax
	js .gguf_emit_bad
	mov edi, dword ptr [rip + gguf_meta_type]
	call gguf_emit_u64
	test rax, rax
	js .gguf_emit_bad
	mov dil, ' '
	call gguf_emit_char
	test rax, rax
	js .gguf_emit_bad
	mov dil, '['
	call gguf_emit_char
	test rax, rax
	js .gguf_emit_bad
	xor r12d, r12d
.gguf_emit_dims:
	cmp r12d, dword ptr [rip + gguf_dims_count]
	jae .gguf_emit_dims_done
	test r12d, r12d
	jz .gguf_emit_dim_value
	mov dil, ','
	call gguf_emit_char
	test rax, rax
	js .gguf_emit_bad
.gguf_emit_dim_value:
	lea rbx, [rip + gguf_dims]
	mov rdi, qword ptr [rbx + r12*8]
	call gguf_emit_u64
	test rax, rax
	js .gguf_emit_bad
	inc r12d
	jmp .gguf_emit_dims
.gguf_emit_dims_done:
	mov dil, ']'
	call gguf_emit_char
	test rax, rax
	js .gguf_emit_bad
	mov dil, ' '
	call gguf_emit_char
	test rax, rax
	js .gguf_emit_bad
	mov rdi, qword ptr [rip + gguf_offset]
	call gguf_emit_u64
	test rax, rax
	js .gguf_emit_bad
	mov dil, 10
	call gguf_emit_char
	test rax, rax
	js .gguf_emit_bad
	xor eax, eax
	jmp .gguf_emit_return
.gguf_emit_bad:
	mov eax, 1
.gguf_emit_return:
	add rsp, 8
	pop r12
	pop rbx
	ret

gguf_basename:
	mov rax, rdi
	mov rcx, rdi
.gguf_basename_loop:
	mov dl, byte ptr [rcx]
	test dl, dl
	jz .gguf_basename_done
	cmp dl, '/'
	jne .gguf_basename_next
	lea rax, [rcx + 1]
.gguf_basename_next:
	inc rcx
	jmp .gguf_basename_loop
.gguf_basename_done:
	mov rdx, rcx
	sub rdx, rax
	ret

gguf_emit_char:
	mov byte ptr [rip + gguf_char], dil
	mov edi, 1
	lea rsi, [rip + gguf_char]
	mov edx, 1
	jmp gguf_write_all

gguf_emit_u64:
	push rbx
	mov rbx, rdi
	lea rsi, [rip + gguf_num_buf + 32]
	mov rdi, rbx
	call gguf_format_u64
	mov rsi, rax
	mov edi, 1
	call gguf_write_all
	pop rbx
	ret

gguf_format_u64:
	push rbx
	push rcx
	mov rax, rdi
	mov rbx, 10
	xor ecx, ecx
	test rax, rax
	jnz .gguf_format_loop
	dec rsi
	mov byte ptr [rsi], '0'
	mov rdx, 1
	mov rax, rsi
	jmp .gguf_format_return
.gguf_format_loop:
	xor edx, edx
	div rbx
	add dl, '0'
	dec rsi
	mov byte ptr [rsi], dl
	inc rcx
	test rax, rax
	jnz .gguf_format_loop
	mov rdx, rcx
	mov rax, rsi
.gguf_format_return:
	pop rcx
	pop rbx
	ret
