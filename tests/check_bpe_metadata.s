.include "tests/test.inc"
.section .rodata
bos_flag: .asciz "tokenizer.ggml.add_bos_token"
eos_flag: .asciz "tokenizer.ggml.add_eos_token"
bos_id: .asciz "tokenizer.ggml.bos_token_id"
eos_id: .asciz "tokenizer.ggml.eos_token_id"
flag_names: .quad bos_flag,eos_flag
id_names: .quad bos_id,eos_id
widths: .byte 1,1,2,2,4,4,4,1,0,0,8,8,8
letter: .ascii "A"
label: .asciz "BPE metadata type/range/ownership"
report: .asciz "metadata_negative_cases=64 metadata_positive_cases=24 final_allocations=0"
# Records: flag type, flag value, ID type, ID value, array count, expected IDs.
cases:
.quad 7,1,-1,0,0,0
.quad 7,0,-1,0,0,1
.quad 7,1,0,7,0,2
.quad 7,1,1,7,0,2
.quad 7,1,2,7,0,2
.quad 7,1,3,7,0,2
.quad 7,1,4,7,0,2
.quad 7,1,5,7,0,2
.quad 7,1,10,7,0,2
.quad 7,1,11,7,0,2
.quad 7,1,4,0,0,2
.quad 7,1,4,255,0,2
.quad -1,0,1,-1,0,0
.quad -1,0,3,-1,0,0
.quad -1,0,5,-1,0,0
.quad -1,0,11,-1,0,0
.quad 7,0,2,256,0,0
.quad 7,1,2,256,0,0
.quad 7,0,3,256,0,0
.quad 7,1,3,256,0,0
.quad 7,0,4,256,0,0
.quad 7,1,4,256,0,0
.quad 7,0,5,256,0,0
.quad 7,1,5,256,0,0
.quad 7,0,10,256,0,0
.quad 7,1,10,256,0,0
.quad 7,0,11,256,0,0
.quad 7,1,11,256,0,0
.quad -1,0,10,4294967296,0,0
.quad -1,0,11,4294967296,0,0
.quad -1,0,6,0x40e00000,0,0
.quad -1,0,7,1,0,0
.quad -1,0,8,7,0,0
.quad -1,0,9,7,0,0
.quad -1,0,9,7,1,0
.quad -1,0,9,7,2,0
.quad -1,0,12,0x401c000000000000,0,0
.quad 4,1,4,7,0,0
.quad 6,0x3f800000,4,7,0,0
.quad 8,1,4,7,0,0
.quad 9,1,4,7,1,0
.quad 7,2,4,7,0,0
.quad 7,255,4,7,0,0
cases_end:
.bss
cursor: .skip 8
expected_count: .skip 8
expected_id: .skip 8
extra_count: .skip 8
.text
# Append key/type/payload. String and array payloads are constructed explicitly.
append_entry:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov rbp, rcx
    mov rbx, r8
    cmp r13, -1
    je .Lappend_return
    mov rdi, [rip + cursor]
    mov rsi, r12
    call fixture_string
    mov [rax], r13d
    add rax, 4
    cmp r13, 8
    je .Lstring
    cmp r13, 9
    je .Larray
    lea rdx, [rip + widths]
    movzx ecx, byte ptr [rdx + r13]
    mov rdx, r14
.Lscalar_byte:
    mov [rax], dl
    shr rdx, 8
    inc rax
    loop .Lscalar_byte
    jmp .Lappended
.Lstring:
    mov qword ptr [rax], 1
    add r14b, '0'
    mov [rax + 8], r14b
    add rax, 9
    jmp .Lappended
.Larray:
    mov edx, 4
    test rbx, rbx
    jz .Larray_type
    mov edx, 7
.Larray_type:
    mov [rax], edx
    mov [rax + 4], rbp
    add rax, 12
    mov rcx, rbp
    test rcx, rcx
    jz .Lappended
.Larray_value:
    test rbx, rbx
    jnz .Larray_bool
    mov [rax], r14d
    inc r14d
    add rax, 4
    jmp .Larray_next
.Larray_bool:
    mov [rax], r14b
    inc rax
.Larray_next:
    loop .Larray_value
.Lappended:
    mov [rip + cursor], rax
    inc qword ptr [rip + extra_count]
