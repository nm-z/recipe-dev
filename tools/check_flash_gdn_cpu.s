.intel_syntax noprefix
.include "src/flash_layout.inc"
.equ C_BYTES,48*9*128*4
.equ ST_BYTES,48*128*128*4
.section .rodata
.Lpass: .asciz "PASS canonical GDN CPU reference heads=48 dimension=128 state_values=786432 steps=3 replays=1 rejected_state=1 history_restore=exact replay_state_history_output=exact cuda=0"
.Lbad: .asciz "FAIL GDN CPU reference stage=%lu index=%lu\n"
.section .bss
.balign 64
.Linput: .skip 16480*4
.Lconv: .skip 40960*4
.Lnorm: .skip 128*4
.Lhistory: .skip C_BYTES
.Lstate: .skip ST_BYTES
.Lsaved_history: .skip C_BYTES
.Lsaved_state: .skip ST_BYTES
.Lreplay_history: .skip C_BYTES
.Lreplay_output: .skip 6144*4
.Loutput: .skip 6144*4
.Lstage: .skip 8
.text
.globl main
main:
 push rbx
 push rbp
 sub rsp,8
 lea rdi,[rip+.Lnorm]
 mov eax,0x3f800000
 mov ecx,128
 rep stosd
 lea rdi,[rip+.Lconv]
 mov ecx,10240
1:
 mov dword ptr [rdi+12],0x3f800000
 add rdi,16
 dec ecx
 jnz 1b
 lea rdi,[rip+.Linput]
 xor ecx,ecx
1:
 mov dword ptr [rdi+rcx*4],0x41a00000
 add ecx,128
 cmp ecx,4096
 jb 1b
 lea rdi,[rip+.Linput+16384*4]
 mov ecx,48
1:
 mov dword ptr [rdi],0x3e800000
 mov dword ptr [rdi+48*4],0x3f000000
 add rdi,4
 dec ecx
 jnz 1b
 lea rdi,[rip+.Lstate]
 mov edx,48
1:
 mov eax,0x3f800000
 mov ecx,128
 rep stosd
 add rdi,(128*128-128)*4
 dec edx
 jnz 1b
 mov qword ptr [rip+.Lstage],1
 call .Lstep
 mov ebp,0x3ec00000
 call .Lverify_state
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Lsaved_history]
 lea rsi,[rip+.Lhistory]
 mov edx,C_BYTES
 call memcpy@PLT
 lea rdi,[rip+.Lsaved_state]
 lea rsi,[rip+.Lstate]
 mov edx,ST_BYTES
 call memcpy@PLT
 # Tentative V=20, beta=1/2, decay=3/4 produces S'=10.140625 at row0.
 lea rdi,[rip+.Linput+4096*4]
 mov eax,0x41a00000
 mov ecx,6144
 rep stosd
 lea rdi,[rip+.Linput+16384*4]
 mov ecx,48
1:
 mov dword ptr [rdi],0x3f000000
 mov dword ptr [rdi+48*4],0x3f400000
 add rdi,4
 dec ecx
 jnz 1b
 mov qword ptr [rip+.Lstage],2
 call .Lstep
 mov ebp,0x41224000
 call .Lverify_state
 test eax,eax
 jnz .Lfail
 # Reject the tentative state, restore both histories, then run target V=0.
 lea rdi,[rip+.Lhistory]
 lea rsi,[rip+.Lsaved_history]
 mov edx,C_BYTES
 call memcpy@PLT
 lea rdi,[rip+.Lstate]
 lea rsi,[rip+.Lsaved_state]
 mov edx,ST_BYTES
 call memcpy@PLT
 lea rdi,[rip+.Lhistory]
 lea rsi,[rip+.Lsaved_history]
 mov edx,C_BYTES
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Linput+4096*4]
 xor eax,eax
 mov ecx,6144
 rep stosd
 mov qword ptr [rip+.Lstage],3
 call .Lstep
 mov ebp,0x3e100000
 call .Lverify_state
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Lreplay_history]
 lea rsi,[rip+.Lhistory]
 mov edx,C_BYTES
 call memcpy@PLT
 lea rdi,[rip+.Lreplay_output]
 lea rsi,[rip+.Loutput]
 mov edx,6144*4
 call memcpy@PLT
 # Restore and replay that same target step. Every state/history/output bit
 # must match the first replay, including all48 tiled value heads.
 lea rdi,[rip+.Lsaved_state]
 lea rsi,[rip+.Lstate]
 mov edx,ST_BYTES
 call memcpy@PLT
 lea rdi,[rip+.Lstate]
 xor esi,esi
 mov edx,ST_BYTES
 call memset@PLT
 # Rebuild the settled row0=3/8 and its convolution history explicitly.
 lea rdi,[rip+.Lstate]
 mov edx,48
1:
 mov eax,0x3ec00000
 mov ecx,128
 rep stosd
 add rdi,(128*128-128)*4
 dec edx
 jnz 1b
 lea rdi,[rip+.Lhistory]
 lea rsi,[rip+.Lsaved_history]
 mov edx,C_BYTES
 call memcpy@PLT
 mov qword ptr [rip+.Lstage],4
 call .Lstep
 lea rdi,[rip+.Lstate]
 lea rsi,[rip+.Lsaved_state]
 mov edx,ST_BYTES
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Lhistory]
 lea rsi,[rip+.Lreplay_history]
 mov edx,C_BYTES
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Loutput]
 lea rsi,[rip+.Lreplay_output]
 mov edx,6144*4
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lout
.Lfail:
 lea rdi,[rip+.Lbad]
 mov rsi,[rip+.Lstage]
 mov rdx,rbx
 xor eax,eax
 call printf@PLT
 mov eax,1
.Lout:
 add rsp,8
 pop rbp
 pop rbx
 ret
.Lstep:
 lea rdi,[rip+.Linput]
 lea rsi,[rip+.Lconv]
 lea rdx,[rip+.Lnorm]
 lea rcx,[rip+.Lhistory]
 lea r8,[rip+.Lstate]
 lea r9,[rip+.Loutput]
 jmp flash_cpu_gdn
.Lverify_state:
 lea rdi,[rip+.Lstate]
 xor ebx,ebx
1:
 mov eax,ebx
 and eax,16383
 cmp eax,128
 jae 2f
 cmp [rdi+rbx*4],ebp
 jne 3f
 jmp 4f
2:
 cmp dword ptr [rdi+rbx*4],0
 jne 3f
4:
 inc ebx
 cmp ebx,48*128*128
 jb 1b
 xor eax,eax
 ret
3:
 mov eax,1
 ret
.section .note.GNU-stack,"",@progbits
