	.intel_syntax noprefix
	.include "tests/test.inc"
	.include "src/placement.inc"
	.section .rodata
.Lstart: .asciz "start completion worker"
.Lbusy: .asciz "busy die refuses event reuse"
.Lwait: .asciz "blocking completion"
.Lhop: .asciz "staged layer hop"
.Lpeer: .asciz "peer tensor exchange"
.Lbytes: .asciz "exchanged bytes"
.Lworker: .asciz "one completion worker per die"
.Lstop: .asciz "join and event cleanup"
.Lerror: .asciz "driver failure survives completion"
.Lmatvec: .asciz "tensor row partition and ordered matvec"
.Lpass: .asciz "placement CPU fixture: layer hop, peer exchange, per-die event workers, and failures passed"
	.data
.Linput: .long 0x3f800000,0xbf800000,0x40000000,0xc0000000
.Lweights0: .float 3.0,-1.0
.Lweights1: .float 2.0,6.0
.Lexpected: .float 4.0,-4.0
	.bss
	.balign 8
.Ldies: .zero PD_SIZE*2
.Lbuffer: .zero 16
.Lstaging: .zero 16
.Lpeer_buffer: .zero 16
.Lslices: .zero PS_SIZE*2
.Lslice_input: .zero 16
.Lslice_output: .zero 16
.Loutput: .zero 16
.Lerror_code: .zero 4
.Lmanual: .zero 4
.Lno_peer: .zero 4
.Llaunch_error: .zero 4
.Lrecord_error: .zero 4
	.globl cu
cu: .zero F_CU_TABLE_BYTES
	.text
	.globl main
