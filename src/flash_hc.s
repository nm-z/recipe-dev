.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.align 16
.Lhc_sign: .long 0x80000000,0,0,0
.Lhc_one: .float 1.0
.Lhc_quarter: .float 0.25
.Lhc_two: .float 2.0
.text
# flash_hc_mix(graph, layer, input_wide, first_slot, has_inject).
# Outputs FG_MIX and, when requested, FG_INJECT. Preserves residual buffers.
.globl flash_hc_mix
.type flash_hc_mix,@function
flash_hc_mix:
 push rbp
 mov rbp,rsp
 push rbx
 push r12
 push r13
 push r14
 push r15
 sub rsp,24
 mov r12,rdi
 mov r13,rsi
 mov r14,rdx
 mov r15d,ecx
 mov [rsp+8],r8d
 cmp ecx,FL_NSLOTS-3
 ja .Lhm_bad
 mov edx,ecx
 call flash_small
 test rax,rax
 jz .Lhm_bad
 lea rdi,[r12+FG_XN]
 mov rsi,r14
 mov rdx,rax
 call flash_hc_norm
 mov rdi,r12
 mov rsi,[r13+r15*8+8]
 xor edx,edx
 lea rcx,[r12+FG_XN]
 lea r8,[r12+FG_LOW]
 mov r9,(10240<<32)|320
 call flash_graph_mv
 test eax,eax
 jnz .Lhm_return
 xor ebx,ebx
.Lhm_silu:
 movss xmm0,[r12+FG_LOW+rbx*4]
 mulss xmm0,[rip+.Lhc_quarter]
 movss [rsp],xmm0
 xorps xmm0,[rip+.Lhc_sign]
 call expf@PLT
 addss xmm0,[rip+.Lhc_one]
 movss xmm1,[rsp]
 divss xmm1,xmm0
 movss [r12+FG_LOW+rbx*4],xmm1
 inc ebx
 cmp ebx,320
 jb .Lhm_silu
 mov rdi,r12
 mov rsi,[r13+r15*8+16]
 xor edx,edx
 lea rcx,[r12+FG_LOW]
 lea r8,[r12+FG_HCGATE]
 mov r9,(320<<32)|10240
 call flash_graph_mv
 test eax,eax
 jnz .Lhm_return
 xor ebx,ebx
.Lhm_sigmoid:
 movss xmm0,[r12+FG_HCGATE+rbx*4]
 xorps xmm0,[rip+.Lhc_sign]
 call expf@PLT
 addss xmm0,[rip+.Lhc_one]
 movss xmm1,[rip+.Lhc_one]
 divss xmm1,xmm0
 movss [r12+FG_HCGATE+rbx*4],xmm1
 inc ebx
 cmp ebx,10240
 jb .Lhm_sigmoid
 xor ecx,ecx
.Lhm_reduce:
 pxor xmm0,xmm0
 mov eax,ecx
 mov edx,4
.Lhm_stream:
 movss xmm1,[r12+FG_XN+rax*4]
 mulss xmm1,[r12+FG_HCGATE+rax*4]
 addss xmm0,xmm1
 add eax,2560
 dec edx
 jnz .Lhm_stream
 mulss xmm0,[rip+.Lhc_quarter]
 movss [r12+FG_MIX+rcx*4],xmm0
 inc ecx
 cmp ecx,2560
 jb .Lhm_reduce
 xor eax,eax
 cmp dword ptr [rsp+8],0
 je .Lhm_return
 cmp r15d,FL_NSLOTS-4
 ja .Lhm_bad
 mov rdi,r12
 mov rsi,[r13+r15*8+24]
 xor edx,edx
 lea rcx,[r12+FG_XN]
 lea r8,[r12+FG_INJECT]
 mov r9,(10240<<32)|4
 call flash_graph_mv
 jmp .Lhm_return
.Lhm_bad:
 mov eax,-22
.Lhm_return:
 add rsp,24
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbx
 pop rbp
 ret
.size flash_hc_mix,.-flash_hc_mix

# flash_hc_combine(residual_wide, block_2560, inject_4).
.globl flash_hc_combine
.type flash_hc_combine,@function
flash_hc_combine:
 push rbx
 push r12
 push r13
 push r14
 sub rsp,8
 mov r12,rdi
 mov r13,rsi
 mov r14,rdx
 xor ebx,ebx
.Lhc_stream:
 movss xmm0,[r14+rbx*4]
 mulss xmm0,[rip+.Lhc_quarter]
 xorps xmm0,[rip+.Lhc_sign]
 call expf@PLT
 addss xmm0,[rip+.Lhc_one]
 movss xmm1,[rip+.Lhc_two]
 divss xmm1,xmm0
 shufps xmm1,xmm1,0
 xor ecx,ecx
.Lhc_add:
 movups xmm0,[r13+rcx*4]
 mulps xmm0,xmm1
 movups xmm2,[r12+rcx*4]
 addps xmm2,xmm0
 movups [r12+rcx*4],xmm2
 add ecx,4
 cmp ecx,2560
 jb .Lhc_add
 add r12,2560*4
 inc ebx
 cmp ebx,4
 jb .Lhc_stream
 xor eax,eax
 add rsp,8
 pop r14
 pop r13
 pop r12
 pop rbx
 ret
.size flash_hc_combine,.-flash_hc_combine
.section .note.GNU-stack,"",@progbits
