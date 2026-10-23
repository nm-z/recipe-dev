.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Lone: .float 1.0
.Lhalf: .float 0.5
.Lquarter: .float 0.25
.Linv8: .float 0.125
.Linv16: .float 0.0625
.Linv32: .float 0.03125
.Linv64: .float 0.015625
.Linv4096: .float 0.000244140625
.Lshared_gate: .float 0.5
.Lshared_up: .float 2.0
.Lshared_scale: .float 1.5
.Ltol: .float 0.000001
.Lln3: .float 1.0986122886681098
.Lbeta_raw: .float -1.0986122886681098,0.0,1.0986122886681098
.Lbeta_expected: .float 0.25,0.5,0.75
.Lalpha_cases: .float 0.0,1.0986122886681098,-1.0986122886681098,20.0,21.0,80.0
.Ldecay_expected: .float 0.5,0.25,0.75,2.061153622438558e-9,7.582560427911907e-10,1.8048513878454153e-35
.Lshared_logits: .float 0.0,-1.0986122886681098,1.0986122886681098
.Lshared_probability: .float 0.5,0.25,0.75
.Lids_tied: .long 0,5,7,8,9,10,33,100,200,256
.Lcandidates: .long 511,400,100,200,9,33,5,7,8,10,0,256,300
.Lpass: .asciz "PASS blocks ffn_cases=%lu linear_cases=%lu values=%lu rejected=%lu protected=1 cuda=0\n"
.Lfailure: .asciz "FAIL blocks stage=%lu index=%lu actual=%g expected=%g callback=%lu\n"
.section .bss
.balign 16
.Ltensors: .zero FL_NSLOTS*FT_SIZE
.Llayer: .zero FL_SIZE
.Lshared_weights: .zero 2560*4
.Ldt: .zero 48*4
.La: .zero 48*4
.Lconv: .zero 40960*4
.Lnorm: .zero 128*4
.Loutput: .zero 2560*4+8
.Lexpected_ids: .zero 10*4
.Lexpected_weights: .zero 10*4
.Lexpected_down: .zero 10*4
.Lmode: .zero 8
.Lstep: .zero 8
.Lfail_at: .zero 8
.Lgdn_count: .zero 8
.Lcheck_count: .zero 8
.Lreject_count: .zero 8
.Lexpected_shared: .zero 4
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 56
 mov edi, 1
 mov esi, FG_SIZE
 call calloc@PLT
 test rax, rax
 jz .Lmain_failure
 mov r12, rax
 mov edi, FG_SIZE
 call malloc@PLT
 test rax, rax
 jz .Lmain_failure
 mov [rsp], rax
 mov [r12+FG_ENGINE], r12
 lea r13, [rip+.Llayer]
 mov qword ptr [r13+FL_INDEX], 6
 lea rdi, [rip+.Ltensors]
 xor ecx, ecx
.Linit_tensor:
 mov [r13+rcx*8], rdi
 mov [rdi+FT_NAME], rcx
 mov qword ptr [rdi+FT_DIMS], 2560
 mov qword ptr [rdi+FT_ROWS], 640
 mov qword ptr [rdi+FT_OUTER], 1
 add rdi, FT_SIZE
 inc ecx
 cmp ecx, FL_NSLOTS
 jb .Linit_tensor
 mov rdi, [r13+FL_ROUTER*8]
 mov qword ptr [rdi+FT_ROWS], 512
 mov rdi, [r13+FL_EXP_GATE*8]
 mov qword ptr [rdi+FT_OUTER], 512
 mov rdi, [r13+FL_EXP_UP*8]
 mov qword ptr [rdi+FT_OUTER], 512
 mov rdi, [r13+FL_EXP_DOWN*8]
 mov qword ptr [rdi+FT_OUTER], 512
 mov qword ptr [rdi+FT_DIMS], 640
 mov qword ptr [rdi+FT_ROWS], 2560
 mov rdi, [r13+FL_SHARE_DOWN*8]
 mov qword ptr [rdi+FT_DIMS], 640
 mov qword ptr [rdi+FT_ROWS], 2560
 mov rdi, [r13+FL_QKV*8]
 mov qword ptr [rdi+FT_ROWS], 10240
 mov rdi, [r13+FL_GATE*8]
 mov qword ptr [rdi+FT_ROWS], 6144
 mov rdi, [r13+FL_BETA*8]
 mov qword ptr [rdi+FT_ROWS], 48
 mov rdi, [r13+FL_ALPHA*8]
 mov qword ptr [rdi+FT_ROWS], 48
 mov rdi, [r13+FL_SSM_OUT*8]
 mov qword ptr [rdi+FT_DIMS], 6144
 mov qword ptr [rdi+FT_ROWS], 2560
 mov rdi, [r13+FL_SHARE_ROUTER*8]
 mov qword ptr [rdi+FT_ROWS], 1
 xor ecx, ecx
