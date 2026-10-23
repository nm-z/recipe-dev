.intel_syntax noprefix
.include "src/flash_cuda_api.inc"
.equ MAX_ROWS,257
.equ MAX_COLS,1025
.equ W_BYTES,MAX_ROWS*5*210
.equ X_BYTES,MAX_COLS*4
.equ Y_BYTES,MAX_ROWS*4+64
.equ M_BYTES,64
.section .rodata
name: .asciz "q6_matvec"
expected_uuid: .byte 0x90,0x6e,0x6e,0xde,0x6c,0xde,0xd0,0xdd,0x51,0x10,0xd1,0xbb,0x8b,0xf2,0x45,0x8d
identity: .asciz "device_uuid=906e6ede6cded0dd5110d1bb8bf2458d sm=%u fixture_device_bytes=%u\n"
fail: .asciz "FAIL step=%u CUDA_or_check=%d\n"
failure_metrics: .asciz "failure_rows=%u failure_cols=%u start_ns=%lu end_ns=%lu completed_rows=%lu completed_terms=%lu\n"
report: .asciz "rows=%u cols=%u bitwise_outputs=%u output_guards=32/32 counter_guards=4/4 start_ns=%lu end_ns=%lu\n"
rate: .asciz "completed_rows=%lu completed_terms=%lu elapsed_ns=%lu terms_per_second=%.3f fma_flops_per_second=%.3f\n"
rate_unavailable: .asciz "completed_rows=%lu completed_terms=%lu elapsed_ns=0 rate_unavailable=timer_resolution\n"
pass: .asciz "PASS Q6 kernel timestamps, device reduction, completed work, bitwise outputs, guards, unchanged untimed PTX"
fixtures: .long 1,1,9,17,37,259,257,1025
billion: .double 1000000000.0
ptx_u_file: .asciz "build/matvec-timing-proof/untimed.ptx"
ptx_t_file: .asciz "build/matvec-timing-proof/timed.ptx"
file_mode: .asciz "wb"
.section .bss
.balign 16
ctx: .zero 16
modules: .zero 32
uuid: .zero 16
devices: .zero 40
params: .zero 48
p_w: .zero 8
p_x: .zero 8
p_y: .zero 8
p_metrics: .zero 8
rows: .zero 4
cols: .zero 4
w_size: .zero 4
y_size: .zero 4
ptx_u: .zero 16384
ptx_t: .zero 16384
ptx_original: .zero 16384
weights: .zero W_BYTES
inputs: .zero X_BYTES
outputs_u: .zero Y_BYTES
outputs_t: .zero Y_BYTES
metrics: .zero M_BYTES
.text
.macro CHECK
    test eax,eax
    jnz .Lfail
.endm
# Write emitted PTX for source and binary evidence. rdi=path, rsi=text.
.Lwrite:
    push rbx
    push r12
    push r13
    mov r12,rsi
    lea rsi,[rip+file_mode]
    call fopen
    test rax,rax
    jz .Lwrite_fail
    mov rbx,rax
    mov rdi,r12
    call strlen
    mov r13,rax
    mov rdi,r12
    mov esi,1
    mov rdx,rax
    mov rcx,rbx
    call fwrite
    cmp rax,r13
    jne .Lwrite_fail
    mov rdi,rbx
    call fclose
    pop r13
    pop r12
    pop rbx
    ret
.Lwrite_fail:
    mov edi,1
    call exit
