.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
fc_name: .asciz "fixture.chunks"
fc_done: .asciz "CORRUPTED fixture.chunks packed_offset=8388624 bytes=4\n"
.text
.globl main
# Negative byte-verification probe is restricted to the exact private fixture.
main:
 FN_ENTER 16
 cmp edi, 2
 jne .Lcorrupt_bad
 mov rdi, [rsi+8]
 call flash_model_open
 mov rbx, rax
 test rax, rax
 jz .Lcorrupt_bad
 cmp qword ptr [rbx+FM_FULL], 0
 jne .Lcorrupt_close_bad
 cmp qword ptr [rbx+FM_RANKS], 1
 jne .Lcorrupt_close_bad
 cmp qword ptr [rbx+FM_NTENSORS], 1
 jne .Lcorrupt_close_bad
 mov r12, [rbx+FM_DEVICES]
 cmp qword ptr [r12+FD_ORDINAL], 2
 jne .Lcorrupt_close_bad
 cmp qword ptr [r12+FD_BYTES], 9437184
 jne .Lcorrupt_close_bad
 mov rdi, rbx
 lea rsi, [rip+fc_name]
 call flash_tensor
 test rax, rax
 jz .Lcorrupt_close_bad
 cmp qword ptr [rax+FT_BYTES], 9437184
 jne .Lcorrupt_close_bad
 mov r13, [rax+FT_SLICES]
 cmp qword ptr [r13+FS_OFFSET], 0
 jne .Lcorrupt_close_bad
 mov rdi, [r12+FD_CONTEXT]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lcorrupt_close_bad
 mov rdi, rsp
 mov rsi, [r12+FD_POINTER]
 add rsi, 8388624
 mov edx, 4
 call [rip+cu+F_CU_DTOH]
 test eax, eax
 jnz .Lcorrupt_close_bad
 xor dword ptr [rsp], 1
 mov rdi, [r12+FD_POINTER]
 add rdi, 8388624
 mov rsi, rsp
 mov edx, 4
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lcorrupt_close_bad
 lea rdi, [rip+fc_done]
 call puts@PLT
 mov rdi, rbx
 call flash_model_close
 test eax, eax
 setne al
 movzx eax, al
 jmp .Lcorrupt_out
.Lcorrupt_close_bad:
 mov rdi, rbx
 call flash_model_close
.Lcorrupt_bad:
 mov eax, 1
.Lcorrupt_out:
 FN_LEAVE 16
.section .note.GNU-stack,"",@progbits
