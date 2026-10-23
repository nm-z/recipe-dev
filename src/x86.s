.intel_syntax noprefix
.include "src/qwen_layout.inc"
.include "src/weight_decode.inc"
.section .rodata
.balign 16
# SysV entry: (parameter pointer array, QK index, model).
# All internal branches and data references remain relative when copied.
.Lcpu_begin:
    cmp esi, QK_COUNT
    jae .Lcpu_invalid
    lea rax, [rip+.Lcpu_dispatch]
    movsxd rcx, dword ptr [rax+rsi*4]
    add rax, rcx
    jmp rax
.Lcpu_dispatch:
    .long .Lcpu_f32-.Lcpu_dispatch, .Lcpu_q8-.Lcpu_dispatch
    .long .Lcpu_q4-.Lcpu_dispatch, .Lcpu_q6-.Lcpu_dispatch
    .long .Lcpu_add-.Lcpu_dispatch, .Lcpu_norm-.Lcpu_dispatch
    .long .Lcpu_silu-.Lcpu_dispatch, .Lcpu_rope-.Lcpu_dispatch
    .long .Lcpu_scores-.Lcpu_dispatch, .Lcpu_softmax-.Lcpu_dispatch
    .long .Lcpu_values-.Lcpu_dispatch
.Lcpu_invalid:
    mov eax, -22
    ret
.Lcpu_ok:
    xor eax, eax
    vzeroupper
    ret
.macro LOAD_PTR reg, index
    mov \reg, [rdi+\index*8]
    mov \reg, [\reg]
.endm
.macro LOAD_U32 reg, index
    mov rax, [rdi+\index*8]
    mov \reg, dword ptr [rax]
.endm
# Decode one row into bounded stack storage, then sum independently rounded
# run dots. F32/Q8 use 32-value runs; K formats use 256-value blocks.
.Lcpu_f32: xor esi, esi
    mov ecx, 32
    mov r8d, 4
    mov r9d, 1
    jmp .Lcpu_matvec
.Lcpu_q8: mov esi, 8
    mov ecx, 32
    mov r8d, 34
    mov r9d, 32
    jmp .Lcpu_matvec
.Lcpu_q4: mov esi, 12
    mov ecx, 256
    mov r8d, 144
    mov r9d, 256
    jmp .Lcpu_matvec
.Lcpu_q6: mov esi, 14
    mov ecx, 256
    mov r8d, 210
    mov r9d, 256
.Lcpu_matvec:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    mov [rbp-48], esi
    mov [rbp-52], ecx
    mov [rbp-56], r8d
    mov [rbp-60], r9d
    mov eax, [rdx+QM_CPU_THREADS]
    mov [rbp-96], eax
    LOAD_PTR r12, 0
    LOAD_PTR r13, 1
    LOAD_PTR r14, 2
    LOAD_U32 r15d, 3
    LOAD_U32 ebx, 4
    test r15d, r15d
    jz .Lcpu_mv_done
    mov eax, [rbp-96]
    xor edx, edx
    div r15d
    test eax, eax
    jnz 1f
    mov eax, 1
1:  mov [rbp-96], eax
    imul eax, [rbp-52]
    mov [rbp-104], eax
    test ebx, ebx
    jz .Lcpu_mv_invalid
    mov eax, ebx
    xor edx, edx
    div dword ptr [rbp-60]
    test edx, edx
    jnz .Lcpu_mv_invalid
    mov ecx, [rbp-56]
    imul rax, rcx
    mov [rbp-72], rax
    mov eax, ebx
    shl rax, 2
    add rax, 15
    and rax, -16
    sub rsp, rax
    mov [rbp-80], rsp
    mov qword ptr [rbp-88], 0
.Lcpu_mv_row:
    mov rax, [rbp-88]
    cmp rax, r15
    jae .Lcpu_mv_done
    mov rdi, [rbp-80]
    mov rsi, r12
    mov edx, ebx
    mov ecx, [rbp-48]
    call .Lcpu_weight_row_decode
    test eax, eax
    jnz .Lcpu_mv_return
    vxorps xmm0, xmm0, xmm0
    mov dword ptr [rbp-100], 0
