.intel_syntax noprefix
.include "src/flash_native.inc"
.section .rodata
.Lname: .asciz "per_layer_token_embd.weight"
.Lmap: .asciz "PLE backing table_bytes=%lu file_mapping_bytes=%lu row_bytes=%lu anonymous_table_bytes=0 pinned_table_bytes=0\n"
.Lpass: .asciz "PASS PLE readonly backing first_last_rows=exact row_bytes=%lu decoded_values=%lu invalid_mapping=1 duplicate_mapping=1 out_of_range_row=1 close_owned_mapping_unmapped=1 gpu_calls=0\n"
.Lbadmsg: .asciz "FAIL PLE readonly backing stage=%lu\n"
.Lusage: .asciz "usage: check-flash-ple-map GGUF...\n"
.bss
.balign 16
.globl cu
cu: .skip 352
.Ldecode: .skip 640
.text
.globl main
main:
 FN_ENTER 64
 mov qword ptr [rsp+8],0
 mov qword ptr [rsp+16],0
 mov qword ptr [rsp+24],-1
 mov ebx,1
 cmp edi,2
 jb .Lusage_error
 lea rdx,[rsi+8]
 lea eax,[rdi-1]
 mov rdi,rdx
 mov esi,eax
 xor edx,edx
 call flash_plan
 test rax,rax
 jz .Lfail_no_model
 mov r12,rax
 mov rdi,rax
 lea rsi,[rip+.Lname]
 call flash_tensor
 test rax,rax
 jz .Lfail
 mov r13,rax
 mov rax,[r13+FT_OFFSET]
 mov [rsp],rax
 mov ebx,2
 # A bad source extent must unmap its tentative mapping and publish nothing.
 mov qword ptr [r13+FT_OFFSET],-1
 mov rdi,r12
 mov rsi,r13
 call flash_ple_map
 cmp eax,-22
 jne .Lfail
 cmp qword ptr [r12+FN_PLE_MAP],0
 jne .Lfail
 cmp qword ptr [r13+FT_HOST],1
 jne .Lfail
 mov rax,[rsp]
 mov [r13+FT_OFFSET],rax
 mov ebx,3
 mov rdi,r12
 mov rsi,r13
 call flash_ple_map
 test eax,eax
 jnz .Lfail
 mov rax,[r12+FN_PLE_MAP]
 mov [rsp+32],rax
 mov rax,[r12+FN_PLE_MAP_BYTES]
 mov [rsp+40],rax
 cmp qword ptr [r12+FN_MODE],0
 jne .Lfail
 mov rdi,r12
 mov rsi,r13
 call flash_ple_map
 cmp eax,-16
 jne .Lfail
 lea rdi,[rip+.Lmap]
 mov rsi,[r13+FT_BYTES]
 mov rdx,[r12+FN_PLE_MAP_BYTES]
 mov rcx,[r13+FT_ROW_BYTES]
 xor eax,eax
 call printf@PLT
 mov rax,[r13+FT_ROW_BYTES]
 test rax,rax
 jz .Lfail
 cmp rax,640
 ja .Lfail
 mov [rsp+48],rax
 shl rax,1
 mov rdi,rax
 call malloc@PLT
 test rax,rax
 jz .Lfail
 mov r14,rax
 mov [rsp+8],rax
 mov rdi,[r13+FT_PATH]
 xor esi,esi
 call open@PLT
 test eax,eax
 js .Lfail
 mov r15d,eax
 mov [rsp+24],rax
 xor ebp,ebp
 mov qword ptr [rsp+16],0
.Lrow:
 mov ebx,4
 mov rdi,r12
 mov rsi,r13
 mov rdx,rbp
 mov rcx,r14
 call flash_host_row
 test eax,eax
 jnz .Lfail
 mov rax,rbp
 mul qword ptr [r13+FT_ROW_BYTES]
 add rax,[r13+FT_OFFSET]
 mov rcx,rax
 mov edi,r15d
 mov rsi,r14
 add rsi,[r13+FT_ROW_BYTES]
 mov rdx,[r13+FT_ROW_BYTES]
 call pread@PLT
 cmp rax,[r13+FT_ROW_BYTES]
 jne .Lfail
 mov rdi,r14
 mov rsi,r14
 add rsi,[r13+FT_ROW_BYTES]
 mov rdx,[r13+FT_ROW_BYTES]
 call memcmp@PLT
 test eax,eax
 jnz .Lfail
 cmp qword ptr [r13+FT_DIMS],160
 jne .Lnext_row
 mov rdi,r14
 lea rsi,[rip+.Ldecode]
 mov rdx,[r13+FT_ROW_BYTES]
 mov ecx,[r13+FT_TYPE]
 call flash_ple_row_decode
 test eax,eax
 jnz .Lfail
 add qword ptr [rsp+16],160
.Lnext_row:
 test rbp,rbp
 jnz .Lrows_done
 mov rbp,[r13+FT_ROWS]
 dec rbp
 test rbp,rbp
 jnz .Lrow
.Lrows_done:
 mov ebx,5
 mov rdi,r12
 mov rsi,r13
 mov rdx,[r13+FT_ROWS]
 mov rcx,r14
 call flash_host_row
 test eax,eax
 jz .Lfail
 mov rdi,r12
 mov rsi,r13
 mov rdx,[r13+FT_ROWS]
 call flash_ple_row_release
 cmp eax,-22
 jne .Lfail
 mov edi,r15d
 call close@PLT
 mov qword ptr [rsp+24],-1
 mov rdi,r14
 call free@PLT
 mov qword ptr [rsp+8],0
 mov ebx,6
 # Exercise the production holder's owned-arena cleanup branch with no CUDA
 # contexts. It must unmap the PLE backing instead of passing it to free.
 mov qword ptr [r12+FN_MODE],2
 mov rdi,r12
 call flash_model_close
 xor r12d,r12d
 test eax,eax
 jnz .Lfail_no_model
 # Verify that close releases the file VMA, not only its tensor metadata.
 mov rdi,[rsp+32]
 mov esi,4096
 lea rdx,[rsp+56]
 mov eax,27
 syscall
 cmp rax,-12
 jne .Lfail_no_model
 lea rdi,[rip+.Lpass]
 mov rsi,[rsp+48]
 mov rdx,[rsp+16]
 xor eax,eax
 call printf@PLT
 xor eax,eax
 jmp .Lout
.Lfail:
 mov rdi,[rsp+24]
 cmp rdi,-1
 je 1f
 call close@PLT
1: mov rdi,[rsp+8]
 call free@PLT
 mov rdi,r12
 call flash_model_close
.Lfail_no_model:
 lea rdi,[rip+.Lbadmsg]
 mov rsi,rbx
 xor eax,eax
 call printf@PLT
 mov eax,1
 jmp .Lout
.Lusage_error:
 lea rdi,[rip+.Lusage]
 call puts@PLT
 mov eax,2
.Lout:
 FN_LEAVE 64
.globl cuda_load
cuda_load:
 ud2
.section .note.GNU-stack,"",@progbits
