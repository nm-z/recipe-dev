.include "tests/test.inc"
.section .rodata
one: .double 1
fraction: .double 1024
half: .float 0.5
quarter: .float 0.25
eighth: .float 0.125
negative_eighth: .float -0.125
iq2_values: .float 8,25,43,0
iq4_values: .float -127,-104,-83,-65,-49,-35,-22,-10,1,13,25,38,53,69,89,113
label: .asciz "Independent packed-row oracle type"
.text
.globl oracle_half
oracle_half:
    push rbx
    sub rsp, 16
    mov ebx, edi
    mov eax, edi
    shr eax, 10
    and eax, 31
    and edi, 1023
    cmp eax, 31
    je .Lhalf_special
    cvtsi2sd xmm0, edi
    test eax, eax
    jz .Lsubnormal
    divsd xmm0, [rip + fraction]
    addsd xmm0, [rip + one]
    lea edi, [rax - 15]
    jmp .Lhalf_scale
.Lsubnormal:
    mov edi, -24
.Lhalf_scale:
    call ldexp
    test ebx, 0x8000
    jz .Lhalf_positive
    mov rax, 0x8000000000000000
    movq xmm1, rax
    xorpd xmm0, xmm1
.Lhalf_positive:
    cvtsd2ss xmm0, xmm0
    jmp .Lhalf_return
.Lhalf_special:
    mov eax, ebx
    and eax, 0x8000
    shl eax, 16
    mov ecx, ebx
    and ecx, 1023
    shl ecx, 13
    or eax, ecx
    or eax, 0x7f800000
    movd xmm0, eax
.Lhalf_return:
    add rsp, 16
    pop rbx
    ret
.globl oracle_value
# oracle_value(GGUF type, packed row, column) -> independent F32 value.
oracle_value:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov r12d, edi
    mov r13, rsi
    mov r14, rdx
    cmp edi, 0
    je .Lf32
    cmp edi, 1
    je .Lf16
    cmp edi, 30
    je .Lbf16
    mov rax, r14
    mov ebx, 32
    cmp edi, 8
    je .Lq8
    cmp edi, 20
    je .Liq4
    mov ebx, 256
    xor edx, edx
    div rbx
    mov r14, rdx
    mov ebx, 144
    cmp r12d, 12
    je .Lk_block
    mov ebx, 176
    cmp r12d, 13
    je .Lk_block
    mov ebx, 210
    cmp r12d, 14
    je .Lq6_block
    mov ebx, 50
    cmp r12d, 19
    je .Liq1_block
    mov ebx, 66
    cmp r12d, 16
    je .Liq2_block
    mov edi, r12d
    xor esi, esi
    lea rdx, [rip + label]
    call test_fail
.Lf32:
    movss xmm0, [r13 + r14 * 4]
    jmp .Lvalue_return
.Lf16:
    movzx edi, word ptr [r13 + r14 * 2]
    call oracle_half
    jmp .Lvalue_return
.Lbf16:
    movzx eax, word ptr [r13 + r14 * 2]
    shl eax, 16
    movd xmm0, eax
    jmp .Lvalue_return
.Lq8:
    xor edx, edx
    div rbx
    imul rax, 34
    add r13, rax
    mov r14, rdx
    movzx edi, word ptr [r13]
    call oracle_half
    movsx eax, byte ptr [r13 + r14 + 2]
    cvtsi2ss xmm1, eax
    mulss xmm0, xmm1
    jmp .Lvalue_return
.Liq4:
    xor edx, edx
    div rbx
    imul rax, 18
    add r13, rax
    mov r14, rdx
    movzx edi, word ptr [r13]
    call oracle_half
    mov rax, r14
    and eax, 15
    movzx eax, byte ptr [r13 + rax + 2]
    cmp r14, 16
    jb .Liq4_low
    shr eax, 4
.Liq4_low:
    and eax, 15
    lea rdx, [rip + iq4_values]
    mulss xmm0, [rdx + rax * 4]
    jmp .Lvalue_return
.Lk_block:
    imul rax, rbx
    add r13, rax
    movzx edi, word ptr [r13]
    call oracle_half
    movss [rsp], xmm0
    movzx edi, word ptr [r13 + 2]
    call oracle_half
    movss [rsp + 4], xmm0
    mov r15, r14
    shr r15, 5
    cmp r15, 4
    jae .Lscale_high
    movzx ebx, byte ptr [r13 + r15 + 4]
    movzx ebp, byte ptr [r13 + r15 + 8]
    and ebx, 63
    and ebp, 63
    jmp .Lk_quant
.Lscale_high:
    movzx ebx, byte ptr [r13 + r15 + 8]
    mov ebp, ebx
    and ebx, 15
    shr ebp, 4
    movzx eax, byte ptr [r13 + r15]
    shr eax, 6
    shl eax, 4
    or ebx, eax
    movzx eax, byte ptr [r13 + r15 + 4]
    shr eax, 6
    shl eax, 4
    or ebp, eax
.Lk_quant:
    mov rax, r14
    shr rax, 6
    shl rax, 5
    mov rdx, r14
    and edx, 31
    add rax, rdx
    mov ecx, r15d
    and ecx, 1
    shl ecx, 2
    cmp r12d, 13
    je .Lq5_low
    movzx eax, byte ptr [r13 + rax + 16]
    jmp .Lk_low
