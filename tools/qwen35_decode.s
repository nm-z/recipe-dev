	.intel_syntax noprefix
	.include "src/qwen35_run.inc"
	.section .rodata
.Lrelease_key: .asciz "RECIPE_QWEN35_HARDWARE_RELEASED"
.Lorder_key: .asciz "CUDA_DEVICE_ORDER"
.Lvisible_key: .asciz "CUDA_VISIBLE_DEVICES"
.Lorder: .asciz "PCI_BUS_ID"
.Llayer: .asciz "layer"
.Ltensor: .asciz "tensor"
.Llock0: .asciz "/home/nate/codex/asm-port/nv0.lock"
.Llock4: .asciz "/home/nate/codex/asm-port/nv4.lock"
.Llock_format: .asciz "/home/nate/codex/asm-port/nv%u.lock"
.Lheld: .asciz "qwen35 hardware gate is held"
.Lusage: .asciz "usage: qwen35-decode MODEL layer|tensor ORDINAL_IDS UUID_BYTES PROMPT_IDS EXPECTED_IDS RESERVE_BYTES"
.Lsummary: .asciz "qwen35 status=%d mode=%s position=%u model_tensors=%lu device_matrices=%lu generated_ids=%u\n"
.Lfirst: .asciz "ids=[%u"
.Lnext: .asciz ",%u"
.Lend: .asciz "]"
.Lempty: .asciz "ids=[]"
.Lfailure: .asciz "qwen35 gate status=%ld\n"
.Lcleanup: .asciz "qwen35 cleanup_status=%d\n"
	.bss
	.balign 8
.Lmodel: .zero 8
.Lplan: .zero 8
.Lrun: .zero 8
.Largs: .zero 8
.Lmode: .zero 4
.Lcount: .zero 4
.Lopened: .zero 4
.Llock_count: .zero 4
.Lordinals: .zero 8
.Lprompt: .zero 8
.Lexpected: .zero 8
.Luuid_map: .zero 8
.Luuid_bytes: .zero 8
.Lreserve: .zero 8
.Lcontexts: .zero 16*4
.Ldies: .zero PD_SIZE*4
.Lfences: .zero 8*4
.Llocks: .zero 8*6
.Lactual: .zero 32*4
.Llock_path: .zero 128
	.text
# This prepared checker never treats a saved delivery receipt as a release.
# The coordinator sets the release flag only after the explicit hardware release
# and provides current UUID/ordinal data. It acquires the two canonical locks
# in order and each selected physical-device lock before opening contexts.
	.globl main
main:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 40
	mov r12d, edi
	mov [rip + .Largs], rsi
	lea rdi, [rip + .Lrelease_key]
	call getenv@PLT
	test rax, rax
	jz .Lgate_held
	cmp word ptr [rax], 0x0031
	jne .Lgate_held
	cmp r12d, 8
	jne .Lgate_usage
	lea rdi, [rip + .Lorder_key]
	call getenv@PLT
	test rax, rax
	jz .Lgate_bad
	mov rdi, rax
	lea rsi, [rip + .Lorder]
	call strcmp@PLT
	test eax, eax
	jnz .Lgate_bad
	lea rdi, [rip + .Lvisible_key]
	call getenv@PLT
	test rax, rax
	jnz .Lgate_bad
	mov rax, [rip + .Largs]
	mov rdi, [rax + 16]
	lea rsi, [rip + .Llayer]
	call strcmp@PLT
	test eax, eax
	jz .Lgate_mode_done
	mov rax, [rip + .Largs]
	mov rdi, [rax + 16]
	lea rsi, [rip + .Ltensor]
	call strcmp@PLT
	test eax, eax
	jnz .Lgate_bad
	mov dword ptr [rip + .Lmode], 1