.Linit_protected:
 mov dword ptr [r12+rcx*4+FG_RES], 0x40400000
 mov dword ptr [r12+rcx*4+FG_MTPRES], 0xc0800000
 inc ecx
 cmp ecx, 10240
 jb .Linit_protected
 mov dword ptr [r12+FG_INJECT], 0x41200000
 mov dword ptr [r12+FG_INJECT+4], 0x41300000
 mov dword ptr [r12+FG_INJECT+8], 0x41400000
 mov dword ptr [r12+FG_INJECT+12], 0x41500000
 mov dword ptr [r12+FG_MIX], 0x3f800000
 mov dword ptr [r12+FG_EXPERT_IDS+40], 0x12345678
 lea rdi, [rip+.Ldt]
 lea rsi, [rip+.La]
 xor ecx, ecx
1: mov dword ptr [rdi+rcx*4], 0x3e800000
 mov dword ptr [rsi+rcx*4], 0xbf800000
 inc ecx
 cmp ecx, 48
 jb 1b
 mov rdi, [rsp]
 mov rsi, r12
 mov edx, FG_SIZE
 call memcpy@PLT
 xor r15d, r15d
.Lffn_case:
 mov [rip+.Lmode], r15
 mov qword ptr [rip+.Lstep], 0
 mov qword ptr [rip+.Lfail_at], 0
 call .Lprepare_expected
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [rip+.Loutput+4]
 mov ebp, 1
 call flash_ffn
 test eax, eax
 jnz .Lmain_failure
 cmp qword ptr [rip+.Lstep], 8
 jne .Lmain_failure
 call .Lcheck_preserved
 test eax, eax
 jnz .Lmain_failure
 xor ebx, ebx
.Lffn_result:
 pxor xmm1, xmm1
 xor ecx, ecx
.Lffn_reference:
 lea rdi, [rip+.Lexpected_down]
 movss xmm2, [rdi+rcx*4]
 cvtsi2ss xmm3, ebx
 mulss xmm3, [rip+.Linv4096]
 addss xmm2, xmm3
 cvtss2sd xmm2, xmm2
 lea rdi, [rip+.Lexpected_weights]
 movss xmm3, [rdi+rcx*4]
 cvtss2sd xmm3, xmm3
 mulsd xmm2, xmm3
 addsd xmm1, xmm2
 inc ecx
 cmp ecx, 10
 jb .Lffn_reference
 movss xmm2, [rip+.Lexpected_shared]
 cvtsi2ss xmm3, ebx
 mulss xmm3, [rip+.Linv4096]
 addss xmm2, xmm3
 lea rdi, [rip+.Lshared_probability]
 movss xmm3, [rdi+r15*4]
 cvtss2sd xmm2, xmm2
 cvtss2sd xmm3, xmm3
 mulsd xmm2, xmm3
 addsd xmm1, xmm2
 cvtsd2ss xmm1, xmm1
 lea rdi, [rip+.Loutput+4]
 movss xmm0, [rdi+rbx*4]
 call .Lnear
 test eax, eax
 jnz .Lmain_failure
 inc qword ptr [rip+.Lcheck_count]
 inc ebx
 cmp ebx, 2560
 jb .Lffn_result
 inc r15
 cmp r15, 3
 jb .Lffn_case
 mov qword ptr [rip+.Lstep], 0
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [rip+.Loutput+4]
 mov ebp, 2
 call flash_linear
 test eax, eax
 jnz .Lmain_failure
 cmp qword ptr [rip+.Lstep], 10
 jne .Lmain_failure
 cmp qword ptr [rip+.Lgdn_count], 1
 jne .Lmain_failure
 call .Lcheck_preserved
 test eax, eax
 jnz .Lmain_failure
 xor ebx, ebx
