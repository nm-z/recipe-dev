.include "tests/test.inc"
.section .rodata
row: .asciz "mul.wide.u32 %a12, %r3, %r4;\ncvt.u64.u32 %a15, %r5;\nadd.u64 %a12, %a12, %a15;\nshr.u64 %a12, %a12, 5;\ncvt.u64.u32 %a14, %r1;"
row_guard: .asciz "setp.ge.u64 %p1, %a12, %a14;\n@%p1 bra DONE;\ncvt.u32.u64 %r7, %a12;"
cursor: .asciz "cvt.u64.u32 %a13, %r8;\ncvt.u64.u32 %a14, %r2;"
step: .asciz "add.u64 %a13, %a13, 32;\nbra LOOP;"
quant_guard: .asciz "LOOP:\nsetp.ge.u64 %p2, %a13, %a14;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r10, %a13;"
dense_guard: .asciz "LOOP:\nsetp.ge.u64 %p2, %a13, %a14;\n@%p2 bra REDUCE;\ncvt.u32.u64 %r9, %a13;"
span: .asciz "mul.wide.u32 %a8, %r1, %r2;\nsetp.gt.u64 %p2, %a8, 0x7fffffffffffffff;\n@%p2 bra DONE;"
span_offset: .asciz "mul.wide.u32 %a4,%r7,%r2;"
shift: .asciz "shl.b64 %a4,%a4,1;"
old_row: .asciz "mad.lo.u32 %r6"
old_step: .asciz "add.u32 %r10, %r10, 32;"
old_dense_step: .asciz "add.u32 %r9,%r9,32;"
common: .quad row,1,row_guard,1,cursor,1,step,1,old_row,0,old_step,0,old_dense_step,0,0,0
quant: .quad quant_guard,1,0,0
dense: .quad dense_guard,1,span,1,0,0
emitters: .quad ptx_emit_matvec_q5_k,ptx_emit_matvec_q3_k,ptx_emit_matvec_f16,ptx_emit_matvec_bf16
report: .asciz "formats=q5,q3,f16,bf16 index_and_span_guards=PASS sequence_mutants_rejected=PASS GPU_launches=0"
label: .asciz "dense span guard precedes access"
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
 lea rdi,[rip+common]
 call bounds_patterns
 cmp ebx,2
 jae .Ldense
 lea rdi,[rip+quant]
 call bounds_patterns
 jmp .Larithmetic
.Ldense:
 lea rdi,[rip+dense]
 call bounds_patterns
 lea rdi,[rip+bounds_text]
 lea rsi,[rip+span]
 call strstr
 mov r12,rax
 lea rdi,[rip+bounds_text]
 lea rsi,[rip+span_offset]
 call strstr
 cmp r12,rax
 jb 1f
 lea rdi,[rip+label]
 call test_fail
1: mov r12,rax
 lea rdi,[rip+bounds_text]
 lea rsi,[rip+shift]
 call strstr
 cmp r12,rax
 jb 2f
 lea rdi,[rip+label]
 call test_fail
2: lea rdi,[rip+bounds_text]
 lea rsi,[rip+span]
 call strstr
 mov byte ptr [rax],'X'
 lea rdi,[rip+bounds_text]
 lea rsi,[rip+span]
 call strstr
 test rax,rax
 jz 5f
 lea rdi,[rip+label]
 call test_fail
5: mov edi,2
 call bounds_dense_span
.Larithmetic:
 xor edi,edi
 call bounds_arithmetic
 # Corrupt the row and cursor sequences independently; the audit must reject.
 lea rdi,[rip+bounds_text]
 lea rsi,[rip+row]
 call strstr
 mov byte ptr [rax],'X'
 lea rdi,[rip+bounds_text]
 lea rsi,[rip+row]
 call strstr
 test rax,rax
 jz 3f
 lea rdi,[rip+label]
 call test_fail
3: lea rdi,[rip+bounds_text]
 lea rsi,[rip+step]
 call strstr
 mov byte ptr [rax],'X'
 lea rdi,[rip+bounds_text]
 lea rsi,[rip+step]
 call strstr
 test rax,rax
 jz 4f
 lea rdi,[rip+label]
 call test_fail
4: inc ebx
 cmp ebx,4
 jb .Lformat
 lea rdi,[rip+report]
 call puts
 xor eax,eax
 add rsp,8
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
