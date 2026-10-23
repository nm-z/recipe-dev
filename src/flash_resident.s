.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
fn_magic: .ascii "FNRIPC01"
fn_manifest: .asciz "MANIFEST\n"
fn_host_fmt: .asciz "HOST %s %lu\n"
fn_ple: .asciz "per_layer_token_embd.weight"
.section .text
.globl fn_read, fn_write, fn_pread, fn_read_string, fn_connect, fn_utf8
.globl flash_tensor_shape, flash_model_read, flash_model_open
.globl flash_model_close, flash_tensor, flash_host_row
# Exact I/O returns zero or a negative errno. EOF is an error.
fn_read:
 mov r8, rdx
 mov r9, rsi
1:
 test rdx, rdx
 jz 3f
 xor eax, eax
 syscall
 cmp rax, -4
 je 1b
 test rax, rax
 jle 2f
 add rsi, rax
 sub rdx, rax
 jmp 1b
2:
 test rax, rax
 jnz 4f
 mov rax, -5
 ret
3:
 xor eax, eax
4:
 ret
# Socket writes use MSG_NOSIGNAL so disconnected peers cannot kill the holder.
fn_write:
 test rdx, rdx
 jz 3f
1:
 mov eax, 44
 mov r10d, 0x4000
 xor r8d, r8d
 xor r9d, r9d
 syscall
 cmp rax, -4
 je 1b
 test rax, rax
 jle 2f
 add rsi, rax
 sub rdx, rax
 test rdx, rdx
 jnz 1b
3:
 xor eax, eax
 ret
2:
 test rax, rax
 jnz 4f
 mov rax, -5
4:
 ret
# fd, buffer, length, file offset; no shared file cursor.
fn_pread:
 mov r10, rcx
1:
 test rdx, rdx
 jz 3f
 mov eax, 17
 syscall
 cmp rax, -4
 je 1b
 test rax, rax
 jle 2f
 add rsi, rax
 add r10, rax
 sub rdx, rax
 jmp 1b
2:
 test rax, rax
 jnz 4f
 mov rax, -5
 ret
3:
 xor eax, eax
4:
 ret
# fd -> allocated NUL string, NULL on bad length, embedded NUL, or I/O.
fn_read_string:
 FN_ENTER 16
 mov ebx, edi
 mov rsi, rsp
 mov edx, 8
 call fn_read
 test rax, rax
 jnz .Lstr_bad
 mov r12, [rsp]
 cmp r12, 16777216
 ja .Lstr_bad
 lea rdi, [r12+1]
 call malloc@PLT
 test rax, rax
 jz .Lstr_bad
 mov r13, rax
 mov edi, ebx
 mov rsi, rax
 mov rdx, r12
 call fn_read
 test rax, rax
 jnz .Lstr_free
 mov byte ptr [r13+r12], 0
 mov rdi, r13
 mov rsi, r12
 call fn_utf8
 test eax, eax
 jnz .Lstr_free
 mov rdi, r13
 xor esi, esi
 mov rdx, r12
 call memchr@PLT
 test rax, rax
 jnz .Lstr_free
 mov rax, r13
 jmp .Lstr_out
.Lstr_free:
 mov rdi, r13
 call free@PLT
.Lstr_bad:
 xor eax, eax
.Lstr_out:
 FN_LEAVE 16
# Validate Unicode scalar encodings, rejecting overlong forms, surrogates,
# incomplete sequences, and code points above U+10FFFF.
fn_utf8:
.Lutf8_next:
 test rsi, rsi
 jz .Lutf8_ok
 movzx eax, byte ptr [rdi]
 inc rdi
 dec rsi
 cmp eax, 127
 jbe .Lutf8_next
 cmp eax, 0xc2
 jb .Lutf8_bad
 mov r8d, 1
 mov r9d, 128
 mov r10d, eax
 and r10d, 31
 cmp eax, 0xdf
 jbe .Lutf8_cont
 mov r8d, 2
 mov r9d, 2048
 mov r10d, eax
 and r10d, 15
 cmp eax, 0xef
 jbe .Lutf8_cont
 cmp eax, 0xf4
 ja .Lutf8_bad
 mov r8d, 3
 mov r9d, 65536
 mov r10d, eax
 and r10d, 7
