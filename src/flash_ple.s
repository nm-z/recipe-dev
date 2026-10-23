.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.balign 8
.Lone: .float 1.0
.Linv_width: .long 0x3ca1e89b
.Lhalf: .float 0.5
.Leps: .float 0.000001
.text
.globl flash_ple
.type flash_ple,@function
flash_ple:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp, 200
 mov r12, rdi
 mov r13, rsi
 test rdi, rdi
 jz .Lple_invalid
 test rsi, rsi
 jz .Lple_invalid
 mov rax, [r12+FG_POS]
 cmp rax, FLASH_MAXCTX
 jae .Lple_invalid
 cmp rax, [r12+FG_MAXCTX]
 jae .Lple_invalid
 lea rdi,[r12+FG_TOKENS]
 mov rsi,rax
 mov rdx,[r12+FG_MAXCTX]
 lea rcx,[rsp+64]
 call flash_ple_hash
 test eax,eax
 jnz .Lple_return
 xor ebx, ebx
.Lple_row:
 mov rcx,[rsp+64+rbx*8]
 mov rdi, [r12+FG_ENGINE]
 mov rsi, [r12+FG_PLE]
 xor edx, edx
 imul rax, rbx, 160*4
 lea r8, [r12+rax+FG_PLEEMB]
 call flash_row
 test eax, eax
 jnz .Lple_return
 inc rbx
 cmp rbx, 16
 jb .Lple_row
 mov rdi, r12
 mov rsi, [r13+FL_PLE_KEY*8]
 xor edx, edx
 lea rcx, [r12+FG_PLEEMB]
 lea r8, [r12+FG_PLEKEY]
 mov r9, (2560<<32)|10240
 call flash_graph_mv
 test eax, eax
 jnz .Lple_return
 mov rdi, r12
 mov rsi, [r13+FL_PLE_VALUE*8]
 xor edx, edx
 lea rcx, [r12+FG_PLEEMB]
 lea r8, [r12+FG_PLEVALUE]
 mov r9, (2560<<32)|2560
 call flash_graph_mv
 test eax, eax
 jnz .Lple_return
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_PLE_NORM_KEY
 call flash_small
 test rax, rax
 jz .Lple_invalid
 mov rdx, rax
 lea rdi, [r12+FG_PLEKEY]
 mov rsi, rdi
 call flash_hc_norm
 test eax, eax
 jnz .Lple_return
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_PLE_NORM_QUERY
 call flash_small
 test rax, rax
 jz .Lple_invalid
 mov rdx, rax
 lea rdi, [r12+FG_PLEQUERY]
 lea rsi, [r12+FG_RES]
 call flash_hc_norm
 test eax, eax
 jnz .Lple_return
 xor ebx, ebx
.Lple_stream:
 imul rax, rbx, 2560*4
 lea r14, [r12+rax+FG_PLEKEY]
 lea r15, [r12+rax+FG_PLEQUERY]
 xor ecx, ecx
 pxor xmm0, xmm0
.Lple_dot:
 movss xmm1, [r14+rcx*4]
 mulss xmm1, [r15+rcx*4]
 addss xmm0, xmm1
 inc rcx
 cmp rcx, 2560
 jb .Lple_dot
 mulss xmm0, [rip+.Linv_width]
 movss [rsp+16], xmm0
 movd eax, xmm0
 and eax, 0x7fffffff
 movd xmm0, eax
 maxss xmm0, [rip+.Leps]
 call flash_state_logf
 mulss xmm0, [rip+.Lhalf]
 call expf@PLT
 pxor xmm1, xmm1
 ucomiss xmm1, [rsp+16]
 jb .Lple_gate_positive
 ja .Lple_gate_negative
 pxor xmm0, xmm0
 jmp .Lple_gate_exp
.Lple_gate_negative:
 movd eax, xmm0
 xor eax, 0x80000000
 movd xmm0, eax
.Lple_gate_positive:
.Lple_gate_exp:
 # SignedSqrt lowers to exp(0.5*log(max(abs(dot),epsilon))) with its selected
 # state-log/libm-exp functions, then the sign and libm sigmoid.
 pxor xmm1, xmm1
 subss xmm1, xmm0
 movss xmm0, xmm1
 call expf@PLT
 addss xmm0, [rip+.Lone]
 movss xmm1, [rip+.Lone]
 divss xmm1, xmm0
 imul rax, rbx, 2560*4
 lea rdi, [r12+rax+FG_PLEGATED]
 xor ecx, ecx
.Lple_gated_value:
 movss xmm0, [r12+rcx*4+FG_PLEVALUE]
 mulss xmm0, xmm1
 movss [rdi+rcx*4], xmm0
 inc rcx
 cmp rcx, 2560
 jb .Lple_gated_value
 inc rbx
 cmp rbx, 4
 jb .Lple_stream
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_PLE_NORM_CONV
 call flash_small
 test rax, rax
 jz .Lple_invalid
 mov rdx, rax
 lea rdi, [r12+FG_PLENORM]
 lea rsi, [r12+FG_PLEGATED]
 call flash_hc_norm
 test eax, eax
 jnz .Lple_return
 mov rdi, r12
 mov rsi, r13
 mov edx, FL_PLE_CONV
 call flash_small
 test rax, rax
 jz .Lple_invalid
 mov r14, rax
 xor ebx, ebx
.Lple_conv:
 # Dilated taps select history columns 0, 3, 6, then the current input.
 pxor xmm0, xmm0
 movss xmm1, [r12+rbx*4+FG_PLEHIST]
 mov rax, rbx
 shl rax, 4
 mulss xmm1, [r14+rax]
 addss xmm0, xmm1
 movss xmm1, [r12+rbx*4+FG_PLEHIST+3*10240*4]
 mulss xmm1, [r14+rax+4]
 addss xmm0, xmm1
 movss xmm1, [r12+rbx*4+FG_PLEHIST+6*10240*4]
 mulss xmm1, [r14+rax+8]
 addss xmm0, xmm1
 movss xmm1, [r12+rbx*4+FG_PLENORM]
 mulss xmm1, [r14+rax+12]
 addss xmm0, xmm1
 call flash_silu_f32
 # Preserve the reference order: res += gated + conv.
 addss xmm0, [r12+rbx*4+FG_PLEGATED]
 addss xmm0, [r12+rbx*4+FG_RES]
 movss [r12+rbx*4+FG_RES], xmm0
 inc rbx
 cmp rbx, 10240
 jb .Lple_conv
 lea rdi, [r12+FG_PLEHIST]
 lea rsi, [r12+FG_PLEHIST+10240*4]
 mov edx, 8*10240*4
 call memmove@PLT
 lea rdi, [r12+FG_PLEHIST+8*10240*4]
 lea rsi, [r12+FG_PLENORM]
 mov ecx, 10240
 rep movsd
 xor eax, eax
 jmp .Lple_return
.Lple_invalid:
 mov eax, -22
.Lple_return:
 add rsp, 200
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.size flash_ple,.-flash_ple
.section .note.GNU-stack,"",@progbits