main:
	push rbx
	push r12
	sub rsp, 8
	lea rax, [rip + .Lctx]
	mov [rip + cu + F_CU_CTX_SET], rax
	mov [rip + cu + F_CU_ENABLE_PEER], rax
	lea rax, [rip + .Lstream_sync]
	mov [rip + cu + F_CU_STREAM_SYNC], rax
	lea rax, [rip + .Ldevice]
	mov [rip + cu + F_CU_CTX_DEVICE], rax
	lea rax, [rip + .Lcan_peer]
	mov [rip + cu + F_CU_CAN_PEER], rax
	lea rax, [rip + .Lcreate]
	mov [rip + cu + F_CU_EVENT_CREATE], rax
	lea rax, [rip + .Lrecord]
	mov [rip + cu + F_CU_EVENT_RECORD], rax
	lea rax, [rip + .Lsync]
	mov [rip + cu + F_CU_EVENT_SYNC], rax
	lea rax, [rip + .Lfree]
	mov [rip + cu + F_CU_EVENT_FREE], rax
	lea rax, [rip + .Lcopy]
	mov [rip + cu + F_CU_DTOH], rax
	mov [rip + cu + F_CU_HTOD], rax
	mov [rip + cu + F_CU_DTOD_ASYNC], rax
	lea rax, [rip + .Llaunch]
	mov [rip + cu + F_CU_LAUNCH], rax
	lea rbx, [rip + .Ldies]
	mov rdi, rbx
	mov esi, 1
	xor edx, edx
	call qplace_die_start
	ZERO .Lstart
	lea r12, [rbx + PD_SIZE]
	mov rdi, r12
	mov esi, 2
	xor edx, edx
	call qplace_die_start
	ZERO .Lstart
	mov rdi, rbx
	mov esi, 1
	xor edx, edx
	call qplace_die_start
	movsxd rax, eax
	EXPECT -16, .Lbusy
	mov dword ptr [rip + .Lmanual], 1
	mov rdi, rbx
	call qplace_record
	ZERO .Lwait
	mov rdi, rbx
	call qplace_record
	movsxd rax, eax
	EXPECT -16, .Lbusy
	mov rdi, [rbx + PD_EVENT]
	call .Lrelease
	mov rdi, rbx
	call qplace_wait
	ZERO .Lwait
	mov dword ptr [rip + .Lmanual], 0
	mov rdi, r12
	lea rsi, [rip + .Lbuffer]
	mov rdx, rbx
	lea rcx, [rip + .Linput]
	mov r8d, 16
	lea r9, [rip + .Lstaging]
	call qplace_hop
	ZERO .Lhop
	mov rdi, r12
	call qplace_wait
	ZERO .Lwait
	lea rdi, [rip + .Lbuffer]
	lea rsi, [rip + .Linput]
	mov edx, 16
	call memcmp@PLT
	ZERO .Lbytes
	mov rdi, rbx
	lea rsi, [rip + .Lpeer_buffer]
	mov rdx, r12
	lea rcx, [rip + .Lbuffer]
	mov r8d, 16
	call qplace_peer
	ZERO .Lpeer
	mov rdi, rbx
	call qplace_wait
	ZERO .Lwait
	lea rdi, [rip + .Lpeer_buffer]
	lea rsi, [rip + .Linput]
	mov edx, 16
	call memcmp@PLT
	ZERO .Lbytes
	mov rax, [rbx + PD_EVENT]
	mov rax, [rax + 8]
	mov rdx, [r12 + PD_EVENT]
	cmp rax, [rdx + 8]
	setne al
	movzx eax, al
	EXPECT 1, .Lworker
	mov rax, [rbx + PD_EVENT]
	mov eax, [rax + 16]
	EXPECT 2, .Lworker
	mov rax, [r12 + PD_EVENT]
	mov eax, [rax + 16]
	EXPECT 1, .Lworker
	lea rax, [rip + .Lslices]
	mov [rax + PS_DIE], rbx
	mov [rax + PS_SIZE + PS_DIE], r12
	lea rdx, [rip + .Lweights0]
	mov [rax + PS_WEIGHTS], rdx
	lea rdx, [rip + .Lweights1]
	mov [rax + PS_SIZE + PS_WEIGHTS], rdx
	lea rdx, [rip + .Lbuffer]
	mov [rax + PS_INPUT], rdx
	lea rdx, [rip + .Lslice_input]
	mov [rax + PS_SIZE + PS_INPUT], rdx
	lea rdx, [rip + .Lpeer_buffer]
	mov [rax + PS_OUTPUT], rdx
	lea rdx, [rip + .Lslice_output]
	mov [rax + PS_SIZE + PS_OUTPUT], rdx
	mov qword ptr [rax + PS_FUNCTION], 1
	mov qword ptr [rax + PS_SIZE + PS_FUNCTION], 1
	mov dword ptr [rax + PS_ROWS], 1
	mov dword ptr [rax + PS_SIZE + PS_ROWS], 1
	mov dword ptr [rax + PS_SIZE + PS_FIRST], 1
	mov dword ptr [rax + PS_COLS], 2
	mov dword ptr [rax + PS_SIZE + PS_COLS], 2
	mov dword ptr [rax + PS_THREADS], 256
	mov dword ptr [rax + PS_SIZE + PS_THREADS], 256
	mov dword ptr [rax + PS_GRID], 1
	mov dword ptr [rax + PS_SIZE + PS_GRID], 1
	mov rdi, rax
	mov esi, 2
	mov rdx, rbx
	lea rcx, [rip + .Linput]
	lea r8, [rip + .Loutput]
	call qplace_matvec
	ZERO .Lmatvec
	lea rdi, [rip + .Loutput]
	lea rsi, [rip + .Lexpected]
	mov edx, 8
	call memcmp@PLT
	ZERO .Lmatvec
	mov dword ptr [rip + .Lno_peer], 1
	lea rdi, [rip + .Lslices]
	mov esi, 2
	mov rdx, rbx
	lea rcx, [rip + .Linput]
	lea r8, [rip + .Loutput]
	call qplace_matvec
	movsxd rax, eax
	EXPECT -95, .Lpeer
	mov dword ptr [rip + .Lno_peer], 0
	mov dword ptr [rip + .Llaunch_error], 17
	lea rdi, [rip + .Lslices]
	mov esi, 2
	mov rdx, rbx
	lea rcx, [rip + .Linput]
	lea r8, [rip + .Loutput]
	call qplace_matvec
	EXPECT 17, .Lerror
	mov dword ptr [rip + .Llaunch_error], 0
	# A gap in row coverage must fail before any exchange or kernel.
	lea rdi, [rip + .Lslices]
	mov dword ptr [rdi + PS_SIZE + PS_FIRST], 2
	mov esi, 2
	mov rdx, rbx
	lea rcx, [rip + .Linput]
	lea r8, [rip + .Loutput]
	call qplace_matvec
	movsxd rax, eax
	EXPECT -22, .Lmatvec
	mov dword ptr [rip + .Lerror_code], 19
	mov rdi, r12
	call qplace_record
	ZERO .Lwait
	mov rdi, r12
	call qplace_wait
	EXPECT 19, .Lerror
	mov rdi, r12
	call qplace_record
	EXPECT 19, .Lerror
	mov rdi, r12
	call qplace_die_stop
	EXPECT 19, .Lerror
	mov rdi, rbx
	call qplace_die_stop
	ZERO .Lstop
	mov eax, [r12 + PD_STARTED]
	ZERO .Lstop
	mov rdi, r12
	call qplace_die_stop
	ZERO .Lstop
	# Failed event recording drains its stream and makes the error sticky.
	mov rdi, r12
	mov esi, 2
	xor edx, edx
	call qplace_die_start
	ZERO .Lstart
	mov dword ptr [rip + .Lrecord_error], 23
	mov rdi, r12
	call qplace_record
	EXPECT 23, .Lerror
	mov rdi, r12
	call qplace_wait
	EXPECT 23, .Lerror
	mov rdi, r12
	call qplace_die_stop
	EXPECT 23, .Lerror
	lea rdi, [rip + .Lpass]
	call puts@PLT
	xor eax, eax
	add rsp, 8
	pop r12
	pop rbx
	ret
