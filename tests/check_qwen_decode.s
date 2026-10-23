.include "tests/test.inc"
.include "src/qwen_layout.inc"
.section .rodata
usage: .asciz "usage: check-qwen-decode MODEL PROMPT_IDS EXPECTED_IDS"
label: .asciz "Native Qwen decode fixture"
open_report: .asciz "model_open=0 load_seconds=%.6f\n"
open_failure: .asciz "FAIL model_open=%ld\n"
step_failure: .asciz "FAIL qwen_step stage=%s index=%lu status=%d\n"
prefill_stage: .asciz "prefill"
decode_stage: .asciz "decode"
ids_label: .asciz "ids=["
expected_label: .asciz "expected=["
id_first: .asciz "%u"
id_next: .asciz ", %u"
id_end: .asciz "]"
report: .asciz "prompt_tokens=%lu generated_ids=%lu decode_steps=%lu position=%u mismatches=%lu finite_logits=%lu vocabulary=%u close=%d\n"
rates: .asciz "prefill_seconds=%.6f decode_seconds=%.6f pp_tok_s=%.6f decode_steps_per_second=%.6f\n"
billion: .double 1000000000
logits_path_key: .asciz "RECIPE_QWEN_LOGITS_PATH"
logits_mode: .asciz "wb"
logits_failure: .asciz "FAIL final logits output"
.section .bss
.balign 16
prompt: .zero 8
prompt_count: .zero 8
expected: .zero 8
expected_count: .zero 8
actual: .zero 8
model: .zero 8
stage: .zero 8
load_start: .zero 8
prefill_start: .zero 8
decode_start: .zero 8
prefill_seconds: .zero 8
decode_seconds: .zero 8
position: .zero 8
vocabulary: .zero 8
finite: .zero 8
bad: .zero 8
closed: .zero 8
.text
# Read the existing bracketed, comma-separated unsigned token fixture format.
.Lids:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp,16
    call test_load
    cmp rdx,65536
    ja .Lfixture_fail
    mov rbx,rax
    mov r12,rax
    lea rdi,[rdx*4+4]
    call malloc
    test rax,rax
    jz .Lfixture_fail
    mov r13,rax
    xor r14d,r14d
.Lids_next:
    movzx eax,BYTE PTR [r12]
    test eax,eax
    jz .Lids_done
    cmp eax,32
    je .Lids_skip
    cmp eax,9
    je .Lids_skip
    cmp eax,10
    je .Lids_skip
    cmp eax,13
    je .Lids_skip
    cmp eax,44
    je .Lids_skip
    cmp eax,91
    je .Lids_skip
    cmp eax,93
    je .Lids_skip
    sub eax,48
    cmp eax,9
    ja .Lfixture_fail
    mov rdi,r12
    mov rsi,rsp
    mov edx,10
    call strtoul
    mov edx,0xffffffff
    cmp rax,rdx
    ja .Lfixture_fail
    cmp [rsp],r12
    je .Lfixture_fail
    mov [r13+r14*4],eax
    inc r14
    mov r12,[rsp]
    jmp .Lids_next
.Lids_skip:
    inc r12
    jmp .Lids_next
.Lids_done:
    test r14,r14
    jz .Lfixture_fail
    mov rdi,rbx
    call free
    mov rax,r13
    mov rdx,r14
    add rsp,16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.Lnow:
    sub rsp,24
    mov edi,1
    mov rsi,rsp
    call clock_gettime
    test eax,eax
    jnz .Lfixture_fail
    cvtsi2sd xmm0,QWORD PTR [rsp]
    cvtsi2sd xmm1,QWORD PTR [rsp+8]
    divsd xmm1,[rip+billion]
    addsd xmm0,xmm1
    add rsp,24
    ret
.Lprint_ids:
    push rbx
    push r12
    push r13
    mov rbx,rsi
    mov r12,rdx
    xor eax,eax
    call printf
    xor r13d,r13d
1:  lea rdi,[rip+id_first]
    test r13,r13
    jz 2f
    lea rdi,[rip+id_next]
