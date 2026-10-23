.include "tests/test.inc"
.section .rodata
key_tokens: .asciz "tokenizer.ggml.tokens"
key_merges: .asciz "tokenizer.ggml.merges"
key_types: .asciz "tokenizer.ggml.token_type"
broken_merge: .asciz "absent absent"
.bss
.globl bpe_fixture_data, bpe_fixture_length
bpe_fixture_data: .skip 16384
bpe_fixture_length: .skip 8
bad_token: .skip 8
bad_merge: .skip 8
.text
.globl fixture_string
# Append a NUL-terminated key/string; rdi is the destination cursor.
fixture_string:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov rdi, rsi
    call strlen
    mov r13, rax
    mov [rbx], rax
    lea rdi, [rbx + 8]
    mov rsi, r12
    mov rdx, r13
    call memcpy
    lea rax, [rbx + r13 + 8]
    pop r13
    pop r12
    pop rbx
    ret
.globl bpe_fixture
# bpe_fixture(bad token, bad merge) returns cursor/length in rax/rdx.
bpe_fixture:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    mov [rip + bad_token], rdi
    mov [rip + bad_merge], rsi
    lea r12, [rip + bpe_fixture_data]
    mov dword ptr [r12], 0x46554747
    mov dword ptr [r12 + 4], 3
    mov qword ptr [r12 + 8], 0
    mov qword ptr [r12 + 16], 3
    lea rdi, [r12 + 24]
    lea rsi, [rip + key_tokens]
    call fixture_string
    mov r12, rax
    mov dword ptr [r12], 9
    mov dword ptr [r12 + 4], 8
    mov rax, [rip + bad_token]
    add rax, 256
    mov [r12 + 8], rax
    add r12, 16
    xor ebx, ebx
    mov ebp, 256
.Ltoken:
    mov eax, ebx
    cmp ebx, 33
    jb .Lmapped
    cmp ebx, 126
    jbe .Lencode
    cmp ebx, 161
    jb .Lmapped
    cmp ebx, 172
    jbe .Lencode
    cmp ebx, 174
    jae .Lencode
.Lmapped:
    mov eax, ebp
    inc ebp
.Lencode:
    cmp eax, 128
    jae .Lutf8
    mov qword ptr [r12], 1
    mov [r12 + 8], al
    add r12, 9
    jmp .Ltoken_next
.Lutf8:
    mov qword ptr [r12], 2
    mov edx, eax
    shr eax, 6
    or eax, 0xc0
    and edx, 63
    or edx, 0x80
    mov [r12 + 8], al
    mov [r12 + 9], dl
    add r12, 10
.Ltoken_next:
    inc ebx
    cmp ebx, 256
    jb .Ltoken
    cmp qword ptr [rip + bad_token], 0
    je .Lmerges
    mov qword ptr [r12], 1
    mov byte ptr [r12 + 8], 255
    add r12, 9
.Lmerges:
    mov rdi, r12
    lea rsi, [rip + key_merges]
    call fixture_string
    mov r12, rax
    mov dword ptr [r12], 9
    mov dword ptr [r12 + 4], 8
    mov rax, [rip + bad_merge]
    mov [r12 + 8], rax
    add r12, 16
    test rax, rax
    jz .Ltypes
    mov rdi, r12
    lea rsi, [rip + broken_merge]
    call fixture_string
    mov r12, rax
.Ltypes:
    mov rdi, r12
    lea rsi, [rip + key_types]
    call fixture_string
    mov dword ptr [rax], 9
    mov dword ptr [rax + 4], 5
    mov rcx, [rip + bad_token]
    add rcx, 256
    mov [rax + 8], rcx
    lea rdi, [rax + 16]
    mov eax, 1
    rep stosd
    mov rax, rdi
    lea rdx, [rip + bpe_fixture_data]
    sub rdi, rdx
    mov [rip + bpe_fixture_length], rdi
    mov rdx, rdi
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
