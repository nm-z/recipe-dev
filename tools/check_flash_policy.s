.intel_syntax noprefix
.include "src/flash_cuda_api.inc"
.section .rodata
# type,logical rows,terms,SM groups,mode,unit,team,slices,chunk,status
.Lcases:
.long 2,320,10240,16,0,32,16,1,10240,0
.long 6,2560,2560,16,0,32,3,1,2560,0
.long 19,6400,2560,16,1,256,1,1,2560,0
.long 20,2560,6400,16,2,32,3,1,6400,0
.long 14,2560,6144,13,0,256,2,1,6144,0
.long 2,1,2560,16,0,32,16,16,2560,0
.long 2,640,2560,16,1,32,8,1,2560,0
.long 8,2560,640,16,2,32,3,1,640,0
.long 2,320,33,16,0,0,0,0,0,-22
.long 2,320,2560,0,0,0,0,0,0,-22
.long 2,320,2560,16,3,0,0,0,0,-22
.long 0,320,10240,16,0,0,0,0,0,-95
.Lpass: .asciz "PASS packed selector CPU cases=12 unit32_256=1 logical_wave_fold=1 plain_split=1 ExpertIn=1 weighted_ExpertOut=1 invalid=3 dense_not_packed=1 cuda=0"
.Lbad: .asciz "FAIL packed selector case=%lu status=%ld\n"
.section .bss
.balign 8
.Lout: .skip 20
.globl cu
cu: .skip F_CU_TABLE_BYTES
.text
.globl main
main:
 push rbx
 push r12
 sub rsp,8
 lea r12,[rip+.Lcases]
 xor ebx,ebx
.Lcase:
 lea rdi,[rip+.Lout]
 mov esi,[r12]
 mov edx,[r12+4]
 mov ecx,[r12+8]
 mov r8d,[r12+12]
 mov r9d,[r12+16]
 mov dword ptr [rdi+16],0x12345678
 call flash_packed_policy
 cmp eax,[r12+36]
 jne .Lfail
 test eax,eax
 jnz 1f
 lea rdi,[rip+.Lout]
 lea rsi,[r12+20]
 mov ecx,4
 repe cmpsd
 jne .Lfail
1:
 cmp dword ptr [rip+.Lout+16],0x12345678
 jne .Lfail
 inc ebx
 add r12,40
 cmp ebx,12
 jb .Lcase
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor eax,eax
 jmp .Lreturn
.Lfail:
 movsxd rdx,eax
 lea rdi,[rip+.Lbad]
 mov rsi,rbx
 xor eax,eax
 call printf@PLT
 mov eax,1
.Lreturn:
 add rsp,8
 pop r12
 pop rbx
 ret
.globl cuda_load,flash_host_row,flash_ptx_emit,flash_ptx_required_bytes
cuda_load:
flash_host_row:
flash_ptx_emit:
flash_ptx_required_bytes:
 ud2
.section .note.GNU-stack,"",@progbits