.globl main
main:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp,8
    xor ebx,ebx
    mov r15d,1
    lea rdi,[rip+ctx]
    xor esi,esi
    call cuda_open
    CHECK
    mov r15d,2
    lea rdi,[rip+uuid]
    mov esi,[rip+ctx+8]
    call [rip+cu+F_CU_UUID]
    CHECK
    lea rdi,[rip+uuid]
    lea rsi,[rip+expected_uuid]
    mov edx,16
    call memcmp
    CHECK
    lea rdi,[rip+identity]
    mov esi,[rip+ctx+12]
    mov edx,W_BYTES+X_BYTES+2*Y_BYTES+M_BYTES
    xor eax,eax
    call printf
    mov r15d,3
    lea rdi,[rip+ptx_u]
    mov esi,[rip+ctx+12]
    lea rdx,[rip+name]
    call ptx_emit_matvec_q6_k
    lea rdi,[rip+ptx_original]
    mov esi,[rip+ctx+12]
    lea rdx,[rip+name]
    call ptx_emit_matvec_q6_k_original
    lea rdi,[rip+ptx_u]
    lea rsi,[rip+ptx_original]
    call strcmp
    CHECK
    lea rdi,[rip+ptx_t]
    mov esi,[rip+ctx+12]
    lea rdx,[rip+name]
    call ptx_emit_matvec_q6_k_timed
    lea rdi,[rip+ptx_u_file]
    lea rsi,[rip+ptx_u]
    call .Lwrite
    lea rdi,[rip+ptx_t_file]
    lea rsi,[rip+ptx_t]
    call .Lwrite
    mov r15d,4
    lea rdi,[rip+modules]
    lea rsi,[rip+ptx_u]
    lea rdx,[rip+name]
    call cuda_compile
    CHECK
    lea rdi,[rip+modules+16]
    lea rsi,[rip+ptx_t]
    lea rdx,[rip+name]
    call cuda_compile
    CHECK
    mov r15d,5
    lea rdi,[rip+devices]
    mov esi,W_BYTES
    call cuda_alloc
    CHECK
    lea rdi,[rip+devices+8]
    mov esi,X_BYTES
    call cuda_alloc
    CHECK
    lea rdi,[rip+devices+16]
    mov esi,Y_BYTES
    call cuda_alloc
    CHECK
    lea rdi,[rip+devices+24]
    mov esi,Y_BYTES
    call cuda_alloc
    CHECK
    lea rdi,[rip+devices+32]
    mov esi,M_BYTES
    call cuda_alloc
    CHECK
    mov rax,[rip+devices]
    mov [rip+p_w],rax
    mov rax,[rip+devices+8]
    mov [rip+p_x],rax
    mov rax,[rip+devices+32]
    add rax,16
    mov [rip+p_metrics],rax
    lea rax,[rip+p_w]
    mov [rip+params],rax
    lea rax,[rip+p_x]
    mov [rip+params+8],rax
    lea rax,[rip+p_y]
    mov [rip+params+16],rax
    lea rax,[rip+rows]
    mov [rip+params+24],rax
    lea rax,[rip+cols]
    mov [rip+params+32],rax
    lea rax,[rip+p_metrics]
    mov [rip+params+40],rax
    xor r12d,r12d
.Lfixture:
    mov r15d,6
    lea rax,[rip+fixtures]
    mov ecx,[rax+r12*8]
    mov [rip+rows],ecx
    mov edx,[rax+r12*8+4]
    mov [rip+cols],edx
    lea eax,[rdx+255]
    shr eax,8
    imul eax,eax,210
    imul eax,ecx
    mov [rip+w_size],eax
    lea eax,[rcx*4+64]
    mov [rip+y_size],eax
    lea rdi,[rip+weights]
    xor ecx,ecx
.Lweight_bytes:
    mov eax,ecx
    imul eax,eax,13
    add eax,7
    mov [rdi+rcx],al
    inc ecx
    cmp ecx,[rip+w_size]
    jb .Lweight_bytes
    xor ecx,ecx
.Lscales:
    lea rdx,[rdi+rcx+192]
    mov eax,1
.Lscale_bytes:
    mov [rdx+rax-1],al
    inc eax
    cmp eax,17
    jb .Lscale_bytes
    mov WORD PTR [rdi+rcx+208],0x3c00
    add ecx,210
    cmp ecx,[rip+w_size]
    jb .Lscales
    lea rdi,[rip+inputs]
    xor ecx,ecx
