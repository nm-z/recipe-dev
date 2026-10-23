.intel_syntax noprefix
.include "src/flash_layout.inc"
.section .rodata
.Lusage: .asciz "usage: flash-engine-check SOCKET\n"
.Lfailure: .asciz "FAIL stage=%u tensor=%s status=%d\n"
.Lempty: .asciz "(none)"
.Lpass: .asciz "PASS tensors=%lu cpu_dot_rows=%lu f32_source_bytes=%lu batch_checks=%lu\n"
.Ltensor: .asciz "CHECK tensor=%s type=%u\n"
.Lerror: .asciz "DOT tensor=%s expert=%lu row=%lu actual=%g expected=%g allowed=%g\n"
.Leps: .double 0.000002
.Lone: .double 1.0
.Linv: .float 0.0078125
.balign 16
.Labs: .quad 0x7fffffffffffffff,0x7fffffffffffffff
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 248
 # 0 engine,8 output,16 row,24 input,32 fd,40 file buffer,48 dot count,
 # 56 bytes checked,64 tensor count,72 batch count,80 current expert,
 # 88 current row,96 selected rank,104 stage,112 model,120 ids,
 # 136 single output,144 batch output,152 packed output,160 saved error.
 mov qword ptr [rsp], 0
 mov qword ptr [rsp+112], 0
 mov qword ptr [rsp+48], 0
 mov qword ptr [rsp+56], 0
 mov qword ptr [rsp+64], 0
 mov qword ptr [rsp+72], 0
 mov dword ptr [rsp+104], 1
 lea r14, [rip+.Lempty]
 cmp edi, 2
 jne .Lusage_fail
 mov rdi, [rsi+8]
 call flash_model_open
 test rax, rax
 jz .Lfail
 mov r12, rax
 mov [rsp+112], rax
 mov rdi, rax
 mov dword ptr [rsp+104], 2
 call flash_engine_open
 test rax, rax
 jz .Lfail
 mov [rsp], rax
 mov edi, 4*1024*1024
 call malloc@PLT
 mov [rsp+8], rax
 mov edi, 1024*1024
 call malloc@PLT
 mov [rsp+16], rax
 mov edi, 1024*1024
 call malloc@PLT
 mov [rsp+24], rax
 mov edi, 16*1024*1024
 call malloc@PLT
 mov [rsp+40], rax
 mov edi, 4*1024*1024
 call malloc@PLT
 mov [rsp+136], rax
 mov edi, 8*1024*1024
 call malloc@PLT
 mov [rsp+144], rax
 mov r13, [r12+FM_TENSORS]
 mov r15, [r12+FM_NTENSORS]
.Ltensor_loop:
 mov r14, [r13+FT_NAME]
 mov rdi, [r13+FT_PATH]
 xor esi, esi
 xor eax, eax
 mov dword ptr [rsp+104], 3
 call open@PLT
 test eax, eax
 js .Lfail
 mov [rsp+32], eax
 # Check resident F32 vectors/matrices against the original GGUF file.
 cmp dword ptr [r13+FT_TYPE], 0
 jne .Lmake_input
 cmp qword ptr [r13+FT_HOST], 0
 jne .Lmake_input
 cmp qword ptr [r13+FT_OUTER], 1
 jne .Lmake_input
 mov rdi, [rsp]
 mov rsi, r13
 mov rdx, [rsp+8]
 mov dword ptr [rsp+104], 4
 call flash_read_f32
 test eax, eax
 jnz .Lfail
 mov edi, [rsp+32]
 mov rsi, [rsp+40]
 mov rdx, [r13+FT_BYTES]
 mov rcx, [r13+FT_OFFSET]
 call pread@PLT
 cmp rax, [r13+FT_BYTES]
 jne .Lfail
 mov rdi, [rsp+8]
 mov rsi, [rsp+40]
 mov rdx, [r13+FT_BYTES]
 call memcmp@PLT
 test eax, eax
 jnz .Lfail
 mov rax, [r13+FT_BYTES]
 add [rsp+56], rax
.Lmake_input:
 xor ebp, ebp
 mov rbx, [rsp+24]
.Linput_loop:
 imul eax, ebp, 37
 xor edx, edx
 mov ecx, 257
 div ecx
 sub edx, 128
 cvtsi2ss xmm0, edx
 mulss xmm0, [rip+.Linv]
 movss [rbx+rbp*4], xmm0
 inc rbp
 cmp rbp, [r13+FT_DIMS]
 jb .Linput_loop
 cmp qword ptr [r13+FT_HOST], 0
 jne .Lhost_row
 mov qword ptr [rsp+80], 0
.Lexpert_loop:
 mov rdi, [rsp]
 mov rsi, r13
 mov rdx, [rsp+80]
 mov rcx, [rsp+24]
 mov r8, [rsp+8]
 mov dword ptr [rsp+104], 5
 call flash_mv
 test eax, eax
 jnz .Lfail
 xor ebp, ebp
.Lslice_loop:
 cmp rbp, [r12+FM_RANKS]
 jae .Lexpert_done
 imul rax, rbp, FS_SIZE
 add rax, [r13+FT_SLICES]
 mov rbx, rax
 cmp qword ptr [rbx+FS_ROWS], 0
 je .Lslice_next
 cmp dword ptr [r13+FT_NDIM], 1
 jne 1f
 test rbp, rbp
 jnz .Lslice_next
1:
 mov rax, [rbx+FS_FIRST]
 mov [rsp+88], rax
 xor ecx, ecx
 mov [rsp+96], rcx
