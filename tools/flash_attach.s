.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
fa_report: .asciz "ATTACHED ranks=%lu tensors=%lu full_model_and_mtp=%lu\n"
fa_usage: .asciz "usage: flash-attach SOCKET [TENSOR]\n"
fa_error: .asciz "resident: manifest, tensor lookup, or CUDA IPC import failed\n"
.text
.globl main
main:
 FN_ENTER 0
 mov r12d, edi
 mov r13, rsi
 cmp edi, 2
 jb 2f
 cmp edi, 3
 ja 2f
 mov rdi, [rsi+8]
 call flash_model_open
 test rax, rax
 jz 3f
 mov rbx, rax
 lea rdi, [rip+fa_report]
 mov rsi, [rbx+FM_RANKS]
 mov rdx, [rbx+FM_NTENSORS]
 mov rcx, [rbx+FM_FULL]
 xor eax, eax
 call printf@PLT
 xor r14d, r14d
 cmp r12d, 3
 jne 1f
 mov rdi, rbx
 mov rsi, [r13+16]
 call flash_tensor
 test rax, rax
 jz 5f
 mov rbp, [rbx+FM_NTENSORS]
 mov r15, [rbx+FM_TENSORS]
 mov [rbx+FM_TENSORS], rax
 mov qword ptr [rbx+FM_NTENSORS], 1
 mov rdi, rbx
 xor esi, esi
 call flash_verify
 mov r14d, eax
 mov [rbx+FM_NTENSORS], rbp
 mov [rbx+FM_TENSORS], r15
 jmp 1f
5:
 mov r14d, 1
1:
 mov rdi, rbx
 call flash_model_close
 or eax, r14d
 test eax, eax
 setne al
 movzx eax, al
 jmp 4f
2:
 lea rdi, [rip+fa_usage]
 call puts@PLT
 mov eax, 2
 jmp 4f
3:
 lea rdi, [rip+fa_error]
 call puts@PLT
 mov eax, 1
4:
 FN_LEAVE 0
.section .note.GNU-stack,"",@progbits
