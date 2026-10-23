.include "tests/test.inc"
.section .rodata
s0: .asciz "mul.wide.u32 %rd14, %r3, %r4;\ncvt.u64.u32 %rd15, %r5;\nadd.u64 %rd14, %rd14, %rd15;\nshr.u64 %rd14, %rd14, 5;\ncvt.u64.u32 %rd16, %r1;"
s1: .asciz "setp.ge.u64 %p1, %rd14, %rd16;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %rd14;"
s2: .asciz "setp.ge.u64 %p2, %rd17, %rd16;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r9, %rd17;"
s3: .asciz "mul.wide.u32 %rd17, %r8, 32;"
s4: .asciz "add.u64 %rd17, %rd17, 1;"
s5: .asciz "add.u64 %rd18, %rd18, 1024;"
s6: .asciz "mul.wide.u32 %rd14, %r1, %r2;\nshr.u64 %rd15, %rd14, 62;\nsetp.ne.u64 %p1, %rd15, 0;\n@%p1 bra DONE;"
patterns: .quad s0,1,s1,1,s2,1,s3,1,s4,1,s5,1,s6,1,0,0
file: .asciz "build/bounds-f32.ptx"
.text
.globl main
main:
    sub rsp, 8
    lea rdi, [rip + ptx_emit_matvec_f32]
    call bounds_emit
    lea rdi, [rip + patterns]
    call bounds_patterns
    xor edi, edi
    call bounds_arithmetic
    mov edi, 4
    call bounds_dense_span
    lea rdi, [rip + bounds_text]
    call strlen
    mov rdx, rax
    lea rdi, [rip + file]
    lea rsi, [rip + bounds_text]
    call test_write
    xor eax, eax
    add rsp, 8
    ret
.section .note.GNU-stack,"",@progbits
