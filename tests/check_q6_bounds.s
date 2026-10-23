.include "tests/test.inc"
.section .rodata
s0: .asciz "mul.wide.u32 %a12,%r3,%r4;\ncvt.u64.u32 %a15,%r5;\nadd.u64 %a12,%a12,%a15;\ncvt.u64.u32 %a14,%r1;"
s1: .asciz "setp.ge.u64 %p1,%a12,%a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7,%a12;"
s2: .asciz "cvt.u64.u32 %a14,%r2;\nmov.u64 %a13,0;"
s3: .asciz "LOOP:\nsetp.ge.u64 %p2,%a13,%a16;\n@%p2 bra GROUP;\ncvt.u32.u64 %r10,%a13;"
s4: .asciz "add.u64 %a13,%a13,1;\nbra LOOP;"
old_row: .asciz "mad.lo.u32 %r6"
old_cursor: .asciz "add.u32 %r10, %r10, 32;"
patterns: .quad s0,1,s1,1,s2,1,s3,1,s4,1,old_row,0,old_cursor,0,0,0
file: .asciz "build/boundary.ptx"
report: .asciz "proof emitted_sequences=5 giant_allocations=0 GPU_launches=0"
.text
.globl main
main:
    sub rsp, 8
    lea rdi, [rip + ptx_emit_matvec_q6_k]
    call bounds_emit
    lea rdi, [rip + patterns]
    call bounds_patterns
    mov edi,1
    call bounds_arithmetic
    lea rdi, [rip + bounds_text]
    call strlen
    mov rdx, rax
    lea rdi, [rip + file]
    lea rsi, [rip + bounds_text]
    call test_write
    lea rdi, [rip + report]
    call puts
    xor eax, eax
    add rsp, 8
    ret
.section .note.GNU-stack,"",@progbits
