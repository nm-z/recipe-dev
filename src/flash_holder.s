.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
fh_gpu_ids: .asciz "GPU_IDS"
fh_default_ids: .asciz "0,1,2,3,4,5"
fh_qwen: .asciz "qwen4exp"
fh_ple: .asciz "per_layer_token_embd.weight"
fh_output: .asciz "output.weight"
fh_embed: .asciz "token_embd.weight"
fh_blk: .asciz "blk."
fh_plan_fmt: .asciz "tensors=%lu full_model_and_mtp=%lu host_bytes=%lu\n"
fh_rank_fmt: .asciz "rank=%lu weight_bytes=%lu reserve_bytes=268435456 required_bytes=%lu\n"
fh_plan_error: .asciz "resident: invalid GGUF, device list, duplicate tensor, or size overflow\n"
fh_serve_error: .asciz "resident: holder load or service failed\n"
fh_usage: .asciz "usage: resident plan GGUF... | serve SOCKET GGUF... | serve-tensor SOCKET TENSOR GGUF | attach SOCKET | verify SOCKET [all] | status SOCKET | stop SOCKET\n"
fh_plan: .asciz "plan"
fh_serve: .asciz "serve"
fh_serve_tensor: .asciz "serve-tensor"
fh_attach: .asciz "attach"
fh_verify: .asciz "verify"
fh_all: .asciz "all"
fh_status: .asciz "status"
fh_stop: .asciz "stop"
fh_status_cmd: .asciz "STATUS\n"
fh_stop_cmd: .asciz "STOP\n"
.text
.globl flash_plan, flash_describe_plan, resident_main
# Model -> parse GPU_IDS into the frozen contiguous device array.
fh_devices:
 FN_ENTER 0
 mov rbx, rdi
 mov edi, 6
 mov esi, FD_SIZE
 call calloc@PLT
 mov [rbx+FM_DEVICES], rax
 test rax, rax
 jz .Ldevices_bad
 lea rdi, [rip+fh_gpu_ids]
 call getenv@PLT
 test rax, rax
 jnz 1f
 lea rax, [rip+fh_default_ids]
1:
 mov r12, rax
 xor r13d, r13d
 xor r14d, r14d
.Ldevice_digit:
 movzx eax, byte ptr [r12]
 cmp eax, '0'
 jb .Ldevices_bad
 cmp eax, '5'
 ja .Ldevices_bad
 sub eax, '0'
 bt r14d, eax
 jc .Ldevices_bad
 bts r14d, eax
 cmp r13, 6
 jae .Ldevices_bad
 imul rdx, r13, FD_SIZE
 add rdx, [rbx+FM_DEVICES]
 mov [rdx+FD_ORDINAL], rax
 inc r13
 inc r12
 cmp byte ptr [r12], 0
 je .Ldevices_ok
 cmp byte ptr [r12], ','
 jne .Ldevices_bad
 inc r12
 jmp .Ldevice_digit
.Ldevices_ok:
 mov [rbx+FM_RANKS], r13
 xor eax, eax
 jmp .Ldevices_out
.Ldevices_bad:
 mov rax, -22
.Ldevices_out:
 FN_LEAVE 0
# argv paths, path count, optional tensor name -> planned Model or NULL.
flash_plan:
 FN_ENTER 176
 mov [rsp], rdi
 mov [rsp+8], rsi
 mov [rsp+16], rdx
 mov qword ptr [rsp+24], 0 # current GGUF
 mov qword ptr [rsp+32], 0 # architecture seen
 mov qword ptr [rsp+40], 0 # split files
 mov qword ptr [rsp+48], 0 # split count
 mov qword ptr [rsp+56], 0 # expected tensors
 mov qword ptr [rsp+64], 0 # actual split tensors
 mov qword ptr [rsp+72], 0 # split bit set storage
 mov qword ptr [rsp+80], 0 # split inconsistency
 mov qword ptr [rsp+88], 0 # required name bits
 mov qword ptr [rsp+96], 0 # layer prefix bits
 xor ebx, ebx
 test rsi, rsi
 jz .Lplan_bad
 mov edi, 1
 mov esi, FN_SIZE
 call calloc@PLT
 mov rbx, rax
 test rax, rax
 jz .Lplan_bad
 mov rdi, rbx
 call fh_devices
 test rax, rax
 jnz .Lplan_bad
 xor r12d, r12d
