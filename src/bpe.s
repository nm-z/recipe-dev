	.intel_syntax noprefix
	.equ BP_MAP,0
	.equ BP_SIZE,8
	.equ BP_TOKENS,16
	.equ BP_COUNT,24
	.equ BP_THASH,32
	.equ BP_TMASK,40
	.equ BP_MHASH,48
	.equ BP_MMASK,56
	.equ BP_SPECIAL,64
	.equ BP_NSPECIAL,72
	.equ BP_BYTES,80
	.equ BP_FLAGS,1104
	.equ BP_BOS,1108
	.equ BP_EOS,1112
	.equ BP_TYPES,1120
	.equ BP_MERGES,1128
	.equ BP_NMERGES,1136
	.equ BP_MAXLEN,1144
	.equ BP_SCRATCH,1152
	.equ BP_CTXSIZE,1168
	.section .rodata
.Lbp_tokens: .asciz "tokenizer.ggml.tokens"
.Lbp_merges: .asciz "tokenizer.ggml.merges"
.Lbp_types: .asciz "tokenizer.ggml.token_type"
.Lbp_pre: .asciz "tokenizer.ggml.pre"
.Lbp_model: .asciz "tokenizer.ggml.model"
.Lbp_abos: .asciz "tokenizer.ggml.add_bos_token"
.Lbp_aeos: .asciz "tokenizer.ggml.add_eos_token"
.Lbp_bos: .asciz "tokenizer.ggml.bos_token_id"
.Lbp_eos: .asciz "tokenizer.ggml.eos_token_id"
	.text
.Lbp_hash:
	movabs rax,14695981039346656037
	movabs r8,1099511628211
	xor ecx,ecx
.Lbh_loop:
	cmp rcx,rsi
	jae .Lbh_done
	movzx edx,byte ptr [rdi+rcx]
	xor rax,rdx
	imul rax,r8
	inc rcx
	jmp .Lbh_loop
.Lbh_done:
	ret
.Lbp_equal:
	mov rcx,rdx
	repe cmpsb
	sete al
	movzx eax,al
	ret
.Lbp_lookup:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov r15,rdi
	mov r13,rsi
	mov r14,rdx
	mov rdi,rsi
	mov rsi,rdx
	call .Lbp_hash
	mov rbx,rax
	and rax,qword ptr [r15+BP_TMASK]
	shl rax,4
	add rax,qword ptr [r15+BP_THASH]
	mov r12,rax
.Lbl_probe:
	cmp dword ptr [r12+12],0
	je .Lbl_missing
	cmp qword ptr [r12],rbx
	jne .Lbl_next
	mov eax,dword ptr [r12+8]
	shl rax,4
	add rax,qword ptr [r15+BP_TOKENS]
	cmp qword ptr [rax+8],r14
	jne .Lbl_next
	mov rdi,qword ptr [rax]
	mov rsi,r13
	mov rdx,r14
	call .Lbp_equal
	test eax,eax
	jz .Lbl_next
	mov eax,dword ptr [r12+8]
	jmp .Lbl_done
.Lbl_next:
	add r12,16
	mov rax,qword ptr [r15+BP_TMASK]
	inc rax
	shl rax,4
	add rax,qword ptr [r15+BP_THASH]
	cmp r12,rax
	jb .Lbl_probe
	mov r12,qword ptr [r15+BP_THASH]
	jmp .Lbl_probe
.Lbl_missing:
	mov rax,-1
.Lbl_done:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
.Lbp_insert_token:
	push rbx
	push r12
	push r13
	mov r12,rdi
	mov r13,rsi
	mov rax,rsi
	shl rax,4
	add rax,qword ptr [r12+BP_TOKENS]
	mov rdi,qword ptr [rax]
	mov rsi,qword ptr [rax+8]
	call .Lbp_hash
	mov rbx,rax
	and rax,qword ptr [r12+BP_TMASK]
	shl rax,4
	add rax,qword ptr [r12+BP_THASH]
.Lbi_probe:
	cmp dword ptr [rax+12],0
	je .Lbi_store
	add rax,16
	mov rcx,qword ptr [r12+BP_TMASK]
	inc rcx
	shl rcx,4
	add rcx,qword ptr [r12+BP_THASH]
	cmp rax,rcx
	jb .Lbi_probe
	mov rax,qword ptr [r12+BP_THASH]
	jmp .Lbi_probe
.Lbi_store:
	mov qword ptr [rax],rbx
	mov dword ptr [rax+8],r13d
	mov dword ptr [rax+12],1
	pop r13
	pop r12
	pop rbx
	ret
.Lbp_merge_hash:
	mov eax,esi
	shl rax,32
	mov edx,edx
	or rax,rdx
	mov r11,rax
	movabs r9,11400714819323198485
	imul rax,r9
	mov r9,rax
	shr r9,32
	xor rax,r9
	and rax,qword ptr [rdi+BP_MMASK]
	shl rax,4
	add rax,qword ptr [rdi+BP_MHASH]
	ret
.Lbp_merge_find:
	push rbx
	mov rbx,rdi
	call .Lbp_merge_hash
.Lbm_probe:
	cmp dword ptr [rax+12],0
	je .Lbm_missing
	cmp qword ptr [rax],r11
	je .Lbm_found
	add rax,16
	mov r9,qword ptr [rbx+BP_MMASK]
	inc r9
	shl r9,4
	add r9,qword ptr [rbx+BP_MHASH]
	cmp rax,r9
	jb .Lbm_probe
	mov rax,qword ptr [rbx+BP_MHASH]
	jmp .Lbm_probe
