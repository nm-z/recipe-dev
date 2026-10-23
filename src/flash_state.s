.intel_syntax noprefix
.include "src/flash_graph.inc"
.equ S_ENGINE,0
.equ S_OWNER,8
.equ S_GRAPH,16
.equ S_LAYERS,S_GRAPH+FG_SIZE
.equ S_LEN,0
.equ S_KPTR,8
.equ S_VPTR,16
.equ S_KROW,24
.equ S_VROW,S_KROW+FLASH_KV_ROW_BYTES
.equ S_LAYER_SIZE,S_VROW+FLASH_KV_ROW_BYTES
.equ S_SIZE,S_LAYERS+50*S_LAYER_SIZE
.macro SENTER n=8
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,\n
.endm
.macro SLEAVE n=8
 add rsp,\n
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.endm
.text
# One token can append one KV row per attention layer. Earlier rows are immutable.
# Copy graph-owned recurrent PLE history, hidden states, token history, and logits;
# the engine separately owns a snapshot of GDN convolution and recurrent state.
.globl flash_state_keep, flash_state_restore, flash_state_discard
flash_state_keep:
 SENTER
 mov r12,rdi
 test rdi,rdi
 jz .Lkeep_bad
 cmp qword ptr [r12+FG_LAYERS],0
 je .Lkeep_bad
 cmp qword ptr [r12+FG_ERROR],0
 jne .Lkeep_bad
 mov edi,1
 mov esi,S_SIZE
 call calloc@PLT
 test rax,rax
 jz .Lkeep_bad
 mov rbx,rax
 mov [rbx+S_OWNER],r12
 mov rdi,[r12+FG_ENGINE]
 call flash_engine_keep
 test rax,rax
 jz .Lkeep_free
 mov [rbx+S_ENGINE],rax
 lea rdi,[rbx+S_GRAPH]
 mov rsi,r12
 mov edx,FG_SIZE
 call memcpy@PLT
 mov r13,[r12+FG_LAYERS]
 lea r14,[rbx+S_LAYERS]
 mov r15d,50
.Lkeep_layer:
 mov rax,[r13+FL_KVLEN]
 cmp rax,[r12+FG_MAXCTX]
 ja .Lkeep_discard
 mov [r14+S_LEN],rax
 mov rax,[r13+FL_KCACHE]
 mov [r14+S_KPTR],rax
 mov rax,[r13+FL_VCACHE]
 mov [r14+S_VPTR],rax
 mov rbp,[r14+S_LEN]
 cmp rbp,[r12+FG_MAXCTX]
 jae .Lkeep_next
 shl rbp,10
 mov rsi,[r14+S_KPTR]
 test rsi,rsi
 jz 1f
 add rsi,rbp
 lea rdi,[r14+S_KROW]
 mov edx,FLASH_KV_ROW_BYTES
 call memcpy@PLT
1:
 mov rsi,[r14+S_VPTR]
 test rsi,rsi
 jz .Lkeep_next
 add rsi,rbp
 lea rdi,[r14+S_VROW]
 mov edx,FLASH_KV_ROW_BYTES
 call memcpy@PLT
.Lkeep_next:
 add r13,FL_SIZE
 add r14,S_LAYER_SIZE
 dec r15d
 jnz .Lkeep_layer
 mov rax,rbx
 jmp .Lkeep_out
.Lkeep_discard:
 mov rdi,[rbx+S_ENGINE]
 call flash_engine_discard
.Lkeep_free:
 mov rdi,rbx
 call free@PLT
.Lkeep_bad:
 xor eax,eax
.Lkeep_out:
 SLEAVE

# Restore KV lengths and overwritten append rows, including the MTP cache.
# If a trial created a previously absent cache, release that allocation.
flash_state_restore:
 SENTER
 mov r12,rdi
 mov rbx,rsi
 test rdi,rdi
 jz .Lrestore_invalid
 test rsi,rsi
 jz .Lrestore_invalid
 cmp [rbx+S_OWNER],r12
 jne .Lrestore_invalid
 mov rdi,[r12+FG_ENGINE]
 mov rsi,[rbx+S_ENGINE]
 call flash_engine_restore
 test eax,eax
 jnz .Lrestore_poison
 mov r13,[r12+FG_LAYERS]
 lea r14,[rbx+S_LAYERS]
 mov r15d,50
.Lrestore_layer:
 mov rbp,[r14+S_LEN]
 mov [r13+FL_KVLEN],rbp
 shl rbp,10
 mov rdi,[r13+FL_KCACHE]
 cmp qword ptr [r14+S_KPTR],0
 jne 1f
 call free@PLT
 mov qword ptr [r13+FL_KCACHE],0
 jmp 2f
1:
 cmp [r14+S_KPTR],rdi
 jne .Lrestore_bad
 mov rax,[r14+S_LEN]
 cmp rax,[r12+FG_MAXCTX]
 jae 2f
 add rdi,rbp
 lea rsi,[r14+S_KROW]
 mov edx,FLASH_KV_ROW_BYTES
 call memcpy@PLT
