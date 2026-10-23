.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
fg_layout:
 # block size and bytes per block, indexed by GGML type.
 .long 1,4, 1,2, 32,18, 32,20, 0,0, 0,0, 32,22, 32,24
 .long 32,34, 32,40, 256,84, 256,110, 256,144, 256,176, 256,210
 .long 256,292, 256,66, 256,74, 256,98, 256,50, 32,18, 256,110
 .long 256,82, 256,136, 1,1, 1,2, 1,4, 1,8, 1,8, 256,56, 1,2
fg_alignment: .asciz "general.alignment"
fg_arch: .asciz "general.architecture"
fg_qwen: .asciz "qwen4exp"
fg_split_no: .asciz "split.no"
fg_split_count: .asciz "split.count"
fg_expected: .asciz "split.tensors.count"
.section .text
.globl flash_row_bytes, fg_take, fg_string, fg_skip
.globl flash_gguf_read, flash_gguf_free
# type, columns -> packed row bytes or zero. All GGUF layouts used by legacy
# assembly are accepted; each width must contain whole quantization blocks.
flash_row_bytes:
 cmp edi, 30
 ja 2f
 test rsi, rsi
 jz 2f
 lea rcx, [rip+fg_layout]
 mov ecx, [rcx+rdi*8]
 test ecx, ecx
 jz 2f
 mov rax, rsi
 xor edx, edx
 div rcx
 test rdx, rdx
 jnz 2f
 lea rcx, [rip+fg_layout]
 mov ecx, [rcx+rdi*8+4]
 mul rcx
 test rdx, rdx
 jnz 2f
 ret
2:
 xor eax, eax
 ret
# Cursor {next,end}. Taking beyond the mapping never advances it.
fg_take:
 mov rax, [rdi]
 mov rcx, rax
 add rcx, rsi
 jc 1f
 cmp rcx, [rdi+8]
 ja 1f
 mov [rdi], rcx
 ret
1:
 xor eax, eax
 ret
# Cursor -> allocated NUL string with no embedded NUL.
fg_string:
 FN_ENTER 0
 mov rbx, rdi
 mov esi, 8
 call fg_take
 test rax, rax
 jz .Lfgstr_bad
 mov r12, [rax]
 cmp r12, 16777216
 ja .Lfgstr_bad
 mov rdi, rbx
 mov rsi, r12
 call fg_take
 test rax, rax
 jz .Lfgstr_bad
 mov r13, rax
 mov rdi, r13
 mov rsi, r12
 call fn_utf8
 test eax, eax
 jnz .Lfgstr_bad
 mov rdi, r13
 xor esi, esi
 mov rdx, r12
 call memchr@PLT
 test rax, rax
 jnz .Lfgstr_bad
 lea rdi, [r12+1]
 call malloc@PLT
 test rax, rax
 jz .Lfgstr_bad
 mov r14, rax
 mov rdi, rax
 mov rsi, r13
 mov rdx, r12
 call memcpy@PLT
 mov byte ptr [r14+r12], 0
 mov rax, r14
 jmp .Lfgstr_out
.Lfgstr_bad:
 xor eax, eax
.Lfgstr_out:
 FN_LEAVE 0
# Skip a metadata value with bounds checks. Nested arrays are invalid GGUF.
fg_skip:
 FN_ENTER 0
 mov rbx, rdi
 mov r12d, esi
 cmp esi, 12
 ja .Lskip_bad
 cmp esi, 8
 je .Lskip_string
 cmp esi, 9
 je .Lskip_array
 call fg_width
 test eax, eax
 jz .Lskip_bad
 mov esi, eax
 mov rdi, rbx
 call fg_take
 test rax, rax
 jz .Lskip_bad
 xor eax, eax
 jmp .Lskip_out
.Lskip_string:
 mov rdi, rbx
 mov esi, 8
 call fg_take
 test rax, rax
 jz .Lskip_bad
 mov rsi, [rax]
 test rsi, rsi
 js .Lskip_bad
 mov rdi, rbx
 call fg_take
 test rax, rax
 jz .Lskip_bad
 xor eax, eax
 jmp .Lskip_out