.Lbm_found:
	mov edx,dword ptr [rax+8]
	mov eax,dword ptr [rax+12]
	pop rbx
	ret
.Lbm_missing:
	xor eax,eax
	pop rbx
	ret
.Lbp_merge_insert:
	push rbx
	push r12
	push r13
	mov rbx,rdi
	mov r12d,ecx
	mov r13d,r8d
	call .Lbp_merge_hash
.Lbmi_probe:
	cmp dword ptr [rax+12],0
	je .Lbmi_store
	cmp qword ptr [rax],r11
	je .Lbmi_store
	add rax,16
	mov r9,qword ptr [rbx+BP_MMASK]
	inc r9
	shl r9,4
	add r9,qword ptr [rbx+BP_MHASH]
	cmp rax,r9
	jb .Lbmi_probe
	mov rax,qword ptr [rbx+BP_MHASH]
	jmp .Lbmi_probe
.Lbmi_store:
	mov qword ptr [rax],r11
	mov dword ptr [rax+8],r12d
	mov dword ptr [rax+12],r13d
	pop r13
	pop r12
	pop rbx
	ret
.Lbp_meta:
	mov rdx,rsi
	mov rsi,qword ptr [rdi+BP_SIZE]
	mov rdi,qword ptr [rdi+BP_MAP]
	sub rsp,8
	call gguf_meta_lookup
	add rsp,8
	test rax,rax
	js .Lmeta_done
	jz .Lmeta_missing
	mov r9,rax
	mov eax,edx
	mov rdx,rcx
	mov rcx,r9
.Lmeta_done:
	ret
.Lmeta_missing:
	mov rax,-2
	ret
.Lbp_capacity:
	mov eax,1
.Lbc_loop:
	cmp rax,rdi
	jae .Lbc_done
	shl rax,1
	jnc .Lbc_loop
	xor eax,eax
.Lbc_done:
	ret
.Lbp_flag:
	sub rsp,8
	call .Lbp_meta
	add rsp,8
	cmp rax,-2
	je .Lflag_missing
	test rax,rax
	js .Lflag_done
	cmp eax,7
	jne .Lflag_bad
	cmp rdx,1
	jne .Lflag_bad
	movzx eax,byte ptr [rcx]
	cmp eax,1
	ja .Lflag_bad
.Lflag_done:
	ret
.Lflag_missing:
	xor eax,eax
	ret
.Lflag_bad:
	mov rax,-22
	ret
.Lbp_special_id:
	push rbx
	mov rbx,rdi
	call .Lbp_meta
	test rax,rax
	js .Lid_done
	cmp rdx,1
	jne .Lid_bad
	cmp eax,0
	je .Lid_u8
	cmp eax,1
	je .Lid_i8
	cmp eax,2
	je .Lid_u16
	cmp eax,3
	je .Lid_i16
	cmp eax,4
	je .Lid_u32
	cmp eax,5
	je .Lid_i32
	cmp eax,10
	je .Lid_64
	cmp eax,11
	je .Lid_64
	jmp .Lid_bad
.Lid_u8:
	movzx eax,byte ptr [rcx]
	jmp .Lid_range
.Lid_i8:
	movsx rax,byte ptr [rcx]
	jmp .Lid_range
.Lid_u16:
	movzx eax,word ptr [rcx]
	jmp .Lid_range
.Lid_i16:
	movsx rax,word ptr [rcx]
	jmp .Lid_range
.Lid_u32:
	mov eax,dword ptr [rcx]
	jmp .Lid_range
.Lid_i32:
	movsxd rax,dword ptr [rcx]
	jmp .Lid_range
.Lid_64:
	mov rax,qword ptr [rcx]
.Lid_range:
	cmp rax,qword ptr [rbx+BP_COUNT]
	jae .Lid_bad
.Lid_done:
	pop rbx
	ret
.Lid_bad:
	mov rax,-22
	jmp .Lid_done
	.globl bpe_init
	.type bpe_init,@function
bpe_init:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp,48
	xor r12d,r12d
	mov r13,rdi
	mov r14,rsi
	mov edi,BP_CTXSIZE
	call heap_alloc
	test rax,rax
	js .Linit_fail
	mov r12,rax
	mov rdi,rax
	xor eax,eax
	mov ecx,BP_CTXSIZE/8
	rep stosq
	mov qword ptr [r12+BP_MAP],r13
	mov qword ptr [r12+BP_SIZE],r14
	mov rdi,r12
	lea rsi,[rip+.Lbp_tokens]
	call .Lbp_meta
	cmp eax,9
	jne .Linit_bad
	cmp r8d,8
	jne .Linit_bad
	test rdx,rdx
	jz .Linit_bad
	cmp rdx,0x7fffffff
	ja .Linit_bad
	mov qword ptr [r12+BP_COUNT],rdx
	mov r13,rcx
	mov rdi,rdx
	shl rdi,4
	call heap_alloc
	test rax,rax
	js .Linit_fail
	mov qword ptr [r12+BP_TOKENS],rax
	mov r14,rax
	xor r15d,r15d
