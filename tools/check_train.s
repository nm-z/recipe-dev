.intel_syntax noprefix
.text
.globl main
main:
 mov eax,edi
 lea rdi,[rsi+8]
 lea esi,[eax-1]
 jmp train_check
.section .note.GNU-stack,"",@progbits
