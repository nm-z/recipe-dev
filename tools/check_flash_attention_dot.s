.intel_syntax noprefix
.section .rodata
.Lbig: .float 100000000.0
.Lnegative: .float -100000000.0
.Lone: .float 1.0
.Lfma_query: .float 100000008.0
.Lfma_cancel: .float -150000016.0
.Lthreehalves: .float 1.5
.Lpass: .asciz "PASS attention step CPU order key16_fma_tree=1 value4_fma_wave=1 serial_negative_controls=2 fused_rounding_negative_control=1"
.Lfailmsg: .asciz "FAIL attention step CPU order\n"
.bss
.balign 16
.Lquery: .skip 256*4
.Lkey: .skip 256*2
.Lprob: .skip 96*4
.Lvalues: .skip 96*2
.text
.globl main
main:
 push rbx
 sub rsp,16
 lea rbx,[rip+.Lkey]
 xor ecx,ecx
1: mov word ptr [rbx+rcx*2],0x3c00
 inc ecx
 cmp ecx,256
 jb 1b
 mov eax,[rip+.Lbig]
 mov [rip+.Lquery],eax
 mov eax,[rip+.Lone]
 mov [rip+.Lquery+4],eax
 mov eax,[rip+.Lnegative]
 mov [rip+.Lquery+16*4],eax
 lea rdi,[rip+.Lquery]
 lea rsi,[rip+.Lkey]
 mov edx,256
 call flash_attention_key_step
 movd eax,xmm0
 cmp eax,0x3f800000
 jne .Lfail
 # Wrong serial order loses the unit between the large cancelling terms.
 pxor xmm0,xmm0
 addss xmm0,[rip+.Lquery]
 addss xmm0,[rip+.Lquery+4]
 addss xmm0,[rip+.Lquery+16*4]
 movd eax,xmm0
 test eax,eax
 jnz .Lfail
 # A separate rounded product cancels to0; the retained FMA leaves exactly-4.
 lea rdi,[rip+.Lquery]
 xor esi,esi
 mov edx,256*4
 call memset@PLT
 mov eax,[rip+.Lfma_cancel]
 mov [rip+.Lquery],eax
 mov eax,[rip+.Lfma_query]
 mov [rip+.Lquery+16*4],eax
 mov word ptr [rip+.Lkey+16*2],0x3e00
 lea rdi,[rip+.Lquery]
 lea rsi,[rip+.Lkey]
 mov edx,256
 call flash_attention_key_step
 movd eax,xmm0
 cmp eax,0xc0800000
 jne .Lfail
 movss xmm0,[rip+.Lfma_query]
 mulss xmm0,[rip+.Lthreehalves]
 addss xmm0,[rip+.Lfma_cancel]
 movd eax,xmm0
 test eax,eax
 jnz .Lfail
 lea rbx,[rip+.Lvalues]
 xor ecx,ecx
1: mov word ptr [rbx+rcx*2],0x3c00
 inc ecx
 cmp ecx,96
 jb 1b
 mov eax,[rip+.Lbig]
 mov [rip+.Lprob],eax
 mov eax,[rip+.Lone]
 mov [rip+.Lprob+4],eax
 mov eax,[rip+.Lnegative]
 mov [rip+.Lprob+32*4],eax
 lea rdi,[rip+.Lprob]
 lea rsi,[rip+.Lvalues]
 mov edx,96
 mov ecx,2
 call flash_attention_value_step
 movd eax,xmm0
 cmp eax,0x3f800000
 jne .Lfail
 pxor xmm0,xmm0
 addss xmm0,[rip+.Lprob]
 addss xmm0,[rip+.Lprob+4]
 addss xmm0,[rip+.Lprob+32*4]
 movd eax,xmm0
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lout
.Lfail:
 lea rdi,[rip+.Lfailmsg]
 call puts@PLT
 mov eax,1
.Lout:
 add rsp,16
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
