.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
fs_meminfo: .asciz "/proc/meminfo"
fs_available: .asciz "MemAvailable:"
fs_ready: .asciz "READY socket=%s full_model_and_mtp=%lu tensors=%lu\n"
fs_loaded: .asciz "loaded %s bytes=%lu\n"
fs_fenced: .asciz "fenced device=0 prefix_bytes=6081740800 blocked_bytes=1782579200 blocker=0x%lx\n"
fs_status: .asciz "ready full_model_and_mtp=%lu tensors=%lu host_bytes=%lu\n"
fs_manifest_cmd: .asciz "MANIFEST"
fs_status_cmd: .asciz "STATUS"
fs_stop_cmd: .asciz "STOP"
fs_stopped: .ascii "STOPPED\n"
fs_error: .ascii "ERROR unknown command\n"
fs_magic: .ascii "FNRIPC01"
fs_host_prefix: .asciz "HOST"
fs_load_error: .asciz "resident: holder failure stage=%lu status=%d\n"
fs_capacity_error: .asciz "resident: insufficient memory device=%lu free_bytes=%lu required_bytes=%lu reserve_bytes=268435456\n"
.section .text
.globl flash_serve, flash_manifest_write
# Encode the original little-endian wire protocol, not native record bytes.
flash_manifest_write:
 FN_ENTER 32
 mov rbx, rdi
 mov r12d, esi
 lea rsi, [rip+fs_magic]
 mov edi, r12d
 mov edx, 8
 call fn_write
 test rax, rax
 jnz .Lencode_out
 mov eax, [rbx+FM_FULL]
 mov [rsp], eax
 mov eax, [rbx+FM_RANKS]
 mov [rsp+4], eax
 mov edi, r12d
 mov rsi, rsp
 mov edx, 8
 call fn_write
 test rax, rax
 jnz .Lencode_out
 xor r13d, r13d
.Lencode_devices:
 imul r14, r13, FD_SIZE
 add r14, [rbx+FM_DEVICES]
 mov eax, [r14+FD_ORDINAL]
 mov [rsp], eax
 mov rax, [r14+FD_BYTES]
 mov [rsp+4], rax
 mov edi, r12d
 mov rsi, rsp
 mov edx, 12
 call fn_write
 test rax, rax
 jnz .Lencode_out
 mov edi, r12d
 lea rsi, [r14+FD_HANDLE]
 mov edx, 64
 call fn_write
 test rax, rax
 jnz .Lencode_out
 inc r13
 cmp r13, [rbx+FM_RANKS]
 jb .Lencode_devices
 mov eax, [rbx+FM_NTENSORS]
 mov [rsp], eax
 mov edi, r12d
 mov rsi, rsp
 mov edx, 4
 call fn_write
 test rax, rax
 jnz .Lencode_out
 xor r13d, r13d
.Lencode_tensors:
 cmp r13, [rbx+FM_NTENSORS]
 jae .Lencode_ok
 imul r14, r13, FT_SIZE
 add r14, [rbx+FM_TENSORS]
 mov rsi, [r14+FT_NAME]
 mov edi, r12d
 call fs_write_string
 test rax, rax
 jnz .Lencode_out
 mov rsi, [r14+FT_PATH]
 mov edi, r12d
 call fs_write_string
 test rax, rax
 jnz .Lencode_out
 mov edi, r12d
 lea rsi, [r14+FT_TYPE]
 mov edx, 8
 call fn_write
 test rax, rax
 jnz .Lencode_out
 mov edi, r12d
 lea rsi, [r14+FT_DIMS]
 mov edx, [r14+FT_NDIM]
 shl edx, 3
 call fn_write
 test rax, rax
 jnz .Lencode_out
 mov edi, r12d
 lea rsi, [r14+FT_OFFSET]
 mov edx, 8
 call fn_write
 test rax, rax
 jnz .Lencode_out
 xor eax, eax
 cmp qword ptr [r14+FT_HOST], 0
 jne 1f
 mov eax, [rbx+FM_RANKS]
