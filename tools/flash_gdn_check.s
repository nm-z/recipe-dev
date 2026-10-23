.intel_syntax noprefix
.include "src/flash_layout.inc"
.section .rodata
.Lconv_name: .asciz "blk.0.ssm_conv1d.weight"
.Lnorm_name: .asciz "blk.0.ssm_norm.weight"
.Lfailure: .asciz "FAIL GDN stage=%d status=%d\n"
.Ldifference: .asciz "FAIL GDN step=%lu index=%lu gpu=%g cpu=%g\n"
.Lpass: .asciz "PASS GDN steps=%lu values=%lu real_conv_norm=1 max_absolute_error=%g\n"
.Lone: .float 1.0
.Leps: .float 0.000001
.Lqscale: .float 0.08838834764831845
.Lscale: .float 0.0078125
.Ltol: .float 0.0002
.Labs: .long 0x7fffffff
.text
# Independent CPU implementation using scalar F32 arithmetic and libm expf.
# Arguments: input, conv weights, norm, history, recurrent state, output.
flash_cpu_gdn:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 1672
 mov [rsp], rdi
 mov [rsp+8], rsi
 mov [rsp+16], rdx
 mov [rsp+24], rcx
 mov [rsp+32], r8
 mov [rsp+40], r9
 xor r12d, r12d
.Lcpu_head:
 xor r13d, r13d
.Lcpu_kind:
 xor r14d, r14d
.Lcpu_channel:
 mov rax, r12
 and eax, 15
 shl rax, 7
 add rax, r14
 cmp r13, 1
 jne 1f
 add rax, 2048
1: cmp r13, 2
 jne 2f
 mov rax, r12
 shl rax, 7
 add rax, r14
 add rax, 4096
2:
 mov rdi, [rsp]
 movss xmm4, [rdi+rax*4]
 movss [rsp+48], xmm4
 shl rax, 4
 add rax, [rsp+8]
 mov rbx, rax
 imul rax, r12, 9*128*4
 imul rdx, r13, 3*128*4
 add rax, rdx
 lea rax, [rax+r14*4]
 add rax, [rsp+24]
 mov rbp, rax
 movss xmm0, [rbp]
 mulss xmm0, [rbx]
 movss xmm1, [rbp+512]
 movss xmm2, xmm1
 mulss xmm2, [rbx+4]
 addss xmm0, xmm2
 movss [rbp], xmm1
 movss xmm1, [rbp+1024]
 movss xmm2, xmm1
 mulss xmm2, [rbx+8]
 addss xmm0, xmm2
 movss [rbp+512], xmm1
 movss xmm2, [rsp+48]
 movss [rbp+1024], xmm2
 mulss xmm2, [rbx+12]
 addss xmm0, xmm2
 movss [rsp+52], xmm0
 xorps xmm1, xmm1
 subss xmm1, xmm0
 movss xmm0, xmm1
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rsp+52]
 divss xmm1, xmm0
 imul rax, r13, 512
 lea rax, [rax+r14*4+128]
 movss [rsp+rax], xmm1
 inc r14
 cmp r14, 128
 jb .Lcpu_channel
 inc r13
 cmp r13, 3
 jb .Lcpu_kind
 # Normalize Q and K with a scalar reduction, separate from GPU shuffles.
 xor r13d, r13d
.Lcpu_normalize:
 pxor xmm0, xmm0
 xor r14d, r14d
 imul rax, r13, 512
 lea rbx, [rsp+rax+128]
.Lcpu_norm_sum:
 movss xmm1, [rbx+r14*4]
 mulss xmm1, xmm1
 addss xmm0, xmm1
 inc r14
 cmp r14, 128
 jb .Lcpu_norm_sum
 sqrtss xmm0, xmm0
 maxss xmm0, [rip+.Leps]
 xor r14d, r14d
.Lcpu_norm_div:
 movss xmm1, [rbx+r14*4]
 divss xmm1, xmm0
 movss [rbx+r14*4], xmm1
 inc r14
 cmp r14, 128
 jb .Lcpu_norm_div
 inc r13
 cmp r13, 2
 jb .Lcpu_normalize
 mov rdi, [rsp]
 movss xmm6, [rdi+r12*4+65536]
 movss xmm7, [rdi+r12*4+65728]
 imul rax, r12, 65536
 add rax, [rsp+32]
 mov r15, rax
 xor r14d, r14d
