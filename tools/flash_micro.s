.intel_syntax noprefix
.include "src/flash_cuda_api.inc"
.equ M_CTX,0
.equ M_MODULE,8
.equ M_FUNCTION,16
.equ M_SRC,24
.equ M_RECV,32
.equ M_FLAGS,40
.equ M_TABLE,48
.equ M_EV0,56
.equ M_EV1,64
.equ M_DEV,72
.equ M_ORD,76
.equ M_GRID,80
.equ M_SMS,84
.equ M_OCCUPANCY,88
.equ M_SIZE,96
.section .rodata
.Lgap: .asciz "launchgap"
.Lxchg: .asciz "xchg"
.Lxchgll: .asciz "xchgll"
.Lpersistent: .asciz "persistent"
.Lnop: .asciz "flash_nop"
.Lexchange: .asciz "flash_xchg"
.Lusage: .asciz "usage: flash-micro launchgap ORD | xchg|xchgll|persistent ORD,ORD... LEN ITERS\n"
.Lgrid: .asciz "PERSISTENT ordinal=%u sms=%u occupancy_blocks_per_sm=%u grid=%u block=128\n"
.Ltrace: .asciz "TRACE kernel_launches=%lu host_interdevice_syncs=0 token_completion_waits=%lu software_generations=%lu\n"
.Lerror: .asciz "FAIL micro stage=%u status=%d\n"
.Lgap_result: .asciz "NOP ordinal=%u grid=%u block=%u gpu_us_per_launch=%g host_us_per_launch=%g launches=%u\n"
.Lpeer_result: .asciz "EXCHANGE mode=%u ordinal=%u ranks=%lu length=%lu iterations=%lu gpu_us_per_exchange=%g\n"
.Lpass: .asciz "PASS EXCHANGE mode=%u ranks=%lu values=%lu mismatches=%lu\n"
.Lmillion: .double 1000.0
.Lbillion: .double 1000000000.0
.Lmicroseconds: .double 1000000.0
.section .bss
.balign 16
.Lranks: .zero M_SIZE*8
.Lptx: .zero 8
.Ltable: .zero 8*16
.Llaunch_count: .zero 8
.Lcompletion_count: .zero 8
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 344
 # locals: 0 nranks,8 len,16 iters,24 mode,32 parse end,40 major,44 minor,
 # 48 host buffer,56 receive bytes,64 stage,72 milliseconds,80 param data,
 # 176 parameter pointer array,264 grid,268 block,272 gap round.
 mov r12, rsi
 mov ebx, edi
 mov qword ptr [rsp], 0
 mov dword ptr [rsp+64], 1
 mov qword ptr [rsp+48], 0
 cmp edi, 3
 jb .Lusage_fail
 mov rdi, [rsi+8]
 lea rsi, [rip+.Lgap]
 call strcmp@PLT
 test eax, eax
 jz .Lgap_args
 mov rdi, [r12+8]
 lea rsi, [rip+.Lxchg]
 call strcmp@PLT
 mov qword ptr [rsp+24], 0
 test eax, eax
 jz .Lpeer_args
 mov rdi, [r12+8]
 lea rsi, [rip+.Lxchgll]
 call strcmp@PLT
 test eax, eax
 jnz .Lpersistent_args
 mov qword ptr [rsp+24], 1
 jmp .Lpeer_args
.Lpersistent_args:
 mov rdi,[r12+8]
 lea rsi,[rip+.Lpersistent]
 call strcmp@PLT
 test eax,eax
 jnz .Lusage_fail
 mov qword ptr [rsp+24],3
.Lpeer_args:
 cmp ebx, 5
 jne .Lusage_fail
 mov rdi, [r12+24]
 xor esi, esi
 mov edx, 10
 call strtoul@PLT
 test rax, rax
 jz .Lusage_fail
 cmp rax, 262144
 ja .Lusage_fail
 mov [rsp+8], rax
 mov rdi, [r12+32]
 xor esi, esi
 mov edx, 10
 call strtoul@PLT
 test rax, rax
 jz .Lusage_fail
 cmp rax, 1000000
 ja .Lusage_fail
 mov [rsp+16], rax
 jmp .Lparse_ranks
