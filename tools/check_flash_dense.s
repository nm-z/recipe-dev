.intel_syntax noprefix
.section .rodata
.Lpass: .asciz "PASS canonical dense CPU references full_FMA128=1 step_muladd_wave32=4 incorrect_reset64=2 bias_after_fold=1 cuda=0"
.Lbad: .asciz "FAIL canonical dense selector\n"
.Lone: .float 1.0
.section .bss
.balign 16
.Linput: .skip 128*4
.Lproduct: .skip 128*4
.Lsum: .skip 4
.text
.globl main
main:
 push rbx
 sub rsp,16
 lea rax,[rip+.Linput]
 mov dword ptr [rax],0x4b800000
 mov dword ptr [rax+4],0x3f800000
 mov dword ptr [rax+8],0xcb800000
 mov dword ptr [rax+12],0x3f800000
 mov dword ptr [rax+256],0x4b800000
 mov dword ptr [rax+260],0x3f800000
 mov dword ptr [rax+264],0xcb800000
 mov dword ptr [rax+268],0x3f800000
 mov dword ptr [rip+.Lsum],0
 xor ebx,ebx
.Lfull:
 lea rax,[rip+.Linput]
 movss xmm0,[rax+rbx*4]
 movss xmm1,[rip+.Lone]
 movss xmm2,[rip+.Lsum]
 call fmaf@PLT
 movss [rip+.Lsum],xmm0
 inc ebx
 cmp ebx,128
 jb .Lfull
 movd eax,xmm0
 cmp eax,0x3f800000
 jne .Lfail
 addss xmm0,[rip+.Lone]
 movd eax,xmm0
 cmp eax,0x40000000
 jne .Lfail
 xor ebx,ebx
.Lproducts:
 lea rax,[rip+.Linput]
 movss xmm0,[rax+rbx*4]
 mulss xmm0,[rip+.Lone]
 lea rax,[rip+.Lproduct]
 movss [rax+rbx*4],xmm0
 inc ebx
 cmp ebx,128
 jb .Lproducts
 lea rdi,[rip+.Lproduct]
 mov esi,128
 call flash_sum_wave_f32
 movd eax,xmm0
 cmp eax,0x40800000
 jne .Lfail
 addss xmm0,[rip+.Lone]
 movd eax,xmm0
 cmp eax,0x40a00000
 jne .Lfail
 # A forbidden reset at the64-term staging boundary yields two unit sums1.
 mov dword ptr [rip+.Lsum],0
 mov dword ptr [rsp],0
 xor ebx,ebx
.Lreset:
 lea rax,[rip+.Linput]
 movss xmm0,[rax+rbx*4]
 movss xmm1,[rip+.Lone]
 movss xmm2,[rip+.Lsum]
 call fmaf@PLT
 movss [rip+.Lsum],xmm0
 inc ebx
 cmp ebx,64
 jne 1f
 movss [rsp],xmm0
 mov dword ptr [rip+.Lsum],0
1:
 cmp ebx,128
 jb .Lreset
 addss xmm0,[rsp]
 movd eax,xmm0
 cmp eax,0x40000000
 jne .Lfail
 addss xmm0,[rip+.Lone]
 movd eax,xmm0
 cmp eax,0x40400000
 jne .Lfail
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lout
.Lfail:
 lea rdi,[rip+.Lbad]
 call puts@PLT
 mov eax,1
.Lout:
 add rsp,16
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
