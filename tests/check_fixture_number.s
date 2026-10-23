.include "tests/test.inc"
.bss
end_pointer: .skip 8
.text
.globl main
main:
    push rbx
    push r12
    sub rsp, 8
    cmp edi, 3
    jne .Lbad
    mov rbx, [rsi + 8]
    mov r12, [rsi + 16]
    mov rdi, rbx
    lea rsi, [rip + end_pointer]
    call strtod
    mov rax, [rip + end_pointer]
    cmp rax, rbx
    je .Lbad
    cmp byte ptr [rax], 0
    jne .Lbad
    movq rax, xmm0
    shr rax, 52
    and eax, 2047
    cmp eax, 2047
    je .Lbad
    cmp byte ptr [r12], 'p'
    jne .Lscalar
    pxor xmm1, xmm1
    ucomisd xmm0, xmm1
    jbe .Lbad
    jmp .Lgood
.Lscalar:
    cvtsd2ss xmm0, xmm0
    movd eax, xmm0
    shr eax, 23
    and eax, 255
    cmp eax, 255
    je .Lbad
    jmp .Lgood
.Lbad:
    mov eax, 1
    jmp .Lreturn
.Lgood:
    xor eax, eax
.Lreturn:
    add rsp, 8
    pop r12
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