.Lgap_args:
 cmp ebx, 3
 jne .Lusage_fail
 mov qword ptr [rsp+24], 2
 mov qword ptr [rsp+8], 1
 mov qword ptr [rsp+16], 5000
.Lparse_ranks:
 mov r13, [r12+16]
 lea r14, [rip+.Lranks]
.Lparse_rank:
 cmp qword ptr [rsp], 8
 jae .Lusage_fail
 mov rdi, r13
 lea rsi, [rsp+32]
 mov edx, 10
 call strtoul@PLT
 cmp rax, 7
 ja .Lusage_fail
 mov rdx, [rsp+32]
 cmp rdx, r13
 je .Lusage_fail
 mov [r14+M_ORD], eax
 lea rdi, [rip+.Lranks]
 mov rcx, [rsp]
.Lduplicate:
 test rcx, rcx
 jz .Lparse_separator
 cmp eax, [rdi+M_ORD]
 je .Lusage_fail
 add rdi, M_SIZE
 dec rcx
 jmp .Lduplicate
.Lparse_separator:
 inc qword ptr [rsp]
 cmp byte ptr [rdx], 0
 je .Lparsed
 cmp byte ptr [rdx], ','
 jne .Lusage_fail
 lea r13, [rdx+1]
 add r14, M_SIZE
 jmp .Lparse_rank
.Lparsed:
 cmp qword ptr [rsp+24],3
 jne 2f
 cmp qword ptr [rsp],2
 jb .Lusage_fail
2:
 cmp qword ptr [rsp+24], 2
 jne 1f
 cmp qword ptr [rsp], 1
 jne .Lusage_fail
1:
 call cuda_load
 test eax, eax
 jnz .Lfail
 xor edi, edi
 call [rip+cu+F_CU_INIT]
 test eax, eax
 jnz .Lfail
 mov rax, [rsp]
 imul rax, [rsp+8]
 shl rax, 4
 cmp rax, 4096
 mov edx, 4096
 cmovb rax, rdx
 mov [rsp+56], rax
 mov rdi, rax
 call malloc@PLT
 test rax, rax
 jz .Lfail
 mov [rsp+48], rax
 lea r14, [rip+.Lranks]
 xor r15d, r15d
.Lprepare_rank:
 mov dword ptr [rsp+64], 2
 lea rdi, [r14+M_DEV]
 mov esi, [r14+M_ORD]
 call [rip+cu+F_CU_DEVICE]
 test eax, eax
 jnz .Lfail
 lea rdi, [r14+M_CTX]
 mov esi, 1
 mov edx, [r14+M_DEV]
 call [rip+cu+F_CU_CTX_CREATE]
 test eax, eax
 jnz .Lfail
 lea rdi, [rsp+40]
 mov esi, 75
 mov edx, [r14+M_DEV]
 call [rip+cu+F_CU_ATTRIBUTE]
 test eax, eax
 jnz .Lfail
 lea rdi, [rsp+44]
 mov esi, 76
 mov edx, [r14+M_DEV]
 call [rip+cu+F_CU_ATTRIBUTE]
 test eax, eax
 jnz .Lfail
 cmp qword ptr [rip+.Lptx],0
 jne 1f
 call flash_micro_ptx_required_bytes
 mov rdi,rax
 call malloc@PLT
 test rax,rax
 jz .Lfail
 mov [rip+.Lptx],rax
1:
 mov esi, [rsp+40]
 imul esi, 10
 add esi, [rsp+44]
 mov rdi, [rip+.Lptx]
 call flash_micro_ptx_emit
 mov dword ptr [rsp+64], 3
 lea rdi, [r14+M_MODULE]
 mov rsi, [rip+.Lptx]
 call [rip+cu+F_CU_MODULE_LOAD]
 test eax, eax
 jnz .Lfail
 lea rdi, [r14+M_FUNCTION]
 mov rsi, [r14+M_MODULE]
 lea rdx, [rip+.Lexchange]
 cmp qword ptr [rsp+24], 2
 jne 1f
 lea rdx, [rip+.Lnop]
