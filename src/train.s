.intel_syntax noprefix
# Bounded CPU sequential graph: 2 inputs/outputs, 8 nodes, widths <=16,
# 2048 parameters, 64 CSV rows. All math is binary64. Non-reentrant.
.section .rodata
readmode: .asciz "r"
writemode: .asciz "w"
tokenfmt: .asciz "%255s"
rowfmt: .asciz "%lf,%lf,%lf,%lf%n"
header: .asciz "x0,x1,y0,y1\n"
s_magic: .asciz "recipe_train"
s_one: .asciz "1"
s_input: .asciz "input"
s_two: .asciz "2"
s_linear: .asciz "linear"
s_tanh: .asciz "tanh"
s_mse: .asciz "mse"
s_csv: .asciz "csv"
s_epochs: .asciz "epochs"
s_lr: .asciz "lr"
s_seed: .asciz "seed"
s_save: .asciz "save"
s_end: .asciz "end"
report: .asciz "initial_loss=%.17g final_loss=%.17g epochs=%ld rows=%ld parameters=%ld\n"
checkreport: .asciz "gradient_check max_absolute_error=%.17g parameters=%ld PASS\n"
artifact: .asciz "recipe_weights 1\ninput 2\nnodes %ld\nparameters %ld\n"
nodefmt: .asciz "node %ld kind %ld input %ld output %ld offset %ld\n"
weightfmt: .asciz "weight %ld %.17g\n"
error: .asciz "train: invalid script, data, numeric result, or file operation\n"
.align 16
absmask: .quad 0x7fffffffffffffff,0x7fffffffffffffff
one: .double 1.0
two: .double 2.0
half: .double 0.5
scale: .double 0.00000000023283064365386962890625
beta1: .double 0.9
beta2: .double 0.999
b1step: .double 0.1
b2step: .double 0.001
epsilon: .double 0.00000001
decay: .double 0.01
fdstep: .double 0.000001
fdtol: .double 0.000001
maxdouble: .quad 0x7fefffffffffffff
.section .bss
.align 16
state_start:
script: .zero 8
csvfile: .zero 8
savefile: .zero 8
tok: .zero 256
line: .zero 1024
csvpath: .zero 256
savepath: .zero 256
endptr: .zero 8
consumed: .zero 8
nodes: .zero 8
width: .zero 8
params: .zero 8
rows: .zero 8
epochs: .zero 8
lr: .zero 8
rng: .zero 8
kinds: .zero 64
ins: .zero 64
outs: .zero 64
offsets: .zero 64
weights: .zero 16384
grad: .zero 16384
moment1: .zero 16384
moment2: .zero 16384
data: .zero 2048
acts: .zero 1152
deltas: .zero 1152
ni: .zero 8
ri: .zero 8
oi: .zero 8
ii: .zero 8
pi: .zero 8
epoch: .zero 8
loss: .zero 8
initial: .zero 8
sum: .zero 8
factor: .zero 8
power1: .zero 8
power2: .zero 8
scratch: .zero 8
savedweight: .zero 8
plusloss: .zero 8
maxerr: .zero 8
state_end:
checkmode: .zero 8
.text
# Every local routine has an aligned frame; only caller-saved GPRs are used.
.macro ENTER
 push rbp
 mov rbp,rsp
.endm
.macro LEAVE
 pop rbp
 ret
.endm
# Read one bounded token, return 0 on success.
next:
 ENTER
 mov rdi,[rip+script]
 lea rsi,[rip+tokenfmt]
 lea rdx,[rip+tok]
 xor eax,eax
 call fscanf
 cmp eax,1
 setne al
 movzx eax,al
 LEAVE
# Compare current token with rdi.
equal:
 ENTER
 lea rsi,[rip+tok]
 call strcmp
 LEAVE
# Expect literal rdi, preserving it across token read.
expect:
 ENTER
 sub rsp,16
 mov [rsp],rdi
 call next
 test eax,eax
 jnz 1f
 mov rdi,[rsp]
 call equal
1: add rsp,16
 LEAVE
integer:
 ENTER
 call next
 test eax,eax
 jnz 1f
 lea rdi,[rip+tok]
 lea rsi,[rip+endptr]
 mov edx,10
 call strtol
 mov rdx,[rip+endptr]
 cmp byte ptr [rdx],0
 jne 1f
 lea rcx,[rip+tok]
 cmp rdx,rcx
 je 1f
 cmp rax,1
 jl 1f
 cmp rax,1000000
 jg 1f
 LEAVE
