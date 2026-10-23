.intel_syntax noprefix
.include "src/flash_layout.inc"
.include "src/flash_cuda_api.inc"
.equ E_MODEL,0
.equ E_RANKS,8
.equ E_NR,16
.equ E_INPUT_BYTES,24
.equ E_OUTPUT_BYTES,32
.equ E_HOST,40
.equ E_HOST_BYTES,48
.equ E_GDN,56
.equ E_GDN_FAILED,64
.equ E_SIZE,72
.equ R_DEVICE,0
.equ R_MODULE,8
.equ R_INPUT,16
.equ R_OUTPUT,24
.equ R_EXPERTS,32
.equ R_MV,40
.equ R_VALUES,48
.equ R_GDN,56
.equ R_BYTES,64
.equ R_SIZE,72
.equ G_CONV,0
.equ G_STATE,8
.equ G_PARAMS,16
.equ G_FIRST,24
.equ G_HEADS,32
.equ G_READY,40
.equ G_SIZE,48
.macro enter bytes
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, \bytes
.endm
.macro leave bytes
 add rsp, \bytes
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.endm
.section .rodata
.Lmv_name: .asciz "quant_expert_rows"
.Lvalues_name: .asciz "quant_values"
.Lgdn_name: .asciz "gdn_step"
.Ljit_options: .long 5,6
.data
.Ljit_values: .quad flash_engine_jit_log,4096
.bss
.globl flash_engine_last_error, flash_engine_jit_log
flash_engine_last_error: .zero 4
flash_engine_jit_log: .zero 4096
.text
.globl flash_engine_open, flash_engine_close, flash_mv, flash_mv_batch
.globl flash_row, flash_read_f32, flash_gdn, flash_engine_persist
# Model and CUDA contexts stay owned by the caller.
flash_engine_open:
 enter 40
 mov r12, rdi
 xor ebx, ebx
 mov qword ptr [rsp], 0
 mov dword ptr [rip+flash_engine_last_error], -1
 test rdi, rdi
 jz .Lopen_fail
 cmp qword ptr [r12+FM_RANKS], 0
 je .Lopen_fail
 cmp qword ptr [r12+FM_RANKS], 48
 ja .Lopen_fail
 call cuda_load
 test eax, eax
 jnz .Lopen_fail
 cmp qword ptr [rip+cu+F_CU_CTX_SET], 0
 je .Lopen_fail
 mov edi, 1
 mov esi, E_SIZE
 call calloc@PLT
 test rax, rax
 jz .Lopen_fail
 mov rbx, rax
 mov [rbx+E_MODEL], r12
 mov rax, [r12+FM_RANKS]
 mov [rbx+E_NR], rax
 mov rdi, rax
 mov esi, R_SIZE
 call calloc@PLT
 test rax, rax
 jz .Lopen_fail
 mov [rbx+E_RANKS], rax
 # Reserve 16 batched vectors and enough input for GDN and a host packed row.
 mov r13, 16480*4
 mov r14, 6144*4
 mov r15, [r12+FM_TENSORS]
 mov rbp, [r12+FM_NTENSORS]
.Lcapacity_tensor:
 test rbp, rbp
 jz .Lcapacity_done
 mov rax, [r15+FT_DIMS]
 test rax, rax
 jz .Lopen_fail
 mov r11d, -1
 cmp rax, r11
 ja .Lopen_fail
 shl rax, 6
 cmp r13, rax
 cmovb r13, rax
 cmp r14, rax
 cmovb r14, rax
 mov rax, [r15+FT_ROW_BYTES]
 cmp r13, rax
 cmovb r13, rax
 mov rdx, [r15+FT_SLICES]
 test rdx, rdx
 jz .Lcapacity_next
 mov rcx, [r12+FM_RANKS]
.Lcapacity_slice:
 mov rax, [rdx+FS_ROWS]
 cmp rax, 0x3ffffff
 ja .Lopen_fail
 shl rax, 6
 cmp r14, rax
 cmovb r14, rax
 add rdx, FS_SIZE
 dec rcx
 jnz .Lcapacity_slice
.Lcapacity_next:
 add r15, FT_SIZE
 dec rbp
 jmp .Lcapacity_tensor
