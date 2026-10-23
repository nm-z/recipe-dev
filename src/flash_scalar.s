.intel_syntax noprefix
# Retained 13:50 recipe-nvidia-f32.ll recipe.state.exp/log call the portable
# F64 evaluations and round once to F32. Embedded GDN/attention/top-k helpers
# select these functions even when elementwise graph nodes select libm.
.section .rodata
.balign 8
.Lone: .quad 0x3ff0000000000000
.Lhalf: .quad 0x3fe0000000000000
.Ltwo: .quad 0x4000000000000000
.Lsqrt2: .quad 0x3ff6a09e667f3bcd
.Linvln2: .quad 0x3ff71547652b82fe
.Lln2hi: .quad 0x3fe62e42fee00000
.Lln2lo: .quad 0x3dea39ef35793c76
.Lexp_high: .quad 0x40862e42fefa39ef
.Lexp_low: .quad 0xc0874910d52d3051
.Lexp_coeff:
.quad 0x3de6124613a86d09,0x3e21eed8eff8d898,0x3e5ae64567f544e4
.quad 0x3e927e4fb7789f5c,0x3ec71de3a556c734,0x3efa01a01a01a01a
.quad 0x3f2a01a01a01a01a,0x3f56c16c16c16c17,0x3f81111111111111
.quad 0x3fa5555555555555,0x3fc5555555555555,0x3fe0000000000000,0x3ff0000000000000
.Llog_coeff:
.quad 0x3fa642c8590b2164,0x3fa8618618618618,0x3faaf286bca1af28
.quad 0x3fae1e1e1e1e1e1e,0x3fb1111111111111,0x3fb3b13b13b13b14
.quad 0x3fb745d1745d1746,0x3fbc71c71c71c71c,0x3fc2492492492492
.quad 0x3fc999999999999a,0x3fd5555555555555,0x3ff0000000000000
.text
.globl flash_state_expf, flash_state_logf
flash_state_expf:
 push rbx
 push r12
 sub rsp,40
 cvtss2sd xmm0,xmm0
 ucomisd xmm0,xmm0
 jp .Lexp_narrow
 ucomisd xmm0,[rip+.Lexp_high]
 ja .Lexp_inf
 ucomisd xmm0,[rip+.Lexp_low]
 jb .Lexp_zero
 movsd [rsp],xmm0
 mulsd xmm0,[rip+.Linvln2]
 addsd xmm0,[rip+.Lhalf]
 call floor@PLT
 cvttsd2si r12d,xmm0
 movsd [rsp+8],xmm0
 mulsd xmm0,[rip+.Lln2hi]
 movsd xmm1,[rsp]
 subsd xmm1,xmm0
 movsd xmm0,[rsp+8]
 mulsd xmm0,[rip+.Lln2lo]
 subsd xmm1,xmm0
 movsd [rsp],xmm1
 lea rbx,[rip+.Lexp_coeff]
 movsd xmm0,[rbx]
 movsd xmm2,[rbx+8]
 call fma@PLT
 mov qword ptr [rsp+16],2
.Lexp_poly:
 mov rax,[rsp+16]
 movsd xmm1,[rsp]
 movsd xmm2,[rbx+rax*8]
 call fma@PLT
 inc qword ptr [rsp+16]
 cmp qword ptr [rsp+16],13
 jb .Lexp_poly
 mulsd xmm0,[rsp]
 addsd xmm0,[rip+.Lone]
 mov eax,r12d
 sar eax,1
 sub r12d,eax
 add eax,1023
 xor edx,edx
 cmp eax,edx
 cmovl eax,edx
 mov edx,2046
 cmp eax,edx
 cmovg eax,edx
 shl rax,52
 movq xmm1,rax
 mulsd xmm0,xmm1
 add r12d,1023
 xor edx,edx
 cmp r12d,edx
 cmovl r12d,edx
 mov edx,2046
 cmp r12d,edx
 cmovg r12d,edx
 mov eax,r12d
 shl rax,52
 movq xmm1,rax
 mulsd xmm0,xmm1
.Lexp_narrow:
 cvtsd2ss xmm0,xmm0
 jmp .Lexp_out
.Lexp_inf:
 mov eax,0x7f800000
 movd xmm0,eax
 jmp .Lexp_out
.Lexp_zero:
 pxor xmm0,xmm0
.Lexp_out:
 add rsp,40
 pop r12
 pop rbx
 ret

