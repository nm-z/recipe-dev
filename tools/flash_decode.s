.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Lusage: .asciz "usage: flash-decode SOCKET TOKENIZER.gguf PROMPT.txt COUNT [TEMPERATURE [SEED]]\n"
.Lerror: .asciz "ERROR stage=%s status=%ld\n"
.Lparse: .asciz "arguments"
.Lmap: .asciz "tokenizer mapping"
.Lbpe: .asciz "tokenizer initialization"
.Lprompt: .asciz "prompt encoding"
.Lattach: .asciz "model attachment"
.Lengine: .asciz "engine initialization"
.Lgraph: .asciz "graph validation"
.Lforward: .asciz "forward"
.Ldecode: .asciz "text decoding"
.Lclock: .asciz "monotonic clock"
.Lready: .asciz "READY assembly=1 ranks=%lu tensors=%lu full_model_and_mtp=%lu prompt_tokens=%lu temperature=%g seed=%lu\n"
.Ltime: .asciz "TIMING generated_tokens=%lu decode_steps=%lu decode_seconds=%.9f decode_tok_s=%.6f mtp_samples=%lu mtp_matches=%lu mtp_rejects=%lu\n"
.Lmtp_env: .asciz "FLASH_MTP"
.Lstop_env: .asciz "FLASH_EMPTY_STOP"
.Lids_env: .asciz "FLASH_PROMPT_IDS"
.Lids: .asciz "GENERATED_IDS:"
.Lid: .asciz " %u"
.Ltext: .asciz "\nTEXT_BEGIN"
.Lend: .asciz "\nTEXT_END"
.Lbillion: .double 1000000000.0
.section .bss
.align 64
.Lmodel: .skip 8
.Lengineptr: .skip 8
.Lgraphptr: .skip 8
.Ltokenizer: .skip 8
.Lmapaddr: .skip 8
.Lmapsize: .skip 8
.Lpromptaddr: .skip 8
.Lpromptsize: .skip 8
.Lpromptids: .skip 8
.Lpromptcount: .skip 8
.Lgenerated: .skip 8
.Llimit: .skip 8
.Ltemperature: .skip 8
.Lrng: .skip 8
.Lsample_weights: .skip FLASH_VOCAB*4
.Lstage: .skip 8
.Lstatus: .skip 8
.Lstart: .skip 16
.Lstop: .skip 16
.Lseconds: .skip 8
.Lempty_stop: .skip 8
.Lraw_prompt: .skip 8
.Lraw_ids: .skip FLASH_MAXCTX*4
.Lgenids: .skip 256*4
.text
.globl main
.type main,@function
main:
 push rbp
 mov rbp,rsp
 push rbx
 push r12
 push r13
 push r14
 push r15
 sub rsp,24
 mov r12,rsi
 lea rax,[rip+.Lparse]
 mov [rip+.Lstage],rax
 mov r15d,edi
 cmp edi,5
 jb .Lusage_return
 cmp edi,7
 ja .Lusage_return
 mov rdi,[r12+32]
 cmp byte ptr [rdi],'-'
 je .Lusage_return
 lea rsi,[rsp]
 mov edx,10
 call strtoul@PLT
 test rax,rax
 jz .Lusage_return
 cmp rax,256
 ja .Lusage_return
 mov rdx,[rsp]
 cmp rdx,[r12+32]
 je .Lusage_return
 cmp byte ptr [rdx],0
 jne .Lusage_return
 mov [rip+.Llimit],rax
 cmp r15d,6
 jb .Lparsed
 mov rdi,[r12+40]
 lea rsi,[rsp]
 call strtof@PLT
 movd eax,xmm0
 test eax,0x80000000
 jnz .Lusage_return
 cmp eax,0x7f800000
 jae .Lusage_return
 mov [rip+.Ltemperature],eax
 mov rdx,[rsp]
 cmp rdx,[r12+40]
 je .Lusage_return
 cmp byte ptr [rdx],0
 jne .Lusage_return
 cmp r15d,7
 jb .Lparsed
 mov rdi,[r12+48]
 cmp byte ptr [rdi],'-'
 je .Lusage_return
 lea rsi,[rsp]
 mov edx,10
 call strtoul@PLT
 mov rdx,[rsp]
 cmp rdx,[r12+48]
 je .Lusage_return
 cmp byte ptr [rdx],0
 jne .Lusage_return
 mov [rip+.Lrng],rax