1: mov rax,-1
 LEAVE
# Finite xmm0 -> eax=0, otherwise eax=1.
finite:
 movq rax,xmm0
 shr rax,52
 and eax,2047
 cmp eax,2047
 sete al
 movzx eax,al
 ret
.macro NODE
 mov rax,[rip+ni]
 lea rdx,[rip+ins]
 mov r10,[rdx+rax*8]
 lea rdx,[rip+outs]
 mov r11,[rdx+rax*8]
 lea rdx,[rip+offsets]
 mov r8,[rdx+rax*8]
 mov r9,rax
 shl r9,7
.endm

.globl train_check
train_check:
 mov qword ptr [rip+checkmode],1
 jmp train_main
.globl train_main
# rdi = pointer to path vector, rsi = path count (exactly one).
train_main:
 ENTER
 sub rsp,16
 cmp rsi,1
 jne fail
 mov rax,[rdi]
 mov [rsp],rax
 lea rdi,[rip+state_start]
 xor eax,eax
 mov ecx,(state_end-state_start)/8
 rep stosq
 mov qword ptr [rip+width],2
 mov rdi,[rsp]
 lea rsi,[rip+readmode]
 call fopen
 test rax,rax
 jz fail
 mov [rip+script],rax
 lea rdi,[rip+s_magic]
 call expect
 test eax,eax
 jnz fail
 lea rdi,[rip+s_one]
 call expect
 test eax,eax
 jnz fail
 lea rdi,[rip+s_input]
 call expect
 test eax,eax
 jnz fail
 lea rdi,[rip+s_two]
 call expect
 test eax,eax
 jnz fail
parse_node:
 call next
 test eax,eax
 jnz fail
 lea rdi,[rip+s_mse]
 call equal
 test eax,eax
 jz parse_settings
 mov rax,[rip+nodes]
 cmp rax,8
 jae fail
 lea rdi,[rip+s_linear]
 call equal
 test eax,eax
 jz parse_linear
 lea rdi,[rip+s_tanh]
 call equal
 test eax,eax
 jnz fail
 mov rax,[rip+nodes]
 lea rdx,[rip+kinds]
 mov qword ptr [rdx+rax*8],1
 mov rcx,[rip+width]
 jmp store_node
parse_linear:
 call integer
 cmp rax,1
 jl fail
 cmp rax,16
 jg fail
 mov rcx,rax
 mov rax,[rip+nodes]
 lea rdx,[rip+kinds]
 mov qword ptr [rdx+rax*8],0
 mov rdx,[rip+width]
 inc rdx
 imul rdx,rcx
 add rdx,[rip+params]
 cmp rdx,2048
 ja fail
 mov [rip+scratch],rdx
store_node:
 lea rdx,[rip+outs]
 mov [rdx+rax*8],rcx
 lea rdx,[rip+ins]
 mov r8,[rip+width]
 mov [rdx+rax*8],r8
 lea rdx,[rip+offsets]
 mov r8,[rip+params]
 mov [rdx+rax*8],r8
 lea rdx,[rip+kinds]
 cmp qword ptr [rdx+rax*8],0
 jne 1f
 mov rdx,[rip+scratch]
 mov [rip+params],rdx
1: mov [rip+width],rcx
 inc qword ptr [rip+nodes]
 jmp parse_node
