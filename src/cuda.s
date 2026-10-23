	.intel_syntax noprefix
	.globl cuda_load, cuda_check_add, cuda_check_matvec, cu

	.set CU_INIT, 0
	.set CU_DEVICE_GET, 8
	.set CU_ATTRIBUTE, 16
	.set CU_CTX_CREATE, 24
	.set CU_MODULE_LOAD, 32
	.set CU_GET_FUNCTION, 40
	.set CU_ALLOC, 48
	.set CU_HTOD, 56
	.set CU_DTOH, 64
	.set CU_LAUNCH, 72
	.set CU_SYNC, 80

	.set N, 1048576
	.set BYTES, N * 4

	.section .rodata
libcuda_name:
	.asciz "libcuda.so.1"
cuda_names:
	.asciz "cuInit"
	.asciz "cuDeviceGet"
	.asciz "cuDeviceGetAttribute"
	.asciz "cuCtxCreate_v2"
	.asciz "cuModuleLoadData"
	.asciz "cuModuleGetFunction"
	.asciz "cuMemAlloc_v2"
	.asciz "cuMemcpyHtoD_v2"
	.asciz "cuMemcpyDtoH_v2"
	.asciz "cuLaunchKernel"
	.asciz "cuCtxSynchronize"
	.asciz "cuMemFree_v2"
	.asciz "cuModuleUnload"
	.asciz "cuCtxDestroy_v2"
	.asciz "cuCtxGetDevice"
	.asciz "cuDeviceGetUuid"
	.asciz "cuMemGetInfo_v2"
	.asciz "cuCtxSetCurrent"
	.asciz "cuIpcGetMemHandle"
	.asciz "cuIpcOpenMemHandle"
	.asciz "cuIpcCloseMemHandle"
	.asciz "cuMemHostAlloc"
	.asciz "cuMemHostGetDevicePointer_v2"
	.asciz "cuMemFreeHost"
	.asciz "cuStreamCreate"
	.asciz "cuStreamSynchronize"
	.asciz "cuStreamDestroy_v2"
	.asciz "cuMemsetD8_v2"
	.asciz "cuModuleLoadDataEx"
	.asciz "cuGetErrorName"
	.asciz "cuDeviceCanAccessPeer"
	.asciz "cuCtxEnablePeerAccess"
	.asciz "cuEventCreate"
	.asciz "cuEventRecord"
	.asciz "cuEventSynchronize"
	.asciz "cuEventElapsedTime"
	.asciz "cuDriverGetVersion"
	.asciz "cuDeviceGetCount"
	.asciz "cuMemcpyHtoDAsync_v2"
	.asciz "cuMemcpyDtoHAsync_v2"
	.asciz "cuMemcpyDtoDAsync_v2"
	.asciz "cuFuncGetAttribute"
	.asciz "cuOccupancyMaxActiveBlocksPerMultiprocessor"
	.asciz "cuEventDestroy_v2"
	.byte 0
q8_name:
	.asciz "recipe_matvec_q8_0"
text_q8:
	.asciz "ptx matvec_q8_0 target=sm_"
mv_name:
	.asciz "recipe_matvec_f32"
text_mv:
	.asciz "ptx matvec_f32 target=sm_"
text_rows:
	.asciz " rows="
text_cols:
	.asciz " cols="
kernel_name:
	.asciz "recipe_add"
op_add:
	.asciz "add.f32"
text_target:
	.asciz "ptx add target=sm_"
text_n:
	.asciz " n="
text_mismatches:
	.asciz " mismatches="
text_bytes:
	.asciz " ptx_bytes="
text_error:
	.asciz "cuda error "
text_step:
	.asciz " at step "
text_newline:
	.asciz "\n"

	.bss
	.balign 8
cu:
	.zero 352
cuda_library:
	.zero 8
cuda_sm:
	.zero 4
ptx_text:
	.zero 65536
line:
	.zero 256

	.text