.Lgate_mode_done:
	mov rax, [rip + .Largs]
	mov rdi, [rax + 24]
	call token_ids_load
	test rax, rax
	jnz .Lgate_fail
	mov [rip + .Lordinals], rdx
	cmp rcx, 2
	jb .Lgate_bad
	cmp rcx, 4
	ja .Lgate_bad
	mov [rip + .Lcount], ecx
	xor ebp, ebp
.Lgate_ordinal:
	mov rax, [rip + .Lordinals]
	cmp dword ptr [rax + rbp*4], 4
	jae .Lgate_bad
	xor ecx, ecx
.Lgate_duplicate:
	cmp ecx, ebp
	je .Lgate_ordinal_next
	mov edx, [rax + rcx*4]
	cmp edx, [rax + rbp*4]
	je .Lgate_bad
	inc ecx
	jmp .Lgate_duplicate
.Lgate_ordinal_next:
	inc ebp
	cmp ebp, [rip + .Lcount]
	jb .Lgate_ordinal
	mov rax, [rip + .Largs]
	mov rdi, [rax + 32]
	call file_map
	test rax, rax
	jle .Lgate_fail
	mov [rip + .Luuid_map], rax
	mov [rip + .Luuid_bytes], rdx
	mov eax, [rip + .Lcount]
	shl rax, 4
	cmp rdx, rax
	jne .Lgate_bad
	mov rax, [rip + .Largs]
	mov rdi, [rax + 40]
	call token_ids_load
	test rax, rax
	jnz .Lgate_fail
	mov [rip + .Lprompt], rdx
	cmp rcx, 40
	jne .Lgate_bad
	mov rax, [rip + .Largs]
	mov rdi, [rax + 48]
	call token_ids_load
	test rax, rax
	jnz .Lgate_fail
	mov [rip + .Lexpected], rdx
	cmp rcx, 32
	jne .Lgate_bad
	mov rax, [rip + .Largs]
	mov rdi, [rax + 56]
	movzx eax, byte ptr [rdi]
	sub eax, '0'
	cmp eax, 9
	ja .Lgate_bad
	mov rsi, rsp
	mov edx, 10
	call strtoull@PLT
	test rax, rax
	jz .Lgate_bad
	mov rdx, [rsp]
	cmp byte ptr [rdx], 0
	jne .Lgate_bad
	mov [rip + .Lreserve], rax
	mov rax, [rip + .Largs]
	mov rdi, [rax + 8]
	mov esi, 80
	lea rdx, [rip + .Lmodel]
	call qwen35_prepare
	test rax, rax
	jnz .Lgate_fail
	mov rdi, [rip + .Lmodel]
	call qwen35_accept_model
	test eax, eax
	jnz .Lgate_driver_fail
	mov rdi, [rip + .Lmodel]
	mov esi, [rip + .Lcount]
	mov edx, [rip + .Lmode]
	xor ecx, ecx
	lea r8, [rip + .Lplan]
	call qwen35_plan
	test rax, rax
	jnz .Lgate_fail
	lea rdi, [rip + .Llock0]
	call .Llock
	test rax, rax
	jnz .Lgate_fail
	lea rdi, [rip + .Llock4]
	call .Llock
	test rax, rax
	jnz .Lgate_fail
	xor ebp, ebp
.Lgate_device_lock:
	mov rax, [rip + .Lordinals]
	mov ecx, [rax + rbp*4]
	test ecx, ecx
	jz .Lgate_device_lock_next
	lea rdi, [rip + .Llock_path]
	mov esi, 128
	lea rdx, [rip + .Llock_format]
	xor eax, eax
	call snprintf@PLT
	lea rdi, [rip + .Llock_path]
	call .Llock
	test rax, rax
	jnz .Lgate_fail
.Lgate_device_lock_next:
	inc ebp
	cmp ebp, [rip + .Lcount]
	jb .Lgate_device_lock
	call cuda_load
	test eax, eax
	jnz .Lgate_driver_fail
	xor edi, edi
	call [rip + cu + F_CU_INIT]
	test eax, eax
	jnz .Lgate_driver_fail
	xor ebp, ebp
