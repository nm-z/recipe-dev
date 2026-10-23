.include "tests/test.inc"
.include "src/qwen_layout.inc"
.section .rodata
.Lmap: .quad 0, 16, 0
.Lpath: .asciz "offline-entry-fixture"
.Lmodule: .asciz "offline-emitted-module"
.Llabel: .asciz "Qwen constructor entry isolation"
.Lreport: .asciz "Qwen entries: CUDA(-1) preserves invalid-device path, poisoned extra registers ignored, CPU module path explicit, failures clean up; cases=3"
.bss
.Lmodel: .skip 8
.Lcuda_calls: .skip 8
.Lcpu_calls: .skip 8
.Ldevice: .skip 8
.text
.globl file_map
file_map:
    lea rax, [rip+.Lmap]
    mov edx, 24
    ret
.globl file_unmap
file_unmap:
    xor eax, eax
    ret
.globl qwen_config
qwen_config:
    mov dword ptr [rdx], 1
    mov dword ptr [rdx+4], 32
    mov dword ptr [rdx+20], 16
    xor eax, eax
    ret
.globl gguf_tensor_lookup
gguf_tensor_lookup:
    xor eax, eax
    ret
.globl cuda_open
cuda_open:
    inc qword ptr [rip+.Lcuda_calls]
    movsxd rax, esi
    mov [rip+.Ldevice], rax
    cmp dword ptr [rdi+QM_BACKEND-QM_CUDA], 0
    jne .Lbad
    mov eax, -22
    ret
.globl cpu_open
cpu_open:
    inc qword ptr [rip+.Lcpu_calls]
    lea rax, [rip+.Lmodule]
    cmp rsi, rax
    jne .Lbad
    cmp dword ptr [rdi+QM_BACKEND], 1
    jne .Lbad
    mov eax, -80
    ret
# Constructor errors must return before emission, tensor binding, or allocation.
.globl cuda_compile, cuda_alloc, cuda_free, cuda_unload, cuda_close
.globl ptx_emit_matvec_f32, ptx_emit_matvec_q8_0, ptx_emit_matvec_q4_k, ptx_emit_matvec_q6_k
.globl ptx_emit_matvec_q6_k_parallel
.globl ptx_emit_elementwise, ptx_emit_transformer, ptx_emit_attention
.globl ptx_put, ptx_put_u32, qwen_bind_tensor
cuda_compile:
cuda_alloc:
cuda_free:
cuda_unload:
cuda_close:
ptx_emit_matvec_f32:
ptx_emit_matvec_q8_0:
ptx_emit_matvec_q4_k:
ptx_emit_matvec_q6_k:
ptx_emit_matvec_q6_k_parallel:
ptx_emit_elementwise:
ptx_emit_transformer:
ptx_emit_attention:
ptx_put:
ptx_put_u32:
qwen_bind_tensor:
    jmp .Lbad
.globl qwen_release_tensor
qwen_release_tensor:
    cmp qword ptr [rdi+QT_GPU], 0
    jne .Lbad
    xor eax, eax
    ret
.globl main
main:
    sub rsp, 8
    lea rdi, [rip+.Lpath]
    mov esi, -1
    mov edx, 8
    lea rcx, [rip+.Lmodel]
    movabs r8, 0xdeadbeefdeadbeef
    mov r9d, 1
    call qwen_open
    EXPECT -22, .Llabel
    mov rax, [rip+.Lcuda_calls]
    EXPECT 1, .Llabel
    mov rax, [rip+.Lcpu_calls]
    ZERO .Llabel
    mov rax, [rip+.Ldevice]
    EXPECT -1, .Llabel
    mov rax, [rip+.Lmodel]
    ZERO .Llabel
    lea rdi, [rip+.Lpath]
    mov esi, 3
    mov edx, 8
    lea rcx, [rip+.Lmodel]
    movabs r8, 0xdeadbeefdeadbeef
    mov r9d, 1
    call qwen_open
    EXPECT -22, .Llabel
    mov rax, [rip+.Lcuda_calls]
    EXPECT 2, .Llabel
    mov rax, [rip+.Ldevice]
    EXPECT 3, .Llabel
    mov rax, [rip+.Lcpu_calls]
    ZERO .Llabel
    lea rdi, [rip+.Lpath]
    mov esi, 8
    lea rdx, [rip+.Lmodule]
    lea rcx, [rip+.Lmodel]
    call qwen_open_cpu
    EXPECT -80, .Llabel
    mov rax, [rip+.Lcuda_calls]
    EXPECT 2, .Llabel
    mov rax, [rip+.Lcpu_calls]
    EXPECT 1, .Llabel
    mov rax, [rip+.Lmodel]
    ZERO .Llabel
    mov rax, [rip+heap_live]
    ZERO .Llabel
    mov rax, [rip+heap_bytes]
    ZERO .Llabel
    lea rdi, [rip+.Lreport]
    call puts
    xor eax, eax
    add rsp, 8
    ret
.Lbad:
    mov edi, 1
    xor esi, esi
    lea rdx, [rip+.Llabel]
    call test_fail
.section .note.GNU-stack,"",@progbits
