.include "tests/test.inc"
# Native port of the actual Recipe fixture checker. Reference values come only
# from frozen Recipe binary output and trace rows, never reconstructed math.
.equ N,0
.equ H,4
.equ KV,8
.equ D,12
.equ T,16
.equ C,20
.equ RD,24
.equ BASE,32
.equ SCALAR,40
.macro CK
    movsxd rdi, eax
    xor esi, esi
    lea rdx, [rip+cuda_label]
    call test_equal
.endm
.macro ARG slot, field
    lea rax, [rip+\field]
    mov QWORD PTR [rip+args+8*\slot], rax
.endm
.section .rodata
cuda_label: .asciz "actual Recipe fixture CUDA status"
fixture_label: .asciz "actual Recipe fixture structure"
projection_label: .asciz "Recipe input projection bitwise identity"
usage: .asciz "usage: check-transformer-recipe [--validate-fixtures|--validate-inputs] ROOT [MODE], or --identity 0"
pathfmt: .asciz "%s/%s"
casefmt: .asciz "%s/%s"
shape_fmt: .asciz "%15s %u %u %u %u %u %u %u %lf %f"
rowfmt: .asciz " row %u ["
newline: .asciz "\n"
positive: .asciz "positive"
validate_flag: .asciz "--validate-fixtures"
inputs_flag: .asciz "--validate-inputs"
inputs_report: .asciz "case=%s operator=%s input_projection_bit_mismatches=0 GPU_calls=0\n"
inputs_summary: .asciz "input_projection_validation=PASS cases=%lu GPU_calls=0\n"
identity_flag: .asciz "--identity"
proof_env: .asciz "PROOF_LABEL"
expected_env: .asciz "EXPECTED_GPU_UUID"
tile_env: .asciz "ATTENTION_KEY_TILE"
bash: .asciz "/bin/bash"
validator: .asciz "tests/transformer_fixture.sh"
file_cases: .asciz "cases.txt"
file_shape: .asciz "shape.txt"
file_input: .asciz "input.bin"
file_recipe: .asciz "recipe-output.bin"
file_trace: .asciz "recipe-trace.log"
file_a: .asciz "a.bin"
file_b: .asciz "b.bin"
file_legacy: .asciz "../original-src/transformer.ptx"
values_marker: .asciz "values node "
contraction: .asciz " Contraction,"
elementwise: .asciz " Elementwise,"
rope_node: .asciz " Rope,"
schedule: .asciz "native schedule"
attention_marker: .asciz "attention="
n_marker: .asciz "n: "
ops: .asciz "rmsnorm"
rope_op: .asciz "rope"
attention_op: .asciz "attention"
add_op: .asciz "add"
silu_op: .asciz "silu"
negative_prefix: .asciz "negative-"
negative_legacy: .asciz "negative-rmsnorm-legacy"
k_rms: .asciz "recipe_rmsnorm"
k_rope: .asciz "recipe_rope"
k_add: .asciz "recipe_add"
k_silu: .asciz "recipe_silu_mul"
k_scores: .asciz "recipe_attention_scores"
k_softmax: .asciz "recipe_attention_softmax"
k_values: .asciz "recipe_attention_values"
add_instruction: .asciz "add.f32"
from_rms: .asciz "sqrt.rn.f64 %fd1,%fd1;"
to_rms: .asciz "mov.f64 %fd1,0d3ff0000000000000;"
from_silu: .asciz "add.rn.f32 %f3,%f3,0f3f800000;"
to_silu: .asciz "add.rn.f32 %f3,%f3,0f40000000;"
from_rope: .asciz "neg.f32 %f12,%f12;"
to_rope: .asciz "mov.f32 %f12,%f12;"
from_attention: .asciz "div.u32 %r6,%r5,%r6;"
to_attention: .asciz "mov.u32 %r6,0;"
from_add: .asciz "add.f32 %f3, %f1, %f2;"
to_add: .asciz "sub.f32 %f3, %f1, %f2;"
mutations: .quad from_rms,to_rms,from_silu,to_silu,from_add,to_add,from_rope,to_rope,from_attention,to_attention
kernel_names: .quad k_rms,k_silu,k_add,k_rope,k_scores
report: .asciz "case=%s mode=%s values=%lu criterion=bitwise_F32 bit_mismatches=%lu relative_gt_1e-6=%lu max_relative_error=%.12e max_absolute_error=%.12e guard_mismatches=%lu upload_mismatches=%lu\n"
summary: .asciz "mode=%s cases=%lu criterion=bitwise_F32 strict_relative_limit=1e-6 total_mismatches=%lu\n"
validation_report: .asciz "fixture_validation=PASS mode=%s gpu_calls=0\n"
plan_report: .asciz "retained_plan_key_tile=%u effective_key_tile=%u score_count=%lu score_bytes=%lu\n"
artifact_fmt: .asciz "%s-%s"
suffix_ptx: .asciz "ptx"
suffix_actual: .asciz "assembly.bin"
suffix_recipe: .asciz "Recipe.bin"
suffix_csv: .asciz "differences.csv"
suffix_scores: .asciz "score-layout.bin"
csv_header: .asciz "index,actual_bits,Recipe_bits,actual,Recipe,absolute_error,relative_error\n"
csv_fmt: .asciz "%lu,%08x,%08x,%.9e,%.9e,%.12e,%.12e\n"
wb: .asciz "wb"
limit: .double 0.000001
abs_mask: .quad 0x7fffffffffffffff
infinity: .quad 0x7ff0000000000000
.section .data
epsilon: .long 0x358637bd
.section .bss
.balign 8
root: .zero 8
mode: .zero 8
proof: .zero 8
case_id: .zero 8
cases_ptr: .zero 8
case_save: .zero 8
case_dir: .zero 4096
pathbuf: .zero 4096
artifact_name: .zero 1024
shape: .zero 48
opname: .zero 16
operation: .zero 8
state: .zero 16
trace_ptr: .zero 8
input: .zero 8
reference: .zero 8
rotated: .zero 8
actual: .zero 8
output_reference: .zero 8
output_size: .zero 8
ptx_transformer: .zero 65536
ptx_attention: .zero 65536
ptx_add: .zero 65536
ptx_current: .zero 131072
modules: .zero 48
module_count: .zero 8
buffers: .zero 4096
buffer_count: .zero 8
buffer_bytes: .zero 8
upload_bad: .zero 8
guard_bad: .zero 8
bad: .zero 8
tested: .zero 8
bits: .zero 8
relative_bad: .zero 8
max_relative: .zero 8
max_absolute: .zero 8
csv_file: .zero 8
readback_ptr: .zero 8
row_marker: .zero 64
parse_end: .zero 8
args: .zero 64
dev_x: .zero 8
dw: .zero 8
dy: .zero 8
dq: .zero 8
dk: .zero 8
dv: .zero 8
dev_scores: .zero 8
dc: .zero 8
hu: .zero 4
ku: .zero 4
du: .zero 4
tu: .zero 4
nu: .zero 4
ru: .zero 4
tile: .zero 4
plan_tile: .zero 4
score_count: .zero 8
token_index: .zero 8
vector_size: .zero 8
scratch_a: .zero 8
scratch_b: .zero 8
scratch_c: .zero 8
child_status: .zero 4
.text
# Fail with a fixed meaningful label; callers enter with rsp aligned.
.Lfixture_fail:
    mov edi, 1
    xor esi, esi
    lea rdx, [rip+fixture_label]
    call test_fail