1:
 call [rip+cu+F_CU_FUNCTION]
 test eax, eax
 jnz .Lfail
 cmp qword ptr [rsp+24],3
 jne .Loccupancy_done
 lea rdi,[r14+M_SMS]
 mov esi,16
 mov edx,[r14+M_DEV]
 call [rip+cu+F_CU_ATTRIBUTE]
 test eax,eax
 jnz .Lfail
 lea rdi,[r14+M_OCCUPANCY]
 mov rsi,[r14+M_FUNCTION]
 mov edx,128
 xor ecx,ecx
 call [rip+cu+F_CU_OCCUPANCY]
 test eax,eax
 jnz .Lfail
 mov eax,[r14+M_OCCUPANCY]
 test eax,eax
 jz .Lprotocol_fail
 cmp eax,2
 jbe 1f
 mov eax,2
1: imul eax,[r14+M_SMS]
 mov [r14+M_GRID],eax
 lea rdi,[rip+.Lgrid]
 mov esi,[r14+M_ORD]
 mov edx,[r14+M_SMS]
 mov ecx,[r14+M_OCCUPANCY]
 mov r8d,[r14+M_GRID]
 xor eax,eax
 call printf@PLT
.Loccupancy_done:
 lea rdi, [r14+M_EV0]
 xor esi, esi
 call [rip+cu+F_CU_EVENT_CREATE]
 test eax, eax
 jnz .Lfail
 lea rdi, [r14+M_EV1]
 xor esi, esi
 call [rip+cu+F_CU_EVENT_CREATE]
 test eax, eax
 jnz .Lfail
 cmp qword ptr [rsp+24], 2
 je .Lprepare_next
 mov dword ptr [rsp+64], 4
 lea rdi, [r14+M_SRC]
 mov rsi, [rsp+8]
 shl rsi, 2
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lfail
 lea rdi, [r14+M_RECV]
 mov rsi, [rsp+56]
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lfail
 mov rdi, [r14+M_RECV]
 xor esi, esi
 mov rdx, [rsp+56]
 call [rip+cu+F_CU_MEMSET]
 test eax, eax
 jnz .Lfail
 lea rdi, [r14+M_FLAGS]
 mov esi, 256
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lfail
 mov rdi, [r14+M_FLAGS]
 xor esi, esi
 mov edx, 256
 call [rip+cu+F_CU_MEMSET]
 test eax, eax
 jnz .Lfail
 lea rdi, [r14+M_TABLE]
 mov esi, 128
 call [rip+cu+F_CU_ALLOC]
 test eax, eax
 jnz .Lfail
 mov rdi, [rsp+48]
 xor ecx, ecx
.Lsource:
 imul rax, r15, 1000
 add rax, rcx
 cvtsi2ss xmm0, rax
 movss [rdi+rcx*4], xmm0
 inc rcx
 cmp rcx, [rsp+8]
 jb .Lsource
 mov rdi, [r14+M_SRC]
 mov rsi, [rsp+48]
 mov rdx, [rsp+8]
 shl rdx, 2
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lfail
 imul rax, r15, 16
 lea rdi, [rip+.Ltable]
 mov rdx, [r14+M_RECV]
 mov [rdi+rax], rdx
 mov rdx, [r14+M_FLAGS]
 mov [rdi+rax+8], rdx
.Lprepare_next:
 inc r15
 add r14, M_SIZE
 cmp r15, [rsp]
 jb .Lprepare_rank
 cmp qword ptr [rsp+24], 2
 je .Lgap_run
 # Establish peer access and upload every table before launching any kernel.
 lea r14, [rip+.Lranks]
 xor r15d, r15d
.Lpeer_rank:
 mov rdi, [r14+M_CTX]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lfail
 lea r13, [rip+.Lranks]
 xor ebp, ebp
.Lenable_peer:
 cmp rbp, r15
 je .Lenable_next
 mov rdi, [r13+M_CTX]
 xor esi, esi
 call [rip+cu+F_CU_ENABLE_PEER]
 test eax, eax
 jz .Lenable_next
 cmp eax, 704
 jne .Lfail