.Lutf8_cont:
 cmp rsi, r8
 jb .Lutf8_bad
.Lutf8_byte:
 movzx eax, byte ptr [rdi]
 inc rdi
 dec rsi
 mov edx, eax
 and edx, 0xc0
 cmp edx, 0x80
 jne .Lutf8_bad
 shl r10d, 6
 and eax, 63
 or r10d, eax
 dec r8d
 jnz .Lutf8_byte
 cmp r10d, r9d
 jb .Lutf8_bad
 cmp r10d, 0x10ffff
 ja .Lutf8_bad
 cmp r10d, 0xd800
 jb .Lutf8_next
 cmp r10d, 0xdfff
 jbe .Lutf8_bad
 jmp .Lutf8_next
.Lutf8_ok:
 xor eax, eax
 ret
.Lutf8_bad:
 mov eax, -22
 ret
# NUL socket path -> fd or negative errno. Timeouts bound stale clients.
fn_connect:
 FN_ENTER 160
 mov r12, rdi
 call strlen@PLT
 test rax, rax
 jz .Lconnect_bad
 cmp rax, 107
 ja .Lconnect_bad
 mov r13, rax
 mov edi, 1
 mov esi, 1
 xor edx, edx
 mov eax, 41
 syscall
 test rax, rax
 js .Lconnect_out
 mov ebx, eax
 mov word ptr [rsp], 1
 lea rdi, [rsp+2]
 mov rsi, r12
 lea rdx, [r13+1]
 call memcpy@PLT
 mov edi, ebx
 mov rsi, rsp
 lea rdx, [r13+3]
 mov eax, 42
 syscall
 test rax, rax
 js .Lconnect_close
 mov qword ptr [rsp+128], 30
 mov qword ptr [rsp+136], 0
 mov edi, ebx
 mov esi, 1
 mov edx, 20
 lea r10, [rsp+128]
 mov r8d, 16
 mov eax, 54
 syscall
 test rax, rax
 js .Lconnect_close
 mov edi, ebx
 mov esi, 1
 mov edx, 21
 lea r10, [rsp+128]
 mov r8d, 16
 mov eax, 54
 syscall
 test rax, rax
 js .Lconnect_close
 mov eax, ebx
 jmp .Lconnect_out
.Lconnect_close:
 mov r12, rax
 mov edi, ebx
 mov eax, 3
 syscall
 mov rax, r12
 jmp .Lconnect_out
.Lconnect_bad:
 mov rax, -22
.Lconnect_out:
 FN_LEAVE 160
# Derive and validate packed tensor dimensions without reading payload bytes.
flash_tensor_shape:
 FN_ENTER 0
 mov rbx, rdi
 mov eax, [rbx+FT_NDIM]
 cmp eax, 1
 jb .Lshape_bad
 cmp eax, 4
 ja .Lshape_bad
 mov r12d, eax
 xor ecx, ecx
1:
 cmp qword ptr [rbx+FT_DIMS+rcx*8], 0
 je .Lshape_bad
 inc ecx
 cmp ecx, r12d
 jb 1b
 mov edi, [rbx+FT_TYPE]
 mov rsi, [rbx+FT_DIMS]
 call flash_row_bytes
 test rax, rax
 jz .Lshape_bad
 mov [rbx+FT_ROW_BYTES], rax
 mov qword ptr [rbx+FT_ROWS], 1
 cmp r12d, 1
 je 2f
 mov rcx, [rbx+FT_DIMS+8]
 mov [rbx+FT_ROWS], rcx
2:
 mov rax, 1
 mov ecx, 2
3:
 cmp ecx, r12d
 jae 4f
 mul qword ptr [rbx+FT_DIMS+rcx*8]
 test rdx, rdx
 jnz .Lshape_bad
 inc ecx
 jmp 3b