# path(filename) -> reusable bounded path buffer.
.Lpath:
    push rbx
    mov r8, rdi
    lea rdi, [rip+pathbuf]
    mov esi, 4096
    lea rdx, [rip+pathfmt]
    lea rcx, [rip+case_dir]
    xor eax, eax
    call snprintf
    cmp eax, 4096
    jae .Lfixture_fail
    lea rax, [rip+pathbuf]
    pop rbx
    ret
.Lload:
    sub rsp, 8
    call .Lpath
    mov rdi, rax
    call test_load
    add rsp, 8
    ret
# write named artifact, rdi=suffix rsi=pointer rdx=bytes.
.Lartifact:
    push rbx
    push r12
    push r13
    mov rbx, rsi
    mov r12, rdx
    mov r8, rdi
    lea rdi, [rip+artifact_name]
    mov esi, 1024
    lea rdx, [rip+artifact_fmt]
    mov rcx, QWORD PTR [rip+proof]
    xor eax, eax
    call snprintf
    cmp eax, 1024
    jae .Lfixture_fail
    lea rdi, [rip+artifact_name]
    call .Lpath
    mov rdi, rax
    mov rsi, rbx
    mov rdx, r12
    call test_write
    pop r13
    pop r12
    pop rbx
    ret
# Bitwise identity comparison: rdi,rsi=float arrays, rdx=value count.
.Lbits:
    xor eax, eax
    xor ecx, ecx
1:  cmp rcx, rdx
    jae 3f
    mov r8d, DWORD PTR [rdi+rcx*4]
    cmp r8d, DWORD PTR [rsi+rcx*4]
    je 2f
    inc rax
2:  inc rcx
    jmp 1b
3:  ret
# trace_find(type,nth): return nth trace values line, or zero.
.Ltrace_find:
    push rbx
    push r12
    push r13
    mov r12, rdi
    mov r13, rsi
    mov rbx, QWORD PTR [rip+trace_ptr]
1:  cmp BYTE PTR [rbx], 0
    je 4f
    mov rdi, rbx
    lea rsi, [rip+values_marker]
    call strstr
    test rax, rax
    jz 3f
    mov rdi, rbx
    mov rsi, r12
    call strstr
    test rax, rax
    jz 3f
    test r13, r13
    jz 5f
    dec r13
3:  mov rdi, rbx
    call strlen
    lea rbx, [rbx+rax+1]
    jmp 1b
4:  xor ebx, ebx
5:  mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret
# rows(trace line,channels,tokens) -> allocated channel-major float array.
.Lrows:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    test rdi, rdi
    jz .Lfixture_fail
    mov r12, rdi
    mov r13d, esi
    mov r14d, edx
    mov rax, r13
    imul rax, r14
    lea rdi, [rax*4]
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov r15, rax
    xor ebp, ebp
1:  lea rdi, [rip+row_marker]
    mov esi, 64
    lea rdx, [rip+rowfmt]
    mov ecx, ebp
    xor eax, eax
    call snprintf
    mov rdi, r12
    lea rsi, [rip+row_marker]
    call strstr
    test rax, rax
    jz .Lfixture_fail
    mov rbx, rax
    lea rdi, [rip+row_marker]
    call strlen
    add rbx, rax
    mov QWORD PTR [rsp], 0
2:  mov rdi, rbx
    lea rsi, [rip+parse_end]
    call strtod
    mov rax, QWORD PTR [rip+parse_end]
    cmp rax, rbx
    je .Lfixture_fail
    mov rbx, rax
    cvtsd2ss xmm0, xmm0
    mov rax, QWORD PTR [rsp]
    imul rax, r14
    add rax, rbp
    movss DWORD PTR [r15+rax*4], xmm0
    inc QWORD PTR [rsp]
3:  movzx eax, BYTE PTR [rbx]
    cmp al, ' '
    jne 4f
    inc rbx
    jmp 3b
4:  cmp QWORD PTR [rsp], r13
    je 5f
    cmp al, ','
    jne .Lfixture_fail
    inc rbx
    jmp 2b
5:  cmp al, ']'
    jne .Lfixture_fail
    inc ebp
    cmp ebp, r14d
    jb 1b
    mov rax, r15
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
# gpu_buffer(host,values) -> device ptr; verifies an immediate actual readback.
.Lbuffer:
    push rbx
    push r12
    push r13
    mov r12, rdi
    lea r13, [rsi*4]
    cmp QWORD PTR [rip+buffer_count], 512
    jae .Lfixture_fail
    mov rax, QWORD PTR [rip+buffer_bytes]
    add rax, r13
    jc .Lfixture_fail
    cmp rax, 134217728
    ja .Lfixture_fail
    mov QWORD PTR [rip+buffer_bytes], rax
    lea rdi, [rip+readback_ptr]
    mov rsi, r13
    call cuda_alloc
    CK
    mov rbx, QWORD PTR [rip+readback_ptr]
    mov rax, QWORD PTR [rip+buffer_count]
    lea rdx, [rip+buffers]
    mov QWORD PTR [rdx+rax*8], rbx
    inc QWORD PTR [rip+buffer_count]
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call cuda_upload
    CK
    mov rdi, r13
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+readback_ptr], rax
    mov rdi, rax
    mov rsi, rbx
    mov rdx, r13
    call cuda_download
    CK
    mov rdi, QWORD PTR [rip+readback_ptr]
    mov rsi, r12
    mov rdx, r13
    shr rdx, 2
    call .Lbits
    add QWORD PTR [rip+upload_bad], rax
    mov rdi, QWORD PTR [rip+readback_ptr]
    call free
    mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret
# sentinel_buffer(values) -> device pointer, with every word 0x7fc00001.
.Lsentinel:
    push rbx
    push r12
    sub rsp, 8
    mov r12, rdi
    shl rdi, 2
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov rbx, rax
    mov rdi, rax
    mov eax, 0x7fc00001
    mov rcx, r12
    rep stosd
    mov rdi, rbx
    mov rsi, r12
    call .Lbuffer
    mov r12, rax
    mov rdi, rbx
    call free
    mov rax, r12
    add rsp, 8
    pop r12
    pop rbx
    ret
# download(device,values) -> allocated host pointer.
.Ldownload:
    push rbx
    push r12
    push r13
    mov r12, rdi
    lea r13, [rsi*4]
    mov rdi, r13
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov rbx, rax
    mov rdi, rax
    mov rsi, r12
    mov rdx, r13
    call cuda_download
    CK
    mov rax, rbx
    pop r13
    pop r12
    pop rbx
    ret
