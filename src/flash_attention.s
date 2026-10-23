.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Lattn_scale: .float 0.0625
.Lone: .float 1.0
.Lbase: .float 10000000.0
.Lexponent: .float -0.03125
.Lminimum: .long 0xff7fffff
.text
.globl flash_attention
.type flash_attention,@function
# CPU reference attention. Cache length must equal the current token position.
flash_attention:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 104
 mov r12, rdi
 mov r13, rsi
 mov r14, rdx
 mov [rsp], rcx
 test rdi, rdi
 jz .Lattn_invalid
 test rsi, rsi
 jz .Lattn_invalid
 test rdx, rdx
 jz .Lattn_invalid
 test rcx, rcx
 jz .Lattn_invalid
 mov rax, [r12+FG_MAXCTX]
 test rax, rax
 jz .Lattn_invalid
 cmp rax, FLASH_MAXCTX
 ja .Lattn_invalid
 mov rdx, [r12+FG_POS]
 cmp rdx, rax
 jae .Lattn_invalid
 cmp rdx, [r13+FL_KVLEN]
 jne .Lattn_invalid
 mov [rsp+8], rdx
 cmp qword ptr [r13+FL_KCACHE], 0
 jne .Lattn_v_alloc
 mov rdi, rax
 mov esi, 512*4
 call calloc@PLT
 test rax, rax
 jz .Lattn_nomem
 mov [r13+FL_KCACHE], rax
.Lattn_v_alloc:
 cmp qword ptr [r13+FL_VCACHE], 0
 jne .Lattn_project
 mov rdi, [r12+FG_MAXCTX]
 mov esi, 512*4
 call calloc@PLT
 test rax, rax
 jz .Lattn_nomem
 mov [r13+FL_VCACHE], rax
.Lattn_project:
 mov rdi, r12
 mov rsi, [r13+FL_Q*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_TEMP]
 mov r9, (2560<<32)|12288
 call flash_graph_mv
 test eax, eax
 jnz .Lattn_return
 mov rdi, r12
 mov rsi, [r13+FL_K*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_K]
 mov r9, (2560<<32)|512
 call flash_graph_mv
 test eax, eax
 jnz .Lattn_return
 mov rdi, r12
 mov rsi, [r13+FL_V*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_V]
 mov r9, (2560<<32)|512
 call flash_graph_mv
 test eax, eax
 jnz .Lattn_return
 xor ebx, ebx
.Lattn_split:
 mov rax, rbx
 shl rax, 11
 lea rsi, [r12+rax+FG_TEMP]
 mov rax, rbx
 shl rax, 10
 lea rdi, [r12+rax+FG_Q]
 mov ecx, 256
 rep movsd
 mov rax, rbx
 shl rax, 10
 lea rdi, [r12+rax+FG_ATTN_GATE]
 mov ecx, 256
 rep movsd
 inc rbx
 cmp rbx, 24
 jb .Lattn_split
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_Q_NORM
 call flash_small
 test rax, rax
 jz .Lattn_invalid
 mov [rsp+16], rax
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_K_NORM
 call flash_small
 test rax, rax
 jz .Lattn_invalid
 mov [rsp+24], rax
 xor ebx, ebx
.Lattn_q_norm:
 mov rax, rbx
 shl rax, 10
 lea r14, [r12+rax+FG_Q]
 mov rdi, r14
 mov rsi, r14
 mov rdx, [rsp+16]
 mov ecx, 256
 call flash_rms
 test eax, eax
 jnz .Lattn_return
 mov rdi, r14
 mov rsi, [rsp+8]
 call flash_attention_rope
 inc rbx
 cmp rbx, 24
 jb .Lattn_q_norm
 xor ebx, ebx
.Lattn_k_norm:
 mov rax, rbx
 shl rax, 10
 lea r14, [r12+rax+FG_K]
 mov rdi, r14
 mov rsi, r14
 mov rdx, [rsp+24]
 mov ecx, 256
 call flash_rms
 test eax, eax
 jnz .Lattn_return
 mov rdi, r14
 mov rsi, [rsp+8]
 call flash_attention_rope
 inc rbx
 cmp rbx, 2
 jb .Lattn_k_norm
 # Append the normalized and rotated K and the unmodified V.
 mov rax, [rsp+8]
 shl rax, 11
 mov rdi, [r13+FL_KCACHE]
 add rdi, rax
 lea rsi, [r12+FG_K]
 mov ecx, 512
 rep movsd
 mov rax, [rsp+8]
 shl rax, 11
 mov rdi, [r13+FL_VCACHE]
 add rdi, rax
 lea rsi, [r12+FG_V]
 mov ecx, 512
 rep movsd
 mov rax, [rsp+8]
 inc rax
 mov [r13+FL_KVLEN], rax
 mov [rsp+32], rax
 xor ebx, ebx
