.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Ltie_bits: .long 0x3f801000,0x3f801001,0x3f800fff,0x3f803000,0x33000000,0x33000001,0x33800000,0x38800000,0x477fe000,0x477ff000,0x80000000
.Ltie_half: .word 0x3c00,0x3c01,0x3c00,0x3c02,0x0000,0x0001,0x0001,0x0400,0x7bff,0x7c00,0x8000
.Lone: .double 1.0
.Lmean: .double 131073.0
.Ll2_sum: .double 16777343.0
.Leps: .double 0.000001
.Lexp_cases: .float 0,1,-1,10,-100
.Lexp_expected: .long 0x3f800000,0x402df854,0x3ebc5ab2,0x46ac14ee,0x0000001b
.Llog_cases: .float 1,2,0.5,0,-1
.Llog_expected: .long 0,0x3f317218,0xbf317218,0xff800000,0x7fc00000
.Lpass: .asciz "PASS stored profile FP16 roundtrip=65536 tie_cases=11 RMS_model_rounding=1 L2_state_rounding=1 wide_sum=1 portable_scalar_cases=10 cuda=0"
.Lbad: .asciz "FAIL stored profile stage=%lu index=%lu\n"
.section .bss
.balign 16
.Lx: .skip 128*4
.Lw: .skip 128*4
.Lout: .skip 128*4+4
.Lexpected: .skip 4
.Lstage: .skip 8
.text
.globl main
main:
 push rbx
 push r12
 sub rsp,8
 mov qword ptr [rip+.Lstage],1
 xor ebx,ebx
.Lhalf_loop:
 mov edi,ebx
 call flash_half_to_f32
 call flash_f32_to_half
 mov edx,ebx
 and edx,0x7c00
 cmp edx,0x7c00
 jne 1f
 mov edx,ebx
 and edx,0x3ff
 test edx,edx
 jz 1f
 mov edx,ebx
 or edx,0x200
 cmp eax,edx
 jne .Lfail
 jmp 2f
1:
 cmp eax,ebx
 jne .Lfail
2:
 inc ebx
 cmp ebx,65536
 jb .Lhalf_loop
 mov qword ptr [rip+.Lstage],2
 xor ebx,ebx
.Lties:
 lea rax,[rip+.Ltie_bits]
 movss xmm0,[rax+rbx*4]
 call flash_f32_to_half
 lea rdx,[rip+.Ltie_half]
 cmp ax,[rdx+rbx*2]
 jne .Lfail
 inc ebx
 cmp ebx,11
 jb .Lties
 mov qword ptr [rip+.Lstage],3
 lea rdi,[rip+.Lx]
 mov ecx,128
 mov eax,0x3f800000
 rep stosd
 lea rdi,[rip+.Lw]
 mov ecx,128
 rep stosd
 mov dword ptr [rip+.Lx],0x45800000
 mov dword ptr [rip+.Lout+128*4],0x12345678
 # Closed-form double sum is 4096^2 + 127. Its RMS mean rounds to the
 # exactly representable 131073 before the model root/reciprocal wrappers.
 movsd xmm0,[rip+.Lmean]
 sqrtsd xmm0,xmm0
 cvtsd2ss xmm0,xmm0
 cvtss2sd xmm0,xmm0
 movsd xmm1,[rip+.Lone]
 divsd xmm1,xmm0
 cvtsd2ss xmm1,xmm1
 movss [rip+.Lexpected],xmm1
 lea rdi,[rip+.Lout]
 lea rsi,[rip+.Lx]
 lea rdx,[rip+.Lw]
 mov ecx,128
 call flash_rms
 test eax,eax
 jnz .Lfail
 mov eax,[rip+.Lexpected]
 cmp eax,[rip+.Lout+4]
 jne .Lfail
 cmp dword ptr [rip+.Lout+128*4],0x12345678
 jne .Lfail
 mov qword ptr [rip+.Lstage],4
 # L2 has no mean or epsilon addition: its state-width root and reciprocal
 # round to the model once, then multiply with the model-rounded wrapper.
 movsd xmm0,[rip+.Ll2_sum]
 sqrtsd xmm0,xmm0
 movsd xmm1,[rip+.Lone]
 divsd xmm1,xmm0
 cvtsd2ss xmm1,xmm1
 movss [rip+.Lexpected],xmm1
 lea rdi,[rip+.Lout]
 lea rsi,[rip+.Lx]
 mov edx,128
 call flash_l2
 test eax,eax
 jnz .Lfail
 mov eax,[rip+.Lexpected]
 cmp eax,[rip+.Lout+4]
 jne .Lfail
 lea rdi,[rip+.Lx]
 xor eax,eax
 mov ecx,128
 rep stosd
 mov qword ptr [rip+.Lstage],5
 lea rdi,[rip+.Lout]
 lea rsi,[rip+.Lx]
 mov edx,128
 call flash_l2
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Lout]
 mov ecx,128
 xor eax,eax
 repe scasd
 jne .Lfail
 cmp dword ptr [rip+.Lout+128*4],0x12345678
 jne .Lfail
 mov qword ptr [rip+.Lstage],6
 xor ebx,ebx
.Lscalar_cases:
 lea rax,[rip+.Lexp_cases]
 movss xmm0,[rax+rbx*4]
 call flash_state_expf
 movd eax,xmm0
 lea rdx,[rip+.Lexp_expected]
 cmp eax,[rdx+rbx*4]
 jne .Lfail
 lea rax,[rip+.Llog_cases]
 movss xmm0,[rax+rbx*4]
 call flash_state_logf
 movd eax,xmm0
 lea rdx,[rip+.Llog_expected]
 cmp eax,[rdx+rbx*4]
 jne .Lfail
 inc ebx
 cmp ebx,5
 jb .Lscalar_cases
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lout_main
.Lfail:
 lea rdi,[rip+.Lbad]
 mov rsi,[rip+.Lstage]
 mov rdx,rbx
 xor eax,eax
 call printf@PLT
 mov eax,1
.Lout_main:
 add rsp,8
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