.Linput:
    mov eax,ecx
    and eax,7
    inc eax
    cvtsi2ss xmm0,eax
    movss [rdi+rcx*4],xmm0
    inc ecx
    cmp ecx,[rip+cols]
    jb .Linput
    lea rdi,[rip+outputs_u]
    mov eax,0xcafebabe
    mov ecx,Y_BYTES/4
    rep stosd
    lea rdi,[rip+outputs_t]
    mov eax,0xcafebabe
    mov ecx,Y_BYTES/4
    rep stosd
    lea rdi,[rip+metrics]
    mov rax,0xcafebabecafebabe
    mov ecx,M_BYTES/8
    rep stosq
    mov QWORD PTR [rip+metrics+16],-1
    mov QWORD PTR [rip+metrics+24],0
    mov QWORD PTR [rip+metrics+32],0
    mov QWORD PTR [rip+metrics+40],0
    mov rdi,[rip+devices]
    lea rsi,[rip+weights]
    mov edx,[rip+w_size]
    call cuda_upload
    CHECK
    mov rdi,[rip+devices+8]
    lea rsi,[rip+inputs]
    mov edx,[rip+cols]
    shl edx,2
    call cuda_upload
    CHECK
    mov rdi,[rip+devices+16]
    lea rsi,[rip+outputs_u]
    mov edx,[rip+y_size]
    call cuda_upload
    CHECK
    mov rdi,[rip+devices+24]
    lea rsi,[rip+outputs_t]
    mov edx,[rip+y_size]
    call cuda_upload
    CHECK
    mov rdi,[rip+devices+32]
    lea rsi,[rip+metrics]
    mov edx,M_BYTES
    call cuda_upload
    CHECK
    mov r15d,7
    xor r13d,r13d
.Llaunch_pair:
    lea rax,[rip+devices]
    mov rax,[rax+r13*8+16]
    add rax,32
    mov [rip+p_y],rax
    mov eax,r13d
    shl eax,4
    lea rdx,[rip+modules]
    mov rdi,[rdx+rax+8]
    mov esi,[rip+rows]
    add esi,3
    shr esi,2
    mov edx,1
    mov ecx,1
    mov r8d,128
    mov r9d,1
    # cuLaunchKernel: remaining five arguments on the stack.
    sub rsp,48
    mov QWORD PTR [rsp],1
    mov QWORD PTR [rsp+8],0
    mov QWORD PTR [rsp+16],0
    lea rax,[rip+params]
    mov [rsp+24],rax
    mov QWORD PTR [rsp+32],0
    call [rip+cu+F_CU_LAUNCH]
    add rsp,48
    CHECK
    call cuda_sync
    CHECK
    inc r13d
    cmp r13d,2
    jb .Llaunch_pair
    mov r15d,8
    lea rdi,[rip+outputs_u]
    mov rsi,[rip+devices+16]
    mov edx,[rip+y_size]
    call cuda_download
    CHECK
    lea rdi,[rip+outputs_t]
    mov rsi,[rip+devices+24]
    mov edx,[rip+y_size]
    call cuda_download
    CHECK
    lea rdi,[rip+metrics]
    mov rsi,[rip+devices+32]
    mov edx,M_BYTES
    call cuda_download
    CHECK
    mov r15d,9
    lea rdi,[rip+outputs_u+32]
    lea rsi,[rip+outputs_t+32]
    mov edx,[rip+rows]
    shl edx,2
    call memcmp
    CHECK
    lea rdi,[rip+outputs_u]
    lea rsi,[rip+outputs_t]
    xor ecx,ecx