parse_settings:
 cmp qword ptr [rip+nodes],0
 je fail
 cmp qword ptr [rip+params],0
 je fail
 cmp qword ptr [rip+width],2
 jne fail
 lea rdi,[rip+s_csv]
 call expect
 test eax,eax
 jnz fail
 call next
 test eax,eax
 jnz fail
 lea rdi,[rip+csvpath]
 lea rsi,[rip+tok]
 call strcpy
 lea rdi,[rip+s_epochs]
 call expect
 test eax,eax
 jnz fail
 call integer
 cmp rax,1
 jl fail
 cmp rax,10000
 jg fail
 mov [rip+epochs],rax
 lea rdi,[rip+s_lr]
 call expect
 test eax,eax
 jnz fail
 call next
 test eax,eax
 jnz fail
 lea rdi,[rip+tok]
 lea rsi,[rip+endptr]
 call strtod
 mov rax,[rip+endptr]
 cmp byte ptr [rax],0
 jne fail
 call finite
 test eax,eax
 jnz fail
 xorpd xmm1,xmm1
 ucomisd xmm0,xmm1
 jbe fail
 ucomisd xmm0,[rip+one]
 ja fail
 movsd [rip+lr],xmm0
 lea rdi,[rip+s_seed]
 call expect
 test eax,eax
 jnz fail
 call integer
 cmp rax,1
 jl fail
 mov [rip+rng],rax
 lea rdi,[rip+s_save]
 call expect
 test eax,eax
 jnz fail
 call next
 test eax,eax
 jnz fail
 lea rdi,[rip+savepath]
 lea rsi,[rip+tok]
 call strcpy
 lea rdi,[rip+s_end]
 call expect
 test eax,eax
 jnz fail
 call next
 test eax,eax
 jz fail
 mov rdi,[rip+script]
 call ferror
 test eax,eax
 jnz fail
 mov rdi,[rip+script]
 call fclose
 mov qword ptr [rip+script],0
 lea rdi,[rip+csvpath]
 lea rsi,[rip+readmode]
 call fopen
 test rax,rax
 jz fail
 mov [rip+csvfile],rax
 lea rdi,[rip+line]
 mov esi,1024
 mov rdx,rax
 call fgets
 test rax,rax
 jz fail
 lea rdi,[rip+line]
 lea rsi,[rip+header]
 call strcmp
 test eax,eax
 jnz fail
csv_loop:
 lea rdi,[rip+line]
 mov esi,1024
 mov rdx,[rip+csvfile]
 call fgets
 test rax,rax
 jz csv_done
 cmp qword ptr [rip+rows],64
 jae fail
 mov rax,[rip+rows]
 shl rax,5
 lea rdx,[rip+data]
 add rdx,rax
 lea rcx,[rdx+8]
 lea r8,[rdx+16]
 lea r9,[rdx+24]
 sub rsp,16
 lea rax,[rip+consumed]
 mov [rsp],rax
 lea rdi,[rip+line]
 lea rsi,[rip+rowfmt]
 xor eax,eax
 call sscanf
 add rsp,16
 cmp eax,4
 jne fail
 mov eax,[rip+consumed]
 lea rdx,[rip+line]
 add rdx,rax
 cmp byte ptr [rdx],10
 jne 1f
 inc rdx
1: cmp byte ptr [rdx],0
 jne fail
 mov rax,[rip+rows]
 shl rax,5
 lea rdx,[rip+data]
 add rdx,rax
 mov ecx,4
2: movsd xmm0,[rdx]
 call finite
 test eax,eax
 jnz fail
 add rdx,8
 loop 2b
 inc qword ptr [rip+rows]
 jmp csv_loop
csv_done:
 cmp qword ptr [rip+rows],0
 je fail
 mov rdi,[rip+csvfile]
 call ferror
 test eax,eax
 jnz fail
 mov rdi,[rip+csvfile]
 call fclose
 mov qword ptr [rip+csvfile],0
 # LCG samples in [-0.5,0.5); bias slots consume samples, then become zero.
 xor ecx,ecx
 lea rdx,[rip+weights]
init_loop:
 mov eax,[rip+rng]
 imul eax,eax,1664525
 add eax,1013904223
 mov [rip+rng],rax
 cvtsi2sd xmm0,rax
 mulsd xmm0,[rip+scale]
 subsd xmm0,[rip+half]
 movsd [rdx+rcx*8],xmm0
 inc rcx
 cmp rcx,[rip+params]
 jb init_loop
 # Linear biases start at zero; weight samples retain deterministic LCG order.
 mov qword ptr [rip+ni],0
init_bias_node:
 NODE
 lea rdx,[rip+kinds]
 cmp qword ptr [rdx+rax*8],1
 je init_bias_next
 xor ecx,ecx
init_bias_output:
 mov rax,r10
 inc rax
 imul rax,rcx
 add rax,r8
 add rax,r10
 lea rdx,[rip+weights]
 mov qword ptr [rdx+rax*8],0
 inc rcx
 cmp rcx,r11
 jb init_bias_output
init_bias_next:
 inc qword ptr [rip+ni]
 mov rax,[rip+ni]
 cmp rax,[rip+nodes]
 jb init_bias_node
 call batch
 movsd xmm0,[rip+loss]
 movsd [rip+initial],xmm0
 call finite
 test eax,eax
 jnz fail
 cmp qword ptr [rip+checkmode],0
 jne gradient_check
 movsd xmm0,[rip+one]
 movsd [rip+power1],xmm0
 movsd [rip+power2],xmm0