# check64guards(pointer at first guard) adds exact bit mismatch count.
.Lguards:
    xor ecx, ecx
1:  cmp DWORD PTR [rdi+rcx*4], 0x7fc00001
    je 2f
    inc QWORD PTR [rip+guard_bad]
2:  inc ecx
    cmp ecx, 64
    jb 1b
    ret
# compile(name) -> entry; track module for cleanup.
.Lcompile:
    push rbx
    mov rdx, rdi
    mov rax, QWORD PTR [rip+module_count]
    cmp rax, 3
    jae .Lfixture_fail
    shl rax, 4
    lea rbx, [rip+modules]
    add rbx, rax
    mov rdi, rbx
    lea rsi, [rip+ptx_current]
    call cuda_compile
    CK
    inc QWORD PTR [rip+module_count]
    mov rax, QWORD PTR [rbx+8]
    pop rbx
    ret
# Current PTX mutation, replacement exactly once or fail.
.Lmutate:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 8
    mov rax, QWORD PTR [rip+operation]
    shl rax, 4
    lea rdx, [rip+mutations]
    mov r12, QWORD PTR [rdx+rax]
    mov r13, QWORD PTR [rdx+rax+8]
    lea rdi, [rip+ptx_current]
    mov rsi, r12
    call strstr
    test rax, rax
    jz .Lfixture_fail
    mov rbx, rax
    mov rdi, r12
    call strlen
    mov r12, rax
    mov rdi, r13
    call strlen
    mov r14, rax
    lea rdi, [rbx+r12]
    call strlen
    lea rdi, [rbx+r14]
    lea rsi, [rbx+r12]
    lea rdx, [rax+1]
    call memmove
    mov rdi, rbx
    mov rsi, r13
    mov rdx, r14
    call memcpy
    add rsp, 8
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
# Exact bitwise and strict abs(a-r)/abs(r) comparison and proof artifacts.
.Lcompare:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    mov QWORD PTR [rip+bits], 0
    mov QWORD PTR [rip+relative_bad], 0
    mov QWORD PTR [rip+max_absolute], 0
    mov QWORD PTR [rip+max_relative], 0
    lea rdi, [rip+suffix_actual]
    mov rsi, QWORD PTR [rip+actual]
    mov rdx, QWORD PTR [rip+output_size]
    shl rdx, 2
    call .Lartifact
    lea rdi, [rip+suffix_recipe]
    mov rsi, QWORD PTR [rip+output_reference]
    mov rdx, QWORD PTR [rip+output_size]
    shl rdx, 2
    call .Lartifact
    lea rdi, [rip+artifact_name]
    mov esi, 1024
    lea rdx, [rip+artifact_fmt]
    mov rcx, QWORD PTR [rip+proof]
    lea r8, [rip+suffix_csv]
    xor eax, eax
    call snprintf
    lea rdi, [rip+artifact_name]
    call .Lpath
    mov rdi, rax
    lea rsi, [rip+wb]
    call fopen
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+csv_file], rax
    lea rdi, [rip+csv_header]
    mov rsi, rax
    call fputs
    mov r12, QWORD PTR [rip+actual]
    mov r13, QWORD PTR [rip+output_reference]
    mov r14, QWORD PTR [rip+output_size]
    xor ebp, ebp
.Lcompare_loop:
    mov ebx, DWORD PTR [r12+rbp*4]
    mov r15d, DWORD PTR [r13+rbp*4]
    movd xmm0, ebx
    movd xmm1, r15d
    cvtss2sd xmm0, xmm0
    cvtss2sd xmm1, xmm1
    movapd xmm2, xmm0
    subsd xmm2, xmm1
    movq xmm5, QWORD PTR [rip+abs_mask]
    andpd xmm2, xmm5
    pxor xmm3, xmm3
    ucomisd xmm0, xmm1
    jp .Lrelative_calc
    je .Lrelative_ready
.Lrelative_calc:
    ucomisd xmm1, xmm3
    jp .Lrelative_div
    jne .Lrelative_div
    movsd xmm3, QWORD PTR [rip+infinity]
    jmp .Lrelative_ready
.Lrelative_div:
    movapd xmm3, xmm1
    movq xmm5, QWORD PTR [rip+abs_mask]
    andpd xmm3, xmm5
    movapd xmm4, xmm2
    divsd xmm4, xmm3
    movapd xmm3, xmm4
.Lrelative_ready:
    movsd QWORD PTR [rsp], xmm2
    movsd QWORD PTR [rsp+8], xmm3
    mov eax, ebx
    and eax, 0x7f800000
    cmp eax, 0x7f800000
    je .Lrelative_bad
    mov eax, r15d
    and eax, 0x7f800000
    cmp eax, 0x7f800000
    je .Lrelative_bad
    ucomisd xmm3, QWORD PTR [rip+limit]
    jp .Lrelative_bad
    ja .Lrelative_bad
    jmp .Lrelative_ok
.Lrelative_bad:
    inc QWORD PTR [rip+relative_bad]
.Lrelative_ok:
    maxsd xmm2, QWORD PTR [rip+max_absolute]
    maxsd xmm3, QWORD PTR [rip+max_relative]
    movsd QWORD PTR [rip+max_absolute], xmm2
    movsd QWORD PTR [rip+max_relative], xmm3
    cmp ebx, r15d
    je .Lcompare_next
    inc QWORD PTR [rip+bits]
    mov rdi, QWORD PTR [rip+csv_file]
    lea rsi, [rip+csv_fmt]
    mov rdx, rbp
    mov ecx, ebx
    mov r8d, r15d
    movsd xmm2, QWORD PTR [rsp]
    movsd xmm3, QWORD PTR [rsp+8]
    mov eax, 4
    call fprintf
.Lcompare_next:
    inc rbp
    cmp rbp, r14
    jb .Lcompare_loop
    mov rdi, QWORD PTR [rip+csv_file]
    call fclose
    test eax, eax
    jnz .Lfixture_fail
    lea rdi, [rip+report]
    mov rsi, QWORD PTR [rip+case_id]
    mov rdx, QWORD PTR [rip+proof]
    mov rcx, r14
    mov r8, QWORD PTR [rip+bits]
    mov r9, QWORD PTR [rip+relative_bad]
    mov rax, QWORD PTR [rip+guard_bad]
    mov QWORD PTR [rsp], rax
    mov rax, QWORD PTR [rip+upload_bad]
    mov QWORD PTR [rsp+8], rax
    movsd xmm0, QWORD PTR [rip+max_relative]
    movsd xmm1, QWORD PTR [rip+max_absolute]
    mov eax, 2
    call printf
    mov rax, QWORD PTR [rip+bits]
    add rax, QWORD PTR [rip+relative_bad]
    add rax, QWORD PTR [rip+guard_bad]
    add rax, QWORD PTR [rip+upload_bad]
    add QWORD PTR [rip+bad], rax
    inc QWORD PTR [rip+tested]
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.section .bss
trace_bytes: .zero 8
tile_override: .zero 4
validation_only: .zero 4
.section .rodata
op_table: .quad ops,silu_op,add_op,rope_op,attention_op
.text
# Validate the existing fixture contract before any CUDA call.
.Lpreflight:
    push rbx
    call fork
    test eax, eax
    js .Lfixture_fail
    jz .Lpreflight_child
    mov edi, eax
    lea rsi, [rip+child_status]
    xor edx, edx
    call waitpid
    test eax, eax
    js .Lfixture_fail
    cmp DWORD PTR [rip+child_status], 0
    jne .Lpreflight_fail
    pop rbx
    ret