.Linit_tokens:
	cmp r15,qword ptr [r12+BP_COUNT]
	jae .Linit_dict
	mov rax,qword ptr [r12+BP_MAP]
	add rax,qword ptr [r12+BP_SIZE]
	sub rax,r13
	cmp rax,8
	jb .Linit_bad
	mov rbx,qword ptr [r13]
	add r13,8
	sub rax,8
	cmp rbx,rax
	ja .Linit_bad
	mov qword ptr [r14],r13
	mov qword ptr [r14+8],rbx
	cmp rbx,qword ptr [r12+BP_MAXLEN]
	jbe .Linit_token_next
	mov qword ptr [r12+BP_MAXLEN],rbx
.Linit_token_next:
	add r13,rbx
	add r14,16
	inc r15
	jmp .Linit_tokens
.Linit_dict:
	mov rdi,qword ptr [r12+BP_COUNT]
	shl rdi,1
	call .Lbp_capacity
	test rax,rax
	jz .Linit_bad
	mov rbx,rax
	dec rax
	mov qword ptr [r12+BP_TMASK],rax
	mov rdi,rbx
	shl rdi,4
	call heap_alloc
	test rax,rax
	js .Linit_fail
	mov qword ptr [r12+BP_THASH],rax
	mov rdi,rax
	mov rcx,rbx
	shl rcx,1
	xor eax,eax
	rep stosq
	xor r15d,r15d
.Linit_hash_loop:
	cmp r15,qword ptr [r12+BP_COUNT]
	jae .Linit_types
	mov rdi,r12
	mov rsi,r15
	call .Lbp_insert_token
	inc r15
	jmp .Linit_hash_loop
.Linit_types:
	mov rdi,r12
	lea rsi,[rip+.Lbp_types]
	call .Lbp_meta
	test rax,rax
	js .Linit_special_alloc
	cmp eax,9
	jne .Linit_bad
	cmp r8d,5
	jne .Linit_bad
	cmp rdx,qword ptr [r12+BP_COUNT]
	jne .Linit_bad
	mov qword ptr [r12+BP_TYPES],rcx
.Linit_special_alloc:
	mov rdi,qword ptr [r12+BP_COUNT]
	shl rdi,2
	call heap_alloc
	test rax,rax
	js .Linit_fail
	mov qword ptr [r12+BP_SPECIAL],rax
	mov rbx,qword ptr [r12+BP_TYPES]
	test rbx,rbx
	jz .Linit_bytes
	xor r15d,r15d
	xor ecx,ecx
.Linit_special_loop:
	cmp r15,qword ptr [r12+BP_COUNT]
	jae .Linit_special_done
	mov edx,dword ptr [rbx+r15*4]
	cmp edx,3
	je .Linit_special_add
	cmp edx,4
	jne .Linit_special_next
.Linit_special_add:
	mov dword ptr [rax+rcx*4],r15d
	inc rcx
.Linit_special_next:
	inc r15
	jmp .Linit_special_loop
.Linit_special_done:
	mov qword ptr [r12+BP_NSPECIAL],rcx
.Linit_bytes:
	xor r15d,r15d
	mov r14d,256
.Linit_byte_loop:
	cmp r15d,256
	jae .Linit_merges
	mov eax,r15d
	cmp eax,33
	jb .Linit_byte_map
	cmp eax,126
	jbe .Linit_byte_cp
	cmp eax,161
	jb .Linit_byte_map
	cmp eax,172
	jbe .Linit_byte_cp
	cmp eax,174
	jae .Linit_byte_cp
.Linit_byte_map:
	mov eax,r14d
	inc r14d
.Linit_byte_cp:
	mov rdi,rsp
	call .Lbp_emit_utf8
	mov rdi,r12
	mov rsi,rsp
	mov rdx,rax
	call .Lbp_lookup
	test rax,rax
	js .Linit_bad
	mov dword ptr [r12+r15*4+BP_BYTES],eax
	inc r15d
	jmp .Linit_byte_loop
.Linit_merges:
	mov rdi,r12
	lea rsi,[rip+.Lbp_merges]
	call .Lbp_meta
	cmp eax,9
	jne .Linit_bad
	cmp r8d,8
	jne .Linit_bad
	mov qword ptr [r12+BP_MERGES],rcx
	mov qword ptr [r12+BP_NMERGES],rdx
	mov rdi,rdx
	shl rdi,1
	call .Lbp_capacity
	test rax,rax
	jz .Linit_bad
	mov rbx,rax
	dec rax
	mov qword ptr [r12+BP_MMASK],rax
	mov rdi,rbx
	shl rdi,4
	call heap_alloc
	test rax,rax
	js .Linit_fail
	mov qword ptr [r12+BP_MHASH],rax
	mov rdi,rax
	mov rcx,rbx
	shl rcx,1
	xor eax,eax
	rep stosq
	mov rdi,qword ptr [r12+BP_MAXLEN]
	call heap_alloc
	test rax,rax
	js .Linit_fail
	mov qword ptr [r12+BP_SCRATCH],rax
	mov r13,qword ptr [r12+BP_MERGES]
	xor r15d,r15d
.Linit_merge_loop:
	cmp r15,qword ptr [r12+BP_NMERGES]
	jae .Linit_flags
	mov rbx,qword ptr [r13]
	lea r14,[r13+8]
	lea r13,[r14+rbx]
	xor ecx,ecx
.Linit_merge_space:
	cmp rcx,rbx
	jae .Linit_bad
	cmp byte ptr [r14+rcx],32
	je .Linit_merge_parts
	inc rcx
	jmp .Linit_merge_space