.Lparsed:
 lea rax,[rip+.Lmap]
 mov [rip+.Lstage],rax
 mov rdi,[r12+16]
 call file_map
 test rax,rax
 js .Lerror_return
 mov [rip+.Lmapaddr],rax
 mov [rip+.Lmapsize],rdx
 mov rdi,rax
 mov rsi,rdx
 lea rax,[rip+.Lbpe]
 mov [rip+.Lstage],rax
 call bpe_init
 test rax,rax
 js .Lerror_return
 mov [rip+.Ltokenizer],rax
 lea rax,[rip+.Lprompt]
 mov [rip+.Lstage],rax
 mov rdi,[r12+24]
 call file_map
 test rax,rax
 js .Lerror_return
 mov [rip+.Lpromptaddr],rax
 mov [rip+.Lpromptsize],rdx
 lea rdi,[rip+.Lids_env]
 call getenv@PLT
 test rax,rax
 jz .Lencode_prompt
 cmp byte ptr [rax],'1'
 jne .Lencode_prompt
 cmp byte ptr [rax+1],0
 jne .Lencode_prompt
 mov rdi,[rip+.Lpromptaddr]
 mov rsi,[rip+.Lpromptsize]
 lea rdx,[rip+.Lraw_ids]
 mov ecx,FLASH_MAXCTX
 call flash_prompt_ids
 test rax,rax
 js .Lerror_return
 mov [rip+.Lpromptcount],rax
 lea rax,[rip+.Lraw_ids]
 mov [rip+.Lpromptids],rax
 mov qword ptr [rip+.Lraw_prompt],1
 mov rdx,[rip+.Lpromptcount]
 jmp .Lcheck_prompt
.Lencode_prompt:
 mov rdi,[rip+.Ltokenizer]
 mov rsi,[rip+.Lpromptaddr]
 call bpe_encode
 test rax,rax
 js .Lerror_return
 mov [rip+.Lpromptids],rax
 mov [rip+.Lpromptcount],rdx
.Lcheck_prompt:
 test rdx,rdx
 jz .Linvalid
 add rdx,[rip+.Llimit]
 add rdx,8
 cmp rdx,FLASH_MAXCTX
 ja .Linvalid
 lea rax,[rip+.Lattach]
 mov [rip+.Lstage],rax
 mov rdi,[r12+8]
 call flash_model_open
 test rax,rax
 jz .Linvalid
 mov [rip+.Lmodel],rax
 mov rdi,rax
 lea rax,[rip+.Lengine]
 mov [rip+.Lstage],rax
 call flash_engine_open
 test rax,rax
 jz .Linvalid
 mov [rip+.Lengineptr],rax
 mov rdi,rax
 mov rsi,[rip+.Lmodel]
 lea rax,[rip+.Lgraph]
 mov [rip+.Lstage],rax
 call flash_graph_open
 test rax,rax
 jz .Linvalid
 mov [rip+.Lgraphptr],rax
 mov r13,rax
 mov rdx,[rip+.Lpromptcount]
 add rdx,[rip+.Llimit]
 add rdx,8
 mov [r13+FG_MAXCTX],rdx
 lea rdi,[rip+.Lmtp_env]
 call getenv@PLT
 test rax,rax
 jz 1f
 cmp byte ptr [rax],'0'
 jne 1f
 cmp byte ptr [rax+1],0
 jne 1f
 mov qword ptr [r13+FG_MTP],0
1:
 lea rdi,[rip+.Lstop_env]
 call getenv@PLT
 test rax,rax
 jz 2f
 cmp byte ptr [rax],'1'
 jne 2f
 cmp byte ptr [rax+1],0
 jne 2f
 mov qword ptr [rip+.Lempty_stop],1
