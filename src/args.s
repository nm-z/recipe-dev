	.intel_syntax noprefix
	.bss
	.balign 8
	.globl recipe_argc, recipe_argv, recipe_envp
recipe_argc:
	.zero 8
recipe_argv:
	.zero 8
recipe_envp:
	.zero 8

	.section .rodata
.Larg_version:
	.asciz "--version"
.Larg_help:
	.asciz "--help"
.Larg_help_short:
	.asciz "-h"
.Larg_gguf:
	.asciz "gguf"
.Larg_elf:
	.asciz "elf"
.Larg_ptx_add:
	.asciz "ptx-add"
.Lusage:
	.asciz "usage: recipe --version | gguf PATH... | elf PATH | ptx-add | cpu MODEL.gguf PROMPT.ids COUNT MODULE.so\n"
.Lelf_error:
	.asciz "recipe: ELF write failed: errno "

	.text
	.globl args_init
	.type args_init, @function
args_init:
	mov rax, qword ptr [rdi]
	mov qword ptr [rip + recipe_argc], rax
	lea rdx, [rdi + 8]
	mov qword ptr [rip + recipe_argv], rdx
	lea rdx, [rdx + rax * 8 + 8]
	mov qword ptr [rip + recipe_envp], rdx
	xor eax, eax
	ret
	.size args_init, . - args_init

	.globl args_get
	.type args_get, @function
args_get:
	cmp rdi, qword ptr [rip + recipe_argc]
	jae .Larg_missing
	mov rax, qword ptr [rip + recipe_argv]
	mov rax, qword ptr [rax + rdi * 8]
	ret
.Larg_missing:
	xor eax, eax
	ret
	.size args_get, . - args_get

	.globl args_env
	.type args_env, @function
args_env:
	mov r8, qword ptr [rip + recipe_envp]
	test r8, r8
	jz .Lenv_missing
.Lenv_next:
	mov r9, qword ptr [r8]
	test r9, r9
	jz .Lenv_missing
	xor ecx, ecx
.Lenv_match:
	movzx edx, byte ptr [rdi + rcx]
	test edx, edx
	jz .Lenv_end_name
	cmp dl, byte ptr [r9 + rcx]
	jne .Lenv_skip
	inc rcx
	jmp .Lenv_match
.Lenv_end_name:
	cmp byte ptr [r9 + rcx], '='
	jne .Lenv_skip
	lea rax, [r9 + rcx + 1]
	ret
.Lenv_skip:
	add r8, 8
	jmp .Lenv_next
.Lenv_missing:
	xor eax, eax
	ret
	.size args_env, . - args_env

	.globl args_equal
	.type args_equal, @function
args_equal:
	xor ecx, ecx
.Lequal_byte:
	movzx eax, byte ptr [rdi + rcx]
	cmp al, byte ptr [rsi + rcx]
	jne .Lequal_false
	test eax, eax
	jz .Lequal_true
	inc rcx
	jmp .Lequal_byte
.Lequal_true:
	mov eax, 1
	ret
.Lequal_false:
	xor eax, eax
	ret
	.size args_equal, . - args_equal

	.globl args_dispatch
	.type args_dispatch, @function
args_dispatch:
	push rbx
	push r12
	push r13
	mov r12, rdi
	mov r13, rsi
	mov edi, 1
	call args_get
	mov rbx, rax
	test rax, rax
	jz .Ldispatch_help
	mov rdi, rbx
	lea rsi, [rip + .Larg_version]
	call args_equal
	test eax, eax
	jnz .Ldispatch_version
	mov rdi, rbx
	lea rsi, [rip + .Larg_help]
	call args_equal
	test eax, eax
	jnz .Ldispatch_help
	mov rdi, rbx
	lea rsi, [rip + .Larg_help_short]
	call args_equal
	test eax, eax
	jnz .Ldispatch_help
	mov rdi, rbx
	lea rsi, [rip + .Larg_gguf]
	call args_equal
	test eax, eax
	jnz .Ldispatch_gguf
	mov rdi, rbx
	lea rsi, [rip + .Larg_elf]
	call args_equal
	test eax, eax
	jnz .Ldispatch_elf
	mov rdi, rbx
	lea rsi, [rip + .Larg_ptx_add]
	call args_equal
	test eax, eax
	jnz .Ldispatch_ptx_add
	jmp .Ldispatch_usage_error
.Ldispatch_version:
	cmp qword ptr [rip + recipe_argc], 2
	jne .Ldispatch_usage_error
	mov rdi, r12
	mov rsi, r13
	call fmt_write
	test rax, rax
	js .Ldispatch_fail
	xor eax, eax
	jmp .Ldispatch_return
.Ldispatch_help:
	lea rdi, [rip + .Lusage]
	call fmt_str
	test rax, rax
	js .Ldispatch_fail
	xor eax, eax
	jmp .Ldispatch_return
.Ldispatch_gguf:
	mov rsi, qword ptr [rip + recipe_argc]
	cmp rsi, 3
	jb .Ldispatch_usage_error
	sub rsi, 2
	mov rdi, qword ptr [rip + recipe_argv]
	add rdi, 16
	call gguf_main
	jmp .Ldispatch_return
.Ldispatch_elf:
	cmp qword ptr [rip + recipe_argc], 3
	jne .Ldispatch_usage_error
	mov edi, 2
	call args_get
	mov rdi, rax
	call elf_write_so
	test rax, rax
	jns .Ldispatch_ok
	mov rbx, rax
	lea rdi, [rip + .Lelf_error]
	call fmt_str
	neg rbx
	mov rdi, rbx
	call fmt_u64
	call fmt_newline
	jmp .Ldispatch_fail
.Ldispatch_ptx_add:
	cmp qword ptr [rip + recipe_argc], 2
	jne .Ldispatch_usage_error
	call cuda_check_add
	test rax, rax
	jnz .Ldispatch_fail
.Ldispatch_ok:
	xor eax, eax
	jmp .Ldispatch_return
.Ldispatch_usage_error:
	lea rdi, [rip + .Lusage]
	call fmt_str
	mov eax, 2
	jmp .Ldispatch_return
.Ldispatch_fail:
	mov eax, 1
.Ldispatch_return:
	pop r13
	pop r12
	pop rbx
	ret
	.size args_dispatch, . - args_dispatch

	.section .note.GNU-stack,"",@progbits
