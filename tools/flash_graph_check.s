.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Lone: .float 1.0
.Lhalf: .float 0.5
.Leighth: .float 0.125
.Ljscale: .float 0.00390625
.Leps: .float 0.000001
.Ltol: .float 0.000001
.Lthree: .float 3.0
.Lquarter: .float 0.25
.Lthreequarter: .float 0.75
.Lunit_norm: .long 0x3f7ffff8
.Lsin1: .float 0.8414709568023682
.Lcos1: .float 0.5403022766113281
.Ltokens: .quad 1,2,248044,3,4,5,6,7,248044,8,9,10
.Lrows:
.include "tools/flash_ple_fixture.inc"
.Lpass: .asciz "PASS graph attention_steps=%lu ple_steps=%lu checked_values=%lu hash_rows=%lu\n"
.Lfailure: .asciz "FAIL graph stage=%u index=%lu actual=%g expected=%g\n"
.section .bss
.balign 16
.Lconv: .zero 40960*4
.Lhistory: .zero 9*4
.Lrow_count: .zero 8
.Lgraph_calls: .zero 8
.Lnonzero_projection: .zero 8
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 72
 mov edi, 1
 mov esi, FG_SIZE
 call calloc@PLT
 mov r12, rax
 mov edi, 1
 mov esi, FL_SIZE
 call calloc@PLT
 mov r13, rax
 mov qword ptr [r12+FG_MAXCTX], 16
 mov [r12+FG_ENGINE], r12
 mov qword ptr [r12+FG_PLE], 777
 mov qword ptr [r13+FL_Q*8], 1
 mov qword ptr [r13+FL_K*8], 2
 mov qword ptr [r13+FL_V*8], 3
 mov qword ptr [r13+FL_ATTN_OUT*8], 4
 mov qword ptr [r13+FL_PLE_KEY*8], 5
 mov qword ptr [r13+FL_PLE_VALUE*8], 6
 xor ecx, ecx
.Linitialize:
 mov dword ptr [r12+rcx*4+FG_ONES], 0x3f800000
 mov dword ptr [r12+rcx*4+FG_RES], 0x40400000
 mov dword ptr [r12+rcx*4+FG_MTPRES], 0xc0800000
 lea rdi, [rip+.Lconv]
 mov rax, rcx
 shl rax, 4
 mov dword ptr [rdi+rax], 0x3e800000
 mov dword ptr [rdi+rax+4], 0x3f000000
 mov dword ptr [rdi+rax+8], 0x3f400000
 mov dword ptr [rdi+rax+12], 0x3f800000
 inc ecx
 cmp ecx, 10240
 jb .Linitialize
 xor r15d, r15d
 mov qword ptr [rsp+24], 0
.Lattention_step:
 mov [r12+FG_POS], r15
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [r12+FG_BLOCK]
 mov ebp, 1
.ifdef FLASH_ATTENTION_FULL
 call flash_attention_full
.else
 call flash_attention
.endif
 test eax, eax
 jnz .Lfail_status
 xor ebx, ebx
.Lattention_value:
 mov eax, ebx
 xor edx, edx
 mov ecx, 256
 div ecx
 mov r14d, edx
 xor edx, edx
 mov ecx, 12
 div ecx
 imul eax, 10
 cvtsi2ss xmm1, eax
 # FP16 storage at 10..14 has a 1/128 spacing. Odd channel fractions are
 # exact halfway cases; round the channel/256 term to an even half code.
 mov ecx, r14d
 test eax, eax
 jz 1f
 and ecx, -2
 mov edx, r14d
 and edx, 3
 cmp edx, 3
 jne 1f
 add ecx, 2
1:
 mov [rsp+40], ecx
 cvtsi2ss xmm2, r15
 mulss xmm2, [rip+.Lhalf]
 addss xmm1, xmm2
 cvtsi2ss xmm2, dword ptr [rsp+40]
 mulss xmm2, [rip+.Ljscale]
 addss xmm1, xmm2
 mulss xmm1, [rip+.Lhalf]
 movss xmm0, [r12+rbx*4+FG_ATTN_OUT]
 movss xmm2, xmm0
 subss xmm2, xmm1
 movd eax, xmm2
 and eax, 0x7fffffff
 movd xmm2, eax
 movss xmm3, xmm1
 addss xmm3, [rip+.Lone]
 mulss xmm3, [rip+.Ltol]
 ucomiss xmm2, xmm3
 jp .Lfail_value
 ja .Lfail_value
 inc qword ptr [rsp+24]
 inc ebx
 cmp ebx, 6144
 jb .Lattention_value
 xor ecx, ecx
.Lattention_preserve:
 cmp dword ptr [r12+rcx*4+FG_RES], 0x40400000
 jne .Lfail_status
 cmp dword ptr [r12+rcx*4+FG_MTPRES], 0xc0800000
 jne .Lfail_status
 inc rcx
 cmp rcx, 10240
 jb .Lattention_preserve
 inc r15
 cmp r15, 4
 jb .Lattention_step
 mov [rsp+32], r15
 # Reject a position beyond the configured cache capacity.
 mov qword ptr [r12+FG_POS], 16
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [r12+FG_BLOCK]
.ifdef FLASH_ATTENTION_FULL
 call flash_attention_full