.Lgate_context:
	mov rax, [rip + .Lordinals]
	mov esi, [rax + rbp*4]
	mov rdi, rsp
	call [rip + cu + F_CU_DEVICE]
	test eax, eax
	jnz .Lgate_driver_fail
	lea rdi, [rsp + 8]
	mov esi, [rsp]
	call [rip + cu + F_CU_UUID]
	test eax, eax
	jnz .Lgate_driver_fail
	lea rdi, [rsp + 8]
	mov rsi, [rip + .Luuid_map]
	mov eax, ebp
	shl eax, 4
	add rsi, rax
	mov edx, 16
	call memcmp@PLT
	test eax, eax
	jnz .Lgate_bad
	lea rdi, [rip + .Lcontexts]
	mov eax, ebp
	shl eax, 4
	add rdi, rax
	mov rax, [rip + .Lordinals]
	mov esi, [rax + rbp*4]
	call cuda_open
	test eax, eax
	jnz .Lgate_driver_fail
	inc dword ptr [rip + .Lopened]
	lea rax, [rip + .Lcontexts]
	mov edx, ebp
	shl edx, 4
	mov rax, [rax + rdx]
	lea r12, [rip + .Ldies]
	imul rdx, rbp, PD_SIZE
	mov [r12 + rdx + PD_CONTEXT], rax
	# Preserve the established nv0 exclusion. Both direct allocations must pass
	# before releasing the prefix or preparing any model weights.
	mov rax, [rip + .Lordinals]
	cmp dword ptr [rax + rbp*4], 0
	jne .Lgate_context_next
	lea rdi, [rsp + 24]
	mov rsi, 6081740800
	call [rip + cu + F_CU_ALLOC]
	test eax, eax
	jnz .Lgate_driver_fail
	lea rdi, [rip + .Lfences]
	lea rdi, [rdi + rbp*8]
	mov rsi, 1782579200
	call [rip + cu + F_CU_ALLOC]
	mov r13d, eax
	mov rdi, [rsp + 24]
	call cuda_free
	test eax, eax
	jnz .Lgate_driver_fail
	mov eax, r13d
	test eax, eax
	jnz .Lgate_driver_fail
.Lgate_context_next:
	inc ebp
	cmp ebp, [rip + .Lcount]
	jb .Lgate_context
	mov rdi, [rip + .Lplan]
	lea rsi, [rip + .Ldies]
	mov rdx, [rip + .Lreserve]
	call qwen35_upload
	test rax, rax
	jnz .Lgate_fail
	mov rdi, [rip + .Lmodel]
	mov rsi, [rip + .Lplan]
	lea rdx, [rip + .Lrun]
	call qwen35_run_open
	test rax, rax
	jnz .Lgate_fail
	mov rdi, [rip + .Lrun]
	mov rsi, [rip + .Lprompt]
	mov edx, 40
	mov rcx, [rip + .Lexpected]
	mov r8d, 32
	lea r9, [rip + .Lactual]
	call qwen35_accept
	mov r14d, eax
	mov [rsp + 32], edx
	mov [rsp], rdx
	mov rax, [rip + .Largs]
	mov rdx, [rax + 16]
	mov rax, [rip + .Lrun]
	mov ecx, [rax + R35_POSITION]
	mov rax, [rip + .Lmodel]
	mov rax, [rax + Q35_MAP]
	mov r8, [rax + 8]
	mov rax, [rip + .Lplan]
	mov r9, [rax + E35_COUNT]
	lea rdi, [rip + .Lsummary]
	mov esi, r14d
	xor eax, eax
	call printf@PLT
	cmp dword ptr [rsp + 32], 0
	je .Lgate_print_empty
	lea rdi, [rip + .Lfirst]
	mov esi, [rip + .Lactual]
	xor eax, eax
	call printf@PLT
	mov ebp, 1