.Loutput_guards:
    cmp DWORD PTR [rdi+rcx*4],0xcafebabe
    jne .Lcheck_fail
    cmp DWORD PTR [rsi+rcx*4],0xcafebabe
    jne .Lcheck_fail
    mov eax,[rip+rows]
    add eax,8
    add eax,ecx
    cmp DWORD PTR [rdi+rax*4],0xcafebabe
    jne .Lcheck_fail
    cmp DWORD PTR [rsi+rax*4],0xcafebabe
    jne .Lcheck_fail
    inc ecx
    cmp ecx,8
    jb .Loutput_guards
    # Reject matching unwritten output buffers, including the one-term fixture.
    cmp DWORD PTR [rip+outputs_u+32],0xcafebabe
    je .Lcheck_fail
    cmp DWORD PTR [rip+outputs_u+32],0
    je .Lcheck_fail
    mov rax,0xcafebabecafebabe
    cmp [rip+metrics],rax
    jne .Lcheck_fail
    cmp [rip+metrics+8],rax
    jne .Lcheck_fail
    cmp [rip+metrics+48],rax
    jne .Lcheck_fail
    cmp [rip+metrics+56],rax
    jne .Lcheck_fail
    mov rax,[rip+metrics+16]
    test rax,rax
    jz .Lcheck_fail
    cmp rax,-1
    je .Lcheck_fail
    mov rbx,[rip+metrics+24]
    cmp rbx,rax
    jb .Lcheck_fail
    sub rbx,rax
    # The largest fixture must establish timer progress. Smaller fixtures can
    # complete within one timer tick; a zero interval has no valid rate.
    jnz 1f
    cmp r12d,3
    je .Lcheck_fail
1:
    mov eax,[rip+rows]
    cmp [rip+metrics+32],rax
    jne .Lcheck_fail
    mov edx,[rip+cols]
    imul rax,rdx
    cmp [rip+metrics+40],rax
    jne .Lcheck_fail
    lea rdi,[rip+report]
    mov esi,[rip+rows]
    mov edx,[rip+cols]
    mov ecx,esi
    mov r8,[rip+metrics+16]
    mov r9,[rip+metrics+24]
    xor eax,eax
    call printf
    test rbx,rbx
    jz .Lrate_unavailable
    cvtsi2sd xmm0,QWORD PTR [rip+metrics+40]
    mulsd xmm0,[rip+billion]
    cvtsi2sd xmm2,rbx
    divsd xmm0,xmm2
    movapd xmm1,xmm0
    addsd xmm1,xmm1
    lea rdi,[rip+rate]
    mov rsi,[rip+metrics+32]
    mov rdx,[rip+metrics+40]
    mov rcx,rbx
    mov eax,2
    call printf
    jmp .Lnext_fixture
.Lrate_unavailable:
    lea rdi,[rip+rate_unavailable]
    mov rsi,[rip+metrics+32]
    mov rdx,[rip+metrics+40]
    xor eax,eax
    call printf
.Lnext_fixture:
    inc r12d
    cmp r12d,4
    jb .Lfixture
    lea rdi,[rip+pass]
    call puts
    xor ebx,ebx
    jmp .Lcleanup
.Lcheck_fail:
    mov eax,-1
.Lfail:
    mov ebp,eax
    sub rsp,16
    mov rax,[rip+metrics+40]
    mov [rsp],rax
    lea rdi,[rip+failure_metrics]
    mov esi,[rip+rows]
    mov edx,[rip+cols]
    mov rcx,[rip+metrics+16]
    mov r8,[rip+metrics+24]
    mov r9,[rip+metrics+32]
    xor eax,eax
    call printf
    add rsp,16
    mov eax,ebp
    mov edx,eax
    lea rdi,[rip+fail]
    mov esi,r15d
    xor eax,eax
    call printf
    mov ebx,1
.Lcleanup:
    xor r12d,r12d
.Lfree:
    lea rax,[rip+devices]
    mov rdi,[rax+r12*8]
    test rdi,rdi
    jz 1f
    call cuda_free
    test eax,eax
    jz 1f
    mov ebx,1
1:  inc r12d
    cmp r12d,5
    jb .Lfree
    xor r12d,r12d
.Lunload:
    mov eax,r12d
    shl eax,4
    lea rdx,[rip+modules]
    mov rdi,[rdx+rax]
    test rdi,rdi
    jz 1f
    call cuda_unload
    test eax,eax
    jz 1f
    mov ebx,1
1:  inc r12d
    cmp r12d,2
    jb .Lunload
    mov rdi,[rip+ctx]
    test rdi,rdi
    jz 1f
    call cuda_close
    test eax,eax
    jz 1f
    mov ebx,1
1:  mov eax,ebx
    add rsp,8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.section .note.GNU-stack,"",@progbits
