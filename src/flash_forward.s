.intel_syntax noprefix
.include "src/flash_graph.inc"
.macro FENTER n=8
 push rbp
 mov rbp,rsp
 push rbx
 push r12
 push r13
 push r14
 push r15
 sub rsp,\n
.endm
.macro FLEAVE n=8
 add rsp,\n
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbx
 pop rbp
 ret
.endm
.text
# flash_argmax(values, count) -> lowest maximizing index, or -1 for nonfinite.
.globl flash_argmax
.type flash_argmax,@function
flash_argmax:
 test rsi,rsi
 jz .Lam_bad
 mov edx,[rdi]
 and edx,0x7f800000
 cmp edx,0x7f800000
 je .Lam_bad
 movss xmm0,[rdi]
 xor eax,eax
 mov ecx,1
.Lam_loop:
 cmp rcx,rsi
 jae .Lam_done
 mov edx,[rdi+rcx*4]
 and edx,0x7f800000
 cmp edx,0x7f800000
 je .Lam_bad
 movss xmm1,[rdi+rcx*4]
 ucomiss xmm1,xmm0
 jbe .Lam_next
 movaps xmm0,xmm1
 mov rax,rcx
.Lam_next:
 inc rcx
 jmp .Lam_loop
.Lam_bad:
 mov rax,-1
.Lam_done:
 ret
.size flash_argmax,.-flash_argmax

# flash_layer(graph, layer, residual_wide, use_linear).
# Shared scratch is consumed in order; FG_INJECT survives each block helper.
.globl flash_layer
.type flash_layer,@function
flash_layer:
 FENTER
 mov r12,rdi
 mov r13,rsi
 mov r14,rdx
 mov ebx,ecx
 xor ecx,ecx
 mov r8d,1
 call flash_hc_mix
 test eax,eax
 jnz .Llayer_done
 mov rdi,r12
 mov rsi,r13
 lea rdx,[r12+FG_MIX]
 lea rcx,[r12+FG_BLOCK]
 test ebx,ebx
 jz .Llayer_full
 call flash_linear
 jmp .Llayer_after_attn
.Llayer_full:
 call flash_attention
.Llayer_after_attn:
 test eax,eax
 jnz .Llayer_done
 mov rdi,r14
 lea rsi,[r12+FG_BLOCK]
 lea rdx,[r12+FG_INJECT]
 call flash_hc_combine
 mov rdi,r12
 mov rsi,r13
 mov rdx,r14
 mov ecx,FL_HC_FFN_NORM
 mov r8d,1
 call flash_hc_mix
 test eax,eax
 jnz .Llayer_done
 mov rdi,r12
 mov rsi,r13
 lea rdx,[r12+FG_MIX]
 lea rcx,[r12+FG_FFN]
 call flash_ffn
 test eax,eax
 jnz .Llayer_done
 mov rdi,r14
 lea rsi,[r12+FG_FFN]
 lea rdx,[r12+FG_INJECT]
 call flash_hc_combine
.Llayer_done:
 FLEAVE
.size flash_layer,.-flash_layer

# flash_mtp(graph, token): previous target state is FG_PREV, output FG_DRAFT.
.globl flash_mtp
.type flash_mtp,@function
flash_mtp:
 FENTER
 mov r12,rdi
 mov r14,rsi
 mov r13,[r12+FG_LAYERS]
 add r13,48*FL_SIZE
 mov rdi,[r12+FG_ENGINE]
 mov rsi,[r12+FG_EMBED]
 xor edx,edx
 mov rcx,r14
 lea r8,[r12+FG_MTP_EMB]
 call flash_row
 test eax,eax
 jnz .Lmtp_done
 mov rdi,r12
 mov rsi,r13
 mov edx,FL_ENORM
 call flash_small
 test rax,rax
 jz .Lmtp_bad
 lea rdi,[r12+FG_MTP_EMB]
 mov rsi,rdi
 mov rdx,rax
 mov ecx,2560
 call flash_rms
 mov rdi,r12
 mov rsi,r13
 mov edx,FL_HNORM
 call flash_small
 test rax,rax
 jz .Lmtp_bad
 lea rdi,[r12+FG_MTP_NORM]
 lea rsi,[r12+FG_PREV]
 mov rdx,rax
 mov ecx,10240
 call flash_rms
 lea rdi,[r12+FG_MTP_CONCAT]
 lea rsi,[r12+FG_MTP_EMB]
 mov ecx,1280
 rep movsq
 xor ebx,ebx