2:
 mov rax,[rip+.Lmodel]
 lea rdi,[rip+.Lready]
 mov rsi,[rax+FM_RANKS]
 mov rdx,[rax+FM_NTENSORS]
 mov rcx,[rax+FM_FULL]
 mov r8,[rip+.Lpromptcount]
 mov r9,[rip+.Lrng]
 cvtss2sd xmm0,[rip+.Ltemperature]
 mov eax,1
 call printf@PLT
 xor edi,edi
 call fflush@PLT
 lea rax,[rip+.Lforward]
 mov [rip+.Lstage],rax
 xor ebx,ebx
.Lprefill:
 mov rax,[rip+.Lpromptids]
 mov esi,[rax+rbx*4]
 mov rdi,r13
 call flash_forward_prefill
 test eax,eax
 jnz .Lsigned_error
 inc rbx
 cmp rbx,[rip+.Lpromptcount]
 jb .Lprefill
 # The first generated token comes from the final prefill output. Time only
 # subsequent decode steps, including selection and MTP, excluding text output.
 mov rdi,r13
 call .Lpick_token
 test rax,rax
 js .Lsigned_error
 mov [rip+.Lgenids],eax
 mov qword ptr [rip+.Lgenerated],1
 mov edi,1
 lea rsi,[rip+.Lstart]
 call clock_gettime@PLT
 test eax,eax
 jnz .Lclock_error
.Lgenerate:
 mov rbx,[rip+.Lgenerated]
 cmp rbx,[rip+.Llimit]
 jae .Lfinish_time
 lea rax,[rip+.Lgenids]
 mov esi,[rax+rbx*4-4]
 mov rax,[rip+.Ltokenizer]
 cmp qword ptr [rip+.Lempty_stop],1
 je .Lgenerate_step
 cmp esi,[rax+1112]
 je .Lfinish_time
.Lgenerate_step:
 cmp dword ptr [rip+.Ltemperature],0
 jne .Lgenerate_sample
 # The MTP count interface emits one target ID or an accepted draft plus
 # bonus ID. Its final ID is unsettled and is the next iteration's input.
 mov rcx,[rip+.Llimit]
 sub rcx,rbx
 lea rdx,[rip+.Lgenids]
 lea rdx,[rdx+rbx*4]
 mov rdi,r13
 call flash_greedy_step
 test eax,eax
 js .Lsigned_error
 test eax,eax
 jz .Linvalid
 cmp qword ptr [rip+.Lempty_stop],1
 je .Lgenerate_count
 lea rdx,[rip+.Lgenids]
 mov ecx,[rdx+rbx*4]
 mov rdx,[rip+.Ltokenizer]
 cmp ecx,[rdx+1112]
 jne .Lgenerate_count
 mov eax,1
.Lgenerate_count:
 add [rip+.Lgenerated],rax
 jmp .Lgenerate
.Lgenerate_sample:
 mov rdi,r13
 call flash_forward
 test eax,eax
 jnz .Lsigned_error
 mov rdi,r13
 call .Lpick_token
 test rax,rax
 js .Lsigned_error
 lea rdx,[rip+.Lgenids]
 mov [rdx+rbx*4],eax
 inc qword ptr [rip+.Lgenerated]
 jmp .Lgenerate
.Lfinish_time:
 mov edi,1
 lea rsi,[rip+.Lstop]
 call clock_gettime@PLT
 test eax,eax
 jnz .Lclock_error
 mov rax,[rip+.Lstop]
 sub rax,[rip+.Lstart]
 cvtsi2sd xmm0,rax
 mov rax,[rip+.Lstop+8]
 sub rax,[rip+.Lstart+8]
 cvtsi2sd xmm1,rax
 divsd xmm1,[rip+.Lbillion]
 addsd xmm0,xmm1
 movsd [rip+.Lseconds],xmm0
 mov rdx,[rip+.Lgenerated]
 dec rdx
 cvtsi2sd xmm1,rdx
 add rdx,[r13+FG_MTPREJECT]
 divsd xmm1,xmm0
 lea rdi,[rip+.Ltime]
 mov rsi,[rip+.Lgenerated]
 mov rcx,[r13+FG_MTPSAMPLES]
 mov r8,[r13+FG_MTPMATCH]
 mov r9,[r13+FG_MTPREJECT]
 mov eax,2
 call printf@PLT
 lea rdi,[rip+.Lids]
 xor eax,eax
 call printf@PLT
 xor ebx,ebx