.Lcpu_mv_part:
    vxorps xmm1, xmm1, xmm1
    mov ecx, [rbp-100]
    imul ecx, [rbp-52]
.Lcpu_mv_run:
    cmp ecx, ebx
    jae .Lcpu_mv_part_done
    vxorps xmm2, xmm2, xmm2
    mov edx, ecx
    add edx, [rbp-52]
    cmp edx, ebx
    cmova edx, ebx
    mov rsi, [rbp-80]
.Lcpu_mv_term:
    vmovss xmm3, dword ptr [rsi+rcx*4]
    vfmadd231ss xmm2, xmm3, dword ptr [r13+rcx*4]
    inc ecx
    cmp ecx, edx
    jb .Lcpu_mv_term
    vaddss xmm1, xmm1, xmm2
    add ecx, [rbp-104]
    sub ecx, [rbp-52]
    jmp .Lcpu_mv_run
.Lcpu_mv_part_done:
    vaddss xmm0, xmm0, xmm1
    inc dword ptr [rbp-100]
    mov ecx, [rbp-100]
    cmp ecx, [rbp-96]
    jb .Lcpu_mv_part
.Lcpu_mv_store:
    mov rax, [rbp-88]
    vmovss dword ptr [r14+rax*4], xmm0
    add r12, [rbp-72]
    inc qword ptr [rbp-88]
    jmp .Lcpu_mv_row
.Lcpu_mv_invalid:
    mov eax, -22
    jmp .Lcpu_mv_return
.Lcpu_mv_done:
    xor eax, eax