.Lskip_array:
 mov rdi, rbx
 mov esi, 12
 call fg_take
 test rax, rax
 jz .Lskip_bad
 mov r12d, [rax]
 mov r13, [rax+4]
 cmp r12d, 12
 ja .Lskip_bad
 cmp r12d, 9
 je .Lskip_bad
 cmp r12d, 8
 je .Lskip_array_strings
 mov esi, r12d
 call fg_width
 mov ecx, eax
 mov rax, r13
 mul rcx
 test rdx, rdx
 jnz .Lskip_bad
 mov rsi, rax
 mov rdi, rbx
 call fg_take
 test rax, rax
 jz .Lskip_bad
 xor eax, eax
 jmp .Lskip_out
.Lskip_array_strings:
 test r13, r13
 jz .Lskip_ok
 mov rdi, rbx
 mov esi, 8
 call fg_skip
 test eax, eax
 jnz .Lskip_bad
 dec r13
 jmp .Lskip_array_strings
.Lskip_ok:
 xor eax, eax
 jmp .Lskip_out
.Lskip_bad:
 mov rax, -22
.Lskip_out:
 FN_LEAVE 0
.globl fg_width
fg_width:
 mov eax, 1
 cmp esi, 1
 jbe 1f
 cmp esi, 7
 je 1f
 mov eax, 2
 cmp esi, 3
 jbe 1f
 mov eax, 4
 cmp esi, 6
 jbe 1f
 mov eax, 8
 cmp esi, 10
 jae 1f
 xor eax, eax
1:
 ret
# Read a split metadata integer with the reference's allowed encodings.
fg_integer:
 FN_ENTER 0
 mov rbx, rdi
 mov r12d, esi
 cmp esi, 2
 je 1f
 cmp esi, 4
 je 2f
 cmp esi, 5
 je 2f
 cmp esi, 10
 jne .Lint_bad
 mov esi, 8
 jmp 3f
1:
 mov esi, 2
 jmp 3f
2:
 mov esi, 4
3:
 call fg_take
 test rax, rax
 jz .Lint_bad
 cmp r12d, 2
 je 4f
 cmp r12d, 10
 je 5f
 mov eax, [rax]
 jmp 6f
4:
 movzx eax, word ptr [rax]
 jmp 6f
5:
 mov rax, [rax]
6:
 mov rdx, rax
 xor eax, eax
 jmp .Lint_out
.Lint_bad:
 mov rax, -22
.Lint_out:
 FN_LEAVE 0
# path -> FG record or NULL. Mapping validates every payload extent, while
# only the small tensor metadata survives. All names and paths are owned.
flash_gguf_read:
 FN_ENTER 112
 mov [rsp+104], rdi
 xor ebx, ebx
 mov qword ptr [rsp+16], 0
 mov qword ptr [rsp+24], 0
 mov qword ptr [rsp+32], 0
 mov qword ptr [rsp+40], 0
 call file_map
 test rax, rax
 js .Lgg_bad
 cmp rdx, 24
 jb .Lgg_bad_map
 mov [rsp+16], rax
 mov [rsp+24], rdx
 lea rcx, [rax+rdx]
 mov [rsp], rax
 mov [rsp+8], rcx
 cmp dword ptr [rax], 0x46554747
 jne .Lgg_bad
 cmp dword ptr [rax+4], 3
 jne .Lgg_bad
 mov r12, [rax+8]
 mov r13, [rax+16]
 cmp r12, 1000000
 ja .Lgg_bad
 cmp r13, 1000000
 ja .Lgg_bad
 add qword ptr [rsp], 24
 mov edi, 1
 mov esi, FG_SIZE
 call calloc@PLT
 mov rbx, rax
 test rax, rax
 jz .Lgg_bad
 mov [rbx+FG_COUNT], r12
 mov rdi, r12
 mov esi, FT_SIZE
 call calloc@PLT
 mov [rbx+FG_TENSORS], rax
 test rax, rax
 jz .Lgg_bad
 mov qword ptr [rsp+48], 32