# cuda_load: dlopen libcuda.so.1 and resolve the table cu; returns rax = 0, -1 (dlopen) or -2 (dlsym)
cuda_load:
	push rbx
	push r12
	push r13
	cmp qword ptr [rip + cuda_library], 0
	jne .Lcuda_loaded
	lea rdi, [rip + libcuda_name]
	mov esi, 2
	call dlopen@PLT
	test rax, rax
	jz 3f
	mov rbx, rax
	lea r12, [rip + cuda_names]
	lea r13, [rip + cu]
1:
	cmp byte ptr [r12], 0
	je 2f
	mov rdi, rbx
	mov rsi, r12
	call dlsym@PLT
	test rax, rax
	jz 4f
	mov [r13], rax
	add r13, 8
5:
	inc r12
	cmp byte ptr [r12 - 1], 0
	jne 5b
	jmp 1b
2:
	mov [rip + cuda_library], rbx
.Lcuda_loaded:
	xor eax, eax
	jmp 6f
3:
	mov rax, -1
	jmp 6f
4:
	mov rdi, rbx
	call dlclose@PLT
	mov rax, -2
6:
	pop r13
	pop r12
	pop rbx
	ret

# write_line: rsi = start of line, rax = end; writes to stderr
write_line:
	mov rdx, rax
	sub rdx, rsi
	mov eax, 1
	mov edi, 2
	syscall
	ret

# cuda_check_add: emits recipe_add for this die's compute capability, runs it on N floats
# (a[i] = i, b[i] = 2i) and counts c[i] != 3i; returns rax = mismatches, or 1000000 + step on a driver error
cuda_check_add:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 136
	# locals: 0 dev, 4 major, 8 minor, 16 ctx, 24 module, 32 function, 40 da, 48 db, 56 dc, 64 n, 72 params[4], 104 ptx length
	mov r15d, 1
	call cuda_load
	test rax, rax
	jnz .Lfail
	lea r14, [rip + cu]
	mov r15d, 2
	xor edi, edi
	call [r14 + CU_INIT]
	test eax, eax
	jnz .Lfail
	mov r15d, 3
	lea rdi, [rsp + 0]
	xor esi, esi
	call [r14 + CU_DEVICE_GET]
	test eax, eax
	jnz .Lfail
	mov r15d, 4
	lea rdi, [rsp + 4]
	mov esi, 75
	mov edx, [rsp + 0]
	call [r14 + CU_ATTRIBUTE]
	test eax, eax
	jnz .Lfail
	lea rdi, [rsp + 8]
	mov esi, 76
	mov edx, [rsp + 0]
	call [r14 + CU_ATTRIBUTE]
	test eax, eax
	jnz .Lfail
	mov r15d, 5
	lea rdi, [rsp + 16]
	xor esi, esi
	mov edx, [rsp + 0]
	call [r14 + CU_CTX_CREATE]
	test eax, eax
	jnz .Lfail
	# sm = major * 10 + minor
	mov eax, [rsp + 4]
	imul eax, eax, 10
	add eax, [rsp + 8]
	mov ebp, eax
	mov [rip + cuda_sm], eax
	lea rdi, [rip + ptx_text]
	mov esi, ebp
	lea rdx, [rip + kernel_name]
	lea rcx, [rip + op_add]
	call ptx_emit_elementwise
	mov [rsp + 104], rax
	mov r15d, 6
	lea rdi, [rsp + 24]
	lea rsi, [rip + ptx_text]
	call [r14 + CU_MODULE_LOAD]
	test eax, eax
	jnz .Lfail
	mov r15d, 7
	lea rdi, [rsp + 32]
	mov rsi, [rsp + 24]
	lea rdx, [rip + kernel_name]
	call [r14 + CU_GET_FUNCTION]
	test eax, eax
	jnz .Lfail
	# host buffers a, b, c: one anonymous mapping of 3 * BYTES
	mov eax, 9
	xor edi, edi
	mov esi, BYTES * 3
	mov edx, 3
	mov r10d, 0x22
	mov r8, -1
	xor r9d, r9d
	syscall
	mov r15d, 8
	test rax, rax
	js .Lfail
	mov r12, rax
	lea r13, [rax + BYTES]
	lea rbx, [rax + BYTES * 2]
	xor ecx, ecx
