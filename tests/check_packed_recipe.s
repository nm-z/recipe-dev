.include "tests/test.inc"
.section .rodata
usage: .asciz "usage: check-packed-recipe [--FORMAT] FIXTURE [--old-reduction|--negative]; FORMAT=q6,q6-parallel,iq2,q3,q5,bf16,iq1,iq4,q4,q8,f32"
old_option: .asciz "--old-reduction"
negative_option: .asciz "--negative"
iq2_option: .asciz "--iq2"
q3_option: .asciz "--q3"
q5_option: .asciz "--q5"
bf16_option: .asciz "--bf16"
q6_option: .asciz "--q6"
q6_parallel_option: .asciz "--q6-parallel"
q6_parallel_format: .asciz "format=q6_k schedule=ordered-blocks"
iq1_option: .asciz "--iq1"
iq4_option: .asciz "--iq4"
q4_option: .asciz "--q4"
q8_option: .asciz "--q8"
f32_option: .asciz "--f32"
iq2_format: .asciz "format=iq2_xxs"
q6_format: .asciz "format=q6_k"
q3_format: .asciz "format=q3_k"
q5_format: .asciz "format=q5_k"
bf16_format: .asciz "format=bf16"
iq1_format: .asciz "format=iq1_s"
iq4_format: .asciz "format=iq4_nl"
q4_format: .asciz "format=q4_k"
q8_format: .asciz "format=q8_0"
f32_format: .asciz "format=f32 criterion=bitwise_F32"
q3_from: .asciz "sub.u32 %r19, 1, %r18;"
q3_to: .asciz "sub.u32 %r19, 0, %r18;"
q5_from: .asciz "shl.b32 %r21, %r21, 4;"
q5_to: .asciz "shl.b32 %r21, %r21, 0;"
bf16_from: .asciz "mul.rn.f32 %f4,%f2,%f3;\nadd.rn.f32 %f1,%f1,%f4;"
bf16_to: .asciz "fma.rn.f32 %f1,%f2,%f3,%f1;"
sum_from: .asciz "mov.f32 %f1, 0f00000000;"
sum_to: .asciz "mov.f32 %f1, 0f3f800000;"
.balign 8
# Option, GGUF type, block elements, block bytes, emitter, label,
# negative instruction pair, and preserved old emitter.
q6_record: .quad q6_option,14,256,210,ptx_emit_matvec_q6_k,q6_format,0,0,ptx_emit_matvec_q6_k_original
q6_parallel_record: .quad q6_parallel_option,14,256,210,ptx_emit_matvec_q6_k_parallel,q6_parallel_format,0,0,ptx_emit_matvec_q6_k_original
iq2_record: .quad iq2_option,16,256,66,ptx_emit_matvec_iq2_xxs,iq2_format,0,0,ptx_emit_matvec_iq2_xxs_original
q3_record: .quad q3_option,11,256,110,ptx_emit_matvec_q3_k,q3_format,q3_from,q3_to,0
q5_record: .quad q5_option,13,256,176,ptx_emit_matvec_q5_k,q5_format,q5_from,q5_to,0
bf16_record: .quad bf16_option,30,1,2,ptx_emit_matvec_bf16,bf16_format,bf16_from,bf16_to,0
iq1_record: .quad iq1_option,19,256,50,ptx_emit_matvec_iq1_s,iq1_format,sum_from,sum_to,0
iq4_record: .quad iq4_option,20,32,18,ptx_emit_matvec_iq4_nl,iq4_format,sum_from,sum_to,0
q4_record: .quad q4_option,12,256,144,ptx_emit_matvec_q4_k,q4_format,sum_from,sum_to,0
q8_record: .quad q8_option,8,32,34,ptx_emit_matvec_q8_0,q8_format,sum_from,sum_to,0
f32_record: .quad f32_option,0,1,4,ptx_emit_matvec_f32,f32_format,sum_from,sum_to,0
formats: .quad q6_record,iq2_record,q3_record,q5_record,bf16_record,iq1_record,iq4_record,q4_record,q8_record,f32_record,q6_parallel_record
path_format: .asciz "%s/%s"
shape_name: .asciz "shape.txt"
shape_format: .asciz "%u %u"
weights_name: .asciz "weights.bin"
input_name: .asciz "input.bin"
reference_name: .asciz "recipe-output.bin"
kernel_name: .asciz "packed_recipe"
label: .asciz "Packed actual Recipe fixture"
report: .asciz "rows=%u cols=%u mismatches=%lu bit_mismatches=%lu guard_mismatches=%lu upload_mismatches=%lu max_relative_error=%.12e\n"
cuda_failure: .asciz "FAIL CUDA status=%d\n"
limit: .double 0.000001
.balign 16
abs_mask: .quad 0x7fffffffffffffff,0x7fffffffffffffff
.section .data
kind: .long 14
.balign 8
format: .quad q6_record
.section .bss
.balign 16
root: .zero 8
old: .zero 8
negative: .zero 8
path: .zero 4096
rows: .zero 4
cols: .zero 4
weights: .zero 8
weight_bytes: .zero 8
inputs: .zero 8
references: .zero 8
outputs: .zero 8
output_bytes: .zero 8
readback: .zero 8
context: .zero 16
module: .zero 16
devices: .zero 24
output_pointer: .zero 8
params: .zero 40
ptx: .zero 65536
bad: .zero 8
bits: .zero 8
guards: .zero 8
uploads: .zero 8
max_relative: .zero 8
.text
.macro CUDA_CHECK
    test eax,eax
    jnz .Lcuda_fail
