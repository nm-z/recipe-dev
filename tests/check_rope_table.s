.include "tests/test.inc"
.section .rodata
dims: .long 6,8,16,18,30,64,128
positions: .long 0,1,7,33,8191,32767,0xffffffff
bases: .double 10000,1000000
minus_two: .float -2
report: .asciz "dims=%u pos=%u base=%.0f bit_mismatches=%lu\n"
summary: .asciz "cases=98 values=%lu CPU_Glibc_chain_bit_mismatches=%lu GPU_calls=0\n"
.bss
.balign 16
cosines: .skip 256
sines: .skip 256
.text
.globl main
main:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    xor r12d, r12d
    xor r15d, r15d
    mov qword ptr [rsp + 16], 0
.Ldims:
    xor r13d, r13d
.Lpos:
    xor r14d, r14d
.Lbase:
    lea rax, [rip + dims]
    mov ebp, [rax + r12 * 4]
    lea rax, [rip + positions]
    mov ecx, [rax + r13 * 4]
    mov [rsp + 24], ecx
    lea rax, [rip + bases]
    movsd xmm0, [rax + r14 * 8]
    lea rdi, [rip + cosines]
    lea rsi, [rip + sines]
    mov edx, ebp
    call rope_table
    lea rax, [rip + bases]
    movsd xmm0, [rax + r14 * 8]
    cvtsd2ss xmm0, xmm0
    cvtsi2ss xmm1, ebp
    movss xmm2, [rip + minus_two]
    divss xmm2, xmm1
    movaps xmm1, xmm2
    call powf
    movss [rsp], xmm0
    mov eax, [rsp + 24]
    cvtsi2ss xmm0, rax
    movss [rsp + 4], xmm0
    xor ebx, ebx
    mov qword ptr [rsp + 8], 0
.Lvalue:
    movss xmm0, [rsp + 4]
    call cosf
    movd eax, xmm0
    lea rdx, [rip + cosines]
    cmp eax, [rdx + rbx * 4]
    setne al
    movzx eax, al
    add [rsp + 8], rax
    movss xmm0, [rsp + 4]
    call sinf
    movd eax, xmm0
    lea rdx, [rip + sines]
    cmp eax, [rdx + rbx * 4]
    setne al
    movzx eax, al
    add [rsp + 8], rax
    movss xmm0, [rsp + 4]
    mulss xmm0, [rsp]
    movss [rsp + 4], xmm0
    inc rbx
    mov eax, ebp
    shr eax, 1
    cmp rbx, rax
    jb .Lvalue
    add [rsp + 16], rbp
    add r15, [rsp + 8]
    lea rdi, [rip + report]
    mov esi, ebp
    mov edx, [rsp + 24]
    mov rcx, [rsp + 8]
    lea rax, [rip + bases]
    movsd xmm0, [rax + r14 * 8]
    mov eax, 1
    call printf
    inc r14
    cmp r14, 2
    jb .Lbase
    inc r13
    cmp r13, 7
    jb .Lpos
    inc r12
    cmp r12, 7
    jb .Ldims
    lea rdi, [rip + summary]
    mov rsi, [rsp + 16]
    mov rdx, r15
    xor eax, eax
    call printf
    xor eax, eax
    test r15, r15
    setne al
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.section .note.GNU-stack,"",@progbits
