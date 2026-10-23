.intel_syntax noprefix
.text
.globl token_ids_load
.type token_ids_load,@function
# Read an offline file of decimal token IDs, separated by commas or whitespace.
# Optional brackets match the existing fixture format. Returns status in rax,
# allocated u32 vector in rdx, and count in rcx. Caller frees the vector.
token_ids_load:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    call file_map
    test rax, rax
    jle .Lids_return
    mov r12, rax
    mov r13, rdx
    cmp rdx, 65536
    ja .Lids_invalid
    mov rdi, rdx
    shl rdi, 2
    add rdi, 4
    call heap_alloc
    test rax, rax
    js .Lids_unmap
    mov r14, rax
    xor r15d, r15d
    xor ebx, ebx
.Lids_next:
    cmp rbx, r13
    jae .Lids_finish
    movzx eax, byte ptr [r12+rbx]
    cmp eax, 32
    je .Lids_skip
    cmp eax, 9
    je .Lids_skip
    cmp eax, 10
    je .Lids_skip
    cmp eax, 13
    je .Lids_skip
    cmp eax, 44
    je .Lids_skip
    cmp eax, 91
    je .Lids_skip
    cmp eax, 93
    je .Lids_skip
    xor edx, edx
.Lids_number:
    sub eax, 48
    cmp eax, 9
    ja .Lids_bad_vector
    imul rdx, rdx, 10
    add rdx, rax
    mov eax, 0xffffffff
    cmp rdx, rax
    ja .Lids_bad_vector
    inc rbx
    cmp rbx, r13
    jae .Lids_store
    movzx eax, byte ptr [r12+rbx]
    cmp eax, 48
    jb .Lids_store
    cmp eax, 57
    jbe .Lids_number
.Lids_store:
    mov [r14+r15*4], edx
    inc r15
    jmp .Lids_next
.Lids_skip:
    inc rbx
    jmp .Lids_next
.Lids_finish:
    test r15, r15
    jz .Lids_bad_vector
    mov rdi, r12
    mov rsi, r13
    call file_unmap
    test eax, eax
    jnz .Lids_bad_unmapped
    mov rdx, r14
    mov rcx, r15
    xor eax, eax
    jmp .Lids_return
.Lids_bad_vector:
    mov rdi, r14
    call heap_free
.Lids_invalid:
    mov rax, -22
.Lids_unmap:
    mov [rsp], rax
    mov rdi, r12
    mov rsi, r13
    call file_unmap
    mov rax, [rsp]
    jmp .Lids_return
.Lids_bad_unmapped:
    mov [rsp], rax
    mov rdi, r14
    call heap_free
    mov rax, [rsp]
.Lids_return:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size token_ids_load,.-token_ids_load
.section .note.GNU-stack,"",@progbits