.Lenable_next:
 inc rbp
 add r13, M_SIZE
 cmp rbp, [rsp]
 jb .Lenable_peer
 mov rdi, [r14+M_TABLE]
 lea rsi, [rip+.Ltable]
 mov edx, 128
 call [rip+cu+F_CU_HTOD]
 test eax, eax
 jnz .Lfail
 inc r15
 add r14, M_SIZE
 cmp r15, [rsp]
 jb .Lpeer_rank
 # The host submits all ranks before waiting for completion.
 lea r14, [rip+.Lranks]
 xor r15d, r15d
.Llaunch_peer:
 mov dword ptr [rsp+64], 5
 mov rdi, [r14+M_CTX]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lfail
 mov rdi, [r14+M_EV0]
 xor esi, esi
 call [rip+cu+F_CU_EVENT_RECORD]
 test eax, eax
 jnz .Lfail
 mov rax, [r14+M_TABLE]
 mov [rsp+80], rax
 mov [rsp+88], r15d
 mov eax, [rsp]
 mov [rsp+96], eax
 mov rax, [r14+M_SRC]
 mov [rsp+104], rax
 mov eax, [rsp+8]
 mov [rsp+112], eax
 mov dword ptr [rsp+120], 1
 mov rax, [r14+M_FLAGS]
 cmp qword ptr [rsp+24], 1
 jne 1f
 mov rax, [r14+M_RECV]
1: mov [rsp+128], rax
 mov eax, [rsp+8]
 mov [rsp+136], eax
 mov eax, [rsp+16]
 mov [rsp+144], eax
 mov eax, [rsp+24]
 mov [rsp+152], eax
 lea rdi, [rsp+176]
 lea rax, [rsp+80]
 mov ecx, 10
.Lparams:
 mov [rdi], rax
 add rdi, 8
 add rax, 8
 loop .Lparams
 mov rdi, [r14+M_FUNCTION]
 mov esi, 1
 cmp qword ptr [rsp+24],3
 jne 1f
 mov esi,[r14+M_GRID]
1:
 mov edx, 128
 lea rcx, [rsp+176]
 call micro_launch
 test eax, eax
 jnz .Lfail
 mov rdi, [r14+M_EV1]
 xor esi, esi
 call [rip+cu+F_CU_EVENT_RECORD]
 test eax, eax
 jnz .Lfail
 inc r15
 add r14, M_SIZE
 cmp r15, [rsp]
 jb .Llaunch_peer
 lea r14, [rip+.Lranks]
 xor r15d, r15d
.Lwait_peer:
 mov dword ptr [rsp+64], 6
 mov rdi, [r14+M_CTX]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lfail
 mov rdi, [r14+M_EV1]
 call [rip+cu+F_CU_EVENT_SYNC]
 test eax, eax
 jnz .Lfail
 inc qword ptr [rip+.Lcompletion_count]
 cmp qword ptr [rsp+24],3
 jne .Lbarrier_checked
 lea rdi,[rsp+312]
 mov rsi,[r14+M_FLAGS]
 add rsi,64
 mov edx,12
 call [rip+cu+F_CU_DTOH]
 test eax,eax
 jnz .Lfail
 cmp dword ptr [rsp+312],0
 jne .Lprotocol_fail
 cmp dword ptr [rsp+320],0
 jne .Lprotocol_fail
 mov eax,[rsp+16]
 add eax,eax
 cmp eax,[rsp+316]
 jne .Lprotocol_fail
