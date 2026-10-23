.intel_syntax noprefix
.include "src/flash_graph.inc"
.include "src/flash_engine.inc"
.equ TE_GDN,E_SIZE
.equ TE_SIZE,TE_GDN+48*32+8
.equ TE_FAILED,TE_GDN+48*32
.section .rodata
.Lpass: .asciz "PASS MTP native transactions accepted=1 rejected=1 trial_error=1 checkpoint_error=1 restore_error=1 capacity=1 state_bytes=exact cuda=0"
.Lbad: .asciz "FAIL MTP transaction case=%lu stage=%lu\n"
.Lreject: .asciz "REJECT draft=%lu target=%lu restored_position=%lu tentative_input=%lu\n"
.section .bss
.balign 64
.Lnorm: .skip FLASH_WIDE*4
.Lout: .skip 12
.Lmode: .skip 8
.Lcase: .skip 8
.Lstage: .skip 8
.Ltrial: .skip 8
.Lactive: .skip 8
.Lfollowup: .skip 8
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,24
 lea rdi,[rip+.Lnorm]
 mov eax,0x3f800000
 mov ecx,FLASH_WIDE
 rep stosd
 xor ebx,ebx
.Lcase_loop:
 mov qword ptr [rip+.Lfollowup],0
 mov [rip+.Lcase],rbx
 mov [rip+.Lmode],rbx
 mov qword ptr [rip+.Lstage],1
 call .Lnew_graph
 test rax,rax
 jz .Lfail
 mov r12,rax
 call .Lnew_graph
 test rax,rax
 jz .Lfail
 mov r13,rax
 mov rdi,r12
 mov esi,17
 call flash_forward
 test eax,eax
 jnz .Lfail
 mov rdi,r13
 mov esi,17
 call flash_forward
 test eax,eax
 jnz .Lfail
 mov qword ptr [rip+.Lstage],2
 lea rdx,[rip+.Lout]
 mov dword ptr [rdx+8],0x12345678
 mov rdi,r12
 mov esi,18
 mov ecx,2
 cmp ebx,5
 jne 1f
 # The final context slot leaves no room for a tentative target step.
 mov qword ptr [r12+FG_MAXCTX],2
 mov qword ptr [r13+FG_MAXCTX],2
1:
 call flash_greedy_step
 mov r14d,eax
 mov rax,[rip+.Ltrial]
 mov [rsp],rax
 mov qword ptr [rip+.Lstage],3
 mov qword ptr [rip+.Lmode],0
 mov rdi,r13
 mov esi,18
 call flash_forward
 test eax,eax
 jnz .Lfail
 cmp ebx,0
 jne .Lnot_accept
 cmp r14d,2
 jne .Lfail
 cmp dword ptr [rip+.Lout],19
 jne .Lfail
 cmp dword ptr [rip+.Lout+4],20
 jne .Lfail
 cmp qword ptr [r12+FG_MTPSAMPLES],1
 jne .Lfail
 cmp qword ptr [r12+FG_MTPMATCH],1
 jne .Lfail
 mov rdi,r13
 mov esi,19
 call flash_forward
 test eax,eax
 jnz .Lfail
 jmp .Lcompare
.Lnot_accept:
 cmp ebx,1
 jne .Lnot_reject
 cmp r14d,1
 jne .Lfail
 cmp dword ptr [rip+.Lout],19
 jne .Lfail
 cmp qword ptr [r12+FG_LAST_DRAFT],119
 jne .Lfail
 cmp qword ptr [r12+FG_LAST_TARGET],19
 jne .Lfail
 cmp qword ptr [r12+FG_MTPREJECT],1
 jne .Lfail
 cmp qword ptr [rsp],119
 jne .Lfail
 lea rdi,[rip+.Lreject]
 mov rsi,[r12+FG_LAST_DRAFT]
 mov rdx,[r12+FG_LAST_TARGET]
 mov rcx,[r12+FG_POS]
 mov r8,[rsp]
 xor eax,eax
 call printf@PLT
 # Baseline's scratch draft prediction must match the pre-trial head output.
 mov qword ptr [r13+FG_DRAFT_ID],119
 lea rdi,[r13+FG_DRAFT]
 xor eax,eax
 mov ecx,FLASH_VOCAB
 rep stosd
 mov dword ptr [r13+FG_DRAFT+119*4],0x3f800000
 jmp .Lcompare
