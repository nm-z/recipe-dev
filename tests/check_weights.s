.include "tests/test.inc"
.section .rodata
half_scales: .word 0x3555,0x2e66,0x3c01,0xb955,0x0001,0x03ff,0x0400,0x7bff,0x8001,0xfbff,0,0x8000
signed_scales: .byte -128,-127,-65,-33,-2,-1,0,1,2,5,17,31,63,64,126,127
block_counts: .long 1,2,5,6
q8_blocks: .long 1,2,5,48
quant_types: .long 12,14,8
supported: .long 0,1,8,12,14,30
bad_q8: .long 1,2,31,33,63,65,255,257,0xffffffff
bad_k: .long 1,31,32,128,255,257,511,513,0xffffffff
bad_types: .long 2,3,7,9,11,13,15,16,29,31,0xffffffff
bad_columns: .long 0,1,32,256
f32_special: .long 0,0x80000000,1,0x007fffff,0x00800000,0x7f7fffff,0x7f800000,0xff800000,0x7fc12345,0x7f812345
one: .double 1
half_fraction: .double 1024
label: .asciz "Weight decoding value/status/guard"
report: .asciz "f16 patterns=65536 direct=0 row=0 guards=0\nbf16 patterns=65536 mismatches=0 guards=0\nf32 values=522 mismatches=0 guards=0\nquantized cases=144 q4_K=48 q6_K=48 q8_0=48 mismatches=0 guards=0 embedding_columns=1536\ninvalid cases=71 wrong_status=0 output_writes=0 zero_length=6"
.bss
.balign 16
raw: .skip 131072
expected: .skip 262144
output: .skip 262272
mapping: .skip 8
mapping_bytes: .skip 8
payload: .skip 8
row_columns: .skip 8
row_kind: .skip 8
row_bytes: .skip 8
row_pointer: .skip 8
q_kind: .skip 8
q_seed: .skip 8
q_blocks: .skip 8
q_block: .skip 8
q_d: .skip 8
q_m: .skip 8
.text
# Independent IEEE binary16 value from its numeric sign, exponent, and fraction.
# NaNs keep their sign and payload for separate classification in check_value.
reference_half:
    push rbx
    sub rsp, 16
    mov ebx, edi
    mov eax, edi
    shr eax, 10
    and eax, 31
    mov ecx, edi
    and ecx, 1023
    cmp eax, 31
    je .Lhalf_special
    cvtsi2sd xmm0, ecx
    test eax, eax
    jz .Lhalf_subnormal
    divsd xmm0, [rip + half_fraction]
    addsd xmm0, [rip + one]
    lea edi, [rax - 15]
    jmp .Lhalf_ldexp
.Lhalf_subnormal:
    mov edi, -24
.Lhalf_ldexp:
    call ldexp
    test ebx, 0x8000
    jz .Lhalf_finite
    mov rax, 0x8000000000000000
    movq xmm1, rax
    xorpd xmm0, xmm1
.Lhalf_finite:
    cvtsd2ss xmm0, xmm0
    jmp .Lhalf_return
.Lhalf_special:
    mov eax, ebx
    and eax, 0x8000
    shl eax, 16
    shl ecx, 13
    or eax, ecx
    or eax, 0x7f800000
    movd xmm0, eax
.Lhalf_return:
    add rsp, 16
    pop rbx
    ret
# Compare normal bits exactly; NaNs must remain NaN with the original sign.
check_value:
    mov eax, edi
    and eax, 0x7fffffff
    cmp eax, 0x7f800000
    ja .Lnan_expected
    mov rdx, rdi
    mov rdi, rsi
    mov rsi, rdx
    lea rdx, [rip + label]
    jmp test_equal
.Lnan_expected:
    mov eax, esi
    and eax, 0x7fffffff
    cmp eax, 0x7f800000
    jbe .Lvalue_fail
    xor edi, esi
    test edi, 0x80000000
    jnz .Lvalue_fail
    ret
