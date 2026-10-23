.include "tests/test.inc"
.section .rodata
library_name: .asciz "libcuda.so.1"
uuid_symbol: .asciz "cuDeviceGetUuid"
name_symbol: .asciz "cuDeviceGetName"
driver_symbol: .asciz "cuDriverGetVersion"
expected_env: .asciz "EXPECTED_GPU_UUID"
prefix: .asciz "GPU-"
hex: .ascii "0123456789abcdef"
label: .asciz "CUDA device identity"
report: .asciz "visible_ordinal=0 device_name=%s uuid=%s driver_api=%d\n"
.bss
uuid: .skip 16
uuid_text: .skip 33
device_name: .skip 128
driver: .skip 4
.text
.globl cuda_identity_report
cuda_identity_report:
    push rbx
    push r12
    push r13
    lea rdi, [rip + library_name]
    mov esi, 2
    call dlopen
    test rax, rax
    jz .Lidentity_fail
    mov rbx, rax
    mov rdi, rbx
    lea rsi, [rip + uuid_symbol]
    call dlsym
    test rax, rax
    jz .Lidentity_fail
    lea rdi, [rip + uuid]
    xor esi, esi
    call rax
    ZERO label
    mov rdi, rbx
    lea rsi, [rip + name_symbol]
    call dlsym
    test rax, rax
    jz .Lidentity_fail
    lea rdi, [rip + device_name]
    mov esi, 128
    xor edx, edx
    call rax
    ZERO label
    mov rdi, rbx
    lea rsi, [rip + driver_symbol]
    call dlsym
    test rax, rax
    jz .Lidentity_fail
    lea rdi, [rip + driver]
    call rax
    ZERO label
    lea r8, [rip + hex]
    lea r9, [rip + uuid]
    lea r10, [rip + uuid_text]
    xor ecx, ecx
.Lhex:
    movzx eax, byte ptr [r9 + rcx]
    mov edx, eax
    shr eax, 4
    and edx, 15
    mov al, [r8 + rax]
    mov dl, [r8 + rdx]
    mov [r10 + rcx * 2], al
    mov [r10 + rcx * 2 + 1], dl
    inc rcx
    cmp rcx, 16
    jb .Lhex
    lea rdi, [rip + report]
    lea rsi, [rip + device_name]
    lea rdx, [rip + uuid_text]
    mov ecx, [rip + driver]
    xor eax, eax
    call printf
    lea rdi, [rip + expected_env]
    call getenv
    test rax, rax
    jz .Lclose
    mov r12, rax
    mov rdi, rax
    lea rsi, [rip + prefix]
    mov edx, 4
    call strncmp
    test eax, eax
    jnz .Lnormalize
    add r12, 4
.Lnormalize:
    lea r13, [rip + uuid_text]
.Lcompare:
    movzx eax, byte ptr [r12]
    inc r12
    cmp al, '-'
    je .Lcompare
    cmp al, 'A'
    jb .Llower
    cmp al, 'F'
    ja .Llower
    add al, 32
.Llower:
    cmp al, [r13]
    jne .Lidentity_fail
    inc r13
    test al, al
    jnz .Lcompare
.Lclose:
    mov rdi, rbx
    call dlclose
    ZERO label
    pop r13
    pop r12
    pop rbx
    ret
.Lidentity_fail:
    mov edi, 1
    xor esi, esi
    lea rdx, [rip + label]
    call test_fail
.section .note.GNU-stack,"",@progbits