.Lgg_meta:
 test r13, r13
 jz .Lgg_meta_done
 mov rdi, rsp
 call fg_string
 test rax, rax
 jz .Lgg_bad
 mov [rsp+32], rax
 mov rdi, rsp
 mov esi, 4
 call fg_take
 test rax, rax
 jz .Lgg_bad
 mov r14d, [rax]
 mov rdi, [rsp+32]
 lea rsi, [rip+fg_alignment]
 call strcmp@PLT
 test eax, eax
 jz .Lgg_alignment
 mov rdi, [rsp+32]
 lea rsi, [rip+fg_arch]
 call strcmp@PLT
 test eax, eax
 jz .Lgg_arch
 mov rdi, [rsp+32]
 lea rsi, [rip+fg_split_no]
 call strcmp@PLT
 mov r15d, FG_SPLIT_NO
 mov ebp, 1
 test eax, eax
 jz .Lgg_split
 mov rdi, [rsp+32]
 lea rsi, [rip+fg_split_count]
 call strcmp@PLT
 mov r15d, FG_SPLIT_COUNT
 mov ebp, 2
 test eax, eax
 jz .Lgg_split
 mov rdi, [rsp+32]
 lea rsi, [rip+fg_expected]
 call strcmp@PLT
 mov r15d, FG_EXPECTED
 mov ebp, 4
 test eax, eax
 jz .Lgg_split
 mov rdi, rsp
 mov esi, r14d
 call fg_skip
 test rax, rax
 jnz .Lgg_bad
 jmp .Lgg_meta_next
.Lgg_alignment:
 cmp r14d, 4
 jne .Lgg_bad
 mov rdi, rsp
 mov esi, 4
 call fg_take
 test rax, rax
 jz .Lgg_bad
 mov eax, [rax]
 test rax, rax
 jz .Lgg_bad
 cmp rax, 1048576
 ja .Lgg_bad
 lea rcx, [rax-1]
 test rax, rcx
 jnz .Lgg_bad
 mov [rsp+48], rax
 jmp .Lgg_meta_next
.Lgg_arch:
 cmp r14d, 8
 jne .Lgg_skip_arch
 mov rdi, rsp
 call fg_string
 test rax, rax
 jz .Lgg_bad
 mov [rsp+56], rax
 mov rdi, [rbx+FG_ARCH]
 call free@PLT
 mov rax, [rsp+56]
 mov [rbx+FG_ARCH], rax
 jmp .Lgg_meta_next
.Lgg_skip_arch:
 mov rdi, rsp
 mov esi, r14d
 call fg_skip
 test rax, rax
 jnz .Lgg_bad
 jmp .Lgg_meta_next
.Lgg_split:
 test [rbx+FG_SPLIT_MASK], rbp
 jnz .Lgg_bad
 mov rdi, rsp
 mov esi, r14d
 call fg_integer
 test rax, rax
 jnz .Lgg_bad
 cmp r15d, FG_EXPECTED
 je 1f
 mov eax, -1
 cmp rdx, rax
 ja .Lgg_bad
1:
 mov [rbx+r15], rdx
 or [rbx+FG_SPLIT_MASK], rbp
.Lgg_meta_next:
 mov rdi, [rsp+32]
 call free@PLT
 mov qword ptr [rsp+32], 0
 dec r13
 jmp .Lgg_meta
.Lgg_meta_done:
 mov rax, [rbx+FG_SPLIT_MASK]
 test rax, rax
 jz 1f
 cmp rax, 7
 jne .Lgg_bad
 mov rax, [rbx+FG_SPLIT_NO]
 cmp rax, [rbx+FG_SPLIT_COUNT]
 jae .Lgg_bad
1:
 mov rdi, [rsp+104]
 xor esi, esi
 call realpath@PLT
 test rax, rax
 jz .Lgg_bad
 mov [rsp+40], rax
 mov rdi, rax
 call strlen@PLT
 mov rsi, rax
 mov rdi, [rsp+40]
 call fn_utf8
 test eax, eax
 jnz .Lgg_bad
 xor r13d, r13d