1:
 mov [rsp], eax
 mov edi, r12d
 mov rsi, rsp
 mov edx, 4
 call fn_write
 test rax, rax
 jnz .Lencode_out
 cmp qword ptr [r14+FT_HOST], 0
 jne 2f
 mov edi, r12d
 mov rsi, [r14+FT_SLICES]
 mov rdx, [rbx+FM_RANKS]
 imul rdx, FS_SIZE
 call fn_write
 test rax, rax
 jnz .Lencode_out
2:
 inc r13
 jmp .Lencode_tensors
.Lencode_ok:
 xor eax, eax
.Lencode_out:
 FN_LEAVE 32
fs_write_string:
 FN_ENTER 16
 mov ebx, edi
 mov r12, rsi
 mov rdi, rsi
 call strlen@PLT
 mov [rsp], rax
 mov edi, ebx
 mov rsi, rsp
 mov edx, 8
 call fn_write
 test rax, rax
 jnz 1f
 mov edi, ebx
 mov rsi, r12
 mov rdx, [rsp]
 call fn_write
1:
 FN_LEAVE 16
# Check host PLE's required RAM using MemAvailable, retaining 2 GiB headroom.
fs_host_capacity:
 FN_ENTER 4112
 mov rbx, rdi
 cmp qword ptr [rbx+FN_HOST_BYTES], 0
 je .Lcapacity_ok
 lea rdi, [rip+fs_meminfo]
 xor esi, esi
 call open@PLT
 test eax, eax
 js .Lcapacity_bad
 mov r12d, eax
 mov edi, eax
 mov rsi, rsp
 mov edx, 4095
 call read@PLT
 mov r13, rax
 mov edi, r12d
 call close@PLT
 test r13, r13
 jle .Lcapacity_bad
 mov byte ptr [rsp+r13], 0
 mov rdi, rsp
 lea rsi, [rip+fs_available]
 call strstr@PLT
 test rax, rax
 jz .Lcapacity_bad
 lea rdi, [rax+13]
 xor esi, esi
 mov edx, 10
 call strtoul@PLT
 mov ecx, 1024
 mul rcx
 test rdx, rdx
 jnz .Lcapacity_bad
 mov rcx, [rbx+FN_HOST_BYTES]
 mov edx, 2147483648
 add rcx, rdx
 jc .Lcapacity_bad
 cmp rax, rcx
 jb .Lcapacity_bad
.Lcapacity_ok:
 xor eax, eax
 jmp .Lcapacity_out
.Lcapacity_bad:
 mov rax, -12
.Lcapacity_out:
 FN_LEAVE 4112
# Model, socket, partial flag. The caller owns cleanup of all arenas/contexts.
flash_serve:
 FN_ENTER 224
 mov rbx, rdi
 mov [rsp+8], rsi
 mov qword ptr [rsp+16], -1 # listener
 mov qword ptr [rsp+24], 0 # owns socket path
 mov qword ptr [rsp+32], 0 # file map
 mov qword ptr [rsp+40], 0 # map length
 mov qword ptr [rsp+48], 0 # loaded bytes
 mov qword ptr [rsp+56], 0 # source fd
 mov qword ptr [rsp+216], 1
 test edx, edx
 jnz 1f
 cmp qword ptr [rbx+FM_FULL], 0
 je .Lserve_bad
 jmp 2f
1:
 mov qword ptr [rbx+FM_FULL], 0