.Lvalue_fail:
    mov rdi, rsi
    xor esi, esi
    lea rdx, [rip + label]
    jmp test_fail
# Use inaccessible pages around packed input and canaries around every output.
check_row:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov rax, [rip + row_bytes]
    add rax, 4095
    and rax, -4096
    test rax, rax
    jnz .Lpayload
    mov eax, 4096
.Lpayload:
    mov [rip + payload], rax
    lea rsi, [rax + 8192]
    mov [rip + mapping_bytes], rsi
    xor edi, edi
    mov edx, 3
    mov ecx, 34
    mov r8, -1
    xor r9d, r9d
    call mmap
    cmp rax, -1
    je .Lmapping_fail
    mov [rip + mapping], rax
    mov rdi, rax
    mov esi, 4096
    xor edx, edx
    call mprotect
    ZERO label
    mov rdi, [rip + mapping]
    add rdi, [rip + payload]
    add rdi, 4096
    mov esi, 4096
    xor edx, edx
    call mprotect
    ZERO label
    mov rdi, [rip + mapping]
    add rdi, [rip + payload]
    add rdi, 4096
    sub rdi, [rip + row_bytes]
    mov [rip + row_pointer], rdi
    lea rsi, [rip + raw]
    mov rdx, [rip + row_bytes]
    call memcpy
    mov rdi, [rip + mapping]
    add rdi, 4096
    mov rsi, [rip + payload]
    mov edx, 1
    call mprotect
    ZERO label
    lea rdi, [rip + output]
    mov rcx, [rip + row_columns]
    add rcx, 32
    mov eax, 0x7fc12345
    rep stosd
    lea rdi, [rip + output + 64]
    mov rsi, [rip + row_pointer]
    mov edx, [rip + row_columns]
    mov ecx, [rip + row_kind]
    call weight_row_decode
    ZERO label
    xor ebx, ebx
    lea r12, [rip + output]
.Lprefix:
    mov eax, [r12 + rbx * 4]
    EXPECT 0x7fc12345, label
    inc rbx
    cmp rbx, 16
    jb .Lprefix
    xor ebx, ebx
    mov r13, [rip + row_columns]
    lea r14, [rip + expected]
.Lrow_value:
    cmp rbx, r13
    jae .Lsuffix_start
    mov edi, [r14 + rbx * 4]
    mov esi, [r12 + rbx * 4 + 64]
    cmp qword ptr [rip + row_kind], 0
    jne .Lclassified_value
    lea rdx, [rip + label]
    call test_equal
    jmp .Lrow_value_next
.Lclassified_value:
    call check_value
.Lrow_value_next:
    inc rbx
    jmp .Lrow_value
.Lsuffix_start:
    lea r13, [r12 + r13 * 4 + 64]
    xor ebx, ebx
.Lsuffix:
    mov eax, [r13 + rbx * 4]
    EXPECT 0x7fc12345, label
    inc rbx
    cmp rbx, 16
    jb .Lsuffix
    mov rdi, [rip + mapping]
    mov rsi, [rip + mapping_bytes]
    call munmap
    ZERO label
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.Lmapping_fail:
    mov rdi, -1
    xor esi, esi
    lea rdx, [rip + label]
    call test_fail
# Invalid requests must return before dereferencing NULL or writing output.
invalid:
    push rbx
    sub rsp, 16
    mov [rsp], rdi
    mov [rsp + 4], esi
    mov [rsp + 8], rdx
    lea rdi, [rip + output]
    mov ecx, 32
    mov eax, 0x7fc12345
    rep stosd
    lea rdi, [rip + output + 64]
    xor esi, esi
    mov edx, [rsp]
    mov ecx, [rsp + 4]
    call weight_row_decode
    mov rdi, rax
    mov rsi, [rsp + 8]
    lea rdx, [rip + label]
    call test_equal
    xor ebx, ebx
.Linvalid_guard:
    lea rax, [rip + output]
    mov eax, [rax + rbx * 4]
    EXPECT 0x7fc12345, label
    inc rbx
    cmp rbx, 32
    jb .Linvalid_guard
    add rsp, 16
    pop rbx
    ret
