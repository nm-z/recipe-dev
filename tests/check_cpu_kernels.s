.intel_syntax noprefix
.include "src/qwen_layout.inc"
.section .rodata
.Lusage_text: .asciz "usage: check-cpu-kernels TYPE ROOT MODULE.so [THREADS]"
.Lw: .asciz "%s/weights.bin"
.Lx: .asciz "%s/input.bin"
.Ly: .asciz "%s/recipe-output.bin"
.Lformat: .asciz "CPU emitted matvec type=%u rows=%lu cols=%lu bit_mismatches=%lu relative_failures=%lu max_relative=%.9g\n"
.Lfailure: .asciz "FAIL CPU kernel status=%ld"
.Lrelative: .double 0.000001
.Ltiny: .double 1e-30
.balign 16
.Labs: .quad 0x7fffffffffffffff, 0
.bss
.balign 16
.Lmodel: .skip QM_SIZE
.Lpath: .skip 4096
.Lweights: .skip 8
.Linput: .skip 8
.Lexpected: .skip 8
.Loutput: .skip 8
.Lrows: .skip 8
.Lcols: .skip 8
.Larguments: .skip 40
.text
.globl main
main:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    cmp edi, 4
    jb .Lusage
    cmp edi, 5
    ja .Lusage
    mov ebx, edi
    mov r12, rsi
    mov rdi, [r12+8]
    xor esi, esi
    mov edx, 10
    call strtoul
    mov r13, rax
    cmp r13, 14
    ja .Lusage
    mov dword ptr [rip+.Lmodel+QM_CPU_THREADS], 24
    cmp ebx, 5
    jne 1f
    mov rdi, [r12+32]
    xor esi, esi
    mov edx, 10
    call strtoul
    test eax, eax
    jz .Lusage
    mov [rip+.Lmodel+QM_CPU_THREADS], eax
1:  lea r14, [rip+.Lw]
    call .Lload
    mov [rip+.Lweights], rax
    lea r14, [rip+.Lx]
    call .Lload
    test rdx, 3
    jnz .Lfail
    shr rdx, 2
    test rdx, rdx
    jz .Lfail
    mov [rip+.Lcols], rdx
    mov [rip+.Linput], rax
    lea r14, [rip+.Ly]
    call .Lload
    test rdx, 3
    jnz .Lfail
    mov [rip+.Lexpected], rax
    mov rdi, rdx
    shr rdx, 2
    test rdx, rdx
    jz .Lfail
    mov [rip+.Lrows], rdx
    call malloc
    test rax, rax
    jz .Lfail
    mov [rip+.Loutput], rax
    mov rdi, [r12+24]
    call elf_write_so
    test rax, rax
    js .Lfail
    lea rdi, [rip+.Lmodel]
    mov rsi, [r12+24]
    call cpu_open
    test eax, eax
    jnz .Lfail
    lea rdi, [rip+.Larguments]
    lea rsi, [rip+.Lweights]
    mov [rdi], rsi
    lea rsi, [rip+.Linput]
    mov [rdi+8], rsi
    lea rsi, [rip+.Loutput]
    mov [rdi+16], rsi
    lea rsi, [rip+.Lrows]
    mov [rdi+24], rsi
    lea rsi, [rip+.Lcols]
    mov [rdi+32], rsi
    xor esi, esi
    test r13, r13
    jz 1f
    mov esi, 1
    cmp r13, 8
    je 1f
    mov esi, 2
    cmp r13, 12
    je 1f
    mov esi, 3
    cmp r13, 14
    jne .Lusage
1:  lea rdx, [rip+.Lmodel]
    call qword ptr [rdx+QM_KERNELS+8]
    test eax, eax
    jnz .Lfail
    mov r14, [rip+.Loutput]
    mov r15, [rip+.Lexpected]
    xor ebx, ebx
    xor ebp, ebp
    xor r12d, r12d
    pxor xmm4, xmm4
.Lcompare:
    mov eax, [r14+r12*4]
    cmp eax, [r15+r12*4]
    je 2f
    inc rbx
2:  and eax, 0x7f800000
    cmp eax, 0x7f800000
    je 3f
    mov eax, [r15+r12*4]
    and eax, 0x7f800000
    cmp eax, 0x7f800000
    je 3f
    cvtss2sd xmm0, dword ptr [r14+r12*4]
    cvtss2sd xmm1, dword ptr [r15+r12*4]
    subsd xmm0, xmm1
    andpd xmm0, [rip+.Labs]
    andpd xmm1, [rip+.Labs]
    maxsd xmm1, [rip+.Ltiny]
    divsd xmm0, xmm1
    maxsd xmm4, xmm0
    ucomisd xmm0, [rip+.Lrelative]
    jp 3f
    jbe 4f
3:  inc rbp
4:  inc r12
    cmp r12, [rip+.Lrows]
    jb .Lcompare
    lea rdi, [rip+.Lformat]
    mov rsi, r13
    mov rdx, [rip+.Lrows]
    mov rcx, [rip+.Lcols]
    mov r8, rbx
    mov r9, rbp
    movapd xmm0, xmm4
    mov eax, 1
    call printf
    test rbp, rbp
    jnz .Lreturn_failure
    test r13, r13
    jnz .Lreturn_success
    test rbx, rbx
    jnz .Lreturn_failure
.Lreturn_success:
    mov rdi, [rip+.Lmodel+QM_KERNELS]
    call dlclose
    test eax, eax
    jnz .Lreturn_failure
    xor eax, eax
    jmp .Lreturn
.Lusage:
    lea rdi, [rip+.Lusage_text]
    call puts
.Lreturn_failure:
    mov eax, 1
.Lreturn:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.Lfail:
    mov rsi, rax
    lea rdi, [rip+.Lfailure]
    xor eax, eax
    call printf
    jmp .Lreturn_failure
.Lload:
    lea rdi, [rip+.Lpath]
    mov esi, 4096
    mov rdx, r14
    mov rcx, [r12+16]
    xor eax, eax
    sub rsp, 8
    call snprintf
    cmp eax, 4096
    jae 1f
    lea rdi, [rip+.Lpath]
    call test_load
    add rsp, 8
    ret
1:  mov edi, 1
    call exit
.section .note.GNU-stack,"",@progbits