.Lgg_tensors:
 cmp r13, r12
 jae .Lgg_payload
 imul r14, r13, FT_SIZE
 add r14, [rbx+FG_TENSORS]
 mov rdi, rsp
 call fg_string
 mov [r14+FT_NAME], rax
 test rax, rax
 jz .Lgg_bad
 cmp byte ptr [rax], 0
 je .Lgg_bad
 mov rdi, [rsp+40]
 call strdup@PLT
 mov [r14+FT_PATH], rax
 test rax, rax
 jz .Lgg_bad
 mov rdi, rsp
 mov esi, 4
 call fg_take
 test rax, rax
 jz .Lgg_bad
 mov eax, [rax]
 cmp eax, 1
 jb .Lgg_bad
 cmp eax, 4
 ja .Lgg_bad
 mov [r14+FT_NDIM], eax
 lea rsi, [rax*8]
 mov rdi, rsp
 call fg_take
 test rax, rax
 jz .Lgg_bad
 lea rdi, [r14+FT_DIMS]
 mov rsi, rax
 mov edx, [r14+FT_NDIM]
 shl edx, 3
 call memcpy@PLT
 mov rdi, rsp
 mov esi, 12
 call fg_take
 test rax, rax
 jz .Lgg_bad
 mov edx, [rax]
 mov [r14+FT_TYPE], edx
 mov rax, [rax+4]
 mov [r14+FT_OFFSET], rax
 mov rdi, r14
 call flash_tensor_shape
 test rax, rax
 jnz .Lgg_bad
 xor r15d, r15d
.Lgg_duplicate:
 cmp r15, r13
 jae .Lgg_next_tensor
 imul rax, r15, FT_SIZE
 add rax, [rbx+FG_TENSORS]
 mov rdi, [rax+FT_NAME]
 mov rsi, [r14+FT_NAME]
 call strcmp@PLT
 test eax, eax
 jz .Lgg_bad
 inc r15
 jmp .Lgg_duplicate
.Lgg_next_tensor:
 inc r13
 jmp .Lgg_tensors
.Lgg_payload:
 mov rax, [rsp]
 sub rax, [rsp+16]
 mov rcx, [rsp+48]
 dec rcx
 add rax, rcx
 jc .Lgg_bad
 not rcx
 and rax, rcx
 mov [rsp+64], rax
 mov [rsp+72], rax
 xor r13d, r13d
.Lgg_extents:
 cmp r13, r12
 jae .Lgg_success
 imul r14, r13, FT_SIZE
 add r14, [rbx+FG_TENSORS]
 mov rax, [r14+FT_OFFSET]
 mov rcx, [rsp+48]
 dec rcx
 test rax, rcx
 jnz .Lgg_bad
 add rax, [rsp+64]
 jc .Lgg_bad
 cmp rax, [rsp+72]
 jb .Lgg_bad
 mov [r14+FT_OFFSET], rax
 add rax, [r14+FT_BYTES]
 jc .Lgg_bad
 cmp rax, [rsp+24]
 ja .Lgg_bad
 mov [rsp+72], rax
 inc r13
 jmp .Lgg_extents
.Lgg_success:
 mov rdi, [rsp+16]
 mov rsi, [rsp+24]
 call file_unmap
 mov rdi, [rsp+40]
 call free@PLT
 mov rax, rbx
 jmp .Lgg_out
.Lgg_bad_map:
 mov rdi, rax
 mov rsi, rdx
 call file_unmap
 jmp .Lgg_null
.Lgg_bad:
 mov rdi, [rsp+32]
 call free@PLT
 mov rdi, [rsp+40]
 call free@PLT
 mov rdi, [rsp+16]
 mov rsi, [rsp+24]
 call file_unmap
 mov rdi, rbx
 call flash_gguf_free
.Lgg_null:
 xor eax, eax
.Lgg_out:
 FN_LEAVE 112
flash_gguf_free:
 FN_ENTER 0
 mov rbx, rdi
 test rbx, rbx
 jz 3f
 cmp qword ptr [rbx+FG_TENSORS], 0
 je 2f
 xor r12d, r12d
1:
 cmp r12, [rbx+FG_COUNT]
 jae 2f
 imul r13, r12, FT_SIZE
 add r13, [rbx+FG_TENSORS]
 mov rdi, [r13+FT_NAME]
 call free@PLT
 mov rdi, [r13+FT_PATH]
 call free@PLT
 inc r12
 jmp 1b
2:
 mov rdi, [rbx+FG_TENSORS]
 call free@PLT
 mov rdi, [rbx+FG_ARCH]
 call free@PLT
 mov rdi, rbx
 call free@PLT
3:
 FN_LEAVE 0
.section .note.GNU-stack,"",@progbits