.Lcpu_column:
 lea rbx, [r15+r14*4]
 pxor xmm0, xmm0
 xor r13d, r13d
.Lcpu_sk:
 mov rax, r13
 shl rax, 9
 movss xmm1, [rbx+rax]
 mulss xmm1, xmm7
 mulss xmm1, [rsp+r13*4+640]
 addss xmm0, xmm1
 inc r13
 cmp r13, 128
 jb .Lcpu_sk
 movss xmm5, [rsp+r14*4+1152]
 subss xmm5, xmm0
 mulss xmm5, xmm6
 pxor xmm0, xmm0
 xor r13d, r13d
.Lcpu_update:
 mov rax, r13
 shl rax, 9
 movss xmm1, [rbx+rax]
 mulss xmm1, xmm7
 movss xmm2, [rsp+r13*4+640]
 mulss xmm2, xmm5
 addss xmm1, xmm2
 movss [rbx+rax], xmm1
 mulss xmm1, [rsp+r13*4+128]
 mulss xmm1, [rip+.Lqscale]
 addss xmm0, xmm1
 inc r13
 cmp r13, 128
 jb .Lcpu_update
 movss [rsp+r14*4+1152], xmm0
 inc r14
 cmp r14, 128
 jb .Lcpu_column
 pxor xmm0, xmm0
 xor r14d, r14d
.Lcpu_rms:
 movss xmm1, [rsp+r14*4+1152]
 mulss xmm1, xmm1
 addss xmm0, xmm1
 inc r14
 cmp r14, 128
 jb .Lcpu_rms
 mulss xmm0, [rip+.Lscale]
 addss xmm0, [rip+.Leps]
 sqrtss xmm0, xmm0
 movss xmm1, [rip+.Lone]
 divss xmm1, xmm0
 movss [rsp+56], xmm1
 xor r14d, r14d
.Lcpu_gate:
 mov rax, r12
 shl rax, 7
 add rax, r14
 mov [rsp+64], rax
 mov rdi, [rsp]
 movss xmm1, [rdi+rax*4+40960]
 xorps xmm0, xmm0
 subss xmm0, xmm1
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rsp+r14*4+1152]
 mulss xmm1, [rsp+56]
 mov rdi, [rsp+16]
 mulss xmm1, [rdi+r14*4]
 divss xmm1, xmm0
 mov rdi, [rsp+40]
 mov rax, [rsp+64]
 movss [rdi+rax*4], xmm1
 inc r14
 cmp r14, 128
 jb .Lcpu_gate
 inc r12
 cmp r12, 48
 jb .Lcpu_head
 add rsp, 1672
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret

.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 104
 mov ebp, 1
 cmp edi, 2
 jne .Lmain_fail
 mov rdi, [rsi+8]
 call flash_model_open
 test rax, rax
 jz .Lmain_fail
 mov r12, rax
 mov rdi, rax
 mov ebp, 2
 call flash_engine_open
 test rax, rax
 jz .Lmain_fail
 mov r13, rax
 # One zeroed host region: input, conv weights, norm, GPU output, CPU output,
 # independent conv history, and independent recurrent state.
 mov edi, 1
 mov esi, 16480*4+40960*4+128*4+6144*8+48*9*128*4+48*128*128*4
 call calloc@PLT
 mov r14, rax
 lea rax, [r14+16480*4]
 mov [rsp], rax
 lea rax, [rax+40960*4]
 mov [rsp+8], rax
 lea rax, [rax+128*4]
 mov [rsp+16], rax
 lea rax, [rax+6144*4]
 mov [rsp+24], rax
 lea rax, [rax+6144*4]
 mov [rsp+32], rax
 lea rax, [rax+48*9*128*4]
 mov [rsp+40], rax
 mov rdi, r12
 lea rsi, [rip+.Lconv_name]
 call flash_tensor
 test rax, rax
 jz .Lmain_fail
 mov rdi, r13
 mov rsi, rax
 mov rdx, [rsp]
 mov ebp, 3
 call flash_read_f32
 test eax, eax
 jnz .Lmain_fail
 mov rdi, r12
 lea rsi, [rip+.Lnorm_name]
 call flash_tensor
 test rax, rax
 jz .Lmain_fail
 mov rdi, r13
 mov rsi, rax
 mov rdx, [rsp+8]
 call flash_read_f32
 test eax, eax
 jnz .Lmain_fail
 xor r15d, r15d
 mov dword ptr [rsp+48], 0