.Llinear_result:
 imul eax, ebx, 37
 xor edx, edx
 mov ecx, 6144
 div ecx
 mov r14d, edx
 mov eax, edx
 xor edx, edx
 mov ecx, 19
 div ecx
 sub edx, 9
 cvtsi2ss xmm1, edx
 mulss xmm1, [rip+.Linv32]
 mov eax, r14d
 shr eax, 7
 xor edx, edx
 mov ecx, 3
 div ecx
 lea rdi, [rip+.Lbeta_expected]
 addss xmm1, [rdi+rdx*4]
 mov eax, r14d
 shr eax, 7
 xor edx, edx
 mov ecx, 6
 div ecx
 lea rdi, [rip+.Ldecay_expected]
 addss xmm1, [rdi+rdx*4]
 mulss xmm1, [rip+.Lhalf]
 lea rdi, [rip+.Loutput+4]
 movss xmm0, [rdi+rbx*4]
 call .Lnear
 test eax, eax
 jnz .Lmain_failure
 inc qword ptr [rip+.Lcheck_count]
 inc ebx
 cmp ebx, 2560
 jb .Llinear_result
 # Inject every projection, batch, small-vector, and GDN failure in call order.
 mov r15d, 1
.Lffn_failure_case:
 mov [rip+.Lfail_at], r15
 mov qword ptr [rip+.Lstep], 0
 call .Lpoison_output
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [rip+.Loutput+4]
 mov ebp, 3
 call flash_ffn
 mov edx, -77
1: cmp eax, edx
 jne .Lmain_failure
 cmp r15, [rip+.Lstep]
 jne .Lmain_failure
 call .Lcheck_failure_output
 test eax, eax
 jnz .Lmain_failure
 call .Lcheck_preserved
 test eax, eax
 jnz .Lmain_failure
 inc qword ptr [rip+.Lreject_count]
 inc r15
 cmp r15, 8
 jbe .Lffn_failure_case
 mov r15d, 1
.Llinear_failure_case:
 mov [rip+.Lfail_at], r15
 mov qword ptr [rip+.Lstep], 0
 call .Lpoison_output
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [rip+.Loutput+4]
 mov ebp, 4
 call flash_linear
 mov edx, -77
 cmp r15, 5
 jb 1f
 cmp r15, 8
 ja 1f
 mov edx, -22
1: cmp eax, edx
 jne .Lmain_failure
 cmp r15, [rip+.Lstep]
 jne .Lmain_failure
 call .Lcheck_failure_output
 test eax, eax
 jnz .Lmain_failure
 call .Lcheck_preserved
 test eax, eax
 jnz .Lmain_failure
 inc qword ptr [rip+.Lreject_count]
 inc r15
 cmp r15, 10
 jbe .Llinear_failure_case
 mov qword ptr [rip+.Lfail_at], 0
 mov qword ptr [rip+.Lstep], 0
 mov rax, [r13+FL_EXP_DOWN*8]
 mov qword ptr [rax+FT_DIMS], 639
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [rip+.Loutput+4]
 mov ebp, 5
 call flash_ffn
 cmp eax, -22
 jne .Lmain_failure
 cmp qword ptr [rip+.Lstep], 0
 jne .Lmain_failure
 inc qword ptr [rip+.Lreject_count]
 mov rax, [r13+FL_EXP_DOWN*8]
 mov qword ptr [rax+FT_DIMS], 640
 mov qword ptr [r13+FL_INDEX], 3
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [rip+.Loutput+4]
 mov ebp, 6
 call flash_linear
 cmp eax, -22
 jne .Lmain_failure
 cmp qword ptr [rip+.Lstep], 0
 jne .Lmain_failure
 inc qword ptr [rip+.Lreject_count]
 call .Lcheck_preserved
 test eax, eax
 jnz .Lmain_failure
 lea rdi, [rip+.Lpass]
 mov esi, 3
 mov edx, 1
 mov rcx, [rip+.Lcheck_count]
 mov r8, [rip+.Lreject_count]
 xor eax, eax
 call printf@PLT
 mov rdi, [rsp]
 call free@PLT
 mov rdi, r12
 call free@PLT
 xor eax, eax
 jmp .Lmain_return
