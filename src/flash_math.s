.intel_syntax noprefix
.include "src/flash_layout.inc"

.section .rodata
.align 4
.Lflash_eps: .long 0x358637bd
.Lflash_one: .float 1.0
.Lflash_sign: .long 0x80000000

.text
# flash_rms(out, input, scale, count): grouped callers select one stream.
# FP32 accumulation and separate multiply/add preserve the scalar reference.
.globl flash_rms
.type flash_rms,@function
flash_rms:
    test rcx, rcx
    jz .Lrms_invalid
    pxor xmm0, xmm0
    xor r8d, r8d
.Lrms_sum:
    movss xmm1, dword ptr [rsi+r8*4]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    inc r8
    cmp r8, rcx
    jb .Lrms_sum
    cvtsi2ss xmm1, rcx
    divss xmm0, xmm1
    addss xmm0, dword ptr [rip+.Lflash_eps]
    sqrtss xmm0, xmm0
    movss xmm1, dword ptr [rip+.Lflash_one]
    divss xmm1, xmm0
    xor r8d, r8d
.Lrms_write:
    movss xmm0, dword ptr [rsi+r8*4]
    mulss xmm0, xmm1
    mulss xmm0, dword ptr [rdx+r8*4]
    movss dword ptr [rdi+r8*4], xmm0
    inc r8
    cmp r8, rcx
    jb .Lrms_write
    xor eax, eax
    ret
.Lrms_invalid:
    mov eax, -22
    ret
.size flash_rms,.-flash_rms

# flash_hc_norm(out, input, scale): four independent 2560-wide RMS reductions.
.globl flash_hc_norm
.type flash_hc_norm,@function
flash_hc_norm:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    xor ebx, ebx
.Lhc_norm_stream:
    mov rdi, r12
    mov rsi, r13
    mov rdx, r14
    mov ecx, FLASH_WIDTH
    call flash_rms
    add r12, FLASH_WIDTH*4
    add r13, FLASH_WIDTH*4
    add r14, FLASH_WIDTH*4
    inc ebx
    cmp ebx, FLASH_HC
    jb .Lhc_norm_stream
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size flash_hc_norm,.-flash_hc_norm

# flash_silu_mul(out, gate, up, count). System libm supplies the scalar expf.
.globl flash_silu_mul
.type flash_silu_mul,@function
flash_silu_mul:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    xor ebx, ebx
    test r15, r15
    jz .Lsilu_done
.Lsilu_loop:
    movss xmm0, dword ptr [r13+rbx*4]
    movss dword ptr [rsp], xmm0
    xorps xmm0, xmmword ptr [rip+.Lneg_mask]
    call expf@PLT
    addss xmm0, dword ptr [rip+.Lflash_one]
    movss xmm1, dword ptr [rsp]
    divss xmm1, xmm0
    mulss xmm1, dword ptr [r14+rbx*4]
    movss dword ptr [r12+rbx*4], xmm1
    inc rbx
    cmp rbx, r15
    jb .Lsilu_loop
.Lsilu_done:
    xor eax, eax
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size flash_silu_mul,.-flash_silu_mul

.section .rodata
.align 16
.Lneg_mask: .long 0x80000000,0,0,0
.section .note.GNU-stack,"",@progbits