.Lprint_ids:
 lea rax,[rip+.Lgenids]
 mov esi,[rax+rbx*4]
 lea rdi,[rip+.Lid]
 xor eax,eax
 call printf@PLT
 inc rbx
 cmp rbx,[rip+.Lgenerated]
 jb .Lprint_ids
 lea rax,[rip+.Ldecode]
 mov [rip+.Lstage],rax
 mov rdi,[rip+.Ltokenizer]
 lea rsi,[rip+.Lgenids]
 mov rdx,[rip+.Lgenerated]
 call bpe_decode
 test rax,rax
 js .Lerror_return
 mov r14,rax
 mov r15,rdx
 lea rdi,[rip+.Ltext]
 call puts@PLT
 mov rdi,r14
 mov esi,1
 mov rdx,r15
 mov rcx,[rip+stdout]
 call fwrite@PLT
 cmp rax,r15
 jne .Linvalid
 mov rdi,r14
 call heap_free
 lea rdi,[rip+.Lend]
 call puts@PLT
 mov qword ptr [rip+.Lstatus],0
 jmp .Lcleanup
.Lclock_error:
 lea rax,[rip+.Lclock]
 mov [rip+.Lstage],rax
.Linvalid:
 mov rax,-22
 jmp .Lerror_return
.Lsigned_error:
 movsxd rax,eax
.Lerror_return:
 lea rdi,[rip+.Lerror]
 mov rsi,[rip+.Lstage]
 mov rdx,rax
 xor eax,eax
 call printf@PLT
 mov qword ptr [rip+.Lstatus],1
 jmp .Lcleanup
.Lusage_return:
 lea rdi,[rip+.Lusage]
 call puts@PLT
 mov qword ptr [rip+.Lstatus],2
.Lcleanup:
 mov rdi,[rip+.Lgraphptr]
 test rdi,rdi
 jz 1f
 call flash_graph_close
 test eax,eax
 jnz .Lcleanup_retained
1:
 mov rdi,[rip+.Lengineptr]
 test rdi,rdi
 jz 2f
 call flash_engine_close
 test eax,eax
 jnz .Lcleanup_retained
2:
 mov rdi,[rip+.Lmodel]
 test rdi,rdi
 jz 3f
 call flash_model_close
3:
 mov rdi,[rip+.Lpromptids]
 cmp qword ptr [rip+.Lraw_prompt],1
 je 4f
 test rdi,rdi
 jz 4f
 call heap_free
4:
 mov rdi,[rip+.Ltokenizer]
 test rdi,rdi
 jz 5f
 call bpe_destroy
5:
 mov rdi,[rip+.Lpromptaddr]
 test rdi,rdi
 jz 6f
 mov rsi,[rip+.Lpromptsize]
 call file_unmap
6:
 mov rdi,[rip+.Lmapaddr]
 test rdi,rdi
 jz 7f
 mov rsi,[rip+.Lmapsize]
 call file_unmap
7:
 mov eax,[rip+.Lstatus]
 jmp .Lcleanup_return
.Lcleanup_retained:
 # An unjoined bridge retains graph, engine, and model ownership.
 mov eax,1
.Lcleanup_return:
 add rsp,24
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbx
 pop rbp
 ret
.size main,.-main
.Lpick_token:
 lea rdi,[rdi+FG_LOGITS]
 mov esi,FLASH_VOCAB
 lea rdx,[rip+.Lsample_weights]
 lea rcx,[rip+.Lrng]
 movss xmm0,[rip+.Ltemperature]
 jmp flash_sample
.section .note.GNU-stack,"",@progbits