.Lcpu_mv_return:
    lea rsp, [rbp-40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    vzeroupper
    ret
.Lcpu_add:
    LOAD_PTR r8, 0
    LOAD_PTR r9, 1
    LOAD_PTR r10, 2
    LOAD_U32 ecx, 3
    xor eax, eax
1:  cmp eax, ecx
    jae .Lcpu_ok
    movss xmm0, [r8+rax*4]
    addss xmm0, [r9+rax*4]
    movss [r10+rax*4], xmm0
    inc eax
    jmp 1b
.Lcpu_norm:
    LOAD_PTR r8, 0
    LOAD_PTR r9, 1
    LOAD_PTR r10, 2
    LOAD_U32 ecx, 3
    test ecx, ecx
    jz .Lcpu_invalid
    mov rax, [rdi+32]
    movss xmm4, [rax]
    xor eax, eax
    pxor xmm0, xmm0
1:  movss xmm1, [r8+rax*4]
    mulss xmm1, xmm1
    cvtss2sd xmm1, xmm1
    addsd xmm0, xmm1
    inc eax
    cmp eax, ecx
    jb 1b
    cvtsi2sd xmm1, rcx
    divsd xmm0, xmm1
    cvtsd2ss xmm0, xmm0
    addss xmm0, xmm4
    sqrtss xmm0, xmm0
    mov eax, 0x3f800000
    movd xmm1, eax
    divss xmm1, xmm0
    xor eax, eax
2:  movss xmm0, [r8+rax*4]
    mulss xmm0, xmm1
    mulss xmm0, [r9+rax*4]
    movss [r10+rax*4], xmm0
    inc eax
    cmp eax, ecx
    jb 2b
    jmp .Lcpu_ok
.Lcpu_silu:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov r12, rdx
    LOAD_PTR r13, 0
    LOAD_PTR r14, 1
    LOAD_PTR r15, 2
    LOAD_U32 ebx, 3
    mov qword ptr [rsp], 0
1:  mov rax, [rsp]
    cmp rax, rbx
    jae 2f
    movss xmm0, [r13+rax*4]
    movss [rsp+8], xmm0
    mulss xmm0, [rip+.Lcpu_half]
    call [r12+QM_CPU_TANH]
    addss xmm0, [rip+.Lcpu_one]
    mulss xmm0, [rip+.Lcpu_half]
    mulss xmm0, [rsp+8]
    mov rax, [rsp]
    mulss xmm0, [r14+rax*4]
    movss [r15+rax*4], xmm0
    inc qword ptr [rsp]
    jmp 1b
2:  add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    jmp .Lcpu_ok
.Lcpu_rope:
    push rbx
    push r12
    push r13
    push r14
    LOAD_PTR r8, 0
    LOAD_PTR r9, 1
    LOAD_PTR r10, 2
    LOAD_PTR r11, 3
    LOAD_U32 r12d, 4
    LOAD_U32 r13d, 5
    LOAD_U32 r14d, 6
    test r13d, r13d
    jz 4f
    test r14d, 1
    jnz 4f
    mov ebx, r14d
    shr ebx, 1
    xor ecx, ecx
1:  cmp ecx, r12d
    jae 3f
    mov eax, ecx
    xor edx, edx
    div r13d
    movss xmm0, [r8+rcx*4]
    cmp edx, r14d
    jae 2f
    cmp edx, ebx
    jae 5f
    mov eax, ecx
    add eax, ebx
    movss xmm1, [r8+rax*4]
    mulss xmm1, [r10+rdx*4]
    xorps xmm1, [rip+.Lcpu_sign]
    vmovss xmm2, dword ptr [r9+rdx*4]
    vfmadd213ss xmm0, xmm2, xmm1
    jmp 2f
5:  sub edx, ebx
    mov eax, ecx
    sub eax, ebx
    movss xmm1, [r8+rax*4]
    mulss xmm0, [r9+rdx*4]
    vmovss xmm2, dword ptr [r10+rdx*4]
    vfmadd231ss xmm0, xmm1, xmm2
2:  movss [r11+rcx*4], xmm0
    inc ecx
    jmp 1b
3:  xor eax, eax
    jmp 6f
4:  mov eax, -22
6:  pop r14
    pop r13
    pop r12
    pop rbx
    vzeroupper
    ret
# CPU attention scales Q before the dot and follows the 64-lane FMA fold:
# x0+x2, x1+x3, then reduction by halves (8,4,2,1).
.Lcpu_scores:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 344
    LOAD_PTR r12, 0
    LOAD_PTR r13, 1
    LOAD_PTR r14, 2
    LOAD_U32 r15d, 3
    LOAD_U32 ebx, 4
    LOAD_U32 ecx, 5
    mov [rbp-48], ecx
    LOAD_U32 ecx, 6
    mov [rbp-52], ecx
    mov eax, r15d
    xor edx, edx
    div ebx
    mov [rbp-56], eax
    cvtsi2ss xmm0, dword ptr [rbp-48]
    sqrtss xmm0, xmm0
    movss xmm1, [rip+.Lcpu_one]
    divss xmm1, xmm0
    movss [rbp-60], xmm1
    mov eax, [rbp-48]
    imul rbx, rax
    shl rbx, 2
    mov [rbp-72], rbx
    mov dword ptr [rbp-76], 0
.Lcpu_score_head:
    mov eax, [rbp-76]
    cmp eax, r15d
    jae .Lcpu_score_done
    xor edx, edx
    div dword ptr [rbp-56]
    imul eax, [rbp-48]
    lea rax, [r13+rax*4]
    mov [rbp-88], rax
    mov dword ptr [rbp-92], 0
.Lcpu_score_token:
    mov eax, [rbp-92]
    cmp eax, [rbp-52]
    jae .Lcpu_score_next_head
    pxor xmm0, xmm0
    lea rdi, [rbp-352]
    mov ecx, 32
    xor eax, eax
    rep stosq
    mov r8, [rbp-88]
    xor ecx, ecx
.Lcpu_score_chunk:
    mov eax, [rbp-48]
    and eax, -64
    cmp ecx, eax
    jae .Lcpu_score_fold
    xor edx, edx
1:  mov eax, ecx
    add eax, edx
    movss xmm1, [r12+rax*4]
    mulss xmm1, [rbp-60]
    vmovss xmm0, dword ptr [rbp+rdx*4-352]
    vfmadd231ss xmm0, xmm1, dword ptr [r8+rax*4]
    vmovss dword ptr [rbp+rdx*4-352], xmm0
    inc edx
    cmp edx, 64
    jb 1b
    add ecx, 64
    jmp .Lcpu_score_chunk
.Lcpu_score_fold:
    xor edx, edx
2:  movss xmm0, [rbp+rdx*4-352]
    addss xmm0, [rbp+rdx*4-224]
    movss xmm1, [rbp+rdx*4-288]
    addss xmm1, [rbp+rdx*4-160]
    addss xmm0, xmm1
    movss [rbp+rdx*4-352], xmm0
    inc edx
    cmp edx, 16
    jb 2b
    mov r9d, 8
3:  xor edx, edx
4:  lea eax, [rdx+r9]
    movss xmm0, [rbp+rdx*4-352]
    addss xmm0, [rbp+rax*4-352]
    movss [rbp+rdx*4-352], xmm0
    inc edx
    cmp edx, r9d
    jb 4b
    shr r9d, 1
    jnz 3b
    movss xmm0, [rbp-352]
5:  cmp ecx, [rbp-48]
    jae 6f
    movss xmm1, [r12+rcx*4]
    mulss xmm1, [rbp-60]
    mulss xmm1, [r8+rcx*4]
    addss xmm0, xmm1
    inc ecx
    jmp 5b
6:  mov eax, [rbp-76]
    imul eax, [rbp-52]
    add eax, [rbp-92]
    movss [r14+rax*4], xmm0
    mov rax, [rbp-72]
    add [rbp-88], rax
    inc dword ptr [rbp-92]
    jmp .Lcpu_score_token
.Lcpu_score_next_head:
    mov eax, [rbp-48]
    lea r12, [r12+rax*4]
    inc dword ptr [rbp-76]
    jmp .Lcpu_score_head
.Lcpu_score_done:
    lea rsp, [rbp-40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    jmp .Lcpu_ok
# Store per-key vs and ms, and one denominator per head for the values pass.
.Lcpu_softmax:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov r12, rdx
    LOAD_PTR r13, 0
    LOAD_U32 r14d, 1
    mov r15d, [r12+QM_HEADS]
    mov eax, r14d
    imul rax, r15
    lea rbx, [r13+rax*4]
    mov [rsp+24], rbx
    xor ebx, ebx
.Lcpu_soft_head:
    cmp ebx, r15d
    jae .Lcpu_soft_done
    mov dword ptr [rsp], 0xff800000
    mov dword ptr [rsp+4], 0
    mov qword ptr [rsp+8], 0
.Lcpu_soft_token:
    mov rax, [rsp+8]
    cmp rax, r14
    jae .Lcpu_soft_next
    movss xmm0, [r13+rax*4]
    movss [rsp+16], xmm0
    comiss xmm0, [rsp]
    ja .Lcpu_soft_greater
    subss xmm0, [rsp]
    call [r12+QM_CPU_EXP]
    movss [rsp+16], xmm0
    movss xmm1, [rip+.Lcpu_one]
    jmp .Lcpu_soft_store
.Lcpu_soft_greater:
    movss xmm1, [rsp]
    movss [rsp], xmm0
    subss xmm1, xmm0
    movaps xmm0, xmm1
    call [r12+QM_CPU_EXP]
    movaps xmm1, xmm0
    movss xmm0, [rip+.Lcpu_one]
    movss [rsp+16], xmm0
.Lcpu_soft_store:
    mov rax, [rsp+8]
    movss [r13+rax*4], xmm0
    mov rcx, [rsp+24]
    movss [rcx+rax*4], xmm1
    vmovss xmm2, dword ptr [rsp+4]
    vfmadd213ss xmm2, xmm1, xmm0
    movss [rsp+4], xmm2
    inc qword ptr [rsp+8]
    jmp .Lcpu_soft_token
.Lcpu_soft_next:
    mov eax, r15d
    sub eax, ebx
    imul eax, r14d
    add eax, ebx
    mov rcx, [rsp+24]
    movss xmm0, [rsp+4]
    movss [rcx+rax*4], xmm0
    mov eax, r14d
    shl rax, 2
    add r13, rax
    add [rsp+24], rax
    inc ebx
    jmp .Lcpu_soft_head
.Lcpu_soft_done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    jmp .Lcpu_ok
.Lcpu_values:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56
    LOAD_PTR r12, 0
    LOAD_PTR r13, 1
    LOAD_PTR r14, 2
    LOAD_U32 r15d, 3
    LOAD_U32 ebx, 4
    LOAD_U32 ecx, 5
    mov [rbp-48], ecx
    LOAD_U32 ecx, 6
    mov [rbp-52], ecx
    mov eax, r15d
    xor edx, edx
    div ebx
    mov [rbp-56], eax
    mov eax, [rbp-48]
    imul rbx, rax
    mov [rbp-64], rbx
    mov eax, r15d
    imul eax, [rbp-52]
    lea rax, [r12+rax*4]
    mov [rbp-72], rax
    mov eax, r15d
    imul eax, [rbp-52]
    lea rax, [r12+rax*8]
    mov [rbp-88], rax
    mov dword ptr [rbp-76], 0
.Lcpu_value_head:
    mov eax, [rbp-76]
    cmp eax, r15d
    jae .Lcpu_value_done
    mov rcx, [rbp-88]
    movss xmm1, [rip+.Lcpu_one]
    divss xmm1, [rcx+rax*4]
    movss [rbp-80], xmm1
    xor edx, edx
    div dword ptr [rbp-56]
    imul eax, [rbp-48]
    lea r8, [r13+rax*4]
    xor r9d, r9d
.Lcpu_value_dim:
    cmp r9d, [rbp-48]
    jae .Lcpu_value_next
    lea r10, [r8+r9*4]
    mov r11, [rbp-72]
    xor ecx, ecx
    vxorps xmm0, xmm0, xmm0
1:  cmp ecx, [rbp-52]
    jae 2f
    vmovss xmm1, dword ptr [r12+rcx*4]
    vmovss xmm2, dword ptr [r11+rcx*4]
    vmulss xmm0, xmm0, xmm2
    vfmadd231ss xmm0, xmm1, dword ptr [r10]
    mov rax, [rbp-64]
    lea r10, [r10+rax*4]
    inc ecx
    jmp 1b
2:  mulss xmm0, [rbp-80]
    movss [r14+r9*4], xmm0
    inc r9d
    jmp .Lcpu_value_dim
.Lcpu_value_next:
    mov eax, [rbp-52]
    lea r12, [r12+rax*4]
    shl rax, 2
    add [rbp-72], rax
    mov eax, [rbp-48]
    lea r14, [r14+rax*4]
    inc dword ptr [rbp-76]
    jmp .Lcpu_value_head
.Lcpu_value_done:
    lea rsp, [rbp-40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    jmp .Lcpu_ok
.balign 16
.Lcpu_half: .float 0.5
.Lcpu_one: .float 1.0
.balign 16
.Lcpu_sign: .long 0x80000000, 0, 0, 0
WEIGHT_DECODER .Lcpu_weight_
.Lcpu_end:
.text
.globl x86_emit_kernels
.type x86_emit_kernels,@function
# rdi: destination; rsi: capacity. Return length or -errno.
x86_emit_kernels:
    test rdi, rdi
    jz 1f
    mov eax, .Lcpu_end-.Lcpu_begin
    cmp rsi, rax
    jb 2f
    mov rcx, rax
    lea rsi, [rip+.Lcpu_begin]
    rep movsb
    ret
1:  mov rax, -22
    ret
2:  mov rax, -28
    ret
.size x86_emit_kernels,.-x86_emit_kernels
.section .note.GNU-stack,"",@progbits