2:
 mov rdi, rsi
 call strlen@PLT
 test rax, rax
 jz .Lserve_bad
 cmp rax, 107
 ja .Lserve_bad
 mov [rsp+64], rax
 mov qword ptr [rsp+216], 2
 # Binding the socket before any CUDA allocation rejects existing owners.
 mov edi, 1
 mov esi, 1
 xor edx, edx
 call socket@PLT
 test eax, eax
 js .Lserve_bad
 mov [rsp+16], rax
 lea rdi, [rsp+96]
 xor esi, esi
 mov edx, 112
 call memset@PLT
 mov word ptr [rsp+96], 1
 lea rdi, [rsp+98]
 mov rsi, [rsp+8]
 mov rdx, [rsp+64]
 inc rdx
 call memcpy@PLT
 mov edi, [rsp+16]
 lea rsi, [rsp+96]
 mov rdx, [rsp+64]
 add rdx, 3
 call bind@PLT
 test eax, eax
 jnz .Lserve_bad
 mov qword ptr [rsp+24], 1
 mov rdi, [rsp+8]
 mov esi, 0x180
 call chmod@PLT
 test eax, eax
 jnz .Lserve_bad
 mov rdi, [rsp+8]
 call strdup@PLT
 mov [rbx+FM_SOCKET], rax
 test rax, rax
 jz .Lserve_bad
 mov qword ptr [rsp+216], 3
 mov rdi, rbx
 call fs_host_capacity
 test rax, rax
 jnz .Lserve_bad
 mov qword ptr [rsp+216], 4
 call cuda_load
 test eax, eax
 jnz .Lserve_bad
 xor edi, edi
 call [rip+cu+F_CU_INIT]
 test eax, eax
 jnz .Lserve_bad
 mov qword ptr [rbx+FN_MODE], 2
 xor r12d, r12d
.Lserve_context:
 mov qword ptr [rsp+216], 5
 imul r13, r12, FD_SIZE
 add r13, [rbx+FM_DEVICES]
 lea rdi, [rsp]
 mov esi, [r13+FD_ORDINAL]
 call [rip+cu+F_CU_DEVICE]
 test eax, eax
 jnz .Lserve_bad
 lea rdi, [r13+FD_CONTEXT]
 mov qword ptr [rsp+216], 6
 xor esi, esi
 mov edx, [rsp]
 call [rip+cu+F_CU_CTX_CREATE]
 test eax, eax
 jnz .Lserve_bad
 lea rdi, [rsp+72]
 mov qword ptr [rsp+216], 7
 mov esi, 16
 mov edx, [rsp]
 call [rip+cu+F_CU_ATTRIBUTE]
 test eax, eax
 jnz .Lserve_bad
 mov eax, [rsp+72]
 mov [r13+FD_SMS], rax
 lea rdi, [rsp+72]
 mov esi, 75
 mov edx, [rsp]
 call [rip+cu+F_CU_ATTRIBUTE]
 test eax, eax
 jnz .Lserve_bad
 cmp dword ptr [rsp+72], 5
 jne .Lserve_bad
 lea rdi, [rsp+72]
 mov esi, 76
 mov edx, [rsp]
 call [rip+cu+F_CU_ATTRIBUTE]
 test eax, eax
 jnz .Lserve_bad
 cmp dword ptr [rsp+72], 2
 jne .Lserve_bad
 lea rdi, [rsp+72]
 lea rsi, [rsp+80]
 mov qword ptr [rsp+216], 8
 call [rip+cu+F_CU_MEM_INFO]
 test eax, eax
 jnz .Lserve_bad
 mov rax, [r13+FD_BYTES]
 add rax, 268435456
 jc .Lserve_bad
 cmp qword ptr [r13+FD_ORDINAL], 0
 jne .Lserve_capacity
 add rax, 1782579200
 jc .Lserve_bad
 mov rcx, 7864320000
 cmp rax, rcx
 cmovb rax, rcx
.Lserve_capacity:
 cmp rax, [rsp+72]
 ja .Lserve_no_capacity
 cmp qword ptr [r13+FD_ORDINAL], 0
 jne .Lserve_arena
 lea rdi, [rsp+88]
 mov qword ptr [rsp+216], 9
 mov rsi, 6081740800
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lserve_bad
 lea rdi, [rbx+FN_FENCES+r12*8]
 mov esi, 1782579200
 call [rip+cu+F_CU_ALLOC]
 mov r14d, eax
 mov rdi, [rsp+88]
 call [rip+cu+F_CU_FREE]
 test eax, eax
 jnz .Lserve_bad
 test r14d, r14d
 jnz .Lserve_bad
 lea rdi, [rip+fs_fenced]
 mov rsi, [rbx+FN_FENCES+r12*8]
 xor eax, eax
 call printf@PLT