4:
 mov [rbx+FT_OUTER], rax
 mul qword ptr [rbx+FT_ROWS]
 test rdx, rdx
 jnz .Lshape_bad
 mul qword ptr [rbx+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Lshape_bad
 mov [rbx+FT_BYTES], rax
 mov rdi, [rbx+FT_NAME]
 lea rsi, [rip+fn_ple]
 call strcmp@PLT
 test eax, eax
 sete al
 movzx eax, al
 mov [rbx+FT_HOST], rax
 xor eax, eax
 jmp .Lshape_out
.Lshape_bad:
 mov rax, -22
.Lshape_out:
 FN_LEAVE 0
.macro FN_READ target, bytes
 mov edi, r12d
 lea rsi, \target
 mov edx, \bytes
 call fn_read
 test rax, rax
 jnz .Ldecode_bad
.endm
# Decode FNRIPC01 without initializing CUDA. Useful for parser tests and plans.
flash_model_read:
 FN_ENTER 64
 mov r12d, edi
 mov edi, 1
 mov esi, FN_SIZE
 call calloc@PLT
 mov rbx, rax
 test rax, rax
 jz .Ldecode_null
 FN_READ [rsp],16
 mov rax, [rip+fn_magic]
 cmp [rsp], rax
 jne .Ldecode_bad
 mov eax, [rsp+8]
 cmp eax, 1
 ja .Ldecode_bad
 mov [rbx+FM_FULL], rax
 mov eax, [rsp+12]
 cmp eax, 1
 jb .Ldecode_bad
 cmp eax, 6
 ja .Ldecode_bad
 mov [rbx+FM_RANKS], rax
 mov edi, eax
 mov esi, FD_SIZE
 call calloc@PLT
 mov [rbx+FM_DEVICES], rax
 test rax, rax
 jz .Ldecode_bad
 xor r13d, r13d
.Ldecode_devices:
 imul r14, r13, FD_SIZE
 add r14, [rbx+FM_DEVICES]
 FN_READ [rsp],12
 mov eax, [rsp]
 cmp eax, 5
 ja .Ldecode_bad
 mov [r14+FD_ORDINAL], rax
 xor ecx, ecx
 mov rdx, [rbx+FM_DEVICES]
1:
 cmp rcx, r13
 jae 2f
 cmp [rdx+FD_ORDINAL], rax
 je .Ldecode_bad
 add rdx, FD_SIZE
 inc rcx
 jmp 1b
2:
 mov rax, [rsp+4]
 test rax, rax
 js .Ldecode_bad
 mov [r14+FD_BYTES], rax
 FN_READ [r14+FD_HANDLE],64
 inc r13
 cmp r13, [rbx+FM_RANKS]
 jb .Ldecode_devices
 FN_READ [rsp],4
 mov edi, [rsp]
 cmp edi, 100000
 ja .Ldecode_bad
 mov [rbx+FM_NTENSORS], rdi
 mov esi, FT_SIZE
 call calloc@PLT
 mov [rbx+FM_TENSORS], rax
 test rax, rax
 jz .Ldecode_bad
 xor r13d, r13d
.Ldecode_tensors:
 cmp r13, [rbx+FM_NTENSORS]
 jae .Ldecode_done
 imul r14, r13, FT_SIZE
 add r14, [rbx+FM_TENSORS]
 mov edi, r12d
 call fn_read_string
 mov [r14+FT_NAME], rax
 test rax, rax
 jz .Ldecode_bad
 cmp byte ptr [rax], 0
 je .Ldecode_bad
 xor r15d, r15d
.Ldecode_duplicate:
 cmp r15, r13
 jae .Ldecode_path
 imul rax, r15, FT_SIZE
 add rax, [rbx+FM_TENSORS]
 mov rdi, [rax+FT_NAME]
 mov rsi, [r14+FT_NAME]
 call strcmp@PLT
 test eax, eax
 jz .Ldecode_bad
 inc r15
 jmp .Ldecode_duplicate
.Ldecode_path:
 mov edi, r12d
 call fn_read_string
 mov [r14+FT_PATH], rax
 test rax, rax
 jz .Ldecode_bad
 cmp byte ptr [rax], 0
 je .Ldecode_bad
 FN_READ [r14+FT_TYPE],8
 mov eax, [r14+FT_NDIM]
 cmp eax, 1
 jb .Ldecode_bad
 cmp eax, 4
 ja .Ldecode_bad
 lea rsi, [r14+FT_DIMS]
 lea edx, [rax*8]
 mov edi, r12d
 call fn_read
 test rax, rax
 jnz .Ldecode_bad
 FN_READ [r14+FT_OFFSET],8
 mov rdi, r14
 call flash_tensor_shape
 test rax, rax
 jnz .Ldecode_bad
 FN_READ [rsp],4
 mov eax, [rsp]
 cmp qword ptr [r14+FT_HOST], 0
 je .Ldecode_gpu
 test eax, eax
 jnz .Ldecode_bad
 inc r13
 jmp .Ldecode_tensors
.Ldecode_gpu:
 cmp rax, [rbx+FM_RANKS]
 jne .Ldecode_bad
 mov edi, eax
 mov esi, FS_SIZE
 call calloc@PLT
 mov [r14+FT_SLICES], rax
 test rax, rax
 jz .Ldecode_bad
 mov rsi, rax
 mov rdx, [rbx+FM_RANKS]
 imul rdx, FS_SIZE
 mov edi, r12d
 call fn_read
 test rax, rax
 jnz .Ldecode_bad
 xor r15d, r15d
 mov qword ptr [rsp+16], 0
.Ldecode_slice:
 imul rcx, r15, FS_SIZE
 add rcx, [r14+FT_SLICES]
 mov rax, [rcx+FS_FIRST]
 cmp dword ptr [r14+FT_NDIM], 1
 je .Ldecode_vector
 cmp rax, [rsp+16]
 jne .Ldecode_bad
 jmp .Ldecode_range
.Ldecode_vector:
 test rax, rax
 jnz .Ldecode_bad
 cmp qword ptr [rcx+FS_ROWS], 1
 jne .Ldecode_bad
.Ldecode_range:
 add rax, [rcx+FS_ROWS]
 jc .Ldecode_bad
 cmp rax, [r14+FT_ROWS]
 ja .Ldecode_bad
 mov [rsp+16], rax
 mov rax, [rcx+FS_ROWS]
 mul qword ptr [r14+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Ldecode_bad
 mul qword ptr [r14+FT_OUTER]
 test rdx, rdx
 jnz .Ldecode_bad
 test qword ptr [rcx+FS_OFFSET], 255
 jnz .Ldecode_bad
 add rax, [rcx+FS_OFFSET]
 jc .Ldecode_bad
 imul rdx, r15, FD_SIZE
 add rdx, [rbx+FM_DEVICES]
 cmp rax, [rdx+FD_BYTES]
 ja .Ldecode_bad
 inc r15
 cmp r15, [rbx+FM_RANKS]
 jb .Ldecode_slice
 mov rax, [rsp+16]
 cmp rax, [r14+FT_ROWS]
 jne .Ldecode_bad
 inc r13
 jmp .Ldecode_tensors
.Ldecode_done:
 mov rax, rbx
 jmp .Ldecode_out
.Ldecode_bad:
 mov rdi, rbx
 call flash_model_close
.Ldecode_null:
 xor eax, eax
.Ldecode_out:
 FN_LEAVE 64
# Import in a separate context per rank. The CUDA handle is a stack value.
flash_model_open:
 FN_ENTER 16
 mov r12, rdi
 call fn_connect
 test rax, rax
 js .Lopen_null
 mov r13d, eax
 mov edi, eax
 lea rsi, [rip+fn_manifest]
 mov edx, 9
 call fn_write
 test rax, rax
 jnz .Lopen_fd_fail
 mov edi, r13d
 call flash_model_read
 mov rbx, rax
 mov edi, r13d
 call close@PLT
 test rbx, rbx
 jz .Lopen_null
 mov rdi, r12
 call strdup@PLT
 mov [rbx+FM_SOCKET], rax
 test rax, rax
 jz .Lopen_model_fail
 call cuda_load
 test eax, eax
 jnz .Lopen_model_fail
 xor edi, edi
 call [rip+cu+F_CU_INIT]
 test eax, eax
 jnz .Lopen_model_fail
 mov qword ptr [rbx+FN_MODE], 1
 xor r13d, r13d
.Lopen_rank:
 imul r14, r13, FD_SIZE
 add r14, [rbx+FM_DEVICES]
 lea rdi, [rsp]
 mov esi, [r14+FD_ORDINAL]
 call [rip+cu+F_CU_DEVICE]
 test eax, eax
 jnz .Lopen_model_fail
 lea rdi, [r14+FD_CONTEXT]
 mov esi, 8
 mov edx, [rsp]
 call [rip+cu+F_CU_CTX_CREATE]
 test eax, eax
 jnz .Lopen_model_fail
 lea rdi, [rsp+8]
 mov esi, 16
 mov edx, [rsp]
 call [rip+cu+F_CU_ATTRIBUTE]
 test eax, eax
 jnz .Lopen_model_fail
 mov eax, [rsp+8]
 mov [r14+FD_SMS], rax
 sub rsp, 64
 mov rdi, rsp
 lea rsi, [r14+FD_HANDLE]
 mov ecx, 8
 rep movsq
 lea rdi, [r14+FD_POINTER]
 mov esi, 1
 call [rip+cu+F_CU_IPC_OPEN]
 add rsp, 64
 test eax, eax
 jnz .Lopen_model_fail
 inc r13
 cmp r13, [rbx+FM_RANKS]
 jb .Lopen_rank
 mov rax, rbx
 jmp .Lopen_out
.Lopen_fd_fail:
 mov edi, r13d
 call close@PLT
 jmp .Lopen_null
.Lopen_model_fail:
 mov rdi, rbx
 call flash_model_close
.Lopen_null:
 xor eax, eax
.Lopen_out:
 FN_LEAVE 16
# Cleanup tolerates partially decoded or partially imported records.
flash_model_close:
 FN_ENTER 16
 mov rbx, rdi
 mov dword ptr [rsp], 0
 test rbx, rbx
 jz .Lclose_done
 cmp qword ptr [rbx+FM_DEVICES], 0
 je .Lclose_tensors
 xor r12d, r12d
.Lclose_device:
 cmp r12, [rbx+FM_RANKS]
 jae .Lclose_tensors
 imul r13, r12, FD_SIZE
 add r13, [rbx+FM_DEVICES]
 cmp qword ptr [r13+FD_CONTEXT], 0
 je .Lclose_next_device
 mov rdi, [r13+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jz 1f
 mov [rsp], eax
1:
 mov rdi, [r13+FD_POINTER]
 test rdi, rdi
 jz 3f
 cmp qword ptr [rbx+FN_MODE], 2
 je 2f
 call [rip+cu+F_CU_IPC_CLOSE]
 jmp 4f
2:
 call [rip+cu+F_CU_FREE]
4:
 test eax, eax
 jz 3f
 mov [rsp], eax
3:
 mov rdi, [rbx+FN_FENCES+r12*8]
 test rdi, rdi
 jz 5f
 call [rip+cu+F_CU_FREE]
 test eax, eax
 jz 5f
 mov [rsp], eax
5:
 mov rdi, [r13+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_FREE]
 test eax, eax
 jz .Lclose_next_device
 mov [rsp], eax
.Lclose_next_device:
 inc r12
 jmp .Lclose_device
.Lclose_tensors:
 cmp qword ptr [rbx+FM_TENSORS], 0
 je .Lclose_arrays
 xor r12d, r12d
.Lclose_tensor:
 cmp r12, [rbx+FM_NTENSORS]
 jae .Lclose_arrays
 imul r13, r12, FT_SIZE
 add r13, [rbx+FM_TENSORS]
 mov rdi, [r13+FT_NAME]
 call free@PLT
 mov rdi, [r13+FT_PATH]
 call free@PLT
 mov rdi, [r13+FT_SLICES]
 call free@PLT
 cmp qword ptr [rbx+FN_MODE], 2
 jne 1f
 mov rdi, [r13+FT_HOST]
 cmp rdi, 1
 jbe 1f
 mov rax,[rbx+FN_PLE_MAP]
 test rax,rax
 jz .Lclose_anon_host
 cmp rdi,rax
 jb .Lclose_anon_host
 add rax,[rbx+FN_PLE_MAP_BYTES]
 cmp rdi,rax
 jb 1f
.Lclose_anon_host:
 call free@PLT
1:
 inc r12
 jmp .Lclose_tensor
.Lclose_arrays:
 mov rdi,[rbx+FN_PLE_MAP]
 test rdi,rdi
 jz .Lclose_map_done
 mov rsi,[rbx+FN_PLE_MAP_BYTES]
 call file_unmap
 test rax,rax
 jz .Lclose_map_done
 mov [rsp],eax
.Lclose_map_done:
 mov rdi, [rbx+FM_TENSORS]
 call free@PLT
 mov rdi, [rbx+FM_DEVICES]
 call free@PLT
 mov rdi, [rbx+FM_SOCKET]
 call free@PLT
 mov rdi, rbx
 call free@PLT
.Lclose_done:
 mov eax, [rsp]
 FN_LEAVE 16
flash_tensor:
 FN_ENTER 0
 mov rbx, rdi
 mov r12, rsi
 xor r13d, r13d
 test rbx, rbx
 jz 2f
1:
 cmp r13, [rbx+FM_NTENSORS]
 jae 2f
 imul r14, r13, FT_SIZE
 add r14, [rbx+FM_TENSORS]
 mov rdi, [r14+FT_NAME]
 mov rsi, r12
 call strcmp@PLT
 test eax, eax
 jz 3f
 inc r13
 jmp 1b
2:
 xor eax, eax
 jmp 4f
3:
 mov rax, r14
4:
 FN_LEAVE 0
flash_host_row:
 FN_ENTER 64
 mov rbx, rdi
 mov r12, rsi
 mov r13, rdx
 mov r14, rcx
 test rbx, rbx
 jz .Lhost_bad
 test r12, r12
 jz .Lhost_bad
 cmp qword ptr [r12+FT_HOST], 0
 je .Lhost_bad
 mov rax, [r12+FT_ROWS]
 mul qword ptr [r12+FT_OUTER]
 test rdx, rdx
 jnz .Lhost_bad
 cmp r13, rax
 jae .Lhost_bad
 cmp qword ptr [rbx+FN_MODE], 2
 je .Lhost_local
 # A local readonly PLE mapping has its own lifetime independently of GPU
 # arena or imported-IPC ownership. It does not change the model's mode.
 cmp qword ptr [rbx+FN_PLE_MAP],0
 jne .Lhost_local
 mov rdi, [r12+FT_NAME]
 call strlen@PLT
 lea r15, [rax+64]
 mov rdi, r15
 call malloc@PLT
 test rax, rax
 jz .Lhost_bad
 mov [rsp], rax
 mov rdi, rax
 mov rsi, r15
 lea rdx, [rip+fn_host_fmt]
 mov rcx, [r12+FT_NAME]
 mov r8, r13
 xor eax, eax
 call snprintf@PLT
 test eax, eax
 js .Lhost_free_bad
 mov [rsp+8], rax
 mov rdi, [rbx+FM_SOCKET]
 call fn_connect
 test rax, rax
 js .Lhost_free_bad
 mov r15d, eax
 mov edi, eax
 mov rsi, [rsp]
 mov rdx, [rsp+8]
 call fn_write
 test rax, rax
 jnz .Lhost_close_bad
 mov edi, r15d
 mov rsi, r14
 mov rdx, [r12+FT_ROW_BYTES]
 call fn_read
 mov [rsp+16], rax
 # Require EOF after the packed row; reject truncated or oversized replies.
 test rax, rax
 jnz 1f
 mov edi, r15d
 lea rsi, [rsp+24]
 mov edx, 1
 xor eax, eax
 syscall
 test rax, rax
 jz 1f
 mov qword ptr [rsp+16], -5
1:
 mov edi, r15d
 call close@PLT
 mov rdi, [rsp]
 call free@PLT
 mov rax, [rsp+16]
 jmp .Lhost_out
.Lhost_local:
 mov rax, r13
 mul qword ptr [r12+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Lhost_bad
 mov rsi, [r12+FT_HOST]
 cmp rsi, 1
 jbe .Lhost_bad
 add rsi, rax
 mov rdi, r14
 mov rdx, [r12+FT_ROW_BYTES]
 call memcpy@PLT
 mov rdi,rbx
 mov rsi,r12
 mov rdx,r13
 call flash_ple_row_release
 jmp .Lhost_out
.Lhost_close_bad:
 mov edi, r15d
 call close@PLT
.Lhost_free_bad:
 mov rdi, [rsp]
 call free@PLT
.Lhost_bad:
 mov rax, -22
.Lhost_out:
 FN_LEAVE 64
.section .note.GNU-stack,"",@progbits
