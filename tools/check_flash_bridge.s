.intel_syntax noprefix
.include "src/flash_engine.inc"
.include "src/flash_graph.inc"
.include "src/flash_cuda_api.inc"
.section .rodata
.Lpass: .asciz "PASS bridge dispatch CPU fixture keep=1 restore_consumed=1 deferred_handle_retained=1 negative_close_retains_graph_engine=1 bound_legacy_operators_rejected=4 cuda=0"
.Lfailmsg: .asciz "FAIL bridge dispatch stage=%u\n"
.bss
.balign 16
.Le: .skip E_SIZE
.Lhandle: .skip 32
.Lready: .skip 4
.Lstage: .skip 4
.Lclose_status: .skip 4
.Ldiscard_status: .skip 4
.Lrestore_status: .skip 4
.globl cu
cu: .skip F_CU_TABLE_BYTES
.text
.globl main
main:
 push rbx
 push r12
 sub rsp,8
 lea rbx,[rip+.Le]
 mov qword ptr [rbx+E_PERSIST],1
 mov dword ptr [rip+.Lstage],1
 mov rdi,rbx
 call flash_engine_keep
 test rax,rax
 jnz .Lfail
 mov dword ptr [rip+.Lready],1
 mov rdi,rbx
 call flash_engine_keep
 lea rdx,[rip+.Lhandle]
 cmp rax,rdx
 jne .Lfail
 mov r12,rax
 mov dword ptr [rip+.Lstage],2
 mov rdi,rbx
 mov rsi,r12
 call flash_engine_restore
 test eax,eax
 jnz .Lfail
 mov rdi,rbx
 mov rsi,r12
 call flash_engine_restore
 cmp eax,-22
 jne .Lfail
 mov dword ptr [rip+.Lstage],3
 mov rdi,rbx
 call flash_engine_keep
 mov dword ptr [rip+.Lrestore_status],-5
 mov rdi,rbx
 mov rsi,r12
 call flash_engine_restore
 cmp eax,-5
 jne .Lfail
 cmp dword ptr [r12+16],0
 jne .Lfail
 mov dword ptr [rip+.Lstage],4
 mov dword ptr [rip+.Ldiscard_status],-115
 mov rdi,r12
 call flash_engine_discard
 cmp eax,-115
 jne .Lfail
 mov rax,E_CHECKPOINT_MAGIC
 cmp [r12+8],rax
 jne .Lfail
 cmp [r12],rbx
 jne .Lfail
 mov dword ptr [rip+.Lstage],5
 mov dword ptr [rip+.Lclose_status],-115
 mov rdi,rbx
 call flash_engine_close
 cmp eax,-115
 jne .Lfail
 cmp qword ptr [rbx+E_PERSIST],1
 jne .Lfail
 mov edi,1
 mov esi,FG_SIZE
 call calloc@PLT
 test rax,rax
 jz .Lfail
 mov r12,rax
 mov [r12+FG_ENGINE],rbx
 mov qword ptr [r12+FG_POS],23
 mov rdi,r12
 call flash_graph_close
 cmp eax,-115
 jne .Lfail
 cmp qword ptr [r12+FG_POS],23
 jne .Lfail
 cmp [r12+FG_ENGINE],rbx
 jne .Lfail
 mov dword ptr [rip+.Lstage],6
 mov dword ptr [rip+.Lclose_status],0
 mov rdi,r12
 call flash_graph_close
 test eax,eax
 jnz .Lfail
 # The fixture bridge releases its static handle only after joined completion.
 mov dword ptr [rip+.Ldiscard_status],0
 lea rdi,[rip+.Lhandle]
 call flash_engine_discard
 test eax,eax
 jnz .Lfail
 cmp qword ptr [rip+.Lhandle],0
 jne .Lfail
 mov dword ptr [rip+.Lstage],7
 mov rdi,rbx
 xor esi,esi
 xor edx,edx
 xor ecx,ecx
 xor r8d,r8d
 call flash_mv
 cmp eax,-95
 jne .Lfail
 mov rdi,rbx
 xor esi,esi
 xor edx,edx
 xor ecx,ecx
 xor r8d,r8d
 call flash_row
 cmp eax,-95
 jne .Lfail
 mov rdi,rbx
 xor esi,esi
 xor edx,edx
 call flash_read_f32
 cmp eax,-95
 jne .Lfail
 mov rdi,rbx
 xor esi,esi
 xor edx,edx
 xor ecx,ecx
 xor r8d,r8d
 xor r9d,r9d
 call flash_gdn
 cmp eax,-95
 jne .Lfail
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lout
.Lfail:
 lea rdi,[rip+.Lfailmsg]
 mov esi,[rip+.Lstage]
 xor eax,eax
 call printf@PLT
 mov eax,1
.Lout:
 add rsp,8
 pop r12
 pop rbx
 ret

# These fixture callbacks check dispatch and resource ownership only. Rc62
# independently verifies its production owner-command bridge in its worktree.
.globl flash_persist_checkpoint_keep
flash_persist_checkpoint_keep:
 xor eax,eax
 cmp dword ptr [rip+.Lready],0
 je 1f
 lea rax,[rip+.Lhandle]
 mov [rax],rdi
 mov rdx,E_CHECKPOINT_MAGIC
 mov [rax+8],rdx
 mov dword ptr [rax+16],1
 mov dword ptr [rax+20],0
1: ret
.globl flash_persist_checkpoint_restore
flash_persist_checkpoint_restore:
 cmp [rsi],rdi
 jne 1f
 cmp dword ptr [rsi+16],1
 jne 1f
 mov dword ptr [rsi+16],0
 mov eax,[rip+.Lrestore_status]
 mov [rsi+20],eax
 ret
1: mov eax,-22
 ret
.globl flash_persist_checkpoint_discard
flash_persist_checkpoint_discard:
 mov eax,[rip+.Ldiscard_status]
 test eax,eax
 jnz 1f
 mov qword ptr [rdi],0
1: ret
.globl flash_persist_engine_close_safe
flash_persist_engine_close_safe:
 mov eax,[rip+.Lclose_status]
 ret

# Driver or model operations are outside this fixture and fail immediately.
.globl cuda_load,flash_host_row,flash_ptx_emit,flash_ptx_required_bytes,flash_tensor
cuda_load:
flash_host_row:
flash_ptx_emit:
flash_ptx_required_bytes:
flash_tensor:
 ud2
.section .note.GNU-stack,"",@progbits