.else
 call flash_attention
.endif
 test eax, eax
 jz .Lfail_status
 cmp qword ptr [r13+FL_KVLEN], 4
 jne .Lfail_status
 # Directed nonzero RoPE case: ones normalize to 0x3f7ffff8, and the
 # first pair rotates by one radian at position 1. Channels 64..255 stay fixed.
 mov qword ptr [rip+.Lnonzero_projection], 1
 mov qword ptr [r13+FL_KVLEN], 0
 xor r15d, r15d
.Lrope_step:
 mov [r12+FG_POS], r15
 mov rdi, r12
 mov rsi, r13
 lea rdx, [r12+FG_MIX]
 lea rcx, [r12+FG_BLOCK]
 mov ebp, 3
.ifdef FLASH_ATTENTION_FULL
 call flash_attention_full
.else
 call flash_attention
.endif
 test eax, eax
 jnz .Lfail_status
 inc r15
 cmp r15, 2
 jb .Lrope_step
 add [rsp+32], r15
 mov r14, [r13+FL_KCACHE]
 xor ebx, ebx
.Lrope_cache_head:
 cmp word ptr [r14+64*2], 0x3c00
 jne .Lfail_status
 cmp word ptr [r14+512*2+64*2], 0x3c00
 jne .Lfail_status
 cmp word ptr [r14+512*2], 0xb4d2
 jne .Lfail_status
 cmp word ptr [r14+512*2+32*2], 0x3d87
 jne .Lfail_status
 add qword ptr [rsp+24], 4
 add r14, 256*2
 inc ebx
 cmp ebx, 2
 jb .Lrope_cache_head
 movss xmm0, [rip+.Lthree]
 movss [rsp], xmm0
 lea rsi, [rip+.Ltokens]
 lea rdi, [r12+FG_TOKENS]
 mov ecx, 12
 rep movsq
 xor r15d, r15d
.Lple_step:
 mov [r12+FG_POS], r15
 # Closed-form key=0 and value=1+position/8 imply a sigmoid gate of 1/2.
 cvtsi2ss xmm0, r15
 mulss xmm0, [rip+.Leighth]
 addss xmm0, [rip+.Lone]
 mulss xmm0, [rip+.Lhalf]
 movss [rsp+4], xmm0
 movss xmm1, xmm0
 mulss xmm1, xmm1
 addss xmm1, [rip+.Leps]
 sqrtss xmm1, xmm1
 movss xmm2, [rip+.Lone]
 divss xmm2, xmm1
 mulss xmm0, xmm2
 movss [rsp+8], xmm0
 lea rdi, [rip+.Lhistory]
 pxor xmm0, xmm0
 movss xmm1, [rdi]
 mulss xmm1, [rip+.Lquarter]
 addss xmm0, xmm1
 movss xmm1, [rdi+3*4]
 mulss xmm1, [rip+.Lhalf]
 addss xmm0, xmm1
 movss xmm1, [rdi+6*4]
 mulss xmm1, [rip+.Lthreequarter]
 addss xmm0, xmm1
 addss xmm0, [rsp+8]
 movss [rsp+12], xmm0
 xorps xmm1, xmm1
 subss xmm1, xmm0
 movss xmm0, xmm1
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rsp+12]
 divss xmm1, xmm0
 addss xmm1, [rsp+4]
 addss xmm1, [rsp]
 movss [rsp], xmm1
 lea rdi, [rip+.Lhistory]
 lea rsi, [rdi+4]
 mov ecx, 8
 rep movsd
 movss xmm0, [rsp+8]
 movss [rdi], xmm0
 mov rdi, r12
 mov rsi, r13
 mov ebp, 2
 call flash_ple
 test eax, eax
 jnz .Lfail_status
 xor ebx, ebx
.Lple_value:
 movss xmm0, [r12+rbx*4+FG_RES]
 movss xmm1, [rsp]
 movss xmm2, xmm0
 subss xmm2, xmm1
 movd eax, xmm2
 and eax, 0x7fffffff
 movd xmm2, eax
 movss xmm3, xmm1
 addss xmm3, [rip+.Lone]
 mulss xmm3, [rip+.Ltol]
 ucomiss xmm2, xmm3
 jp .Lfail_value
 ja .Lfail_value
 cmp dword ptr [r12+rbx*4+FG_MTPRES], 0xc0800000
 jne .Lfail_status
 inc qword ptr [rsp+24]
 inc rbx
 cmp rbx, 10240
 jb .Lple_value
 inc r15
 cmp r15, 12
 jb .Lple_step
 cmp qword ptr [rip+.Lrow_count], 12*16
 jne .Lfail_status
 cmp qword ptr [rip+.Lgraph_calls], 6*4+12*2
 jne .Lfail_status
 lea rdi, [rip+.Lpass]
 mov rsi, [rsp+32]
 mov rdx, r15
 mov rcx, [rsp+24]
 mov r8, [rip+.Lrow_count]
 xor eax, eax
 call printf@PLT
 mov rdi, [r13+FL_KCACHE]
 call free@PLT
 mov rdi, [r13+FL_VCACHE]
 call free@PLT
 mov rdi, r13
 call free@PLT
 mov rdi, r12
 call free@PLT
 xor eax, eax
 jmp .Lreturn