.Linit_merge_parts:
	mov qword ptr [rsp+8],rcx
	mov rdi,r12
	mov rsi,r14
	mov rdx,rcx
	call .Lbp_lookup
	test rax,rax
	js .Linit_bad
	mov dword ptr [rsp+16],eax
	mov rcx,qword ptr [rsp+8]
	mov rdi,r12
	lea rsi,[r14+rcx+1]
	mov rdx,rbx
	sub rdx,rcx
	dec rdx
	call .Lbp_lookup
	test rax,rax
	js .Linit_bad
	mov dword ptr [rsp+20],eax
	mov rdx,rbx
	dec rdx
	cmp rdx,qword ptr [r12+BP_MAXLEN]
	ja .Linit_bad
	mov rdi,qword ptr [r12+BP_SCRATCH]
	mov rsi,r14
	mov rcx,qword ptr [rsp+8]
	rep movsb
	inc rsi
	mov rcx,rbx
	sub rcx,qword ptr [rsp+8]
	dec rcx
	rep movsb
	mov rdi,r12
	mov rsi,qword ptr [r12+BP_SCRATCH]
	mov rdx,rbx
	dec rdx
	call .Lbp_lookup
	test rax,rax
	js .Linit_bad
	mov rcx,qword ptr [r12+BP_TYPES]
	test rcx,rcx
	jz .Linit_merge_put
	mov edx,dword ptr [rcx+rax*4]
	cmp edx,3
	je .Linit_merge_next
	cmp edx,4
	je .Linit_merge_next
.Linit_merge_put:
	mov ecx,eax
	mov rdi,r12
	mov esi,dword ptr [rsp+16]
	mov edx,dword ptr [rsp+20]
	lea r8d,[r15d+1]
	call .Lbp_merge_insert
.Linit_merge_next:
	inc r15
	jmp .Linit_merge_loop
.Linit_flags:
	mov rdi,r12
	lea rsi,[rip+.Lbp_abos]
	call .Lbp_flag
	test rax,rax
	js .Linit_fail
	mov dword ptr [r12+BP_FLAGS],eax
.Linit_eosflag:
	mov rdi,r12
	lea rsi,[rip+.Lbp_aeos]
	call .Lbp_flag
	test rax,rax
	js .Linit_fail
	shl eax,1
	or dword ptr [r12+BP_FLAGS],eax
.Linit_bosid:
	mov dword ptr [r12+BP_BOS],-1
	mov dword ptr [r12+BP_EOS],-1
	mov rdi,r12
	lea rsi,[rip+.Lbp_bos]
	call .Lbp_special_id
	cmp rax,-2
	je .Linit_bos_missing
	test rax,rax
	js .Linit_fail
	mov dword ptr [r12+BP_BOS],eax
	jmp .Linit_eosid
.Linit_bos_missing:
	test dword ptr [r12+BP_FLAGS],1
	jnz .Linit_bad
.Linit_eosid:
	mov rdi,r12
	lea rsi,[rip+.Lbp_eos]
	call .Lbp_special_id
	cmp rax,-2
	je .Linit_eos_missing
	test rax,rax
	js .Linit_fail
	mov dword ptr [r12+BP_EOS],eax
	jmp .Linit_done
.Linit_eos_missing:
	test dword ptr [r12+BP_FLAGS],2
	jnz .Linit_bad
.Linit_done:
	mov rax,r12
	jmp .Linit_return
.Linit_bad:
	mov rax,-22
.Linit_fail:
	mov rbx,rax
	mov rdi,r12
	call bpe_destroy
	mov rax,rbx
.Linit_return:
	add rsp,48
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.globl bpe_destroy
	.type bpe_destroy,@function
bpe_destroy:
	push rbx
	mov rbx,rdi
	test rbx,rbx
	jz .Ldestroy_done
	mov rdi,qword ptr [rbx+BP_TOKENS]
	call heap_free
	mov rdi,qword ptr [rbx+BP_THASH]
	call heap_free
	mov rdi,qword ptr [rbx+BP_MHASH]
	call heap_free
	mov rdi,qword ptr [rbx+BP_SPECIAL]
	call heap_free
	mov rdi,qword ptr [rbx+BP_SCRATCH]
	call heap_free
	mov rdi,rbx
	call heap_free
.Ldestroy_done:
	xor eax,eax
	pop rbx
	ret
	.size bpe_destroy,.-bpe_destroy
.Lbp_emit_utf8:
	cmp eax,128
	jae .Leu_two
	mov byte ptr [rdi],al
	mov eax,1
	ret
.Leu_two:
	cmp eax,2048
	jae .Leu_three
	mov edx,eax
	shr eax,6
	or al,0xc0
	mov byte ptr [rdi],al
	and dl,63
	or dl,0x80
	mov byte ptr [rdi+1],dl
	mov eax,2
	ret
.Leu_three:
	cmp eax,65536
	jae .Leu_four
	mov edx,eax
	shr eax,12
	or al,0xe0
	mov byte ptr [rdi],al
	mov eax,edx
	shr eax,6
	and al,63
	or al,0x80
	mov byte ptr [rdi+1],al
	and dl,63
	or dl,0x80
	mov byte ptr [rdi+2],dl
	mov eax,3
	ret