.Lappend_return:
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
run_case:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    xor edi, edi
    xor esi, esi
    call bpe_fixture
    mov [rip + cursor], rax
    mov qword ptr [rip + extra_count], 0
    mov rax, [rbx + 40]
    mov [rip + expected_count], rax
    mov rax, [rbx + 24]
    mov [rip + expected_id], rax
    lea rax, [rip + flag_names]
    mov rdi, [rax + r12 * 8]
    mov rsi, [rbx]
    mov rdx, [rbx + 8]
    mov ecx, 1
    mov r8d, 1
    call append_entry
    lea rax, [rip + id_names]
    mov rdi, [rax + r12 * 8]
    mov rsi, [rbx + 16]
    mov rdx, [rbx + 24]
    mov rcx, [rbx + 32]
    xor r8d, r8d
    call append_entry
    call check_case
    pop r13
    pop r12
    pop rbx
    ret
check_case:
    push rbx
    push r13
    sub rsp, 8
    mov rax, [rip + extra_count]
    add rax, 3
    mov [rip + bpe_fixture_data + 16], rax
    mov rsi, [rip + cursor]
    lea rdi, [rip + bpe_fixture_data]
    sub rsi, rdi
    call bpe_init
    cmp qword ptr [rip + expected_count], 0
    jne .Lvalid
    EXPECT -22, label
    jmp .Lno_live
.Lvalid:
    test rax, rax
    jle .Lmetadata_fail
    mov rbx, rax
    mov rdi, rbx
    lea rsi, [rip + letter]
    mov edx, 1
    call bpe_encode
    test rax, rax
    jle .Lmetadata_fail
    mov r13, rax
    mov rdi, rdx
    mov rsi, [rip + expected_count]
    lea rdx, [rip + label]
    call test_equal
    mov eax, [r13]
    cmp qword ptr [rip + expected_count], 1
    jne .Lpair
    EXPECT 65, label
    jmp .Lfree_valid
.Lpair:
    test r12, r12
    jnz .Leos_pair
    mov rdi, rax
    mov rsi, [rip + expected_id]
    lea rdx, [rip + label]
    call test_equal
    mov eax, [r13 + 4]
    EXPECT 65, label
    jmp .Lfree_valid
.Leos_pair:
    EXPECT 65, label
    mov edi, [r13 + 4]
    mov rsi, [rip + expected_id]
    lea rdx, [rip + label]
    call test_equal
.Lfree_valid:
    mov rdi, r13
    call heap_free
    mov rdi, rbx
    call bpe_destroy
.Lno_live:
    mov rax, [rip + heap_live]
    ZERO label
    mov rax, [rip + heap_bytes]
    ZERO label
    add rsp, 8
    pop r13
    pop rbx
    ret
.Lmetadata_fail:
    mov rdi, rax
    mov esi, 1
    lea rdx, [rip + label]
    call test_fail
.globl main
main:
    push rbx
    push r12
    push r13
    xor edi, edi
    xor esi, esi
    call bpe_fixture
    mov [rip + cursor], rax
    mov qword ptr [rip + extra_count], 0
    mov qword ptr [rip + expected_count], 1
    call check_case
    xor r12d, r12d
.Lflag:
    lea r13, [rip + cases]
.Lrecord:
    mov rdi, r13
    mov rsi, r12
    call run_case
    add r13, 48
    lea rax, [rip + cases_end]
    cmp r13, rax
    jb .Lrecord
    inc r12
    cmp r12, 2
    jb .Lflag
    xor edi, edi
    xor esi, esi
    call bpe_fixture
    mov [rip + cursor], rax
    mov qword ptr [rip + extra_count], 0
    lea rdi, [rip + bos_flag]
    mov esi, 7
    mov edx, 1
    xor ecx, ecx
    xor r8d, r8d
    call append_entry
    lea rdi, [rip + eos_flag]
    mov esi, 7
    mov edx, 1
    call append_entry
    lea rdi, [rip + bos_id]
    mov esi, 4
    xor edx, edx
    call append_entry
    lea rdi, [rip + eos_id]
    mov esi, 4
    mov edx, 255
    call append_entry
    mov rax, [rip + extra_count]
    add rax, 3
    mov [rip + bpe_fixture_data + 16], rax
    lea rdi, [rip + bpe_fixture_data]
    mov rsi, [rip + cursor]
    sub rsi, rdi
    call bpe_init
    test rax, rax
    jle .Lmetadata_fail
    mov rbx, rax
    mov rdi, rax
    lea rsi, [rip + letter]
    mov edx, 1
    call bpe_encode
    mov r13, rax
    mov rax, rdx
    EXPECT 3, label
    mov eax, [r13]
    ZERO label
    mov eax, [r13 + 4]
    EXPECT 65, label
    mov eax, [r13 + 8]
    EXPECT 255, label
    mov rdi, r13
    call heap_free
    mov rdi, rbx
    call bpe_destroy
    mov rax, [rip + heap_live]
    ZERO label
    lea rdi, [rip + report]
    call puts
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
