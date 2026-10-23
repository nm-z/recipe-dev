.intel_syntax noprefix
.section .rodata
base: .float 10000000.0
exponent: .float -0.03125
fmt: .asciz "theta_scale_f32_bits=0x%08x base_f32_bits=0x4b189680 dims=64\n"
.text
.globl main
main:
 sub rsp,8
 movss xmm0,[rip+base]
 movss xmm1,[rip+exponent]
 call powf@PLT
 movd esi,xmm0
 lea rdi,[rip+fmt]
 xor eax,eax
 call printf@PLT
 xor eax,eax
 add rsp,8
 ret
.section .note.GNU-stack,"",@progbits