.Lstep:
 xor ebx, ebx
.Lfill:
 imul eax, ebx, 37
 imul edx, r15d, 19
 add eax, edx
 xor edx, edx
 mov ecx, 257
 div ecx
 sub edx, 128
 cvtsi2ss xmm0, edx
 mulss xmm0, [rip+.Lscale]
 movss [r14+rbx*4], xmm0
 inc ebx
 cmp ebx, 16384
 jb .Lfill
 xor ebx, ebx
.Ldecay_beta:
 lea eax, [rbx+1]
 cvtsi2ss xmm0, eax
 mulss xmm0, [rip+.Lscale]
 movss [r14+rbx*4+65536], xmm0
 mov eax, 112
 sub eax, ebx
 cvtsi2ss xmm0, eax
 mulss xmm0, [rip+.Lscale]
 movss [r14+rbx*4+65728], xmm0
 inc ebx
 cmp ebx, 48
 jb .Ldecay_beta
 mov rdi, r13
 xor esi, esi
 mov rdx, r14
 mov rcx, [rsp]
 mov r8, [rsp+8]
 mov r9, [rsp+16]
 mov ebp, 4
 call flash_gdn
 test eax, eax
 jnz .Lmain_fail
 mov rdi, r14
 mov rsi, [rsp]
 mov rdx, [rsp+8]
 mov rcx, [rsp+32]
 mov r8, [rsp+40]
 mov r9, [rsp+24]
 call flash_cpu_gdn
 xor ebx, ebx
 mov rdi, [rsp+16]
 mov rsi, [rsp+24]
.Lcompare:
 movss xmm0, [rdi+rbx*4]
 movss xmm1, [rsi+rbx*4]
 movss xmm2, xmm0
 subss xmm2, xmm1
 movd eax, xmm2
 and eax, 0x7fffffff
 movd xmm2, eax
 movd eax, xmm1
 and eax, 0x7fffffff
 movd xmm3, eax
 addss xmm3, [rip+.Lone]
 mulss xmm3, [rip+.Ltol]
 ucomiss xmm2, xmm3
 jp .Ldiff_fail
 ja .Ldiff_fail
 maxss xmm2, [rsp+48]
 movss [rsp+48], xmm2
 inc ebx
 cmp ebx, 6144
 jb .Lcompare
 inc r15
 cmp r15, 8
 jb .Lstep
 jne .Lmain_fail
 # The full-attention layer 3 is not a GDN layer.
 mov rdi, r13
 mov esi, 3
 mov rdx, r14
 mov rcx, [rsp]
 mov r8, [rsp+8]
 mov r9, [rsp+16]
 mov ebp, 5
 call flash_gdn
 test eax, eax
 jz .Lmain_fail
 lea rdi, [rip+.Lpass]
 mov rsi, r15
 imul rdx, r15, 6144
 movss xmm0, [rsp+48]
 cvtss2sd xmm0, xmm0
 mov eax, 1
 call printf@PLT
 mov rdi, r13
 call flash_engine_close
 mov rdi, r12
 call flash_model_close
 mov rdi, r14
 call free@PLT
 xor eax, eax
 jmp .Lmain_return
.Ldiff_fail:
 cvtss2sd xmm0, xmm0
 cvtss2sd xmm1, xmm1
 lea rdi, [rip+.Ldifference]
 mov rsi, r15
 mov rdx, rbx
 mov eax, 2
 call printf@PLT
 mov eax, -1
.Lmain_fail:
 mov edx, eax
 mov esi, ebp
 lea rdi, [rip+.Lfailure]
 xor eax, eax
 call printf@PLT
 mov eax, 1
.Lmain_return:
 add rsp, 104
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
