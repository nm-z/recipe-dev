.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
fv_attached: .asciz "ATTACHED ranks=%lu tensors=%lu full_model_and_mtp=%lu\n"
fv_tensor: .asciz "verified %s cumulative_bytes=%lu\n"
fv_done: .asciz "VERIFIED bytes=%lu mode=%s\n"
fv_all: .asciz "all_gpu_bytes"
fv_edge: .asciz "edge_rows"
fv_error: .asciz "resident: verification failed tensor=%s rank=%lu outer=%lu offset=%lu\n"
.text
.globl flash_verify, flash_describe_attach
flash_describe_attach:
 mov rcx, [rdi+FM_FULL]
 mov rdx, [rdi+FM_NTENSORS]
 mov rsi, [rdi+FM_RANKS]
 lea rdi, [rip+fv_attached]
 xor eax, eax
 jmp printf@PLT
# Verify mapped source bytes against packed GPU stripes. Full checks transfer
# bounded chunks and visit every expert; edge checks retain four rows per rank.
flash_verify:
 FN_ENTER 112
 mov rbx, rdi
 mov [rsp+104], rsi
 mov qword ptr [rsp+8], 0
 mov qword ptr [rsp+16], 0
 mov qword ptr [rsp+24], 0
 mov qword ptr [rsp+32], 0
 mov qword ptr [rsp+40], 0
 mov qword ptr [rsp+48], 0
 mov qword ptr [rsp+56], 0
 mov qword ptr [rsp+64], 0
 mov qword ptr [rsp+96], 0
 mov edi, 8388608
 call malloc@PLT
 mov [rsp], rax
 test rax, rax
 jz .Lverify_error
 xor r12d, r12d
.Lverify_tensor:
 cmp r12, [rbx+FM_NTENSORS]
 jae .Lverify_done
 imul r13, r12, FT_SIZE
 add r13, [rbx+FM_TENSORS]
 mov [rsp+96], r13
 mov rdi, [r13+FT_PATH]
 call file_map
 test rax, rax
 js .Lverify_error
 mov [rsp+16], rax
 mov [rsp+24], rdx
 mov rcx, [r13+FT_OFFSET]
 add rcx, [r13+FT_BYTES]
 jc .Lverify_error
 cmp rcx, rdx
 ja .Lverify_error
 cmp qword ptr [r13+FT_HOST], 0
 jne .Lverify_host
 xor r14d, r14d