.Lpreflight_child:
    lea rdi, [rip+bash]
    lea rsi, [rip+bash]
    lea rdx, [rip+validator]
    mov rcx, QWORD PTR [rip+root]
    mov r8, QWORD PTR [rip+mode]
    xor r9d, r9d
    xor eax, eax
    call execl
.Lpreflight_fail:
    mov edi, 2
    call exit
# Validate optional key tile as a positive u32, before any CUDA call.
.Ltile_environment:
    push rbx
    lea rdi, [rip+tile_env]
    call getenv
    test rax, rax
    jz 2f
    mov rbx, rax
    cmp BYTE PTR [rbx], '0'
    jb .Lfixture_fail
    cmp BYTE PTR [rbx], '9'
    ja .Lfixture_fail
    mov rdi, rbx
    lea rsi, [rip+parse_end]
    mov edx, 10
    call strtoul
    test rax, rax
    jz .Lfixture_fail
    mov rdx, 4294967295
    cmp rax, rdx
    ja .Lfixture_fail
    mov rdx, QWORD PTR [rip+parse_end]
    cmp BYTE PTR [rdx], 0
    jne .Lfixture_fail
    mov DWORD PTR [rip+tile_override], eax
2:  pop rbx
    ret
# Verify recorded projection from actual Recipe trace against supplied input.
.Lprojection:
    push rbx
    push r12
    push r13
    cmp QWORD PTR [rip+operation], 3
    jae .Lprojection_qkv
    cmp QWORD PTR [rip+operation], 0
    je .Lprojection_done
    lea rdi, [rip+contraction]
    xor esi, esi
    call .Ltrace_find
    test rax, rax
    jnz .Lfixture_fail
    cmp QWORD PTR [rip+operation], 2
    je .Lprojection_add
    # SiLU input and scalar identity are part of the fixture contract.
    lea rdi, [rip+file_a]
    call .Lload
    mov rbx, rax
    mov rdi, rax
    mov rsi, QWORD PTR [rip+input]
    mov edx, DWORD PTR [rip+shape+N]
    call .Lbits
    mov rdi, rax
    xor esi, esi
    lea rdx, [rip+projection_label]
    call test_equal
    mov rdi, rbx
    call free
    lea rdi, [rip+elementwise]
    xor esi, esi
    call .Ltrace_find
    mov rdi, rax
    mov esi, DWORD PTR [rip+shape+N]
    mov edx, 1
    call .Lrows
    mov rbx, rax
    mov rdi, rax
    mov rsi, QWORD PTR [rip+input]
    mov edx, DWORD PTR [rip+shape+N]
    call .Lbits
    mov rdi, rax
    xor esi, esi
    lea rdx, [rip+projection_label]
    call test_equal
    mov rdi, rbx
    call free
    lea rdi, [rip+file_b]
    call .Lload
    mov rbx, rax
    mov edx, DWORD PTR [rip+shape+SCALAR]
    xor ecx, ecx
1:  cmp DWORD PTR [rbx+rcx*4], edx
    jne .Lprojection_scalar_fail
    inc ecx
    cmp ecx, DWORD PTR [rip+shape+N]
    jb 1b
    mov rdi, rbx
    call free
    jmp .Lprojection_done
.Lprojection_scalar_fail:
    mov edi,1
    xor esi,esi
    lea rdx,[rip+projection_label]
    call test_equal
.Lprojection_add:
    lea rdi, [rip+elementwise]
    mov esi, 3
    call .Ltrace_find
    test rax, rax
    jnz .Lfixture_fail
    lea rdi, [rip+elementwise]
    mov esi, 2
    call .Ltrace_find
    test rax, rax
    jz .Lfixture_fail
    xor r12d, r12d
.Lprojection_branch:
    lea rdi, [rip+elementwise]
    mov rsi, r12
    call .Ltrace_find
    mov rdi, rax
    mov esi, DWORD PTR [rip+shape+N]
    mov edx, 1
    call .Lrows
    mov rbx, rax
    lea rdi, [rip+file_a]
    test r12, r12
    jz 1f
    lea rdi, [rip+file_b]
1:  call .Lload
    mov r13, rax
    mov rdi, rbx
    mov rsi, rax
    mov edx, DWORD PTR [rip+shape+N]
    call .Lbits
    mov rdi, rax
    xor esi, esi
    lea rdx, [rip+projection_label]
    call test_equal
    mov rdi, rbx
    call free
    mov rdi, r13
    call free
    inc r12
    cmp r12, 2
    jb .Lprojection_branch
    jmp .Lprojection_done
.Lprojection_qkv:
    lea rdi, [rip+contraction]
    mov esi, 1
    call .Ltrace_find
    test rax, rax
    jnz .Lfixture_fail
    lea rdi, [rip+contraction]
    xor esi, esi
    call .Ltrace_find
    mov rdi, rax
    mov esi, DWORD PTR [rip+shape+C]
    mov edx, DWORD PTR [rip+shape+T]
    call .Lrows
    mov rbx, rax
    mov rdi, rax
    mov rsi, QWORD PTR [rip+input]
    mov edx, DWORD PTR [rip+shape+C]
    mov eax, DWORD PTR [rip+shape+T]
    imul rdx, rax
    call .Lbits
    mov rdi, rax
    xor esi, esi
    lea rdx, [rip+projection_label]
    call test_equal
    mov rdi, rbx
    call free
.Lprojection_done:
    pop r13
    pop r12
    pop rbx
    ret
# Load one validated case and choose an existing assembly PTX emitter.
.Lcase:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88
    mov QWORD PTR [rip+upload_bad], 0
    mov QWORD PTR [rip+guard_bad], 0
    mov QWORD PTR [rip+buffer_count], 0
    mov QWORD PTR [rip+buffer_bytes], 0
    mov QWORD PTR [rip+module_count], 0
    lea rdi, [rip+case_dir]
    mov esi, 4096
    lea rdx, [rip+casefmt]
    mov rcx, QWORD PTR [rip+root]
    mov r8, QWORD PTR [rip+case_id]
    xor eax, eax
    call snprintf
    cmp eax, 4096
    jae .Lfixture_fail
    lea rdi, [rip+file_shape]
    call .Lload
    mov rbx, rax
    mov rdi, rax
    lea rsi, [rip+shape_fmt]
    lea rdx, [rip+opname]
    lea rcx, [rip+shape+N]
    lea r8, [rip+shape+H]
    lea r9, [rip+shape+KV]
    lea rax, [rip+shape+D]
    mov QWORD PTR [rsp], rax
    lea rax, [rip+shape+T]
    mov QWORD PTR [rsp+8], rax
    lea rax, [rip+shape+C]
    mov QWORD PTR [rsp+16], rax
    lea rax, [rip+shape+RD]
    mov QWORD PTR [rsp+24], rax
    lea rax, [rip+shape+BASE]
    mov QWORD PTR [rsp+32], rax
    lea rax, [rip+shape+SCALAR]
    mov QWORD PTR [rsp+40], rax
    xor eax, eax
    call sscanf
    cmp eax, 9
    jb .Lfixture_fail
    mov rdi, rbx
    call free
    xor ebp, ebp
