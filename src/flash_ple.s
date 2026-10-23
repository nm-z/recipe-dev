.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.balign 8
.Lmult: .quad 23703573157769,20109073645365,8052911324071
.Loffsets: .quad 0,20000003,40000026,60000059,80000106,100000165,120000228,140000297,160000374,180000455,200000548,220000655,240000802,260000955,280001114,300001275
.Lvocab: .quad 20000003,20000023,20000033,20000047,20000059,20000063,20000069,20000077,20000081,20000093,20000107,20000147,20000153,20000159,20000161,20000171
.Lone: .float 1.0
.Lwidth: .float 2560.0
.Leps: .float 0.000001
.equ PLE_EOS,248044
.text
.globl flash_ple
.type flash_ple,@function
flash_ple:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 72
 mov r12, rdi
 mov r13, rsi
 test rdi, rdi
 jz .Lple_invalid
 test rsi, rsi
 jz .Lple_invalid
 mov rax, [r12+FG_POS]
 cmp rax, FLASH_MAXCTX
 jae .Lple_invalid
 cmp rax, [r12+FG_MAXCTX]
 jae .Lple_invalid
 mov r14, [r12+rax*8+FG_TOKENS]
 mov r15d, PLE_EOS
 mov edx, PLE_EOS
 test rax, rax
 jz .Lple_hash
 mov r15, [r12+rax*8+FG_TOKENS-8]
 cmp r15, PLE_EOS
 je .Lple_hash
 cmp rax, 2
 jb .Lple_hash
 mov rdx, [r12+rax*8+FG_TOKENS-16]
.Lple_hash:
 imul r14, [rip+.Lmult]
 imul r15, [rip+.Lmult+8]
 xor r14, r15
 mov [rsp], r14
 imul rdx, [rip+.Lmult+16]
 xor r14, rdx
 mov [rsp+8], r14
 xor ebx, ebx
.Lple_row:
 mov rax, [rsp]
 cmp rbx, 8
 jb 1f
 mov rax, [rsp+8]
1:
 lea rdi, [rip+.Lvocab]
 xor edx, edx
 div qword ptr [rdi+rbx*8]
 lea rdi, [rip+.Loffsets]
 add rdx, [rdi+rbx*8]
 mov rcx, rdx
 mov rdi, [r12+FG_ENGINE]
 mov rsi, [r12+FG_PLE]
 xor edx, edx
 imul rax, rbx, 160*4
 lea r8, [r12+rax+FG_PLEEMB]
 call flash_row
 test eax, eax
 jnz .Lple_return
 inc rbx
 cmp rbx, 16
 jb .Lple_row
 mov rdi, r12
 mov rsi, [r13+FL_PLE_KEY*8]
 xor edx, edx
 lea rcx, [r12+FG_PLEEMB]
 lea r8, [r12+FG_PLEKEY]
 mov r9, (2560<<32)|10240
 call flash_graph_mv
 test eax, eax
 jnz .Lple_return
 mov rdi, r12
 mov rsi, [r13+FL_PLE_VALUE*8]
 xor edx, edx
 lea rcx, [r12+FG_PLEEMB]
 lea r8, [r12+FG_PLEVALUE]
 mov r9, (2560<<32)|2560
 call flash_graph_mv
 test eax, eax
 jnz .Lple_return
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_PLE_NORM_KEY
 call flash_small
 test rax, rax
 jz .Lple_invalid
 mov rdx, rax
 lea rdi, [r12+FG_PLEKEY]
 mov rsi, rdi
 call flash_hc_norm
 test eax, eax
 jnz .Lple_return
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_PLE_NORM_QUERY
 call flash_small
 test rax, rax
 jz .Lple_invalid
 mov rdx, rax
 lea rdi, [r12+FG_PLEQUERY]
 lea rsi, [r12+FG_RES]
 call flash_hc_norm
 test eax, eax
 jnz .Lple_return
 xor ebx, ebx
.Lple_stream:
 imul rax, rbx, 2560*4
 lea r14, [r12+rax+FG_PLEKEY]
 lea r15, [r12+rax+FG_PLEQUERY]
 xor ecx, ecx
 pxor xmm0, xmm0