.Lnot_reject:
 cmp ebx,2
 jne .Lnot_trial_error
 cmp r14d,-77
 jne .Lfail
 cmp qword ptr [r12+FG_ERROR],0
 jne .Lfail
 cmp qword ptr [r12+FG_MTPSAMPLES],0
 jne .Lfail
 jmp .Lcompare
.Lnot_trial_error:
 cmp ebx,3
 jne .Lnot_checkpoint_error
 cmp r14d,-12
 jne .Lfail
 jmp .Lcompare
.Lnot_checkpoint_error:
 cmp ebx,4
 jne .Lcapacity
 cmp r14d,-5
 jne .Lfail
 cmp qword ptr [r12+FG_ERROR],-5
 jne .Lfail
 mov rdi,r12
 mov esi,20
 lea rdx,[rip+.Lout]
 mov ecx,2
 call flash_greedy_step
 cmp eax,-5
 jne .Lfail
 jmp .Lnext_case
.Lcapacity:
 cmp r14d,1
 jne .Lfail
 cmp qword ptr [r12+FG_MTPSAMPLES],0
 jne .Lfail
.Lcompare:
 mov qword ptr [rip+.Lstage],4
 # The graph pointers differ; compare every inline carried/scratch byte from
 # FG_POS onward after matching pointer metadata and verification evidence.
 mov rax,[r12+FG_MTPSAMPLES]
 mov [r13+FG_MTPSAMPLES],rax
 mov rax,[r12+FG_MTPMATCH]
 mov [r13+FG_MTPMATCH],rax
 mov rax,[r12+FG_MTPREJECT]
 mov [r13+FG_MTPREJECT],rax
 mov rax,[r12+FG_LAST_DRAFT]
 mov [r13+FG_LAST_DRAFT],rax
 mov rax,[r12+FG_LAST_TARGET]
 mov [r13+FG_LAST_TARGET],rax
 # Layer/head ownership pointers live before and within the header.
 mov rax,[r12+FG_HEAD]
 mov [r13+FG_HEAD],rax
 lea rdi,[r12+FG_POS]
 lea rsi,[r13+FG_POS]
 mov edx,FG_SIZE-FG_POS
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 mov rdi,[r12+FG_ENGINE]
 mov rsi,[r13+FG_ENGINE]
 mov edx,TE_SIZE
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 mov qword ptr [rip+.Lstage],5
 mov r14,[r12+FG_LAYERS]
 mov r15,[r13+FG_LAYERS]
 mov ebp,50
.Lcompare_cache:
 mov rax,[r14+FL_KVLEN]
 cmp rax,[r15+FL_KVLEN]
 jne .Lfail
 mov rdi,[r14+FL_KCACHE]
 mov rsi,[r15+FL_KCACHE]
 mov rdx,rdi
 or rdx,rsi
 jz 1f
 test rdi,rdi
 jz .Lfail
 test rsi,rsi
 jz .Lfail
 mov edx,8*FLASH_KV_ROW_BYTES
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 mov rdi,[r14+FL_VCACHE]
 mov rsi,[r15+FL_VCACHE]
 mov edx,8*FLASH_KV_ROW_BYTES
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
1:
 add r14,FL_SIZE
 add r15,FL_SIZE
 dec ebp
 jnz .Lcompare_cache
.Lnext_case:
 # Continue the same rejected sequence. This exposes any stale head/cache
 # length or leaked PLE/GDN history that an isolated comparison could miss.
 cmp ebx,1
 jne 1f
 cmp qword ptr [rip+.Lfollowup],0
 jne 1f
 mov qword ptr [rip+.Lfollowup],1
 mov rdi,r12
 mov esi,19
 lea rdx,[rip+.Lout]
 mov ecx,2
 call flash_greedy_step
 cmp eax,2
 jne .Lfail
 cmp dword ptr [rip+.Lout],20
 jne .Lfail
 cmp dword ptr [rip+.Lout+4],21
 jne .Lfail
 mov rdi,r13
 mov esi,19
 call flash_forward
 test eax,eax
 jnz .Lfail
 mov rdi,r13
 mov esi,20
 call flash_forward
 test eax,eax
 jnz .Lfail
 jmp .Lcompare