.Lctx:
	xor eax, eax
	ret
.Lstream_sync:
	xor eax, eax
	ret
.Ldevice:
	mov dword ptr [rdi], 0
	xor eax, eax
	ret
.Lcan_peer:
	mov eax, [rip + .Lno_peer]
	xor eax, 1
	mov [rdi], eax
	xor eax, eax
	ret
.Lcreate:
	push rbx
	mov rbx, rdi
	cmp esi, 3
	jne .Ldriver_bad
	mov edi, 1
	mov esi, 24
	call calloc@PLT
	mov [rbx], rax
	xor eax, eax
	pop rbx
	ret
.Ldriver_bad:
	mov eax, -22
	pop rbx
	ret
.Lfree:
	sub rsp, 8
	call free@PLT
	xor eax, eax
	add rsp, 8
	ret
.Lrecord:
	mov eax, [rip + .Lrecord_error]
	test eax, eax
	jnz .Lrecord_done
	mov eax, [rip + .Lmanual]
	xor eax, 1
	mov [rdi], eax
	xor eax, eax
.Lrecord_done:
	ret
.Lrelease:
	mov dword ptr [rdi], 1
	mov eax, 202
	mov esi, 129
	mov edx, 1
	xor r10d, r10d
	syscall
	ret
.Lsync:
	push rbx
	mov rbx, rdi
	call pthread_self@PLT
	cmp qword ptr [rbx + 8], 0
	je .Lsync_owner
	cmp rax, [rbx + 8]
	jne .Lsync_bad
.Lsync_owner:
	mov [rbx + 8], rax
	inc dword ptr [rbx + 16]
.Lsync_condition:
	cmp dword ptr [rbx], 1
	je .Lsync_done
	mov rdi, rbx
	mov eax, 202
	mov esi, 128
	xor edx, edx
	xor r10d, r10d
	syscall
	jmp .Lsync_condition
.Lsync_done:
	mov eax, [rip + .Lerror_code]
	pop rbx
	ret
.Lsync_bad:
	mov eax, -71
	pop rbx
	ret
.Lcopy:
	sub rsp, 8
	call memcpy@PLT
	xor eax, eax
	add rsp, 8
	ret
# Offline driver fixture executes the five-parameter matvec ABI on CPU.
.Llaunch:
	mov eax, [rip + .Llaunch_error]
	test eax, eax
	jnz .Llaunch_return
	push rbx
	push r12
	push r13
	mov rax, [rsp + 56]
	mov rdx, [rax]
	mov r10, [rdx]
	mov rdx, [rax + 8]
	mov r11, [rdx]
	mov rdx, [rax + 16]
	mov rbx, [rdx]
	mov rdx, [rax + 24]
	mov r12d, [rdx]
	mov rdx, [rax + 32]
	mov r13d, [rdx]
	xor r8d, r8d
.Ldot_row:
	pxor xmm0, xmm0
	xor ecx, ecx
.Ldot_column:
	movss xmm1, [r10 + rcx*4]
	mulss xmm1, [r11 + rcx*4]
	addss xmm0, xmm1
	inc ecx
	cmp ecx, r13d
	jb .Ldot_column
	movss [rbx + r8*4], xmm0
	lea r10, [r10 + r13*4]
	inc r8d
	cmp r8d, r12d
	jb .Ldot_row
	xor eax, eax
	pop r13
	pop r12
	pop rbx
.Llaunch_return:
	ret
	.section .note.GNU-stack,"",@progbits
