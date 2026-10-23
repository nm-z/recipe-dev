.intel_syntax noprefix
.text
# Retained generated attention_step_key_dot: sixteen strided FMA chains,
# then adjacent pairs folded as a balanced tree. K uses actual FP16 storage.
.globl flash_attention_key_step
flash_attention_key_step:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,88
 mov r12,rdi
 mov r13,rsi
 mov r14,rdx
 xor ebx,ebx
.Lkey_lane:
 mov dword ptr [rsp+rbx*4],0
 mov rbp,rbx
.Lkey_item:
 cmp rbp,r14
 jae .Lkey_next
 movzx edi,word ptr [r13+rbp*2]
 call flash_half_to_f32
 movss xmm1,[r12+rbp*4]
 movss xmm2,[rsp+rbx*4]
 call fmaf@PLT
 movss [rsp+rbx*4],xmm0
 add rbp,16
 jmp .Lkey_item
.Lkey_next:
 inc ebx
 cmp ebx,16
 jb .Lkey_lane
 mov ecx,16
.Lkey_fold:
 shr ecx,1
 xor edx,edx
.Lkey_pair:
 movss xmm0,[rsp+rdx*8]
 addss xmm0,[rsp+rdx*8+4]
 movss [rsp+rdx*4],xmm0
 inc edx
 cmp edx,ecx
 jb .Lkey_pair
 cmp ecx,1
 ja .Lkey_fold
 movss xmm0,[rsp]
 add rsp,88
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret

# One output dimension. Each32-lane wave has four FMA chains at offsets
# lane+{0,32,64,96}, stride128, then (sum0+sum1)+(sum2+sum3), then XOR.
# Arguments: probabilities, first FP16 value, reached, KV row stride bytes.
.globl flash_attention_value_step
flash_attention_value_step:
 push rbx
 push rbp
 push r12
 push r13
 push r14
 push r15
 sub rsp,152
 mov r12,rdi
 mov r13,rsi
 mov r14,rdx
 mov [rsp+144],rcx
 xor ebx,ebx
.Lvalue_lane:
 xor r15d,r15d
.Lvalue_chain:
 mov dword ptr [rsp+128+r15*4],0
 mov rbp,r15
 shl rbp,5
 add rbp,rbx
.Lvalue_item:
 cmp rbp,r14
 jae .Lvalue_next_chain
 mov rax,rbp
 imul rax,[rsp+144]
 movzx edi,word ptr [r13+rax]
 call flash_half_to_f32
 movss xmm1,[r12+rbp*4]
 movss xmm2,[rsp+128+r15*4]
 call fmaf@PLT
 movss [rsp+128+r15*4],xmm0
 add rbp,128
 jmp .Lvalue_item
.Lvalue_next_chain:
 inc r15d
 cmp r15d,4
 jb .Lvalue_chain
 movss xmm0,[rsp+128]
 addss xmm0,[rsp+132]
 movss xmm1,[rsp+136]
 addss xmm1,[rsp+140]
 addss xmm0,xmm1
 movss [rsp+rbx*4],xmm0
 inc ebx
 cmp ebx,32
 jb .Lvalue_lane
 mov rdi,rsp
 mov esi,32
 call flash_sum_wave_f32
 add rsp,152
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbp
 pop rbx
 ret
.section .note.GNU-stack,"",@progbits
