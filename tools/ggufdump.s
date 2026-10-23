.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
gd_usage: .asciz "usage: ggufdump PATH [full]\n"
gd_full: .asciz "full"
gd_header: .asciz "version %u tensors %lu kv %lu\n"
gd_key: .asciz "KV %s = "
gd_tensor: .asciz "T %s ["
gd_tail: .asciz "] type=%u off=%lu\n"
gd_u64: .asciz "%lu"
gd_i64: .asciz "%ld"
gd_float: .asciz "%.9g"
gd_double: .asciz "%.17g"
gd_true: .asciz "true"
gd_false: .asciz "false"
gd_n: .asciz "] n=%lu"
gd_truncated: .asciz "...\"(%lub)"
gd_escape: .asciz "\\u{%x}"
gd_bad: .asciz "ggufdump: malformed GGUF\n"
.text
.globl main
main:
 FN_ENTER 64
 mov qword ptr [rsp+16], 0
 mov qword ptr [rsp+24], 0
 mov qword ptr [rsp+32], 0
 mov qword ptr [rsp+40], 0
 mov qword ptr [rsp+56], 0
 mov [rsp+48], rsi
 xor r15d, r15d
 cmp edi, 2
 jb .Ldump_usage
 cmp edi, 3
 ja .Ldump_usage
 jne 1f
 mov rdi, [rsi+16]
 lea rsi, [rip+gd_full]
 call strcmp@PLT
 test eax, eax
 jne .Ldump_usage
 mov r15d, 1
1:
 mov rax, [rsp+48]
 mov rdi, [rax+8]
 call flash_gguf_read
 mov [rsp+32], rax
 test rax, rax
 jz .Ldump_bad
 mov rax, [rsp+48]
 mov rdi, [rax+8]
 call file_map
 test rax, rax
 js .Ldump_bad
 mov [rsp+16], rax
 mov [rsp+24], rdx
 lea rcx, [rax+rdx]
 mov [rsp+8], rcx
 lea rcx, [rax+24]
 mov [rsp], rcx
 mov r12, [rax+16]
 mov rcx, r12
 mov rdx, [rax+8]
 mov esi, [rax+4]
 lea rdi, [rip+gd_header]
 xor eax, eax
 call printf@PLT
.Ldump_meta:
 test r12, r12
 jz .Ldump_tensors
 mov rdi, rsp
 call fg_string
 mov [rsp+40], rax
 test rax, rax
 jz .Ldump_bad
 lea rdi, [rip+gd_key]
 mov rsi, rax
 xor eax, eax
 call printf@PLT
 mov rdi, rsp
 mov esi, 4
 call fg_take
 test rax, rax
 jz .Ldump_bad
 mov esi, [rax]
 mov rdi, rsp
 mov edx, r15d
 call gd_value
 test eax, eax
 jnz .Ldump_bad
 mov edi, 10
 call putchar@PLT
 mov rdi, [rsp+40]
 call free@PLT
 mov qword ptr [rsp+40], 0
 dec r12
 jmp .Ldump_meta
.Ldump_tensors:
 mov rbx, [rsp+32]
 xor r12d, r12d
.Ldump_tensor:
 cmp r12, [rbx+FG_COUNT]
 jae .Ldump_ok
 imul r13, r12, FT_SIZE
 add r13, [rbx+FG_TENSORS]
 lea rdi, [rip+gd_tensor]
 mov rsi, [r13+FT_NAME]
 xor eax, eax
 call printf@PLT
 xor r14d, r14d
1:
 test r14d, r14d
 jz 2f
 mov edi, ','
 call putchar@PLT
 mov edi, ' '
 call putchar@PLT
2:
 lea rdi, [rip+gd_u64]
 mov rsi, [r13+FT_DIMS+r14*8]
 xor eax, eax
 call printf@PLT
 inc r14d
 cmp r14d, [r13+FT_NDIM]
 jb 1b
 # The reference dump prints the tensor offset relative to the aligned data.
 # Determine data start once by skipping the on-disk tensor-info table below.
 cmp qword ptr [rsp+56], 0
 jne 3f
 mov rdi, rsp
 mov rsi, [rbx+FG_COUNT]
 call gd_data_start
 test rax, rax
 jz .Ldump_bad
 mov [rsp+56], rax
3:
 mov rdx, [r13+FT_OFFSET]
 sub rdx, [rsp+56]
 lea rdi, [rip+gd_tail]
 mov esi, [r13+FT_TYPE]
 xor eax, eax
 call printf@PLT
 inc r12
 jmp .Ldump_tensor
.Ldump_ok:
 xor r12d, r12d
 jmp .Ldump_cleanup
.Ldump_usage:
 lea rdi, [rip+gd_usage]
 call puts@PLT
 mov eax, 2
 jmp .Ldump_out
.Ldump_bad:
 lea rdi, [rip+gd_bad]
 call puts@PLT
 mov r12d, 1
.Ldump_cleanup:
 mov rdi, [rsp+40]
 call free@PLT
 mov rdi, [rsp+16]
 mov rsi, [rsp+24]
 call file_unmap
 mov rdi, [rsp+32]
 call flash_gguf_free
 mov eax, r12d
