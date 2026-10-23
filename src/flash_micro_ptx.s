.intel_syntax noprefix
.globl flash_micro_ptx_emit
.section .rodata
.Lmicro:
.incbin "src/persistent_barrier.ptx"
.incbin "src/flash_micro_kernels.ptx"
.byte 0
.text
flash_micro_ptx_emit:
 push rbx
 mov rbx, rdi
 call flash_ptx_emit
 lea rdi, [rbx+rax]
 lea rsi, [rip+.Lmicro]
 call ptx_put
 mov byte ptr [rax], 0
 sub rax, rbx
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
