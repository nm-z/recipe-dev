.intel_syntax noprefix
.macro EXPECT value, label
    mov rdi, rax
    mov rsi, \value
    lea rdx, [rip + \label]
    call test_equal
.endm
.macro ZERO label
    EXPECT 0, \label
.endm
