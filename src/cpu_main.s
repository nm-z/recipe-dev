.intel_syntax noprefix
.include "src/qwen_layout.inc"
.section .rodata
.Lusage: .asciz "usage: recipe cpu MODEL.gguf PROMPT.ids COUNT MODULE.so\n"
.Lfailure: .asciz "recipe: CPU stage=%s status=%ld\n"
.Larguments: .asciz "arguments"
.Lprompt: .asciz "prompt IDs"
.Lemit: .asciz "ELF emission"
.Lload: .asciz "model load"
.Lprefill: .asciz "prefill"
.Ldecode: .asciz "decode"
.Lclose: .asciz "model close"
.Lfirst: .asciz "%u"
.Lnext: .asciz ", %u"
.Lids: .asciz "ids=["
.Lend: .asciz "]"
.Lrates: .asciz "backend=cpu prompt_tokens=%lu generated_ids=%lu position=%u finite_logits=%lu vocabulary=%u load_seconds=%.6f prefill_seconds=%.6f decode_seconds=%.6f\n"
.Lbillion: .double 1000000000
.text
.globl cpu_seconds
.type cpu_seconds,@function
cpu_seconds:
    sub rsp, 24
    mov edi, 1
    mov rsi, rsp
    call clock_gettime@PLT
    test eax, eax
    jnz 1f
    cvtsi2sd xmm0, qword ptr [rsp]
    cvtsi2sd xmm1, qword ptr [rsp+8]
    divsd xmm1, [rip+.Lbillion]
    addsd xmm0, xmm1
1:  add rsp, 24
    ret
.size cpu_seconds,.-cpu_seconds
.globl cpu_main
.type cpu_main,@function
# argv starts after the cpu command; argc is exactly four.
cpu_main:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88
    mov r12, rdi
    mov qword ptr [rsp], 0
    mov qword ptr [rsp+8], 0
    mov qword ptr [rsp+16], 0
    lea r13, [rip+.Larguments]
    cmp rsi, 4
    jne .Lcpu_usage
    mov rdi, [r12+16]
    mov rsi, rsp
    add rsi, 80
    mov edx, 10
    call strtoul@PLT
    test rax, rax
    jz .Lcpu_usage
    mov edx, 0xffffffff
    cmp rax, rdx
    ja .Lcpu_usage
    mov rcx, [rsp+80]
    cmp byte ptr [rcx], 0
    jne .Lcpu_usage
    mov r14, rax
    mov qword ptr [rsp+16], 0
    lea r13, [rip+.Lprompt]
    mov rdi, [r12+8]
    call token_ids_load
    test rax, rax
    jnz .Lcpu_error
    mov [rsp+8], rdx
    mov r15, rcx
    lea r13, [rip+.Lemit]
    mov rdi, [r12+24]
    call elf_write_so
    test rax, rax
    js .Lcpu_error
    lea r13, [rip+.Lload]
    call cpu_seconds
    movsd [rsp+24], xmm0
    mov rdi, [r12]
    mov rsi, r15
    add rsi, r14
    jc .Lcpu_bad_argument
    mov eax, 0xffffffff
    cmp rsi, rax
    ja .Lcpu_bad_argument
    mov rdx, [r12+24]
    lea rcx, [rsp]
    call qwen_open_cpu
    test rax, rax
    jnz .Lcpu_error
    call cpu_seconds
    subsd xmm0, [rsp+24]
    movsd [rsp+32], xmm0
    mov rdi, r14
    shl rdi, 2
    call heap_alloc
    test rax, rax
    js .Lcpu_error
    mov [rsp+16], rax
    lea r13, [rip+.Lprefill]
    call cpu_seconds
    movsd [rsp+24], xmm0
    xor ebx, ebx