.Lmain_failure:
 cvtss2sd xmm0, xmm0
 cvtss2sd xmm1, xmm1
 lea rdi, [rip+.Lfailure]
 mov rsi, rbp
 mov rdx, rbx
 mov rcx, [rip+.Lstep]
 mov eax, 2
 call printf@PLT
 mov eax, 1
.Lmain_return:
 add rsp, 56
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret

# Expected routing is analytic: uniform, a tied subset, and increasing logits.
.Lprepare_expected:
 push rbx
 push rbp
 sub rsp, 24
 mov dword ptr [rsp], 0
 xor ebx, ebx
1:
 mov eax, ebx
 cmp qword ptr [rip+.Lmode], 0
 je 2f
 lea rdi, [rip+.Lids_tied]
 mov eax, [rdi+rbx*4]
 cmp qword ptr [rip+.Lmode], 1
 je 2f
 mov eax, 502
 add eax, ebx
2: lea rdi, [rip+.Lexpected_ids]
 mov [rdi+rbx*4], eax
 movss xmm0, [rip+.Lone]
 cmp qword ptr [rip+.Lmode], 2
 jne 3f
 cvtsi2ss xmm0, ebx
 mov eax, 9
 cvtsi2ss xmm1, eax
 subss xmm0, xmm1
 mulss xmm0, [rip+.Linv64]
 call expf@PLT
3: lea rdi, [rip+.Lexpected_weights]
 movss [rdi+rbx*4], xmm0
 addss xmm0, [rsp]
 movss [rsp], xmm0
 inc ebx
 cmp ebx, 10
 jb 1b
 xor ebx, ebx
4: lea rdi, [rip+.Lexpected_weights]
 movss xmm0, [rdi+rbx*4]
 divss xmm0, [rsp]
 movss [rdi+rbx*4], xmm0
 lea rdi, [rip+.Lexpected_ids]
 mov edi, [rdi+rbx*4]
 call .Lexpected_hidden
 movss [rsp+8], xmm0
 lea rdi, [rip+.Lexpected_ids]
 mov eax, [rdi+rbx*4]
 xor edx, edx
 mov ecx, 13
 div ecx
 inc edx
 cvtsi2ss xmm1, edx
 mulss xmm1, [rip+.Linv8]
 mulss xmm0, xmm1
 lea rdi, [rip+.Lexpected_down]
 movss [rdi+rbx*4], xmm0
 inc ebx
 cmp ebx, 10
 jb 4b
 movss xmm0, [rip+.Lshared_gate]
 movss [rsp+8], xmm0
 movd eax, xmm0
 xor eax, 0x80000000
 movd xmm0, eax
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rsp+8]
 divss xmm1, xmm0
 mulss xmm1, [rip+.Lshared_up]
 mulss xmm1, [rip+.Lshared_scale]
 movss [rip+.Lexpected_shared], xmm1
 lea rdi, [rip+.Lshared_logits]
 mov rax, [rip+.Lmode]
 movss xmm0, [rdi+rax*4]
 movss [rip+.Lshared_weights], xmm0
 add rsp, 24
 pop rbp
 pop rbx
 ret

# Closed-form expert gate and up projections are constant across each row.
.Lexpected_hidden:
 push rbx
 sub rsp, 16
 mov ebx, edi
 mov eax, edi
 xor edx, edx
 mov ecx, 17
 div ecx
 sub edx, 8
 cvtsi2ss xmm0, edx
 mulss xmm0, [rip+.Linv8]
 movss [rsp], xmm0
 movd eax, xmm0
 xor eax, 0x80000000
 movd xmm0, eax
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rsp]
 divss xmm1, xmm0
 mov eax, ebx
 xor edx, edx
 mov ecx, 7
 div ecx
 inc edx
 cvtsi2ss xmm0, edx
 mulss xmm0, [rip+.Lquarter]
 mulss xmm0, xmm1
 add rsp, 16
 pop rbx
 ret

