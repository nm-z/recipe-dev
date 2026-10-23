.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Lone: .float 1.0
.Lminus_one: .float -1.0
.Lminimum: .long 0xff7fffff
.Lrouting_floor: .float 0.00006103515625
.Ltwenty: .float 20.0
.text
.globl flash_ffn, flash_linear
.type flash_ffn,@function
flash_ffn:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 40
 mov r12, rdi
 mov r13, rsi
 mov r14, rdx
 mov r15, rcx
 test rdi, rdi
 jz .Lffn_invalid
 test rsi, rsi
 jz .Lffn_invalid
 test rdx, rdx
 jz .Lffn_invalid
 test rcx, rcx
 jz .Lffn_invalid
 # Batched engine calls bypass flash_graph_mv, so validate their shapes here.
 mov rdi, [r13+FL_EXP_GATE*8]
 mov esi, 2560
 mov edx, 640
 call .Lbatch_shape
 test eax, eax
 jnz .Lffn_return
 mov rdi, [r13+FL_EXP_UP*8]
 mov esi, 2560
 mov edx, 640
 call .Lbatch_shape
 test eax, eax
 jnz .Lffn_return
 mov rdi, [r13+FL_EXP_DOWN*8]
 mov esi, 640
 mov edx, 2560
 call .Lbatch_shape
 test eax, eax
 jnz .Lffn_return
 mov rdi, r12
 mov rsi, [r13+FL_ROUTER*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_ROUTER]
 mov r9, (2560<<32)|512
 call flash_graph_mv
 test eax, eax
 jnz .Lffn_return
 movss xmm0, [rip+.Lminimum]
 xor ebx, ebx
.Lrouter_max:
 movss xmm1, [r12+rbx*4+FG_ROUTER]
 ucomiss xmm1, xmm1
 jp .Lffn_invalid
 maxss xmm0, xmm1
 inc ebx
 cmp ebx, 512
 jb .Lrouter_max
 movss [rsp+8], xmm0
 mov dword ptr [rsp+12], 0
 xor ebx, ebx
.Lrouter_exp:
 movss xmm0, [r12+rbx*4+FG_ROUTER]
 subss xmm0, [rsp+8]
 call expf@PLT
 ucomiss xmm0, xmm0
 jp .Lffn_invalid
 movss [r12+rbx*4+FG_PROBS], xmm0
 addss xmm0, [rsp+12]
 movss [rsp+12], xmm0
 inc ebx
 cmp ebx, 512
 jb .Lrouter_exp
 pxor xmm0, xmm0
 ucomiss xmm0, [rsp+12]
 jae .Lffn_invalid
 xor ebx, ebx
.Lrouter_normalize:
 movss xmm0, [r12+rbx*4+FG_PROBS]
 divss xmm0, [rsp+12]
 movss [r12+rbx*4+FG_PROBS], xmm0
 inc ebx
 cmp ebx, 512
 jb .Lrouter_normalize
 # Select descending normalized probabilities, breaking ties by ascending ID.
 xor ebx, ebx
.Lselect_expert:
 movss xmm0, [rip+.Lminus_one]
 xor r8d, r8d
 mov r9d, -1
.Lselect_scan:
 xor edx, edx
.Lselect_skip_used:
 cmp rdx, rbx
 jae .Lselect_compare
 cmp r8d, [r12+rdx*4+FG_EXPERT_IDS]
 je .Lselect_next
 inc edx
 jmp .Lselect_skip_used
.Lselect_compare:
 movss xmm1, [r12+r8*4+FG_PROBS]
 ucomiss xmm1, xmm0
 jbe .Lselect_next
 movss xmm0, xmm1
 mov r9d, r8d
.Lselect_next:
 inc r8d
 cmp r8d, 512
 jb .Lselect_scan
 mov [r12+rbx*4+FG_EXPERT_IDS], r9d
 inc ebx
 cmp ebx, 10
 jb .Lselect_expert
 pxor xmm0, xmm0
 xor ebx, ebx
.Lselected_sum:
 mov eax, [r12+rbx*4+FG_EXPERT_IDS]
 addss xmm0, [r12+rax*4+FG_PROBS]
 inc ebx
 cmp ebx, 10
 jb .Lselected_sum
 maxss xmm0, [rip+.Lrouting_floor]
 movss [rsp+16], xmm0
 xor ebx, ebx