.Lboundary_row:
 mov rdi, [rsp]
 mov rsi, r13
 mov rdx, [rsp+80]
 mov rcx, [rsp+88]
 mov r8, [rsp+16]
 mov dword ptr [rsp+104], 6
 call flash_row
 test eax, eax
 jnz .Lfail
 # F64 scalar dot, independent from GPU lane and warp reductions.
 pxor xmm0, xmm0
 pxor xmm1, xmm1
 xor ecx, ecx
 mov rdi, [rsp+16]
 mov rsi, [rsp+24]
.Ldot:
 movss xmm2, [rdi+rcx*4]
 cvtss2sd xmm2, xmm2
 movss xmm3, [rsi+rcx*4]
 cvtss2sd xmm3, xmm3
 mulsd xmm2, xmm3
 addsd xmm0, xmm2
 andpd xmm2, [rip+.Labs]
 addsd xmm1, xmm2
 inc rcx
 cmp rcx, [r13+FT_DIMS]
 jb .Ldot
 mov rdi, [rsp+8]
 mov rax, [rsp+88]
 movss xmm2, [rdi+rax*4]
 cvtss2sd xmm2, xmm2
 movapd xmm3, xmm2
 subsd xmm3, xmm0
 andpd xmm3, [rip+.Labs]
 maxsd xmm1, [rip+.Lone]
 mulsd xmm1, [rip+.Leps]
 ucomisd xmm3, xmm1
 jp .Ldot_fail
 ja .Ldot_fail
 inc qword ptr [rsp+48]
 cmp qword ptr [rsp+96], 0
 jne .Lslice_next
 mov rax, [rbx+FS_FIRST]
 add rax, [rbx+FS_ROWS]
 dec rax
 mov [rsp+88], rax
 mov qword ptr [rsp+96], 1
 jmp .Lboundary_row
.Lslice_next:
 inc rbp
 jmp .Lslice_loop
.Lexpert_done:
 mov rax, [r13+FT_OUTER]
 dec rax
 cmp rax, [rsp+80]
 je .Lbatch_check
 mov [rsp+80], rax
 jmp .Lexpert_loop
.Lbatch_check:
 mov rax, [r13+FT_OUTER]
 dec rax
 mov dword ptr [rsp+120], 0
 mov [rsp+124], eax
 mov rdi, [rsp]
 mov rsi, r13
 lea rdx, [rsp+120]
 mov ecx, 2
 mov r8, [rsp+24]
 mov r9, [rsp+144]
 mov qword ptr [rsp+160], 0
 mov dword ptr [rsp+104], 7
 sub rsp, 16
 mov qword ptr [rsp], 0
 call flash_mv_batch
 add rsp, 16
 test eax, eax
 jnz .Lfail
 mov rdi, [rsp+8]
 mov rsi, [rsp+144]
 mov rax, [r13+FT_ROWS]
 lea rsi, [rsi+rax*4]
 lea rdx, [rax*4]
 call memcmp@PLT
 test eax, eax
 jnz .Lfail
 inc qword ptr [rsp+72]
 # An out-of-range expert must fail before touching device memory.
 mov rdi, [rsp]
 mov rsi, r13
 mov rdx, [r13+FT_OUTER]
 mov rcx, [rsp+24]
 mov r8, [rsp+8]
 mov dword ptr [rsp+104], 8
 call flash_mv
 test eax, eax
 jz .Lfail
 jmp .Lnext_tensor
.Lhost_row:
 mov rdi, [rsp]
 mov rsi, r13
 xor edx, edx
 mov rcx, [r13+FT_ROWS]
 dec rcx
 mov r8, [rsp+16]
 mov dword ptr [rsp+104], 9
 call flash_row
 test eax, eax
 jnz .Lfail
.Lnext_tensor:
 mov edi, [rsp+32]
 call close@PLT
 inc qword ptr [rsp+64]
 mov rdi, [r13+FT_NAME]
 mov rsi, rdi
 lea rdi, [rip+.Ltensor]
 mov edx, [r13+FT_TYPE]
 xor eax, eax
 call printf@PLT
 add r13, FT_SIZE
 dec r15
 jnz .Ltensor_loop
 lea rdi, [rip+.Lpass]
 mov rsi, [rsp+64]
 mov rdx, [rsp+48]
 mov rcx, [rsp+56]
 mov r8, [rsp+72]
 xor eax, eax
 call printf@PLT
 xor ebx, ebx
 jmp .Lcleanup
.Ldot_fail:
 movapd xmm4, xmm0
 movapd xmm0, xmm2
 movapd xmm2, xmm1
 movapd xmm1, xmm4
 lea rdi, [rip+.Lerror]
 mov rsi, r14
 mov rdx, [rsp+80]
 mov rcx, [rsp+88]
 mov eax, 3
 call printf@PLT
 mov eax, -1
.Lfail:
 mov ecx, eax
 lea rdi, [rip+.Lfailure]
 mov esi, [rsp+104]
 mov rdx, r14
 xor eax, eax
 call printf@PLT
 mov ebx, 1
.Lcleanup:
 mov rdi, [rsp]
 call flash_engine_close
 mov rdi, [rsp+112]
 call flash_model_close
 mov eax, ebx
 jmp .Lreturn
.Lusage_fail:
 lea rdi, [rip+.Lusage]
 xor eax, eax
 call printf@PLT
 mov eax, 1
.Lreturn:
 add rsp, 248
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