.Lplan_file:
 cmp r12, [rsp+8]
 jae .Lplan_partition
 mov rax, [rsp]
 mov rdi, [rax+r12*8]
 call flash_gguf_read
 mov [rsp+24], rax
 test rax, rax
 jz .Lplan_bad
 mov r13, rax
 mov rdi, [r13+FG_ARCH]
 test rdi, rdi
 jz .Lplan_split
 lea rsi, [rip+fh_qwen]
 call strcmp@PLT
 test eax, eax
 jnz .Lplan_bad
 mov qword ptr [rsp+32], 1
.Lplan_split:
 cmp qword ptr [r13+FG_SPLIT_MASK], 0
 je .Lplan_file_tensors
 cmp qword ptr [rsp+40], 0
 jne .Lplan_check_split
 mov rax, [r13+FG_SPLIT_COUNT]
 mov [rsp+48], rax
 cmp rax, 1000000
 ja .Lplan_bad
 mov rdi, rax
 mov esi, 1
 call calloc@PLT
 mov [rsp+72], rax
 test rax, rax
 jz .Lplan_bad
 mov rax, [r13+FG_EXPECTED]
 mov [rsp+56], rax
.Lplan_check_split:
 mov rax, [r13+FG_SPLIT_COUNT]
 cmp rax, [rsp+48]
 jne .Lplan_split_inconsistent
 mov rax, [r13+FG_EXPECTED]
 cmp rax, [rsp+56]
 jne .Lplan_split_inconsistent
 mov rax, [r13+FG_SPLIT_NO]
 mov rcx, [rsp+72]
 cmp byte ptr [rcx+rax], 0
 jne .Lplan_split_inconsistent
 mov byte ptr [rcx+rax], 1
 inc qword ptr [rsp+40]
 mov rax, [r13+FG_COUNT]
 add [rsp+64], rax
 jc .Lplan_bad
 jmp .Lplan_file_tensors
.Lplan_split_inconsistent:
 mov qword ptr [rsp+80], 1
.Lplan_file_tensors:
 xor r14d, r14d
.Lplan_add_tensor:
 cmp r14, [r13+FG_COUNT]
 jae .Lplan_next_file
 imul r15, r14, FT_SIZE
 add r15, [r13+FG_TENSORS]
 mov rsi, [rsp+16]
 test rsi, rsi
 jz 1f
 mov rdi, [r15+FT_NAME]
 call strcmp@PLT
 test eax, eax
 jnz .Lplan_next_tensor
1:
 mov rdi, rbx
 mov rsi, [r15+FT_NAME]
 call flash_tensor
 test rax, rax
 jnz .Lplan_bad
 mov rsi, [rbx+FM_NTENSORS]
 inc rsi
 imul rsi, FT_SIZE
 mov rdi, [rbx+FM_TENSORS]
 call realloc@PLT
 test rax, rax
 jz .Lplan_bad
 mov [rbx+FM_TENSORS], rax
 mov rcx, [rbx+FM_NTENSORS]
 imul rcx, FT_SIZE
 lea rdi, [rax+rcx]
 mov rsi, r15
 mov edx, FT_SIZE
 call memcpy@PLT
 mov qword ptr [r15+FT_NAME], 0
 mov qword ptr [r15+FT_PATH], 0
 inc qword ptr [rbx+FM_NTENSORS]
 mov r15, rax
 mov rdi, [r15+FT_NAME]
 lea rsi, [rip+fh_ple]
 call strcmp@PLT
 test eax, eax
 jnz 2f
 or qword ptr [rsp+88], 1
2:
 mov rdi, [r15+FT_NAME]
 lea rsi, [rip+fh_output]
 call strcmp@PLT
 test eax, eax
 jnz 3f
 or qword ptr [rsp+88], 2