.Lfail_status:
 pxor xmm0, xmm0
 pxor xmm1, xmm1
 mov ebx, eax
.Lfail_value:
 cvtss2sd xmm0, xmm0
 cvtss2sd xmm1, xmm1
 lea rdi, [rip+.Lfailure]
 mov esi, ebp
 mov rdx, rbx
 mov eax, 2
 call printf@PLT
 mov eax, 1
.Lreturn:
 add rsp, 72
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret

# Harness adapters provide closed-form projections and validate graph shapes.
.globl flash_graph_mv
flash_graph_mv:
 cmp edx, 0
 jne .Ladapter_bad
 inc qword ptr [rip+.Lgraph_calls]
 cmp rsi, 1
 je .Ladapter_q
 cmp rsi, 2
 je .Ladapter_k
 cmp rsi, 3
 je .Ladapter_v
 cmp rsi, 4
 je .Ladapter_out
 cmp rsi, 5
 je .Ladapter_key
 cmp rsi, 6
 je .Ladapter_value
 jmp .Ladapter_bad
.Ladapter_q:
 mov rax, (2560<<32)|12288
 cmp r9, rax
 jne .Ladapter_bad
 mov ecx, 12288
 cmp qword ptr [rip+.Lnonzero_projection], 0
 je .Ladapter_zero
 mov rdi, r8
 xor eax, eax
 rep stosd
 mov rdi, r8
 mov edx, 24
 mov eax, 0x3f800000
1: mov ecx, 256
 rep stosd
 add rdi, 256*4
 dec edx
 jnz 1b
 xor eax, eax
 ret
 jmp .Ladapter_zero
.Ladapter_k:
 mov rax, (2560<<32)|512
 cmp r9, rax
 jne .Ladapter_bad
 mov ecx, 512
 cmp qword ptr [rip+.Lnonzero_projection], 0
 je .Ladapter_zero
 mov rdi, r8
 mov eax, 0x3f800000
 rep stosd
 xor eax, eax
 ret
 jmp .Ladapter_zero
.Ladapter_key:
 mov rax, (2560<<32)|10240
 cmp r9, rax
 jne .Ladapter_bad
 mov ecx, 10240
.Ladapter_zero:
 mov rdi, r8
 xor eax, eax
 rep stosd
 xor eax, eax
 ret
.Ladapter_v:
 mov rax, (2560<<32)|512
 cmp r9, rax
 jne .Ladapter_bad
 xor ecx, ecx
.Ladapter_v_loop:
 mov eax, ecx
 shr eax, 8
 imul eax, 10
 cvtsi2ss xmm0, eax
 cvtsi2ss xmm1, qword ptr [rdi+FG_POS]
 addss xmm0, xmm1
 mov eax, ecx
 and eax, 255
 cvtsi2ss xmm1, eax
 mulss xmm1, [rip+.Ljscale]
 addss xmm0, xmm1
 movss [r8+rcx*4], xmm0
 inc ecx
 cmp ecx, 512
 jb .Ladapter_v_loop
 xor eax, eax
 ret
.Ladapter_out:
 mov rax, (6144<<32)|2560
 cmp r9, rax
 jne .Ladapter_bad
 mov rsi, rcx
 mov rdi, r8
 mov ecx, 2560
 rep movsd
 xor eax, eax
 ret
.Ladapter_value:
 mov rax, (2560<<32)|2560
 cmp r9, rax
 jne .Ladapter_bad
 cvtsi2ss xmm0, qword ptr [rdi+FG_POS]
 mulss xmm0, [rip+.Leighth]
 addss xmm0, [rip+.Lone]
 xor ecx, ecx
1: movss [r8+rcx*4], xmm0
 inc ecx
 cmp ecx, 2560
 jb 1b
 xor eax, eax
 ret
.Ladapter_bad:
 mov eax, -1
 ret

.globl flash_small
flash_small:
 cmp edx, FL_PLE_CONV
 je 1f
 lea rax, [rdi+FG_ONES]
 ret
1: lea rax, [rip+.Lconv]
 ret

.globl flash_row
flash_row:
 cmp rsi, 777
 jne .Ladapter_bad
 test edx, edx
 jnz .Ladapter_bad
 mov rax, [rip+.Lrow_count]
 and eax, 15
 mov rdx, [rdi+FG_POS]
 shl rdx, 4
 add rdx, rax
 lea rsi, [rip+.Lrows]
 cmp rcx, [rsi+rdx*8]
 jne .Ladapter_bad
 imul rax, 160*4
 lea rdx, [rdi+rax+FG_PLEEMB]
 cmp r8, rdx
 jne .Ladapter_bad
 inc qword ptr [rip+.Lrow_count]
 mov rdi, r8
 mov eax, 0x3f800000
 mov ecx, 160
 rep stosd
 xor eax, eax
 ret
.section .note.GNU-stack,"",@progbits
