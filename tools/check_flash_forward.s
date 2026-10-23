.intel_syntax noprefix
.include "src/flash_graph.inc"
.include "src/flash_engine.inc"
.section .rodata
.Lpass: .asciz "PASS forward positions=2 target_layers=96 mtp_layers=1 previous_hidden=1 lane_norm=1 head_position=1 capacity=1 invalid_token=1 nonfinite=1 poisoned_error=1 missing_bridge_no_fallback=1 bound_prefill_rejected=1\n"
.Lbadmsg: .asciz "FAIL forward state fixture\n"
.Ltol: .float 0.000001
.Lfive: .float 5.0
.Llanes: .float 1.0,2.0,-3.0,4.0
.Lmtp_expected: .float 5.0,5.0,3.0,5.0
.align 16
.Lmask: .long 0x7fffffff,0,0,0
.section .bss
.align 64
.Lg: .skip FG_SIZE
.Llayers: .skip 50*FL_SIZE
.Lnorm: .skip 40960
.Lcounts: .skip 32
.Lfailure: .skip 8
.Lvalues: .skip 16
.Le: .skip E_SIZE
.text
.globl main
main:
 push rbx
 lea rbx,[rip+.Lg]
 lea rax,[rip+.Llayers]
 mov [rbx+FG_LAYERS],rax
 lea rdx,[rax+49*FL_SIZE]
 mov [rbx+FG_HEAD],rdx
 mov qword ptr [rbx+FG_MTP],1
 mov qword ptr [rbx+FG_MAXCTX],2
 lea rdi,[rip+.Lnorm]
 mov eax,0x3f800000
 mov ecx,10240
 rep stosd
 mov rdi,rbx
 mov esi,17
 call flash_forward
 test eax,eax
 jnz .Lbad
 cmp qword ptr [rbx+FG_MTPVALID],0
 jne .Lbad
 # Unequal lane magnitudes expose a whole-stream MTP normalization.
 xor ecx,ecx
.Lfill_prev:
 mov eax,ecx
 xor edx,edx
 mov esi,2560
 div esi
 lea rdx,[rip+.Llanes]
 mov eax,[rdx+rax*4]
 mov [rbx+FG_RES+rcx*4],eax
 inc ecx
 cmp ecx,10240
 jb .Lfill_prev
 mov rdi,rbx
 mov esi,18
 call flash_forward
 test eax,eax
 jnz .Lbad
 cmp qword ptr [rbx+FG_POS],2
 jne .Lbad
 cmp qword ptr [rbx+FG_MTPSAMPLES],0
 jne .Lbad
 cmp qword ptr [rbx+FG_MTPMATCH],0
 jne .Lbad
 cmp qword ptr [rbx+FG_MTPVALID],1
 jne .Lbad
 cmp qword ptr [rbx+FG_DRAFT_ID],7
 jne .Lbad
 cmp qword ptr [rbx+FG_TARGET_ID],7
 jne .Lbad
 cmp qword ptr [rip+.Lcounts],72
 jne .Lbad
 cmp qword ptr [rip+.Lcounts+8],25
 jne .Lbad
 cmp qword ptr [rip+.Lcounts+16],97
 jne .Lbad
 cmp qword ptr [rip+.Lcounts+24],2
 jne .Lbad
 xor ecx,ecx
