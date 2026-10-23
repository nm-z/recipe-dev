.intel_syntax noprefix
.include "src/flash_graph.inc"
.macro GENTER n=8
    push rbp
    mov rbp,rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp,\n
.endm
.macro GLEAVE n=8
    add rsp,\n
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.endm

.section .rodata
.Lname_format: .asciz "blk.%u.%s"
.Lembed_name: .asciz "token_embd.weight"
.Loutput_name: .asciz "output.weight"
.Lple_name: .asciz "per_layer_token_embd.weight"
.Lhead_norm: .asciz "output_hc_norm.weight"
.Lhead_down: .asciz "output_hc_down.weight"
.Lhead_up: .asciz "output_hc_up.weight"
.macro SLOT label, text, cols, rows, outer=1
\label: .asciz "\text"
.pushsection .data.rel.ro
    .quad \label
    .long \cols,\rows
    .quad \outer
.popsection
.endm
.section .data.rel.ro
.align 8
.Lslots:
.section .rodata
SLOT .Ln0,"hc_attn_norm.weight",10240,1
SLOT .Ln1,"hc_attn_down.weight",10240,320
SLOT .Ln2,"hc_attn_up.weight",320,10240
SLOT .Ln3,"hc_attn_inject.weight",10240,4
SLOT .Ln4,"hc_ffn_norm.weight",10240,1
SLOT .Ln5,"hc_ffn_down.weight",10240,320
SLOT .Ln6,"hc_ffn_up.weight",320,10240
SLOT .Ln7,"hc_ffn_inject.weight",10240,4
SLOT .Ln8,"attn_qkv.weight",2560,10240
SLOT .Ln9,"attn_gate.weight",2560,6144
SLOT .Ln10,"ssm_beta.weight",2560,48
SLOT .Ln11,"ssm_alpha.weight",2560,48
SLOT .Ln12,"ssm_dt.bias",48,1
SLOT .Ln13,"ssm_a",48,1
SLOT .Ln14,"ssm_conv1d.weight",4,10240
SLOT .Ln15,"ssm_norm.weight",128,1
SLOT .Ln16,"ssm_out.weight",6144,2560
SLOT .Ln17,"attn_q.weight",2560,12288
SLOT .Ln18,"attn_k.weight",2560,512
SLOT .Ln19,"attn_v.weight",2560,512
SLOT .Ln20,"attn_q_norm.weight",256,1
SLOT .Ln21,"attn_k_norm.weight",256,1
SLOT .Ln22,"attn_output.weight",6144,2560
SLOT .Ln23,"ffn_gate_inp.weight",2560,512
SLOT .Ln24,"ffn_gate_exps.weight",2560,640,512
SLOT .Ln25,"ffn_up_exps.weight",2560,640,512
SLOT .Ln26,"ffn_down_exps.weight",640,2560,512
SLOT .Ln27,"ffn_gate_shexp.weight",2560,640
SLOT .Ln28,"ffn_up_shexp.weight",2560,640
SLOT .Ln29,"ffn_down_shexp.weight",640,2560
SLOT .Ln30,"ffn_gate_inp_shexp.weight",2560,1
SLOT .Ln31,"ple_key.weight",2560,10240
SLOT .Ln32,"ple_value.weight",2560,2560
SLOT .Ln33,"ple_norm_key.weight",10240,1
SLOT .Ln34,"ple_norm_query.weight",10240,1
SLOT .Ln35,"ple_norm_conv.weight",10240,1
SLOT .Ln36,"ple_conv1d.weight",4,10240
SLOT .Ln37,"nextn.enorm.weight",2560,1
SLOT .Ln38,"nextn.hnorm.weight",10240,1
SLOT .Ln39,"nextn.eh_proj.weight",5120,2560
SLOT .Ln40,"nextn.hc_head_norm.weight",10240,1
SLOT .Ln41,"nextn.hc_head_down.weight",10240,320
SLOT .Ln42,"nextn.hc_head_up.weight",320,10240
.section .rodata
.align 4
.Lquarter: .float 0.25
.Ltwo: .float 2.0
.Lone: .float 1.0
.Ltwenty: .float 20.0
.Lmin_route: .float 0.00006103515625
.align 16
.Lsign: .long 0x80000000,0,0,0

.text
# Validate dimensions before allowing a matrix to write a graph work buffer.
.globl flash_graph_mv
.type flash_graph_mv,@function
flash_graph_mv:
    xor r11d,r11d
    jmp .Lgmv_check
.globl flash_graph_mv_expert
flash_graph_mv_expert:
    mov r11d,1
.Lgmv_check:
    test rsi,rsi
    jz .Lgmv_bad
    mov r10d,r9d
    shr r9,32
    cmp qword ptr [rsi+FT_DIMS],r9
    jne .Lgmv_bad
    cmp qword ptr [rsi+FT_ROWS],r10
    jne .Lgmv_bad
    cmp dword ptr [rsi+FT_TYPE],0
    jne .Lgmv_packed
    test r11d,r11d
    jnz .Lgmv_bad
    mov r9,[rdi+FG_FORWARD_MODE]
    mov rdi,qword ptr [rdi+FG_ENGINE]
    jmp flash_mv_dense