train_epochs:
 movsd xmm0,[rip+power1]
 mulsd xmm0,[rip+beta1]
 movsd [rip+power1],xmm0
 movsd xmm0,[rip+power2]
 mulsd xmm0,[rip+beta2]
 movsd [rip+power2],xmm0
 mov qword ptr [rip+pi],0
adam_loop:
 mov rax,[rip+pi]
 lea rdx,[rip+grad]
 movsd xmm0,[rdx+rax*8]
 lea rdx,[rip+moment1]
 movsd xmm1,[rdx+rax*8]
 mulsd xmm1,[rip+beta1]
 movapd xmm2,xmm0
 mulsd xmm2,[rip+b1step]
 addsd xmm1,xmm2
 movsd [rdx+rax*8],xmm1
 lea rdx,[rip+moment2]
 movsd xmm2,[rdx+rax*8]
 mulsd xmm2,[rip+beta2]
 mulsd xmm0,xmm0
 mulsd xmm0,[rip+b2step]
 addsd xmm2,xmm0
 movsd [rdx+rax*8],xmm2
 movsd xmm3,[rip+one]
 subsd xmm3,[rip+power1]
 divsd xmm1,xmm3
 movsd xmm3,[rip+one]
 subsd xmm3,[rip+power2]
 divsd xmm2,xmm3
 sqrtsd xmm2,xmm2
 addsd xmm2,[rip+epsilon]
 divsd xmm1,xmm2
 lea rdx,[rip+weights]
 movsd xmm0,[rdx+rax*8]
 movapd xmm2,xmm0
 mulsd xmm2,[rip+decay]
 addsd xmm1,xmm2
 mulsd xmm1,[rip+lr]
 subsd xmm0,xmm1
 call finite
 test eax,eax
 jnz fail
 mov rax,[rip+pi]
 movsd [rdx+rax*8],xmm0
 inc qword ptr [rip+pi]
 mov rax,[rip+pi]
 cmp rax,[rip+params]
 jb adam_loop
 call batch
 inc qword ptr [rip+epoch]
 mov rax,[rip+epoch]
 cmp rax,[rip+epochs]
 jb train_epochs
 movsd xmm0,[rip+loss]
 call finite
 test eax,eax
 jnz fail
 call save_weights
 test eax,eax
 jnz fail
 lea rdi,[rip+report]
 movsd xmm0,[rip+initial]
 movsd xmm1,[rip+loss]
 mov rsi,[rip+epochs]
 mov rdx,[rip+rows]
 mov rcx,[rip+params]
 mov eax,2
 call printf
 xor eax,eax
 jmp done
fail:
 # Close every opened file on failure, including partially written artifacts.
 mov rdi,[rip+script]
 test rdi,rdi
 jz 1f
 call fclose
1: mov qword ptr [rip+script],0
 mov rdi,[rip+csvfile]
 test rdi,rdi
 jz 2f
 call fclose
2: mov qword ptr [rip+csvfile],0
 mov rdi,[rip+savefile]
 test rdi,rdi
 jz 3f
 call fclose
3: mov qword ptr [rip+savefile],0
 lea rdi,[rip+error]
 xor eax,eax
 call printf
 mov eax,1
done:
 mov qword ptr [rip+checkmode],0
 add rsp,16
 LEAVE
# Average MSE over rows and both outputs; dL/dprediction = residual/rows.
batch:
 ENTER
 lea rdi,[rip+grad]
 xor eax,eax
 mov ecx,2048
 rep stosq
 mov qword ptr [rip+loss],0
 mov qword ptr [rip+ri],0
 cvtsi2sd xmm0,qword ptr [rip+rows]
 movsd xmm1,[rip+one]
 divsd xmm1,xmm0
 movsd [rip+factor],xmm1
batch_row:
 lea rdi,[rip+deltas]
 xor eax,eax
 mov ecx,144
 rep stosq
 mov rax,[rip+ri]
 shl rax,5
 lea rdx,[rip+data]
 movsd xmm0,[rdx+rax]
 movsd [rip+acts],xmm0
 movsd xmm0,[rdx+rax+8]
 movsd [rip+acts+8],xmm0
 mov qword ptr [rip+ni],0
forward_node:
 NODE
 lea rdx,[rip+kinds]
 cmp qword ptr [rdx+rax*8],1
 je forward_tanh
 mov qword ptr [rip+oi],0
forward_output:
 NODE
 mov rax,[rip+oi]
 mov rcx,r10
 inc rcx
 imul rcx,rax
 add rcx,r8
 add rcx,r10
 lea rdx,[rip+weights]
 movsd xmm0,[rdx+rcx*8]
 movsd [rip+sum],xmm0
 mov qword ptr [rip+ii],0
