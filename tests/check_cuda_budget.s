.include "tests/test.inc"
.section .rodata
limited_uuid: .byte 0xc7,0x67,0xd2,0x50,0x44,0x54,0xd1,0x81,0xd6,0x48,0x87,0x06,0xb5,0xf2,0xfb,0x64
ordinals: .long 0,4,7
cases:
.quad 6186598336,64,0
.quad 6186598336,65,2
.quad 6186598400,1,2
.quad 6186598401,1,2
.quad 0,6186598400,0
.quad 0,-1,2
label: .asciz "CUDA budget status/pointer/driver call count"
report: .asciz "budget_cases=18 remapped_ordinals=3 unlisted_uuid_delegated=1 context_error_propagated=1 rejected_driver_allocations=0 gpu_calls=0"
.data
limited: .long 1
.bss
used: .skip 8
ordinal: .skip 4
context_status: .skip 4
calls: .skip 8
pointer: .skip 8
.text
fake_context:
    mov eax, [rip + ordinal]
    mov [rdi], eax
    mov eax, [rip + context_status]
    ret
fake_uuid:
    cmp esi, [rip + ordinal]
    jne .Lbad_uuid
    pxor xmm0, xmm0
    cmp dword ptr [rip + limited], 0
    je .Luuid_store
    movdqu xmm0, [rip + limited_uuid]
.Luuid_store:
    movdqu [rdi], xmm0
    xor eax, eax
    ret
.Lbad_uuid:
    mov eax, -1
    ret
fake_memory:
    mov rax, 8589934592
    mov [rsi], rax
    sub rax, [rip + used]
    mov [rdi], rax
    xor eax, eax
    ret
fake_allocate:
    inc qword ptr [rip + calls]
    mov qword ptr [rdi], 0x12340000
    xor eax, eax
    ret
.globl main
main:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    lea rax, [rip + fake_allocate]
    mov [rip + cu + 48], rax
    lea rax, [rip + fake_context]
    mov [rip + cu + 112], rax
    lea rax, [rip + fake_uuid]
    mov [rip + cu + 120], rax
    lea rax, [rip + fake_memory]
    mov [rip + cu + 128], rax
    xor r12d, r12d
.Lordinal:
    lea rax, [rip + ordinals]
    mov eax, [rax + r12 * 4]
    mov [rip + ordinal], eax
    lea rbx, [rip + cases]
    mov r13d, 6
.Lcase:
    mov rax, [rbx]
    mov [rip + used], rax
    mov r14, [rip + calls]
    mov qword ptr [rip + pointer], 1
    lea rdi, [rip + pointer]
    mov rsi, [rbx + 8]
    call cuda_alloc
    mov rdi, rax
    mov rsi, [rbx + 16]
    lea rdx, [rip + label]
    call test_equal
    mov rax, [rip + calls]
    sub rax, r14
    xor esi, esi
    cmp qword ptr [rbx + 16], 0
    sete sil
    mov rdi, rax
    lea rdx, [rip + label]
    call test_equal
    xor esi, esi
    cmp qword ptr [rbx + 16], 0
    jne .Lpointer_check
    mov esi, 0x12340000
.Lpointer_check:
    mov rdi, [rip + pointer]
    lea rdx, [rip + label]
    call test_equal
    add rbx, 24
    dec r13
    jnz .Lcase
    inc r12
    cmp r12, 3
    jb .Lordinal
    mov dword ptr [rip + limited], 0
    lea rdi, [rip + pointer]
    mov esi, 64
    call cuda_alloc
    ZERO label
    mov rax, [rip + pointer]
    EXPECT 0x12340000, label
    mov dword ptr [rip + context_status], 201
    mov r14, [rip + calls]
    lea rdi, [rip + pointer]
    mov esi, 64
    call cuda_alloc
    EXPECT 201, label
    mov rax, [rip + pointer]
    ZERO label
    mov rax, [rip + calls]
    sub rax, r14
    ZERO label
    lea rdi, [rip + report]
    call puts
    xor eax, eax
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