.Lgate_print:
	cmp ebp, [rsp + 32]
	jae .Lgate_print_end
	lea rax, [rip + .Lactual]
	mov esi, [rax + rbp*4]
	lea rdi, [rip + .Lnext]
	xor eax, eax
	call printf@PLT
	inc ebp
	jmp .Lgate_print
.Lgate_print_end:
	lea rdi, [rip + .Lend]
	call puts@PLT
	jmp .Lgate_cleanup
.Lgate_print_empty:
	lea rdi, [rip + .Lempty]
	call puts@PLT
	jmp .Lgate_cleanup
.Lgate_bad:
	mov rax, -22
	jmp .Lgate_fail
.Lgate_driver_fail:
	movsxd rax, eax
.Lgate_fail:
	mov r14d, eax
	mov rsi, rax
	lea rdi, [rip + .Lfailure]
	xor eax, eax
	call printf@PLT
.Lgate_cleanup:
	xor r15d, r15d
	mov rdi, [rip + .Lrun]
	call qwen35_run_close
	mov rdi, [rip + .Lplan]
	call qwen35_unplace
	mov r15d, eax
	xor ebp, ebp
.Lgate_close_context:
	cmp ebp, [rip + .Lopened]
	jae .Lgate_close_model
	lea rax, [rip + .Lcontexts]
	mov edx, ebp
	shl edx, 4
	mov r12, [rax + rdx]
	mov rdi, r12
	call [rip + cu + F_CU_CTX_SET]
	test r15d, r15d
	cmovz r15d, eax
	test eax, eax
	jnz .Lgate_destroy_context
	lea rax, [rip + .Lfences]
	mov rdi, [rax + rbp*8]
	test rdi, rdi
	jz .Lgate_destroy_context
	call cuda_free
	test r15d, r15d
	cmovz r15d, eax
.Lgate_destroy_context:
	mov rdi, r12
	call cuda_close
	test r15d, r15d
	cmovz r15d, eax
	inc ebp
	jmp .Lgate_close_context
.Lgate_close_model:
	mov rdi, [rip + .Lmodel]
	call qwen35_release
	test r15d, r15d
	cmovz r15d, eax
	mov rdi, [rip + .Lprompt]
	call heap_free
	mov rdi, [rip + .Lexpected]
	call heap_free
	mov rdi, [rip + .Lordinals]
	call heap_free
	mov rdi, [rip + .Luuid_map]
	test rdi, rdi
	jz .Lgate_unlock
	mov rsi, [rip + .Luuid_bytes]
	call file_unmap
.Lgate_unlock:
	xor ebp, ebp
.Lgate_close_lock:
	cmp ebp, [rip + .Llock_count]
	jae .Lgate_cleanup_report
	lea rax, [rip + .Llocks]
	mov edi, [rax + rbp*8]
	mov eax, 3
	syscall
	inc ebp
	jmp .Lgate_close_lock
.Lgate_cleanup_report:
	lea rdi, [rip + .Lcleanup]
	mov esi, r15d
	xor eax, eax
	call printf@PLT
	xor eax, eax
	or r14d, r15d
	setne al
	jmp .Lgate_done
.Lgate_held:
	lea rdi, [rip + .Lheld]
	call puts@PLT
	mov eax, 77
	jmp .Lgate_done
.Lgate_usage:
	lea rdi, [rip + .Lusage]
	call puts@PLT
	mov eax, 2
.Lgate_done:
	add rsp, 40
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret
.Llock:
	push rbx
	mov eax, 2
	mov esi, 0x80042
	mov edx, 384
	syscall
	test rax, rax
	js .Llock_done
	mov rbx, rax
	mov eax, [rip + .Llock_count]
	lea rdx, [rip + .Llocks]
	mov [rdx + rax*8], rbx
	inc dword ptr [rip + .Llock_count]
	mov edi, ebx
	mov esi, 6
	mov eax, 73
	syscall
.Llock_done:
	pop rbx
	ret
	.section .note.GNU-stack,"",@progbits