.Lselected_weight:
 mov eax, [r12+rbx*4+FG_EXPERT_IDS]
 movss xmm0, [r12+rax*4+FG_PROBS]
 divss xmm0, [rsp+16]
 movss [r12+rbx*4+FG_EXPERT_WEIGHTS], xmm0
 inc ebx
 cmp ebx, 10
 jb .Lselected_weight
 # Gate and up reuse the input. Down consumes one 640-wide vector per expert.
 mov rdi, [r12+FG_ENGINE]
 mov rsi, [r13+FL_EXP_GATE*8]
 lea rdx, [r12+FG_EXPERT_IDS]
 mov ecx, 10
 mov r8, r14
 lea r9, [r12+FG_EXPGATE]
 mov qword ptr [rsp], 0
 call flash_mv_batch
 test eax, eax
 jnz .Lffn_return
 mov rdi, [r12+FG_ENGINE]
 mov rsi, [r13+FL_EXP_UP*8]
 lea rdx, [r12+FG_EXPERT_IDS]
 mov ecx, 10
 mov r8, r14
 lea r9, [r12+FG_EXPUP]
 mov qword ptr [rsp], 0
 call flash_mv_batch
 test eax, eax
 jnz .Lffn_return
 lea rdi, [r12+FG_EXPH]
 lea rsi, [r12+FG_EXPGATE]
 lea rdx, [r12+FG_EXPUP]
 mov ecx, 6400
 call flash_silu_mul
 test eax, eax
 jnz .Lffn_return
 mov rdi, [r12+FG_ENGINE]
 mov rsi, [r13+FL_EXP_DOWN*8]
 lea rdx, [r12+FG_EXPERT_IDS]
 mov ecx, 10
 lea r8, [r12+FG_EXPH]
 lea r9, [r12+FG_EXPDOWN]
 mov qword ptr [rsp], 640
 call flash_mv_batch
 test eax, eax
 jnz .Lffn_return
 # Accumulate in named FFN scratch; copy to the caller only after every stage.
 lea rdi, [r12+FG_FFN]
 xor eax, eax
 mov ecx, 2560
 rep stosd
 xor ebx, ebx
.Lcombine_expert:
 imul rax, rbx, 2560*4
 lea rdi, [r12+rax+FG_EXPDOWN]
 movss xmm0, [r12+rbx*4+FG_EXPERT_WEIGHTS]
 xor ecx, ecx
.Lcombine_value:
 movss xmm1, [rdi+rcx*4]
 mulss xmm1, xmm0
 addss xmm1, [r12+rcx*4+FG_FFN]
 movss [r12+rcx*4+FG_FFN], xmm1
 inc ecx
 cmp ecx, 2560
 jb .Lcombine_value
 inc ebx
 cmp ebx, 10
 jb .Lcombine_expert
 mov rdi, r12
 mov rsi, [r13+FL_SHARE_GATE*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_SHAREG]
 mov r9, (2560<<32)|640
 call flash_graph_mv
 test eax, eax
 jnz .Lffn_return
 mov rdi, r12
 mov rsi, [r13+FL_SHARE_UP*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_SHAREU]
 mov r9, (2560<<32)|640
 call flash_graph_mv
 test eax, eax
 jnz .Lffn_return
 lea rdi, [r12+FG_SHAREH]
 lea rsi, [r12+FG_SHAREG]
 lea rdx, [r12+FG_SHAREU]
 mov ecx, 640
 call flash_silu_mul
 test eax, eax
 jnz .Lffn_return
 mov rdi, r12
 mov rsi, [r13+FL_SHARE_DOWN*8]
 xor edx, edx
 lea rcx, [r12+FG_SHAREH]
 lea r8, [r12+FG_SHARED]
 mov r9, (640<<32)|2560
 call flash_graph_mv
 test eax, eax
 jnz .Lffn_return
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_SHARE_ROUTER
 call flash_small
 test rax, rax
 jz .Lffn_invalid
 xor ecx, ecx
 pxor xmm0, xmm0
.Lshared_router:
 movss xmm1, [rax+rcx*4]
 mulss xmm1, [r14+rcx*4]
 addss xmm0, xmm1
 inc ecx
 cmp ecx, 2560
 jb .Lshared_router
 call .Lsigmoid
 xor ecx, ecx
.Lshared_combine:
 movss xmm1, [r12+rcx*4+FG_SHARED]
 mulss xmm1, xmm0
 addss xmm1, [r12+rcx*4+FG_FFN]
 movss [r12+rcx*4+FG_FFN], xmm1
 inc ecx
 cmp ecx, 2560
 jb .Lshared_combine
 mov rdi, r15
 lea rsi, [r12+FG_FFN]
 mov ecx, 2560
 rep movsd
 xor eax, eax
 jmp .Lffn_return
