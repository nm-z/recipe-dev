.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Lattn_scale: .float 0.0625
.Lone: .float 1.0
.Lbase: .float 10000000.0
.Lexponent: .float -0.03125
.Lminimum: .long 0xff7fffff
.Lnegative_inf: .long 0xff800000
.text
.globl flash_attention
.type flash_attention,@function
# CPU reference attention. Cache length must equal the current token position.
flash_attention:
 mov r8d,1
 jmp .Lattn_enter
.globl flash_attention_full
flash_attention_full:
 xor r8d,r8d
.Lattn_enter:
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
 mov [rsp+88],r8d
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
 mov esi, FLASH_KV_ROW_BYTES
 call calloc@PLT
 test rax, rax
 jz .Lattn_nomem
 mov [r13+FL_KCACHE], rax
.Lattn_v_alloc:
 cmp qword ptr [r13+FL_VCACHE], 0
 jne .Lattn_project
 mov rdi, [r12+FG_MAXCTX]
 mov esi, FLASH_KV_ROW_BYTES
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
 # Append FP16-rounded normalized/rotated K and unmodified V.
 mov rax, [rsp+8]
 shl rax, 10
 mov [rsp+56], rax
 xor ebx, ebx
.Lattn_cache_half:
 movss xmm0, [r12+FG_K+rbx*4]
 call flash_f32_to_half
 mov rdx, [r13+FL_KCACHE]
 add rdx, [rsp+56]
 mov [rdx+rbx*2], ax
 movss xmm0, [r12+FG_V+rbx*4]
 call flash_f32_to_half
 mov rdx, [r13+FL_VCACHE]
 add rdx, [rsp+56]
 mov [rdx+rbx*2], ax
 inc ebx
 cmp ebx, 512
 jb .Lattn_cache_half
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
 shl rax, 9
 mov [rsp+40], rax
 movss xmm4, [rip+.Lminimum]
 movss [rsp+48],xmm4
 xor ebp, ebp
.Lattn_score:
 mov rax, rbp
 shl rax, 10
 add rax, [rsp+40]
 add rax, [r13+FL_KCACHE]
 mov [rsp+64], rax
 cmp dword ptr [rsp+88],0
 je .Lattn_dot_full
 mov rdi,r14
 mov rsi,rax
 mov edx,256
 call flash_attention_key_step
 jmp .Lattn_score_store
.Lattn_dot_full:
 mov qword ptr [rsp+72], 0
 mov dword ptr [rsp+80], 0
.Lattn_dot:
 mov rax, [rsp+64]
 mov rcx, [rsp+72]
 movzx edi, word ptr [rax+rcx*2]
 call flash_half_to_f32
 mov rcx, [rsp+72]
 mulss xmm0, [r14+rcx*4]
 addss xmm0, [rsp+80]
 movss [rsp+80], xmm0
 inc qword ptr [rsp+72]
 cmp qword ptr [rsp+72], 256
 jb .Lattn_dot
.Lattn_score_store:
 mulss xmm0, [rip+.Lattn_scale]
 movss [r12+rbp*4+FG_SCORES], xmm0
 movss xmm4,[rsp+48]
 maxss xmm4, xmm0
 movss [rsp+48],xmm4
 inc rbp
 cmp rbp, [rsp+32]
 jb .Lattn_score
 cmp dword ptr [rsp+88],0
 je .Lattn_full
 mov dword ptr [rsp+52], 0
 xor ebp, ebp
.Lattn_exp:
 movss xmm0, [r12+rbp*4+FG_SCORES]
 subss xmm0, [rsp+48]
 call flash_state_expf
 movss [r12+rbp*4+FG_SCORES], xmm0
 inc rbp
 cmp rbp, [rsp+32]
 jb .Lattn_exp
 lea rdi,[r12+FG_SCORES]
 mov rsi,[rsp+32]
 call flash_sum_group_f32
 movss [rsp+52],xmm0
 xor ebp, ebp
.Lattn_weight:
 movss xmm0, [r12+rbp*4+FG_SCORES]
 divss xmm0, [rsp+52]
 movss [r12+rbp*4+FG_SCORES],xmm0
 inc rbp
 cmp rbp,[rsp+32]
 jb .Lattn_weight
 xor ebp,ebp
