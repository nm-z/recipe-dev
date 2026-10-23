.include "tests/test.inc"
.include "src/flash_layout.inc"
.section .rodata
socket_default: .asciz "/home/nate/work/recipe-asm/build/flashnext.sock"
types_option: .asciz "--types"
label: .asciz "Resident packed row/matvec/source oracle"
checked: .asciz "checked %s type=%u experts=%lu sampled_rows=%lu\n"
summary: .asciz "PASS tensors=%lu sampled_rows=%lu seen_types=0x%lx max_matvec_absolute_error=%.9g\n"
row_failure: .asciz "FAIL row tensor=%s type=%u expert=%lu row=%lu column=%lu actual=%.9g expected=%.9g\n"
mv_failure: .asciz "FAIL matvec tensor=%s expert=%lu row=%lu actual=%.9g expected=%.17g absolute_sum=%.17g error=%.17g\n"
one_f: .float 1
row_tolerance: .float 0.0000001
one_d: .double 1
mv_tolerance: .double 0.000002
inv_128: .float 0.0078125
.bss
model: .skip 8
engine: .skip 8
types_only: .skip 8
seen_types: .skip 8
tensor_count: .skip 8
row_count: .skip 8
max_error: .skip 8
input: .skip 8
actual_mv: .skip 8
actual_row: .skip 8
expected_row: .skip 8
packed: .skip 8
file: .skip 8
current_tensor: .skip 8
current_expert: .skip 8
current_row: .skip 8
row_list: .skip 768
nrows: .skip 8
nexperts: .skip 8
sample_count: .skip 8
.text
allocate_tensor_buffers:
    push rbx
    mov rbx, [rip + current_tensor]
    mov rdi, [rbx + FT_DIMS]
    add rdi, 16
    shl rdi, 2
    call malloc
    mov [rip + input], rax
    mov rdi, [rbx + FT_ROWS]
    add rdi, 16
    shl rdi, 2
    call malloc
    mov [rip + actual_mv], rax
    mov rdi, [rbx + FT_DIMS]
    add rdi, 16
    shl rdi, 2
    call malloc
    mov [rip + actual_row], rax
    mov rdi, [rbx + FT_DIMS]
    shl rdi, 2
    call malloc
    mov [rip + expected_row], rax
    mov rdi, [rbx + FT_ROW_BYTES]
    call malloc
    mov [rip + packed], rax
    mov rdi, [rbx + FT_PATH]
    xor esi, esi
    xor eax, eax
    call open
    movsxd rax, eax
    test rax, rax
    js .Lresident_fail
    mov [rip + file], rax
    mov rdi, [rip + input]
    xor ecx, ecx
.Linput:
    cmp rcx, [rbx + FT_DIMS]
    jae .Linput_done
    imul eax, ecx, 37
    xor edx, edx
    mov esi, 257
    div esi
    sub edx, 128
    cvtsi2ss xmm0, edx
    mulss xmm0, [rip + inv_128]
    movss [rdi + rcx * 4], xmm0
    inc rcx
    jmp .Linput
.Linput_done:
    mov qword ptr [rip + nrows], 0
    mov rsi, [rbx + FT_SLICES]
    mov rax, [rip + model]
    mov rcx, [rax + FM_RANKS]
.Lslice:
    test rcx, rcx
    jz .Lbuffers_done
    mov rax, [rsi + FS_ROWS]
    test rax, rax
    jz .Lslice_next
    mov rdx, [rsi + FS_FIRST]
    call add_row
    mov rdx, [rsi + FS_FIRST]
    add rdx, [rsi + FS_ROWS]
    dec rdx
    call add_row
.Lslice_next:
    add rsi, FS_SIZE
    dec rcx
    jmp .Lslice
.Lbuffers_done:
    pop rbx
    ret
add_row:
    lea r8, [rip + row_list]
    mov r9, [rip + nrows]
    xor r10d, r10d
.Lduplicate:
    cmp r10, r9
    jae .Lrow_new
    cmp [r8 + r10 * 8], rdx
    je .Lrow_added
    inc r10
    jmp .Lduplicate
.Lrow_new:
    mov [r8 + r9 * 8], rdx
    inc qword ptr [rip + nrows]
.Lrow_added:
    ret
free_tensor_buffers:
    sub rsp, 8
    mov rdi, [rip + input]
    call free
    mov rdi, [rip + actual_mv]
    call free
    mov rdi, [rip + actual_row]
    call free
    mov rdi, [rip + expected_row]
    call free
    mov rdi, [rip + packed]
    call free
    mov edi, [rip + file]
    call close
    add rsp, 8
    ret