.Lserve_arena:
 mov qword ptr [rsp+216], 10
 lea rdi, [r13+FD_POINTER]
 mov rsi, [r13+FD_BYTES]
 test rsi, rsi
 jnz 1f
 mov esi, 1
1:
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lserve_bad
 inc r12
 cmp r12, [rbx+FM_RANKS]
 jb .Lserve_context
 # GPU tensors first; host PLE last. File mapping avoids a tensor-sized staging
 # allocation and each expert's stripe uploads directly into its arena.
 xor r12d, r12d
.Lserve_gpu_tensor:
 mov qword ptr [rsp+216], 11
 cmp r12, [rbx+FM_NTENSORS]
 jae .Lserve_host_start
 imul r13, r12, FT_SIZE
 add r13, [rbx+FM_TENSORS]
 cmp qword ptr [r13+FT_HOST], 0
 jne .Lserve_next_gpu
 mov rdi, [r13+FT_PATH]
 call file_map
 test rax, rax
 js .Lserve_bad
 mov [rsp+32], rax
 mov [rsp+40], rdx
 mov rcx, [r13+FT_OFFSET]
 add rcx, [r13+FT_BYTES]
 jc .Lserve_bad
 cmp rcx, rdx
 ja .Lserve_bad
 xor r14d, r14d
