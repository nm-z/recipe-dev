.intel_syntax noprefix
.section .rodata
fail_format: .asciz "FAIL %s actual=%ld expected=%ld\n"
read_mode: .asciz "rb"
write_mode: .asciz "wb"
io_error: .asciz "file I/O"
.text
.globl test_equal
test_equal:
    cmp rdi, rsi
    jne test_fail
    ret
.globl test_fail
test_fail:
    sub rsp, 8
    mov rcx, rsi
    mov rsi, rdx
    mov rdx, rdi
    lea rdi, [rip + fail_format]
    xor eax, eax
    call printf
    mov edi, 1
    call exit
.globl test_load
# test_load(path) -> pointer in rax, byte length in rdx.
test_load:
    push rbx
    push r12
    push r13
    lea rsi, [rip + read_mode]
    call fopen
    test rax, rax
    jz .Lio_fail
    mov rbx, rax
    mov rdi, rax
    xor esi, esi
    mov edx, 2
    call fseek
    test eax, eax
    jnz .Lio_fail
    mov rdi, rbx
    call ftell
    test rax, rax
    js .Lio_fail
    mov r12, rax
    mov rdi, rbx
    call rewind
    lea rdi, [r12 + 1]
    call malloc
    test rax, rax
    jz .Lio_fail
    mov r13, rax
    mov rdi, rax
    mov esi, 1
    mov rdx, r12
    mov rcx, rbx
    call fread
    cmp rax, r12
    jne .Lio_fail
    mov byte ptr [r13 + r12], 0
    mov rdi, rbx
    call fclose
    test eax, eax
    jnz .Lio_fail
    mov rax, r13
    mov rdx, r12
    pop r13
    pop r12
    pop rbx
    ret
.globl test_write
# test_write(path, pointer, bytes) -> status. Writes the exact byte count.
test_write:
    push rbx
    push r12
    push r13
    mov r12, rsi
    mov r13, rdx
    lea rsi, [rip + write_mode]
    call fopen
    test rax, rax
    jz .Lio_fail
    mov rbx, rax
    mov rdi, r12
    mov esi, 1
    mov rdx, r13
    mov rcx, rbx
    call fwrite
    cmp rax, r13
    jne .Lio_fail
    mov rdi, rbx
    call fclose
    test eax, eax
    jnz .Lio_fail
    pop r13
    pop r12
    pop rbx
    ret
.Lio_fail:
    mov rdi, -1
    xor esi, esi
    lea rdx, [rip + io_error]
    call test_fail
.globl test_contains
# test_contains(text, needle, expected occurrence count).
test_contains:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    xor r14d, r14d
.Lcontains_loop:
    mov rdi, rbx
    mov rsi, r12
    call strstr
    test rax, rax
    jz .Lcontains_end
    lea rbx, [rax + 1]
    inc r14
    jmp .Lcontains_loop
.Lcontains_end:
    mov rdi, r14
    mov rsi, r13
    mov rdx, r12
    call test_equal
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