check_sample:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    mov rbx, [rip + current_tensor]
    mov r12, [rbx + FT_DIMS]
    mov rax, [rip + current_expert]
    imul rax, [rbx + FT_ROWS]
    add rax, [rip + current_row]
    mul qword ptr [rbx + FT_ROW_BYTES]
    test rdx, rdx
    jnz .Lresident_fail
    add rax, [rbx + FT_OFFSET]
    jc .Lresident_fail
    mov rcx, rax
    mov edi, [rip + file]
    mov rsi, [rip + packed]
    mov rdx, [rbx + FT_ROW_BYTES]
    call fn_pread
    ZERO label
    mov edi, [rbx + FT_TYPE]
    mov rsi, [rip + packed]
    mov rdx, r12
    mov rcx, [rip + expected_row]
    call oracle_row
    mov rdi, [rip + actual_row]
    lea rcx, [r12 + 16]
    mov eax, 0x7fc12345
    rep stosd
    mov rdi, [rip + engine]
    mov rsi, rbx
    mov rdx, [rip + current_expert]
    mov rcx, [rip + current_row]
    mov r8, [rip + actual_row]
    call flash_row
    movsxd rax, eax
    ZERO label
    xor r13d, r13d
    mov r14, [rip + actual_row]
    mov r15, [rip + expected_row]
.Lrow_compare:
    cmp r13, r12
    jae .Lrow_guards
    mov eax, [r14 + r13 * 4]
    and eax, 0x7fffffff
    cmp eax, 0x7f800000
    jae .Lrow_bad
    mov eax, [r15 + r13 * 4]
    and eax, 0x7fffffff
    cmp eax, 0x7f800000
    jae .Lrow_bad
    movss xmm0, [r14 + r13 * 4]
    subss xmm0, [r15 + r13 * 4]
    movd eax, xmm0
    and eax, 0x7fffffff
    movd xmm0, eax
    mov eax, [r15 + r13 * 4]
    and eax, 0x7fffffff
    movd xmm1, eax
    maxss xmm1, [rip + one_f]
    mulss xmm1, [rip + row_tolerance]
    ucomiss xmm0, xmm1
    ja .Lrow_bad
    inc r13
    jmp .Lrow_compare
.Lrow_guards:
    xor ebp, ebp
    lea r14, [r14 + r12 * 4]
.Lrow_guard:
    mov eax, [r14 + rbp * 4]
    EXPECT 0x7fc12345, label
    inc rbp
    cmp rbp, 16
    jb .Lrow_guard
    pxor xmm0, xmm0
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm0
    xor r13d, r13d
    mov r14, [rip + input]
.Lreference_dot:
    cmp r13, r12
    jae .Ldot_done
    cvtss2sd xmm0, [r15 + r13 * 4]
    cvtss2sd xmm1, [r14 + r13 * 4]
    mulsd xmm0, xmm1
    movsd xmm2, [rsp]
    addsd xmm2, xmm0
    movsd [rsp], xmm2
    movq rax, xmm0
    btr rax, 63
    movq xmm0, rax
    addsd xmm0, [rsp + 8]
    movsd [rsp + 8], xmm0
    inc r13
    jmp .Lreference_dot
.Ldot_done:
    mov rax, [rip + current_row]
    mov rdx, [rip + actual_mv]
    mov eax, [rdx + rax * 4]
    and eax, 0x7fffffff
    cmp eax, 0x7f800000
    jae .Lmv_bad
    mov rax, [rip + current_row]
    cvtss2sd xmm0, [rdx + rax * 4]
    subsd xmm0, [rsp]
    movq rax, xmm0
    btr rax, 63
    movq xmm0, rax
    movsd [rsp + 16], xmm0
    movsd xmm1, [rsp + 8]
    maxsd xmm1, [rip + one_d]
    mulsd xmm1, [rip + mv_tolerance]
    ucomisd xmm0, xmm1
    ja .Lmv_bad
    maxsd xmm0, [rip + max_error]
    movsd [rip + max_error], xmm0
    inc qword ptr [rip + row_count]
    inc qword ptr [rip + sample_count]
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Lrow_bad:
    lea rdi, [rip + row_failure]
    mov rsi, [rbx + FT_NAME]
    mov edx, [rbx + FT_TYPE]
    mov rcx, [rip + current_expert]
    mov r8, [rip + current_row]
    mov r9, r13
    cvtss2sd xmm0, [r14 + r13 * 4]
    cvtss2sd xmm1, [r15 + r13 * 4]
    mov eax, 2
    call printf
    mov edi, 1
    call exit