forward_input:
 NODE
 mov rax,[rip+oi]
 mov rcx,r10
 inc rcx
 imul rcx,rax
 add rcx,r8
 add rcx,[rip+ii]
 lea rdx,[rip+weights]
 movsd xmm0,[rdx+rcx*8]
 lea rdx,[rip+acts]
 add rdx,r9
 mov rax,[rip+ii]
 mulsd xmm0,[rdx+rax*8]
 addsd xmm0,[rip+sum]
 movsd [rip+sum],xmm0
 inc qword ptr [rip+ii]
 mov rax,[rip+ii]
 cmp rax,r10
 jb forward_input
 lea rdx,[rip+acts+128]
 add rdx,r9
 mov rax,[rip+oi]
 movsd [rdx+rax*8],xmm0
 inc qword ptr [rip+oi]
 mov rax,[rip+oi]
 cmp rax,r11
 jb forward_output
 jmp forward_next
forward_tanh:
 mov qword ptr [rip+oi],0
1: NODE
 lea rdx,[rip+acts]
 add rdx,r9
 mov rax,[rip+oi]
 movsd xmm0,[rdx+rax*8]
 call tanh
 NODE
 lea rdx,[rip+acts+128]
 add rdx,r9
 mov rax,[rip+oi]
 movsd [rdx+rax*8],xmm0
 inc qword ptr [rip+oi]
 mov rax,[rip+oi]
 cmp rax,r11
 jb 1b
forward_next:
 inc qword ptr [rip+ni]
 mov rax,[rip+ni]
 cmp rax,[rip+nodes]
 jb forward_node
 # Output residual and seed reverse graph.
 shl rax,7
 lea rdx,[rip+acts]
 add rdx,rax
 lea rsi,[rip+deltas]
 add rsi,rax
 mov rax,[rip+ri]
 shl rax,5
 lea rdi,[rip+data+16]
 add rdi,rax
 xor ecx,ecx
2: movsd xmm0,[rdx+rcx*8]
 subsd xmm0,[rdi+rcx*8]
 movapd xmm1,xmm0
 mulsd xmm1,xmm1
 mulsd xmm1,[rip+half]
 mulsd xmm1,[rip+factor]
 addsd xmm1,[rip+loss]
 movsd [rip+loss],xmm1
 mulsd xmm0,[rip+factor]
 movsd [rsi+rcx*8],xmm0
 inc ecx
 cmp ecx,2
 jb 2b
 mov rax,[rip+nodes]
 dec rax
 mov [rip+ni],rax
reverse_node:
 NODE
 lea rdx,[rip+kinds]
 cmp qword ptr [rdx+rax*8],1
 je reverse_tanh
 mov qword ptr [rip+oi],0
reverse_output:
 NODE
 mov rax,[rip+oi]
 lea rdx,[rip+deltas+128]
 add rdx,r9
 movsd xmm0,[rdx+rax*8]
 movsd [rip+sum],xmm0
 mov rcx,r10
 inc rcx
 imul rcx,rax
 add rcx,r8
 add rcx,r10
 lea rdx,[rip+grad]
 addsd xmm0,[rdx+rcx*8]
 movsd [rdx+rcx*8],xmm0
 mov qword ptr [rip+ii],0
reverse_input:
 NODE
 mov rax,[rip+oi]
 mov rcx,r10
 inc rcx
 imul rcx,rax
 add rcx,r8
 add rcx,[rip+ii]
 mov rax,[rip+ii]
 lea rdx,[rip+acts]
 add rdx,r9
 movsd xmm0,[rdx+rax*8]
 mulsd xmm0,[rip+sum]
 lea rdx,[rip+grad]
 addsd xmm0,[rdx+rcx*8]
 movsd [rdx+rcx*8],xmm0
 lea rdx,[rip+weights]
 movsd xmm0,[rdx+rcx*8]
 mulsd xmm0,[rip+sum]
 lea rdx,[rip+deltas]
 add rdx,r9
 addsd xmm0,[rdx+rax*8]
 movsd [rdx+rax*8],xmm0
 inc qword ptr [rip+ii]
 mov rax,[rip+ii]
 cmp rax,r10
 jb reverse_input
 inc qword ptr [rip+oi]
 mov rax,[rip+oi]
 cmp rax,r11
 jb reverse_output
 jmp reverse_next