.Lq5_low:
    movzx eax, byte ptr [r13 + rax + 48]
.Lk_low:
    shr eax, cl
    and eax, 15
    cmp r12d, 13
    jne .Lk_compute
    movzx edx, byte ptr [r13 + rdx + 16]
    mov ecx, r15d
    shr edx, cl
    and edx, 1
    shl edx, 4
    or eax, edx
.Lk_compute:
    cvtsi2ss xmm0, ebx
    mulss xmm0, [rsp]
    cvtsi2ss xmm1, eax
    mulss xmm0, xmm1
    cvtsi2ss xmm1, ebp
    mulss xmm1, [rsp + 4]
    subss xmm0, xmm1
    jmp .Lvalue_return
.Lq6_block:
    imul rax, rbx
    add r13, rax
    movzx edi, word ptr [r13 + 208]
    call oracle_half
    mov rax, r14
    shr rax, 4
    movsx ebx, byte ptr [r13 + rax + 192]
    cvtsi2ss xmm1, ebx
    mulss xmm0, xmm1
    mov r15, r14
    shr r15, 5
    and r15d, 3
    mov rdx, r14
    shr rdx, 7
    shl rdx, 6
    mov rax, r15
    and eax, 1
    shl eax, 5
    add rdx, rax
    mov rax, r14
    and eax, 31
    add rdx, rax
    movzx ebx, byte ptr [r13 + rdx]
    mov ecx, r15d
    shr ecx, 1
    shl ecx, 2
    shr ebx, cl
    and ebx, 15
    mov rdx, r14
    shr rdx, 7
    shl rdx, 5
    add rdx, rax
    movzx edx, byte ptr [r13 + rdx + 128]
    mov ecx, r15d
    shl ecx, 1
    shr edx, cl
    and edx, 3
    shl edx, 4
    or ebx, edx
    sub ebx, 32
    cvtsi2ss xmm1, ebx
    mulss xmm0, xmm1
    jmp .Lvalue_return
.Liq1_block:
    imul rax, rbx
    add r13, rax
    movzx edi, word ptr [r13]
    call oracle_half
    mov r15, r14
    shr r15, 5
    movzx ebx, word ptr [r13 + r15 * 2 + 34]
    mov eax, ebx
    shr eax, 12
    and eax, 7
    lea eax, [rax + rax + 1]
    cvtsi2ss xmm1, eax
    mulss xmm0, xmm1
    mov rdx, r14
    and edx, 31
    shr edx, 3
    lea rcx, [rdx + rdx * 2]
    mov eax, ebx
    shr eax, cl
    and eax, 7
    shl eax, 8
    lea rdx, [rdx + r15 * 4]
    movzx edx, byte ptr [r13 + rdx + 2]
    or eax, edx
    lea rdx, [rip + oracle_iq1]
    movzx eax, word ptr [rdx + rax * 2]
    mov ecx, r14d
    and ecx, 7
    shl ecx, 1
    shr eax, cl
    and eax, 3
    dec eax
    cvtsi2ss xmm1, eax
    test ebx, 0x8000
    jnz .Liq1_negative_delta
    addss xmm1, [rip + eighth]
    jmp .Liq1_multiply
.Liq1_negative_delta:
    addss xmm1, [rip + negative_eighth]
.Liq1_multiply:
    mulss xmm0, xmm1
    jmp .Lvalue_return
.Liq2_block:
    imul rax, rbx
    add r13, rax
    movzx edi, word ptr [r13]
    call oracle_half
    mov r15, r14
    shr r15, 5
    lea r13, [r13 + r15 * 8 + 2]
    mov ebx, [r13 + 4]
    mov eax, ebx
    shr eax, 28
    cvtsi2ss xmm1, eax
    addss xmm1, [rip + half]
    mulss xmm0, xmm1
    mulss xmm0, [rip + quarter]
    mov rax, r14
    and eax, 31
    shr eax, 3
    movzx edx, byte ptr [r13 + rax]
    imul ecx, eax, 7
    shr ebx, cl
    and ebx, 127
    mov eax, ebx
    xor ecx, ecx
.Lparity:
    xor ecx, eax
    shr eax, 1
    jnz .Lparity
    and ecx, 1
    shl ecx, 7
    or ebx, ecx
    lea rax, [rip + oracle_iq2]
    movzx eax, word ptr [rax + rdx * 2]
    mov ecx, r14d
    and ecx, 7
    shl ecx, 1
    shr eax, cl
    and eax, 3
    lea rdx, [rip + iq2_values]
    mulss xmm0, [rdx + rax * 4]
    mov ecx, r14d
    and ecx, 7
    shr ebx, cl
    test ebx, 1
    jz .Lvalue_return
    mov eax, 0x80000000
    movd xmm1, eax
    xorps xmm0, xmm1
.Lvalue_return:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.globl oracle_row
# oracle_row(type, packed row, columns, output).
oracle_row:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12d, edi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    xor ebx, ebx
.Loracle_row:
    cmp rbx, r14
    jae .Loracle_row_return
    mov edi, r12d
    mov rsi, r13
    mov rdx, rbx
    call oracle_value
    movss [r15 + rbx * 4], xmm0
    inc rbx
    jmp .Loracle_row
.Loracle_row_return:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