.Lmv_bad:
    lea rdi, [rip + mv_failure]
    mov rsi, [rbx + FT_NAME]
    mov rdx, [rip + current_expert]
    mov rcx, [rip + current_row]
    mov rax, [rip + actual_mv]
    cvtss2sd xmm0, [rax + rcx * 4]
    movsd xmm1, [rsp]
    movsd xmm2, [rsp + 8]
    movsd xmm3, [rsp + 16]
    mov eax, 4
    call printf
    mov edi, 1
    call exit
.Lresident_fail:
    mov edi, 1
    xor esi, esi
    lea rdx, [rip + label]
    call test_fail
.globl main
main:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov r12d, edi
    mov r13, rsi
    cmp edi, 3
    jb .Larguments
    mov rdi, [rsi + 16]
    lea rsi, [rip + types_option]
    call strcmp
    test eax, eax
    jnz .Lresident_fail
    mov qword ptr [rip + types_only], 1
.Larguments:
    lea rdi, [rip + socket_default]
    cmp r12d, 2
    jb .Lattach
    mov rdi, [r13 + 8]
.Lattach:
    call flash_model_open
    test rax, rax
    jz .Lresident_fail
    mov [rip + model], rax
    mov rdi, rax
    call flash_engine_open
    test rax, rax
    jz .Lresident_fail
    mov [rip + engine], rax
    mov rax, [rip + model]
    mov r12, [rax + FM_TENSORS]
    mov r13, [rax + FM_NTENSORS]
    xor r14d, r14d
.Ltensor:
    cmp r14, r13
    jae .Lfinish
    cmp qword ptr [r12 + FT_HOST], 0
    jne .Lnext_tensor
    mov ecx, [r12 + FT_TYPE]
    cmp ecx, 63
    ja .Lresident_fail
    mov rax, 1
    shl rax, cl
    cmp qword ptr [rip + types_only], 0
    je .Lselected
    test [rip + seen_types], rax
    jnz .Lnext_tensor
.Lselected:
    or [rip + seen_types], rax
    mov [rip + current_tensor], r12
    mov qword ptr [rip + sample_count], 0
    call allocate_tensor_buffers
    mov qword ptr [rip + current_expert], 0
    mov qword ptr [rip + nexperts], 1
    cmp qword ptr [r12 + FT_OUTER], 1
    jbe .Lexpert
    mov qword ptr [rip + nexperts], 2
.Lexpert:
    mov rdi, [rip + actual_mv]
    mov rcx, [r12 + FT_ROWS]
    add rcx, 16
    mov eax, 0x7fc12345
    rep stosd
    mov rdi, [rip + engine]
    mov rsi, r12
    mov rdx, [rip + current_expert]
    mov rcx, [rip + input]
    mov r8, [rip + actual_mv]
    call flash_mv
    movsxd rax, eax
    ZERO label
    mov rax, [r12 + FT_ROWS]
    mov rbx, [rip + actual_mv]
    lea rbx, [rbx + rax * 4]
    xor ebp, ebp
.Lmv_guard:
    mov eax, [rbx + rbp * 4]
    EXPECT 0x7fc12345, label
    inc rbp
    cmp rbp, 16
    jb .Lmv_guard
    xor r15d, r15d
.Lsamples:
    cmp r15, [rip + nrows]
    jae .Lexpert_done
    lea rax, [rip + row_list]
    mov rax, [rax + r15 * 8]
    mov [rip + current_row], rax
    call check_sample
    inc r15
    jmp .Lsamples
.Lexpert_done:
    cmp qword ptr [rip + current_expert], 0
    jne .Ltensor_done
    cmp qword ptr [rip + nexperts], 2
    jne .Ltensor_done
    mov rax, [r12 + FT_OUTER]
    dec rax
    mov [rip + current_expert], rax
    jmp .Lexpert
.Ltensor_done:
    lea rdi, [rip + checked]
    mov rsi, [r12 + FT_NAME]
    mov edx, [r12 + FT_TYPE]
    mov rcx, [rip + nexperts]
    mov r8, [rip + sample_count]
    xor eax, eax
    call printf
    call free_tensor_buffers
    inc qword ptr [rip + tensor_count]
.Lnext_tensor:
    add r12, FT_SIZE
    inc r14
    jmp .Ltensor
.Lfinish:
    mov rdi, [rip + engine]
    call flash_engine_close
    movsxd rax, eax
    ZERO label
    mov rdi, [rip + model]
    call flash_model_close
    movsxd rax, eax
    ZERO label
    cmp qword ptr [rip + tensor_count], 0
    je .Lresident_fail
    cmp qword ptr [rip + row_count], 0
    je .Lresident_fail
    lea rdi, [rip + summary]
    mov rsi, [rip + tensor_count]
    mov rdx, [rip + row_count]
    mov rcx, [rip + seen_types]
    movsd xmm0, [rip + max_error]
    mov eax, 1
    call printf
    xor eax, eax
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
