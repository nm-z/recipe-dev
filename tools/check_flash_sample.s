.intel_syntax noprefix
.section .rodata
.Lone: .float 1.0
.Lzero: .float 0.0
.Lnegative: .float -1.0
.Llogits: .float 0.0,0.0,0.0,0.0
.Lskew: .float 1.0986122886681098,0.0
.Lnonfinite: .long 0x3f800000,0x7fc00000
.Lpass: .asciz "PASS sampling uniform_draws=10000 skew_draws=10000 greedy_ties=1 invalid_rejected=1 scratch_guards=1\n"
.Lfail: .asciz "FAIL sampling fixture\n"
.section .bss
.align 16
.Lweights: .skip 20
.Lseed: .skip 8
.Lcounts: .skip 32
.text
.globl main
main:
 push rbx
 mov dword ptr [rip+.Lweights+16],0x12345678
 lea rdi,[rip+.Llogits]
 mov esi,4
 lea rdx,[rip+.Lweights]
 lea rcx,[rip+.Lseed]
 movss xmm0,[rip+.Lzero]
 call flash_sample
 test rax,rax
 jnz .Lbad
 xor ebx,ebx
.Luniform:
 lea rdi,[rip+.Llogits]
 mov esi,4
 lea rdx,[rip+.Lweights]
 lea rcx,[rip+.Lseed]
 movss xmm0,[rip+.Lone]
 call flash_sample
 cmp rax,4
 jae .Lbad
 lea rdx,[rip+.Lcounts]
 inc qword ptr [rdx+rax*8]
 inc ebx
 cmp ebx,10000
 jb .Luniform
 xor ecx,ecx
 lea rdx,[rip+.Lcounts]
1: cmp qword ptr [rdx+rcx*8],2300
 jb .Lbad
 cmp qword ptr [rdx+rcx*8],2700
 ja .Lbad
 inc ecx
 cmp ecx,4
 jb 1b
 mov qword ptr [rip+.Lcounts],0
 xor ebx,ebx
.Lskew_loop:
 lea rdi,[rip+.Lskew]
 mov esi,2
 lea rdx,[rip+.Lweights]
 lea rcx,[rip+.Lseed]
 movss xmm0,[rip+.Lone]
 call flash_sample
 cmp rax,2
 jae .Lbad
 test rax,rax
 jnz 2f
 inc qword ptr [rip+.Lcounts]
2: inc ebx
 cmp ebx,10000
 jb .Lskew_loop
 cmp qword ptr [rip+.Lcounts],7100
 jb .Lbad
 cmp qword ptr [rip+.Lcounts],7900
 ja .Lbad
 cmp dword ptr [rip+.Lweights+16],0x12345678
 jne .Lbad
 lea rdi,[rip+.Lnonfinite]
 mov esi,2
 lea rdx,[rip+.Lweights]
 lea rcx,[rip+.Lseed]
 movss xmm0,[rip+.Lone]
 call flash_sample
 cmp rax,-1
 jne .Lbad
 lea rdi,[rip+.Llogits]
 mov esi,4
 lea rdx,[rip+.Lweights]
 lea rcx,[rip+.Lseed]
 movss xmm0,[rip+.Lnegative]
 call flash_sample
 cmp rax,-1
 jne .Lbad
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 pop rbx
 ret
.Lbad:
 lea rdi,[rip+.Lfail]
 call puts@PLT
 mov eax,1
 pop rbx
 ret
# This fixture links the production argmax through flash_forward.o.
# Other forward symbols are unreachable and stubbed solely for this CPU test.
.globl flash_hc_mix,flash_hc_combine,flash_linear,flash_attention,flash_ffn,flash_ple,flash_row,flash_small,flash_rms,flash_graph_mv
flash_hc_mix:
flash_hc_combine:
flash_linear:
flash_attention:
flash_ffn:
flash_ple:
flash_row:
flash_small:
flash_rms:
flash_graph_mv:
 ud2
.section .note.GNU-stack,"",@progbits