.Leu_four:
	mov edx,eax
	shr eax,18
	or al,0xf0
	mov byte ptr [rdi],al
	mov eax,edx
	shr eax,12
	and al,63
	or al,0x80
	mov byte ptr [rdi+1],al
	mov eax,edx
	shr eax,6
	and al,63
	or al,0x80
	mov byte ptr [rdi+2],al
	and dl,63
	or dl,0x80
	mov byte ptr [rdi+3],dl
	mov eax,4
	ret
.Lbp_utf8:
	cmp rdi,rsi
	jae .Lu_bad
	movzx eax,byte ptr [rdi]
	cmp eax,128
	jae .Lu_multi
	mov edx,1
	ret
.Lu_multi:
	cmp eax,0xc2
	jb .Lu_bad
	mov r8d,2
	mov r9d,0x80
	cmp eax,0xdf
	jbe .Lu_two
	mov r8d,3
	mov r9d,0x800
	cmp eax,0xef
	jbe .Lu_three
	mov r8d,4
	mov r9d,0x10000
	cmp eax,0xf4
	ja .Lu_bad
	and eax,7
	jmp .Lu_check
.Lu_two:
	and eax,31
	jmp .Lu_check
.Lu_three:
	and eax,15
.Lu_check:
	lea r10,[rdi+r8]
	cmp r10,rsi
	ja .Lu_bad
	mov ecx,1
.Lu_loop:
	cmp ecx,r8d
	jae .Lu_done
	movzx edx,byte ptr [rdi+rcx]
	mov r10d,edx
	and r10d,0xc0
	cmp r10d,0x80
	jne .Lu_bad
	shl eax,6
	and edx,63
	or eax,edx
	inc ecx
	jmp .Lu_loop
.Lu_done:
	cmp eax,r9d
	jb .Lu_bad
	cmp eax,0x10ffff
	ja .Lu_bad
	cmp eax,0xd800
	jb .Lu_ok
	cmp eax,0xdfff
	jbe .Lu_bad
.Lu_ok:
	mov edx,r8d
	ret
.Lu_bad:
	mov rax,-22
	xor edx,edx
	ret
.Lbp_class:
	mov r8d,eax
	xor ecx,ecx
	mov rdx,qword ptr [rip+bpe_unicode_count]
	lea r9,[rip+bpe_unicode_ranges]
.Lcl_loop:
	cmp rcx,rdx
	jae .Lcl_none
	mov rax,rdx
	sub rax,rcx
	shr rax,1
	add rax,rcx
	imul r10,rax,12
	add r10,r9
	cmp r8d,dword ptr [r10]
	jb .Lcl_lower
	cmp r8d,dword ptr [r10+4]
	ja .Lcl_higher
	mov eax,dword ptr [r10+8]
	ret
.Lcl_lower:
	mov rdx,rax
	jmp .Lcl_loop
.Lcl_higher:
	lea rcx,[rax+1]
	jmp .Lcl_loop
.Lcl_none:
	xor eax,eax
	ret
.Lbp_runclass:
	push rbx
	push r12
	push r13
	push r14
	push r15
	mov r12,rdi
	mov r13,rsi
	mov r14d,edx
.Lrun_loop:
	cmp r12,r13
	jae .Lrun_done
	mov rdi,r12
	mov rsi,r13
	call .Lbp_utf8
	test rax,rax
	js .Lrun_return
	mov r15d,edx
	call .Lbp_class
	test r14d,r14d
	jz .Lrun_other
	test eax,r14d
	jz .Lrun_done
	jmp .Lrun_next
.Lrun_other:
	test eax,7
	jnz .Lrun_done
.Lrun_next:
	add r12,r15
	jmp .Lrun_loop
.Lrun_done:
	mov rax,r12
.Lrun_return:
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
.Lbp_word:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp,32
	mov r12,rdi
	mov r13,rsi
	call .Lbp_utf8
	test rax,rax
	js .Lword_return
	mov ebx,eax
	lea r14,[r12+rdx]
	call .Lbp_class
	mov r15d,eax
	cmp ebx,39
	jne .Lword_letter
	lea rax,[r12+2]
	cmp rax,r13
	ja .Lword_letter
	movzx eax,byte ptr [r12+1]
	or al,32
	cmp al,115
	je .Lword_contract_two
	cmp al,116
	je .Lword_contract_two
	cmp al,109
	je .Lword_contract_two
	cmp al,100
	je .Lword_contract_two
	lea rdx,[r12+3]
	cmp rdx,r13
	ja .Lword_letter
	movzx edx,byte ptr [r12+2]
	or dl,32
	cmp al,114
	jne .Lword_ve
	cmp dl,101
	je .Lword_contract_three
.Lword_ve:
	cmp al,118
	jne .Lword_ll
	cmp dl,101
	je .Lword_contract_three
.Lword_ll:
	cmp al,108
	jne .Lword_letter
	cmp dl,108
	je .Lword_contract_three
	jmp .Lword_letter
.Lword_contract_two:
	lea rax,[r12+2]
	jmp .Lword_return
.Lword_contract_three:
	lea rax,[r12+3]
	jmp .Lword_return
.Lword_letter:
	mov rdi,r12
	test r15d,11
	jnz .Lword_letters_run
	mov rdi,r14
.Lword_letters_run:
	mov qword ptr [rsp],rdi
	mov rsi,r13
	mov edx,1
	call .Lbp_runclass
	test rax,rax
	js .Lword_return
	cmp rax,qword ptr [rsp]
	ja .Lword_return
	test r15d,2
	jz .Lword_other
	mov rax,r14
	jmp .Lword_return
