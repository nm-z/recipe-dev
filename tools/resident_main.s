.intel_syntax noprefix
.text
.globl main
main:
 mov rax, rdi
 lea rdi, [rsi+8]
 lea rsi, [rax-1]
 jmp resident_main
.section .note.GNU-stack,"",@progbits