.Lverify_rank:
 mov [rsp+32], r14
 cmp r14, [rbx+FM_RANKS]
 jae .Lverify_next
 imul r15, r14, FS_SIZE
 add r15, [r13+FT_SLICES]
 cmp qword ptr [r15+FS_ROWS], 0
 je .Lverify_next_rank
 imul rax, r14, FD_SIZE
 add rax, [rbx+FM_DEVICES]
 mov [rsp+88], rax
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lverify_error
 mov rax, [r15+FS_ROWS]
 mul qword ptr [r13+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Lverify_error
 mov [rsp+72], rax        # stripe length
 cmp qword ptr [rsp+104], 0
 je 1f
 mov rdi, r13
 mov rsi, r15
 mov rdx, [rsp+88]
 mov rcx, [rsp]
 mov r8, [rsp+16]
 call fv_full_rank
 test eax, eax
 jz 2f
 mov [rsp+48], rdx
 mov rax, rdx
 xor edx, edx
 div qword ptr [rsp+72]
 mov [rsp+40], rax
 jmp .Lverify_error
2:
 add [rsp+8], rdx
 jmp .Lverify_next_rank
1:
 mov qword ptr [rsp+40], 0
 mov qword ptr [rsp+80], 0 # edge outer iteration
.Lverify_outer:
 mov rax, [rsp+40]
 cmp rax, [r13+FT_OUTER]
 jae .Lverify_next_rank
 mov qword ptr [rsp+48], 0
 mov qword ptr [rsp+56], 0 # edge row iteration
.Lverify_chunk:
 mov rax, [rsp+48]
 cmp rax, [rsp+72]
 jae .Lverify_next_outer
 mov rdx, [r13+FT_ROW_BYTES]
 cmp rdx, 8388608
 ja .Lverify_error
 mov [rsp+64], rdx
 mov rax, [rsp+40]
 mul qword ptr [rsp+72]
 test rdx, rdx
 jnz .Lverify_error
 add rax, [r15+FS_OFFSET]
 jc .Lverify_error
 add rax, [rsp+48]
 jc .Lverify_error
 mov rcx, [rsp+88]
 mov rsi, [rcx+FD_POINTER]
 add rsi, rax
 jc .Lverify_error
 mov rdi, [rsp]
 mov rdx, [rsp+64]
 call [rip+cu+F_CU_DTOH]
 test eax, eax
 jnz .Lverify_error
 mov rax, [rsp+40]
 mul qword ptr [r13+FT_ROWS]
 test rdx, rdx
 jnz .Lverify_error
 add rax, [r15+FS_FIRST]
 jc .Lverify_error
 mul qword ptr [r13+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Lverify_error
 add rax, [r13+FT_OFFSET]
 jc .Lverify_error
 add rax, [rsp+48]
 jc .Lverify_error
 mov rsi, [rsp+16]
 add rsi, rax
 mov rdi, [rsp]
 mov rdx, [rsp+64]
 call memcmp@PLT
 test eax, eax
 jnz .Lverify_error
 mov rax, [rsp+64]
 add [rsp+8], rax
.Lverify_edge_next:
 inc qword ptr [rsp+56]
 cmp qword ptr [rsp+56], 2
 jae .Lverify_next_outer
 mov rax, [rsp+72]
 sub rax, [r13+FT_ROW_BYTES]
 mov [rsp+48], rax
 jmp .Lverify_chunk
.Lverify_next_outer:
.Lverify_edge_outer:
 inc qword ptr [rsp+80]
 cmp qword ptr [rsp+80], 2
 jae .Lverify_next_rank
 mov rax, [r13+FT_OUTER]
 dec rax
 mov [rsp+40], rax
 jmp .Lverify_outer
.Lverify_next_rank:
 inc r14
 jmp .Lverify_rank
.Lverify_host:
 cmp qword ptr [r13+FT_ROW_BYTES], 8388608
 ja .Lverify_error
 xor r14d, r14d
.Lverify_host_row:
 test r14d, r14d
 jz 1f
 mov r14, [r13+FT_ROWS]
 dec r14
1:
 mov rdi, rbx
 mov rsi, r13
 mov rdx, r14
 mov rcx, [rsp]
 call flash_host_row
 test rax, rax
 jnz .Lverify_error
 mov rax, r14
 mul qword ptr [r13+FT_ROW_BYTES]
 add rax, [r13+FT_OFFSET]
 mov rsi, [rsp+16]
 add rsi, rax
 mov rdi, [rsp]
 mov rdx, [r13+FT_ROW_BYTES]
 call memcmp@PLT
 test eax, eax
 jnz .Lverify_error
 mov rax, [r13+FT_ROW_BYTES]
 add [rsp+8], rax
 test r14d, r14d
 jnz .Lverify_next
 # The final row may equal the first row; preserve two checks in that case.
 mov r14d, 1
 mov qword ptr [rsp+80], 1
 jmp .Lverify_host_last
.Lverify_host_last:
 mov r14, [r13+FT_ROWS]
 dec r14
 mov rdi, rbx
 mov rsi, r13
 mov rdx, r14
 mov rcx, [rsp]
 call flash_host_row
 test rax, rax
 jnz .Lverify_error
 mov rax, r14
 mul qword ptr [r13+FT_ROW_BYTES]
 add rax, [r13+FT_OFFSET]
 mov rsi, [rsp+16]
 add rsi, rax
 mov rdi, [rsp]
 mov rdx, [r13+FT_ROW_BYTES]
 call memcmp@PLT
 test eax, eax
 jnz .Lverify_error
 mov rax, [r13+FT_ROW_BYTES]
 add [rsp+8], rax
.Lverify_next:
 mov rdi, [rsp+16]
 mov rsi, [rsp+24]
 call file_unmap
 mov qword ptr [rsp+16], 0
 mov qword ptr [rsp+24], 0
 cmp qword ptr [rsp+104], 0
 je 1f
 lea rdi, [rip+fv_tensor]
 mov rsi, [r13+FT_NAME]
 mov rdx, [rsp+8]
 xor eax, eax
 call printf@PLT
1:
 inc r12
 jmp .Lverify_tensor
.Lverify_done:
 lea rdi, [rip+fv_done]
 mov rsi, [rsp+8]
 lea rdx, [rip+fv_edge]
 cmp qword ptr [rsp+104], 0
 je 1f
 lea rdx, [rip+fv_all]
1:
 xor eax, eax
 call printf@PLT
 xor r12d, r12d
 jmp .Lverify_cleanup
.Lverify_error:
 mov r13, [rsp+96]
 test r13, r13
 jz 1f
 lea rdi, [rip+fv_error]
 mov rsi, [r13+FT_NAME]
 mov rdx, [rsp+32]
 mov rcx, [rsp+40]
 mov r8, [rsp+48]
 xor eax, eax
 call printf@PLT
1:
 mov r12d, 1
.Lverify_cleanup:
 mov rdi, [rsp+16]
 mov rsi, [rsp+24]
 call file_unmap
 mov rdi, [rsp]
 call free@PLT
 mov eax, r12d
 FN_LEAVE 112
# One bounded download can span several experts. Compare each section with
# its original unpartitioned source stripe, preserving contiguous GPU reads.
fv_full_rank:
 FN_ENTER 64
 mov r12, rdi             # tensor
 mov r13, rsi             # slice
 mov r14, rdx             # device
 mov r15, rcx             # bounded host buffer
 mov [rsp+16], r8         # mapped source base
 xor ebp, ebp
 mov qword ptr [rsp+32], 0
 mov rax, [r13+FS_ROWS]
 mul qword ptr [r12+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Lfull_rank_bad
 mov [rsp], rax           # bytes per expert stripe
 mul qword ptr [r12+FT_OUTER]
 test rdx, rdx
 jnz .Lfull_rank_bad
 mov [rsp+8], rax         # packed shard bytes
.Lfull_rank_chunk:
 cmp rbp, [rsp+8]
 jae .Lfull_rank_done
 mov rdx, [rsp+8]
 sub rdx, rbp
 mov eax, 8388608
 cmp rdx, rax
 cmova rdx, rax
 mov [rsp+24], rdx
 mov qword ptr [rsp+32], 0
 mov rsi, [r14+FD_POINTER]
 add rsi, [r13+FS_OFFSET]
 jc .Lfull_rank_bad
 add rsi, rbp
 jc .Lfull_rank_bad
 mov rdi, r15
 call [rip+cu+F_CU_DTOH]
 test eax, eax
 jnz .Lfull_rank_bad
 mov qword ptr [rsp+32], 0
.Lfull_rank_compare:
 mov rax, rbp
 add rax, [rsp+32]
 xor edx, edx
 div qword ptr [rsp]
 mov [rsp+40], rdx        # byte within this expert's stripe
 mul qword ptr [r12+FT_ROWS]
 add rax, [r13+FS_FIRST]
 mul qword ptr [r12+FT_ROW_BYTES]
 add rax, [rsp+40]
 add rax, [r12+FT_OFFSET]
 mov rsi, [rsp+16]
 add rsi, rax
 mov rdx, [rsp]
 sub rdx, [rsp+40]
 mov rax, [rsp+24]
 sub rax, [rsp+32]
 cmp rdx, rax
 cmova rdx, rax
 mov [rsp+48], rdx
 mov rdi, r15
 add rdi, [rsp+32]
 call memcmp@PLT
 test eax, eax
 jnz .Lfull_rank_bad
 mov rax, [rsp+48]
 add [rsp+32], rax
 mov rax, [rsp+32]
 cmp rax, [rsp+24]
 jb .Lfull_rank_compare
 add rbp, [rsp+24]
 jmp .Lfull_rank_chunk
.Lfull_rank_done:
 mov rdx, [rsp+8]
 xor eax, eax
 jmp .Lfull_rank_out
.Lfull_rank_bad:
 mov rdx, rbp
 add rdx, [rsp+32]
 mov eax, 1
.Lfull_rank_out:
 FN_LEAVE 64
.section .note.GNU-stack,"",@progbits