.Lword_other:
	mov rdi,r12
	cmp ebx,32
	jne .Lword_other_run
	mov rdi,r14
.Lword_other_run:
	mov qword ptr [rsp],rdi
	mov rsi,r13
	xor edx,edx
	call .Lbp_runclass
	test rax,rax
	js .Lword_return
	cmp rax,qword ptr [rsp]
	jbe .Lword_space
	mov rdi,rax
	mov rsi,r13
	mov edx,8
	call .Lbp_runclass
	jmp .Lword_return
.Lword_space:
	mov rdi,r12
	mov rsi,r13
	mov edx,4
	call .Lbp_runclass
	test rax,rax
	js .Lword_return
	cmp rax,r12
	je .Lword_fallback
	mov qword ptr [rsp+8],rax
	mov r14,r12
	xor ebx,ebx
.Lword_space_scan:
	cmp r14,qword ptr [rsp+8]
	jae .Lword_space_end
	mov qword ptr [rsp+16],r14
	mov rdi,r14
	mov rsi,r13
	call .Lbp_utf8
	test rax,rax
	js .Lword_return
	add r14,rdx
	cmp eax,10
	je .Lword_newline
	cmp eax,13
	jne .Lword_space_scan
.Lword_newline:
	mov rbx,r14
	jmp .Lword_space_scan
.Lword_space_end:
	test rbx,rbx
	jz .Lword_trailing
	mov rax,rbx
	jmp .Lword_return
.Lword_trailing:
	mov rax,qword ptr [rsp+8]
	cmp rax,r13
	je .Lword_return
	mov rax,qword ptr [rsp+16]
	cmp rax,r12
	jne .Lword_return
	mov rax,qword ptr [rsp+8]
	jmp .Lword_return
.Lword_fallback:
	mov rdi,r12
	mov rsi,r13
	call .Lbp_utf8
	test rax,rax
	js .Lword_return
	lea rax,[r12+rdx]
.Lword_return:
	add rsp,32
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
.Lbp_special:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp,24
	mov r12,rdi
	mov r13,rsi
	mov r14,rdx
	xor r15d,r15d
	mov qword ptr [rsp],-1
	mov qword ptr [rsp+8],0
.Lspecial_loop:
	mov rbx,qword ptr [rsp+8]
	cmp rbx,qword ptr [r12+BP_NSPECIAL]
	jae .Lspecial_done
	mov rax,qword ptr [r12+BP_SPECIAL]
	mov eax,dword ptr [rax+rbx*4]
	mov dword ptr [rsp+16],eax
	shl rax,4
	add rax,qword ptr [r12+BP_TOKENS]
	mov rdx,qword ptr [rax+8]
	test rdx,rdx
	jz .Lspecial_next
	cmp rdx,r15
	jb .Lspecial_next
	mov rcx,r14
	sub rcx,r13
	cmp rdx,rcx
	ja .Lspecial_next
	mov rbx,rdx
	mov rdi,qword ptr [rax]
	mov rsi,r13
	call .Lbp_equal
	test eax,eax
	jz .Lspecial_next
	cmp rbx,r15
	ja .Lspecial_take
	mov eax,dword ptr [rsp+16]
	cmp eax,dword ptr [rsp]
	jae .Lspecial_next
.Lspecial_take:
	mov r15,rbx
	mov eax,dword ptr [rsp+16]
	mov qword ptr [rsp],rax
.Lspecial_next:
	inc qword ptr [rsp+8]
	jmp .Lspecial_loop
.Lspecial_done:
	mov rax,qword ptr [rsp]
	mov rdx,r15
	add rsp,24
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
.Lbp_word_emit:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp,32
	mov r12,rdi
	mov rbx,rsi
	mov r13,r8
	mov r14,rcx
	sub r14,rdx
	xor ecx,ecx
.Lwe_bytes:
	cmp rcx,r14
	jae .Lwe_merge
	movzx eax,byte ptr [rdx+rcx]
	mov eax,dword ptr [r12+rax*4+BP_BYTES]
	mov dword ptr [r13+rcx*4],eax
	inc rcx
	jmp .Lwe_bytes
.Lwe_merge:
	cmp r14,2
	jb .Lwe_output
	mov dword ptr [rsp],-1
	xor r15d,r15d
.Lwe_scan:
	lea rax,[r15+1]
	cmp rax,r14
	jae .Lwe_best
	mov rdi,r12
	mov esi,dword ptr [r13+r15*4]
	mov edx,dword ptr [r13+r15*4+4]
	call .Lbp_merge_find
	test eax,eax
	jz .Lwe_next
	cmp eax,dword ptr [rsp]
	jae .Lwe_next
	mov dword ptr [rsp],eax
	mov qword ptr [rsp+8],r15
	mov dword ptr [rsp+16],edx
.Lwe_next:
	inc r15
	jmp .Lwe_scan
.Lwe_best:
	cmp dword ptr [rsp],-1
	je .Lwe_output
	mov rax,qword ptr [rsp+8]
	mov edx,dword ptr [rsp+16]
	mov dword ptr [r13+rax*4],edx
	lea rdi,[r13+rax*4+4]
	lea rsi,[r13+rax*4+8]
	mov rcx,r14
	sub rcx,rax
	sub rcx,2
	rep movsd
	dec r14
	jmp .Lwe_merge