2:  mov esi,[rbx+r13*4]
    xor eax,eax
    call printf
    inc r13
    cmp r13,r12
    jb 1b
    lea rdi,[rip+id_end]
    call puts
    pop r13
    pop r12
    pop rbx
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
    .ifdef CPU_BACKEND
    cmp edi,5
    .else
    cmp edi,4
    .endif
    jne .Lusage
    mov rbp,rsi
    mov rdi,[rbp+16]
    call .Lids
    mov [rip+prompt],rax
    mov [rip+prompt_count],rdx
    mov rdi,[rbp+24]
    call .Lids
    mov [rip+expected],rax
    mov [rip+expected_count],rdx
    cmp rdx,2
    jb .Lfixture_fail
    lea rdi,[rdx*4]
    call malloc
    test rax,rax
    jz .Lfixture_fail
    mov [rip+actual],rax
    .ifdef CPU_BACKEND
    mov rdi,[rbp+32]
    call elf_write_so
    test rax,rax
    js .Lopen_fail
    .endif
    call .Lnow
    movsd [rip+load_start],xmm0
    mov rdi,[rbp+8]
    xor esi,esi
    mov rdx,[rip+prompt_count]
    add rdx,[rip+expected_count]
    mov eax,0xffffffff
    cmp rdx,rax
    ja .Lfixture_fail
    lea rcx,[rip+model]
    .ifdef CPU_BACKEND
    mov esi,edx
    mov rdx,[rbp+32]
    call qwen_open_cpu
    .else
    call qwen_open
    .endif
    test rax,rax
    jnz .Lopen_fail
    .ifndef CPU_BACKEND
    call cuda_identity_report
    .endif
    call .Lnow
    subsd xmm0,[rip+load_start]
    lea rdi,[rip+open_report]
    mov eax,1
    call printf
    call .Lnow
    movsd [rip+prefill_start],xmm0
    lea rax,[rip+prefill_stage]
    mov [rip+stage],rax
    xor r12d,r12d
.Lprefill:
    mov rdi,[rip+model]
    mov rax,[rip+prompt]
    mov esi,[rax+r12*4]
    xor edx,edx
    lea rax,[r12+1]
    cmp rax,[rip+prompt_count]
    sete dl
    call qwen_step
    test eax,eax
    jnz .Lstep_fail
    inc r12
    cmp r12,[rip+prompt_count]
    jb .Lprefill
    call .Lnow
    subsd xmm0,[rip+prefill_start]
    movsd [rip+prefill_seconds],xmm0
    mov rax,[rip+model]
    mov edx,[rax+QM_NEXT_ID]
    mov rax,[rip+actual]
    mov [rax],edx
    call .Lnow
    movsd [rip+decode_start],xmm0
    lea rax,[rip+decode_stage]
    mov [rip+stage],rax
    mov r12d,1
.Ldecode:
    mov rdi,[rip+model]
    mov rax,[rip+actual]
    mov esi,[rax+r12*4-4]
    mov edx,1
    call qwen_step
    test eax,eax
    jnz .Lstep_fail
    mov rax,[rip+model]
    mov edx,[rax+QM_NEXT_ID]
    mov rax,[rip+actual]
    mov [rax+r12*4],edx
    inc r12
    cmp r12,[rip+expected_count]
    jb .Ldecode
    call .Lnow
    subsd xmm0,[rip+decode_start]
    movsd [rip+decode_seconds],xmm0
    mov rax,[rip+model]
    mov edx,[rax+QM_POSITION]
    mov [rip+position],rdx
    mov edx,[rax+QM_VOCAB]
    mov [rip+vocabulary],rdx
    mov rax,[rax+QH_LOGITS]
    xor ecx,ecx
.Lfinite:
    mov edx,[rax+rcx*4]
    and edx,0x7f800000
    cmp edx,0x7f800000
    je 1f
    inc QWORD PTR [rip+finite]
1:  inc rcx
    cmp rcx,[rip+vocabulary]
    jb .Lfinite
    call .Lsave_logits
    test eax,eax
    jnz .Llogits_fail
    mov r13,[rip+actual]
    mov r14,[rip+expected]
    xor ecx,ecx
.Lcompare:
    mov eax,[r13+rcx*4]
    cmp eax,[r14+rcx*4]
    je 1f
    inc QWORD PTR [rip+bad]