.endm
.macro LOAD name
    lea rdi,[rip+\name]
    call .Lload
.endm
.Lload:
    sub rsp,8
    mov r8,rdi
    lea rdi,[rip+path]
    mov esi,4096
    lea rdx,[rip+path_format]
    mov rcx,[rip+root]
    xor eax,eax
    call snprintf
    cmp eax,4096
    jae .Lfixture_fail
    lea rdi,[rip+path]
    call test_load
    add rsp,8
    ret
.globl main
main:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp,8
    mov ebx,1
    cmp edi,2
    jb .Lusage
    mov r12d,edi
    mov rbp,rsi
    xor r13d,r13d
.Lformat_argument:
    mov rdi,[rbp+8]
    lea rax,[rip+formats]
    mov r14,[rax+r13*8]
    mov rsi,[r14]
    call strcmp
    test eax,eax
    jz .Lformat_found
    inc r13d
    cmp r13d,11
    jb .Lformat_argument
    jmp .Larguments
.Lformat_found:
    mov [rip+format],r14
    mov eax,[r14+8]
    mov DWORD PTR [rip+kind],eax
    add rbp,8
    dec r12d
.Larguments:
    cmp r12d,2
    jb .Lusage
    cmp r12d,3
    ja .Lusage
    mov rax,[rbp+8]
    mov [rip+root],rax
    cmp r12d,3
    jne .Lfiles
    mov rdi,[rbp+16]
    lea rsi,[rip+old_option]
    call strcmp
    test eax,eax
    jnz .Lnegative_argument
    mov QWORD PTR [rip+old],1
    jmp .Lfiles
.Lnegative_argument:
    mov rdi,[rbp+16]
    lea rsi,[rip+negative_option]
    call strcmp
    test eax,eax
    jnz .Lusage
    mov QWORD PTR [rip+negative],1
.Lfiles:
    LOAD shape_name
    mov rbp,rax
    mov rdi,rax
    lea rsi,[rip+shape_format]
    lea rdx,[rip+rows]
    lea rcx,[rip+cols]
    xor eax,eax
    call sscanf
    cmp eax,2
    jne .Lfixture_fail
    mov rdi,rbp
    call free
    mov eax,[rip+rows]
    test eax,eax
    jz .Lfixture_fail
    cmp eax,1048576
    ja .Lfixture_fail
    mov eax,[rip+cols]
    test eax,eax
    jz .Lfixture_fail
    cmp eax,1048576
    ja .Lfixture_fail
    LOAD weights_name
    mov [rip+weights],rax
    mov [rip+weight_bytes],rdx
    mov eax,[rip+cols]
    mov rsi,[rip+format]
    mov rcx,[rsi+16]
    lea rax,[rax+rcx-1]
    xor edx,edx
    div rcx
    imul rax,[rsi+24]
    mov ecx,[rip+rows]
    imul rax,rcx
    cmp rax,[rip+weight_bytes]
    jne .Lfixture_fail
    LOAD input_name
    mov [rip+inputs],rax
    mov eax,[rip+cols]
    shl rax,2
    cmp rax,rdx
    jne .Lfixture_fail
    LOAD reference_name
    mov [rip+references],rax
    mov eax,[rip+rows]
    shl rax,2
    cmp rax,rdx
    jne .Lfixture_fail
    add rax,64
    mov [rip+output_bytes],rax
    mov rdi,rax
    call malloc
    test rax,rax
    jz .Lfixture_fail
    mov [rip+outputs],rax
    mov rdi,rax
    mov rcx,[rip+output_bytes]
    shr rcx,2
    mov eax,0xcafebabe
    rep stosd
    mov rdi,[rip+weight_bytes]
    mov eax,[rip+cols]
    shl rax,2
    cmp rdi,rax
    cmovb rdi,rax
    call malloc
    test rax,rax
    jz .Lfixture_fail
    mov [rip+readback],rax
    lea rdi,[rip+context]
    xor esi,esi
    call cuda_open
    CUDA_CHECK
    call cuda_identity_report
    mov rax,[rip+format]
    mov rdi,[rax+40]
    call puts
    lea rdi,[rip+ptx]
    mov esi,[rip+context+12]
    lea rdx,[rip+kernel_name]
    mov rax,[rip+format]
    mov r12,[rax+32]
    cmp QWORD PTR [rip+old],0
    je 1f
    mov r12,[rax+64]
