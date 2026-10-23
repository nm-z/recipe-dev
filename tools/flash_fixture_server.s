.intel_syntax noprefix
.include "src/flash_native.inc"
.text
.globl main
# Private small-fixture server uses the same planner and loader as production.
main:
 FN_ENTER 0
 cmp edi, 3
 jne 1f
 mov r12, [rsi+8]
 lea rdi, [rsi+16]
 mov esi, 1
 xor edx, edx
 call flash_plan
 mov rbx, rax
 test rax, rax
 jz 1f
 mov rdi, rbx
 mov rsi, r12
 mov edx, 1
 call flash_serve
 mov r13d, eax
 mov rdi, rbx
 call flash_model_close
 or eax, r13d
 test eax, eax
 setne al
 movzx eax, al
 jmp 2f
1:
 mov eax, 1
2:
 FN_LEAVE 0
.section .note.GNU-stack,"",@progbits
