.include "tests/test.inc"
.section .rodata
q8_row: .asciz "mul.wide.u32 %rd14, %r3, %r4;\ncvt.u64.u32 %rd15, %r5;\nadd.u64 %rd14, %rd14, %rd15;\ncvt.u64.u32 %rd16, %r1;"
q8_guard: .asciz "setp.ge.u64 %p1, %rd14, %rd16;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %rd14;"
q4_row: .asciz "mul.wide.u32 %a12, %r3, %r4;\ncvt.u64.u32 %a15, %r5;\nadd.u64 %a12, %a12, %a15;\ncvt.u64.u32 %a14, %r1;"
q4_guard: .asciz "setp.ge.u64 %p1, %a12, %a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a12;"
fma: .asciz "fma.rn.f32"
shuffle: .asciz "shfl.sync"
q8_span: .asciz "mul.hi.u64 %rd17, %rd16, %rd15;\nsetp.ne.u64 %p1, %rd17, 0;\n@%p1 bra DONE;"
q8_step: .asciz "add.u64 %rd18, %rd18, 1;"
q4_block: .asciz "setp.ge.u32 %p2, %r9, %r8;\n@%p2 bra STORE;"
q4_group: .asciz "setp.lt.u32 %p2, %r11, 8;"
q8_patterns: .quad q8_row,1,q8_guard,1,fma,32,shuffle,0,q8_span,1,q8_step,1,0,0
q4_patterns: .quad q4_row,1,q4_guard,1,fma,32,shuffle,0,q4_block,1,q4_group,1,0,0
report: .asciz "formats=q8,q4 rows_per_thread=1 giant_allocations=0 gpu_launches=0"
.text
.globl main
main:
    sub rsp, 8
    lea rdi, [rip + ptx_emit_matvec_q8_0]
    call bounds_emit
    lea rdi, [rip + q8_patterns]
    call bounds_patterns
    mov edi, 1
    call bounds_arithmetic
    lea rdi, [rip + ptx_emit_matvec_q4_k]
    call bounds_emit
    lea rdi, [rip + q4_patterns]
    call bounds_patterns
    mov edi, 1
    call bounds_arithmetic
    lea rdi, [rip + report]
    call puts
    xor eax, eax
    add rsp, 8
    ret
.section .note.GNU-stack,"",@progbits