1:  test r12,r12
    jz .Lfixture_fail
    call r12
    test rax,rax
    jz .Lfixture_fail
    cmp rax,65536
    jae .Lfixture_fail
.Lcompile:
    cmp QWORD PTR [rip+negative],0
    je .Lload_module
    mov rax,[rip+format]
    mov r12,[rax+48]
    mov r13,[rax+56]
    test r12,r12
    jz .Lfixture_fail
    test r13,r13
    jz .Lfixture_fail
.Lmutate:
    lea rdi,[rip+ptx]
    mov rsi,r12
    call strstr
    test rax,rax
    jz .Lfixture_fail
    mov rbp,rax
    mov rdi,r12
    call strlen
    mov r14,rax
    mov rdi,r13
    call strlen
    mov r15,rax
    lea rdi,[rbp+r14]
    call strlen
    lea rdx,[rax+1]
    lea rdi,[rbp+r15]
    lea rsi,[rbp+r14]
    call memmove
    mov rdi,rbp
    mov rsi,r13
    mov rdx,r15
    call memcpy
.Lload_module:
    lea rdi,[rip+module]
    lea rsi,[rip+ptx]
    lea rdx,[rip+kernel_name]
    call cuda_compile
    CUDA_CHECK
    lea rdi,[rip+devices]
    mov rsi,[rip+weight_bytes]
    call cuda_alloc
    CUDA_CHECK
    lea rdi,[rip+devices+8]
    mov esi,[rip+cols]
    shl rsi,2
    call cuda_alloc
    CUDA_CHECK
    lea rdi,[rip+devices+16]
    mov rsi,[rip+output_bytes]
    call cuda_alloc
    CUDA_CHECK
    mov rdi,[rip+devices]
    mov rsi,[rip+weights]
    mov rdx,[rip+weight_bytes]
    call cuda_upload
    CUDA_CHECK
    mov rdi,[rip+readback]
    mov rsi,[rip+devices]
    mov rdx,[rip+weight_bytes]
    call cuda_download
    CUDA_CHECK
    mov rdi,[rip+readback]
    mov rsi,[rip+weights]
    mov rdx,[rip+weight_bytes]
    call memcmp
    test eax,eax
    jnz .Lupload_fail
    mov rdi,[rip+devices+8]
    mov rsi,[rip+inputs]
    mov edx,[rip+cols]
    shl rdx,2
    call cuda_upload
    CUDA_CHECK
    mov rdi,[rip+readback]
    mov rsi,[rip+devices+8]
    mov edx,[rip+cols]
    shl rdx,2
    call cuda_download
    CUDA_CHECK
    mov rdi,[rip+readback]
    mov rsi,[rip+inputs]
    mov edx,[rip+cols]
    shl rdx,2
    call memcmp
    test eax,eax
    jnz .Lupload_fail
    mov rdi,[rip+devices+16]
    mov rsi,[rip+outputs]
    mov rdx,[rip+output_bytes]
    call cuda_upload
    CUDA_CHECK
    mov rax,[rip+devices+16]
    add rax,32
    mov [rip+output_pointer],rax
    lea rax,[rip+devices]
    mov [rip+params],rax
    lea rax,[rip+devices+8]
    mov [rip+params+8],rax
    lea rax,[rip+output_pointer]
    mov [rip+params+16],rax
    lea rax,[rip+rows]
    mov [rip+params+24],rax
    lea rax,[rip+cols]
    mov [rip+params+32],rax
    mov rdi,[rip+module+8]
    mov esi,[rip+rows]
    lea rax,[rip+q6_parallel_record]
    cmp [rip+format],rax
    jne .Lscalar_grid
    cmp QWORD PTR [rip+old],0
    jne .Lscalar_grid
    add esi,31
    shr esi,5
    mov edx,256
    jmp .Llaunch_grid_ready