.Lcapacity_done:
 # The assignment limits temporary device allocations to 128 MiB per rank.
 lea rax, [r13+r14+64]
 cmp rax, 120*1024*1024
 ja .Lopen_fail
 mov [rbx+E_INPUT_BYTES], r13
 mov [rbx+E_OUTPUT_BYTES], r14
 mov [rbx+E_HOST_BYTES], r13
 mov rdi, r13
 call malloc@PLT
 test rax, rax
 jz .Lopen_fail
 mov [rbx+E_HOST], rax
 mov rdi, [rbx+E_NR]
 imul rdi, 48
 mov esi, G_SIZE
 call calloc@PLT
 test rax, rax
 jz .Lopen_fail
 mov [rbx+E_GDN], rax
 mov edi, 65536
 call malloc@PLT
 test rax, rax
 jz .Lopen_fail
 mov [rsp], rax
 mov rdi, rax
 mov esi, 52
 call flash_ptx_emit
 mov r13, [rbx+E_RANKS]
 mov r14, [r12+FM_DEVICES]
 mov r15, [rbx+E_NR]
.Lopen_rank:
 mov [r13+R_DEVICE], r14
 mov rdi, [r14+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lopen_fail
 lea rdi, [r13+R_MODULE]
 mov rsi, [rsp]
 mov edx, 2
 lea rcx, [rip+.Ljit_options]
 lea r8, [rip+.Ljit_values]
 call [rip+cu+F_CU_MODULE_LOAD_EX]
 test eax, eax
 jnz .Lopen_cuda_fail
 lea rdi, [r13+R_MV]
 mov rsi, [r13+R_MODULE]
 lea rdx, [rip+.Lmv_name]
 call [rip+cu+F_CU_FUNCTION]
 test eax, eax
 jnz .Lopen_fail
 lea rdi, [r13+R_VALUES]
 mov rsi, [r13+R_MODULE]
 lea rdx, [rip+.Lvalues_name]
 call [rip+cu+F_CU_FUNCTION]
 test eax, eax
 jnz .Lopen_fail
 lea rdi, [r13+R_GDN]
 mov rsi, [r13+R_MODULE]
 lea rdx, [rip+.Lgdn_name]
 call [rip+cu+F_CU_FUNCTION]
 test eax, eax
 jnz .Lopen_fail
 lea rdi, [r13+R_INPUT]
 mov rsi, [rbx+E_INPUT_BYTES]
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lopen_fail
 lea rdi, [r13+R_OUTPUT]
 mov rsi, [rbx+E_OUTPUT_BYTES]
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lopen_fail
 lea rdi, [r13+R_EXPERTS]
 mov esi, 16*4
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lopen_fail
 mov rax, [rbx+E_INPUT_BYTES]
 add rax, [rbx+E_OUTPUT_BYTES]
 add rax, 64
 mov [r13+R_BYTES], rax
 add r13, R_SIZE
 add r14, FD_SIZE
 dec r15
 jnz .Lopen_rank
 mov rdi, [rsp]
 call free@PLT
 mov rax, rbx
 mov dword ptr [rip+flash_engine_last_error], 0
 jmp .Lopen_return
.Lopen_cuda_fail:
 mov [rip+flash_engine_last_error], eax
.Lopen_fail:
 mov rdi, [rsp]
 call free@PLT
 test rbx, rbx
 jz 1f
 mov rdi, rbx
 call flash_engine_close
1: xor eax, eax
.Lopen_return:
 leave 40

flash_engine_close:
 enter 24
 mov rbx, rdi
 test rdi, rdi
 jz .Lclose_ok
 cmp qword ptr [rbx+E_RANKS], 0
 je .Lclose_host
 mov r12, [rbx+E_RANKS]
 xor r13d, r13d
.Lclose_rank:
 cmp r13, [rbx+E_NR]
 jae .Lclose_host
 mov rax, [r12+R_DEVICE]
 test rax, rax
 jz .Lclose_next
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lclose_next
 call [rip+cu+F_CU_SYNC]
 mov r14, [rbx+E_GDN]
 test r14, r14
 jz .Lclose_buffers
 imul rax, r13, G_SIZE
 add r14, rax
 mov r15d, 48
.Lclose_gdn:
 mov rbp, 0
.Lclose_gdn_ptr:
 mov rdi, [r14+rbp]
 test rdi, rdi
 jz 1f
 call [rip+cu+F_CU_FREE]
1: add rbp, 8
 cmp rbp, 24
 jb .Lclose_gdn_ptr
 mov rax, [rbx+E_NR]
 imul rax, G_SIZE
 add r14, rax
 dec r15
 jnz .Lclose_gdn
.Lclose_buffers:
 mov rbp, R_INPUT
.Lclose_buffer:
 mov rdi, [r12+rbp]
 test rdi, rdi
 jz 1f
 call [rip+cu+F_CU_FREE]
1: add rbp, 8
 cmp rbp, R_EXPERTS
 jbe .Lclose_buffer
 mov rdi, [r12+R_MODULE]
 test rdi, rdi
 jz .Lclose_next
 call [rip+cu+F_CU_MODULE_FREE]
.Lclose_next:
 add r12, R_SIZE
 inc r13
 jmp .Lclose_rank
.Lclose_host:
 mov rdi, [rbx+E_HOST]
 call free@PLT
 mov rdi, [rbx+E_GDN]
 call free@PLT
 mov rdi, [rbx+E_RANKS]
 call free@PLT
 mov rdi, rbx
 call free@PLT
.Lclose_ok:
 xor eax, eax
 leave 24

# Launch on the current context, 128 threads, default stream.
# Arguments: function, block count, parameter pointer array.
flash_launch:
 sub rsp, 40
 mov qword ptr [rsp], 1
 mov qword ptr [rsp+8], 0
 mov qword ptr [rsp+16], 0
 mov [rsp+24], rdx
 mov qword ptr [rsp+32], 0
 mov edx, 1
 mov ecx, 1
 mov r8d, 128
 mov r9d, 1
 call [rip+cu+F_CU_LAUNCH]
 add rsp, 40
 ret

# Validate the scalar types implemented by the emitter.
flash_type_supported:
 mov eax, [rsi+FT_TYPE]
 cmp eax, 0
 je 1f
 cmp eax, 1
 je 1f
 cmp eax, 8
 je 1f
 cmp eax, 12
 je 1f
 cmp eax, 13
 je 1f
 cmp eax, 14
 je 1f
 cmp eax, 16
 je 1f
 cmp eax, 19
 je 1f
 cmp eax, 20
 je 1f
 cmp eax, 30
 je 1f
 mov eax, -1
 ret
1: xor eax, eax
 ret

flash_mv:
 # Convert one expert to the batch ABI, including the seventh stack argument.
 sub rsp, 24
 mov r11d, -1
 cmp rdx, r11
 ja .Lmv_invalid
 mov [rsp+16], edx
 mov qword ptr [rsp], 0
 mov r9, r8
 mov r8, rcx
 mov ecx, 1
 lea rdx, [rsp+16]
 call flash_mv_batch
 add rsp, 24
 ret
.Lmv_invalid:
 mov eax, -1
 add rsp, 24
 ret

flash_mv_batch:
 enter 280
 mov rbx, rdi
 mov r12, rsi
 mov [rsp+176], rdx
 mov [rsp+184], rcx
 mov [rsp+192], r8
 mov [rsp+200], r9
 mov rax, [rsp+336]
 mov [rsp+208], rax
 test rdi, rdi
 jz .Lbatch_bad
 test rsi, rsi
 jz .Lbatch_bad
 test rdx, rdx
 jz .Lbatch_bad
 test r8, r8
 jz .Lbatch_bad
 test r9, r9
 jz .Lbatch_bad
 test rcx, rcx
 jz .Lbatch_bad
 cmp rcx, 16
 ja .Lbatch_bad
 cmp qword ptr [r12+FT_HOST], 0
 jne .Lbatch_bad
 cmp qword ptr [r12+FT_SLICES], 0
 je .Lbatch_bad
 call flash_type_supported
 test eax, eax
 jnz .Lbatch_bad
 mov rax, [r12+FT_DIMS]
 test rax, rax
 jz .Lbatch_bad
 mov r11d, -1
 cmp rax, r11
 ja .Lbatch_bad
 mov [rsp+24], eax
 mov eax, [r12+FT_TYPE]
 mov [rsp+36], eax
 mov rax, [r12+FT_ROW_BYTES]
 mov r11d, -1
 cmp rax, r11
 ja .Lbatch_bad
 mov [rsp+32], eax
 mov rax, [rsp+208]
 mov r11d, -1
 cmp rax, r11
 ja .Lbatch_bad
 test rax, rax
 jz .Lbatch_single_input
 cmp rax, [r12+FT_DIMS]
 jb .Lbatch_bad
 mov rdx, [rsp+184]
 dec rdx
 mul rdx
 test rdx, rdx
 jnz .Lbatch_bad
.Lbatch_single_input:
 add rax, [r12+FT_DIMS]
 jc .Lbatch_bad
 cmp rax, 0x3fffffff
 ja .Lbatch_bad
 shl rax, 2
 cmp rax, [rbx+E_INPUT_BYTES]
 ja .Lbatch_bad
 mov [rsp+216], rax
 mov rax, [rsp+208]
 mov [rsp+56], eax
 mov rax, [rsp+184]
 mov [rsp+52], eax
 xor ecx, ecx
 mov rdx, [rsp+176]
.Lbatch_ids:
 mov eax, [rdx+rcx*4]
 cmp rax, [r12+FT_OUTER]
 jae .Lbatch_bad
 inc rcx
 cmp rcx, [rsp+184]
 jb .Lbatch_ids
 mov r13, [rbx+E_RANKS]
 mov r14, [r12+FT_SLICES]
 xor r15d, r15d
 # Parameters occupy 8-byte slots; u32 values use the first four bytes.
 lea rdi, [rsp+80]
 lea rax, [rsp]
 mov ecx, 10
.Lbatch_params:
 mov [rdi], rax
 add rdi, 8
 add rax, 8
 loop .Lbatch_params
 # Remap packed u32 parameters and trailing slots.
 lea rax, [rsp+24]
 mov [rsp+104], rax
 lea rax, [rsp+28]
 mov [rsp+112], rax
 lea rax, [rsp+32]
 mov [rsp+120], rax
 lea rax, [rsp+36]
 mov [rsp+128], rax
 lea rax, [rsp+40]
 mov [rsp+136], rax
 lea rax, [rsp+52]
 mov [rsp+144], rax
 lea rax, [rsp+56]
 mov [rsp+152], rax
.Lbatch_launch_rank:
 cmp r15, [rbx+E_NR]
 jae .Lbatch_download_start
 cmp qword ptr [r14+FS_ROWS], 0
 je .Lbatch_launch_next
 cmp dword ptr [r12+FT_NDIM], 1
 jne 1f
 test r15, r15
 jnz .Lbatch_launch_next
1:
 mov rax, [r14+FS_ROWS]
 cmp rax, 0xfffffff
 ja .Lbatch_bad
 mov [rsp+28], eax
 imul rax, [rsp+184]
 mov [rsp+224], rax
 shl rax, 2
 cmp rax, [rbx+E_OUTPUT_BYTES]
 ja .Lbatch_bad
 mov rax, [r13+R_DEVICE]
 mov rbp, rax
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lbatch_return
 mov rdi, [r13+R_INPUT]
 mov rsi, [rsp+192]
 mov rdx, [rsp+216]
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lbatch_return
 mov rdi, [r13+R_EXPERTS]
 mov rsi, [rsp+176]
 mov rdx, [rsp+184]
 shl rdx, 2
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lbatch_return
 mov rax, [rbp+FD_POINTER]
 add rax, [r14+FS_OFFSET]
 mov [rsp], rax
 mov rax, [r13+R_INPUT]
 mov [rsp+8], rax
 mov rax, [r13+R_OUTPUT]
 mov [rsp+16], rax
 mov rax, [r13+R_EXPERTS]
 mov [rsp+40], rax
 mov rdi, [r13+R_MV]
 mov esi, [rsp+224]
 lea rdx, [rsp+80]
 call flash_launch
 test eax, eax
 jnz .Lbatch_return
.Lbatch_launch_next:
 add r13, R_SIZE
 add r14, FS_SIZE
 inc r15
 jmp .Lbatch_launch_rank
.Lbatch_download_start:
 mov r13, [rbx+E_RANKS]
 mov r14, [r12+FT_SLICES]
 xor r15d, r15d
.Lbatch_download_rank:
 cmp r15, [rbx+E_NR]
 jae .Lbatch_ok
 cmp qword ptr [r14+FS_ROWS], 0
 je .Lbatch_download_next
 cmp dword ptr [r12+FT_NDIM], 1
 jne 1f
 test r15, r15
 jnz .Lbatch_download_next
1:
 mov rax, [r13+R_DEVICE]
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lbatch_return
 xor ebp, ebp
.Lbatch_download_expert:
 mov rax, rbp
 imul rax, [r12+FT_ROWS]
 add rax, [r14+FS_FIRST]
 lea rdi, [rax*4]
 add rdi, [rsp+200]
 mov rsi, rbp
 imul rsi, [r14+FS_ROWS]
 shl rsi, 2
 add rsi, [r13+R_OUTPUT]
 mov rdx, [r14+FS_ROWS]
 shl rdx, 2
 call [rip+cu+F_CU_DTOH]
 test eax, eax
 jnz .Lbatch_return
 inc rbp
 cmp rbp, [rsp+184]
 jb .Lbatch_download_expert
.Lbatch_download_next:
 add r13, R_SIZE
 add r14, FS_SIZE
 inc r15
 jmp .Lbatch_download_rank
.Lbatch_ok:
 xor eax, eax
 jmp .Lbatch_return
.Lbatch_bad:
 mov eax, -1
.Lbatch_return:
 leave 280

flash_row:
 enter 136
 mov rbx, rdi
 mov r12, rsi
 mov r13, rdx
 mov r14, rcx
 mov r15, r8
 test rdi, rdi
 jz .Lrow_bad
 test rsi, rsi
 jz .Lrow_bad
 test r8, r8
 jz .Lrow_bad
 cmp rdx, [rsi+FT_OUTER]
 jae .Lrow_bad
 cmp rcx, [rsi+FT_ROWS]
 jae .Lrow_bad
 call flash_type_supported
 test eax, eax
 jnz .Lrow_bad
 mov rax, [r12+FT_DIMS]
 test rax, rax
 jz .Lrow_bad
 cmp rax, 0x3fffffff
 ja .Lrow_bad
 mov [rsp+16], eax
 shl rax, 2
 cmp rax, [rbx+E_OUTPUT_BYTES]
 ja .Lrow_bad
 mov eax, [r12+FT_TYPE]
 mov [rsp+20], eax
 mov rbp, [rbx+E_RANKS]
 cmp qword ptr [r12+FT_HOST], 0
 je .Lrow_resident
 test r13, r13
 jnz .Lrow_bad
 mov rax, [r12+FT_ROW_BYTES]
 cmp rax, [rbx+E_HOST_BYTES]
 ja .Lrow_bad
 mov rdi, [rbx+E_MODEL]
 mov rsi, r12
 mov rdx, r14
 mov rcx, [rbx+E_HOST]
 call flash_host_row
 test eax, eax
 jnz .Lrow_return
 mov rax, [rbp+R_DEVICE]
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lrow_return
 mov rdi, [rbp+R_INPUT]
 mov rsi, [rbx+E_HOST]
 mov rdx, [r12+FT_ROW_BYTES]
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lrow_return
 mov rax, [rbp+R_INPUT]
 mov [rsp], rax
 jmp .Lrow_launch
.Lrow_resident:
 mov rdx, [r12+FT_SLICES]
 test rdx, rdx
 jz .Lrow_bad
 xor ecx, ecx
.Lrow_find:
 cmp rcx, [rbx+E_NR]
 jae .Lrow_bad
 mov rax, r14
 sub rax, [rdx+FS_FIRST]
 jc .Lrow_find_next
 cmp rax, [rdx+FS_ROWS]
 jb .Lrow_found
.Lrow_find_next:
 add rdx, FS_SIZE
 add rbp, R_SIZE
 inc rcx
 jmp .Lrow_find
.Lrow_found:
 mov rax, r13
 imul rax, [rdx+FS_ROWS]
 add rax, r14
 sub rax, [rdx+FS_FIRST]
 imul rax, [r12+FT_ROW_BYTES]
 add rax, [rdx+FS_OFFSET]
 mov rdx, [rbp+R_DEVICE]
 add rax, [rdx+FD_POINTER]
 mov [rsp], rax
 mov rdi, [rdx+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lrow_return
.Lrow_launch:
 mov rax, [rbp+R_OUTPUT]
 mov [rsp+8], rax
 lea rax, [rsp]
 mov [rsp+32], rax
 lea rax, [rsp+8]
 mov [rsp+40], rax
 lea rax, [rsp+16]
 mov [rsp+48], rax
 lea rax, [rsp+20]
 mov [rsp+56], rax
 mov rdi, [rbp+R_VALUES]
 mov rsi, [r12+FT_DIMS]
 add rsi, 127
 shr rsi, 7
 lea rdx, [rsp+32]
 call flash_launch
 test eax, eax
 jnz .Lrow_return
 mov rdi, r15
 mov rsi, [rbp+R_OUTPUT]
 mov rdx, [r12+FT_DIMS]
 shl rdx, 2
 call [rip+cu+F_CU_DTOH]
 jmp .Lrow_return
.Lrow_bad:
 mov eax, -1
.Lrow_return:
 leave 136

flash_read_f32:
 enter 24
 mov rbx, rdi
 mov r12, rsi
 mov r15, rdx
 test rdi, rdi
 jz .Lread_bad
 test rsi, rsi
 jz .Lread_bad
 test rdx, rdx
 jz .Lread_bad
 cmp dword ptr [r12+FT_TYPE], 0
 jne .Lread_bad
 cmp qword ptr [r12+FT_OUTER], 1
 jne .Lread_bad
 cmp qword ptr [r12+FT_HOST], 0
 jne .Lread_bad
 mov r13, [rbx+E_RANKS]
 mov r14, [r12+FT_SLICES]
 test r14, r14
 jz .Lread_bad
 xor ebp, ebp
.Lread_rank:
 cmp rbp, [rbx+E_NR]
 jae .Lread_ok
 cmp qword ptr [r14+FS_ROWS], 0
 je .Lread_next
 cmp dword ptr [r12+FT_NDIM], 1
 jne 1f
 test rbp, rbp
 jnz .Lread_next
1:
 mov rax, [r13+R_DEVICE]
 mov [rsp], rax
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lread_return
 mov rdi, [r14+FS_FIRST]
 imul rdi, [r12+FT_DIMS]
 shl rdi, 2
 add rdi, r15
 mov rax, [rsp]
 mov rsi, [rax+FD_POINTER]
 add rsi, [r14+FS_OFFSET]
 mov rdx, [r14+FS_ROWS]
 imul rdx, [r12+FT_ROW_BYTES]
 call [rip+cu+F_CU_DTOH]
 test eax, eax
 jnz .Lread_return
.Lread_next:
 add r13, R_SIZE
 add r14, FS_SIZE
 inc rbp
 jmp .Lread_rank
.Lread_ok:
 xor eax, eax
 jmp .Lread_return
.Lread_bad:
 mov eax, -1
.Lread_return:
 leave 24

# Normal launches remain valid after prefill. A persistent path is optional.
# Return ENOTSUP until a dispatcher has execution evidence.
flash_engine_persist:
 mov eax, -95
 ret

flash_gdn:
 enter 200
 mov rbx, rdi
 mov r12, rsi
 mov [rsp+128], rdx
 mov [rsp+136], rcx
 mov [rsp+144], r8
 mov [rsp+152], r9
 test rdi, rdi
 jz .Lgdn_bad
 cmp qword ptr [rbx+E_GDN_FAILED], 0
 jne .Lgdn_bad
 cmp rsi, 48
 jae .Lgdn_bad
 mov eax, esi
 and eax, 3
 cmp eax, 3
 je .Lgdn_bad
 test rdx, rdx
 jz .Lgdn_bad
 test rcx, rcx
 jz .Lgdn_bad
 test r8, r8
 jz .Lgdn_bad
 test r9, r9
 jz .Lgdn_bad
 mov rax, [rbx+E_MODEL]
 cmp qword ptr [rax+FM_FULL], 0
 je .Lgdn_bad
 mov r13, [rbx+E_RANKS]
 imul r12, [rbx+E_NR]
 imul r12, G_SIZE
 add r12, [rbx+E_GDN]
 xor r15d, r15d
.Lgdn_rank:
 cmp r15, [rbx+E_NR]
 jae .Lgdn_download_start
 mov rbp, r12
 imul rax, r15, G_SIZE
 add rbp, rax
 mov rax, [r13+R_DEVICE]
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lgdn_failed
 cmp qword ptr [rbp+G_READY], 0
 jne .Lgdn_upload
 # Partition 48 value heads across the model ranks.
 imul rax, r15, 48
 xor edx, edx
 div qword ptr [rbx+E_NR]
 mov [rbp+G_FIRST], rax
 lea rax, [r15+1]
 imul rax, 48
 xor edx, edx
 div qword ptr [rbx+E_NR]
 sub rax, [rbp+G_FIRST]
 mov [rbp+G_HEADS], rax
 imul rax, 3*3*128*4+128*128*4
 add rax, (128+40960)*4
 add rax, [r13+R_BYTES]
 cmp rax, 128*1024*1024
 ja .Lgdn_limit
 mov [r13+R_BYTES], rax
 lea rdi, [rbp+G_CONV]
 mov rsi, [rbp+G_HEADS]
 imul rsi, 3*3*128*4
 mov [rsp+168], rsi
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lgdn_failed
 mov rdi, [rbp+G_CONV]
 xor esi, esi
 mov rdx, [rsp+168]
 call [rip+cu+F_CU_MEMSET]
 test eax, eax
 jnz .Lgdn_failed
 lea rdi, [rbp+G_STATE]
 mov rsi, [rbp+G_HEADS]
 imul rsi, 128*128*4
 mov [rsp+168], rsi
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lgdn_failed
 mov rdi, [rbp+G_STATE]
 xor esi, esi
 mov rdx, [rsp+168]
 call [rip+cu+F_CU_MEMSET]
 test eax, eax
 jnz .Lgdn_failed
 # Publish G_READY after both state buffers and all parameters are initialized.
 lea rdi, [rbp+G_PARAMS]
 mov esi, (128+40960)*4
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lgdn_failed
 mov rdi, [rbp+G_PARAMS]
 mov rsi, [rsp+144]
 mov edx, 128*4
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lgdn_failed
 mov rdi, [rbp+G_PARAMS]
 add rdi, 128*4
 mov rsi, [rsp+136]
 mov edx, 40960*4
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lgdn_failed
 mov qword ptr [rbp+G_READY], 1
.Lgdn_upload:
 mov rdi, [r13+R_INPUT]
 mov rsi, [rsp+128]
 mov edx, 16480*4
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lgdn_failed
 mov rax, [r13+R_INPUT]
 mov [rsp], rax
 mov rax, [rbp+G_PARAMS]
 mov [rsp+8], rax
 mov rax, [rbp+G_CONV]
 mov [rsp+16], rax
 mov rax, [rbp+G_STATE]
 mov [rsp+24], rax
 mov rax, [r13+R_OUTPUT]
 mov [rsp+32], rax
 mov eax, [rbp+G_FIRST]
 mov [rsp+40], eax
 mov eax, [rbp+G_HEADS]
 mov [rsp+44], eax
 lea rdi, [rsp+64]
 lea rax, [rsp]
 mov ecx, 6
.Lgdn_params:
 mov [rdi], rax
 add rdi, 8
 add rax, 8
 loop .Lgdn_params
 lea rax, [rsp+44]
 mov [rsp+112], rax
 mov rdi, [r13+R_GDN]
 mov esi, [rbp+G_HEADS]
 lea rdx, [rsp+64]
 call flash_launch
 test eax, eax
 jnz .Lgdn_failed
 add r13, R_SIZE
 inc r15
 jmp .Lgdn_rank
.Lgdn_download_start:
 mov r13, [rbx+E_RANKS]
 xor r15d, r15d
.Lgdn_download:
 cmp r15, [rbx+E_NR]
 jae .Lgdn_ok
 mov rbp, r12
 imul rax, r15, G_SIZE
 add rbp, rax
 mov rax, [r13+R_DEVICE]
 mov rdi, [rax+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lgdn_failed
 mov rdi, [rbp+G_FIRST]
 shl rdi, 9
 add rdi, [rsp+152]
 mov rsi, [r13+R_OUTPUT]
 mov rdx, [rbp+G_HEADS]
 shl rdx, 9
 call [rip+cu+F_CU_DTOH]
 test eax, eax
 jnz .Lgdn_failed
 add r13, R_SIZE
 inc r15
 jmp .Lgdn_download
.Lgdn_ok:
 xor eax, eax
 jmp .Lgdn_return
.Lgdn_bad:
 mov eax, -1
 jmp .Lgdn_return
.Lgdn_limit:
 mov eax, -12
.Lgdn_failed:
 mov qword ptr [rbx+E_GDN_FAILED], 1
 test eax, eax
 jnz .Lgdn_return
 mov eax, -1
.Lgdn_return:
 leave 200
.section .note.GNU-stack,"",@progbits