.Lnear:
 movss xmm2, xmm0
 subss xmm2, xmm1
 movd eax, xmm2
 and eax, 0x7fffffff
 movd xmm2, eax
 movd eax, xmm1
 and eax, 0x7fffffff
 movd xmm3, eax
 addss xmm3, [rip+.Lone]
 mulss xmm3, [rip+.Ltol]
 ucomiss xmm2, xmm3
 jp 1f
 ja 1f
 xor eax, eax
 ret
1: mov eax, -1
 ret

.Lpoison_output:
 lea rdi, [rip+.Loutput]
 mov eax, 0x7fc01234
 mov ecx, 2560+2
 rep stosd
 ret
.Lcheck_failure_output:
 lea rdi, [rip+.Loutput]
 mov ecx, 2560+2
1: cmp dword ptr [rdi], 0x7fc01234
 jne 2f
 add rdi, 4
 loop 1b
 xor eax, eax
 ret
2: mov eax, -1
 ret

.Lcheck_preserved:
 # Compare every graph byte outside FFN/GDN scratch and active-expert metadata.
 push rbx
 sub rsp, 16
 mov rbx, [rsp+32]
 mov rdi, r12
 mov rsi, rbx
 mov edx, FG_FFN
 call memcmp@PLT
 test eax, eax
 jnz 1f
 lea rdi, [r12+FG_FFN+2560*4]
 lea rsi, [rbx+FG_FFN+2560*4]
 mov edx, FG_GDN_INPUT-(FG_FFN+2560*4)
 call memcmp@PLT
 test eax, eax
 jnz 1f
 lea rdi, [r12+FG_SHARED+2560*4]
 lea rsi, [rbx+FG_SHARED+2560*4]
 mov edx, FG_EXPERT_COUNT-(FG_SHARED+2560*4)
 call memcmp@PLT
 test eax, eax
 jnz 1f
 cmp dword ptr [r12+FG_EXPERT_IDS+40], 0x12345678
 jne 2f
 xor eax, eax
 jmp 1f
2: mov eax, -1
1: add rsp, 16
 pop rbx
 ret

# Each callback can fail before writing any result.
.Lcallback:
 inc qword ptr [rip+.Lstep]
 mov rax, [rip+.Lstep]
 cmp rax, [rip+.Lfail_at]
 jne 1f
 mov eax, -77
 ret
1: xor eax, eax
 ret

.globl flash_small
flash_small:
 push rbx
 mov ebx,edx
 call .Lcallback
 test eax,eax
 jnz .Lsmall_fail
 lea rax,[rip+.Lshared_weights]
 cmp ebx,FL_SHARE_ROUTER
 je .Lsmall_end
 lea rax,[rip+.Ldt]
 cmp ebx,FL_DT
 je .Lsmall_end
 lea rax,[rip+.La]
 cmp ebx,FL_A
 je .Lsmall_end
 lea rax,[rip+.Lconv]
 cmp ebx,FL_CONV
 je .Lsmall_end
 lea rax,[rip+.Lnorm]
 cmp ebx,FL_SSM_NORM
 je .Lsmall_end
.Lsmall_fail:
 xor eax,eax
.Lsmall_end:
 pop rbx
 ret

.globl flash_graph_mv,flash_graph_mv_expert
flash_graph_mv_expert:
flash_graph_mv:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 mov r12,r8
 mov r13,rcx
 mov r14d,r9d
 mov rbx,[rsi+FT_NAME]
 call .Lcallback
 test eax,eax
 jnz .Lmock_mv_end
 xor ebp,ebp