.Ldump_out:
 FN_LEAVE 64
# cursor after metadata, tensor count -> aligned source data offset. The
# general.alignment key is recovered through the validated metadata API.
gd_data_start:
 FN_ENTER 32
 mov rbx, rdi
 mov r12, rsi
 mov r13, [rdi]
.Ldump_skip_info:
 test r12, r12
 jz .Ldump_skip_done
 mov rdi, rbx
 mov esi, 8
 call fg_skip
 test rax, rax
 jnz .Ldump_skip_bad
 mov rdi, rbx
 mov esi, 4
 call fg_take
 test rax, rax
 jz .Ldump_skip_bad
 mov esi, [rax]
 shl esi, 3
 add esi, 12
 mov rdi, rbx
 call fg_take
 test rax, rax
 jz .Ldump_skip_bad
 dec r12
 jmp .Ldump_skip_info
.Ldump_skip_done:
 mov r14, [rbx]
 mov [rbx], r13
 # Read alignment independently from the mapped header's metadata entries.
 mov rax, [rbx+16] # caller's map base, following cursor fields
 mov r12, [rax+16]
 lea rcx, [rax+24]
 mov [rsp], rcx
 mov rcx, [rbx+8]
 mov [rsp+8], rcx
 mov qword ptr [rsp+16], 32
.Ldump_align_meta:
 test r12, r12
 jz .Ldump_align_done
 mov rdi, rsp
 call fg_string
 test rax, rax
 jz .Ldump_skip_bad
 mov r15, rax
 mov rdi, rax
 lea rsi, [rip+gd_align_key]
 call strcmp@PLT
 mov ebp, eax
 mov rdi, r15
 call free@PLT
 mov rdi, rsp
 mov esi, 4
 call fg_take
 test rax, rax
 jz .Ldump_skip_bad
 mov esi, [rax]
 test ebp, ebp
 jz .Ldump_read_align
 mov rdi, rsp
 call fg_skip
 test rax, rax
 jnz .Ldump_skip_bad
 dec r12
 jmp .Ldump_align_meta
.Ldump_read_align:
 mov rdi, rsp
 mov esi, 4
 call fg_take
 test rax, rax
 jz .Ldump_skip_bad
 mov eax, [rax]
 mov [rsp+16], rax
.Ldump_align_done:
 sub r14, [rbx+16]
 mov rcx, [rsp+16]
 dec rcx
 lea rax, [r14+rcx]
 not rcx
 and rax, rcx
 jmp .Ldump_skip_out
.Ldump_skip_bad:
 mov [rbx], r13
 xor eax, eax
.Ldump_skip_out:
 FN_LEAVE 32
# cursor, metadata type, full flag -> status; array summaries always consume
# the complete value, including entries omitted from the printed summary.
gd_value:
 FN_ENTER 32
 mov rbx, rdi
 mov r12d, esi
 mov r13d, edx
 cmp esi, 8
 je .Lvalue_string
 cmp esi, 9
 je .Lvalue_array
 cmp esi, 12
 ja .Lvalue_bad
 call fg_width
 mov rsi, rax
 mov rdi, rbx
 call fg_take
 test rax, rax
 jz .Lvalue_bad
 cmp r12d, 7
 je .Lvalue_bool
 cmp r12d, 6
 je .Lvalue_float
 cmp r12d, 12
 je .Lvalue_double
 cmp r12d, 0
 je .Lvalue_u8
 cmp r12d, 1
 je .Lvalue_i8
 cmp r12d, 2
 je .Lvalue_u16
 cmp r12d, 3
 je .Lvalue_i16
 cmp r12d, 4
 je .Lvalue_u32
 cmp r12d, 5
 je .Lvalue_i32
 mov rsi, [rax]
 cmp r12d, 11
 je .Lvalue_signed
 jmp .Lvalue_unsigned
.Lvalue_u8: movzx esi, byte ptr [rax]; jmp .Lvalue_unsigned
.Lvalue_i8: movsx rsi, byte ptr [rax]; jmp .Lvalue_signed
.Lvalue_u16: movzx esi, word ptr [rax]; jmp .Lvalue_unsigned
.Lvalue_i16: movsx rsi, word ptr [rax]; jmp .Lvalue_signed
.Lvalue_u32: mov esi, [rax]; jmp .Lvalue_unsigned
.Lvalue_i32: movsxd rsi, dword ptr [rax]; jmp .Lvalue_signed
.Lvalue_signed:
 lea rdi, [rip+gd_i64]
 jmp .Lvalue_integer_print
.Lvalue_unsigned:
 lea rdi, [rip+gd_u64]
.Lvalue_integer_print:
 xor eax, eax
 call printf@PLT
 jmp .Lvalue_ok
.Lvalue_bool:
 lea rdi, [rip+gd_false]
 cmp byte ptr [rax], 0
 je 1f
 lea rdi, [rip+gd_true]
1:
 xor eax, eax
 call printf@PLT
 jmp .Lvalue_ok