.Lattn_head:
 mov rax, rbx
 shl rax, 10
 lea r14, [r12+rax+FG_Q]
 lea r15, [r12+rax+FG_ATTN_OUT]
 mov rdi, r15
 xor eax, eax
 mov ecx, 256
 rep stosd
 mov eax, ebx
 xor edx, edx
 mov ecx, 12
 div ecx
 shl rax, 10
 mov [rsp+40], rax
 movss xmm4, [rip+.Lminimum]
 xor ebp, ebp
.Lattn_score:
 mov rax, rbp
 shl rax, 11
 add rax, [rsp+40]
 add rax, [r13+FL_KCACHE]
 xor ecx, ecx
 pxor xmm0, xmm0
.Lattn_dot:
 movss xmm1, [r14+rcx*4]
 mulss xmm1, [rax+rcx*4]
 addss xmm0, xmm1
 inc rcx
 cmp rcx, 256
 jb .Lattn_dot
 mulss xmm0, [rip+.Lattn_scale]
 movss [r12+rbp*4+FG_SCORES], xmm0
 maxss xmm4, xmm0
 inc rbp
 cmp rbp, [rsp+32]
 jb .Lattn_score
 movss [rsp+48], xmm4
 mov dword ptr [rsp+52], 0
 xor ebp, ebp
.Lattn_exp:
 movss xmm0, [r12+rbp*4+FG_SCORES]
 subss xmm0, [rsp+48]
 call expf@PLT
 movss [r12+rbp*4+FG_SCORES], xmm0
 addss xmm0, [rsp+52]
 movss [rsp+52], xmm0
 inc rbp
 cmp rbp, [rsp+32]
 jb .Lattn_exp
 xor ebp, ebp
.Lattn_weight:
 movss xmm0, [r12+rbp*4+FG_SCORES]
 divss xmm0, [rsp+52]
 mov rax, rbp
 shl rax, 11
 add rax, [rsp+40]
 add rax, [r13+FL_VCACHE]
 xor ecx, ecx
.Lattn_value:
 movss xmm1, [rax+rcx*4]
 mulss xmm1, xmm0
 addss xmm1, [r15+rcx*4]
 movss [r15+rcx*4], xmm1
 inc rcx
 cmp rcx, 256
 jb .Lattn_value
 inc rbp
 cmp rbp, [rsp+32]
 jb .Lattn_weight
 inc rbx
 cmp rbx, 24
 jb .Lattn_head
 xor ebx, ebx
.Lattn_gate:
 xorps xmm0, xmm0
 subss xmm0, [r12+rbx*4+FG_ATTN_GATE]
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rip+.Lone]
 divss xmm1, xmm0
 mulss xmm1, [r12+rbx*4+FG_ATTN_OUT]
 movss [r12+rbx*4+FG_ATTN_OUT], xmm1
 inc rbx
 cmp rbx, 6144
 jb .Lattn_gate
 mov rdi, r12
 mov rsi, [r13+FL_ATTN_OUT*8]
 xor edx, edx
 lea rcx, [r12+FG_ATTN_OUT]
 mov r8, [rsp]
 mov r9, (6144<<32)|2560
 call flash_graph_mv
 jmp .Lattn_return
.Lattn_nomem:
 mov eax, -12
 jmp .Lattn_return
.Lattn_invalid:
 mov eax, -22
.Lattn_return:
 add rsp, 104
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.size flash_attention,.-flash_attention

# Rotate the first 64 channels as two halves of 32, as in the scalar oracle.
flash_attention_rope:
 push rbx
 push r12
 push r13
 sub rsp, 16
 mov r12, rdi
 mov r13, rsi
 xor ebx, ebx
.Lrope_pair:
 cvtsi2ss xmm1, ebx
 mulss xmm1, [rip+.Lexponent]
 movss xmm0, [rip+.Lbase]
 call powf@PLT
 cvtsi2ss xmm1, r13
 mulss xmm0, xmm1
 lea rdi, [rsp]
 lea rsi, [rsp+4]
 call sincosf@PLT
 movss xmm0, [r12+rbx*4]
 movss xmm1, [r12+rbx*4+128]
 movss xmm2, xmm0
 mulss xmm2, [rsp+4]
 movss xmm3, xmm1
 mulss xmm3, [rsp]
 subss xmm2, xmm3
 mulss xmm0, [rsp]
 mulss xmm1, [rsp+4]
 addss xmm0, xmm1
 movss [r12+rbx*4], xmm2
 movss [r12+rbx*4+128], xmm0
 inc rbx
 cmp rbx, 32
 jb .Lrope_pair
 add rsp, 16
 pop r13
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