.Lmock_mv_loop:
 cmp rbx,FL_ROUTER
 je .Lmock_router
 cmp rbx,FL_SHARE_ROUTER
 je .Lmock_share_router
 cmp rbx,FL_SHARE_GATE
 je .Lmock_shared_gate
 cmp rbx,FL_SHARE_UP
 je .Lmock_shared_up
 cmp rbx,FL_SHARE_DOWN
 je .Lmock_shared_down
 cmp rbx,FL_QKV
 je .Lmock_qkv
 cmp rbx,FL_GATE
 je .Lmock_z
 cmp rbx,FL_BETA
 je .Lmock_beta
 cmp rbx,FL_ALPHA
 je .Lmock_alpha
 cmp rbx,FL_SSM_OUT
 je .Lmock_ssm_out
 mov eax,-77
 jmp .Lmock_mv_end
.Lmock_router:
 pxor xmm0,xmm0
 cmp qword ptr [rip+.Lmode],0
 je .Lmock_mv_store
 cmp qword ptr [rip+.Lmode],2
 je .Lmock_router_rising
 mov eax,0xc0000000
 movd xmm0,eax
 xor ecx,ecx
 lea rdx,[rip+.Lids_tied]
1: cmp ebp,[rdx+rcx*4]
 jne 2f
 movss xmm0,[rip+.Lone]
 jmp .Lmock_mv_store
2: inc ecx
 cmp ecx,10
 jb 1b
 jmp .Lmock_mv_store
.Lmock_router_rising:
 cvtsi2ss xmm0,ebp
 mulss xmm0,[rip+.Linv64]
 jmp .Lmock_mv_store
.Lmock_share_router:
 lea rax,[rip+.Lshared_logits]
 mov rdx,[rip+.Lmode]
 movss xmm0,[rax+rdx*4]
 jmp .Lmock_mv_store
.Lmock_shared_gate:
 movss xmm0,[rip+.Lshared_gate]
 jmp .Lmock_mv_store
.Lmock_shared_up:
 movss xmm0,[rip+.Lshared_up]
 jmp .Lmock_mv_store
.Lmock_shared_down:
 movss xmm0,[r13]
 mulss xmm0,[rip+.Lshared_scale]
 cvtsi2ss xmm1,ebp
 mulss xmm1,[rip+.Linv4096]
 addss xmm0,xmm1
 jmp .Lmock_mv_store
.Lmock_qkv:
 mov eax,ebp
 xor edx,edx
 mov ecx,19
 div ecx
 sub edx,9
 cvtsi2ss xmm0,edx
 mulss xmm0,[rip+.Linv32]
 jmp .Lmock_mv_store
.Lmock_z:
 cvtsi2ss xmm0,ebp
 mulss xmm0,[rip+.Linv4096]
 jmp .Lmock_mv_store
.Lmock_beta:
 mov eax,ebp
 xor edx,edx
 mov ecx,3
 div ecx
 lea rax,[rip+.Lbeta_raw]
 movss xmm0,[rax+rdx*4]
 jmp .Lmock_mv_store
.Lmock_alpha:
 mov eax,ebp
 xor edx,edx
 mov ecx,6
 div ecx
 lea rax,[rip+.Lalpha_cases]
 movss xmm0,[rax+rdx*4]
 subss xmm0,[rip+.Lquarter]
 jmp .Lmock_mv_store
.Lmock_ssm_out:
 imul eax,ebp,37
 xor edx,edx
 mov ecx,6144
 div ecx
 movss xmm0,[r13+rdx*4]
 mulss xmm0,[rip+.Lhalf]
.Lmock_mv_store:
 movss [r12+rbp*4],xmm0
 inc ebp
 cmp ebp,r14d
 jb .Lmock_mv_loop
 xor eax,eax
.Lmock_mv_end:
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret

.globl flash_mv_batch,flash_mv_experts
flash_mv_experts:
flash_mv_batch:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,24
 mov r12,r9
 mov r13,r8
 mov r14,rdx
 mov r15,[rsi+FT_NAME]
 mov rbx,[rsp+80]
 cmp ecx,10
 jne .Lbatch_bad
 cmp r15,FL_EXP_DOWN
 jne 1f
 cmp rbx,640
 jne .Lbatch_bad
 jmp 2f
1: test rbx,rbx
 jnz .Lbatch_bad
2: call .Lcallback
 test eax,eax
 jnz .Lbatch_return
 xor ebp,ebp
