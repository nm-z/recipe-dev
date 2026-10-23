.intel_syntax noprefix
.include "src/qwen_layout.inc"
.section .rodata
.Lcpu_symbol: .asciz "recipe_kernel"
.text
.globl cpu_open
.type cpu_open,@function
# Load a caller-selected native module. No compiler or GPU runtime is used.
cpu_open:
    push rbx
    push r12
    push r13
    sub rsp, 16
    mov r13, rdi
    mov r12, rsi
    mov eax, 1
    cpuid
    and ecx, 0x18001000
    cmp ecx, 0x18001000
    jne .Lcpu_unsupported
    xor ecx, ecx
    xgetbv
    and eax, 6
    cmp eax, 6
    jne .Lcpu_unsupported
    mov rdi, r12
    mov esi, 2
    call dlopen@PLT
    test rax, rax
    jz .Lcpu_load_error
    mov [r13+QM_KERNELS], rax
    mov rdi, rax
    lea rsi, [rip+.Lcpu_symbol]
    call dlsym@PLT
    test rax, rax
    jz .Lcpu_load_error
    xor ecx, ecx
1:  mov edx, ecx
    shl edx, 4
    mov [r13+rdx+QM_KERNELS+8], rax
    inc ecx
    cmp ecx, QK_COUNT
    jb 1b
    mov rax, [rip+expf@GOTPCREL]
    mov [r13+QM_CPU_EXP], rax
    mov rax, [rip+tanhf@GOTPCREL]
    mov [r13+QM_CPU_TANH], rax
    cmp dword ptr [r13+QM_CPU_THREADS], 0
    jne 2f
    call .Lcpu_available_threads
    mov [r13+QM_CPU_THREADS], eax
2:
    xor eax, eax
    jmp .Lcpu_open_return
.Lcpu_unsupported: mov eax, -95
    jmp .Lcpu_open_return
.Lcpu_load_error: mov eax, -80
.Lcpu_open_return:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret
.size cpu_open,.-cpu_open
.Lcpu_available_threads:
    sub rsp, 128
    xor edi, edi
    mov esi, 128
    mov rdx, rsp
    mov eax, 204
    syscall
    test rax, rax
    js 4f
    mov rsi, rsp
    mov r8, rax
    xor ecx, ecx
1:  mov rdx, [rsi]
2:  test rdx, rdx
    jz 3f
    lea rax, [rdx-1]
    and rdx, rax
    inc ecx
    jmp 2b
3:  add rsi, 8
    sub r8, 8
    ja 1b
    mov eax, ecx
    test eax, eax
    jnz 5f
4:  mov eax, 1
5:  add rsp, 128
    ret
.section .note.GNU-stack,"",@progbits
