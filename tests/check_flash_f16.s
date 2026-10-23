.include "tests/test.inc"
.include "src/flash_layout.inc"
.include "src/flash_cuda_api.inc"
.section .rodata
socket: .asciz "/home/nate/work/recipe-asm/build/flashnext.sock"
label: .asciz "Frozen engine synthetic F16 row/matvec"
sizes: .quad 1,31,32,33,63,64,65,255,256,257,511
specials: .word 0,0x8000,1,0x8001,0x03ff,0x83ff,0x0400,0x8400,0x3c01,0xbc01,0x7bff,0xfbff
inv8: .float 0.125
one: .double 1
tolerance: .double 0.000002
report: .asciz "PASS frozen_flash_f16 shapes=11 rows=99 guards=0 bit_mismatches=0 matvec_abs_sum_gate=2e-6 max_device_fixture_bytes=9198\n"
.bss
model: .skip FM_SIZE
device: .skip FD_SIZE
tensor: .skip FT_SIZE
slice: .skip FS_SIZE
source_model: .skip 8
engine: .skip 8
weights: .skip 9198
input: .skip 2044
output: .skip 100
row_output: .skip 2108
reference: .skip 2044
.text
.globl main
main:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    lea rdi, [rip + socket]
    call flash_model_open
    test rax, rax
    jz .Lfail
    mov [rip + source_model], rax
    mov rsi, [rax + FM_DEVICES]
    add rsi, 4*FD_SIZE
    lea rdi, [rip + device]
    mov edx, FD_SIZE
    call memcpy
    mov rdi, [rip + device + FD_CONTEXT]
    call [rip + cu + F_CU_CTX_SET]
    movsxd rax, eax
    ZERO label
    lea rdi, [rip + device + FD_POINTER]
    mov esi, 9198
    call [rip + cu + F_CU_ALLOC]
    movsxd rax, eax
    ZERO label
    mov qword ptr [rip + model + FM_RANKS], 1
    lea rax, [rip + device]
    mov [rip + model + FM_DEVICES], rax
    mov qword ptr [rip + model + FM_NTENSORS], 1
    lea rax, [rip + tensor]
    mov [rip + model + FM_TENSORS], rax
    mov dword ptr [rip + tensor + FT_TYPE], 1
    mov dword ptr [rip + tensor + FT_NDIM], 2
    mov qword ptr [rip + tensor + FT_DIMS], 511
    mov qword ptr [rip + tensor + FT_DIMS + 8], 9
    mov qword ptr [rip + tensor + FT_ROWS], 9
    mov qword ptr [rip + tensor + FT_ROW_BYTES], 1022
    mov qword ptr [rip + tensor + FT_OUTER], 1
    lea rax, [rip + slice]
    mov [rip + tensor + FT_SLICES], rax
    mov qword ptr [rip + slice + FS_ROWS], 9
    lea rdi, [rip + model]
    call flash_engine_open
    test rax, rax
    jz .Lfail
    mov [rip + engine], rax
    xor r12d, r12d
.Lshape:
    lea rax, [rip + sizes]
    mov r13, [rax + r12 * 8]
    mov [rip + tensor + FT_DIMS], r13
    lea rax, [r13 + r13]
    mov [rip + tensor + FT_ROW_BYTES], rax
    imul r14, r13, 9
    xor ebx, ebx
.Lweights:
    imul eax, ebx, 29
    and eax, 0x7bff
    test ebx, 1
    jz .Lweight_sign
    or eax, 0x8000
.Lweight_sign:
    cmp ebx, 12
    jae .Lweight_store
    lea rdx, [rip + specials]
    movzx eax, word ptr [rdx + rbx * 2]
.Lweight_store:
    lea rdx, [rip + weights]
    mov [rdx + rbx * 2], ax
    inc rbx
    cmp rbx, r14
    jb .Lweights
    xor ebx, ebx