1:  inc rcx
    cmp rcx,[rip+expected_count]
    jb .Lcompare
    lea rdi,[rip+ids_label]
    mov rsi,r13
    mov rdx,[rip+expected_count]
    call .Lprint_ids
    lea rdi,[rip+expected_label]
    mov rsi,r14
    mov rdx,[rip+expected_count]
    call .Lprint_ids
    mov rdi,[rip+model]
    call qwen_close
    movsxd rax,eax
    mov [rip+closed],rax
    mov QWORD PTR [rip+model],0
    sub rsp,32
    mov rax,[rip+finite]
    mov [rsp],rax
    mov rax,[rip+vocabulary]
    mov [rsp+8],rax
    mov rax,[rip+closed]
    mov [rsp+16],rax
    lea rdi,[rip+report]
    mov rsi,[rip+prompt_count]
    mov rdx,[rip+expected_count]
    lea rcx,[rdx-1]
    mov r8,[rip+position]
    mov r9,[rip+bad]
    xor eax,eax
    call printf
    add rsp,32
    xorpd xmm4,xmm4
    movsd xmm0,[rip+prefill_seconds]
    ucomisd xmm0,xmm4
    jbe .Lcleanup
    movsd xmm1,[rip+decode_seconds]
    ucomisd xmm1,xmm4
    jbe .Lcleanup
    cvtsi2sd xmm2,QWORD PTR [rip+prompt_count]
    divsd xmm2,xmm0
    mov rax,[rip+expected_count]
    dec rax
    cvtsi2sd xmm3,rax
    divsd xmm3,xmm1
    lea rdi,[rip+rates]
    mov eax,4
    call printf
    cmp QWORD PTR [rip+closed],0
    jne .Lcleanup
    cmp QWORD PTR [rip+bad],0
    jne .Lcleanup
    mov rax,[rip+finite]
    cmp rax,[rip+vocabulary]
    jne .Lcleanup
    mov rax,[rip+prompt_count]
    add rax,[rip+expected_count]
    dec rax
    cmp rax,[rip+position]
    jne .Lcleanup
    xor ebx,ebx
    jmp .Lcleanup
.Lstep_fail:
    mov ecx,eax
    lea rdi,[rip+step_failure]
    mov rsi,[rip+stage]
    mov rdx,r12
    xor eax,eax
    call printf
    jmp .Lcleanup
.Llogits_fail:
    lea rdi,[rip+logits_failure]
    call puts
    jmp .Lcleanup
.Lopen_fail:
    mov rsi,rax
    lea rdi,[rip+open_failure]
    xor eax,eax
    call printf
.Lcleanup:
    mov rdi,[rip+model]
    test rdi,rdi
    jz 1f
    call qwen_close
1:  mov rdi,[rip+prompt]
    call free
    mov rdi,[rip+expected]
    call free
    mov rdi,[rip+actual]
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
# Optional complete F32 output for a paired model comparison, outside timing.
.Lsave_logits:
    push rbx
    push r12
    sub rsp,8
    lea rdi,[rip+logits_path_key]
    call getenv
    test rax,rax
    jz .Lsave_logits_none
    mov rdi,rax
    lea rsi,[rip+logits_mode]
    call fopen
    test rax,rax
    jz .Lsave_logits_open_fail
    mov rbx,rax
    mov r12,[rip+vocabulary]
    mov rdi,[rip+model]
    mov rdi,[rdi+QH_LOGITS]
    mov esi,4
    mov rdx,r12
    mov rcx,rbx
    call fwrite
    cmp rax,r12
    setne r12b
    movzx r12d,r12b
    mov rdi,rbx
    call fclose
    test eax,eax
    setne al
    movzx eax,al
    or eax,r12d
    jmp .Lsave_logits_return
.Lsave_logits_none:
    xor eax,eax
    jmp .Lsave_logits_return
.Lsave_logits_open_fail:
    mov eax,1
.Lsave_logits_return:
    add rsp,8
    pop r12
    pop rbx
    ret
.Lusage:
    lea rdi,[rip+usage]
    call puts
    mov ebx,2
    jmp .Lcleanup
.Lfixture_fail:
    mov edi,1
    xor esi,esi
    lea rdx,[rip+label]
    call test_fail
.section .note.GNU-stack,"",@progbits