.Lidentify_op:
    lea rdi, [rip+opname]
    lea rax, [rip+op_table]
    mov rsi, QWORD PTR [rax+rbp*8]
    call strcmp
    test eax, eax
    jz .Lop_found
    inc ebp
    cmp ebp, 5
    jb .Lidentify_op
    jmp .Lfixture_fail
.Lop_found:
    mov QWORD PTR [rip+operation], rbp
    mov rdi, QWORD PTR [rip+mode]
    lea rsi, [rip+positive]
    call strcmp
    test eax, eax
    jz .Lselected
    mov rdi, QWORD PTR [rip+mode]
    lea rsi, [rip+negative_legacy]
    call strcmp
    test eax, eax
    jnz .Lselect_negative
    test ebp, ebp
    jz .Lselected
    jmp .Lcase_return
.Lselect_negative:
    mov rdi, QWORD PTR [rip+mode]
    add rdi, 9
    lea rsi, [rip+opname]
    call strcmp
    test eax, eax
    jnz .Lcase_return
.Lselected:
    cmp DWORD PTR [rip+validation_only],2
    jne 1f
    cmp ebp,1
    je 1f
    cmp ebp,2
    jne .Lcase_return
1:
    lea rdi, [rip+file_input]
    call .Lload
    mov QWORD PTR [rip+input], rax
    lea rdi, [rip+file_recipe]
    call .Lload
    mov QWORD PTR [rip+reference], rax
    lea rdi, [rip+file_trace]
    call .Lload
    mov QWORD PTR [rip+trace_bytes], rdx
    mov rdi, rax
    lea rsi, [rdx+2]
    call realloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+trace_ptr], rax
    mov rcx, QWORD PTR [rip+trace_bytes]
    mov BYTE PTR [rax+rcx], 0
    mov BYTE PTR [rax+rcx+1], 0
    xor edx, edx
1:  cmp rdx, rcx
    jae 3f
    cmp BYTE PTR [rax+rdx], 10
    jne 2f
    mov BYTE PTR [rax+rdx], 0
2:  inc rdx
    jmp 1b
3:  call .Lprojection
    cmp DWORD PTR [rip+validation_only],2
    jne .Lcase_gpu
    lea rdi,[rip+inputs_report]
    mov rsi,[rip+case_id]
    lea rdx,[rip+opname]
    xor eax,eax
    call printf
    inc QWORD PTR [rip+tested]
    jmp .Lcase_cleanup
.Lcase_gpu:
    lea rsi, [rip+ptx_transformer]
    cmp ebp, 4
    jne 1f
    lea rsi, [rip+ptx_attention]
1:  cmp ebp, 2
    jne 2f
    lea rsi, [rip+ptx_add]
2:  lea rdi, [rip+ptx_current]
    call strcpy
    mov rdi, QWORD PTR [rip+mode]
    lea rsi, [rip+positive]
    call strcmp
    test eax, eax
    jz .Lptx_ready
    mov rdi, QWORD PTR [rip+mode]
    lea rsi, [rip+negative_legacy]
    call strcmp
    test eax, eax
    jnz .Lnormal_mutation
    # Original PTX is relative to fixture ROOT, not to this case.
    lea rdi, [rip+pathbuf]
    mov esi, 4096
    lea rdx, [rip+pathfmt]
    mov rcx, QWORD PTR [rip+root]
    lea r8, [rip+file_legacy]
    xor eax, eax
    call snprintf
    cmp eax, 4096
    jae .Lfixture_fail
    lea rdi, [rip+pathbuf]
    call test_load
    cmp rdx, 131071
    ja .Lfixture_fail
    mov rbx, rax
    mov rsi, rax
    lea rdi, [rip+ptx_current]
    call strcpy
    mov rdi, rbx
    call free
    jmp .Lptx_ready
.Lnormal_mutation:
    call .Lmutate
.Lptx_ready:
    lea rdi, [rip+ptx_current]
    call strlen
    mov rdx, rax
    lea rdi, [rip+suffix_ptx]
    lea rsi, [rip+ptx_current]
    call .Lartifact
    cmp ebp, 4
    je .Lattention
    cmp ebp, 3
    je .Lrope
    # Vector operations: actual supplied a,b and Recipe output.
    lea rax, [rip+kernel_names]
    mov rdi, QWORD PTR [rax+rbp*8]
    call .Lcompile
    lea rdi, [rip+file_a]
    call .Lload
    mov rbx, rax
    mov rdi, rax
    mov esi, DWORD PTR [rip+shape+N]
    call .Lbuffer
    mov QWORD PTR [rip+dev_x], rax
    mov rdi, rbx
    call free
    lea rdi, [rip+file_b]
    call .Lload
    mov rbx, rax
    mov rdi, rax
    mov esi, DWORD PTR [rip+shape+N]
    call .Lbuffer
    mov QWORD PTR [rip+dw], rax
    mov rdi, rbx
    call free
    mov edi, DWORD PTR [rip+shape+N]
    add rdi, 64
    call .Lsentinel
    mov QWORD PTR [rip+dy], rax
    mov eax, DWORD PTR [rip+shape+N]
    mov DWORD PTR [rip+nu], eax
    ARG 0,dev_x
    ARG 1,dw
    ARG 2,dy
    ARG 3,nu
    ARG 4,epsilon
    mov rdi, QWORD PTR [rip+modules+8]
    mov esi, DWORD PTR [rip+nu]
    add rsi, 255
    shr rsi, 8
    mov edx, 256
    test ebp, ebp
    jnz 1f
    mov esi, 1
    mov edx, 32
1:  lea rcx, [rip+args]
    call cuda_launch
    CK
    call cuda_sync
    CK
    mov rdi, QWORD PTR [rip+dy]
    mov esi, DWORD PTR [rip+nu]
    add rsi, 64
    call .Ldownload
    mov QWORD PTR [rip+actual], rax
    mov edx, DWORD PTR [rip+nu]
    lea rdi, [rax+rdx*4]
    call .Lguards
    mov rax, QWORD PTR [rip+reference]
    mov QWORD PTR [rip+output_reference], rax
    mov eax, DWORD PTR [rip+nu]
    mov QWORD PTR [rip+output_size], rax
    call .Lcompare
    jmp .Lcase_cleanup
