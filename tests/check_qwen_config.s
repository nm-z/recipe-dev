.include "tests/test.inc"
.section .rodata
label: .asciz "Qwen configuration"
report: .asciz "qwen2 layers=%u width=%u feed_forward=%u heads=%u kv_heads=%u context=%u rms_epsilon=%.9g rope_base=%.9g head_dim=%u rope_dim=%u vocabulary=%u\n"
summary: .asciz "truncated_metadata=-22 unsupported_architecture=-95"
wrong:
    .ascii "GGUF"
    .long 3
    .quad 0,1,20
    .ascii "general.architecture"
    .long 8
    .quad 5
    .ascii "llama"
wrong_end:
.bss
config: .skip 48
.text
.globl main
main:
    push rbx
    push r12
    push r13
    cmp edi, 2
    jne .Lusage
    mov rdi, [rsi + 8]
    call file_map
    test rax, rax
    jle .Lusage
    mov r12, rax
    mov r13, rdx
    mov rdi, rax
    mov rsi, rdx
    lea rdx, [rip + config]
    call qwen_config
    ZERO label
    lea rbx, [rip + config]
    sub rsp, 48
    mov eax, [rbx + 20]
    mov [rsp], rax
    mov eax, [rbx + 32]
    mov [rsp + 8], rax
    mov eax, [rbx + 36]
    mov [rsp + 16], rax
    mov eax, [rbx + 40]
    mov [rsp + 24], rax
    lea rdi, [rip + report]
    mov esi, [rbx]
    mov edx, [rbx + 4]
    mov ecx, [rbx + 8]
    mov r8d, [rbx + 12]
    mov r9d, [rbx + 16]
    cvtss2sd xmm0, [rbx + 24]
    cvtss2sd xmm1, [rbx + 28]
    mov eax, 2
    call printf
    add rsp, 48
    mov rdi, r12
    mov esi, 24
    mov rdx, rbx
    call qwen_config
    EXPECT -22, label
    mov rdi, r12
    mov rsi, r13
    call file_unmap
    ZERO label
    lea rdi, [rip + wrong]
    mov esi, wrong_end - wrong
    mov rdx, rbx
    call qwen_config
    EXPECT -95, label
    lea rdi, [rip + summary]
    call puts
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.Lusage:
    mov edi, 1
    mov esi, 2
    lea rdx, [rip + label]
    call test_fail
.section .note.GNU-stack,"",@progbits
