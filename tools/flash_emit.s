.intel_syntax noprefix
.section .rodata
.Lmode: .asciz "wb"
.Lusage: .asciz "usage: flash-emit OUTPUT.ptx [SM]\n"
.Lpass: .asciz "EMITTED bytes=%lu target=sm_%u\n"
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 sub rsp, 8
 mov r12, rsi
 mov ebp, 52
 cmp edi, 2
 je .Lallocate
 cmp edi, 3
 jne .Lusage_fail
 mov rdi, [rsi+16]
 xor esi, esi
 mov edx, 10
 call strtoul@PLT
 cmp rax, 30
 jb .Lusage_fail
 cmp rax, 99
 ja .Lusage_fail
 mov ebp, eax
.Lallocate:
 call flash_ptx_required_bytes
 mov rdi,rax
 call malloc@PLT
 test rax, rax
 jz .Lfail
 mov rbx, rax
 mov rdi, rax
 mov esi, ebp
 call flash_ptx_emit
 mov r13, rax
 mov rdi, [r12+8]
 lea rsi, [rip+.Lmode]
 call fopen@PLT
 test rax, rax
 jz .Lfree_fail
 mov [rsp], rax
 mov rdi, rbx
 mov esi, 1
 mov rdx, r13
 mov rcx, rax
 call fwrite@PLT
 cmp rax, r13
 jne .Lclose_fail
 mov rdi, [rsp]
 call fclose@PLT
 test eax, eax
 jnz .Lfree_fail
 mov rdi, rbx
 call free@PLT
 lea rdi, [rip+.Lpass]
 mov rsi, r13
 mov edx, ebp
 xor eax, eax
 call printf@PLT
 xor eax, eax
 jmp .Lreturn
.Lclose_fail:
 mov rdi, [rsp]
 call fclose@PLT
.Lfree_fail:
 mov rdi, rbx
 call free@PLT
.Lfail:
 mov eax, 1
 jmp .Lreturn
.Lusage_fail:
 lea rdi, [rip+.Lusage]
 xor eax, eax
 call printf@PLT
 mov eax, 1
.Lreturn:
 add rsp, 8
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
