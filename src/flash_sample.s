.intel_syntax noprefix
.section .rodata
.Lunit53: .double 0.00000000000000011102230246251565404236316680908203125
.text
# flash_sample(logits, count, weights_scratch, rng_state, temperature_f32).
# Stable softmax, FP64 probability accumulation, and xorshift64* draws.
# Temperature zero chooses the lowest maximizing ID. Nonfinite input returns -1.
.globl flash_sample
.type flash_sample,@function
flash_sample:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,40
 mov r12,rdi
 mov r13,rsi
 mov r14,rdx
 mov r15,rcx
 movd eax,xmm0
 mov [rsp],eax
 and eax,0x7fffffff
 cmp eax,0x7f800000
 jae .Lsbad
 test dword ptr [rsp],0x80000000
 jnz .Lsbad
 call flash_argmax
 test rax,rax
 js .Lsbad
 mov rbp,rax
 cmp dword ptr [rsp],0
 je .Lsargmax
 test r14,r14
 jz .Lsbad
 test r15,r15
 jz .Lsbad
 movss xmm0,[r12+rax*4]
 movss [rsp+4],xmm0
 mov qword ptr [rsp+8],0
 xor ebx,ebx
.Lsexp:
 movss xmm0,[r12+rbx*4]
 subss xmm0,[rsp+4]
 divss xmm0,[rsp]
 call expf@PLT
 movss [r14+rbx*4],xmm0
 cvtss2sd xmm0,xmm0
 addsd xmm0,[rsp+8]
 movsd [rsp+8],xmm0
 inc rbx
 cmp rbx,r13
 jb .Lsexp
 mov rax,[r15]
 test rax,rax
 jnz .Lsrng
 movabs rax,0x9e3779b97f4a7c15
.Lsrng:
 mov rdx,rax
 shr rdx,12
 xor rax,rdx
 mov rdx,rax
 shl rdx,25
 xor rax,rdx
 mov rdx,rax
 shr rdx,27
 xor rax,rdx
 mov [r15],rax
 movabs rdx,2685821657736338717
 imul rax,rdx
 shr rax,11
 cvtsi2sd xmm0,rax
 mulsd xmm0,[rip+.Lunit53]
 mulsd xmm0,[rsp+8]
 pxor xmm1,xmm1
 xor ebx,ebx
.Lschoose:
 cvtss2sd xmm2,[r14+rbx*4]
 addsd xmm1,xmm2
 ucomisd xmm1,xmm0
 ja .Lschosen
 inc rbx
 cmp rbx,r13
 jb .Lschoose
.Lsargmax:
 mov rax,rbp
 jmp .Lsreturn
.Lschosen:
 mov rax,rbx
 jmp .Lsreturn
.Lsbad:
 mov rax,-1
.Lsreturn:
 add rsp,40
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.size flash_sample,.-flash_sample
.section .note.GNU-stack,"",@progbits
