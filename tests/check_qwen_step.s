.include "tests/test.inc"
.section .rodata
arg_counts: .byte 0,5,5,5,5,4,5,4,7,7,3,8
arg_qwords: .byte 0,3,3,3,3,3,3,3,4,3,1,3
label: .asciz "Qwen step launch/order/failure"
report: .asciz "success_status=0 position=2 next_id=1 launches=42 syncs=1 cache_offsets=match attention_key_tile=2 attention_abi=v2\nprefill_status=0 position=2 next_id=99 launches=40\nlaunch_failure_status=77 position=1 next_id=99 syncs=1\ncapacity_status=-28 launches=0\ntoken_status=-22 launches=0"
logit_values: .float -1,2,2,1
dimensions: .quad 4,4
fields: .long 32,2,36,4,40,4,44,2,48,1,52,3,64,2,68,2,72,4,328,3,332,1,656,99
.bss
context: .skip 672
layers: .skip 1920
embedding: .skip 16
cosines: .skip 4
sines: .skip 4
logits: .skip 16
launches: .skip 8
fail_launch: .skip 8
syncs: .skip 8
records: .skip 6144
.text
.globl cuda_launch
cuda_launch:
    mov rax, [rip + launches]
    inc qword ptr [rip + launches]
    imul rax, 96
    lea r8, [rip + records]
    add r8, rax
    mov [r8], rdi
    mov [r8 + 8], esi
    mov [r8 + 12], edx
    lea rax, [rip + arg_counts]
    movzx r9d, byte ptr [rax + rdi]
    lea rax, [rip + arg_qwords]
    movzx r10d, byte ptr [rax + rdi]
    xor edx, edx
.Larguments:
    mov rax, [rcx + rdx * 8]
    cmp edx, r10d
    jae .Lu32
    mov rax, [rax]
    jmp .Larg_store
.Lu32:
    mov eax, [rax]
.Larg_store:
    mov [r8 + rdx * 8 + 16], rax
    inc edx
    cmp edx, r9d
    jb .Larguments
    xor eax, eax
    mov rdx, [rip + fail_launch]
    cmp rdx, [rip + launches]
    jne .Llaunch_return
    mov eax, 77
.Llaunch_return:
    ret
.globl cuda_sync
cuda_sync:
    inc qword ptr [rip + syncs]
    xor eax, eax
    ret
.globl cuda_upload, cuda_download, qwen_embedding_row, rope_table
cuda_upload:
cuda_download:
qwen_embedding_row:
rope_table:
    xor eax, eax
    ret
reset:
    mov qword ptr [rip + launches], 0
    mov qword ptr [rip + syncs], 0
    mov qword ptr [rip + fail_launch], 0
    ret
call_step:
    lea rdi, [rip + context]
    mov esi, 1
    jmp qwen_step
.globl main
main:
    push rbx
    push r12
    push r13
    lea r12, [rip + context]
    lea rdi, [rip + fields]
    mov ecx, 12
.Lfields:
    mov eax, [rdi]
    mov edx, [rdi + 4]
    mov [r12 + rax], edx
    add rdi, 8
    loop .Lfields
    mov dword ptr [r12 + 56], 0x3727c5ac
    mov dword ptr [r12 + 60], 0x461c4000
    lea rax, [rip + layers]
    mov [r12 + 320], rax
    mov rdi, rax
    xor ebx, ebx
.Llayers:
    lea rax, [rip + dimensions]
    mov [rdi + 16], rax
    mov eax, ebx
    shl eax, 8
    add eax, 0x800000
    mov [rdi + 64], rax
    add rdi, 80
    inc ebx
    cmp ebx, 24
    jb .Llayers
    lea rax, [rip + dimensions]
    mov [r12 + 256], rax
    mov qword ptr [r12 + 304], 0x900000
    mov qword ptr [r12 + 224], 0x910000
    xor ecx, ecx
.Lkernels:
    mov rax, rcx
    inc rax
    mov rdx, rcx
    shl rdx, 4
    mov [r12 + rdx + 344], rax
    inc rcx
    cmp rcx, 11
    jb .Lkernels
    xor ecx, ecx