.Lrope:
    lea rdi, [rip+k_rope]
    call .Lcompile
    lea rdi, [rip+rope_node]
    xor esi, esi
    call .Ltrace_find
    mov rdi, rax
    mov esi, DWORD PTR [rip+shape+C]
    mov edx, DWORD PTR [rip+shape+T]
    call .Lrows
    mov QWORD PTR [rip+rotated], rax
    mov eax, DWORD PTR [rip+shape+H]
    add eax, DWORD PTR [rip+shape+KV]
    mov edx, DWORD PTR [rip+shape+D]
    imul rax, rdx
    mov QWORD PTR [rip+vector_size], rax
    mov edx, DWORD PTR [rip+shape+T]
    imul rax, rdx
    mov QWORD PTR [rip+output_size], rax
    lea rdi, [rax*4]
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+actual], rax
    mov rdi, QWORD PTR [rip+output_size]
    shl rdi, 2
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+output_reference], rax
    mov QWORD PTR [rip+token_index], 0
.Lrope_token:
    mov rdi, QWORD PTR [rip+vector_size]
    shl rdi, 2
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+scratch_a], rax
    mov rbx, rax
    mov r12, QWORD PTR [rip+input]
    mov r13, QWORD PTR [rip+rotated]
    mov r14, QWORD PTR [rip+token_index]
    mov r15d, DWORD PTR [rip+shape+T]
    xor ecx, ecx
.Lrope_gather:
    mov rax, rcx
    imul rax, r15
    add rax, r14
    mov edx, DWORD PTR [r12+rax*4]
    mov DWORD PTR [rbx+rcx*4], edx
    mov edx, DWORD PTR [r13+rax*4]
    mov rax, QWORD PTR [rip+vector_size]
    imul rax, r14
    add rax, rcx
    mov rsi, QWORD PTR [rip+output_reference]
    mov DWORD PTR [rsi+rax*4], edx
    inc rcx
    cmp rcx, QWORD PTR [rip+vector_size]
    jb .Lrope_gather
    # Recipe's value plane must remain unchanged under RoPE.
.Lrope_values:
    cmp ecx, DWORD PTR [rip+shape+C]
    jae .Lrope_tables
    mov rax, rcx
    imul rax, r15
    add rax, r14
    mov edx, DWORD PTR [r12+rax*4]
    cmp edx, DWORD PTR [r13+rax*4]
    jne .Lfixture_fail
    inc rcx
    jmp .Lrope_values
.Lrope_tables:
    mov edi, DWORD PTR [rip+shape+RD]
    shl rdi, 1
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+scratch_b], rax
    mov edi, DWORD PTR [rip+shape+RD]
    shl rdi, 1
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+scratch_c], rax
    mov rdi, QWORD PTR [rip+scratch_b]
    mov rsi, rax
    mov edx, DWORD PTR [rip+shape+RD]
    mov ecx, r14d
    movsd xmm0, QWORD PTR [rip+shape+BASE]
    call rope_table
    mov rdi, QWORD PTR [rip+scratch_a]
    mov rsi, QWORD PTR [rip+vector_size]
    call .Lbuffer
    mov QWORD PTR [rip+dev_x], rax
    mov rdi, QWORD PTR [rip+scratch_b]
    mov esi, DWORD PTR [rip+shape+RD]
    shr esi, 1
    call .Lbuffer
    mov QWORD PTR [rip+dc], rax
    mov rdi, QWORD PTR [rip+scratch_c]
    mov esi, DWORD PTR [rip+shape+RD]
    shr esi, 1
    call .Lbuffer
    mov QWORD PTR [rip+dev_scores], rax
    mov rdi, QWORD PTR [rip+vector_size]
    add rdi, 64
    call .Lsentinel
    mov QWORD PTR [rip+dy], rax
    mov rax, QWORD PTR [rip+vector_size]
    mov DWORD PTR [rip+nu], eax
    mov eax, DWORD PTR [rip+shape+D]
    mov DWORD PTR [rip+du], eax
    mov eax, DWORD PTR [rip+shape+RD]
    mov DWORD PTR [rip+ru], eax
    ARG 0,dev_x
    ARG 1,dc
    ARG 2,dev_scores
    ARG 3,dy
    ARG 4,nu
    ARG 5,du
    ARG 6,ru
    mov rdi, QWORD PTR [rip+modules+8]
    mov esi, DWORD PTR [rip+nu]
    add rsi, 255
    shr rsi, 8
    mov edx, 256
    lea rcx, [rip+args]
    call cuda_launch
    CK
    call cuda_sync
    CK
    mov rdi, QWORD PTR [rip+dy]
    mov rsi, QWORD PTR [rip+vector_size]
    add rsi, 64
    call .Ldownload
    mov rbx, rax
    mov rdx, QWORD PTR [rip+vector_size]
    lea rdi, [rax+rdx*4]
    call .Lguards
    mov rax, QWORD PTR [rip+token_index]
    imul rax, QWORD PTR [rip+vector_size]
    mov rdi, QWORD PTR [rip+actual]
    lea rdi, [rdi+rax*4]
    mov rsi, rbx
    mov rdx, QWORD PTR [rip+vector_size]
    shl rdx, 2
    call memcpy
    mov rdi, rbx
    call free
    mov rdi, QWORD PTR [rip+scratch_a]
    call free
    mov rdi, QWORD PTR [rip+scratch_b]
    call free
    mov rdi, QWORD PTR [rip+scratch_c]
    call free
    inc QWORD PTR [rip+token_index]
    mov eax, DWORD PTR [rip+shape+T]
    cmp QWORD PTR [rip+token_index], rax
    jb .Lrope_token
    call .Lcompare
    mov rdi, QWORD PTR [rip+rotated]
    call free
    mov rdi, QWORD PTR [rip+output_reference]
    call free
    jmp .Lcase_cleanup
.Lattention:
    # Extract the retained key tile from the actual Recipe schedule line.
    mov rbx, QWORD PTR [rip+trace_ptr]
.Lschedule_line:
    cmp BYTE PTR [rbx], 0
    je .Lfixture_fail
    mov rdi, rbx
    lea rsi, [rip+schedule]
    call strstr
    test rax, rax
    jnz .Lschedule_found
    mov rdi, rbx
    call strlen
    lea rbx, [rbx+rax+1]
    jmp .Lschedule_line
.Lschedule_found:
    mov rdi, rbx
    lea rsi, [rip+attention_marker]
    call strstr
    test rax, rax
    jz .Lfixture_fail
    mov rdi, rax
    lea rsi, [rip+n_marker]
    call strstr
    test rax, rax
    jz .Lfixture_fail
    lea rdi, [rax+3]
    lea rsi, [rip+parse_end]
    mov edx, 10
    call strtoul
    test rax, rax
    jz .Lfixture_fail
    mov rdx, 4294967295
    cmp rax, rdx
    ja .Lfixture_fail
    mov DWORD PTR [rip+plan_tile], eax
    cmp DWORD PTR [rip+tile_override], 0
    je 1f
    mov eax, DWORD PTR [rip+tile_override]
