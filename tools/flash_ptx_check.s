.intel_syntax noprefix
.include "src/flash_layout.inc"
.section .rodata
.Lopen_error: .asciz "FAIL engine_open CUDA=%d JIT=%s\n"
.Lmodel_error: .asciz "FAIL model_open\n"
.Lrow_error: .asciz "FAIL tensor=%s row status=%d\n"
.Lrow_ok: .asciz "ROW tensor=%s type=%u width=%lu first=%g\n"
.Lpass: .asciz "PASS rows=%lu ranks=%lu tensors=%lu\n"
.Lusage: .asciz "usage: flash-ptx-check SOCKET\n"
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 56
 cmp edi, 2
 jne .Lbad_usage
 mov rdi, [rsi+8]
 call flash_model_open
 test rax, rax
 jz .Lmodel_fail
 mov r12, rax
 mov rdi, rax
 call flash_engine_open
 test rax, rax
 jz .Lengine_fail
 mov r13, rax
 mov r14, [r12+FM_TENSORS]
 mov r15, [r12+FM_NTENSORS]
 xor ebp, ebp
 mov edi, 1024*1024
 call malloc@PLT
 mov rbx, rax
.Lrow_loop:
 mov rdi, r13
 mov rsi, r14
 xor edx, edx
 xor ecx, ecx
 mov r8, rbx
 call flash_row
 test eax, eax
 jnz .Lrow_fail
 cmp rbp, 30
 jae .Lno_print
 mov esi, [r14+FT_TYPE]
 mov edx, esi
 mov rsi, [r14+FT_NAME]
 mov rcx, [r14+FT_DIMS]
 movss xmm0, [rbx]
 cvtss2sd xmm0, xmm0
 lea rdi, [rip+.Lrow_ok]
 mov eax, 1
 call printf@PLT
.Lno_print:
 inc rbp
 add r14, FT_SIZE
 dec r15
 jnz .Lrow_loop
 lea rdi, [rip+.Lpass]
 mov rsi, rbp
 mov rdx, [r12+FM_RANKS]
 mov rcx, [r12+FM_NTENSORS]
 xor eax, eax
 call printf@PLT
 xor r15d, r15d
 jmp .Lcleanup
.Lrow_fail:
 mov edx, eax
 mov rsi, [r14+FT_NAME]
 lea rdi, [rip+.Lrow_error]
 xor eax, eax
 call printf@PLT
 mov r15d, 1
.Lcleanup:
 mov rdi, rbx
 call free@PLT
 mov rdi, r13
 call flash_engine_close
 mov rdi, r12
 call flash_model_close
 mov eax, r15d
 jmp .Lreturn
.Lengine_fail:
 mov rdi, r12
 call flash_model_close
 lea rdi, [rip+.Lopen_error]
 mov esi, [rip+flash_engine_last_error]
 lea rdx, [rip+flash_engine_jit_log]
 xor eax, eax
 call printf@PLT
 mov eax, 1
 jmp .Lreturn
.Lmodel_fail:
 lea rdi, [rip+.Lmodel_error]
 xor eax, eax
 call printf@PLT
 mov eax, 1
 jmp .Lreturn
.Lbad_usage:
 lea rdi, [rip+.Lusage]
 xor eax, eax
 call printf@PLT
 mov eax, 1
.Lreturn:
 add rsp, 56
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