1:
 cmp dword ptr [rip+.Lout+8],0x12345678
 jne .Lfail
 cmp qword ptr [rip+.Lactive],0
 jne .Lfail
 mov rdi,r12
 call .Lfree_graph
 mov rdi,r13
 call .Lfree_graph
 inc ebx
 cmp ebx,6
 jb .Lcase_loop
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lout_main
.Lfail:
 lea rdi,[rip+.Lbad]
 mov rsi,[rip+.Lcase]
 mov rdx,[rip+.Lstage]
 xor eax,eax
 call printf@PLT
 mov eax,1
.Lout_main:
 add rsp,24
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret

.Lnew_graph:
 push rbx
 mov edi,1
 mov esi,FG_SIZE
 call calloc@PLT
 test rax,rax
 jz 2f
 mov rbx,rax
 mov edi,50
 mov esi,FL_SIZE
 call calloc@PLT
 mov [rbx+FG_LAYERS],rax
 xor ecx,ecx
1:
 mov [rax+FL_INDEX],rcx
 add rax,FL_SIZE
 inc ecx
 cmp ecx,50
 jb 1b
 sub rax,FL_SIZE
 mov [rbx+FG_HEAD],rax
 mov qword ptr [rbx+FG_MAXCTX],8
 mov qword ptr [rbx+FG_MTP],1
 mov edi,1
 mov esi,TE_SIZE
 call calloc@PLT
 mov [rbx+FG_ENGINE],rax
 mov rax,rbx
2:
 pop rbx
 ret
.Lfree_graph:
 push rbx
 push r12
 sub rsp,8
 mov rbx,rdi
 mov r12,[rbx+FG_LAYERS]
 mov qword ptr [rsp],50
1:
 mov rdi,[r12+FL_KCACHE]
 call free@PLT
 mov rdi,[r12+FL_VCACHE]
 call free@PLT
 add r12,FL_SIZE
 dec qword ptr [rsp]
 jnz 1b
 mov rdi,[rbx+FG_LAYERS]
 call free@PLT
 mov rdi,[rbx+FG_ENGINE]
 call free@PLT
 mov rdi,rbx
 call free@PLT
 add rsp,8
 pop r12
 pop rbx
 ret

# CPU operator fixtures mutate real graph/attention/PLE storage. The engine
# fixture is a host recurrence; it does not load a driver or execute GDN PTX.
.globl flash_engine_keep, flash_engine_restore, flash_engine_discard
flash_engine_keep:
 cmp qword ptr [rip+.Lmode],3
 je 1f
 push rbx
 mov rbx,rdi
 mov edi,TE_SIZE
 call malloc@PLT
 test rax,rax
 jz 2f
 mov rdi,rax
 mov rsi,rbx
 mov edx,TE_SIZE
 call memcpy@PLT
 inc qword ptr [rip+.Lactive]
2:
 pop rbx
 ret
1:
 xor eax,eax
 ret
flash_engine_restore:
 cmp qword ptr [rip+.Lmode],4
 je 1f
 sub rsp,8
 mov edx,TE_SIZE
 call memcpy@PLT
 xor eax,eax
 add rsp,8
 ret
1:
 mov eax,-5
 ret
flash_engine_discard:
 dec qword ptr [rip+.Lactive]
 jmp free@PLT
.globl flash_small
flash_small:
 lea rax,[rip+.Lnorm]
 ret
.globl flash_row
flash_row:
 inc ecx
 cvtsi2ss xmm0,ecx
 movd eax,xmm0
 mov rdi,r8
 mov ecx,FLASH_WIDTH
 rep stosd
 xor eax,eax
 ret
