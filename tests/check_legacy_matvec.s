.include "tests/test.inc"
.section .rodata
label: .asciz "Legacy add/F32/Q8 matvec"
report: .asciz "legacy_add_mismatches=0 f32_rows=1024 q8_rows=1024 cols=4096 matvec_mismatches=0"
.text
.globl main
main:
    sub rsp, 8
    call cuda_check_add
    ZERO label
    call cuda_identity_report
    xor edi, edi
    call cuda_check_matvec
    ZERO label
    mov edi, 1
    call cuda_check_matvec
    ZERO label
    lea rdi, [rip + report]
    call puts
    xor eax, eax
    add rsp, 8
    ret
.section .note.GNU-stack,"",@progbits
