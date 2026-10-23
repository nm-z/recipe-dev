.include "tests/test.inc"
.section .rodata
heap_label: .asciz "Test heap allocation ownership"
.bss
.globl heap_calls, heap_fail, heap_live, heap_bytes
heap_calls: .skip 8
heap_fail: .skip 8
heap_live: .skip 8
heap_bytes: .skip 8
heap_records: .skip 4096
.text
.globl heap_alloc
heap_alloc:
    push rbx
    push r12
    push r13
    inc qword ptr [rip + heap_calls]
    mov rax, [rip + heap_calls]
    cmp rax, [rip + heap_fail]
    je .Lalloc_failed
    mov rbx, rdi
    test rbx, rbx
    jnz .Lsize
    inc rbx
.Lsize:
    add rbx, 15
    jc .Lalloc_failed
    and rbx, -16
    mov rdi, rbx
    call malloc
    test rax, rax
    jz .Lalloc_failed
    mov r12, rax
    lea r13, [rip + heap_records]
    mov ecx, 256
.Lfind:
    cmp qword ptr [r13], 0
    je .Lfound
    add r13, 16
    loop .Lfind
    mov edi, 1
    xor esi, esi
    lea rdx, [rip + heap_label]
    call test_fail
.Lfound:
    mov [r13], r12
    mov [r13 + 8], rbx
    inc qword ptr [rip + heap_live]
    add [rip + heap_bytes], rbx
    mov rax, r12
    jmp .Lalloc_return
.Lalloc_failed:
    mov rax, -12
.Lalloc_return:
    pop r13
    pop r12
    pop rbx
    ret
.globl heap_free
heap_free:
    test rdi, rdi
    jz .Lfree_null
    sub rsp, 8
    lea rax, [rip + heap_records]
    mov ecx, 256
.Lfree_find:
    cmp [rax], rdi
    je .Lfree_found
    add rax, 16
    loop .Lfree_find
    xor esi, esi
    lea rdx, [rip + heap_label]
    call test_fail
.Lfree_found:
    mov qword ptr [rax], 0
    mov rdx, [rax + 8]
    sub [rip + heap_bytes], rdx
    dec qword ptr [rip + heap_live]
    call free
    add rsp, 8
.Lfree_null:
    xor eax, eax
    ret
.globl heap_injection
heap_injection:
    mov qword ptr [rip + heap_calls], 0
    mov [rip + heap_fail], rdi
    ret
.section .note.GNU-stack,"",@progbits