.Lple_dot:
 movss xmm1, [r14+rcx*4]
 mulss xmm1, [r15+rcx*4]
 addss xmm0, xmm1
 inc rcx
 cmp rcx, 2560
 jb .Lple_dot
 movss xmm1, [rip+.Lwidth]
 sqrtss xmm1, xmm1
 divss xmm0, xmm1
 movss [rsp+16], xmm0
 movd eax, xmm0
 and eax, 0x7fffffff
 movd xmm0, eax
 maxss xmm0, [rip+.Leps]
 sqrtss xmm0, xmm0
 pxor xmm1, xmm1
 ucomiss xmm1, [rsp+16]
 jb .Lple_gate_positive
 ja .Lple_gate_negative
 pxor xmm0, xmm0
 jmp .Lple_gate_exp
.Lple_gate_negative:
 movd eax, xmm0
 xor eax, 0x80000000
 movd xmm0, eax
.Lple_gate_positive:
.Lple_gate_exp:
 # sigmoid(sign(dot)*sqrt(max(abs(dot),epsilon))).
 pxor xmm1, xmm1
 subss xmm1, xmm0
 movss xmm0, xmm1
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rip+.Lone]
 divss xmm1, xmm0
 imul rax, rbx, 2560*4
 lea rdi, [r12+rax+FG_PLEGATED]
 xor ecx, ecx
.Lple_gated_value:
 movss xmm0, [r12+rcx*4+FG_PLEVALUE]
 mulss xmm0, xmm1
 movss [rdi+rcx*4], xmm0
 inc rcx
 cmp rcx, 2560
 jb .Lple_gated_value
 inc rbx
 cmp rbx, 4
 jb .Lple_stream
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_PLE_NORM_CONV
 call flash_small
 test rax, rax
 jz .Lple_invalid
 mov rdx, rax
 lea rdi, [r12+FG_PLENORM]
 lea rsi, [r12+FG_PLEGATED]
 call flash_hc_norm
 test eax, eax
 jnz .Lple_return
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_PLE_CONV
 call flash_small
 test rax, rax
 jz .Lple_invalid
 mov r14, rax
 xor ebx, ebx
.Lple_conv:
 # Dilated taps select history columns 0, 3, 6, then the current input.
 pxor xmm0, xmm0
 movss xmm1, [r12+rbx*4+FG_PLEHIST]
 mov rax, rbx
 shl rax, 4
 mulss xmm1, [r14+rax]
 addss xmm0, xmm1
 movss xmm1, [r12+rbx*4+FG_PLEHIST+3*10240*4]
 mulss xmm1, [r14+rax+4]
 addss xmm0, xmm1
 movss xmm1, [r12+rbx*4+FG_PLEHIST+6*10240*4]
 mulss xmm1, [r14+rax+8]
 addss xmm0, xmm1
 movss xmm1, [r12+rbx*4+FG_PLENORM]
 mulss xmm1, [r14+rax+12]
 addss xmm0, xmm1
 movss [rsp+24], xmm0
 pxor xmm1, xmm1
 subss xmm1, xmm0
 movss xmm0, xmm1
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rsp+24]
 divss xmm1, xmm0
 # Preserve the reference order: res += gated + conv.
 addss xmm1, [r12+rbx*4+FG_PLEGATED]
 addss xmm1, [r12+rbx*4+FG_RES]
 movss [r12+rbx*4+FG_RES], xmm1
 inc rbx
 cmp rbx, 10240
 jb .Lple_conv
 lea rdi, [r12+FG_PLEHIST]
 lea rsi, [r12+FG_PLEHIST+10240*4]
 mov edx, 8*10240*4
 call memmove@PLT
 lea rdi, [r12+FG_PLEHIST+8*10240*4]
 lea rsi, [r12+FG_PLENORM]
 mov ecx, 10240
 rep movsd
 xor eax, eax
 jmp .Lple_return
.Lple_invalid:
 mov eax, -22
.Lple_return:
 add rsp, 72
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.size flash_ple,.-flash_ple
.section .note.GNU-stack,"",@progbits