.Lffn_invalid:
 mov eax, -22
.Lffn_return:
 add rsp, 40
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.size flash_ffn,.-flash_ffn

.Lbatch_shape:
 test rdi, rdi
 jz 1f
 cmp [rdi+FT_DIMS], rsi
 jne 1f
 cmp [rdi+FT_ROWS], rdx
 jne 1f
 cmp qword ptr [rdi+FT_OUTER], 512
 jne 1f
 xor eax, eax
 ret
1: mov eax, -22
 ret

.type flash_linear,@function
flash_linear:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 56
 mov r12, rdi
 mov r13, rsi
 mov r14, rdx
 mov [rsp], rcx
 test rdi, rdi
 jz .Llinear_invalid
 test rsi, rsi
 jz .Llinear_invalid
 test rdx, rdx
 jz .Llinear_invalid
 test rcx, rcx
 jz .Llinear_invalid
 mov rax, [r13+FL_INDEX]
 cmp rax, 48
 jae .Llinear_invalid
 and eax, 3
 cmp eax, 3
 je .Llinear_invalid
 mov rdi, r12
 mov rsi, [r13+FL_QKV*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_GDN_INPUT]
 mov r9, (2560<<32)|10240
 call flash_graph_mv
 test eax, eax
 jnz .Llinear_return
 mov rdi, r12
 mov rsi, [r13+FL_GATE*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_GDN_INPUT+10240*4]
 mov r9, (2560<<32)|6144
 call flash_graph_mv
 test eax, eax
 jnz .Llinear_return
 mov rdi, r12
 mov rsi, [r13+FL_BETA*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_GDN_INPUT+16384*4]
 mov r9, (2560<<32)|48
 call flash_graph_mv
 test eax, eax
 jnz .Llinear_return
 mov rdi, r12
 mov rsi, [r13+FL_ALPHA*8]
 xor edx, edx
 mov rcx, r14
 lea r8, [r12+FG_ALPHA]
 mov r9, (2560<<32)|48
 call flash_graph_mv
 test eax, eax
 jnz .Llinear_return
 xor ebx, ebx
.Llinear_beta:
 movss xmm0, [r12+rbx*4+FG_GDN_INPUT+16384*4]
 call .Lsigmoid
 movss [r12+rbx*4+FG_GDN_INPUT+16384*4], xmm0
 inc ebx
 cmp ebx, 48
 jb .Llinear_beta
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_DT
 call flash_small
 test rax, rax
 jz .Llinear_invalid
 mov r14, rax
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_A
 call flash_small
 test rax, rax
 jz .Llinear_invalid
 mov r15, rax
 xor ebx, ebx
.Llinear_decay:
 movss xmm0, [r12+rbx*4+FG_ALPHA]
 addss xmm0, [r14+rbx*4]
 ucomiss xmm0, [rip+.Ltwenty]
 ja .Llinear_softplus_ready
 call expf@PLT
 call log1pf@PLT
.Llinear_softplus_ready:
 mulss xmm0, [r15+rbx*4]
 call expf@PLT
 movss [r12+rbx*4+FG_GDN_INPUT+16432*4], xmm0
 inc ebx
 cmp ebx, 48
 jb .Llinear_decay
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_CONV
 call flash_small
 test rax, rax
 jz .Llinear_invalid
 mov r14, rax
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_SSM_NORM
 call flash_small
 test rax, rax
 jz .Llinear_invalid
 mov r8, rax
 mov rdi, [r12+FG_ENGINE]
 mov rsi, [r13+FL_INDEX]
 lea rdx, [r12+FG_GDN_INPUT]
 mov rcx, r14
 lea r9, [r12+FG_GDN_OUTPUT]
 call flash_gdn
 test eax, eax
 jnz .Llinear_return
 mov rdi, r12
 mov rsi, [r13+FL_SSM_OUT*8]
 xor edx, edx
 lea rcx, [r12+FG_GDN_OUTPUT]
 mov r8, [rsp]
 mov r9, (6144<<32)|2560
 call flash_graph_mv
 jmp .Llinear_return
.Llinear_invalid:
 mov eax, -22
.Llinear_return:
 add rsp, 56
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.size flash_linear,.-flash_linear

# Scalar sigmoid follows the oracle's reciprocal, then caller multiplication.
.Lsigmoid:
 sub rsp, 8
 movd eax, xmm0
 xor eax, 0x80000000
 movd xmm0, eax
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rip+.Lone]
 divss xmm1, xmm0
 movss xmm0, xmm1
 add rsp, 8
 ret
.section .note.GNU-stack,"",@progbits
