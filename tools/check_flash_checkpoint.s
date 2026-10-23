.intel_syntax noprefix
.include "src/flash_layout.inc"
.include "src/flash_cuda_api.inc"
.include "src/flash_engine.inc"
.equ C_BYTES,3*3*128*4
.equ ST_BYTES,128*128*4
.section .rodata
.Lpass: .asciz "PASS engine checkpoint CPU copy callbacks records=96 restore_bytes=exact partial_keep_error=1 failed_restore_invalidated=1 new_state_freed=3 missing_bridge_retains=1 cuda=0"
.Lbad: .asciz "FAIL engine checkpoint stage=%lu\n"
.section .bss
.balign 16
.globl cu
cu: .skip F_CU_TABLE_BYTES
.Le: .skip E_SIZE
.Lr: .skip 2*R_SIZE
.Ld: .skip 2*FD_SIZE
.Lg: .skip 96*G_SIZE
.Lconv: .skip C_BYTES
.Lstate: .skip ST_BYTES
.Loriginal_conv: .skip C_BYTES
.Loriginal_state: .skip ST_BYTES
.Lcalls: .skip 8
.Lfail_at: .skip 8
.Lfreed: .skip 8
.Lstage: .skip 8
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,8
 lea rbx,[rip+.Le]
 lea rax,[rip+.Lr]
 mov [rbx+E_RANKS],rax
 lea rdx,[rip+.Ld]
 mov [rax+R_DEVICE],rdx
 add rdx,FD_SIZE
 mov [rax+R_SIZE+R_DEVICE],rdx
 mov qword ptr [rax+R_BYTES],1000
 mov qword ptr [rax+R_SIZE+R_BYTES],2000
 mov qword ptr [rbx+E_NR],2
 lea rax,[rip+.Lg]
 mov [rbx+E_GDN],rax
 mov qword ptr [rax+G_READY],1
 mov qword ptr [rax+G_HEADS],1
 lea rdx,[rip+.Lconv]
 mov [rax+G_CONV],rdx
 lea rdx,[rip+.Lstate]
 mov [rax+G_STATE],rdx
 lea rax,[rip+.Lcontext]
 mov [rip+cu+F_CU_CTX_SET],rax
 lea rax,[rip+.Lcopy]
 mov [rip+cu+F_CU_DTOH],rax
 mov [rip+cu+F_CU_HTOD],rax
 lea rax,[rip+.Lfree]
 mov [rip+cu+F_CU_FREE],rax
 lea rdi,[rip+.Lconv]
 mov esi,0x17
 mov edx,C_BYTES
 call memset@PLT
 lea rdi,[rip+.Lstate]
 mov esi,0x28
 mov edx,ST_BYTES
 call memset@PLT
 lea rdi,[rip+.Loriginal_conv]
 lea rsi,[rip+.Lconv]
 mov edx,C_BYTES
 call memcpy@PLT
 lea rdi,[rip+.Loriginal_state]
 lea rsi,[rip+.Lstate]
 mov edx,ST_BYTES
 call memcpy@PLT
 mov qword ptr [rip+.Lstage],1
 mov rdi,rbx
 call flash_engine_keep
 test rax,rax
 jz .Lfail
 mov r12,rax
 lea rdi,[rip+.Lconv]
 mov esi,0x55
 mov edx,C_BYTES
 call memset@PLT
 lea rdi,[rip+.Lstate]
 mov esi,0xaa
 mov edx,ST_BYTES
 call memset@PLT
 # A failed tentative layer publishes no readiness until its allocation ends.
 # Simulate all three newly owned buffers, then restore the absent record.
 lea r13,[rip+.Lg+2*G_SIZE]
 xor r14d,r14d