.Lcpu_prefill:
    mov rdi, [rsp]
    mov rax, [rsp+8]
    mov esi, [rax+rbx*4]
    xor edx, edx
    lea rax, [rbx+1]
    cmp rax, r15
    sete dl
    call qwen_step
    test eax, eax
    jnz .Lcpu_error
    inc rbx
    cmp rbx, r15
    jb .Lcpu_prefill
    call cpu_seconds
    subsd xmm0, [rsp+24]
    movsd [rsp+40], xmm0
    mov rax, [rsp]
    mov edx, [rax+QM_NEXT_ID]
    mov rax, [rsp+16]
    mov [rax], edx
    lea r13, [rip+.Ldecode]
    call cpu_seconds
    movsd [rsp+24], xmm0
    mov ebx, 1
.Lcpu_decode:
    cmp rbx, r14
    jae .Lcpu_report
    mov rdi, [rsp]
    mov rax, [rsp+16]
    mov esi, [rax+rbx*4-4]
    mov edx, 1
    call qwen_step
    test eax, eax
    jnz .Lcpu_error
    mov rax, [rsp]
    mov edx, [rax+QM_NEXT_ID]
    mov rax, [rsp+16]
    mov [rax+rbx*4], edx
    inc rbx
    jmp .Lcpu_decode
.Lcpu_report:
    call cpu_seconds
    subsd xmm0, [rsp+24]
    movsd [rsp+48], xmm0
    mov rax, [rsp]
    mov rbp, [rax+QH_LOGITS]
    mov ecx, [rax+QM_VOCAB]
    mov [rsp+56], rcx
    mov edx, [rax+QM_POSITION]
    mov [rsp+64], rdx
    xor eax, eax
    xor ebx, ebx
1:  mov edx, [rbp+rax*4]
    and edx, 0x7f800000
    cmp edx, 0x7f800000
    je 2f
    inc ebx
2:  inc eax
    cmp eax, ecx
    jb 1b
    cmp ebx, ecx
    jne .Lcpu_bad_logits
    mov [rsp+72], rbx
    lea rdi, [rip+.Lids]
    xor eax, eax
    call printf@PLT
    xor ebx, ebx
3:  lea rdi, [rip+.Lfirst]
    test rbx, rbx
    jz 4f
    lea rdi, [rip+.Lnext]
4:  mov rax, [rsp+16]
    mov esi, [rax+rbx*4]
    xor eax, eax
    call printf@PLT
    inc rbx
    cmp rbx, r14
    jb 3b
    lea rdi, [rip+.Lend]
    call puts@PLT
    lea rdi, [rip+.Lrates]
    mov rsi, r15
    mov rdx, r14
    mov rcx, [rsp+64]
    mov r8, [rsp+72]
    mov r9, [rsp+56]
    movsd xmm0, [rsp+32]
    movsd xmm1, [rsp+40]
    movsd xmm2, [rsp+48]
    mov eax, 3
    call printf@PLT
    lea r13, [rip+.Lclose]
    mov rdi, [rsp]
    call qwen_close
    mov qword ptr [rsp], 0
    test eax, eax
    jnz .Lcpu_error
    xor ebx, ebx
    jmp .Lcpu_cleanup
.Lcpu_bad_logits:
    mov eax, -33
    jmp .Lcpu_error
.Lcpu_bad_argument:
    mov eax, -22
.Lcpu_error:
    movsxd rdx, eax
    lea rdi, [rip+.Lfailure]
    mov rsi, r13
    xor eax, eax
    call printf@PLT
    mov ebx, 1
    jmp .Lcpu_cleanup
.Lcpu_usage:
    lea rdi, [rip+.Lusage]
    xor eax, eax
    call printf@PLT
    mov ebx, 2
.Lcpu_cleanup:
    mov rdi, [rsp]
    call qwen_close
    mov rdi, [rsp+8]
    call heap_free
    mov rdi, [rsp+16]
    call heap_free
    mov eax, ebx
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.size cpu_main,.-cpu_main
.section .note.GNU-stack,"",@progbits