1:  mov DWORD PTR [rip+tile], eax
    mov ecx, eax
    mov eax, DWORD PTR [rip+shape+T]
    xor edx, edx
    div rcx
    test edx, edx
    jz 2f
    inc rax
2:  mov edx, DWORD PTR [rip+shape+T]
    add rax, rdx
    inc rax
    mov edx, DWORD PTR [rip+shape+H]
    imul rax, rdx
    mov QWORD PTR [rip+score_count], rax
    lea rdi, [rip+plan_report]
    mov esi, DWORD PTR [rip+plan_tile]
    mov edx, DWORD PTR [rip+tile]
    mov rcx, rax
    lea r8, [rax*4]
    xor eax, eax
    call printf
    lea rdi, [rip+k_scores]
    call .Lcompile
    lea rdi, [rip+k_softmax]
    call .Lcompile
    lea rdi, [rip+k_values]
    call .Lcompile
    mov eax, DWORD PTR [rip+shape+H]
    mov edx, DWORD PTR [rip+shape+D]
    imul rax, rdx
    mov QWORD PTR [rip+vector_size], rax
    lea rdi, [rax*4]
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+scratch_a], rax
    mov rbx, rax
    mov r12, QWORD PTR [rip+input]
    mov r13d, DWORD PTR [rip+shape+T]
    xor ecx, ecx
.Lq_gather:
    mov rax, rcx
    imul rax, r13
    lea rax, [rax+r13-1]
    mov edx, DWORD PTR [r12+rax*4]
    mov DWORD PTR [rbx+rcx*4], edx
    inc rcx
    cmp rcx, QWORD PTR [rip+vector_size]
    jb .Lq_gather
    mov eax, DWORD PTR [rip+shape+KV]
    mov edx, DWORD PTR [rip+shape+D]
    imul rax, rdx
    mov r14, rax
    imul rax, r13
    mov QWORD PTR [rsp+64], rax
    lea rdi, [rax*4]
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+scratch_b], rax
    mov r15, rax
    mov rdi, QWORD PTR [rsp+64]
    shl rdi, 2
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+scratch_c], rax
    xor ebp, ebp
.Lkv_token:
    xor ebx, ebx
.Lkv_channel:
    mov rax, QWORD PTR [rip+vector_size]
    add rax, rbx
    imul rax, r13
    add rax, rbp
    mov edx, DWORD PTR [r12+rax*4]
    mov rax, rbp
    imul rax, r14
    add rax, rbx
    mov DWORD PTR [r15+rax*4], edx
    mov rax, QWORD PTR [rip+vector_size]
    add rax, r14
    add rax, rbx
    imul rax, r13
    add rax, rbp
    mov edx, DWORD PTR [r12+rax*4]
    mov rax, rbp
    imul rax, r14
    add rax, rbx
    mov rsi, QWORD PTR [rip+scratch_c]
    mov DWORD PTR [rsi+rax*4], edx
    inc rbx
    cmp rbx, r14
    jb .Lkv_channel
    inc rbp
    cmp rbp, r13
    jb .Lkv_token
    mov rdi, QWORD PTR [rip+scratch_a]
    mov rsi, QWORD PTR [rip+vector_size]
    call .Lbuffer
    mov QWORD PTR [rip+dq], rax
    mov rdi, QWORD PTR [rip+scratch_b]
    mov rsi, QWORD PTR [rsp+64]
    call .Lbuffer
    mov QWORD PTR [rip+dk], rax
    mov rdi, QWORD PTR [rip+scratch_c]
    mov rsi, QWORD PTR [rsp+64]
    call .Lbuffer
    mov QWORD PTR [rip+dv], rax
    mov rdi, QWORD PTR [rip+score_count]
    add rdi, 64
    call .Lsentinel
    mov QWORD PTR [rip+dev_scores], rax
    mov edi, DWORD PTR [rip+shape+N]
    add rdi, 64
    call .Lsentinel
    mov QWORD PTR [rip+dy], rax
    mov eax, DWORD PTR [rip+shape+H]
    mov DWORD PTR [rip+hu], eax
    mov eax, DWORD PTR [rip+shape+KV]
    mov DWORD PTR [rip+ku], eax
    mov eax, DWORD PTR [rip+shape+D]
    mov DWORD PTR [rip+du], eax
    mov eax, DWORD PTR [rip+shape+T]
    mov DWORD PTR [rip+tu], eax
    ARG 0,dq
    ARG 1,dk
    ARG 2,dev_scores
    ARG 3,hu
    ARG 4,ku
    ARG 5,du
    ARG 6,tu
    mov rdi, QWORD PTR [rip+modules+8]
    mov esi, DWORD PTR [rip+hu]
    mov edx, 32
    lea rcx, [rip+args]
    call cuda_launch
    CK
    ARG 0,dev_scores
    ARG 1,tu
    ARG 2,tile
    mov rdi, QWORD PTR [rip+modules+24]
    mov esi, DWORD PTR [rip+hu]
    mov edx, 32
    lea rcx, [rip+args]
    call cuda_launch
    CK
    ARG 0,dev_scores
    ARG 1,dv
    ARG 2,dy
    ARG 3,hu
    ARG 4,ku
    ARG 5,du
    ARG 6,tu
    ARG 7,tile
    mov rdi, QWORD PTR [rip+modules+40]
    mov esi, DWORD PTR [rip+shape+N]
    add rsi, 255
    shr rsi, 8
    mov edx, 256
    lea rcx, [rip+args]
    call cuda_launch
    CK
    call cuda_sync
    CK
    mov rdi, QWORD PTR [rip+dy]
    mov esi, DWORD PTR [rip+shape+N]
    add rsi, 64
    call .Ldownload
    mov QWORD PTR [rip+actual], rax
    mov edx, DWORD PTR [rip+shape+N]
    lea rdi, [rax+rdx*4]
    call .Lguards
    mov rdi, QWORD PTR [rip+dev_scores]
    mov rsi, QWORD PTR [rip+score_count]
    add rsi, 64
    call .Ldownload
    mov rbx, rax
    mov rdx, QWORD PTR [rip+score_count]
    lea rdi, [rax+rdx*4]
    call .Lguards
    xor ecx, ecx
.Lscore_finite:
    mov eax, DWORD PTR [rbx+rcx*4]
    and eax, 0x7f800000
    cmp eax, 0x7f800000
    je .Lfixture_fail
    inc rcx
    cmp rcx, QWORD PTR [rip+score_count]
    jb .Lscore_finite
    mov ecx, DWORD PTR [rip+shape+H]
    mov rax, QWORD PTR [rip+score_count]
    sub rax, rcx
    pxor xmm1, xmm1