1:
	cvtsi2ss xmm0, rcx
	movss [r12 + rcx * 4], xmm0
	lea rax, [rcx + rcx]
	cvtsi2ss xmm1, rax
	movss [r13 + rcx * 4], xmm1
	inc rcx
	cmp rcx, N
	jb 1b
	mov r15d, 9
	lea rdi, [rsp + 40]
	mov esi, BYTES
	call cuda_alloc
	test eax, eax
	jnz .Lfail
	lea rdi, [rsp + 48]
	mov esi, BYTES
	call cuda_alloc
	test eax, eax
	jnz .Lfail
	lea rdi, [rsp + 56]
	mov esi, BYTES
	call cuda_alloc
	test eax, eax
	jnz .Lfail
	mov r15d, 10
	mov rdi, [rsp + 40]
	mov rsi, r12
	mov edx, BYTES
	call [r14 + CU_HTOD]
	test eax, eax
	jnz .Lfail
	mov rdi, [rsp + 48]
	mov rsi, r13
	mov edx, BYTES
	call [r14 + CU_HTOD]
	test eax, eax
	jnz .Lfail
	# kernel parameters: pointers to da, db, dc, n
	mov dword ptr [rsp + 64], N
	lea rax, [rsp + 40]
	mov [rsp + 72], rax
	lea rax, [rsp + 48]
	mov [rsp + 80], rax
	lea rax, [rsp + 56]
	mov [rsp + 88], rax
	lea rax, [rsp + 64]
	mov [rsp + 96], rax
	lea r10, [rsp + 72]
	mov r15d, 11
	mov rdi, [rsp + 32]
	mov esi, N / 256
	mov edx, 1
	mov ecx, 1
	mov r8d, 256
	mov r9d, 1
	sub rsp, 8
	push 0
	push r10
	push 0
	push 0
	push 1
	call [r14 + CU_LAUNCH]
	add rsp, 48
	test eax, eax
	jnz .Lfail
	mov r15d, 12
	call [r14 + CU_SYNC]
	test eax, eax
	jnz .Lfail
	mov r15d, 13
	mov rdi, rbx
	mov rsi, [rsp + 56]
	mov edx, BYTES
	call [r14 + CU_DTOH]
	test eax, eax
	jnz .Lfail
	# count c[i] != 3i
	xor ecx, ecx
	xor r15d, r15d
2:
	lea rax, [rcx + rcx * 2]
	cvtsi2ss xmm0, rax
	movd edx, xmm0
	cmp edx, [rbx + rcx * 4]
	je 3f
	inc r15d
3:
	inc rcx
	cmp rcx, N
	jb 2b
	# "ptx add target=sm_52 n=1048576 mismatches=0 ptx_bytes=..."
	lea rdi, [rip + line]
	lea rsi, [rip + text_target]
	call ptx_put
	mov rdi, rax
	mov esi, ebp
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_n]
	call ptx_put
	mov rdi, rax
	mov esi, N
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_mismatches]
	call ptx_put
	mov rdi, rax
	mov esi, r15d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_bytes]
	call ptx_put
	mov rdi, rax
	mov esi, [rsp + 104]
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_newline]
	call ptx_put
	lea rsi, [rip + line]
	call write_line
	mov eax, r15d
	jmp .Lreturn
.Lfail:
	mov ebx, eax
	lea rdi, [rip + line]
	lea rsi, [rip + text_error]
	call ptx_put
	mov rdi, rax
	mov esi, ebx
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_step]
	call ptx_put
	mov rdi, rax
	mov esi, r15d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_newline]
	call ptx_put
	lea rsi, [rip + line]
	call write_line
	lea eax, [r15d + 1000000]
.Lreturn:
	add rsp, 136
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret

	.set MV_ROWS, 1024
	.set MV_COLS, 4096