.globl flash_graph_mv
flash_graph_mv:
 mov r10,rdi
 mov rdi,r8
 mov ecx,r9d
 xor eax,eax
 rep stosd
 cmp r9d,FLASH_VOCAB
 jne 3f
 mov rax,[r10+FG_POS]
 # The head runs at p-1 and embeds the current token at p.
 lea rdx,[r10+FG_DRAFT]
 cmp r8,rdx
 jne 1f
 inc rax
1:
 mov rax,[r10+FG_TOKENS+rax*8]
 inc eax
 cmp r8,rdx
 jne 2f
 cmp qword ptr [rip+.Lmode],1
 je 4f
 cmp qword ptr [rip+.Lmode],4
 jne 2f
4:
 add eax,100
2:
 mov dword ptr [r8+rax*4],0x3f800000
3:
 xor eax,eax
 ret
.globl flash_linear
flash_linear:
 mov rax,[rdi+FG_POS]
 mov rax,[rdi+FG_TOKENS+rax*8]
 mov [rip+.Ltrial],rax
 mov rdx,[rdi+FG_ENGINE]
 mov rsi,[rsi+FL_INDEX]
 shl rsi,5
 add rdx,rsi
 add rdx,TE_GDN
 mov rsi,[rdx+8]
 mov [rdx],rsi
 mov rsi,[rdx+16]
 mov [rdx+8],rsi
 mov [rdx+16],rax
 imul rsi,[rdx+24],17
 add rsi,rax
 mov [rdx+24],rsi
 cmp rax,19
 jne 1f
 cmp qword ptr [rip+.Lmode],2
 jne 1f
 mov rdx,[rdi+FG_ENGINE]
 mov qword ptr [rdx+TE_FAILED],1
 mov eax,-77
 ret
1:
 mov rdi,rcx
 mov eax,0x3f800000
 mov ecx,FLASH_WIDTH
 rep stosd
 xor eax,eax
 ret
.globl flash_attention,flash_attention_full
flash_attention_full:
flash_attention:
 push rbx
 push r12
 push r13
 push r14
 sub rsp,8
 mov rbx,rdi
 mov r12,rsi
 mov r13,rcx
 mov r14,[rdi+FG_POS]
 cmp r14,[rsi+FL_KVLEN]
 jne 4f
 cmp qword ptr [r12+FL_KCACHE],0
 jne 1f
 mov edi,8
 mov esi,FLASH_KV_ROW_BYTES
 call calloc@PLT
 mov [r12+FL_KCACHE],rax
 mov edi,8
 mov esi,FLASH_KV_ROW_BYTES
 call calloc@PLT
 mov [r12+FL_VCACHE],rax
1:
 mov eax,[rbx+FG_TOKENS+r14*8]
 mov rdx,r14
 shl rdx,10
 mov rdi,[r12+FL_KCACHE]
 add rdi,rdx
 mov ecx,512
 rep stosw
 mov rdi,[r12+FL_VCACHE]
 add rdi,rdx
 add eax,1000
 mov ecx,512
 rep stosw
 inc qword ptr [r12+FL_KVLEN]
 mov rdi,r13
 mov ecx,FLASH_WIDTH
 mov eax,0x3f800000
 rep stosd
 xor eax,eax
 jmp 5f
4:
 mov eax,-22
5:
 add rsp,8
 pop r14
 pop r13
 pop r12
 pop rbx
 ret
.globl flash_ffn
flash_ffn:
 mov rdi,rcx
 mov ecx,FLASH_WIDTH
 mov eax,0x40000000
 rep stosd
 xor eax,eax
 ret
.globl flash_ple
flash_ple:
 push rbx
 mov rbx,rdi
 lea rdi,[rbx+FG_PLEHIST]
 lea rsi,[rbx+FG_PLEHIST+FLASH_WIDE*4]
 mov edx,8*FLASH_WIDE*4
 call memmove@PLT
 mov rax,[rbx+FG_POS]
 mov eax,[rbx+FG_TOKENS+rax*8]
 lea rdi,[rbx+FG_PLEHIST+8*FLASH_WIDE*4]
 mov ecx,FLASH_WIDE
 rep stosd
 xor eax,eax
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
