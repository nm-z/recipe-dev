.intel_syntax noprefix
.include "src/flash_layout.inc"

.section .rodata
.align 4
.Lflash_eps: .long 0x358637bd
.Lflash_one: .float 1.0
.Lflash_half: .float 0.5
.align 8
.Lflash_one_wide: .double 1.0
.Lflash_eps_wide: .double 0.000001

.text
# flash_rms(out, input, scale, count): grouped callers select one stream.
# Canonical stored profile: F32 squares, F64 lane sums and XOR reductions,
# then F64 mean rounded to F32 before epsilon, root, reciprocal, and scaling.
.globl flash_rms
.type flash_rms,@function
flash_rms:
    test rcx, rcx
    jz .Lrms_invalid
    test rdx, rdx
    jz .Lrms_invalid
    jmp .Lnorm_begin
# flash_l2(out, input, count): state-width root, floor, and reciprocal, rounded
# to the model once before its model-rounded output multiplication.
.globl flash_l2
flash_l2:
    mov rcx, rdx
    test rcx, rcx
    jz .Lrms_invalid
    xor edx, edx
.Lnorm_begin:
    sub rsp, 512
    xor r9d, r9d
.Lrms_lane:
    pxor xmm0, xmm0
    mov rax, r9
.Lrms_sum:
    cmp rax, rcx
    jae .Lrms_lane_done
    cvtss2sd xmm1, dword ptr [rsi+rax*4]
    mulsd xmm1, xmm1
    cvtsd2ss xmm1, xmm1
    cvtss2sd xmm1, xmm1
    addsd xmm0, xmm1
    add rax, 32
    jmp .Lrms_sum
.Lrms_lane_done:
    movsd [rsp+r9*8], xmm0
    inc r9
    cmp r9, 32
    jb .Lrms_lane
    mov r10, rsp
    lea r11, [rsp+256]
    mov r8d, 16
.Lrms_reduce:
    xor r9d, r9d
.Lrms_partner:
    mov eax, r9d
    xor eax, r8d
    movsd xmm0, [r10+r9*8]
    addsd xmm0, [r10+rax*8]
    movsd [r11+r9*8], xmm0
    inc r9
    cmp r9, 32
    jb .Lrms_partner
    xchg r10, r11
    shr r8d, 1
    jnz .Lrms_reduce
    movsd xmm0, [r10]
    add rsp, 512
    test rdx, rdx
    jz .Ll2_scale
    cvtsi2sd xmm1, rcx
    divsd xmm0, xmm1
    cvtsd2ss xmm0, xmm0
    cvtss2sd xmm0, xmm0
    cvtss2sd xmm2, dword ptr [rip+.Lflash_eps]
    addsd xmm0, xmm2
    cvtsd2ss xmm0, xmm0
    cvtss2sd xmm0, xmm0
    sqrtsd xmm0, xmm0
    cvtsd2ss xmm0, xmm0
    cvtss2sd xmm0, xmm0
    movsd xmm1, [rip+.Lflash_one_wide]
    divsd xmm1, xmm0
    jmp .Lnorm_scale_ready
.Ll2_scale:
    sqrtsd xmm0, xmm0
    maxsd xmm0, [rip+.Lflash_eps_wide]
    movsd xmm1, [rip+.Lflash_one_wide]
    divsd xmm1, xmm0
.Lnorm_scale_ready:
    cvtsd2ss xmm1, xmm1
    cvtss2sd xmm1, xmm1
    xor r8d, r8d
.Lrms_write:
    cvtss2sd xmm0, dword ptr [rsi+r8*4]
    mulsd xmm0, xmm1
    cvtsd2ss xmm0, xmm0
    test rdx, rdx
    jz .Lnorm_store
    cvtss2sd xmm0, xmm0
    cvtss2sd xmm2, dword ptr [rdx+r8*4]
    mulsd xmm0, xmm2
    cvtsd2ss xmm0, xmm0
.Lnorm_store:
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

# The retained Recipe Activation::Silu uses x * (0.5 * (1 + tanh(0.5*x))).
# Keep each F32 operation separate, including the final caller multiplication.
.globl flash_silu_f32
.type flash_silu_f32,@function
flash_silu_f32:
    sub rsp, 24
    movss [rsp], xmm0
    mulss xmm0, [rip+.Lflash_half]
    call tanhf@PLT
    addss xmm0, [rip+.Lflash_one]
    mulss xmm0, [rip+.Lflash_half]
    mulss xmm0, [rsp]
    add rsp, 24
    ret
.size flash_silu_f32,.-flash_silu_f32

# flash_silu_mul(out, gate, up, count).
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
    call flash_silu_f32
    mulss xmm0, dword ptr [r14+rbx*4]
    movss dword ptr [r12+rbx*4], xmm0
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

.section .note.GNU-stack,"",@progbits

.text
# Canonical FP16 KV storage uses round-to-nearest, ties-to-even. Keep this
# conversion independent of F16C availability and the caller's MXCSR mode.
.globl flash_f32_to_half, flash_half_to_f32
flash_half_to_f32:
 jmp weight_half
flash_f32_to_half:
 movd eax,xmm0
 mov r8d,eax
 shr r8d,16
 and r8d,0x8000
 mov r9d,eax
 shr r9d,23
 and r9d,255
 and eax,0x7fffff
 cmp r9d,255
 je .Lhalf_special
 cmp r9d,142
 ja .Lhalf_inf
 cmp r9d,113
 jb .Lhalf_subnormal
 mov r10d,eax
 shr r10d,13
 and eax,0x1fff
 cmp eax,0x1000
 ja .Lhalf_normal_up
 jb .Lhalf_normal_pack
 test r10d,1
 jz .Lhalf_normal_pack
.Lhalf_normal_up:
 inc r10d
.Lhalf_normal_pack:
 sub r9d,112
 shl r9d,10
 add r10d,r9d
 mov eax,r10d
 or eax,r8d
 ret
.Lhalf_subnormal:
 cmp r9d,102
 jb .Lhalf_zero
 or eax,0x800000
 mov ecx,126
 sub ecx,r9d
 mov r10d,eax
 shr r10d,cl
 mov r11d,1
 shl r11d,cl
 dec r11d
 and eax,r11d
 inc r11d
 shr r11d,1
 cmp eax,r11d
 ja .Lhalf_sub_up
 jb .Lhalf_sub_pack
 test r10d,1
 jz .Lhalf_sub_pack
.Lhalf_sub_up:
 inc r10d
.Lhalf_sub_pack:
 mov eax,r10d
 or eax,r8d
 ret
.Lhalf_special:
 test eax,eax
 jz .Lhalf_inf
 shr eax,13
 or eax,0x7e00
 or eax,r8d
 ret
.Lhalf_inf:
 mov eax,0x7c00
 or eax,r8d
 ret
.Lhalf_zero:
 mov eax,r8d
 ret