# cuda_check_matvec: needs the context cuda_check_add created. w[r][k] = ((7r + 13k) mod 17 - 8) / 8,
# x[k] = ((5k) mod 11 - 5) / 4; every partial sum is a multiple of 1/32 below 2^19, so f32 is exact in
# any order and the result is compared bitwise with an integer reference. returns rax = mismatches or 1000000 + step
cuda_check_matvec:
	push rbx
	push rbp
	push r12
	push r13
	push r14
	push r15
	sub rsp, 120
	# locals: 0 module, 8 function, 16 dw, 24 dx, 32 dy, 40 rows, 44 cols, 48 params[5], 88 ptx length,
	# 96 format (0 f32, 1 q8_0), 100 weight bytes, 104 kernel name, 112 report text
	mov [rsp + 96], edi
	mov dword ptr [rsp + 100], MV_ROWS * MV_COLS * 4
	lea rax, [rip + mv_name]
	mov [rsp + 104], rax
	lea rax, [rip + text_mv]
	mov [rsp + 112], rax
	cmp edi, 1
	jne 9f
	mov dword ptr [rsp + 100], MV_ROWS * (MV_COLS / 32) * 34
	lea rax, [rip + q8_name]
	mov [rsp + 104], rax
	lea rax, [rip + text_q8]
	mov [rsp + 112], rax
9:
	lea r14, [rip + cu]
	mov ebp, [rip + cuda_sm]
	lea rdi, [rip + ptx_text]
	mov esi, ebp
	mov rdx, [rsp + 104]
	cmp dword ptr [rsp + 96], 1
	je 9f
	call ptx_emit_matvec_f32
	jmp 10f
9:
	call ptx_emit_matvec_q8_0
10:
	mov [rsp + 88], rax
	mov r15d, 21
	lea rdi, [rsp + 0]
	lea rsi, [rip + ptx_text]
	call [r14 + CU_MODULE_LOAD]
	test eax, eax
	jnz .Lmv_fail
	mov r15d, 22
	lea rdi, [rsp + 8]
	mov rsi, [rsp + 0]
	mov rdx, [rsp + 104]
	call [r14 + CU_GET_FUNCTION]
	test eax, eax
	jnz .Lmv_fail
	# host: w (rows*cols*4), x (cols*4), y (rows*4), expected (rows*4)
	mov eax, 9
	xor edi, edi
	mov esi, MV_ROWS * MV_COLS * 4 + MV_COLS * 4 + MV_ROWS * 8
	mov edx, 3
	mov r10d, 0x22
	mov r8, -1
	xor r9d, r9d
	syscall
	mov r15d, 23
	test rax, rax
	js .Lmv_fail
	mov r12, rax
	lea r13, [rax + MV_ROWS * MV_COLS * 4]
	lea rbx, [r13 + MV_COLS * 4]
	# x[k]
	movss xmm2, [rip + quarter]
	xor ecx, ecx
1:
	lea eax, [rcx + rcx * 4]
	xor edx, edx
	mov r8d, 11
	div r8d
	lea eax, [rdx - 5]
	cvtsi2ss xmm0, eax
	mulss xmm0, xmm2
	movss [r13 + rcx * 4], xmm0
	inc ecx
	cmp ecx, MV_COLS
	jb 1b
	# w[r][k] and the integer reference sum over k of (a - 8)(b - 5)
	movss xmm3, [rip + eighth]
	movss xmm4, [rip + thirty_second]
	xor r9d, r9d
2:
	xor r10d, r10d
	xor r11d, r11d
3:
	imul eax, r9d, 7
	imul edx, r10d, 13
	add eax, edx
	xor edx, edx
	mov r8d, 17
	div r8d
	lea esi, [rdx - 8]
	cmp dword ptr [rsp + 96], 1
	je 6f
	cvtsi2ss xmm0, esi
	mulss xmm0, xmm3
	mov eax, r9d
	imul eax, eax, MV_COLS
	add eax, r10d
	movss [r12 + rax * 4], xmm0
	jmp 7f
6:
	mov eax, r9d
	imul eax, eax, MV_COLS / 32 * 34
	mov edx, r10d
	shr edx, 5
	imul edx, edx, 34
	add eax, edx
	mov edx, r10d
	and edx, 31
	jnz 8f
	mov word ptr [r12 + rax], 0x3000
8:
	lea eax, [rax + rdx + 2]
	mov [r12 + rax], sil
