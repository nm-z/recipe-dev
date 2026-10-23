.include "tests/test.inc"
.include "src/qwen_layout.inc"
.section .rodata
.Lpath: .asciz "build/check-elf-cpu.so"
.Lmissing: .asciz "build/nonexistent-parent/check-elf-cpu.so"
.Llabel: .asciz "native CPU ELF contract"
.Lsuccess: .asciz "CPU ELF metadata=PASS emitted_bytes=match dlopen_add=PASS attention_64_lane_reset=PASS invalid_calls=7 guard_bytes=match"
.Lx: .float 0.25, -2, 3.5
.Ly: .float 0.5, 0.75, -0.25
.Lwant: .float 0.75, -1.25, 3.25
.Lcount: .long 3
.Lxp: .quad .Lx
.Lyp: .quad .Ly
.Largs: .quad .Lxp, .Lyp, .Lzp, .Lcount
.Lq:
    .fill 128, 4, 0x3f800000
    .fill 128, 4, 0
.Lk:
    .fill 128, 4, 0x40000000
.Lheads: .long 2
.Lkv: .long 1
.Ldim: .long 128
.Ltokens: .long 1
.Lqp: .quad .Lq
.Lkp: .quad .Lk
.Lscore_args: .quad .Lqp, .Lkp, .Lscorep, .Lheads, .Lkv, .Ldim, .Ltokens
.Lscore_want: .float 22.627416997969522, 0
.bss
.balign 16
.Lmodel: .skip QM_SIZE
.Lbuffer: .skip 65552
.Lz: .skip 12
.Lzp: .skip 8
.Lscores: .skip 8
.Lscorep: .skip 8
.text
.globl main
main:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    xor edi, edi
    mov esi, 65536
    call x86_emit_kernels
    EXPECT -22, .Llabel
    lea rdi, [rip+.Lbuffer]
    mov esi, 1
    mov byte ptr [rdi], 0x5a
    call x86_emit_kernels
    EXPECT -28, .Llabel
    movzx eax, byte ptr [rip+.Lbuffer]
    EXPECT 0x5a, .Llabel
    lea rdi, [rip+.Lbuffer]
    mov esi, 65536
    call x86_emit_kernels
    test rax, rax
    js .Lbad
    mov r12, rax
    mov byte ptr [rdi], 0xa5
    xor edi, edi
    lea rsi, [rip+.Lbuffer]
    mov rdx, r12
    call elf_write_kernel
    EXPECT -22, .Llabel
    lea rdi, [rip+.Lpath]
    xor esi, esi
    mov rdx, r12
    call elf_write_kernel
    EXPECT -22, .Llabel
    lea rdi, [rip+.Lpath]
    lea rsi, [rip+.Lbuffer]
    xor edx, edx
    call elf_write_kernel
    EXPECT -22, .Llabel
    lea rdi, [rip+.Lpath]
    lea rsi, [rip+.Lbuffer]
    mov rdx, -1
    call elf_write_kernel
    EXPECT -75, .Llabel
    lea rdi, [rip+.Lmissing]
    lea rsi, [rip+.Lbuffer]
    mov rdx, r12
    call elf_write_kernel
    EXPECT -2, .Llabel
    lea rdi, [rip+.Lpath]
    call elf_write_so
    test rax, rax
    js .Lbad
    mov r14, rax
    lea rdi, [rip+.Lpath]
    call test_load
    mov r13, rax
    mov rax, rdx
    mov rdi, rax
    mov rsi, r14
    lea rdx, [rip+.Llabel]
    call test_equal
    mov eax, [r13]
    EXPECT 0x464c457f, .Llabel
    movzx eax, word ptr [r13+16]
    EXPECT 3, .Llabel
    movzx eax, word ptr [r13+18]
    EXPECT 62, .Llabel
    movzx eax, word ptr [r13+56]
    EXPECT 3, .Llabel
    movzx eax, word ptr [r13+60]
    EXPECT 7, .Llabel
    mov eax, [r13+68]
    EXPECT 5, .Llabel
    mov rax, [r13+96]
    mov rdi, rax
    mov rsi, r14
    lea rdx, [rip+.Llabel]
    call test_equal
    mov eax, [r13+124]
    EXPECT 4, .Llabel
    mov eax, [r13+180]
    EXPECT 6, .Llabel
    mov rbx, [r13+40]
    lea rbx, [r13+rbx+4*64]
    mov eax, [rbx+4]
    EXPECT 1, .Llabel
    mov rax, [rbx+8]
    EXPECT 6, .Llabel
    mov rax, [rbx+32]
    mov rdi, rax
    mov rsi, r12
    lea rdx, [rip+.Llabel]
    call test_equal
    mov rax, [rbx+24]
    lea rsi, [r13+rax]
    lea rdi, [rip+.Lbuffer]
    mov rcx, r12
    repe cmpsb
    jne .Lbad
    movzx eax, byte ptr [rdi]
    EXPECT 0xa5, .Llabel
    lea rax, [rip+.Lz]
    mov [rip+.Lzp], rax
    lea rdi, [rip+.Lmodel]
    lea rsi, [rip+.Lpath]
    call cpu_open
    ZERO .Llabel
    lea rdi, [rip+.Largs]
    mov esi, QK_ADD
    lea rdx, [rip+.Lmodel]
    call qword ptr [rdx+QM_KERNELS+8]
    ZERO .Llabel
    lea rdi, [rip+.Lz]
    lea rsi, [rip+.Lwant]
    mov ecx, 12
    repe cmpsb
    jne .Lbad
    lea rax, [rip+.Lscores]
    mov [rip+.Lscorep], rax
    lea rdi, [rip+.Lscore_args]
    mov esi, QK_SCORES
    lea rdx, [rip+.Lmodel]
    call qword ptr [rdx+QM_KERNELS+8]
    ZERO .Llabel
    lea rdi, [rip+.Lscores]
    lea rsi, [rip+.Lscore_want]
    mov ecx, 8
    repe cmpsb
    jne .Lbad
    mov rdi, [rip+.Lmodel+QM_KERNELS]
    call dlclose
    ZERO .Llabel
    mov rdi, r13
    call free
    lea rdi, [rip+.Lsuccess]
    call puts
    xor eax, eax
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.Lbad:
    mov rdi, rax
    xor esi, esi
    lea rdx, [rip+.Llabel]
    call test_fail
.section .note.GNU-stack,"",@progbits