.Ldenominators:
    movss xmm0, DWORD PTR [rbx+rax*4]
    ucomiss xmm0, xmm1
    jbe .Lfixture_fail
    inc rax
    cmp rax, QWORD PTR [rip+score_count]
    jb .Ldenominators
    lea rdi, [rip+suffix_scores]
    mov rsi, rbx
    mov rdx, QWORD PTR [rip+score_count]
    shl rdx, 2
    call .Lartifact
    mov rdi, rbx
    call free
    mov edi, DWORD PTR [rip+shape+N]
    shl rdi, 2
    call malloc
    test rax, rax
    jz .Lfixture_fail
    mov QWORD PTR [rip+output_reference], rax
    mov rbx, rax
    mov r12, QWORD PTR [rip+reference]
    mov r13d, DWORD PTR [rip+shape+T]
    xor ecx, ecx
.Lattention_reference:
    mov rax, rcx
    imul rax, r13
    lea rax, [rax+r13-1]
    mov edx, DWORD PTR [r12+rax*4]
    mov DWORD PTR [rbx+rcx*4], edx
    inc ecx
    cmp ecx, DWORD PTR [rip+shape+N]
    jb .Lattention_reference
    mov eax, DWORD PTR [rip+shape+N]
    mov QWORD PTR [rip+output_size], rax
    call .Lcompare
    mov rdi, QWORD PTR [rip+output_reference]
    call free
    mov rdi, QWORD PTR [rip+scratch_a]
    call free
    mov rdi, QWORD PTR [rip+scratch_b]
    call free
    mov rdi, QWORD PTR [rip+scratch_c]
    call free
.Lcase_cleanup:
    mov rdi, QWORD PTR [rip+actual]
    call free
    mov rdi, QWORD PTR [rip+input]
    call free
    mov rdi, QWORD PTR [rip+reference]
    call free
    mov rdi, QWORD PTR [rip+trace_ptr]
    call free
    xor ebp, ebp
.Lfree_buffers:
    cmp rbp, QWORD PTR [rip+buffer_count]
    jae .Lfree_modules
    lea rax, [rip+buffers]
    mov rdi, QWORD PTR [rax+rbp*8]
    call cuda_free
    CK
    inc rbp
    jmp .Lfree_buffers
.Lfree_modules:
    xor ebp, ebp
1:  cmp rbp, QWORD PTR [rip+module_count]
    jae .Lcase_return
    mov rax, rbp
    shl rax, 4
    lea rdx, [rip+modules]
    mov rdi, QWORD PTR [rdx+rax]
    call cuda_unload
    CK
    inc rbp
    jmp 1b
.Lcase_return:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.globl main
main:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov ebp, edi
    mov rbx, rsi
    cmp edi, 2
    jb .Lusage
    mov rdi, QWORD PTR [rbx+8]
    lea rsi, [rip+identity_flag]
    call strcmp
    test eax, eax
    jnz .Lmain_arguments
    cmp ebp, 3
    jne .Lusage
    mov rdi, QWORD PTR [rbx+16]
    call atoi
    test eax, eax
    jnz .Lfixture_fail
    lea rdi, [rip+state]
    xor esi, esi
    call cuda_open
    CK
    call cuda_identity_report
    mov rdi, QWORD PTR [rip+state]
    call cuda_close
    CK
    xor eax, eax
    jmp .Lmain_return
.Lmain_arguments:
    mov rdi, QWORD PTR [rbx+8]
    lea rsi, [rip+validate_flag]
    call strcmp
    xor r12d, r12d
    test eax, eax
    jne .Lcheck_inputs_flag
    mov r12d, 1
    mov DWORD PTR [rip+validation_only], 1
    jmp 1f
.Lcheck_inputs_flag:
    mov rdi,QWORD PTR [rbx+8]
    lea rsi,[rip+inputs_flag]
    call strcmp
    test eax,eax
    jne 1f
    mov r12d,1
    mov DWORD PTR [rip+validation_only],2
1:  lea eax, [r12+2]
    cmp ebp, eax
    jl .Lusage
    lea edx, [rax+1]
    cmp ebp, edx
    jg .Lusage
    mov rdx, QWORD PTR [rbx+r12*8+8]
    mov QWORD PTR [rip+root], rdx
    lea rdx, [rip+positive]
    cmp ebp, eax
    je 2f
    mov rdx, QWORD PTR [rbx+r12*8+16]
2:  mov QWORD PTR [rip+mode], rdx
    mov QWORD PTR [rip+proof], rdx
    call .Lpreflight
    call .Ltile_environment
    cmp DWORD PTR [rip+validation_only],2
    je .Lload_cases
    cmp DWORD PTR [rip+validation_only], 0
    je .Lmain_gpu
    lea rdi, [rip+validation_report]
    mov rsi, QWORD PTR [rip+mode]
    xor eax, eax
    call printf
    xor eax, eax
    jmp .Lmain_return
.Lmain_gpu:
    lea rdi, [rip+proof_env]
    call getenv
    test rax, rax
    jz 1f
    mov QWORD PTR [rip+proof], rax
1:  lea rdi, [rip+expected_env]
    call getenv
    test rax, rax
    jz .Lfixture_fail
    lea rdi, [rip+state]
    xor esi, esi
    call cuda_open
    CK
    call cuda_identity_report
    lea rdi, [rip+ptx_transformer]
    mov esi, DWORD PTR [rip+state+12]
    call ptx_emit_transformer
    lea rdi, [rip+ptx_attention]
    mov esi, DWORD PTR [rip+state+12]
    call ptx_emit_attention
    lea rdi, [rip+ptx_add]
    mov esi, DWORD PTR [rip+state+12]
    lea rdx, [rip+k_add]
    lea rcx, [rip+add_instruction]
    call ptx_emit_elementwise
.Lload_cases:
    mov rsi, QWORD PTR [rip+root]
    lea rdi, [rip+case_dir]
    mov edx, 4095
    call strncpy
    lea rdi, [rip+file_cases]
    call .Lload
    mov QWORD PTR [rip+cases_ptr], rax
    mov rdi, rax
.Lnext_case:
    lea rsi, [rip+newline]
    lea rdx, [rip+case_save]
    call strtok_r
    test rax, rax
    jz .Lmain_done
    mov QWORD PTR [rip+case_id], rax
    call .Lcase
    xor edi, edi
    jmp .Lnext_case
.Lmain_done:
    cmp QWORD PTR [rip+tested], 0
    je .Lfixture_fail
    mov rdi, QWORD PTR [rip+cases_ptr]
    call free
    cmp DWORD PTR [rip+validation_only],2
    je .Linputs_done
    mov rdi, QWORD PTR [rip+state]
    call cuda_close
    CK
    lea rdi, [rip+summary]
    mov rsi, QWORD PTR [rip+mode]
    mov rdx, QWORD PTR [rip+tested]
    mov rcx, QWORD PTR [rip+bad]
    xor eax, eax
    call printf
    xor eax, eax
    cmp QWORD PTR [rip+bad], 0
    setne al
    jmp .Lmain_return
.Linputs_done:
    lea rdi,[rip+inputs_summary]
    mov rsi,[rip+tested]
    xor eax,eax
    call printf
    xor eax,eax
    jmp .Lmain_return
.Lusage:
    lea rdi, [rip+usage]
    call puts
    mov eax, 2
.Lmain_return:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.section .note.GNU-stack,"",@progbits