.Lbarrier_checked:
 lea rdi, [rsp+72]
 mov rsi, [r14+M_EV0]
 mov rdx, [r14+M_EV1]
 call [rip+cu+F_CU_EVENT_ELAPSED]
 test eax, eax
 jnz .Lfail
 movss xmm0, [rsp+72]
 cvtss2sd xmm0, xmm0
 mulsd xmm0, [rip+.Lmillion]
 cvtsi2sd xmm1, qword ptr [rsp+16]
 divsd xmm0, xmm1
 lea rdi, [rip+.Lpeer_result]
 mov esi, [rsp+24]
 mov edx, [r14+M_ORD]
 mov rcx, [rsp]
 mov r8, [rsp+8]
 mov r9, [rsp+16]
 mov eax, 1
 call printf@PLT
 inc r15
 add r14, M_SIZE
 cmp r15, [rsp]
 jb .Lwait_peer
 # Verify the final epoch and every peer value on every receiving rank.
 lea r14, [rip+.Lranks]
 xor r15d, r15d
 xor r12d, r12d
.Lverify_rank:
 mov dword ptr [rsp+64], 7
 mov rdi, [r14+M_CTX]
 call [rip+cu+F_CU_CTX_SET]
 test eax, eax
 jnz .Lfail
 mov rdi, [rsp+48]
 mov rsi, [r14+M_RECV]
 mov rdx, [rsp+56]
 call [rip+cu+F_CU_DTOH]
 test eax, eax
 jnz .Lfail
 xor ebp, ebp
.Lverify_peer:
 cmp rbp, r15
 je .Lverify_peer_next
 mov rbx, rbp
 imul rbx, [rsp+8]
 cmp qword ptr [rsp+24], 1
 jne 1f
 mov rax, [rsp+16]
 and eax, 1
 imul rax, [rsp]
 imul rax, [rsp+8]
 add rbx, rax
 shl rbx, 3
 jmp 2f
1: shl rbx, 2
2: add rbx, [rsp+48]
 xor ecx, ecx
.Lverify_value:
 imul rax, rbp, 1000
 add rax, rcx
 cvtsi2ss xmm0, rax
 movd eax, xmm0
 cmp eax, [rbx]
 jne .Lbad_value
 cmp qword ptr [rsp+24], 1
 jne .Lvalue_next
 mov eax, [rsp+16]
 cmp eax, [rbx+4]
 je .Lvalue_next
.Lbad_value:
 inc r12
.Lvalue_next:
 add rbx, 4
 cmp qword ptr [rsp+24], 1
 jne 1f
 add rbx, 4
1: inc rcx
 cmp rcx, [rsp+8]
 jb .Lverify_value
.Lverify_peer_next:
 inc rbp
 cmp rbp, [rsp]
 jb .Lverify_peer
 inc r15
 add r14, M_SIZE
 cmp r15, [rsp]
 jb .Lverify_rank
 lea rdi, [rip+.Lpass]
 mov esi, [rsp+24]
 mov rdx, [rsp]
 mov rcx, [rsp]
 dec rcx
 imul rcx, [rsp]
 imul rcx, [rsp+8]
 mov r8, r12
 xor eax, eax
 call printf@PLT
 cmp qword ptr [rsp+24],3
 jne 1f
 lea rdi,[rip+.Ltrace]
 mov rsi,[rip+.Llaunch_count]
 mov rdx,[rip+.Lcompletion_count]
 mov rcx,[rsp+16]
 add rcx,rcx
 xor eax,eax
 call printf@PLT
1:
 test r12, r12
 setne r12b
 movzx r12d, r12b
 jmp .Lcleanup

.Lgap_run:
 lea r14, [rip+.Lranks]
 mov dword ptr [rsp+264], 1
 mov dword ptr [rsp+268], 32
 mov dword ptr [rsp+272], 0
.Lgap_case:
 mov edi, 1
 lea rsi, [rsp+280]
 call clock_gettime@PLT
 test eax, eax
 jnz .Lfail
 mov rdi, [r14+M_EV0]
 xor esi, esi
 call [rip+cu+F_CU_EVENT_RECORD]
 test eax, eax
 jnz .Lfail
 mov ebp, 5000