3:
 mov rdi, [r15+FT_NAME]
 lea rsi, [rip+fh_embed]
 call strcmp@PLT
 test eax, eax
 jnz 4f
 or qword ptr [rsp+88], 4
4:
 mov rdi, [r15+FT_NAME]
 lea rsi, [rip+fh_blk]
 mov edx, 4
 call strncmp@PLT
 test eax, eax
 jnz .Lplan_next_tensor
 mov rdi, [r15+FT_NAME]
 add rdi, 4
 movzx eax, byte ptr [rdi]
 cmp eax, '0'
 jb .Lplan_next_tensor
 cmp eax, '9'
 ja .Lplan_next_tensor
 cmp eax, '0'
 jne 5f
 cmp byte ptr [rdi+1], '.'
 jne .Lplan_next_tensor
5:
 mov [rsp+128], rdi
 lea rsi, [rsp+120]
 mov edx, 10
 call strtoul@PLT
 cmp rax, 48
 ja .Lplan_next_tensor
 mov rcx, [rsp+120]
 cmp rcx, [rsp+128]
 je .Lplan_next_tensor
 cmp byte ptr [rcx], '.'
 jne .Lplan_next_tensor
 bts qword ptr [rsp+96], rax
.Lplan_next_tensor:
 inc r14
 jmp .Lplan_add_tensor
.Lplan_next_file:
 mov rdi, r13
 call flash_gguf_free
 mov qword ptr [rsp+24], 0
 inc r12
 jmp .Lplan_file
.Lplan_partition:
 cmp qword ptr [rbx+FM_NTENSORS], 0
 je .Lplan_bad
 xor r12d, r12d
 xor ebp, ebp
.Lplan_shares:
 imul rax, r12, FD_SIZE
 add rax, [rbx+FM_DEVICES]
 mov ecx, 23
 cmp qword ptr [rax+FD_ORDINAL], 0
 jne 1f
 mov ecx, 18
1:
 mov [rsp+136+r12*8], rcx
 add rbp, rcx
 inc r12
 cmp r12, [rbx+FM_RANKS]
 jb .Lplan_shares
 # Six shares use rsp+136..183; reserve 176 locals plus 8 keeps 184 bytes.
 xor r12d, r12d
.Lplan_tensor_partition:
 cmp r12, [rbx+FM_NTENSORS]
 jae .Lplan_full
 imul r13, r12, FT_SIZE
 add r13, [rbx+FM_TENSORS]
 cmp qword ptr [r13+FT_HOST], 0
 je .Lplan_gpu_tensor
 mov rax, [r13+FT_BYTES]
 add [rbx+FN_HOST_BYTES], rax
 jc .Lplan_bad
 jmp .Lplan_partition_next
.Lplan_gpu_tensor:
 mov rdi, [rbx+FM_RANKS]
 mov esi, FS_SIZE
 call calloc@PLT
 mov [r13+FT_SLICES], rax
 test rax, rax
 jz .Lplan_bad
 xor r14d, r14d
 xor r15d, r15d       # cumulative shares
.Lplan_rank_partition:
 imul rax, r14, FS_SIZE
 add rax, [r13+FT_SLICES]
 mov [rsp+104], rax
 imul rcx, r14, FD_SIZE
 add rcx, [rbx+FM_DEVICES]
 mov [rsp+112], rcx
 cmp dword ptr [r13+FT_NDIM], 1
 jne .Lplan_weighted
 mov rax, [rsp+104]
 mov qword ptr [rax+FS_FIRST], 0
 mov qword ptr [rax+FS_ROWS], 1
 jmp .Lplan_slice_offset
.Lplan_weighted:
 mov rax, [r13+FT_ROWS]
 mul r15
 div rbp
 mov rcx, [rsp+104]
 mov [rcx+FS_FIRST], rax
 mov [rsp+120], rax
 add r15, [rsp+136+r14*8]
 mov rax, [r13+FT_ROWS]
 mul r15
 # The quotient cannot exceed FT_ROWS because shares do not exceed total.
 div rbp
 sub rax, [rsp+120]
 mov rcx, [rsp+104]
 mov [rcx+FS_ROWS], rax