.Lserve_gpu_rank:
 imul r15, r14, FS_SIZE
 add r15, [r13+FT_SLICES]
 cmp qword ptr [r15+FS_ROWS], 0
 je .Lserve_next_gpu_rank
 imul rax, r14, FD_SIZE
 add rax, [rbx+FM_DEVICES]
 mov [rsp+56], rax
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lserve_bad
 mov rax, [r15+FS_ROWS]
 mul qword ptr [r13+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Lserve_bad
 mov [rsp+72], rax
 xor ebp, ebp
.Lserve_gpu_outer:
 mov rax, rbp
 mul qword ptr [r13+FT_ROWS]
 add rax, [r15+FS_FIRST]
 mul qword ptr [r13+FT_ROW_BYTES]
 add rax, [r13+FT_OFFSET]
 mov rsi, [rsp+32]
 add rsi, rax
 mov rax, rbp
 mul qword ptr [rsp+72]
 add rax, [r15+FS_OFFSET]
 mov rcx, [rsp+56]
 mov rdi, [rcx+FD_POINTER]
 add rdi, rax
 mov rdx, [rsp+72]
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lserve_bad
 inc rbp
 cmp rbp, [r13+FT_OUTER]
 jb .Lserve_gpu_outer
.Lserve_next_gpu_rank:
 inc r14
 cmp r14, [rbx+FM_RANKS]
 jb .Lserve_gpu_rank
 mov rdi, [rsp+32]
 mov rsi, [rsp+40]
 call file_unmap
 mov qword ptr [rsp+32], 0
 mov qword ptr [rsp+40], 0
 mov rax, [r13+FT_BYTES]
 add [rsp+48], rax
 lea rdi, [rip+fs_loaded]
 mov rsi, [r13+FT_NAME]
 mov rdx, [rsp+48]
 xor eax, eax
 call printf@PLT
.Lserve_next_gpu:
 inc r12
 jmp .Lserve_gpu_tensor
.Lserve_host_start:
 xor r12d, r12d
.Lserve_host_tensor:
 mov qword ptr [rsp+216], 12
 cmp r12, [rbx+FM_NTENSORS]
 jae .Lserve_handles
 imul r13, r12, FT_SIZE
 add r13, [rbx+FM_TENSORS]
 cmp qword ptr [r13+FT_HOST], 0
 je .Lserve_next_host
 mov rdi, [r13+FT_BYTES]
 call malloc@PLT
 test rax, rax
 jz .Lserve_bad
 mov [r13+FT_HOST], rax
 mov rdi, [r13+FT_PATH]
 xor esi, esi
 call open@PLT
 test eax, eax
 js .Lserve_bad
 mov r14d, eax
 mov edi, eax
 mov rsi, [r13+FT_HOST]
 mov rdx, [r13+FT_BYTES]
 mov rcx, [r13+FT_OFFSET]
 call fn_pread
 mov r15, rax
 mov edi, r14d
 call close@PLT
 test r15, r15
 jnz .Lserve_bad
.Lserve_next_host:
 inc r12
 jmp .Lserve_host_tensor
.Lserve_handles:
 xor r12d, r12d
.Lserve_handle:
 mov qword ptr [rsp+216], 13
 imul r13, r12, FD_SIZE
 add r13, [rbx+FM_DEVICES]
 mov rdi, [r13+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lserve_bad
 call [rip+cu+F_CU_SYNC]
 test eax, eax
 jnz .Lserve_bad
 lea rdi, [r13+FD_HANDLE]
 mov rsi, [r13+FD_POINTER]
 call [rip+cu+F_CU_IPC_GET]
 test eax, eax
 jnz .Lserve_bad
 inc r12
 cmp r12, [rbx+FM_RANKS]
 jb .Lserve_handle
 mov edi, [rsp+16]
 mov qword ptr [rsp+216], 14
 mov esi, 128
 call listen@PLT
 test eax, eax
 jnz .Lserve_bad
 lea rdi, [rip+fs_ready]
 mov rsi, [rbx+FM_SOCKET]
 mov rdx, [rbx+FM_FULL]
 mov rcx, [rbx+FM_NTENSORS]
 xor eax, eax
 call printf@PLT
 xor edi, edi
 call fflush@PLT
 mov rdi, rbx
 mov esi, [rsp+16]
 call fs_loop
 mov r12, rax
 jmp .Lserve_cleanup
.Lserve_no_capacity:
 mov rcx, rax
 lea rdi, [rip+fs_capacity_error]
 mov rsi, [r13+FD_ORDINAL]
 mov rdx, [rsp+72]
 xor eax, eax
 call printf@PLT
 mov eax, 2
.Lserve_bad:
 mov edx, eax
 lea rdi, [rip+fs_load_error]
 mov rsi, [rsp+216]
 xor eax, eax
 call printf@PLT
 mov r12, -1
.Lserve_cleanup:
 mov rdi, [rsp+32]
 mov rsi, [rsp+40]
 call file_unmap
 mov edi, [rsp+16]
 cmp edi, -1
 je 1f
 call close@PLT
1:
 cmp qword ptr [rsp+24], 0
 je 2f
 mov rdi, [rsp+8]
 call unlink@PLT
2:
 mov rax, r12
 FN_LEAVE 224
# Sequential request service retains the original one-connection-per-command
# semantics. Timeouts bound clients that never send a newline or consume data.
fs_loop:
 FN_ENTER 4256
 mov rbx, rdi
 mov r12d, esi
.Lservice_accept:
 mov edi, r12d
 xor esi, esi
 xor edx, edx
 call accept@PLT
 test eax, eax
 js .Lservice_accept_error
 mov r13d, eax
 mov qword ptr [rsp+4096], 5
 mov qword ptr [rsp+4104], 0
 mov edi, r13d
 mov esi, 1
 mov edx, 20
 lea rcx, [rsp+4096]
 mov r8d, 16
 call setsockopt@PLT
 test eax, eax
 jnz .Lservice_close
 mov qword ptr [rsp+4096], 30
 mov edi, r13d
 mov esi, 1
 mov edx, 21
 lea rcx, [rsp+4096]
 mov r8d, 16
 call setsockopt@PLT
 test eax, eax
 jnz .Lservice_close
 xor r14d, r14d
.Lservice_read:
 cmp r14, 4094
 jae .Lservice_unknown
 mov edi, r13d
 lea rsi, [rsp+r14]
 mov edx, 1
 call fn_read
 test rax, rax
 jnz .Lservice_close
 cmp byte ptr [rsp+r14], 10
 je .Lservice_command
 inc r14
 jmp .Lservice_read
.Lservice_command:
 inc r14
 mov byte ptr [rsp+r14], 0
 # Match the original command parser's ASCII whitespace handling, including
 # CRLF and tabs. Token storage reuses the no-longer-needed timeout fields.
 xor r14d, r14d
 xor r15d, r15d
.Lservice_token_skip:
 movzx eax, byte ptr [rsp+r14]
 test eax, eax
 jz .Lservice_tokens_done
 cmp eax, 32
 ja .Lservice_token_start
 inc r14
 jmp .Lservice_token_skip
.Lservice_token_start:
 cmp r15, 4
 jae .Lservice_unknown
 lea rax, [rsp+r14]
 mov [rsp+4096+r15*8], rax
 inc r15
.Lservice_token_body:
 inc r14
 movzx eax, byte ptr [rsp+r14]
 test eax, eax
 jz .Lservice_tokens_done
 cmp eax, 32
 ja .Lservice_token_body
 mov byte ptr [rsp+r14], 0
 inc r14
 jmp .Lservice_token_skip
.Lservice_tokens_done:
 test r15, r15
 jz .Lservice_unknown
 cmp r15, 1
 jne .Lservice_host_command
 mov rdi, [rsp+4096]
 lea rsi, [rip+fs_manifest_cmd]
 call strcmp@PLT
 test eax, eax
 jz .Lservice_manifest
 mov rdi, [rsp+4096]
 lea rsi, [rip+fs_status_cmd]
 call strcmp@PLT
 test eax, eax
 jz .Lservice_status
 mov rdi, [rsp+4096]
 lea rsi, [rip+fs_stop_cmd]
 call strcmp@PLT
 test eax, eax
 jz .Lservice_stop
.Lservice_host_command:
 cmp r15, 3
 jne .Lservice_unknown
 mov rdi, [rsp+4096]
 lea rsi, [rip+fs_host_prefix]
 call strcmp@PLT
 test eax, eax
 jz .Lservice_host
.Lservice_unknown:
 mov edi, r13d
 lea rsi, [rip+fs_error]
 mov edx, 22
 call fn_write
 jmp .Lservice_close
.Lservice_manifest:
 mov rdi, rbx
 mov esi, r13d
 call flash_manifest_write
 jmp .Lservice_close
.Lservice_status:
 lea rdi, [rsp+4128]
 mov esi, 128
 lea rdx, [rip+fs_status]
 mov rcx, [rbx+FM_FULL]
 mov r8, [rbx+FM_NTENSORS]
 mov r9, [rbx+FN_HOST_BYTES]
 xor eax, eax
 call snprintf@PLT
 mov edx, eax
 lea rsi, [rsp+4128]
 mov edi, r13d
 call fn_write
 jmp .Lservice_close
.Lservice_host:
 mov r15, [rsp+4104]
 mov rdi, [rsp+4112]
 cmp byte ptr [rdi], '-'
 je .Lservice_unknown
 lea rsi, [rsp+4120]
 mov edx, 10
 call strtoul@PLT
 mov r14, rax
 mov rcx, [rsp+4120]
 cmp rcx, [rsp+4112]
 je .Lservice_unknown
 cmp byte ptr [rcx], 0
 jne .Lservice_unknown
 mov rdi, rbx
 mov rsi, r15
 call flash_tensor
 test rax, rax
 jz .Lservice_unknown
 mov r15, rax
 cmp qword ptr [r15+FT_HOST], 1
 jbe .Lservice_unknown
 mov rax, [r15+FT_ROWS]
 mul qword ptr [r15+FT_OUTER]
 cmp r14, rax
 jae .Lservice_unknown
 mov rax, r14
 mul qword ptr [r15+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Lservice_unknown
 mov rsi, [r15+FT_HOST]
 add rsi, rax
 mov rdx, [r15+FT_ROW_BYTES]
 mov edi, r13d
 call fn_write
 jmp .Lservice_close
.Lservice_stop:
 mov edi, r13d
 lea rsi, [rip+fs_stopped]
 mov edx, 8
 call fn_write
 mov edi, r13d
 call close@PLT
 xor eax, eax
 jmp .Lservice_out
.Lservice_close:
 mov edi, r13d
 call close@PLT
 jmp .Lservice_accept
.Lservice_accept_error:
 call __errno_location@PLT
 cmp dword ptr [rax], 4
 je .Lservice_accept
 mov rax, -1
.Lservice_out:
 FN_LEAVE 4256
.section .note.GNU-stack,"",@progbits
