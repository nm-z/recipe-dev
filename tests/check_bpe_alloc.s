.include "tests/test.inc"
.section .rodata
label: .asciz "BPE rejected allocation retention"
letter: .ascii "A"
invalid: .byte 255
id65: .long 65
id256: .long 256
report: .asciz "init_allocation_failures=6 retained_allocations=0 error=-12\ninit_rejected_repetitions=64 retained_allocations=0 error=-22\nencode_rejected_repetitions=128 allocation_failures=2 retained_allocations=0\ndecode_rejected_repetitions=128 allocation_failures=1 retained_allocations=0\nother_live_allocation=preserved final_allocations=0 final_bytes=0"
.text
snapshot:
    mov rdi, [rip + heap_live]
    mov rsi, r13
    lea rdx, [rip + label]
    sub rsp, 8
    call test_equal
    mov rdi, [rip + heap_bytes]
    mov rsi, r14
    lea rdx, [rip + label]
    call test_equal
    add rsp, 8
    ret
init_fixture:
    lea rdi, [rip + bpe_fixture_data]
    mov rsi, [rip + bpe_fixture_length]
    jmp bpe_init
.globl main
main:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    mov edi, 64
    call heap_alloc
    test rax, rax
    jle .Lfailed
    mov r15, rax
    mov rdi, rax
    mov esi, 0xa5
    mov edx, 64
    call memset
    mov r13, [rip + heap_live]
    mov r14, [rip + heap_bytes]
    xor edi, edi
    xor esi, esi
    call bpe_fixture
    mov ebx, 1
.Linit_failures:
    mov rdi, rbx
    call heap_injection
    call init_fixture
    EXPECT -12, label
    call snapshot
    inc ebx
    cmp ebx, 6
    jbe .Linit_failures
    xor edi, edi
    call heap_injection
    xor edi, edi
    mov esi, 1
    call bpe_fixture
    mov ebx, 64
.Lbroken:
    call init_fixture
    EXPECT -22, label
    call snapshot
    dec ebx
    jnz .Lbroken
    xor edi, edi
    xor esi, esi
    call bpe_fixture
    call init_fixture
    test rax, rax
    jle .Lfailed
    mov r12, rax
    mov r13, [rip + heap_live]
    mov r14, [rip + heap_bytes]
    mov ebx, 128
.Lencode_invalid:
    mov rdi, r12
    lea rsi, [rip + invalid]
    mov edx, 1
    call bpe_encode
    EXPECT -22, label
    call snapshot
    dec ebx
    jnz .Lencode_invalid
    mov ebx, 1
.Lencode_alloc:
    mov rdi, rbx
    call heap_injection
    mov rdi, r12
    lea rsi, [rip + letter]
    mov edx, 1
    call bpe_encode
    EXPECT -12, label
    call snapshot
    inc ebx
    cmp ebx, 2
    jbe .Lencode_alloc
    mov edi, 1
    call heap_injection
    mov rdi, r12
    lea rsi, [rip + id65]
    mov edx, 1
    call bpe_decode
    EXPECT -12, label
    call snapshot
    xor edi, edi
    call heap_injection
    mov rdi, r12
    call bpe_destroy
    mov r13d, 1
    mov r14d, 64
    call snapshot
    mov edi, 1
    xor esi, esi
    call bpe_fixture
    call init_fixture
    test rax, rax
    jle .Lfailed
    mov r12, rax
    mov r13, [rip + heap_live]
    mov r14, [rip + heap_bytes]
    mov ebx, 128
.Ldecode_invalid:
    mov rdi, r12
    lea rsi, [rip + id256]
    mov edx, 1
    call bpe_decode
    EXPECT -22, label
    call snapshot
    dec ebx
    jnz .Ldecode_invalid
    mov rdi, r12
    call bpe_destroy
    mov r13d, 1
    mov r14d, 64
    call snapshot
    xor ebx, ebx
.Lsentinel:
    movzx eax, byte ptr [r15 + rbx]
    EXPECT 0xa5, label
    inc ebx
    cmp ebx, 64
    jb .Lsentinel
    mov rdi, r15
    call heap_free
    xor r13d, r13d
    xor r14d, r14d
    call snapshot
    lea rdi, [rip + report]
    call puts
    xor eax, eax
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Lfailed:
    mov rdi, rax
    mov esi, 1
    lea rdx, [rip + label]
    call test_fail
.section .note.GNU-stack,"",@progbits