.Lplan_slice_offset:
 mov rcx, [rsp+112]
 mov rax, [rcx+FD_BYTES]
 add rax, 255
 jc .Lplan_bad
 and rax, -256
 mov rcx, [rsp+104]
 mov [rcx+FS_OFFSET], rax
 mov rax, [rcx+FS_ROWS]
 mul qword ptr [r13+FT_ROW_BYTES]
 test rdx, rdx
 jnz .Lplan_bad
 mul qword ptr [r13+FT_OUTER]
 test rdx, rdx
 jnz .Lplan_bad
 add rax, [rcx+FS_OFFSET]
 jc .Lplan_bad
 mov rcx, [rsp+112]
 mov [rcx+FD_BYTES], rax
 inc r14
 cmp r14, [rbx+FM_RANKS]
 jb .Lplan_rank_partition
.Lplan_partition_next:
 inc r12
 jmp .Lplan_tensor_partition
.Lplan_full:
 cmp qword ptr [rsp+16], 0
 jne .Lplan_ready
 cmp qword ptr [rsp+32], 0
 je .Lplan_ready
 cmp qword ptr [rsp+40], 0
 je .Lplan_ready
 cmp qword ptr [rsp+80], 0
 jne .Lplan_ready
 mov rax, [rsp+40]
 cmp rax, [rsp+48]
 jne .Lplan_ready
 mov rax, [rsp+64]
 cmp rax, [rsp+56]
 jne .Lplan_ready
 cmp qword ptr [rsp+88], 7
 jne .Lplan_ready
 mov rax, 0x1ffffffffffff
 cmp [rsp+96], rax
 jne .Lplan_ready
 mov qword ptr [rbx+FM_FULL], 1
.Lplan_ready:
 mov rdi, [rsp+72]
 call free@PLT
 mov rax, rbx
 jmp .Lplan_out
.Lplan_bad:
 mov rdi, [rsp+24]
 call flash_gguf_free
 mov rdi, [rsp+72]
 call free@PLT
 mov rdi, rbx
 call flash_model_close
 xor eax, eax
.Lplan_out:
 FN_LEAVE 176
flash_describe_plan:
 FN_ENTER 0
 mov rbx, rdi
 lea rdi, [rip+fh_plan_fmt]
 mov rsi, [rbx+FM_NTENSORS]
 mov rdx, [rbx+FM_FULL]
 mov rcx, [rbx+FN_HOST_BYTES]
 xor eax, eax
 call printf@PLT
 xor r12d, r12d
1:
 imul rax, r12, FD_SIZE
 add rax, [rbx+FM_DEVICES]
 mov rdx, [rax+FD_BYTES]
 lea rcx, [rdx+268435456]
 lea rdi, [rip+fh_rank_fmt]
 mov rsi, r12
 xor eax, eax
 call printf@PLT
 inc r12
 cmp r12, [rbx+FM_RANKS]
 jb 1b
 FN_LEAVE 0
# Frozen entry: argv pointer and count, excluding the executable name.
resident_main:
 FN_ENTER 48
 mov r12, rdi
 mov r13, rsi
 xor ebx, ebx
 test rsi, rsi
 jz .Lcli_usage
 mov rdi, [r12]
 lea rsi, [rip+fh_plan]
 call strcmp@PLT
 test eax, eax
 jz .Lcli_plan
 mov rdi, [r12]
 lea rsi, [rip+fh_serve]
 call strcmp@PLT
 test eax, eax
 jz .Lcli_serve
 mov rdi, [r12]
 lea rsi, [rip+fh_serve_tensor]
 call strcmp@PLT
 test eax, eax
 jz .Lcli_serve_tensor
 mov rdi, [r12]
 lea rsi, [rip+fh_attach]
 call strcmp@PLT
 test eax, eax
 jz .Lcli_attach
 mov rdi, [r12]
 lea rsi, [rip+fh_verify]
 call strcmp@PLT
 test eax, eax
 jz .Lcli_verify
 mov rdi, [r12]
 lea rsi, [rip+fh_status]
 call strcmp@PLT
 test eax, eax
 jz .Lcli_status
 mov rdi, [r12]
 lea rsi, [rip+fh_stop]
 call strcmp@PLT
 test eax, eax
 jz .Lcli_stop
 jmp .Lcli_usage
