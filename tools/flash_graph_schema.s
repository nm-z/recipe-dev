.intel_syntax noprefix
.include "src/flash_graph.inc"
.section .rodata
.Lpass: .asciz "PASS graph_schema layers=49 tensors=%lu full_model_and_mtp=%lu cuda_calls=0\n"
.Lerror: .asciz "FAIL graph_schema model_parse_or_tensor_dimensions\n"
.Lusage: .asciz "usage: flash-graph-schema SHARD1 SHARD2 SHARD3 MTP\n"
.text
.globl main
main:
 push rbx
 push r12
 sub rsp,8
 cmp edi,5
 jne .Lusage_error
 lea rdi,[rsi+8]
 mov esi,4
 xor edx,edx
 call flash_plan
 test rax,rax
 jz .Lerror_return
 mov rbx,rax
 xor edi,edi
 mov rsi,rax
 call flash_graph_open
 test rax,rax
 jz .Lschema_error
 mov r12,rax
 lea rdi,[rip+.Lpass]
 mov rsi,[rbx+FM_NTENSORS]
 mov rdx,[rbx+FM_FULL]
 xor eax,eax
 call printf@PLT
 mov rdi,r12
 call flash_graph_close
 mov rdi,rbx
 call flash_model_close
 xor eax,eax
 jmp .Lreturn
.Lschema_error:
 mov rdi,rbx
 call flash_model_close
.Lerror_return:
 lea rdi,[rip+.Lerror]
 call puts@PLT
 mov eax,1
 jmp .Lreturn
.Lusage_error:
 lea rdi,[rip+.Lusage]
 call puts@PLT
 mov eax,2
.Lreturn:
 add rsp,8
 pop r12
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
