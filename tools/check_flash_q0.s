.intel_syntax noprefix
# Independent CPU references for the canonical q0 run contract:
# probe-recipe recipe.rs dot_run and emit_run_decoder (pre-build source),
# model-rounded coefficients, 32 ascending F32 FMAs, then selector folding.
.section .rodata
.balign 4
.Lq4_pattern:
.word 0x3c00
.byte 0x80,0x91,0xa2,0xb3,0xc4,0xd5,0xe6,0xf7,0x08,0x19,0x2a,0x3b,0x4c,0x5d,0x6e,0x7f
.Lq4_expected: .float -8,-7,-6,-5,-4,-3,-2,-1,0,1,2,3,4,5,6,7,0,1,2,3,4,5,6,7,-8,-7,-6,-5,-4,-3,-2,-1
.Lq5_pattern:
.word 0x3c00
.long 0x80018001
.fill 16,1,0xf0
.Lq5_expected:
.float 0
.fill 14,4,0xc1800000
.float 0,15
.fill 14,4,0xbf800000
.float 15
.Lq4_runs:
.word 0x3e00
.fill 16,1,0x99
.word 0x3c00
.fill 16,1,0x99
.Lq5_runs:
.word 0x3e00
.long 0xffffffff
.fill 16,1,0x11
.word 0x3c00
.long 0xffffffff
.fill 16,1,0x11
.Lx:
.float 16777216,1,-16777216,1
.fill 28,4,0
.float 16777216,1,-16777216,1
.fill 28,4,0
.Lscale_factor: .float 1.5
.Lpass: .asciz "PASS canonical q0 CPU references decoded=64 unit=32 coefficient_rounding=1 ordered_FMA=1 unit_fold=1 negative_order_controls=2 cuda=0"
.Lbad: .asciz "FAIL q0 reference type=%lu stage=%lu column=%lu\n"
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,24
 mov ebx,2
.Ltype:
 mov ebp,1
 lea r12,[rip+.Lq4_pattern]
 lea r13,[rip+.Lq4_expected]
 cmp ebx,2
 je 1f
 lea r12,[rip+.Lq5_pattern]
 lea r13,[rip+.Lq5_expected]
1:
 xor r14d,r14d
.Ldecode:
 mov rdi,r12
 mov esi,r14d
 mov edx,ebx
 call .Lvalue
 movd eax,xmm0
 cmp eax,[r13+r14*4]
 jne .Lfail
 inc r14
 cmp r14,32
 jb .Ldecode
 mov ebp,2
 lea r12,[rip+.Lq4_runs]
 cmp ebx,2
 je 1f
 lea r12,[rip+.Lq5_runs]
1:
 mov rdi,r12
 lea rsi,[rip+.Lx]
 mov edx,ebx
 call .Lrun32
 movd eax,xmm0
 # FMA of model-rounded 1.5 coefficients yields 3.5. Applying d after
 # the unscaled dot would yield 1.5; a tree fold yields another value.
 cmp eax,0x40600000
 jne .Lfail
 movss [rsp],xmm0
 mov ebp,3
 lea rdi,[r12+18]
 cmp ebx,2
 je 1f
 lea rdi,[r12+22]
1:
 lea rsi,[rip+.Lx+128]
 mov edx,ebx
 call .Lrun32
 movd eax,xmm0
 cmp eax,0x3f800000
 jne .Lfail
 movss [rsp+8],xmm0
 mulss xmm0,[rip+.Lscale_factor]
 movd eax,xmm0
 cmp eax,0x3fc00000
 jne .Lfail
 ucomiss xmm0,[rsp]
 je .Lfail
 movss xmm0,[rsp+8]
 addss xmm0,[rsp]
 movd eax,xmm0
 cmp eax,0x40900000
 jne .Lfail
 movss [rsp+4],xmm0
 lea rdi,[r12+18]
 cmp ebx,2
 je 1f
 lea rdi,[r12+22]
1:
 lea rsi,[rip+.Lx+128]
 mov edx,ebx
 movss xmm2,[rsp]
 call .Lrun32_seed
 movd eax,xmm0
 cmp eax,0x40a00000
 jne .Lfail
 ucomiss xmm0,[rsp+4]
 je .Lfail
 # A unit must reset its sum. Continuing one 64-value FMA stream yields5,
 # while a team of one folds the two completed unit sums to4.5.
 cmp ebx,6
 je .Ldone
 mov ebx,6
 jmp .Ltype
.Ldone:
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lout
.Lfail:
 lea rdi,[rip+.Lbad]
 mov rsi,rbx
 mov rdx,rbp
 mov rcx,r14
 xor eax,eax
 call printf@PLT
 mov eax,1
.Lout:
 add rsp,24
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.Lvalue:
 push rbx
 push r12
 push r13
 mov rbx,rdi
 mov r12d,esi
 mov r13d,edx
 movzx edi,word ptr [rbx]
 call weight_half
 mov eax,r12d
 and eax,15
 cmp r13d,2
 jne .Lq5
 movzx edx,byte ptr [rbx+rax+2]
 mov ecx,r12d
 and ecx,16
 shr ecx,2
 shr edx,cl
 and edx,15
 sub edx,8
 jmp .Lscale
.Lq5:
 movzx edx,byte ptr [rbx+rax+6]
 mov ecx,r12d
 and ecx,16
 shr ecx,2
 shr edx,cl
 and edx,15
 mov eax,[rbx+2]
 mov ecx,r12d
 shr eax,cl
 and eax,1
 shl eax,4
 or edx,eax
 sub edx,16
.Lscale:
 cvtsi2ss xmm1,edx
 mulss xmm0,xmm1
 pop r13
 pop r12
 pop rbx
 ret
.Lrun32:
 pxor xmm2,xmm2
.Lrun32_seed:
 push rbx
 push r12
 push r13
 push r14
 sub rsp,24
 mov rbx,rdi
 mov r12,rsi
 mov r13d,edx
 xor r14d,r14d
 movss [rsp],xmm2
.Lrun_step:
 mov rdi,rbx
 mov esi,r14d
 mov edx,r13d
 call .Lvalue
 movss xmm1,[r12+r14*4]
 movss xmm2,[rsp]
 call fmaf@PLT
 movss [rsp],xmm0
 inc r14
 cmp r14,32
 jb .Lrun_step
 add rsp,24
 pop r14
 pop r13
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
