.include "tests/test.inc"
.section .rodata
threads: .quad 32,64,256,1024
blocks: .quad 0,1,16777215,16777216,16777217,536870911,4294967295
row_limits: .quad 0,1,7,8,9,134217727,134217728,134217729,4294967295
columns: .quad 0,1,31,32,33,255,256,257,4294967232,4294967263,4294967264,4294967294,4294967295
span_rows: .quad 0,1,7,134217728,2147483648,2147483649,4294967295
span_cols: .quad 0,1,31,32,257,4294967294,4294967295
label: .asciz "Wide PTX index arithmetic"
report: .asciz "row_cases=756 old_row_aliases=%lu cursor_cases=416 old_cursor_wraps=%lu wide_row=134217728 widest_next_cursor=4294967326 giant_allocations=0 GPU_launches=0\n"
span_report: .asciz "dense_bytes=%lu span_cases=49 rejected=%lu span_guard_before_access=true\n"
.bss
.globl bounds_text
bounds_text: .skip 65536
.text
.globl bounds_emit
# bounds_emit(emitter): preserve output bounds, then return emitted text.
bounds_emit:
    push rbx
    push r12
    push r13
    mov r12, rdi
    lea rdi, [rip + bounds_text]
    mov esi, 0xa5
    mov edx, 65536
    call memset
    lea rdi, [rip + bounds_text]
    mov esi, 52
    lea rdx, [rip + name]
    call r12
    mov r13, rax
    cmp rax, 65536
    jae .Lbounds_fail
    lea rbx, [rip + bounds_text]
    movzx eax, byte ptr [rbx + r13]
    ZERO label
    inc r13
.Lcanary:
    cmp r13, 65536
    jae .Lemit_return
    movzx eax, byte ptr [rbx + r13]
    EXPECT 0xa5, label
    inc r13
    jmp .Lcanary
.Lemit_return:
    mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret
.globl bounds_patterns
# bounds_patterns(array of pattern,count records terminated with NULL).
bounds_patterns:
    push rbx
    mov rbx, rdi
.Lpattern:
    mov rsi, [rbx]
    test rsi, rsi
    jz .Lpattern_return
    lea rdi, [rip + bounds_text]
    mov rdx, [rbx + 8]
    call test_contains
    add rbx, 16
    jmp .Lpattern
.Lpattern_return:
    pop rbx
    ret
.globl bounds_arithmetic
# Verify extreme row and cursor arithmetic without allocating extreme tensors.
# mode=0 is a warp per row; mode=1 is a scalar thread per row.
bounds_arithmetic:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    mov [rsp], rdi
    mov qword ptr [rsp + 8], 0
    mov qword ptr [rsp + 16], 0
    xor r12d, r12d
.Lthreads:
    lea rax, [rip + threads]
    mov rbx, [rax + r12 * 8]
    xor r13d, r13d
.Lblocks:
    lea rax, [rip + blocks]
    mov rbp, [rax + r13 * 8]
    xor r14d, r14d
.Ltid:
    xor r15d, r15d
    test r14, r14
    jz .Lglobal
    mov r15, rbx
    cmp r14, 1
    je .Lmid
    dec r15
    jmp .Lglobal
.Lmid:
    shr r15, 1
.Lglobal:
    mov rax, rbp
    mul rbx
    test rdx, rdx
    jnz .Lbounds_fail
    add rax, r15
    mov [rsp + 24], rax
    cmp qword ptr [rsp], 0
    jne .Lscalar_exact
    shr rax, 5
    mov [rsp + 24], rax
    mov rax, rbx
    shr rax, 5
    imul rax, rbp
    mov rdx, r15
    shr rdx, 5
    add rax, rdx
    jmp .Lrow_exact
.Lscalar_exact:
    mov rax, rbp
    imul rax, rbx
    add rax, r15
.Lrow_exact:
    cmp rax, [rsp + 24]
    jne .Lbounds_fail
    mov eax, ebp
    imul eax, ebx
    add eax, r15d
    cmp qword ptr [rsp], 0
    jne .Lold_compare
    shr eax, 5
.Lold_compare:
    cmp rax, [rsp + 24]
    je .Lold_same
    inc qword ptr [rsp + 8]
.Lold_same:
    xor ecx, ecx
.Llimit:
    lea rdx, [rip + row_limits]
    mov rdx, [rdx + rcx * 8]
    mov rax, [rsp + 24]
    cmp rax, rdx
    jae .Llimit_next
    mov eax, eax
    cmp rax, [rsp + 24]
    jne .Lbounds_fail
.Llimit_next:
    inc rcx
    cmp rcx, 9
    jb .Llimit
    inc r14
    cmp r14, 3
    jb .Ltid
    inc r13
    cmp r13, 7
    jb .Lblocks
    inc r12
    cmp r12, 4
    jb .Lthreads
    xor r12d, r12d
.Lcols:
    lea rax, [rip + columns]
    mov rbx, [rax + r12 * 8]
    xor r13d, r13d
.Llane:
    xor eax, eax
    cmp r13, rbx
    jae .Lnext_cursor
    mov rax, rbx
    sub rax, r13
    dec rax
    xor edx, edx
    mov ecx, 32
    div rcx
    inc rax
.Lnext_cursor:
    shl rax, 5
    add rax, r13
    cmp rax, rbx
    jb .Lbounds_fail
    mov rdx, 4294967326
    cmp rax, rdx
    ja .Lbounds_fail
    mov rdx, rax
    shr rdx, 32
    test rdx, rdx
    jz .Lcursor_next
    mov edx, eax
    cmp rdx, rbx
    jae .Lbounds_fail
    inc qword ptr [rsp + 16]
.Lcursor_next:
    inc r13
    cmp r13, 32
    jb .Llane
    inc r12
    cmp r12, 13
    jb .Lcols
    cmp qword ptr [rsp + 8], 0
    je .Lbounds_fail
    cmp qword ptr [rsp + 16], 0
    je .Lbounds_fail
    lea rdi, [rip + report]
    mov rsi, [rsp + 8]
    mov rdx, [rsp + 16]
    xor eax, eax
    call printf
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.globl bounds_dense_span
# Check 128-bit byte extents against the emitted element limit.
bounds_dense_span:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov rbx, rdi
    xor r12d, r12d
    xor r14d, r14d
.Lspan_row:
    xor r13d, r13d
.Lspan_col:
    lea rax, [rip + span_rows]
    mov rax, [rax + r12 * 8]
    lea rdx, [rip + span_cols]
    mul qword ptr [rdx + r13 * 8]
    test rdx, rdx
    jnz .Lbounds_fail
    mov rcx, rax
    mov rdi, rax
    mul rbx
    test rdx, rdx
    setne sil
    mov rax, -1
    xor edx, edx
    div rbx
    cmp rcx, rax
    seta dl
    cmp sil, dl
    jne .Lbounds_fail
    movzx edx, dl
    add r14, rdx
    inc r13
    cmp r13, 7
    jb .Lspan_col
    inc r12
    cmp r12, 7
    jb .Lspan_row
    test r14, r14
    jz .Lbounds_fail
    lea rdi, [rip + span_report]
    mov rsi, rbx
    mov rdx, r14
    xor eax, eax
    call printf
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.Lbounds_fail:
    mov edi, 1
    xor esi, esi
    lea rdx, [rip + label]
    call test_fail
.section .rodata
name: .asciz "arithmetic_bounds"
.section .note.GNU-stack,"",@progbits
