.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Lpass: .asciz "PASS HC mix=2560 combine=10240 head_no_inject=1 error_propagation=1\n"
.Lfail: .asciz "FAIL HC closed-form fixture\n"
.Lhalf: .float 0.5
.Lfour: .float 4.0
.Ltolerance: .float 0.000002
.align 16
.Labs: .long 0x7fffffff,0,0,0
.section .bss
.align 64
.Lgraph: .skip FG_SIZE
.Llayer: .skip FL_SIZE
.Linput: .skip 40960
.Lscale: .skip 40960
.Lblock: .skip 10240
.Lfailmode: .skip 8
.Lcalls: .skip 8
.text
.globl main
main:
 push rbx
 lea rdi,[rip+.Linput]
 mov ecx,10240
 mov eax,0x3f800000
 rep stosd
 lea rdi,[rip+.Lscale]
 mov ecx,10240
 rep stosd
 lea rbx,[rip+.Lgraph]
 mov rdi,rbx
 lea rsi,[rip+.Llayer]
 lea rdx,[rip+.Linput]
 xor ecx,ecx
 mov r8d,1
 call flash_hc_mix
 test eax,eax
 jnz .Lbad
 cmp qword ptr [rip+.Lcalls],3
 jne .Lbad
 xor ecx,ecx
.Lcheck_mix:
 movss xmm0,[rbx+FG_MIX+rcx*4]
 subss xmm0,[rip+.Lhalf]
 andps xmm0,[rip+.Labs]
 ucomiss xmm0,[rip+.Ltolerance]
 ja .Lbad
 jp .Lbad
 inc ecx
 cmp ecx,2560
 jb .Lcheck_mix
 lea rdi,[rip+.Lblock]
 mov ecx,2560
 mov eax,0x40800000
 rep stosd
 lea rdi,[rip+.Linput]
 lea rsi,[rip+.Lblock]
 lea rdx,[rbx+FG_INJECT]
 call flash_hc_combine
 xor ecx,ecx
 lea rdx,[rip+.Linput]
.Lcheck_add:
 cmp dword ptr [rdx+rcx*4],0x40a00000
 jne .Lbad
 inc ecx
 cmp ecx,10240
 jb .Lcheck_add
 mov qword ptr [rip+.Lcalls],0
 mov rdi,rbx
 lea rsi,[rip+.Llayer]
 lea rdx,[rip+.Linput]
 mov ecx,40
 xor r8d,r8d
 call flash_hc_mix
 test eax,eax
 jnz .Lbad
 cmp qword ptr [rip+.Lcalls],2
 jne .Lbad
 mov qword ptr [rip+.Lfailmode],1
 mov rdi,rbx
 lea rsi,[rip+.Llayer]
 lea rdx,[rip+.Linput]
 xor ecx,ecx
 mov r8d,1
 call flash_hc_mix
 cmp eax,77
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
.globl flash_small
flash_small:
 lea rax,[rip+.Lscale]
 ret
.globl flash_graph_mv
flash_graph_mv:
 cmp qword ptr [rip+.Lfailmode],0
 jne .Lmock_error
 inc qword ptr [rip+.Lcalls]
 mov rdi,r8
 mov ecx,r9d
 xor eax,eax
 rep stosd
 ret
.Lmock_error:
 mov eax,77
 ret
.section .note.GNU-stack,"",@progbits