flash_state_logf:
 push rbx
 push r12
 sub rsp,40
 cvtss2sd xmm0,xmm0
 ucomisd xmm0,xmm0
 jp .Llog_narrow
 pxor xmm1,xmm1
 ucomisd xmm0,xmm1
 jb .Llog_nan
 je .Llog_zero
 movq rax,xmm0
 movabs rdx,0x7ff0000000000000
 cmp rax,rdx
 je .Llog_narrow
 # Every nonzero F32 value is a normal F64 after extension.
 mov r12,rax
 shr r12,52
 sub r12d,1023
 movabs rdx,0x000fffffffffffff
 and rax,rdx
 movabs rdx,0x3ff0000000000000
 or rax,rdx
 movq xmm0,rax
 ucomisd xmm0,[rip+.Lsqrt2]
 jbe 1f
 mulsd xmm0,[rip+.Lhalf]
 inc r12d
1:
 movsd xmm1,xmm0
 subsd xmm0,[rip+.Lone]
 addsd xmm1,[rip+.Lone]
 divsd xmm0,xmm1
 movsd [rsp+8],xmm0
 mulsd xmm0,xmm0
 movsd [rsp],xmm0
 lea rbx,[rip+.Llog_coeff]
 movsd xmm0,[rbx]
 movsd xmm1,[rsp]
 movsd xmm2,[rbx+8]
 call fma@PLT
 mov qword ptr [rsp+16],2
.Llog_poly:
 mov rax,[rsp+16]
 movsd xmm1,[rsp]
 movsd xmm2,[rbx+rax*8]
 call fma@PLT
 inc qword ptr [rsp+16]
 cmp qword ptr [rsp+16],12
 jb .Llog_poly
 mulsd xmm0,[rsp+8]
 mulsd xmm0,[rip+.Ltwo]
 cvtsi2sd xmm1,r12d
 movsd xmm2,xmm1
 mulsd xmm1,[rip+.Lln2lo]
 addsd xmm0,xmm1
 mulsd xmm2,[rip+.Lln2hi]
 addsd xmm0,xmm2
.Llog_narrow:
 cvtsd2ss xmm0,xmm0
 jmp .Llog_out
.Llog_nan:
 mov eax,0x7fc00000
 movd xmm0,eax
 jmp .Llog_out
.Llog_zero:
 mov eax,0xff800000
 movd xmm0,eax
.Llog_out:
 add rsp,40
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits

.text
# Canonical TopK uses one 32-lane F32 wave: lane-strided terms followed by
# XOR offsets 16,8,4,2,1. Attention uses a separate workgroup fold selector.
.globl flash_sum_wave_f32
flash_sum_wave_f32:
 sub rsp,256
 xor r9d,r9d
.Lwave_lane:
 pxor xmm0,xmm0
 mov rax,r9
.Lwave_item:
 cmp rax,rsi
 jae .Lwave_lane_done
 addss xmm0,[rdi+rax*4]
 add rax,32
 jmp .Lwave_item
.Lwave_lane_done:
 movss [rsp+r9*4],xmm0
 inc r9
 cmp r9,32
 jb .Lwave_lane
 mov r10,rsp
 lea r11,[rsp+128]
 mov r8d,16
.Lwave_reduce:
 xor r9d,r9d
.Lwave_partner:
 mov eax,r9d
 xor eax,r8d
 movss xmm0,[r10+r9*4]
 addss xmm0,[r10+rax*4]
 movss [r11+r9*4],xmm0
 inc r9
 cmp r9,32
 jb .Lwave_partner
 xchg r10,r11
 shr r8d,1
 jnz .Lwave_reduce
 movss xmm0,[r10]
 add rsp,256
 ret

.text
# Canonical attention step:512 thread-local sums, then each32-lane XOR wave,
# then16 wave totals folded in ascending order with an initialF32 zero.
.globl flash_sum_group_f32
flash_sum_group_f32:
 push rbx
 push r12
 push r13
 sub rsp,2064
 mov r12,rdi
 mov r13,rsi
 xor ebx,ebx
.Lgroup_thread:
 pxor xmm0,xmm0
 mov rax,rbx
.Lgroup_item:
 cmp rax,r13
 jae .Lgroup_store
 addss xmm0,[r12+rax*4]
 add rax,512
 jmp .Lgroup_item
.Lgroup_store:
 movss [rsp+rbx*4],xmm0
 inc rbx
 cmp rbx,512
 jb .Lgroup_thread
 mov dword ptr [rsp+2048],0
 xor ebx,ebx
.Lgroup_wave:
 mov rax,rbx
 shl rax,7
 lea rdi,[rsp+rax]
 mov esi,32
 call flash_sum_wave_f32
 addss xmm0,[rsp+2048]
 movss [rsp+2048],xmm0
 inc ebx
 cmp ebx,16
 jb .Lgroup_wave
 add rsp,2064
 pop r13
 pop r12
 pop rbx
 ret