.Lgmv_packed:
    mov rdi,qword ptr [rdi+FG_ENGINE]
    test r11d,r11d
    jnz flash_mv_expert
    jmp flash_mv
.Lgmv_bad:
    mov qword ptr [rdi+FG_ERROR],-22
    mov eax,-22
    ret
.size flash_graph_mv,.-flash_graph_mv

.globl flash_small
.type flash_small,@function
flash_small:
    GENTER 8
    mov r12,rdi
    mov r13,rsi
    mov r14,rdx
    cmp r14,FL_NSLOTS
    jae .Lsmall_bad
    mov rax,qword ptr [r13+FL_SMALL+r14*8]
    test rax,rax
    jnz .Lsmall_done
    mov r15,qword ptr [r13+r14*8]
    test r15,r15
    jz .Lsmall_bad
    cmp dword ptr [r15+FT_TYPE],0
    jne .Lsmall_bad
    mov rdi,qword ptr [r15+FT_BYTES]
    cmp rdi,67108864
    ja .Lsmall_bad
    call malloc@PLT
    test rax,rax
    jz .Lsmall_bad
    mov rbx,rax
    mov rdi,qword ptr [r12+FG_ENGINE]
    mov rsi,r15
    mov rdx,rbx
    call flash_read_f32
    test eax,eax
    jnz .Lsmall_free
    mov qword ptr [r13+FL_SMALL+r14*8],rbx
    mov rax,rbx
    jmp .Lsmall_done
.Lsmall_free:
    mov rdi,rbx
    call free@PLT
.Lsmall_bad:
    mov qword ptr [r12+FG_ERROR],-22
    xor eax,eax
.Lsmall_done:
    GLEAVE 8
.size flash_small,.-flash_small

.globl flash_graph_open
.type flash_graph_open,@function
flash_graph_open:
    GENTER 136
    mov r14,rdi
    mov r15,rsi
    cmp qword ptr [r15+FM_FULL],1
    jne .Lopen_null
    mov edi,1
    mov esi,FG_SIZE
    call calloc@PLT
    test rax,rax
    jz .Lopen_null
    mov r12,rax
    mov qword ptr [r12+FG_ENGINE],r14
    mov qword ptr [r12+FG_MODEL],r15
    mov qword ptr [r12+FG_MTP],1
    mov qword ptr [r12+FG_MAXCTX],FLASH_MAXCTX
    mov edi,50
    mov esi,FL_SIZE
    call calloc@PLT
    test rax,rax
    jz .Lopen_free
    mov qword ptr [r12+FG_LAYERS],rax
    lea rdx,[rax+49*FL_SIZE]
    mov qword ptr [r12+FG_HEAD],rdx
    lea rdi,[r12+FG_ONES]
    mov eax,0x3f800000
    mov ecx,FLASH_WIDE
    rep stosd
    mov rdi,r15
    lea rsi,[rip+.Lembed_name]
    call flash_tensor
    test rax,rax
    jz .Lopen_destroy
    cmp qword ptr [rax+FT_DIMS],FLASH_WIDTH
    jne .Lopen_destroy
    cmp qword ptr [rax+FT_ROWS],FLASH_VOCAB
    jne .Lopen_destroy
    mov qword ptr [r12+FG_EMBED],rax
    mov rdi,r15
    lea rsi,[rip+.Loutput_name]
    call flash_tensor
    test rax,rax
    jz .Lopen_destroy
    cmp qword ptr [rax+FT_DIMS],FLASH_WIDTH
    jne .Lopen_destroy
    cmp qword ptr [rax+FT_ROWS],FLASH_VOCAB
    jne .Lopen_destroy
    mov qword ptr [r12+FG_OUTPUT],rax
    mov rdi,r15
    lea rsi,[rip+.Lple_name]
    call flash_tensor
    test rax,rax
    jz .Lopen_destroy
    cmp qword ptr [rax+FT_DIMS],160
    jne .Lopen_destroy
    # Hash coverage ends at row 320001445; canonical storage pads to 320001536.
    cmp qword ptr [rax+FT_ROWS],320001446
    jb .Lopen_destroy
    cmp qword ptr [rax+FT_OUTER],1
    jne .Lopen_destroy
    mov qword ptr [r12+FG_PLE],rax
    xor ebx,ebx
.Lopen_layer:
    imul r13,rbx,FL_SIZE
    add r13,qword ptr [r12+FG_LAYERS]
    mov qword ptr [r13+FL_INDEX],rbx
    xor r14d,r14d
