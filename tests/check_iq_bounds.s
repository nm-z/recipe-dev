.include "tests/test.inc"
.section .rodata
row: .asciz "mul.wide.u32 %a16, %r3, %r4;\ncvt.u64.u32 %a19, %r5;\nadd.u64 %a16, %a16, %a19;\nshr.u64 %a16, %a16, 5;\ncvt.u64.u32 %a18, %r1;"
guard: .asciz "setp.ge.u64 %p1, %a16, %a18;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a16;"
cursor: .asciz "cvt.u64.u32 %a17, %r8;\ncvt.u64.u32 %a18, %r2;"
loop_guard: .asciz "LOOP:\nsetp.ge.u64 %p2, %a17, %a18;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r10, %a17;"
step: .asciz "add.u64 %a17, %a17, 32;\nbra LOOP;"
old_row: .asciz "mad.lo.u32 %r6"
old_step: .asciz "add.u32 %r10, %r10, 32;"
patterns: .quad row,1,guard,1,cursor,1,loop_guard,1,step,1,old_row,0,old_step,0,0,0
iq2_row: .asciz "mul.wide.u32 %a16,%r3,%r4;\ncvt.u64.u32 %a19,%r5;\nadd.u64 %a16,%a16,%a19;\ncvt.u64.u32 %a18,%r1;"
iq2_guard: .asciz "setp.ge.u64 %p1,%a16,%a18;\n@%p1 bra DONE;\ncvt.u32.u64 %r7,%a16;"
iq2_cursor: .asciz "cvt.u64.u32 %a18,%r2;\nmov.u64 %a17,0;"
iq2_loop: .asciz "LOOP:\nsetp.ge.u64 %p2,%a17,%a15;\n@%p2 bra SUBGROUP;"
iq2_step: .asciz "add.u64 %a17,%a17,1;\nbra LOOP;"
iq2_patterns: .quad iq2_row,1,iq2_guard,1,iq2_cursor,1,iq2_loop,1,iq2_step,1,old_row,0,old_step,0,0,0
emitters: .quad ptx_emit_matvec_iq1_s,ptx_emit_matvec_iq2_xxs,ptx_emit_matvec_iq4_nl
blocks: .quad 256,256,32
bytes: .quad 50,66,18
report: .asciz "formats=iq1,iq2,iq4 max_packed_extents=PASS wide_index_guards=PASS GPU_launches=0"
label: .asciz "packed extent overflows"
.text
.globl main
main:
 push rbx
 push r12
 sub rsp,8
 xor ebx,ebx
.Lformat:
 lea rax,[rip+emitters]
 mov rdi,[rax+rbx*8]
 call bounds_emit
 lea rdi,[rip+patterns]
 cmp ebx,1
 jne 1f
 lea rdi,[rip+iq2_patterns]
1:
 call bounds_patterns
 xor edi,edi
 cmp ebx,1
 jne 2f
 mov edi,1
2:
 call bounds_arithmetic
 # Ceil(UINT32_MAX/block)*bytes is representable in u32 for every format.
 mov eax,0xffffffff
 lea rcx,[rip+blocks]
 mov rcx,[rcx+rbx*8]
 add rax,rcx
 dec rax
 xor edx,edx
 div rcx
 lea rcx,[rip+bytes]
 mul qword ptr [rcx+rbx*8]
 test rdx,rdx
 jnz .Lbad
 mov ecx,0xffffffff
 cmp rax,rcx
 ja .Lbad
 mov r12,rax
 mul rcx
 test rdx,rdx
 jnz .Lbad
 # The final byte of the final row must equal the total extent minus one.
 mov rsi,rax
 dec rsi
 mov eax,0xfffffffe
 mul r12
 test rdx,rdx
 jnz .Lbad
 add rax,r12
 jc .Lbad
 dec rax
 cmp rax,rsi
 jne .Lbad
 inc ebx
 cmp ebx,3
 jb .Lformat
 lea rdi,[rip+report]
 call puts
 xor eax,eax
 jmp .Ldone
.Lbad:
 lea rdi,[rip+label]
 call test_fail
 mov eax,1
.Ldone:
 add rsp,8
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
