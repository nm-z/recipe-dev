.intel_syntax noprefix
.section .rodata
.align 16
x: .float 1,1,1,1
w: .float 1,2,0,-1
expected: .long 0x3f7ffff8,0x3ffffff8,0,0xbf7ffff8
g: .long 0,0x80000000,0x3f800000,0xbf800000
u: .float 1,1,2,3
se: .float 0,0,1.4621172,-0.8068243
eps: .float 0.000001
.align 16
abs_mask: .long 0x7fffffff,0x7fffffff,0x7fffffff,0x7fffffff
hc_x: .float 1,2,0,-1
hc_expected: .long 0x3f7ffff8,0x3f7ffffe,0,0xbf7ffff8
pass: .ascii "PASS flash_rms grouped_hc silu_mul bounds\n"
.set pass_len,.-pass
fail: .ascii "FAIL flash_math\n"
.set fail_len,.-fail
.section .bss
.align 16
out: .zero 32
wide_x: .zero 40960
wide_w: .zero 40960
wide_out: .zero 40964
.text
.globl _start
_start:
    and rsp,-16
    lea rdi,[rip+out]
    lea rsi,[rip+x]
    lea rdx,[rip+w]
    mov ecx,4
    call flash_rms
    test eax,eax
    jnz .Lfail
    lea rsi,[rip+out]
    lea rdi,[rip+expected]
    mov ecx,4
    repe cmpsd
    jne .Lfail
    xor ecx,ecx
    call flash_rms
    cmp eax,-22
    jne .Lfail
    lea rdi,[rip+out]
    lea rsi,[rip+g]
    lea rdx,[rip+u]
    mov ecx,4
    call flash_silu_mul
    cmp dword ptr [rip+out+4],0x80000000
    jne .Lfail
    lea rdi,[rip+out]
    lea rsi,[rip+se]
    xor ecx,ecx
.Lcompare_silu:
    movss xmm0,dword ptr [rdi+rcx*4]
    subss xmm0,dword ptr [rsi+rcx*4]
    andps xmm0,xmmword ptr [rip+abs_mask]
    ucomiss xmm0,dword ptr [rip+eps]
    ja .Lfail
    jp .Lfail
    inc ecx
    cmp ecx,4
    jb .Lcompare_silu
    lea rdi,[rip+wide_x]
    lea rsi,[rip+wide_w]
    lea r8,[rip+hc_x]
    xor ecx,ecx
.Lfill:
    mov eax,ecx
    xor edx,edx
    mov r9d,2560
    div r9d
    mov eax,dword ptr [r8+rax*4]
    mov dword ptr [rdi+rcx*4],eax
    mov dword ptr [rsi+rcx*4],0x3f800000
    inc ecx
    cmp ecx,10240
    jb .Lfill
    mov dword ptr [rip+wide_out+40960],0x12345678
    lea rdi,[rip+wide_out]
    lea rsi,[rip+wide_x]
    lea rdx,[rip+wide_w]
    call flash_hc_norm
    lea rdi,[rip+wide_out]
    lea rsi,[rip+hc_expected]
    xor ecx,ecx
.Lcheck_hc:
    mov eax,ecx
    xor edx,edx
    mov r9d,2560
    div r9d
    mov eax,dword ptr [rsi+rax*4]
    cmp eax,dword ptr [rdi+rcx*4]
    jne .Lfail
    inc ecx
    cmp ecx,10240
    jb .Lcheck_hc
    cmp dword ptr [rip+wide_out+40960],0x12345678
    jne .Lfail
    mov eax,1
    mov edi,1
    lea rsi,[rip+pass]
    mov edx,pass_len
    syscall
    xor edi,edi
    jmp .Lexit
.Lfail:
    mov eax,1
    mov edi,2
    lea rsi,[rip+fail]
    mov edx,fail_len
    syscall
    mov edi,1
.Lexit:
    mov eax,231
    syscall
.section .note.GNU-stack,"",@progbits