.Lopen_slot:
    imul rax,r14,24
    lea rdx,[rip+.Lslots]
    mov r8,qword ptr [rdx+rax]
    lea rdi,[rbp-168]
    mov esi,120
    lea rdx,[rip+.Lname_format]
    mov ecx,ebx
    xor eax,eax
    call snprintf@PLT
    cmp eax,120
    jae .Lopen_destroy
    mov rdi,r15
    lea rsi,[rbp-168]
    call flash_tensor
    mov qword ptr [r13+r14*8],rax
    test rax,rax
    jz .Lopen_missing
    imul rdx,r14,24
    lea rsi,[rip+.Lslots]
    add rsi,rdx
    mov ecx,dword ptr [rsi+8]
    cmp qword ptr [rax+FT_DIMS],rcx
    jne .Lopen_destroy
    mov ecx,dword ptr [rsi+12]
    cmp qword ptr [rax+FT_ROWS],rcx
    jne .Lopen_destroy
    mov rcx,qword ptr [rsi+16]
    cmp qword ptr [rax+FT_OUTER],rcx
    jne .Lopen_destroy
    jmp .Lopen_next_slot
.Lopen_missing:
    cmp r14,8
    jb .Lopen_destroy
    cmp r14,23
    jb .Lopen_attention_required
    cmp r14,31
    jb .Lopen_destroy
    cmp r14,37
    jae .Lopen_mtp_required
    cmp ebx,1
    je .Lopen_destroy
    jmp .Lopen_next_slot
.Lopen_attention_required:
    mov eax,ebx
    and eax,3
    cmp ebx,48
    je .Lopen_is_full
    cmp eax,3
    je .Lopen_is_full
    cmp r14,17
    jb .Lopen_destroy
    jmp .Lopen_next_slot
.Lopen_is_full:
    cmp r14,17
    jae .Lopen_destroy
    jmp .Lopen_next_slot
.Lopen_mtp_required:
    cmp ebx,48
    je .Lopen_destroy
.Lopen_next_slot:
    inc r14
    cmp r14,43
    jb .Lopen_slot
    inc ebx
    cmp ebx,49
    jb .Lopen_layer
    mov r13,qword ptr [r12+FG_HEAD]
    mov rdi,r15
    lea rsi,[rip+.Lhead_norm]
    call flash_tensor
    mov qword ptr [r13],rax
    test rax,rax
    jz .Lopen_destroy
    cmp qword ptr [rax+FT_DIMS],FLASH_WIDE
    jne .Lopen_destroy
    cmp qword ptr [rax+FT_ROWS],1
    jne .Lopen_destroy
    cmp qword ptr [rax+FT_OUTER],1
    jne .Lopen_destroy
    mov rdi,r15
    lea rsi,[rip+.Lhead_down]
    call flash_tensor
    mov qword ptr [r13+8],rax
    test rax,rax
    jz .Lopen_destroy
    cmp qword ptr [rax+FT_DIMS],FLASH_WIDE
    jne .Lopen_destroy
    cmp qword ptr [rax+FT_ROWS],320
    jne .Lopen_destroy
    cmp qword ptr [rax+FT_OUTER],1
    jne .Lopen_destroy
    mov rdi,r15
    lea rsi,[rip+.Lhead_up]
    call flash_tensor
    mov qword ptr [r13+16],rax
    test rax,rax
    jz .Lopen_destroy
    cmp qword ptr [rax+FT_DIMS],320
    jne .Lopen_destroy
    cmp qword ptr [rax+FT_ROWS],FLASH_WIDE
    jne .Lopen_destroy
    cmp qword ptr [rax+FT_OUTER],1
    jne .Lopen_destroy
    mov rax,r12
    jmp .Lopen_done
.Lopen_destroy:
    mov rdi,r12
    call flash_graph_close
    jmp .Lopen_null
.Lopen_free:
    mov rdi,r12
    call free@PLT
.Lopen_null:
    xor eax,eax
.Lopen_done:
    GLEAVE 136
.size flash_graph_open,.-flash_graph_open

.globl flash_graph_close
.type flash_graph_close,@function
flash_graph_close:
    GENTER 8
    mov r12,rdi
    test r12,r12
    jz .Lclose_done
    mov rdi,[r12+FG_ENGINE]
    call flash_engine_close_guard
    test eax,eax
    jnz .Lclose_return
    mov r13,qword ptr [r12+FG_LAYERS]
    test r13,r13
    jz .Lclose_graph
    xor r14d,r14d
.Lclose_layer:
    xor ebx,ebx
.Lclose_small:
    mov rdi,qword ptr [r13+FL_SMALL+rbx*8]
    call free@PLT
    inc ebx
    cmp ebx,FL_NSLOTS
    jb .Lclose_small
    mov rdi,qword ptr [r13+FL_KCACHE]
    call free@PLT
    mov rdi,qword ptr [r13+FL_VCACHE]
    call free@PLT
    add r13,FL_SIZE
    inc r14
    cmp r14,50
    jb .Lclose_layer
    mov rdi,qword ptr [r12+FG_LAYERS]
    call free@PLT
.Lclose_graph:
    mov rdi,r12
    call free@PLT
.Lclose_done:
    xor eax,eax
.Lclose_return:
    GLEAVE 8
.size flash_graph_close,.-flash_graph_close

.section .note.GNU-stack,"",@progbits