.Lbatch_expert:
 lea rax,[rip+.Lexpected_ids]
 mov edi,[r14+rbp*4]
 cmp edi,[rax+rbp*4]
 jne .Lbatch_bad
 mov [rsp],edi
 cmp r15,FL_EXP_DOWN
 je .Lbatch_down
 mov eax,edi
 xor edx,edx
 cmp r15,FL_EXP_GATE
 jne .Lbatch_up
 mov ecx,17
 div ecx
 sub edx,8
 cvtsi2ss xmm0,edx
 mulss xmm0,[rip+.Linv8]
 jmp .Lbatch_constant
.Lbatch_up:
 mov ecx,7
 div ecx
 inc edx
 cvtsi2ss xmm0,edx
 mulss xmm0,[rip+.Lquarter]
.Lbatch_constant:
 imul rax,rbp,640*4
 lea rdi,[r12+rax]
 movd eax,xmm0
 mov ecx,640
 rep stosd
 jmp .Lbatch_next
.Lbatch_down:
 call .Lexpected_hidden
 movss [rsp+4],xmm0
 imul rax,rbp,640*4
 lea rdx,[r13+rax]
 xor ecx,ecx
.Lbatch_check_hidden:
 movss xmm1,[rsp+4]
 movss xmm0,[rdx+rcx*4]
 call .Lnear
 test eax,eax
 jnz .Lbatch_bad
 inc ecx
 cmp ecx,640
 jb .Lbatch_check_hidden
 mov eax,[rsp]
 xor edx,edx
 mov ecx,13
 div ecx
 inc edx
 cvtsi2ss xmm0,edx
 mulss xmm0,[rip+.Linv8]
 mulss xmm0,[rsp+4]
 movss [rsp+8],xmm0
 imul rax,rbp,2560*4
 lea rdi,[r12+rax]
 xor ecx,ecx
.Lbatch_down_values:
 cvtsi2ss xmm0,ecx
 mulss xmm0,[rip+.Linv4096]
 addss xmm0,[rsp+8]
 movss [rdi+rcx*4],xmm0
 inc ecx
 cmp ecx,2560
 jb .Lbatch_down_values
.Lbatch_next:
 inc ebp
 cmp ebp,10
 jb .Lbatch_expert
 xor eax,eax
 jmp .Lbatch_return
.Lbatch_bad:
 mov eax,-77
.Lbatch_return:
 add rsp,24
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret

.globl flash_gdn
flash_gdn:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 mov r12,rdx
 mov r13,r9
 cmp rsi,6
 jne .Lgdn_bad
 lea rax,[rip+.Lconv]
 cmp rcx,rax
 jne .Lgdn_bad
 lea rax,[rip+.Lnorm]
 cmp r8,rax
 jne .Lgdn_bad
 call .Lcallback
 test eax,eax
 jnz .Lgdn_return
 inc qword ptr [rip+.Lgdn_count]
 xor ebx,ebx
.Lgdn_pack:
 mov eax,ebx
 xor edx,edx
 mov ecx,19
 div ecx
 sub edx,9
 cvtsi2ss xmm1,edx
 mulss xmm1,[rip+.Linv32]
 movss xmm0,[r12+rbx*4]
 call .Lnear
 test eax,eax
 jnz .Lgdn_bad
 inc ebx
 cmp ebx,10240
 jb .Lgdn_pack
 xor ebx,ebx
.Lgdn_z:
 cvtsi2ss xmm1,ebx
 mulss xmm1,[rip+.Linv4096]
 movss xmm0,[r12+10240*4+rbx*4]
 call .Lnear
 test eax,eax
 jnz .Lgdn_bad
 inc ebx
 cmp ebx,6144
 jb .Lgdn_z
 xor ebx,ebx
.Lgdn_gates:
 mov eax,ebx
 xor edx,edx
 mov ecx,3
 div ecx
 lea rax,[rip+.Lbeta_expected]
 movss xmm1,[rax+rdx*4]
 movss xmm0,[r12+16384*4+rbx*4]
 call .Lnear
 test eax,eax
 jnz .Lgdn_bad
 mov eax,ebx
 xor edx,edx
 mov ecx,6
 div ecx
 lea rax,[rip+.Ldecay_expected]
 movss xmm1,[rax+rdx*4]
 movss xmm0,[r12+16432*4+rbx*4]
 call .Lnear
 test eax,eax
 jnz .Lgdn_bad
 inc ebx
 cmp ebx,48
 jb .Lgdn_gates
 xor ebx,ebx