.Lscalar_grid:
    add esi,3
    shr esi,2
    mov edx,128
.Llaunch_grid_ready:
    lea rcx,[rip+params]
    call cuda_launch
    CUDA_CHECK
    call cuda_sync
    CUDA_CHECK
    mov rdi,[rip+outputs]
    mov rsi,[rip+devices+16]
    mov rdx,[rip+output_bytes]
    call cuda_download
    CUDA_CHECK
    mov r13,[rip+outputs]
    mov r14,[rip+references]
    xor r12d,r12d
.Lrow:
    mov eax,[r13+r12*4+32]
    mov edx,[r14+r12*4]
    cmp eax,edx
    je 1f
    inc QWORD PTR [rip+bits]
    cmp DWORD PTR [rip+kind],0
    je .Lbad_row
1:  mov ecx,eax
    and ecx,0x7f800000
    cmp ecx,0x7f800000
    je .Lbad_row
    mov ecx,edx
    and ecx,0x7f800000
    cmp ecx,0x7f800000
    je .Lbad_row
    movd xmm0,eax
    movd xmm1,edx
    cvtss2sd xmm0,xmm0
    cvtss2sd xmm1,xmm1
    xorpd xmm2,xmm2
    ucomisd xmm1,xmm2
    jne .Lrelative
    ucomisd xmm0,xmm2
    jne .Lbad_row
    jmp .Lnext
.Lrelative:
    subsd xmm0,xmm1
    andpd xmm0,[rip+abs_mask]
    andpd xmm1,[rip+abs_mask]
    divsd xmm0,xmm1
    movsd xmm2,[rip+max_relative]
    maxsd xmm2,xmm0
    movsd [rip+max_relative],xmm2
    ucomisd xmm0,[rip+limit]
    jbe .Lnext
.Lbad_row:
    inc QWORD PTR [rip+bad]
.Lnext:
    inc r12
    mov eax,[rip+rows]
    cmp r12,rax
    jb .Lrow
    xor ecx,ecx
.Lguard:
    cmp DWORD PTR [r13+rcx*4],0xcafebabe
    je 1f
    inc QWORD PTR [rip+guards]
1:  mov eax,[rip+rows]
    add eax,8
    add eax,ecx
    cmp DWORD PTR [r13+rax*4],0xcafebabe
    je 2f
    inc QWORD PTR [rip+guards]
2:  inc ecx
    cmp ecx,8
    jb .Lguard
    xor ebx,ebx
    mov rax,[rip+bad]
    add rax,[rip+guards]
    add rax,[rip+uploads]
    test rax,rax
    setne bl
    jmp .Lreport
.Lupload_fail:
    inc QWORD PTR [rip+uploads]
.Lreport:
    sub rsp,16
    mov rax,[rip+uploads]
    mov [rsp],rax
    lea rdi,[rip+report]
    mov esi,[rip+rows]
    mov edx,[rip+cols]
    mov rcx,[rip+bad]
    mov r8,[rip+bits]
    mov r9,[rip+guards]
    movsd xmm0,[rip+max_relative]
    mov eax,1
    call printf
    add rsp,16
    jmp .Lcleanup
.Lcuda_fail:
    mov esi,eax
    lea rdi,[rip+cuda_failure]
    xor eax,eax
    call printf
    mov ebx,1
.Lcleanup:
    xor r12d,r12d
1:  lea rax,[rip+devices]
    mov rdi,[rax+r12*8]
    test rdi,rdi
    jz 2f
    call cuda_free
    test eax,eax
    jz 2f
    mov ebx,1
2:  inc r12d
    cmp r12d,3
    jb 1b
    mov rdi,[rip+module]
    test rdi,rdi
    jz 3f
    call cuda_unload
    test eax,eax
    jz 3f
    mov ebx,1
3:  mov rdi,[rip+context]
    test rdi,rdi
    jz 4f
    call cuda_close
    test eax,eax
    jz 4f
    mov ebx,1
4:  mov rdi,[rip+weights]
    call free
    mov rdi,[rip+inputs]
    call free
    mov rdi,[rip+references]
    call free
    mov rdi,[rip+outputs]
    call free
    mov rdi,[rip+readback]
    call free
    mov eax,ebx
    add rsp,8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.Lfixture_fail:
    mov rdi,-1
    xor esi,esi
    lea rdx,[rip+label]
    call test_fail
.Lusage:
    lea rdi,[rip+usage]
    call puts
    mov eax,2
    add rsp,8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.section .note.GNU-stack,"",@progbits
