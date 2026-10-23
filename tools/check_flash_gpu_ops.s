.intel_syntax noprefix
.include "src/flash_cuda_api.inc"
.section .rodata
.Lexpected: .asciz "EXPECTED_GPU_UUID"
.Lkernel: .asciz "quant_expert_rows"
.Lfail: .asciz "FAIL Flash operator stage=%u status=%d\n"
.Ljit: .asciz "PTX compiler: %s\n"
.Lpass: .asciz "PASS Flash q0 device fixture types=2,6 units=32 coefficient_rounding=1 unit_FMA_fold=1 output_bits=exact guards=2 fixture_device_bytes=320 full_model=0\n"
.Lq4:
.word 0x3e00
.fill 16,1,0x99
.word 0x3c00
.fill 16,1,0x99
.Lq5:
.word 0x3e00
.long 0xffffffff
.fill 16,1,0x11
.word 0x3c00
.long 0xffffffff
.fill 16,1,0x11
.Linput:
.float 16777216,1,-16777216,1
.fill 28,4,0
.float 16777216,1,-16777216,1
.fill 28,4,0
.Lguards: .long 0x12345678,0x87654321,0x24681357
.Lid: .long 0
.Ljopts: .long 5,6
.data
.Ljvalues: .quad .Ljitlog,8192
.bss
.balign 16
.Lcontext: .skip 8
.Lmodule: .skip 8
.Lfunction: .skip 8
.Lweight: .skip 8
.Lx: .skip 8
.Lout: .skip 8
.Lids: .skip 8
.Lptx: .skip 8
.Lparams: .skip 15*8
.Largs: .skip 15*8
.Lreadback: .skip 12
.Ljitlog: .skip 8192
.text
.globl main
main:
 push rbx
 push rbp
 push r12
 sub rsp,48
 mov ebp,1
 lea rdi,[rip+.Lexpected]
 call getenv@PLT
 test rax,rax
 jz .Lbad
 # Identity is checked before context creation or any fixture allocation.
 call cuda_load
 test eax,eax
 jnz .Lfail_status
 xor edi,edi
 call [rip+cu+F_CU_INIT]
 test eax,eax
 jnz .Lfail_status
 call cuda_identity_report
 mov ebp,2
 lea rdi,[rip+.Lcontext]
 xor esi,esi
 xor edx,edx
 call [rip+cu+F_CU_CTX_CREATE]
 test eax,eax
 jnz .Lfail_status
 call flash_ptx_required_bytes
 mov edi,eax
 call malloc@PLT
 test rax,rax
 jz .Lbad
 mov [rip+.Lptx],rax
 mov rdi,rax
 mov esi,52
 call flash_ptx_emit
 mov ebp,3
 lea rdi,[rip+.Lmodule]
 mov rsi,[rip+.Lptx]
 mov edx,2
 lea rcx,[rip+.Ljopts]
 lea r8,[rip+.Ljvalues]
 call [rip+cu+F_CU_MODULE_LOAD_EX]
 test eax,eax
 jnz .Lfail_status
 lea rdi,[rip+.Lfunction]
 mov rsi,[rip+.Lmodule]
 lea rdx,[rip+.Lkernel]
 call [rip+cu+F_CU_FUNCTION]
 test eax,eax
 jnz .Lfail_status
 mov ebp,4
 lea rdi,[rip+.Lweight]
 mov esi,48
 call [rip+cu+F_CU_ALLOC]
 test eax,eax
 jnz .Lfail_status
 lea rdi,[rip+.Lx]
 mov esi,256
 call [rip+cu+F_CU_ALLOC]
 test eax,eax
 jnz .Lfail_status
 lea rdi,[rip+.Lout]
 mov esi,12
 call [rip+cu+F_CU_ALLOC]
 test eax,eax
 jnz .Lfail_status
 lea rdi,[rip+.Lids]
 mov esi,4
 call [rip+cu+F_CU_ALLOC]
 test eax,eax
 jnz .Lfail_status
 mov rdi,[rip+.Lx]
 lea rsi,[rip+.Linput]
 mov edx,256
 call [rip+cu+F_CU_HTOD]
 test eax,eax
 jnz .Lfail_status
 mov rdi,[rip+.Lids]
 lea rsi,[rip+.Lid]
 mov edx,4
 call [rip+cu+F_CU_HTOD]
 test eax,eax
 jnz .Lfail_status
 lea r12,[rip+.Lparams]
 lea rdx,[rip+.Largs]
 xor ecx,ecx