.Lbuffers:
    mov rax, rcx
    shl rax, 12
    add rax, 0x100000
    mov [r12 + rcx * 8 + 512], rax
    inc rcx
    cmp rcx, 14
    jb .Lbuffers
    mov qword ptr [r12 + 592], 0x400000
    mov qword ptr [r12 + 600], 0x500000
    lea rax, [rip + embedding]
    mov [r12 + 624], rax
    lea rax, [rip + cosines]
    mov [r12 + 632], rax
    lea rax, [rip + sines]
    mov [r12 + 640], rax
    lea rax, [rip + logits]
    mov [r12 + 648], rax
    movdqu xmm0, [rip + logit_values]
    movdqu [rax], xmm0
    call reset
    mov edx, 1
    call call_step
    ZERO label
    mov eax, [r12 + 332]
    EXPECT 2, label
    mov eax, [r12 + 656]
    EXPECT 1, label
    mov rax, [rip + syncs]
    EXPECT 1, label
    mov rax, [rip + launches]
    EXPECT 42, label
    xor ebx, ebx
.Lcheck_layer:
    imul r13, rbx, 1920
    lea rax, [rip + records]
    add r13, rax
    lea rax, [rbx + rbx * 2]
    lea rsi, [rax * 8 + 0x500008]
    mov rdi, [r13 + 5*96 + 32]
    lea rdx, [rip + label]
    call test_equal
    lea rax, [rbx + rbx * 2]
    lea rsi, [rax * 8 + 0x400008]
    mov rdi, [r13 + 8*96 + 40]
    lea rdx, [rip + label]
    call test_equal
    lea rax, [rbx + rbx * 2]
    lea rsi, [rax * 8 + 0x400000]
    mov rdi, [r13 + 9*96 + 24]
    lea rdx, [rip + label]
    call test_equal
    mov rax, [r13 + 9*96 + 64]
    EXPECT 2, label
    mov rax, [r13 + 9*96]
    EXPECT 9, label
    mov eax, [r13 + 9*96 + 8]
    EXPECT 2, label
    mov eax, [r13 + 9*96 + 12]
    EXPECT 32, label
    mov rax, [r13 + 10*96]
    EXPECT 10, label
    mov rax, [r13 + 10*96 + 24]
    EXPECT 2, label
    mov rax, [r13 + 10*96 + 32]
    EXPECT 2, label
    mov eax, [r13 + 10*96 + 8]
    EXPECT 2, label
    mov rax, [r13 + 11*96]
    EXPECT 11, label
    mov rax, [r13 + 11*96 + 64]
    EXPECT 2, label
    mov rax, [r13 + 11*96 + 72]
    EXPECT 2, label
    lea rax, [rbx + rbx * 2]
    lea rsi, [rax * 8 + 0x500000]
    mov rdi, [r13 + 11*96 + 24]
    lea rdx, [rip + label]
    call test_equal
    inc ebx
    cmp ebx, 2
    jb .Lcheck_layer
    mov dword ptr [r12 + 332], 1
    mov dword ptr [r12 + 656], 99
    call reset
    xor edx, edx
    call call_step
    ZERO label
    mov eax, [r12 + 332]
    EXPECT 2, label
    mov eax, [r12 + 656]
    EXPECT 99, label
    mov rax, [rip + launches]
    EXPECT 40, label
    mov dword ptr [r12 + 332], 1
    mov dword ptr [r12 + 656], 99
    call reset
    mov qword ptr [rip + fail_launch], 9
    mov edx, 1
    call call_step
    movsxd rax, eax
    EXPECT 77, label
    mov eax, [r12 + 332]
    EXPECT 1, label
    mov eax, [r12 + 656]
    EXPECT 99, label
    mov rax, [rip + syncs]
    EXPECT 1, label
    mov dword ptr [r12 + 332], 3
    call reset
    mov edx, 1
    call call_step
    movsxd rax, eax
    EXPECT -28, label
    mov rax, [rip + launches]
    ZERO label
    mov dword ptr [r12 + 332], 1
    call reset
    lea rdi, [rip + context]
    mov esi, 4
    mov edx, 1
    call qwen_step
    movsxd rax, eax
    EXPECT -22, label
    mov rax, [rip + launches]
    ZERO label
    lea rdi, [rip + report]
    call puts
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.section .note.GNU-stack,"",@progbits