.Linput:
    imul eax, ebx, 5
    xor edx, edx
    mov ecx, 9
    div ecx
    sub edx, 4
    cvtsi2ss xmm0, edx
    mulss xmm0, [rip + inv8]
    lea rax, [rip + input]
    movss [rax + rbx * 4], xmm0
    inc rbx
    cmp rbx, r13
    jb .Linput
    mov rdi, [rip + device + FD_POINTER]
    lea rsi, [rip + weights]
    lea rdx, [r14 + r14]
    call [rip + cu + F_CU_HTOD]
    movsxd rax, eax
    ZERO label
    lea rdi, [rip + output]
    mov ecx, 25
    mov eax, 0x7fc12345
    rep stosd
    mov rdi, [rip + engine]
    lea rsi, [rip + tensor]
    xor edx, edx
    lea rcx, [rip + input]
    lea r8, [rip + output]
    call flash_mv
    movsxd rax, eax
    ZERO label
    mov ebx, 9
.Lmv_guards:
    lea rax, [rip + output]
    mov eax, [rax + rbx * 4]
    EXPECT 0x7fc12345, label
    inc rbx
    cmp rbx, 25
    jb .Lmv_guards
    xor r15d, r15d
.Lrow:
    lea rdi, [rip + row_output]
    lea rcx, [r13 + 16]
    mov eax, 0x7fc12345
    rep stosd
    mov rdi, [rip + engine]
    lea rsi, [rip + tensor]
    xor edx, edx
    mov rcx, r15
    lea r8, [rip + row_output]
    call flash_row
    movsxd rax, eax
    ZERO label
    mov rsi, r15
    imul rsi, r13
    lea rax, [rip + weights]
    lea rsi, [rax + rsi * 2]
    mov edi, 1
    mov rdx, r13
    lea rcx, [rip + reference]
    call oracle_row
    xor ebx, ebx
    pxor xmm0, xmm0
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm0
.Lvalue:
    lea rax, [rip + row_output]
    mov eax, [rax + rbx * 4]
    lea rdx, [rip + reference]
    mov rdi, rax
    mov esi, [rdx + rbx * 4]
    lea rdx, [rip + label]
    call test_equal
    lea rax, [rip + reference]
    cvtss2sd xmm0, [rax + rbx * 4]
    lea rax, [rip + input]
    cvtss2sd xmm1, [rax + rbx * 4]
    mulsd xmm0, xmm1
    movsd xmm2, [rsp]
    addsd xmm2, xmm0
    movsd [rsp], xmm2
    movq rax, xmm0
    btr rax, 63
    movq xmm0, rax
    addsd xmm0, [rsp + 8]
    movsd [rsp + 8], xmm0
    inc rbx
    cmp rbx, r13
    jb .Lvalue
    mov rbp, r13
.Lrow_guard:
    lea rax, [rip + row_output]
    mov eax, [rax + rbp * 4]
    EXPECT 0x7fc12345, label
    inc rbp
    lea rax, [r13 + 16]
    cmp rbp, rax
    jb .Lrow_guard
    lea rax, [rip + output]
    cvtss2sd xmm0, [rax + r15 * 4]
    subsd xmm0, [rsp]
    movq rax, xmm0
    btr rax, 63
    movq xmm0, rax
    movsd xmm1, [rsp + 8]
    maxsd xmm1, [rip + one]
    mulsd xmm1, [rip + tolerance]
    ucomisd xmm0, xmm1
    ja .Lfail
    jp .Lfail
    inc r15
    cmp r15, 9
    jb .Lrow
    inc r12
    cmp r12, 11
    jb .Lshape
    mov rdi, [rip + engine]
    call flash_engine_close
    movsxd rax, eax
    ZERO label
    mov rdi, [rip + device + FD_CONTEXT]
    call [rip + cu + F_CU_CTX_SET]
    mov rdi, [rip + device + FD_POINTER]
    call [rip + cu + F_CU_FREE]
    movsxd rax, eax
    ZERO label
    mov rdi, [rip + source_model]
    call flash_model_close
    movsxd rax, eax
    ZERO label
    lea rdi, [rip + report]
    xor eax, eax
    call printf
    xor eax, eax
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Lfail:
    mov edi, 1
    xor esi, esi
    lea rdx, [rip + label]
    call test_fail
.section .note.GNU-stack,"",@progbits
