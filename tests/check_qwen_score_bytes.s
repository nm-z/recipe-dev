.include "tests/test.inc"
.section .rodata
heads: .long 0,1,12,32,268435455,268435456,268435457,0xffffffff
capacities: .long 0,1,64,32768,0xfffffffe,0xffffffff
tiles: .long 1,6,7,33,0,0xffffffff
label: .asciz "Qwen score reserve"
report: .asciz "score_size_cases=48 rejected=%lu planned_layout_cases=%lu reserve=heads*(2*capacity+1)*4 example_bytes=1008 gpu_calls=0 allocations=0\n"
.bss
context: .skip 672
.text
.globl main
main:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    xor r12d, r12d
    xor r14d, r14d
    xor r15d, r15d
.Lheads:
    xor r13d, r13d
.Lcapacity:
    lea rax, [rip + heads]
    mov ebx, [rax + r12 * 4]
    lea rax, [rip + capacities]
    mov ebp, [rax + r13 * 4]
    mov [rip + context + 44], ebx
    mov [rip + context + 328], ebp
    lea rax, [rbp + rbp + 1]
    shl rax, 2
    mul rbx
    mov qword ptr [rsp], -22
    test rbx, rbx
    jz .Lcall
    test rbp, rbp
    jz .Lcall
    test rdx, rdx
    jnz .Lcall
    test rax, rax
    js .Lcall
    mov [rsp], rax
.Lcall:
    lea rdi, [rip + context]
    mov esi, 8
    call qwen_buffer_bytes
    mov rdi, rax
    mov rsi, [rsp]
    lea rdx, [rip + label]
    call test_equal
    cmp qword ptr [rsp], -22
    jne .Llayouts
    inc r14
    jmp .Lnext
.Llayouts:
    mov qword ptr [rsp + 8], 0
.Ltokens:
    mov qword ptr [rsp + 16], 0
.Ltile:
    mov rcx, [rsp + 16]
    lea rax, [rip + tiles]
    mov ecx, [rax + rcx * 4]
    test ecx, ecx
    jnz .Lnonzero_tile
    mov rcx, rbp
.Lnonzero_tile:
    mov rsi, 1
    cmp qword ptr [rsp + 8], 0
    je .Ltoken_count
    mov rsi, rbp
.Ltoken_count:
    lea rax, [rsi + rcx - 1]
    xor edx, edx
    div rcx
    lea rax, [rax + rsi + 1]
    shl rax, 2
    mul rbx
    test rdx, rdx
    jnz .Lbad_layout
    cmp rax, [rsp]
    ja .Lbad_layout
    inc r15
    inc qword ptr [rsp + 16]
    cmp qword ptr [rsp + 16], 6
    jb .Ltile
    inc qword ptr [rsp + 8]
    cmp qword ptr [rsp + 8], 2
    jb .Ltokens
    jmp .Lnext
.Lbad_layout:
    mov rdi, rax
    mov rsi, [rsp]
    lea rdx, [rip + label]
    call test_fail
.Lnext:
    inc r13
    cmp r13, 6
    jb .Lcapacity
    inc r12
    cmp r12, 8
    jb .Lheads
    lea rdi, [rip + report]
    mov rsi, r14
    mov rdx, r15
    xor eax, eax
    call printf
    xor eax, eax
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
