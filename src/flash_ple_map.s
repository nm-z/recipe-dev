.intel_syntax noprefix
.include "src/flash_native.inc"
.text
.globl flash_ple_map
.type flash_ple_map,@function
# Model*, host Tensor* ->status. Retain the existing readonly file mapping,
# not an anonymous copy of the PLE table. HOST serves only bounded packed rows.
flash_ple_map:
 FN_ENTER 16
 mov rbx,rdi
 mov r12,rsi
 test rdi,rdi
 jz .Lbad
 test rsi,rsi
 jz .Lbad
 cmp qword ptr [rbx+FN_PLE_MAP],0
 jne .Lbusy
 cmp qword ptr [r12+FT_HOST],1
 jne .Lbad
 cmp qword ptr [r12+FT_BYTES],0
 je .Lbad
 cmp qword ptr [r12+FT_ROW_BYTES],0
 je .Lbad
 mov rax,[r12+FT_ROWS]
 mul qword ptr [r12+FT_OUTER]
 test rdx,rdx
 jnz .Lbad
 mul qword ptr [r12+FT_ROW_BYTES]
 test rdx,rdx
 jnz .Lbad
 cmp rax,[r12+FT_BYTES]
 jne .Lbad
 mov rdi,[r12+FT_PATH]
 test rdi,rdi
 jz .Lbad
 call file_map
 test rax,rax
 js .Lout
 test rax,rax
 jz .Lbad
 mov r13,rax
 mov r14,rdx
 mov rcx,[r12+FT_OFFSET]
 add rcx,[r12+FT_BYTES]
 jc .Lunmap_bad
 cmp rcx,r14
 ja .Lunmap_bad
 # Suppress VMA read-ahead; each copied raw row drops its touched pages.
 mov rdi,r13
 mov rsi,r14
 mov edx,1
 mov eax,28
 syscall
 test rax,rax
 jnz .Lunmap_status
 mov [rbx+FN_PLE_MAP],r13
 mov [rbx+FN_PLE_MAP_BYTES],r14
 add r13,[r12+FT_OFFSET]
 mov [r12+FT_HOST],r13
 xor eax,eax
 jmp .Lout
.Lunmap_status:
 mov [rsp],rax
 mov rdi,r13
 mov rsi,r14
 call file_unmap
 mov rax,[rsp]
 jmp .Lout
.Lunmap_bad:
 mov rdi,r13
 mov rsi,r14
 call file_unmap
.Lbad:
 mov eax,-22
 jmp .Lout
.Lbusy:
 mov eax,-16
.Lout:
 FN_LEAVE 16
.size flash_ple_map,.-flash_ple_map

.globl flash_ple_row_release
.type flash_ple_row_release,@function
# Model*, Tensor*, row ->status. Discard only the readonly mapping's row pages
# after copying into an owned packet. The immutable file remains the backing.
flash_ple_row_release:
 FN_ENTER 8
 mov rbx,rdi
 mov r12,rsi
 mov r13,rdx
 test rbx,rbx
 jz .Lrelease_bad
 test r12,r12
 jz .Lrelease_bad
 mov r14,[rbx+FN_PLE_MAP]
 test r14,r14
 jz .Lrelease_ok
 mov r15,[r12+FT_HOST]
 cmp r15,r14
 jb .Lrelease_ok
 add r14,[rbx+FN_PLE_MAP_BYTES]
 cmp r15,r14
 jae .Lrelease_ok
 mov rax,[r12+FT_ROWS]
 mul qword ptr [r12+FT_OUTER]
 test rdx,rdx
 jnz .Lrelease_bad
 cmp r13,rax
 jae .Lrelease_bad
 mov rax,r13
 mul qword ptr [r12+FT_ROW_BYTES]
 test rdx,rdx
 jnz .Lrelease_bad
 add r15,rax
 jc .Lrelease_bad
 mov rax,r15
 add rax,[r12+FT_ROW_BYTES]
 jc .Lrelease_bad
 cmp rax,r14
 ja .Lrelease_bad
 mov rax,r15
 and eax,4095
 add rax,[r12+FT_ROW_BYTES]
 jc .Lrelease_bad
 add rax,4095
 jc .Lrelease_bad
 and rax,-4096
 mov rsi,rax
 mov rdi,r15
 and rdi,-4096
 mov edx,4
 mov eax,28
 syscall
 jmp .Lrelease_out
.Lrelease_bad:
 mov eax,-22
 jmp .Lrelease_out
.Lrelease_ok:
 xor eax,eax
.Lrelease_out:
 FN_LEAVE 8
.size flash_ple_row_release,.-flash_ple_row_release
.section .note.GNU-stack,"",@progbits