.Lvalue_float:
 cvtss2sd xmm0, dword ptr [rax]
 lea rdi, [rip+gd_float]
 mov eax, 1
 call printf@PLT
 jmp .Lvalue_ok
.Lvalue_double:
 movsd xmm0, [rax]
 lea rdi, [rip+gd_double]
 mov eax, 1
 call printf@PLT
 jmp .Lvalue_ok
.Lvalue_string:
 mov rdi, rbx
 mov esi, 8
 call fg_take
 test rax, rax
 jz .Lvalue_bad
 mov r14, [rax]
 mov rdi, rbx
 mov rsi, r14
 call fg_take
 test rax, rax
 jz .Lvalue_bad
 mov r15, rax
 mov edi, '"'
 call putchar@PLT
 xor ebp, ebp
 mov qword ptr [rsp], 0 # Unicode characters printed
.Lvalue_char:
 cmp rbp, r14
 jae .Lvalue_quote
 test r13d, r13d
 jnz 1f
 cmp r14, 200
 jbe 1f
 cmp qword ptr [rsp], 100
 jae .Lvalue_truncate
1:
 movzx edi, byte ptr [r15+rbp]
 cmp edi, 0x80
 jb 2f
 cmp edi, 0xc0
 jb 3f
2:
 inc qword ptr [rsp]
3:
 cmp edi, '"'
 je .Lvalue_slash
 cmp edi, '\\'
 je .Lvalue_slash
 cmp edi, 10
 je .Lvalue_newline
 cmp edi, 13
 je .Lvalue_return
 cmp edi, 9
 je .Lvalue_tab
 cmp edi, 32
 jb .Lvalue_control
 cmp edi, 127
 je .Lvalue_control
 call putchar@PLT
 jmp .Lvalue_char_next
.Lvalue_slash:
 mov [rsp+8], edi
 mov edi, '\\'
 call putchar@PLT
 mov edi, [rsp+8]
 call putchar@PLT
 jmp .Lvalue_char_next
.Lvalue_newline: mov esi, 'n'; jmp .Lvalue_letter
.Lvalue_return: mov esi, 'r'; jmp .Lvalue_letter
.Lvalue_tab: mov esi, 't'
.Lvalue_letter:
 mov [rsp+8], esi
 mov edi, '\\'
 call putchar@PLT
 mov edi, [rsp+8]
 call putchar@PLT
 jmp .Lvalue_char_next
.Lvalue_control:
 mov esi, edi
 lea rdi, [rip+gd_escape]
 xor eax, eax
 call printf@PLT
.Lvalue_char_next:
 inc rbp
 jmp .Lvalue_char
.Lvalue_quote:
 mov edi, '"'
 call putchar@PLT
 jmp .Lvalue_ok
.Lvalue_truncate:
 # Consume a complete UTF-8 character before the truncation marker.
 cmp byte ptr [r15+rbp], 0x80
 jb 1f
 cmp byte ptr [r15+rbp], 0xc0
 jae 1f
 movzx edi, byte ptr [r15+rbp]
 call putchar@PLT
 inc rbp
 jmp .Lvalue_truncate
1:
 lea rdi, [rip+gd_truncated]
 mov rsi, r14
 xor eax, eax
 call printf@PLT
 jmp .Lvalue_ok
.Lvalue_array:
 mov rdi, rbx
 mov esi, 12
 call fg_take
 test rax, rax
 jz .Lvalue_bad
 mov r12d, [rax]
 mov r14, [rax+4]
 cmp r12d, 9
 je .Lvalue_bad
 mov edi, '['
 call putchar@PLT
 xor r15d, r15d
.Lvalue_array_item:
 cmp r15, r14
 jae .Lvalue_array_end
 test r13d, r13d
 jnz 1f
 cmp r15, 12
 jae .Lvalue_array_skip
1:
 test r15, r15
 jz 2f
 mov edi, ','
 call putchar@PLT
2:
 mov rdi, rbx
 mov esi, r12d
 mov edx, r13d
 call gd_value
 test rax, rax
 jnz .Lvalue_bad
 jmp .Lvalue_array_next
.Lvalue_array_skip:
 mov rdi, rbx
 mov esi, r12d
 call fg_skip
 test rax, rax
 jnz .Lvalue_bad
.Lvalue_array_next:
 inc r15
 jmp .Lvalue_array_item
.Lvalue_array_end:
 test r13d, r13d
 jnz 1f
 cmp r14, 12
 jbe 1f
 mov edi, ','
 call putchar@PLT
 mov edi, '.'
 call putchar@PLT
 mov edi, '.'
 call putchar@PLT
 mov edi, '.'
 call putchar@PLT
1:
 lea rdi, [rip+gd_n]
 mov rsi, r14
 xor eax, eax
 call printf@PLT
.Lvalue_ok:
 xor eax, eax
 jmp .Lvalue_out
.Lvalue_bad:
 mov rax, -22
.Lvalue_out:
 FN_LEAVE 32
.section .rodata
gd_align_key: .asciz "general.alignment"
.section .note.GNU-stack,"",@progbits