# q4_values(k, block, seed): independently compute quant, scale, and minimum.
q4_values:
    mov r8d, edi
    shr r8d, 5
    imul eax, edi, 11
    imul r9d, r8d, 5
    add eax, r9d
    imul r9d, esi, 3
    add eax, r9d
    imul r9d, edx, 7
    add eax, r9d
    and eax, 15
    imul ecx, r8d, 23
    imul r9d, esi, 11
    add ecx, r9d
    imul r9d, edx, 3
    lea ecx, [rcx + r9 + 9]
    and ecx, 63
    imul r8d, r8d, 13
    imul r9d, esi, 7
    add r8d, r9d
    imul edx, edx, 19
    add edx, r8d
    and edx, 63
    ret
q6_values:
    mov r8d, edi
    shr r8d, 4
    lea r8d, [r8 + rsi * 2]
    add r8d, esi
    add r8d, edx
    and r8d, 15
    lea r9, [rip + signed_scales]
    movsx ecx, byte ptr [r9 + r8]
    imul eax, edi, 13
    mov r8d, edi
    shr r8d, 4
    imul r8d, r8d, 7
    add eax, r8d
    mov r8d, edi
    shr r8d, 7
    imul r8d, r8d, 9
    add eax, r8d
    imul esi, esi, 19
    add eax, esi
    imul edx, edx, 11
    add eax, edx
    and eax, 63
    ret
# Fill packed bytes independently of the decoder; compute F64 reference values
# from the generator's scalar data, then round only the expected F32 result.
generate_quant:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov r12, [rip + q_kind]
    mov r13, [rip + q_seed]
    mov r14, [rip + q_blocks]
    mov ebp, 256
    mov ebx, 144
    cmp r12, 14
    jne .Lkind_q8
    mov ebx, 210
.Lkind_q8:
    cmp r12, 8
    jne .Lkind_set
    mov ebp, 32
    mov ebx, 34
.Lkind_set:
    mov rax, r14
    imul rax, rbx
    mov [rip + row_bytes], rax
    mov rdx, rax
    lea rdi, [rip + raw]
    xor esi, esi
    call memset
    mov rax, r14
    imul rax, rbp
    mov [rip + row_columns], rax
    mov [rip + row_kind], r12
    mov qword ptr [rip + q_block], 0
.Lquant_block:
    mov rax, [rip + q_block]
    imul rax, rbx
    lea r15, [rip + raw]
    add r15, rax
    mov rax, [rip + q_block]
    add rax, r13
    xor edx, edx
    mov ecx, 12
    div rcx
    lea rax, [rip + half_scales]
    movzx edi, word ptr [rax + rdx * 2]
    mov [rsp], edi
    call reference_half
    cvtss2sd xmm0, xmm0
    movsd [rip + q_d], xmm0
    cmp r12, 14
    jne .Lstore_d
    mov eax, [rsp]
    mov [r15 + 208], ax
    jmp .Lscales_done
.Lstore_d:
    mov eax, [rsp]
    mov [r15], ax
    cmp r12, 12
    jne .Lscales_done
    lea rax, [r13 + r13 * 2 + 1]
    add rax, [rip + q_block]
    xor edx, edx
    mov ecx, 12
    div rcx
    lea rax, [rip + half_scales]
    movzx edi, word ptr [rax + rdx * 2]
    mov [r15 + 2], di
    call reference_half
    cvtss2sd xmm0, xmm0
    movsd [rip + q_m], xmm0
    mov qword ptr [rsp + 8], 0