2:
 mov rdi,[r13+FL_VCACHE]
 cmp qword ptr [r14+S_VPTR],0
 jne 3f
 call free@PLT
 mov qword ptr [r13+FL_VCACHE],0
 jmp .Lrestore_next
3:
 cmp [r14+S_VPTR],rdi
 jne .Lrestore_bad
 mov rax,[r14+S_LEN]
 cmp rax,[r12+FG_MAXCTX]
 jae .Lrestore_next
 add rdi,rbp
 lea rsi,[r14+S_VROW]
 mov edx,FLASH_KV_ROW_BYTES
 call memcpy@PLT
.Lrestore_next:
 add r13,FL_SIZE
 add r14,S_LAYER_SIZE
 dec r15d
 jnz .Lrestore_layer
 mov rdi,r12
 lea rsi,[rbx+S_GRAPH]
 mov edx,FG_SIZE
 call memcpy@PLT
 mov qword ptr [rbx+S_OWNER],0
 xor eax,eax
 jmp .Lrestore_out
.Lrestore_bad:
 mov eax,-22
.Lrestore_poison:
 mov qword ptr [rbx+S_OWNER],0
 movsxd rax,eax
 mov [r12+FG_ERROR],rax
 jmp .Lrestore_out
.Lrestore_invalid:
 mov eax,-22
.Lrestore_out:
 SLEAVE

flash_state_discard:
 SENTER
 mov rbx,rdi
 test rbx,rbx
 jz .Ldiscard_done
 mov rdi,[rbx+S_ENGINE]
 call flash_engine_discard
 mov rdi,rbx
 call free@PLT
.Ldiscard_done:
 SLEAVE

# One-token MTP window: target(input) gives the verifier's first greedy ID.
# Evaluate target(draft) tentatively before committing that ID. On rejection,
# discard its output and restore the state after input. On acceptance, emit
# draft and the bonus greedy ID, retaining the state after draft.
.globl flash_greedy_step
.type flash_greedy_step,@function
flash_greedy_step:
 SENTER 40
 mov r12,rdi
 mov r13,rdx
 mov r14,rcx
 test rdi,rdi
 jz .Lstep_bad
 test rdx,rdx
 jz .Lstep_bad
 test rcx,rcx
 jz .Lstep_bad
 call flash_forward
 test eax,eax
 jnz .Lstep_status
 mov rax,[r12+FG_TARGET_ID]
 mov [rsp],rax
 mov [r13],eax
 mov ebx,1
 cmp r14,2
 jb .Lstep_count
 cmp qword ptr [r12+FG_MTPVALID],0
 je .Lstep_count
 mov rax,[r12+FG_POS]
 cmp rax,[r12+FG_MAXCTX]
 jae .Lstep_count
 mov rax,[r12+FG_DRAFT_ID]
 mov [rsp+8],rax
 mov rdi,r12
 call flash_state_keep
 test rax,rax
 jz .Lstep_nomem
 mov r15,rax
 mov rdi,r12
 mov rsi,[rsp+8]
 call flash_forward
 mov [rsp+16],eax
 test eax,eax
 jnz .Lstep_restore
 mov rax,[rsp+8]
 cmp rax,[rsp]
 jne .Lstep_restore
 mov rax,[r12+FG_TARGET_ID]
 mov [r13+4],eax
 mov ebx,2
 jmp .Lstep_record
.Lstep_restore:
 mov rdi,r12
 mov rsi,r15
 call flash_state_restore
 test eax,eax
 jz .Lstep_record
 mov [rsp+16],eax
.Lstep_record:
 cmp dword ptr [rsp+16],0
 jne .Lstep_discard
 inc qword ptr [r12+FG_MTPSAMPLES]
 mov rax,[rsp+8]
 mov [r12+FG_LAST_DRAFT],rax
 mov rax,[rsp]
 mov [r12+FG_LAST_TARGET],rax
 cmp ebx,2
 jne .Lstep_reject
 inc qword ptr [r12+FG_MTPMATCH]
 jmp .Lstep_discard
.Lstep_reject:
 inc qword ptr [r12+FG_MTPREJECT]
.Lstep_discard:
 mov rdi,r15
 call flash_state_discard
 mov eax,[rsp+16]
 test eax,eax
 jz .Lstep_count
 # Operator status functions can return positive errors. The count interface
 # has positive success values, so map those errors to EIO.
.Lstep_status:
 test eax,eax
 js .Lstep_out
 mov eax,-5
 jmp .Lstep_out
.Lstep_nomem:
 mov eax,-12
 jmp .Lstep_out
.Lstep_bad:
 mov eax,-22
 jmp .Lstep_out
.Lstep_count:
 mov eax,ebx
.Lstep_out:
 SLEAVE 40
.size flash_greedy_step,.-flash_greedy_step
.section .note.GNU-stack,"",@progbits
