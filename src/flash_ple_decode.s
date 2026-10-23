.intel_syntax noprefix
.section .rodata
# Retained GGML IQ4_NL grid, also used by native device flash_weight(type20).
.Lgrid: .long -127,-104,-83,-65,-49,-35,-22,-10,1,13,25,38,53,69,89,113
.text
.globl flash_ple_row_decode
.type flash_ple_row_decode,@function
# packed,out,row_bytes,type ->status. Canonical PLE rows contain160 values.
# This actor-boundary leaf does no row I/O, engine work, or GPU operations.
flash_ple_row_decode:
 test rdi,rdi
 jz .Lbad
 test rsi,rsi
 jz .Lbad
 cmp ecx,20
 je .Liq4
 test ecx,ecx
 jnz .Lunsupported
 cmp rdx,640
 jne .Lbad
 xchg rdi,rsi
 mov edx,160
 jmp weight_row_decode
.Liq4:
 cmp rdx,90
 jne .Lbad
 push rbx
 push r12
 push r13
 push r14
 push r15
 sub rsp,96
 mov r12,rdi
 mov r13,rsi
 # Packet staging can decode a packed row in its final640-byte value slot.
 # Retain all90 input bytes before any output store overwrites that slot.
 mov rdi,rsp
 mov rsi,r12
 mov edx,90
 call memcpy@PLT
 mov r12,rsp
 lea r15,[rip+.Lgrid]
 xor ebx,ebx
.Lblock:
 movzx edi,word ptr [r12]
 call weight_half
 movaps xmm2,xmm0
 xor r14d,r14d
.Lvalue:
 mov eax,r14d
 and eax,15
 movzx edx,byte ptr [r12+rax+2]
 cmp r14d,16
 jb 1f
 shr edx,4
1: and edx,15
 cvtsi2ss xmm0,dword ptr [r15+rdx*4]
 mulss xmm0,xmm2
 movss [r13+r14*4],xmm0
 inc r14d
 cmp r14d,32
 jb .Lvalue
 add r12,18
 add r13,128
 inc ebx
 cmp ebx,5
 jb .Lblock
 xor eax,eax
 add rsp,96
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbx
 ret
.Lbad:
 mov eax,-22
 ret
.Lunsupported:
 mov eax,-95
 ret
.size flash_ple_row_decode,.-flash_ple_row_decode
.section .note.GNU-stack,"",@progbits