.Lmtp_project:
 imul rax,rbx,2560*4
 lea rsi,[r12+FG_MTP_NORM+rax]
 lea rdi,[r12+FG_MTP_CONCAT+2560*4]
 mov ecx,1280
 rep movsq
 mov rdi,r12
 mov rsi,[r13+FL_EHPROJ*8]
 xor edx,edx
 lea rcx,[r12+FG_MTP_CONCAT]
 imul rax,rbx,2560*4
 lea r8,[r12+FG_MTPRES+rax]
 mov r9,(5120<<32)|2560
 call flash_graph_mv
 test eax,eax
 jnz .Lmtp_done
 inc ebx
 cmp ebx,4
 jb .Lmtp_project
 mov rdi,r12
 mov rsi,r13
 lea rdx,[r12+FG_MTPRES]
 xor ecx,ecx
 call flash_layer
 test eax,eax
 jnz .Lmtp_done
 mov rdi,r12
 mov rsi,r13
 lea rdx,[r12+FG_MTPRES]
 mov ecx,FL_HEAD_NORM
 xor r8d,r8d
 call flash_hc_mix
 test eax,eax
 jnz .Lmtp_done
 mov rdi,r12
 mov rsi,[r12+FG_OUTPUT]
 xor edx,edx
 lea rcx,[r12+FG_MIX]
 lea r8,[r12+FG_DRAFT]
 mov r9,(2560<<32)|FLASH_VOCAB
 call flash_graph_mv
 jmp .Lmtp_done
.Lmtp_bad:
 mov eax,-22
.Lmtp_done:
 FLEAVE
.size flash_mtp,.-flash_mtp

# flash_forward(graph, token) -> status. Consumes one position on success.
# FG_LOGITS is target output; FG_DRAFT is MTP output. Target chooses each token.
# An error poisons the graph because a layer may already have advanced its state.
.globl flash_forward
.type flash_forward,@function
flash_forward:
 FENTER
 mov r12,rdi
 mov r14,rsi
 cmp qword ptr [r12+FG_ERROR],0
 jne .Lfwd_prior_error
 cmp r14,FLASH_VOCAB
 jae .Lfwd_bad
 mov rax,[r12+FG_POS]
 cmp rax,[r12+FG_MAXCTX]
 jae .Lfwd_capacity
 cmp rax,FLASH_MAXCTX
 jae .Lfwd_capacity
 mov [r12+FG_TOKENS+rax*8],r14
 lea rdi,[r12+FG_PREV]
 lea rsi,[r12+FG_RES]
 mov ecx,5120
 rep movsq
 mov rdi,[r12+FG_ENGINE]
 mov rsi,[r12+FG_EMBED]
 xor edx,edx
 mov rcx,r14
 lea r8,[r12+FG_RES]
 call flash_row
 test eax,eax
 jnz .Lfwd_error
 lea rdi,[r12+FG_RES+2560*4]
 lea rsi,[r12+FG_RES]
 mov ecx,3*1280
 rep movsq
 xor ebx,ebx
 mov r13,[r12+FG_LAYERS]
.Lfwd_layer:
 cmp ebx,1
 jne .Lfwd_no_ple
 mov rdi,r12
 mov rsi,r13
 call flash_ple
 test eax,eax
 jnz .Lfwd_error
.Lfwd_no_ple:
 mov rdi,r12
 mov rsi,r13
 lea rdx,[r12+FG_RES]
 mov eax,ebx
 and eax,3
 cmp eax,3
 setne cl
 movzx ecx,cl
 call flash_layer
 test eax,eax
 jnz .Lfwd_error
 add r13,FL_SIZE
 inc ebx
 cmp ebx,48
 jb .Lfwd_layer
 mov rdi,r12
 mov rsi,[r12+FG_HEAD]
 lea rdx,[r12+FG_RES]
 xor ecx,ecx
 xor r8d,r8d
 call flash_hc_mix
 test eax,eax
 jnz .Lfwd_error
 mov rdi,r12
 mov rsi,[r12+FG_OUTPUT]
 xor edx,edx
 lea rcx,[r12+FG_MIX]
 lea r8,[r12+FG_LOGITS]
 mov r9,(2560<<32)|FLASH_VOCAB
 call flash_graph_mv
 test eax,eax
 jnz .Lfwd_error
 lea rdi,[r12+FG_LOGITS]
 mov esi,FLASH_VOCAB
 call flash_argmax
 test rax,rax
 js .Lfwd_numeric
 mov [r12+FG_TARGET_ID],rax
 cmp qword ptr [r12+FG_MTP],0
 je .Lfwd_advance
 mov rdi,r12
 mov rsi,r14
 call flash_mtp
 test eax,eax
 jnz .Lfwd_error
 lea rdi,[r12+FG_DRAFT]
 mov esi,FLASH_VOCAB
 call flash_argmax
 test rax,rax
 js .Lfwd_numeric
 inc qword ptr [r12+FG_MTPSAMPLES]
 cmp rax,[r12+FG_TARGET_ID]
 jne .Lfwd_advance
 inc qword ptr [r12+FG_MTPMATCH]
.Lfwd_advance:
 inc qword ptr [r12+FG_POS]
 xor eax,eax
 jmp .Lfwd_done
.Lfwd_numeric:
 mov eax,-33
 jmp .Lfwd_error
.Lfwd_bad:
 mov eax,-22
 jmp .Lfwd_done
.Lfwd_capacity:
 mov eax,-28
 jmp .Lfwd_done
.Lfwd_prior_error:
 mov eax,[r12+FG_ERROR]
 jmp .Lfwd_done
.Lfwd_error:
 movsxd rax,eax
 mov [r12+FG_ERROR],rax
.Lfwd_done:
 FLEAVE
.size flash_forward,.-flash_forward
.section .note.GNU-stack,"",@progbits
