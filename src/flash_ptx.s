.intel_syntax noprefix
.globl flash_ptx_emit
.section .rodata
.Lhead: .asciz ".version 7.0\n.target sm_"
.Laddress: .asciz "\n.address_size 64\n"
.Lbody:
.incbin "src/flash_kernels.ptx"
.byte 0
.text
# flash_ptx_emit(output, sm) -> bytes, excluding the final NUL.
# The caller provides at least 65536 bytes.
flash_ptx_emit:
 push rbx
 push r12
 sub rsp, 8
 mov rbx, rdi
 mov r12d, esi
 lea rsi, [rip+.Lhead]
 call ptx_put
 mov rdi, rax
 mov esi, r12d
 call ptx_put_u32
 mov rdi, rax
 lea rsi, [rip+.Laddress]
 call ptx_put
 mov rdi, rax
 lea rsi, [rip+.Lbody]
 call ptx_put
 mov byte ptr [rax], 0
 sub rax, rbx
 add rsp, 8
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