7:
	lea eax, [r10 + r10 * 4]
	xor edx, edx
	mov r8d, 11
	div r8d
	lea eax, [rdx - 5]
	imul eax, esi
	add r11d, eax
	inc r10d
	cmp r10d, MV_COLS
	jb 3b
	cvtsi2ss xmm0, r11d
	mulss xmm0, xmm4
	movss [rbx + MV_ROWS * 4 + r9 * 4], xmm0
	inc r9d
	cmp r9d, MV_ROWS
	jb 2b
	mov r15d, 24
	lea rdi, [rsp + 16]
	mov esi, [rsp + 100]
	call cuda_alloc
	test eax, eax
	jnz .Lmv_fail
	lea rdi, [rsp + 24]
	mov esi, MV_COLS * 4
	call cuda_alloc
	test eax, eax
	jnz .Lmv_fail
	lea rdi, [rsp + 32]
	mov esi, MV_ROWS * 4
	call cuda_alloc
	test eax, eax
	jnz .Lmv_fail
	mov r15d, 25
	mov rdi, [rsp + 16]
	mov rsi, r12
	mov edx, [rsp + 100]
	call [r14 + CU_HTOD]
	test eax, eax
	jnz .Lmv_fail
	mov rdi, [rsp + 24]
	mov rsi, r13
	mov edx, MV_COLS * 4
	call [r14 + CU_HTOD]
	test eax, eax
	jnz .Lmv_fail
	mov dword ptr [rsp + 40], MV_ROWS
	mov dword ptr [rsp + 44], MV_COLS
	lea rax, [rsp + 16]
	mov [rsp + 48], rax
	lea rax, [rsp + 24]
	mov [rsp + 56], rax
	lea rax, [rsp + 32]
	mov [rsp + 64], rax
	lea rax, [rsp + 40]
	mov [rsp + 72], rax
	lea rax, [rsp + 44]
	mov [rsp + 80], rax
	lea r10, [rsp + 48]
	mov r15d, 26
	mov rdi, [rsp + 8]
	mov esi, MV_ROWS * 32 / 256
	mov edx, 1
	mov ecx, 1
	mov r8d, 256
	mov r9d, 1
	sub rsp, 8
	push 0
	push r10
	push 0
	push 0
	push 1
	call [r14 + CU_LAUNCH]
	add rsp, 48
	test eax, eax
	jnz .Lmv_fail
	mov r15d, 27
	call [r14 + CU_SYNC]
	test eax, eax
	jnz .Lmv_fail
	mov r15d, 28
	mov rdi, rbx
	mov rsi, [rsp + 32]
	mov edx, MV_ROWS * 4
	call [r14 + CU_DTOH]
	test eax, eax
	jnz .Lmv_fail
	xor ecx, ecx
	xor r15d, r15d
4:
	mov eax, [rbx + rcx * 4]
	cmp eax, [rbx + MV_ROWS * 4 + rcx * 4]
	je 5f
	inc r15d
5:
	inc ecx
	cmp ecx, MV_ROWS
	jb 4b
	lea rdi, [rip + line]
	mov rsi, [rsp + 112]
	call ptx_put
	mov rdi, rax
	mov esi, ebp
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_rows]
	call ptx_put
	mov rdi, rax
	mov esi, MV_ROWS
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_cols]
	call ptx_put
	mov rdi, rax
	mov esi, MV_COLS
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_mismatches]
	call ptx_put
	mov rdi, rax
	mov esi, r15d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_bytes]
	call ptx_put
	mov rdi, rax
	mov esi, [rsp + 88]
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_newline]
	call ptx_put
	lea rsi, [rip + line]
	call write_line
	mov eax, r15d
	jmp .Lmv_return
.Lmv_fail:
	mov ebx, eax
	lea rdi, [rip + line]
	lea rsi, [rip + text_error]
	call ptx_put
	mov rdi, rax
	mov esi, ebx
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_step]
	call ptx_put
	mov rdi, rax
	mov esi, r15d
	call ptx_put_u32
	mov rdi, rax
	lea rsi, [rip + text_newline]
	call ptx_put
	lea rsi, [rip + line]
	call write_line
	lea eax, [r15d + 1000000]
.Lmv_return:
	add rsp, 120
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbp
	pop rbx
	ret

	.section .rodata
	.balign 4
quarter:
	.float 0.25
eighth:
	.float 0.125
thirty_second:
	.float 0.03125