.Lwe_output:
	mov rdi,rbx
	mov rsi,r13
	mov rcx,r14
	rep movsd
	mov rax,r14
	add rsp,32
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.globl bpe_encode
	.type bpe_encode,@function
bpe_encode:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp,48
	xor r14d,r14d
	mov qword ptr [rsp],0
	mov rbx,rdi
	mov r12,rsi
	mov r13,rsi
	add r13,rdx
	jc .Lencode_bad
	mov qword ptr [rsp+24],rdx
	lea rdi,[rdx+2]
	shl rdi,2
	jc .Lencode_bad
	call heap_alloc
	test rax,rax
	js .Lencode_fail
	mov r14,rax
	mov rdi,qword ptr [rsp+24]
	shl rdi,2
	call heap_alloc
	test rax,rax
	js .Lencode_fail
	mov qword ptr [rsp],rax
	xor r15d,r15d
	test dword ptr [rbx+BP_FLAGS],1
	jz .Lencode_loop
	mov eax,dword ptr [rbx+BP_BOS]
	mov dword ptr [r14],eax
	inc r15
.Lencode_loop:
	cmp r12,r13
	jae .Lencode_end
	mov rdi,rbx
	mov rsi,r12
	mov rdx,r13
	call .Lbp_special
	test rax,rax
	js .Lencode_plain_find
	mov dword ptr [r14+r15*4],eax
	inc r15
	add r12,rdx
	jmp .Lencode_loop
.Lencode_plain_find:
	mov qword ptr [rsp+8],r12
.Lencode_seek:
	mov rdi,qword ptr [rsp+8]
	mov rsi,r13
	call .Lbp_utf8
	test rax,rax
	js .Lencode_fail
	add qword ptr [rsp+8],rdx
	mov rsi,qword ptr [rsp+8]
	cmp rsi,r13
	jae .Lencode_words
	mov rdi,rbx
	mov rdx,r13
	call .Lbp_special
	test rax,rax
	js .Lencode_seek
.Lencode_words:
	cmp r12,qword ptr [rsp+8]
	jae .Lencode_loop
	mov rdi,r12
	mov rsi,qword ptr [rsp+8]
	call .Lbp_word
	test rax,rax
	js .Lencode_fail
	mov qword ptr [rsp+16],rax
	mov rdi,rbx
	lea rsi,[r14+r15*4]
	mov rdx,r12
	mov rcx,rax
	mov r8,qword ptr [rsp]
	call .Lbp_word_emit
	add r15,rax
	mov r12,qword ptr [rsp+16]
	jmp .Lencode_words
.Lencode_end:
	test dword ptr [rbx+BP_FLAGS],2
	jz .Lencode_done
	mov eax,dword ptr [rbx+BP_EOS]
	mov dword ptr [r14+r15*4],eax
	inc r15
.Lencode_done:
	mov rdi,qword ptr [rsp]
	call heap_free
	mov rax,r14
	mov rdx,r15
	jmp .Lencode_return
.Lencode_bad:
	mov rax,-22
.Lencode_fail:
	mov r13,rax
	mov rdi,qword ptr [rsp]
	call heap_free
	mov rdi,r14
	call heap_free
	mov rax,r13
.Lencode_return:
	add rsp,48
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size bpe_encode,.-bpe_encode
	.globl bpe_decode
	.type bpe_decode,@function
bpe_decode:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp,48
	xor r15d,r15d
	mov r12,rdi
	mov r13,rsi
	mov r14,rdx
	xor ecx,ecx
	xor edi,edi
.Ldecode_size:
	cmp rcx,r14
	jae .Ldecode_alloc
	mov eax,dword ptr [r13+rcx*4]
	cmp rax,qword ptr [r12+BP_COUNT]
	jae .Ldecode_bad
	shl rax,4
	add rax,qword ptr [r12+BP_TOKENS]
	add rdi,qword ptr [rax+8]
	jc .Ldecode_bad
	inc rcx
	jmp .Ldecode_size
.Ldecode_alloc:
	call heap_alloc
	test rax,rax
	js .Ldecode_fail
	mov r15,rax
	mov rbx,rax
	mov qword ptr [rsp+16],0
.Ldecode_token:
	mov rcx,qword ptr [rsp+16]
	cmp rcx,r14
	jae .Ldecode_done
	mov eax,dword ptr [r13+rcx*4]
	shl rax,4
	add rax,qword ptr [r12+BP_TOKENS]
	mov rsi,qword ptr [rax]
	mov rcx,qword ptr [rax+8]
	lea rdx,[rsi+rcx]
	mov qword ptr [rsp],rsi
	mov qword ptr [rsp+8],rdx
.Ldecode_char:
	mov rdi,qword ptr [rsp]
	mov rsi,qword ptr [rsp+8]
	cmp rdi,rsi
	jae .Ldecode_next_token
	call .Lbp_utf8
	test rax,rax
	js .Ldecode_fail
	mov qword ptr [rsp+24],rdx
	cmp eax,33
	jb .Ldecode_literal
	cmp eax,126
	jbe .Ldecode_byte
	cmp eax,161
	jb .Ldecode_extended
	cmp eax,172
	jbe .Ldecode_byte
	cmp eax,174
	jb .Ldecode_extended
	cmp eax,255
	jbe .Ldecode_byte
.Ldecode_extended:
	cmp eax,256
	jb .Ldecode_literal
	cmp eax,323
	ja .Ldecode_literal
	sub eax,256
	cmp eax,32
	jbe .Ldecode_byte
	cmp eax,33
	je .Ldecode_del
	cmp eax,67
	je .Ldecode_soft
	add eax,94
	jmp .Ldecode_byte