1: lea rax,[r12+rcx*8]
 mov [rdx+rcx*8],rax
 inc ecx
 cmp ecx,15
 jb 1b
 mov rax,[rip+.Lweight]
 mov [r12],rax
 mov rax,[rip+.Lx]
 mov [r12+8],rax
 mov rax,[rip+.Lout]
 add rax,4
 mov [r12+16],rax
 mov qword ptr [r12+24],64
 mov qword ptr [r12+32],1
 mov rax,[rip+.Lids]
 mov [r12+56],rax
 mov qword ptr [r12+64],1
 mov qword ptr [r12+80],32
 mov qword ptr [r12+88],1
 mov qword ptr [r12+96],1
 mov ebx,2
.Lcase:
 mov ebp,5
 lea rsi,[rip+.Lq4]
 mov edx,36
 mov qword ptr [r12+40],36
 cmp ebx,2
 je 1f
 lea rsi,[rip+.Lq5]
 mov edx,44
 mov qword ptr [r12+40],44
1: mov [r12+48],rbx
 mov rdi,[rip+.Lweight]
 call [rip+cu+F_CU_HTOD]
 test eax,eax
 jnz .Lfail_status
 mov rdi,[rip+.Lout]
 lea rsi,[rip+.Lguards]
 mov edx,12
 call [rip+cu+F_CU_HTOD]
 test eax,eax
 jnz .Lfail_status
 mov ebp,6
 mov rdi,[rip+.Lfunction]
 mov esi,1
 mov edx,1
 mov ecx,1
 mov r8d,128
 mov r9d,1
 mov qword ptr [rsp],1
 mov qword ptr [rsp+8],0
 mov qword ptr [rsp+16],0
 lea rax,[rip+.Largs]
 mov [rsp+24],rax
 mov qword ptr [rsp+32],0
 call [rip+cu+F_CU_LAUNCH]
 test eax,eax
 jnz .Lfail_status
 call [rip+cu+F_CU_SYNC]
 test eax,eax
 jnz .Lfail_status
 mov ebp,7
 lea rdi,[rip+.Lreadback]
 mov rsi,[rip+.Lout]
 mov edx,12
 call [rip+cu+F_CU_DTOH]
 test eax,eax
 jnz .Lfail_status
 cmp dword ptr [rip+.Lreadback],0x12345678
 jne .Lbad
 cmp dword ptr [rip+.Lreadback+4],0x40900000
 jne .Lbad
 cmp dword ptr [rip+.Lreadback+8],0x24681357
 jne .Lbad
 add ebx,4
 cmp ebx,6
 je .Lcase
 lea rdi,[rip+.Lpass]
 call puts@PLT
 xor ebx,ebx
 jmp .Lcleanup
.Lbad:
 mov eax,-22
.Lfail_status:
 mov ebx,1
 mov edx,eax
 mov esi,ebp
 lea rdi,[rip+.Lfail]
 xor eax,eax
 call printf@PLT
 cmp ebp,3
 jne .Lcleanup
 lea rdi,[rip+.Ljit]
 lea rsi,[rip+.Ljitlog]
 xor eax,eax
 call printf@PLT
.Lcleanup:
 lea r12,[rip+.Lweight]
 mov ebp,4
.Lfree:
 mov rdi,[r12]
 test rdi,rdi
 jz 1f
 call [rip+cu+F_CU_FREE]
 test eax,eax
 jz 1f
 mov ebx,1
1: add r12,8
 dec ebp
 jnz .Lfree
 mov rdi,[rip+.Lmodule]
 test rdi,rdi
 jz 1f
 call [rip+cu+F_CU_MODULE_FREE]
 test eax,eax
 jz 1f
 mov ebx,1
1: mov rdi,[rip+.Lcontext]
 test rdi,rdi
 jz 2f
 call [rip+cu+F_CU_CTX_FREE]
 test eax,eax
 jz 2f
 mov ebx,1
2: mov rdi,[rip+.Lptx]
 call free@PLT
 mov eax,ebx
 add rsp,48
 pop r12
 pop rbp
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