.Lq4_scale:
    mov rdi, [rsp + 8]
    shl rdi, 5
    mov rsi, [rip + q_block]
    mov rdx, r13
    call q4_values
    mov r8d, edx
    mov r9d, ecx
    mov rdi, [rsp + 8]
    add rdi, 4
    shl rdi, 5
    mov rsi, [rip + q_block]
    mov rdx, r13
    # Preserve the first scale/minimum across this leaf call.
    mov [rsp], r8d
    mov [rsp + 4], r9d
    call q4_values
    mov r8, [rsp + 8]
    mov eax, edx
    shr eax, 4
    shl eax, 6
    or eax, [rsp]
    mov [r15 + r8 + 4], al
    mov eax, ecx
    shr eax, 4
    shl eax, 6
    or eax, [rsp + 4]
    mov [r15 + r8 + 8], al
    and edx, 15
    and ecx, 15
    shl ecx, 4
    or edx, ecx
    mov [r15 + r8 + 12], dl
    inc qword ptr [rsp + 8]
    cmp qword ptr [rsp + 8], 4
    jb .Lq4_scale
.Lscales_done:
    mov qword ptr [rsp + 8], 0
.Lquant_column:
    mov rdi, [rsp + 8]
    mov rsi, [rip + q_block]
    mov rdx, r13
    cmp r12, 12
    je .Lq4_column
    cmp r12, 14
    je .Lq6_column
    imul eax, edi, 29
    imul esi, esi, 13
    imul edx, edx, 7
    add eax, esi
    add eax, edx
    mov [r15 + rdi + 2], al
    movsx eax, al
    cvtsi2sd xmm0, eax
    mulsd xmm0, [rip + q_d]
    jmp .Lreference_store
.Lq4_column:
    call q4_values
    mov r8, [rsp + 8]
    mov r9, r8
    shr r9, 6
    shl r9, 5
    and r8d, 31
    add r9, r8
    mov r8, [rsp + 8]
    and r8d, 32
    shr r8d, 3
    mov r10d, ecx
    mov ecx, r8d
    mov r11d, eax
    shl eax, cl
    or [r15 + r9 + 16], al
    cvtsi2sd xmm0, edx
    mulsd xmm0, [rip + q_d]
    cvtsi2sd xmm1, r11d
    mulsd xmm0, xmm1
    cvtsi2sd xmm1, r10d
    mulsd xmm1, [rip + q_m]
    subsd xmm0, xmm1
    jmp .Lreference_store
.Lq6_column:
    call q6_values
    mov r8, [rsp + 8]
    mov r9, r8
    shr r9, 7
    shl r9, 6
    mov r10, r8
    and r10d, 31
    add r9, r10
    test r8d, 32
    jz .Lq6_low_index
    add r9, 32
.Lq6_low_index:
    mov r10d, eax
    and r10d, 15
    mov r11d, ecx
    mov ecx, r8d
    and ecx, 64
    shr ecx, 4
    shl r10d, cl
    or [r15 + r9], r10b
    mov r9, r8
    shr r9, 7
    shl r9, 5
    mov r10, r8
    and r10d, 31
    add r9, r10
    mov r10d, eax
    shr r10d, 4
    mov ecx, r8d
    and ecx, 96
    shr ecx, 4
    shl r10d, cl
    or [r15 + r9 + 128], r10b
    mov r9, r8
    shr r9, 4
    mov [r15 + r9 + 192], r11b
    sub eax, 32
    cvtsi2sd xmm0, eax
    cvtsi2sd xmm1, r11d
    mulsd xmm0, xmm1
    mulsd xmm0, [rip + q_d]
.Lreference_store:
    cvtsd2ss xmm0, xmm0
    mov rax, [rip + q_block]
    imul rax, rbp
    add rax, [rsp + 8]
    lea rdx, [rip + expected]
    movss [rdx + rax * 4], xmm0
    inc qword ptr [rsp + 8]
    cmp [rsp + 8], rbp
    jb .Lquant_column
    inc qword ptr [rip + q_block]
    cmp [rip + q_block], r14
    jb .Lquant_block
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.globl main
main:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    xor ebx, ebx
    lea r12, [rip + raw]
    lea r13, [rip + expected]