.Lattn_step_dimension:
 lea rdi,[r12+FG_SCORES]
 mov rsi,[r13+FL_VCACHE]
 add rsi,[rsp+40]
 lea rsi,[rsi+rbp*2]
 mov rdx,[rsp+32]
 mov ecx,FLASH_KV_ROW_BYTES
 call flash_attention_value_step
 movss [r15+rbp*4],xmm0
 inc ebp
 cmp ebp,256
 jb .Lattn_step_dimension
 jmp .Lattn_next_head
.Lattn_next_head:
 inc rbx
 cmp rbx, 24
 jb .Lattn_head
 jmp .Lattn_apply_gate
.Lattn_full:
 # Canonical full96-context schedule has key tile1. Accumulate raw
 # numerator/denominator with the old-maximum rescale, then divide once.
 mov eax,[rip+.Lnegative_inf]
 mov [rsp+48],eax
 mov dword ptr [rsp+52],0
 xor ebp,ebp
.Lattn_full_key:
 movss xmm0,[r12+rbp*4+FG_SCORES]
 movss [rsp+84],xmm0
 maxss xmm0,[rsp+48]
 movss [rsp+64],xmm0
 movss xmm0,[rsp+48]
 subss xmm0,[rsp+64]
 call flash_state_expf
 movss [rsp+56],xmm0
 mulss xmm0,[rsp+52]
 movss [rsp+52],xmm0
 movss xmm0,[rsp+84]
 subss xmm0,[rsp+64]
 call flash_state_expf
 movss [rsp+80],xmm0
 addss xmm0,[rsp+52]
 movss [rsp+52],xmm0
 mov rax,rbp
 shl rax,10
 add rax,[rsp+40]
 add rax,[r13+FL_VCACHE]
 mov [rsp+96],rax
 mov qword ptr [rsp+72],0
.Lattn_full_channel:
 mov rax,[rsp+96]
 mov rcx,[rsp+72]
 movzx edi,word ptr [rax+rcx*2]
 call flash_half_to_f32
 mov rcx,[rsp+72]
 mulss xmm0,[rsp+80]
 movss xmm1,[r15+rcx*4]
 mulss xmm1,[rsp+56]
 addss xmm0,xmm1
 movss [r15+rcx*4],xmm0
 inc qword ptr [rsp+72]
 cmp qword ptr [rsp+72],256
 jb .Lattn_full_channel
 mov eax,[rsp+64]
 mov [rsp+48],eax
 inc rbp
 cmp rbp,[rsp+32]
 jb .Lattn_full_key
 xor ecx,ecx
.Lattn_full_divide:
 movss xmm0,[r15+rcx*4]
 divss xmm0,[rsp+52]
 movss [r15+rcx*4],xmm0
 inc ecx
 cmp ecx,256
 jb .Lattn_full_divide
 jmp .Lattn_next_head
.Lattn_apply_gate:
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

# Rotate the first 64 channels as two halves of 32. Canonical stored profile
# starts theta at the F32 position and rounds every chained multiplication.
flash_attention_rope:
 push rbx
 push r12
 push r13
 sub rsp, 48
 mov r12, rdi
 mov r13, rsi
 movss xmm0, [rip+.Lbase]
 movss xmm1, [rip+.Lexponent]
 call powf@PLT
 movss [rsp+8], xmm0
 cvtsi2ss xmm0, r13
 movss [rsp+12], xmm0
 xor ebx, ebx
.Lrope_pair:
 movss xmm0, [rsp+12]
 lea rdi, [rsp]
 lea rsi, [rsp+4]
 call sincosf@PLT
 movss xmm0, [r12+rbx*4]
 movss xmm1, [r12+rbx*4+128]
 movss [rsp+16],xmm0
 movss [rsp+20],xmm1
 movss xmm2,xmm1
 mulss xmm2,[rsp]
 movd eax,xmm2
 xor eax,0x80000000
 movd xmm2,eax
 movss xmm1,[rsp+4]
 call fmaf@PLT
 movss [rsp+24],xmm0
 movss xmm0,[rsp+16]
 movss xmm1,[rsp]
 movss xmm2,[rsp+20]
 mulss xmm2,[rsp+4]
 call fmaf@PLT
 movss xmm1,[rsp+24]
 movss [r12+rbx*4], xmm1
 movss [r12+rbx*4+128], xmm0
 movss xmm0, [rsp+12]
 mulss xmm0, [rsp+8]
 movss [rsp+12], xmm0
 inc rbx
 cmp rbx, 32
 jb .Lrope_pair
 add rsp, 48
 pop r13
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