.Lrescheck:
 cmp dword ptr [rbx+FG_RES+rcx*4],0x43000000
 jne .Lbad
 mov eax,ecx
 xor edx,edx
 mov esi,2560
 div esi
 lea rdx,[rip+.Llanes]
 mov edx,[rdx+rax*4]
 cmp dword ptr [rbx+FG_PREV+rcx*4],edx
 jne .Lbad
 lea rdx,[rip+.Lmtp_expected]
 movss xmm0,[rbx+FG_MTPRES+rcx*4]
 subss xmm0,[rdx+rax*4]
 andps xmm0,[rip+.Lmask]
 ucomiss xmm0,[rip+.Ltol]
 ja .Lbad
 jp .Lbad
 inc ecx
 cmp ecx,10240
 jb .Lrescheck
 mov rdi,rbx
 mov esi,19
 call flash_forward
 cmp eax,-28
 jne .Lbad
 mov rdi,rbx
 mov esi,FLASH_VOCAB
 call flash_forward
 cmp eax,-22
 jne .Lbad
 cmp qword ptr [rip+.Lcounts],72
 jne .Lbad
 lea rdi,[rip+.Lvalues]
 mov dword ptr [rdi],0x3f800000
 mov dword ptr [rdi+4],0x3f800000
 mov esi,2
 call flash_argmax
 test rax,rax
 jnz .Lbad
 lea rdi,[rip+.Lvalues]
 mov dword ptr [rdi+4],0x7fc00000
 mov esi,2
 call flash_argmax
 cmp rax,-1
 jne .Lbad
 lea rdi,[rip+.Lvalues]
 mov dword ptr [rdi+4],0xff800000
 mov esi,2
 call flash_argmax
 cmp rax,-1
 jne .Lbad
 mov qword ptr [rbx+FG_MAXCTX],3
 mov qword ptr [rip+.Lfailure],77
 mov rdi,rbx
 mov esi,19
 call flash_forward
 cmp eax,77
 jne .Lbad
 cmp qword ptr [rbx+FG_ERROR],77
 jne .Lbad
 mov qword ptr [rip+.Lfailure],0
 mov rdi,rbx
 mov esi,20
 call flash_forward
 cmp eax,77
 jne .Lbad
 cmp qword ptr [rbx+FG_POS],2
 jne .Lbad
 mov qword ptr [rbx+FG_ERROR],0
 lea rax,[rip+.Le]
 mov [rbx+FG_ENGINE],rax
 mov qword ptr [rax+E_PERSIST],1
 mov rdi,rbx
 mov esi,19
 call flash_forward
 cmp eax,-95
 jne .Lbad
 mov rdi,rbx
 mov esi,19
 call flash_forward_prefill
 cmp eax,-95
 jne .Lbad
 cmp qword ptr [rbx+FG_POS],2
 jne .Lbad
 cmp qword ptr [rbx+FG_ERROR],0
 jne .Lbad
 cmp qword ptr [rip+.Lcounts],72
 jne .Lbad
 cmp qword ptr [rbx+FG_TOKENS+2*8],19
 jne .Lbad
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 pop rbx
 ret
.Lbad:
 lea rdi,[rip+.Lbadmsg]
 call puts@PLT
 mov eax,1
 pop rbx
 ret
.globl flash_small
flash_small:
 lea rax,[rip+.Lnorm]
 ret
.globl flash_row
flash_row:
 mov rdi,r8
 mov ecx,2560
 mov eax,0x3f800000
 rep stosd
 xor eax,eax
 ret
.globl flash_graph_mv
flash_graph_mv:
 mov eax,[rip+.Lfailure]
 test eax,eax
 jnz .Lmv_return
 cmp r9d,2560
 je .Lmtp_projection
 mov rdi,r8
 mov ecx,r9d
 xor eax,eax
 rep stosd
 cmp r9d,FLASH_VOCAB
 jne .Lmv_return
 mov dword ptr [r8+7*4],0x3f800000
.Lmv_return:
 ret
.Lmtp_projection:
 movss xmm0,[rcx]
 addss xmm0,[rcx+2560*4]
 movd eax,xmm0
 mov rdi,r8
 mov ecx,2560
 rep stosd
 xor eax,eax
 ret
.globl flash_linear
flash_linear:
 inc qword ptr [rip+.Lcounts]
 mov rdi,rcx
 mov ecx,2560
 mov eax,0x3f800000
 rep stosd
 xor eax,eax
 ret
.globl flash_attention,flash_attention_full
flash_attention_full:
flash_attention:
 mov rax,[rdi+FG_POS]
 cmp rax,[rsi+FL_KVLEN]
 jne .Lcache_bad
 inc qword ptr [rsi+FL_KVLEN]
 inc qword ptr [rip+.Lcounts+8]
 mov rdi,rcx
 mov ecx,2560
 mov eax,0x3f800000
 rep stosd
 xor eax,eax
 ret
.Lcache_bad:
 mov eax,-22
 ret
.globl flash_ffn
flash_ffn:
 inc qword ptr [rip+.Lcounts+16]
 mov rdi,rcx
 mov ecx,2560
 mov eax,0x40000000
 rep stosd
 xor eax,eax
 ret
.globl flash_ple
flash_ple:
 inc qword ptr [rip+.Lcounts+24]
 mov eax,0xc1880000
 movd xmm1,eax
 xor ecx,ecx
.Lple_add:
 movss xmm0,[rdi+FG_RES+rcx*4]
 addss xmm0,xmm1
 movss [rdi+FG_RES+rcx*4],xmm0
 inc ecx
 cmp ecx,10240
 jb .Lple_add
 xor eax,eax
 ret
.section .note.GNU-stack,"",@progbits