reverse_tanh:
 xor ecx,ecx
 lea rdx,[rip+acts+128]
 add rdx,r9
 lea rsi,[rip+deltas+128]
 add rsi,r9
 lea rdi,[rip+deltas]
 add rdi,r9
3: movsd xmm0,[rdx+rcx*8]
 mulsd xmm0,xmm0
 movsd xmm1,[rip+one]
 subsd xmm1,xmm0
 mulsd xmm1,[rsi+rcx*8]
 movsd [rdi+rcx*8],xmm1
 inc rcx
 cmp rcx,r11
 jb 3b
reverse_next:
 dec qword ptr [rip+ni]
 jns reverse_node
 inc qword ptr [rip+ri]
 mov rax,[rip+ri]
 cmp rax,[rip+rows]
 jb batch_row
 LEAVE
# Independent central finite differences of the scalar loss at initialization.
# batch recomputes analytic grads, so save the target analytic scalar first.
gradient_check:
 mov qword ptr [rip+pi],0
check_param:
 call batch
 mov rax,[rip+pi]
 lea rdx,[rip+grad]
 movsd xmm0,[rdx+rax*8]
 movsd [rip+scratch],xmm0
 lea rdx,[rip+weights]
 movsd xmm0,[rdx+rax*8]
 movsd [rip+savedweight],xmm0
 addsd xmm0,[rip+fdstep]
 movsd [rdx+rax*8],xmm0
 call batch
 movsd xmm0,[rip+loss]
 movsd [rip+plusloss],xmm0
 mov rax,[rip+pi]
 lea rdx,[rip+weights]
 movsd xmm0,[rip+savedweight]
 subsd xmm0,[rip+fdstep]
 movsd [rdx+rax*8],xmm0
 call batch
 movsd xmm0,[rip+plusloss]
 subsd xmm0,[rip+loss]
 divsd xmm0,[rip+fdstep]
 divsd xmm0,[rip+two]
 subsd xmm0,[rip+scratch]
 andpd xmm0,[rip+absmask]
 call finite
 test eax,eax
 jnz fail
 ucomisd xmm0,[rip+fdtol]
 ja fail
 maxsd xmm0,[rip+maxerr]
 movsd [rip+maxerr],xmm0
 mov rax,[rip+pi]
 lea rdx,[rip+weights]
 movsd xmm0,[rip+savedweight]
 movsd [rdx+rax*8],xmm0
 inc qword ptr [rip+pi]
 mov rax,[rip+pi]
 cmp rax,[rip+params]
 jb check_param
 lea rdi,[rip+checkreport]
 movsd xmm0,[rip+maxerr]
 mov rsi,[rip+params]
 mov eax,1
 call printf
 xor eax,eax
 jmp done
save_weights:
 ENTER
 lea rdi,[rip+savepath]
 lea rsi,[rip+writemode]
 call fopen
 test rax,rax
 jz save_fail
 mov [rip+savefile],rax
 mov rdi,rax
 lea rsi,[rip+artifact]
 mov rdx,[rip+nodes]
 mov rcx,[rip+params]
 xor eax,eax
 call fprintf
 test eax,eax
 js save_fail
 mov qword ptr [rip+ni],0
save_node:
 NODE
 mov rcx,rax
 lea rdx,[rip+kinds]
 mov rcx,[rdx+rax*8]
 mov rdx,rax
 mov rdi,[rip+savefile]
 lea rsi,[rip+nodefmt]
 sub rsp,16
 mov [rsp],r8
 mov r8,r10
 mov r9,r11
 xor eax,eax
 call fprintf
 add rsp,16
 test eax,eax
 js save_fail
 inc qword ptr [rip+ni]
 mov rax,[rip+ni]
 cmp rax,[rip+nodes]
 jb save_node
 mov qword ptr [rip+pi],0
save_param:
 mov rdx,[rip+pi]
 lea rax,[rip+weights]
 movsd xmm0,[rax+rdx*8]
 mov rdi,[rip+savefile]
 lea rsi,[rip+weightfmt]
 mov eax,1
 call fprintf
 test eax,eax
 js save_fail
 inc qword ptr [rip+pi]
 mov rax,[rip+pi]
 cmp rax,[rip+params]
 jb save_param
 mov rdi,[rip+savefile]
 call fclose
 mov qword ptr [rip+savefile],0
 test eax,eax
 setne al
 movzx eax,al
 LEAVE
save_fail:
 mov eax,1
 LEAVE
.section .note.GNU-stack,"",@progbits