1:
 mov edi,128
 call malloc@PLT
 mov [r13+r14],rax
 add r14,8
 cmp r14,24
 jb 1b
 mov qword ptr [rbx+E_GDN_FAILED],1
 mov qword ptr [rip+.Lr+R_BYTES],9999
 mov qword ptr [rip+.Lstage],2
 mov rdi,rbx
 mov rsi,r12
 call flash_engine_restore
 test eax,eax
 jnz .Lfail
 cmp qword ptr [rbx+E_GDN_FAILED],0
 jne .Lfail
 cmp qword ptr [rip+.Lfreed],3
 jne .Lfail
 cmp qword ptr [rip+.Lr+R_BYTES],1000
 jne .Lfail
 mov rdi,r13
 lea rsi,[rip+.Lg+3*G_SIZE]
 mov edx,G_SIZE
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Loriginal_conv]
 lea rsi,[rip+.Lconv]
 mov edx,C_BYTES
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Loriginal_state]
 lea rsi,[rip+.Lstate]
 mov edx,ST_BYTES
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 mov rdi,r12
 call flash_engine_discard
 mov qword ptr [rip+.Lstage],3
 mov qword ptr [rip+.Lcalls],0
 mov qword ptr [rip+.Lfail_at],2
 mov rdi,rbx
 call flash_engine_keep
 test rax,rax
 jnz .Lfail
 cmp qword ptr [rbx+E_GDN_FAILED],0
 jne .Lfail
 mov qword ptr [rip+.Lfail_at],0
 mov qword ptr [rip+.Lstage],4
 mov rdi,rbx
 call flash_engine_keep
 test rax,rax
 jz .Lfail
 mov r12,rax
 mov qword ptr [rip+.Lcalls],0
 mov qword ptr [rip+.Lfail_at],2
 mov rdi,rbx
 mov rsi,r12
 call flash_engine_restore
 cmp eax,77
 jne .Lfail
 cmp qword ptr [rbx+E_GDN_FAILED],1
 jne .Lfail
 mov qword ptr [rip+.Lfail_at],0
 mov rdi,rbx
 mov rsi,r12
 call flash_engine_restore
 cmp eax,-22
 jne .Lfail
 mov rdi,r12
 call flash_engine_discard
 mov rdi,rbx
 call flash_engine_keep
 test rax,rax
 jnz .Lfail
 mov qword ptr [rip+.Lstage],5
 # An unbound weak bridge must never fall through to synchronous CUDA calls.
 mov qword ptr [rbx+E_PERSIST],1
 mov qword ptr [rbx+E_GDN_FAILED],0
 mov r13,[rip+.Lcalls]
 mov rdi,rbx
 call flash_engine_keep
 test rax,rax
 jnz .Lfail
 mov rdi,rbx
 call flash_engine_close_guard
 cmp eax,-95
 jne .Lfail
 mov rdi,rbx
 call flash_engine_close
 cmp eax,-95
 jne .Lfail
 cmp [rip+.Lcalls],r13
 jne .Lfail
 mov qword ptr [rbx+E_PERSIST],0
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lout
.Lfail:
 lea rdi,[rip+.Lbad]
 mov rsi,[rip+.Lstage]
 xor eax,eax
 call printf@PLT
 mov eax,1
.Lout:
 add rsp,8
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.Lcontext:
 xor eax,eax
 ret
.Lcopy:
 inc qword ptr [rip+.Lcalls]
 mov rax,[rip+.Lcalls]
 cmp rax,[rip+.Lfail_at]
 je 1f
 sub rsp,8
 call memcpy@PLT
 xor eax,eax
 add rsp,8
 ret
1:
 mov eax,77
 ret
.Lfree:
 inc qword ptr [rip+.Lfreed]
 sub rsp,8
 call free@PLT
 xor eax,eax
 add rsp,8
 ret
# Any attempt to enter the unrelated GPU engine constructor or row path fails.
.globl cuda_load,flash_host_row,flash_ptx_emit,flash_ptx_required_bytes
cuda_load:
flash_host_row:
flash_ptx_emit:
flash_ptx_required_bytes:
 ud2
.section .note.GNU-stack,"",@progbits
