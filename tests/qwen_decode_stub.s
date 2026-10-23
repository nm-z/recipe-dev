.intel_syntax noprefix
.include "src/qwen_layout.inc"
.section .rodata
ids: .long 11,279,12751,20448,572,17779,1119,1378,3598,5479,25,279,10867,12751,20448,323,279,18028,12751,20448,13,576,10867,12751
.section .bss
.balign 16
state: .zero QM_SIZE
logits: .zero 12
scenario: .zero 4
steps: .zero 4
.text
.globl qwen_open
qwen_open:
    mov QWORD PTR [rcx],0
    movzx eax,BYTE PTR [rdi]
    mov [rip+scenario],eax
    cmp eax,111
    je .Lopen_error
    lea rax,[rip+state]
    mov [rcx],rax
    mov DWORD PTR [rax+QM_VOCAB],3
    lea rdx,[rip+logits]
    mov [rax+QH_LOGITS],rdx
    mov DWORD PTR [rdx],0x3f800000
    mov DWORD PTR [rdx+4],0x40000000
    mov DWORD PTR [rdx+8],0x40400000
    cmp DWORD PTR [rip+scenario],110
    jne 1f
    mov DWORD PTR [rdx+4],0x7fc00000
1:  xor eax,eax
    ret
.Lopen_error:
    mov eax,2
    ret
.globl qwen_step
qwen_step:
    inc DWORD PTR [rip+steps]
    mov eax,[rip+steps]
    mov [rdi+QM_POSITION],eax
    cmp DWORD PTR [rip+scenario],112
    jne 1f
    inc DWORD PTR [rdi+QM_POSITION]
1:  sub eax,40
    jnc 2f
    xor eax,eax
2:  lea rdx,[rip+ids]
    mov edx,[rdx+rax*4]
    cmp DWORD PTR [rip+scenario],98
    jne 3f
    inc edx
3:  mov [rdi+QM_NEXT_ID],edx
    xor eax,eax
    ret
.globl qwen_close
qwen_close:
    xor eax,eax
    cmp DWORD PTR [rip+scenario],99
    jne 1f
    mov eax,77
1:  ret
.globl cuda_identity_report
cuda_identity_report:
    ret
.section .note.GNU-stack,"",@progbits