.Lcli_plan:
 cmp r13, 2
 jb .Lcli_usage
 lea rdi, [r12+8]
 lea rsi, [r13-1]
 xor edx, edx
 call flash_plan
 mov rbx, rax
 test rax, rax
 jz .Lcli_plan_bad
 mov rdi, rbx
 call flash_describe_plan
 xor r14d, r14d
 jmp .Lcli_close
.Lcli_serve:
 cmp r13, 3
 jb .Lcli_usage
 lea rdi, [r12+16]
 lea rsi, [r13-2]
 xor edx, edx
 call flash_plan
 mov rbx, rax
 test rax, rax
 jz .Lcli_plan_bad
 xor r15d, r15d
 jmp .Lcli_load
.Lcli_serve_tensor:
 cmp r13, 4
 jne .Lcli_usage
 lea rdi, [r12+24]
 mov esi, 1
 mov rdx, [r12+16]
 call flash_plan
 mov rbx, rax
 test rax, rax
 jz .Lcli_plan_bad
 mov r15d, 1
.Lcli_load:
 mov rdi, rbx
 call flash_describe_plan
 mov rdi, rbx
 mov rsi, [r12+8]
 mov edx, r15d
 call flash_serve
 mov r14d, eax
 test eax, eax
 jz .Lcli_close
 lea rdi, [rip+fh_serve_error]
 call puts@PLT
 jmp .Lcli_close
.Lcli_verify:
 cmp r13, 2
 je 1f
 cmp r13, 3
 jne .Lcli_usage
 mov rdi, [r12+16]
 lea rsi, [rip+fh_all]
 call strcmp@PLT
 test eax, eax
 jnz .Lcli_usage
1:
 mov r15d, 1
 jmp .Lcli_import
.Lcli_attach:
 cmp r13, 2
 jne .Lcli_usage
 xor r15d, r15d
.Lcli_import:
 mov rdi, [r12+8]
 call flash_model_open
 mov rbx, rax
 test rax, rax
 jz .Lcli_plan_bad
 mov rdi, rbx
 call flash_describe_attach
 xor r14d, r14d
 test r15d, r15d
 jz .Lcli_close
 mov rdi, rbx
 xor esi, esi
 cmp r13, 3
 sete sil
 call flash_verify
 mov r14d, eax
.Lcli_close:
 mov rdi, rbx
 call flash_model_close
 or eax, r14d
 test eax, eax
 setne al
 movzx eax, al
 jmp .Lcli_out
.Lcli_status:
 lea r14, [rip+fh_status_cmd]
 mov r15d, 7
 jmp .Lcli_request
.Lcli_stop:
 lea r14, [rip+fh_stop_cmd]
 mov r15d, 5
.Lcli_request:
 cmp r13, 2
 jne .Lcli_usage
 mov rdi, [r12+8]
 call fn_connect
 test rax, rax
 js .Lcli_plan_bad
 mov ebx, eax
 mov edi, ebx
 mov rsi, r14
 mov rdx, r15
 call fn_write
 test rax, rax
 jnz .Lcli_request_bad
.Lcli_answer:
 mov edi, ebx
 mov rsi, rsp
 mov edx, 48
 call read@PLT
 test rax, rax
 js .Lcli_request_bad
 jz .Lcli_request_done
 mov edi, 1
 mov rsi, rsp
 mov rdx, rax
 call write@PLT
 jmp .Lcli_answer
.Lcli_request_done:
 mov edi, ebx
 call close@PLT
 xor eax, eax
 jmp .Lcli_out
.Lcli_request_bad:
 mov edi, ebx
 call close@PLT
.Lcli_plan_bad:
 lea rdi, [rip+fh_plan_error]
 call puts@PLT
 mov eax, 1
 jmp .Lcli_out
.Lcli_usage:
 lea rdi, [rip+fh_usage]
 call puts@PLT
 mov eax, 2
.Lcli_out:
 FN_LEAVE 48
.section .note.GNU-stack,"",@progbits