.Lgdn_output:
 mov eax,ebx
 xor edx,edx
 mov ecx,19
 div ecx
 sub edx,9
 cvtsi2ss xmm0,edx
 mulss xmm0,[rip+.Linv32]
 mov eax,ebx
 shr eax,7
 xor edx,edx
 mov ecx,3
 div ecx
 movss xmm1,[r12+16384*4+rdx*4]
 addss xmm0,xmm1
 mov eax,ebx
 shr eax,7
 xor edx,edx
 mov ecx,6
 div ecx
 addss xmm0,[r12+16432*4+rdx*4]
 movss [r13+rbx*4],xmm0
 inc ebx
 cmp ebx,6144
 jb .Lgdn_output
 xor eax,eax
 jmp .Lgdn_return
.Lgdn_bad:
 mov eax,-77
.Lgdn_return:
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits

.text
# API fixture: the analytic per-expert projections above supply known row
# values; this adapter checks the new paired IDs/weights and single output.
# The independent q0 run fixture tests unit arithmetic, without a driver.
.globl flash_moe_down
flash_moe_down:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,40
 mov r12,rdi
 mov r13,rsi
 mov r14,r9
 mov r15,[rsp+96]
 test r15,r15
 jz .Lweighted_bad
 cmp qword ptr [rsi+FT_NAME],FL_SHARE_DOWN
 je .Lweighted_shared
 cmp qword ptr [rsi+FT_NAME],FL_EXP_DOWN
 jne .Lweighted_bad
 cmp ecx,10
 jne .Lweighted_bad
 lea r9,[r12+FG_EXPDOWN]
 mov qword ptr [rsp],640
 call flash_mv_batch
 test eax,eax
 jnz .Lweighted_return
 xor ebx,ebx
.Lweighted_sparse_column:
 mov dword ptr [rsp+8],0
 xor ebp,ebp
.Lweighted_sparse_expert:
 lea rax,[rip+.Lexpected_weights]
 movss xmm1,[rax+rbp*4]
 movss xmm0,[r15+rbp*4]
 call .Lnear
 test eax,eax
 jnz .Lweighted_bad
 imul rax,rbp,2560*4
 lea rax,[r12+FG_EXPDOWN+rax]
 movss xmm0,[rax+rbx*4]
 mulss xmm0,[r15+rbp*4]
 addss xmm0,[rsp+8]
 movss [rsp+8],xmm0
 inc ebp
 cmp ebp,10
 jb .Lweighted_sparse_expert
 movss xmm0,[rsp+8]
 movss [r14+rbx*4],xmm0
 inc ebx
 cmp ebx,2560
 jb .Lweighted_sparse_column
 xor eax,eax
 jmp .Lweighted_return
.Lweighted_shared:
 cmp ecx,1
 jne .Lweighted_bad
 cmp dword ptr [rdx],0
 jne .Lweighted_bad
 lea rax,[rip+.Lshared_probability]
 mov rcx,[rip+.Lmode]
 movss xmm1,[rax+rcx*4]
 movss xmm0,[r15]
 call .Lnear
 test eax,eax
 jnz .Lweighted_bad
 mov rdi,r12
 mov rsi,r13
 xor edx,edx
 mov rcx,r8
 mov r8,r14
 mov r9,(640<<32)|2560
 call flash_graph_mv
 test eax,eax
 jnz .Lweighted_return
 xor ebx,ebx
1:
 movss xmm0,[r14+rbx*4]
 mulss xmm0,[r15]
 movss [r14+rbx*4],xmm0
 inc ebx
 cmp ebx,2560
 jb 1b
 xor eax,eax
 jmp .Lweighted_return
.Lweighted_bad:
 mov eax,-77
.Lweighted_return:
 add rsp,40
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