.Ldecode_del:
	mov eax,127
	jmp .Ldecode_byte
.Ldecode_soft:
	mov eax,173
.Ldecode_byte:
	mov byte ptr [rbx],al
	inc rbx
	add qword ptr [rsp],rdx
	jmp .Ldecode_char
.Ldecode_literal:
	mov rdi,rbx
	mov rsi,qword ptr [rsp]
	mov rcx,qword ptr [rsp+24]
	rep movsb
	mov rbx,rdi
	add qword ptr [rsp],rdx
	jmp .Ldecode_char
.Ldecode_next_token:
	inc qword ptr [rsp+16]
	jmp .Ldecode_token
.Ldecode_done:
	mov rax,r15
	mov rdx,rbx
	sub rdx,r15
	jmp .Ldecode_return
.Ldecode_bad:
	mov rax,-22
.Ldecode_fail:
	mov r12,rax
	mov rdi,r15
	call heap_free
	mov rax,r12
.Ldecode_return:
	add rsp,48
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size bpe_decode,.-bpe_decode
	.section .rodata
.Lbp_ids_prefix: .asciz "ids=["
.Lbp_comma: .asciz ","
.Lbp_ids_end: .asciz "]\n"
.Lbp_round_yes: .asciz "roundtrip=1\n"
.Lbp_round_no: .asciz "roundtrip=0\n"
.Lbp_usage: .asciz "usage: recipe tokenize MODEL TEXT [BYTES]\n"
.Lbp_error: .asciz "tokenize: invalid model or UTF-8 input\n"
	.text
.Lbp_decimal:
	xor eax,eax
.Ldec_loop:
	movzx edx,byte ptr [rdi]
	test edx,edx
	jz .Ldec_done
	sub edx,48
	cmp edx,9
	ja .Ldec_bad
	imul rax,rax,10
	jo .Ldec_bad
	add rax,rdx
	jc .Ldec_bad
	inc rdi
	jmp .Ldec_loop
.Ldec_done:
	ret
.Ldec_bad:
	mov rax,-22
	ret
	.globl bpe_main
	.type bpe_main,@function
bpe_main:
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp,48
	mov qword ptr [rsp],rdi
	mov qword ptr [rsp+8],rsi
	cmp rsi,2
	jb .Lcli_usage
	mov rdi,qword ptr [rdi]
	call file_map
	test rax,rax
	js .Lcli_error
	mov r12,rax
	mov r13,rdx
	mov rdi,rax
	mov rsi,rdx
	call bpe_init
	test rax,rax
	js .Lcli_error
	mov r14,rax
	mov rdi,qword ptr [rsp]
	mov rdi,qword ptr [rdi+8]
	call file_map
	test rax,rax
	js .Lcli_error
	mov r15,rax
	mov rbx,rdx
	cmp qword ptr [rsp+8],3
	jb .Lcli_encode
	mov rdi,qword ptr [rsp]
	mov rdi,qword ptr [rdi+16]
	call .Lbp_decimal
	test rax,rax
	js .Lcli_error
	cmp rax,rbx
	ja .Lcli_error
	mov rbx,rax
.Lcli_encode:
	mov rdi,r14
	mov rsi,r15
	mov rdx,rbx
	call bpe_encode
	test rax,rax
	js .Lcli_error
	mov qword ptr [rsp+16],rax
	mov qword ptr [rsp+24],rdx
	lea rdi,[rip+.Lbp_ids_prefix]
	call fmt_str
	mov qword ptr [rsp+32],0
.Lcli_ids:
	mov rcx,qword ptr [rsp+32]
	cmp rcx,qword ptr [rsp+24]
	jae .Lcli_ids_done
	test rcx,rcx
	jz .Lcli_id_number
	lea rdi,[rip+.Lbp_comma]
	call fmt_str
.Lcli_id_number:
	mov rax,qword ptr [rsp+16]
	mov rcx,qword ptr [rsp+32]
	mov edi,dword ptr [rax+rcx*4]
	call fmt_u64
	inc qword ptr [rsp+32]
	jmp .Lcli_ids
.Lcli_ids_done:
	lea rdi,[rip+.Lbp_ids_end]
	call fmt_str
	mov rdi,r14
	mov rsi,qword ptr [rsp+16]
	mov rdx,qword ptr [rsp+24]
	call bpe_decode
	test rax,rax
	js .Lcli_error
	cmp rdx,rbx
	jne .Lcli_round_bad
	mov rdi,rax
	mov rsi,r15
	call .Lbp_equal
	test eax,eax
	jz .Lcli_round_bad
	lea rdi,[rip+.Lbp_round_yes]
	call fmt_str
	xor eax,eax
	jmp .Lcli_return
.Lcli_round_bad:
	lea rdi,[rip+.Lbp_round_no]
	call fmt_str
	mov eax,1
	jmp .Lcli_return
.Lcli_usage:
	lea rdi,[rip+.Lbp_usage]
	call fmt_str
	mov eax,2
	jmp .Lcli_return
.Lcli_error:
	lea rdi,[rip+.Lbp_error]
	call fmt_str
	mov eax,1
.Lcli_return:
	add rsp,48
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	ret
	.size bpe_main,.-bpe_main
	.section .note.GNU-stack,"",@progbits