.Lgap_launch:
 mov rdi, [r14+M_FUNCTION]
 mov esi, [rsp+264]
 mov edx, [rsp+268]
 xor ecx, ecx
 call micro_launch
 test eax, eax
 jnz .Lfail
 dec ebp
 jnz .Lgap_launch
 mov rdi, [r14+M_EV1]
 xor esi, esi
 call [rip+cu+F_CU_EVENT_RECORD]
 test eax, eax
 jnz .Lfail
 mov rdi, [r14+M_EV1]
 call [rip+cu+F_CU_EVENT_SYNC]
 test eax, eax
 jnz .Lfail
 mov edi, 1
 lea rsi, [rsp+296]
 call clock_gettime@PLT
 test eax, eax
 jnz .Lfail
 lea rdi, [rsp+72]
 mov rsi, [r14+M_EV0]
 mov rdx, [r14+M_EV1]
 call [rip+cu+F_CU_EVENT_ELAPSED]
 test eax, eax
 jnz .Lfail
 movss xmm0, [rsp+72]
 cvtss2sd xmm0, xmm0
 mulsd xmm0, [rip+.Lmillion]
 mov eax, 5000
 cvtsi2sd xmm1, eax
 divsd xmm0, xmm1
 mov rax, [rsp+296]
 sub rax, [rsp+280]
 cvtsi2sd xmm1, rax
 mov rax, [rsp+304]
 sub rax, [rsp+288]
 cvtsi2sd xmm2, rax
 divsd xmm2, [rip+.Lbillion]
 addsd xmm1, xmm2
 mulsd xmm1, [rip+.Lmicroseconds]
 mov eax, 5000
 cvtsi2sd xmm2, eax
 divsd xmm1, xmm2
 lea rdi, [rip+.Lgap_result]
 mov esi, [r14+M_ORD]
 mov edx, [rsp+264]
 mov ecx, [rsp+268]
 mov r8d, 5000
 mov eax, 2
 call printf@PLT
 inc dword ptr [rsp+272]
 mov eax, [rsp+272]
 cmp eax, 6
 jae .Lgap_done
 cmp eax, 2
 je .Lgap_sms
 cmp eax, 4
 jne .Lgap_case
 shl dword ptr [rsp+264], 1
 jmp .Lgap_case
.Lgap_sms:
 lea rdi, [rsp+264]
 mov esi, 16
 mov edx, [r14+M_DEV]
 call [rip+cu+F_CU_ATTRIBUTE]
 test eax, eax
 jnz .Lfail
 mov dword ptr [rsp+268], 512
 jmp .Lgap_case
.Lgap_done:
 xor r12d, r12d
 jmp .Lcleanup
.Lusage_fail:
 lea rdi, [rip+.Lusage]
 xor eax, eax
 call printf@PLT
 mov r12d, 1
 jmp .Lcleanup
.Lprotocol_fail:
 mov eax,-1
.Lfail:
 mov edx, eax
 mov esi, [rsp+64]
 lea rdi, [rip+.Lerror]
 xor eax, eax
 call printf@PLT
 mov r12d, 1
.Lcleanup:
 lea r14, [rip+.Lranks]
 xor r15d, r15d
.Lcleanup_rank:
 cmp r15, [rsp]
 jae .Lcleanup_host
 mov rdi, [r14+M_CTX]
 test rdi, rdi
 jz .Lcleanup_next
 # Context destruction releases its module, allocations, and events.
 call [rip+cu+F_CU_CTX_FREE]
.Lcleanup_next:
 add r14, M_SIZE
 inc r15
 jmp .Lcleanup_rank
.Lcleanup_host:
 mov rdi,[rip+.Lptx]
 call free@PLT
 mov rdi, [rsp+48]
 call free@PLT
 mov eax, r12d
 add rsp, 344
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret

# function, grid, block, parameters -> CUDA status.
micro_launch:
 sub rsp, 40
 mov qword ptr [rsp], 1
 mov qword ptr [rsp+8], 0
 mov qword ptr [rsp+16], 0
 mov [rsp+24], rcx
 mov qword ptr [rsp+32], 0
 mov r8d, edx
 mov edx, 1
 mov ecx, 1
 mov r9d, 1
 call [rip+cu+F_CU_LAUNCH]
 test eax,eax
 jnz 1f
 inc qword ptr [rip+.Llaunch_count]
1:
 add rsp, 40
 ret
.section .note.GNU-stack,"",@progbits
