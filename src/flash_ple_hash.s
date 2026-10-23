.intel_syntax noprefix
.include "src/flash_layout.inc"
.section .rodata
.balign 8
.Lmult: .quad 23703573157769,20109073645365,8052911324071
.Loffsets: .quad 0,20000003,40000026,60000059,80000106,100000165,120000228,140000297,160000374,180000455,200000548,220000655,240000802,260000955,280001114,300001275
.Lvocab: .quad 20000003,20000023,20000033,20000047,20000059,20000063,20000069,20000077,20000081,20000093,20000107,20000147,20000153,20000159,20000161,20000171
.equ PLE_EOS,248044
.text
.globl flash_ple_hash
.type flash_ple_hash,@function
# flash_ple_hash(tokens_u64, position, capacity, rows_u64[16]) -> status.
# Shared by the host PLE actor and graph reference; no row I/O or callbacks.
flash_ple_hash:
 test rdi,rdi
 jz .Lhash_invalid
 test rcx,rcx
 jz .Lhash_invalid
 cmp rsi,rdx
 jae .Lhash_capacity
 mov r8,[rdi+rsi*8]
 mov r9d,PLE_EOS
 mov r10d,PLE_EOS
 test rsi,rsi
 jz .Lhash_mix
 mov r9,[rdi+rsi*8-8]
 cmp r9,PLE_EOS
 je .Lhash_mix
 cmp rsi,2
 jb .Lhash_mix
 mov r10,[rdi+rsi*8-16]
.Lhash_mix:
 imul r8,[rip+.Lmult]
 imul r9,[rip+.Lmult+8]
 xor r8,r9
 imul r10,[rip+.Lmult+16]
 xor r10,r8
 xor r9d,r9d
.Lhash_row:
 mov rax,r8
 cmp r9,8
 jb 1f
 mov rax,r10
1:
 lea r11,[rip+.Lvocab]
 xor edx,edx
 div qword ptr [r11+r9*8]
 lea r11,[rip+.Loffsets]
 add rdx,[r11+r9*8]
 mov [rcx+r9*8],rdx
 inc r9
 cmp r9,16
 jb .Lhash_row
 xor eax,eax
 ret
.Lhash_invalid:
 mov eax,-22
 ret
.Lhash_capacity:
 mov eax,-28
 ret
.size flash_ple_hash,.-flash_ple_hash
.section .note.GNU-stack,"",@progbits