.Lhalf_all:
    mov [r12 + rbx * 2], bx
    mov edi, ebx
    call reference_half
    movd ebp, xmm0
    mov [r13 + rbx * 4], ebp
    mov edi, ebx
    call weight_half
    movd esi, xmm0
    mov edi, ebp
    call check_value
    inc ebx
    cmp ebx, 65536
    jb .Lhalf_all
    mov qword ptr [rip + row_columns], 65536
    mov qword ptr [rip + row_bytes], 131072
    mov qword ptr [rip + row_kind], 1
    call check_row
    xor ebx, ebx
.Lbf_all:
    mov eax, ebx
    shl eax, 16
    mov [r13 + rbx * 4], eax
    inc ebx
    cmp ebx, 65536
    jb .Lbf_all
    mov qword ptr [rip + row_kind], 30
    call check_row
    lea rsi, [rip + f32_special]
    mov rdi, r12
    mov edx, 40
    call memcpy
    lea rsi, [rip + f32_special]
    mov rdi, r13
    mov edx, 40
    call memcpy
    mov ebp, 0x234abc01
    mov ebx, 10
.Lf32_random:
    mov eax, ebp
    shl eax, 13
    xor ebp, eax
    mov eax, ebp
    shr eax, 17
    xor ebp, eax
    mov eax, ebp
    shl eax, 5
    xor ebp, eax
    mov [r12 + rbx * 4], ebp
    mov [r13 + rbx * 4], ebp
    inc ebx
    cmp ebx, 522
    jb .Lf32_random
    mov qword ptr [rip + row_columns], 522
    mov qword ptr [rip + row_bytes], 2088
    mov qword ptr [rip + row_kind], 0
    call check_row
    xor r12d, r12d
.Lquant_kind:
    lea rax, [rip + quant_types]
    mov eax, [rax + r12 * 4]
    mov [rip + q_kind], rax
    xor r13d, r13d
.Lseed:
    mov [rip + q_seed], r13
    xor r14d, r14d
.Lblocks:
    lea rax, [rip + block_counts]
    cmp r12, 2
    jne .Lblock_array
    lea rax, [rip + q8_blocks]
.Lblock_array:
    mov eax, [rax + r14 * 4]
    mov [rip + q_blocks], rax
    call generate_quant
    call check_row
    inc r14
    cmp r14, 4
    jb .Lblocks
    inc r13
    cmp r13, 12
    jb .Lseed
    inc r12
    cmp r12, 3
    jb .Lquant_kind
    xor r12d, r12d
.Lzero:
    lea rax, [rip + supported]
    mov eax, [rax + r12 * 4]
    mov [rip + row_kind], rax
    mov qword ptr [rip + row_columns], 0
    mov qword ptr [rip + row_bytes], 0
    call check_row
    inc r12
    cmp r12, 6
    jb .Lzero
    xor r12d, r12d
.Lbad_q8:
    lea rax, [rip + bad_q8]
    mov edi, [rax + r12 * 4]
    mov esi, 8
    mov rdx, -22
    call invalid
    inc r12
    cmp r12, 9
    jb .Lbad_q8
    mov r13d, 12
.Lbad_k_kind:
    xor r12d, r12d
.Lbad_k:
    lea rax, [rip + bad_k]
    mov edi, [rax + r12 * 4]
    mov esi, r13d
    mov rdx, -22
    call invalid
    inc r12
    cmp r12, 9
    jb .Lbad_k
    add r13, 2
    cmp r13, 14
    jbe .Lbad_k_kind
    xor r12d, r12d
.Lbad_type:
    xor r13d, r13d
.Lbad_type_cols:
    lea rax, [rip + bad_columns]
    mov edi, [rax + r13 * 4]
    lea rax, [rip + bad_types]
    mov esi, [rax + r12 * 4]
    mov rdx, -95
    call invalid
    inc r13
    cmp r13, 4
    jb .Lbad_type_cols
    inc r12
    cmp r12, 11
    jb .Lbad_type
    lea rdi, [rip + report]
    call puts
    xor eax, eax
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
