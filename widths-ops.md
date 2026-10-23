# Weight widths

Method: every block of every weight tensor is read from the file; the block's float scale and any K-quant minimum are factored out and the remaining integers are measured (largest magnitude in bits, plus one when any is negative). Tensors named token_embd and per_layer_token_embd are lookups, not weighted sums, and are skipped. IQ grids are the GGML grid magnitudes (IQ2_XS 8/25/43, IQ3_XXS 4..62) with the block's sign bits. A signed block counts its largest magnitude plus a sign bit, so a Q6_K block holding -32 is 7 bits. The recipe decoder check rebuilds the first block from its scale, offset and integers and compares it with the host decoder's values; a MISMATCH marks a tensor whose factorization differs from the host decoder.

Activation width: 8 bits (signed). Accumulator: s32 for the XMAD design, f32 for the current kernels.

Provenance: widths, multiply-add counts, sum lengths and the router picks are derived from the files. Instruction counts per multiply-add are measured from compiled code (the sections below); every instruction count in the tables is a derived count times a measured one. No estimate remains.

## Compiled inner loops

Each kernel is LLVM IR that Recipe generates, compiled by its NVIDIA path (clang and llc to PTX for sm_52, then ptxas -c --disable-optimizer-constants -O1), and disassembled with cuobjdump -sass. The counted loop is the innermost loop with the multiply-adds; every instruction of its range counts, NOP padding excluded, so loads, address arithmetic, the loop branch and the scoreboard waits (DEPBAR) are in. Per-row work outside that loop (staging the activations, the cross-lane reduction, the output store) is amortized over the row and not counted. Instructions are per thread; the loop runs one position.

### Today: position-batched matvec (fp32 FFMA, `span_matvec_function`, one position)

The task loop of the generated kernel at 2560 inputs with run-time rows; one pass is `unroll` tasks of `task` values. Float formats use the same kernels in both designs.

| format | SASS instructions per pass | multiply-adds per pass | instructions per multiply-add |
|---|---|---|---|
| F32 | 42 | 16 | 2.625 |
| F16 | 119 | 32 | 3.719 |
| Q8_0 | 352 | 64 | 5.500 |
| Q4_K | 381 | 64 | 5.953 |
| Q5_K | 463 | 64 | 7.234 |
| Q6_K | 502 | 64 | 7.844 |
| IQ2_XS | 608 | 64 | 9.500 |
| IQ3_XXS | 631 | 64 | 9.859 |
| IQ4_NL | 1021 | 64 | 15.953 |
| BF16 | 119 | 32 | 3.719 |

Instructions per multiply-add by opcode and modifiers:

- F32: FFMA 1.0000, FADD 0.5000, LDG.E.CI.128 0.2500, LDS.U.128 0.2500, DEPBAR.LE 0.1875, IADD 0.1250, IADD.X 0.1250, BRA 0.0625, IADD32I 0.0625, ISETP.NE.U32.AND 0.0625
- F16: F2F.F32.F16 1.0000, FFMA 1.0000, FADD 0.3750, LDS.U.128 0.2500, IADD32I 0.1875, ISCADD 0.1250, LDG.E.CI.128 0.1250, DEPBAR.LE 0.0938, IADD.X 0.0938, ISET.LT.U32.AND 0.0625, ISETP.GE.U32.AND 0.0625, LOP.AND 0.0625, LOP32I.AND 0.0625, SHL 0.0625, SHR.U32 0.0625, BRA 0.0312, IADD 0.0312, ISETP.NE.U32.AND 0.0312
- Q8_0: FFMA 1.0312, FADD32I 1.0000, LOP32I.OR 0.7500, BFE.U32 0.5000, LDG.E.CI 0.2812, LOP32I.AND 0.2812, LDS.U.128 0.2500, LEA.HI 0.2500, LOP32I.XOR 0.2500, PRMT.F4E 0.2500, FADD 0.0938, IADD 0.0781, XMAD 0.0781, IADD.X 0.0625, IADD32I 0.0625, MOV32I 0.0469, F2F.F32.F16 0.0312, LDG.E.CI.U16 0.0312, XMAD.PSL 0.0312, BRA 0.0156, IADD3.RS 0.0156, IADD32I.X 0.0156, ISET.LT.U32.AND 0.0156, ISETP.GE.U32.AND 0.0156, ISETP.NE.U32.AND 0.0156, LOP.AND 0.0156, SHL 0.0156, XMAD.CHI 0.0156
- Q4_K: FFMA 2.0000, FADD 1.0469, LOP32I.OR 0.8750, BFE.U32 0.7812, LOP32I.AND 0.2812, LDS.U.128 0.2500, SHR.U32 0.1562, LEA.HI 0.1250, FMUL 0.0625, I2F.F32.U32 0.0625, LOP.OR 0.0625, IADD.X 0.0469, LDG.E.CI.128 0.0469, F2F.F32.F16 0.0312, IADD 0.0312, IADD32I 0.0312, BRA 0.0156, DEPBAR.LE 0.0156, ISETP.NE.U32.AND 0.0156, MOV32I 0.0156
- Q5_K: FFMA 2.0000, FADD 1.0469, LOP32I.OR 0.7500, LOP32I.AND 0.6562, BFE.U32 0.5312, SHR.U32 0.5312, LDS.U.128 0.2500, LEA.HI 0.2500, LOP3.LUT 0.2500, MOV32I 0.2500, SHL 0.2500, LDG.E.CI.128 0.0781, FMUL 0.0625, I2F.F32.U32 0.0625, LOP.OR 0.0625, IADD.X 0.0469, DEPBAR.LE 0.0312, F2F.F32.F16 0.0312, IADD 0.0312, IADD32I 0.0312, BRA 0.0156, ISETP.NE.U32.AND 0.0156
- Q6_K: FADD32I 1.1250, FFMA 1.1250, LOP32I.AND 0.8125, LOP32I.OR 0.7656, BFE.U32 0.5156, LDG.E.CI 0.3750, SHR.U32 0.3438, MOV32I 0.2812, LDS.U.128 0.2500, LEA.HI 0.2500, LOP3.LUT 0.2500, PRMT.F4E 0.2500, IADD 0.2031, FADD 0.1875, SHL 0.1875, IADD.X 0.1406, FMUL 0.1250, LOP32I.XOR 0.1250, IADD32I 0.1094, ISCADD 0.0781, DEPBAR.LE 0.0625, XMAD 0.0469, F2F.F32.F16 0.0312, IADD32I.X 0.0312, LDG.E.CI.U16 0.0312, BRA 0.0156, IADD3.RS 0.0156, ISET.LT.U32.AND 0.0156, ISETP.GE.U32.AND 0.0156, ISETP.NE.U32.AND 0.0156, LOP.AND 0.0156, LOP.OR 0.0156, XMAD.CHI 0.0156, XMAD.PSL 0.0156
- IQ2_XS: FADD 1.1875, FFMA 1.0625, SHL 0.9531, LOP32I.OR 0.8750, LOP3.LUT 0.7500, MOV32I 0.7031, SHR.U32 0.6875, LOP32I.AND 0.6406, BFE.U32 0.3750, LDS.U.128 0.2500, LOP.XOR 0.2500, IADD.X 0.2344, DEPBAR.LE 0.1719, ISCADD 0.1406, FMUL 0.1250, LDG.E.CI.64 0.1250, LEA.HI 0.1250, POPC 0.1250, IADD 0.1094, LDG.E.CI 0.0938, XMAD 0.0781, I2F.F32.U32 0.0625, IADD32I 0.0625, PRMT.F4E 0.0625, F2F.F32.F16 0.0312, LDG.E.CI.U16 0.0312, LDG.E.CI.U8 0.0312, XMAD.PSL 0.0312, BRA 0.0156, IADD3.RS 0.0156, IADD32I.X 0.0156, ISET.LT.U32.AND 0.0156, ISETP.GE.U32.AND 0.0156, ISETP.NE.U32.AND 0.0156, LOP.AND 0.0156, XMAD.CHI 0.0156
- IQ3_XXS: FADD 1.1250, FFMA 1.0312, SHL 1.0156, LOP3.LUT 0.7500, LOP32I.OR 0.7500, BFE.U32 0.7188, MOV32I 0.6719, SHR.U32 0.4844, LDG.E.CI 0.4062, LOP32I.AND 0.4062, IADD.X 0.3594, DEPBAR.LE 0.2812, ISCADD 0.2812, LDS.U.128 0.2500, LEA.HI 0.2500, LOP.XOR 0.2500, IADD 0.1250, POPC 0.1250, PRMT.F4E 0.0938, IADD32I 0.0781, XMAD 0.0781, FMUL 0.0625, F2F.F32.F16 0.0312, I2F.F32.U32 0.0312, IADD32I.X 0.0312, LDG.E.CI.U16 0.0312, XMAD.PSL 0.0312, BRA 0.0156, IADD3.RS 0.0156, ISET.LT.U32.AND 0.0156, ISETP.GE.U32.AND 0.0156, ISETP.NE.U32.AND 0.0156, LOP.AND 0.0156, XMAD.CHI 0.0156
- IQ4_NL: SHR.U32 2.7500, LOP32I.AND 2.1562, ISETP.NE.U32.AND 2.0156, SEL 2.0000, BFE.U32 1.6250, FFMA 1.0312, FADD32I 1.0000, LOP32I.XOR 1.0000, ISETP.GT.U32.AND 0.8750, LDS.U.128 0.2500, LDG.E.CI 0.1562, SHL 0.1406, ISETP.LT.AND 0.1250, PRMT.F4E 0.1250, FADD 0.0938, MOV32I 0.0938, IADD 0.0781, XMAD 0.0781, IADD.X 0.0625, IADD32I 0.0625, DEPBAR.LE 0.0312, F2F.F32.F16 0.0312, LDG.E.CI.U16 0.0312, XMAD.PSL 0.0312, BRA 0.0156, IADD3.RS 0.0156, IADD32I.X 0.0156, ISET.LT.U32.AND 0.0156, ISETP.GE.U32.AND 0.0156, LOP.AND 0.0156, XMAD.CHI 0.0156
- BF16: FFMA 1.0000, LOP32I.AND 0.5625, SHL 0.5625, FADD 0.3750, LDS.U.128 0.2500, IADD32I 0.1875, ISCADD 0.1250, LDG.E.CI.128 0.1250, DEPBAR.LE 0.0938, IADD.X 0.0938, ISET.LT.U32.AND 0.0625, ISETP.GE.U32.AND 0.0625, LOP.AND 0.0625, SHR.U32 0.0625, BRA 0.0312, IADD 0.0312, ISETP.NE.U32.AND 0.0312

### Least-instruction XMAD kernels (int8 activations in 16-bit lanes, s32 accumulators, one 16x16 multiply-add per term)

Each kernel decodes a block's weights into 16-bit lane operands with byte permutes and masks (grid and sign tables in shared memory for IQ2_XS and IQ3_XXS), multiplies lane pairs against the staged activations with 16x16 multiply-adds (XMAD), and applies each group's scale and the block scale in fp32 once per group and block. The activations are staged in the layout the decode pairs them in (int8 values in 16-bit lanes; 256 times the value where the weight lane is unscaled; group sums for K-quant minimums and the Q6_K offset). One pass is four blocks (128 values) of Q8_0 or IQ4_NL, whose rows of 640 inputs are not whole chunks; two blocks (64 values) for the Q8_0 rows of 320 inputs, loaded by words; one 256-value chunk of Q4_K or Q5_K; two chunks of Q6_K, IQ2_XS or IQ3_XXS, whose odd chunks start two bytes off a word. A kernel needs the inputs of a row to be a whole number of passes, and rows to start on 8 bytes (Q8_0 and IQ4_NL by four blocks), 16 bytes (Q4_K, Q5_K) or a word (the rest); a weight tensor that does not fit keeps today's kernel in the XMAD design and is listed.

| format | SASS instructions per pass | multiply-adds per pass | instructions per multiply-add |
|---|---|---|---|
| Q8_0 | 264 | 128 | 2.062 |
| Q4_K | 505 | 256 | 1.973 |
| Q5_K | 660 | 256 | 2.578 |
| Q6_K | 1458 | 512 | 2.848 |
| IQ2_XS | 1712 | 512 | 3.344 |
| IQ3_XXS | 1850 | 512 | 3.613 |
| IQ4_NL | 436 | 128 | 3.406 |
| Q8_0 (64-value pass) | 148 | 64 | 2.312 |

Instructions per multiply-add by opcode and modifiers:

- Q8_0: XMAD.S16.S16 1.0000, PRMT 0.5000, LDS.U.128 0.1328, DEPBAR.LE 0.1250, LDG.E.64 0.1172, F2F.F32.F16 0.0312, FFMA 0.0312, FMUL 0.0312, I2F.F32.S32 0.0312, IADD32I 0.0234, LDG.E.CI.64 0.0156, BRA 0.0078, IADD.X 0.0078, ISETP.NE.U32.AND 0.0078
- Q4_K: XMAD.S16.U16 1.0312, LOP32I.AND 0.5352, LDS.U.128 0.1289, FFMA 0.0430, I2F.F32.S32 0.0352, LDG.E.U.128 0.0312, DEPBAR.LE 0.0234, I2F.F32.U16 0.0234, PRMT 0.0156, SHR.U32 0.0156, FMUL 0.0117, IADD32I 0.0117, BFE.U32 0.0078, F2F.F32.F16 0.0078, LOP3.LUT 0.0078, MOV32I 0.0078, XMAD.PSL.CHI 0.0078, BRA 0.0039, I2F.F32.U32 0.0039, I2F.F32.U8 0.0039, IADD.X 0.0039, ISETP.NE.U32.AND 0.0039, LDG.E.CI.U.128 0.0039, LDS.U.32 0.0039
- Q5_K: XMAD.S16.U16 1.0312, LOP32I.AND 0.5352, SHR.U32 0.2969, LOP3.LUT 0.2578, LDS.U.128 0.1289, SHL 0.0625, FFMA 0.0430, LDG.E.U.128 0.0391, I2F.F32.S32 0.0352, DEPBAR.LE 0.0312, I2F.F32.U16 0.0234, PRMT 0.0156, IADD32I 0.0117, BFE.U32 0.0078, F2F.F32.F16 0.0078, FMUL 0.0078, MOV32I 0.0078, XMAD.PSL.CHI 0.0078, BRA 0.0039, I2F.F32.U32 0.0039, I2F.F32.U8 0.0039, IADD.X 0.0039, ISETP.NE.U32.AND 0.0039, LDG.E.CI.U.128 0.0039, LDS.U.32 0.0039
- Q6_K: XMAD.S16.U16 1.0000, LOP32I.AND 0.5000, LOP3.LUT 0.2500, LDG.E.CI 0.2051, SHR.U32 0.1875, LDS.U.128 0.1328, PRMT 0.1328, SHL 0.1250, FFMA 0.0703, I2F.F32.S32 0.0664, I2F.F32.S8 0.0625, XMAD.S16.S16 0.0625, DEPBAR.LE 0.0254, FMUL 0.0078, IADD32I 0.0059, F2F.F32.F16 0.0039, LDS.U.32 0.0039, BRA 0.0020, IADD.X 0.0020, ISETP.NE.U32.AND 0.0020
- IQ2_XS: XMAD.S16.S16 1.0000, PRMT 0.5352, LOP32I.AND 0.2578, IADD 0.2539, LDS.U.128 0.2500, LOP.XOR 0.2500, SHR.U32 0.1953, LDS.U.64 0.1250, LDG.E.CI 0.0723, FFMA 0.0703, I2F.F32.S32 0.0664, I2F.F32.U32 0.0625, SHL 0.0625, BFE.U32 0.0469, DEPBAR.LE 0.0410, IADD3 0.0273, FMUL 0.0078, IADD32I 0.0059, F2F.F32.F16 0.0039, LDS.U.32 0.0039, BRA 0.0020, IADD.X 0.0020, ISETP.NE.U32.AND 0.0020
- IQ3_XXS: XMAD.S16.S16 1.0000, PRMT 0.5469, LOP32I.AND 0.3750, SHR.U32 0.3125, IADD 0.2539, LDS.U.32 0.2539, LDS.U.128 0.2500, LOP.XOR 0.2500, LDG.E.CI 0.0957, SHL 0.0938, DEPBAR.LE 0.0410, FFMA 0.0391, I2F.F32.S32 0.0352, I2F.F32.U32 0.0312, IADD3 0.0117, FMUL 0.0078, IADD32I 0.0059, F2F.F32.F16 0.0039, BRA 0.0020, IADD.X 0.0020, ISETP.NE.U32.AND 0.0020
- IQ4_NL: PRMT 1.3125, XMAD.S16.S16 1.0000, LOP3.LUT 0.2500, LDS.U.128 0.1328, LOP32I.AND 0.1250, SHL 0.1250, SHR.U32 0.1250, DEPBAR.LE 0.0625, LDG.E.64 0.0547, F2F.F32.F16 0.0312, FFMA 0.0312, FMUL 0.0312, I2F.F32.S32 0.0312, MOV32I 0.0312, IADD32I 0.0234, LDG.E.CI.64 0.0156, BRA 0.0078, IADD.X 0.0078, ISETP.NE.U32.AND 0.0078
- Q8_0 (64-value pass): XMAD.S16.S16 1.0000, PRMT 0.5000, LDG.E.CI 0.2656, DEPBAR.LE 0.1875, LDS.U.128 0.1250, IADD32I 0.0469, F2F.F32.F16 0.0312, FFMA 0.0312, FMUL 0.0312, I2F.F32.S32 0.0312, BRA 0.0156, IADD.X 0.0156, ISETP.NE.U32.AND 0.0156, LDS.U.64 0.0156

### Kernel correctness

The CPU build of each kernel's IR (byte permutes in software) runs real rows of the target file against random int8 activations (first, middle and last row of the first tensor of the format) and is compared with the dot product of the decoded row: the GGML decode of the blocks, and the recipe host decoder. Errors are relative to the sum of absolute terms; the kernel passes within 1e-4.

| format | tensor | row | inputs | kernel | GGML decode | kernel error | host decoder | host error | result |
|---|---|---|---|---|---|---|---|---|---|
| Q8_0 | output_hc_down.weight | 0 | 10240 | -0.054996 | -0.054997 | 5.22e-9 | -0.054997 | 0.00e0 | ok |
| Q8_0 | output_hc_down.weight | 160 | 10240 | -1.348117 | -1.348118 | 6.19e-9 | -1.348118 | 0.00e0 | ok |
| Q8_0 | output_hc_down.weight | 319 | 10240 | -11.386510 | -11.386507 | 7.81e-9 | -11.386507 | 0.00e0 | ok |
| Q8_0 (64-value pass) | output_hc_up.weight | 0 | 320 | 0.488234 | 0.488234 | 3.94e-10 | 0.488234 | 0.00e0 | ok |
| Q8_0 (64-value pass) | output_hc_up.weight | 5120 | 320 | -2.709426 | -2.709426 | 6.98e-9 | -2.709426 | 0.00e0 | ok |
| Q8_0 (64-value pass) | output_hc_up.weight | 10239 | 320 | -0.126606 | -0.126606 | 8.21e-9 | -0.126606 | 0.00e0 | ok |
| Q4_K | output.weight | 0 | 2560 | 0.289968 | 0.289968 | 2.22e-9 | 0.289968 | 0.00e0 | ok |
| Q4_K | output.weight | 124160 | 2560 | 0.234388 | 0.234388 | 5.69e-9 | 0.234388 | 0.00e0 | ok |
| Q4_K | output.weight | 248319 | 2560 | -0.058112 | -0.058112 | 1.03e-9 | -0.058112 | 0.00e0 | ok |
| Q5_K | blk.0.attn_gate.weight | 0 | 2560 | -0.409114 | -0.409114 | 1.08e-9 | -0.409114 | 0.00e0 | ok |
| Q5_K | blk.0.attn_gate.weight | 3072 | 2560 | 0.574285 | 0.574285 | 3.06e-9 | 0.574285 | 0.00e0 | ok |
| Q5_K | blk.0.attn_gate.weight | 6143 | 2560 | -0.566564 | -0.566564 | 5.57e-10 | -0.566564 | 0.00e0 | ok |
| Q6_K | blk.0.ssm_out.weight | 0 | 6144 | -0.791421 | -0.791421 | 2.24e-10 | -0.791421 | 0.00e0 | ok |
| Q6_K | blk.0.ssm_out.weight | 1280 | 6144 | -0.546184 | -0.546184 | 3.06e-9 | -0.546184 | 0.00e0 | ok |
| Q6_K | blk.0.ssm_out.weight | 2559 | 6144 | -0.126686 | -0.126686 | 3.34e-10 | -0.126686 | 0.00e0 | ok |
| IQ2_XS | blk.0.ffn_gate_exps.weight | 0 | 2560 | -0.048625 | -0.048625 | 1.85e-11 | -0.005897 | 2.14e-3 | kernel matches the GGML decode; the host decoder differs (recipe-dev#1110) |
| IQ2_XS | blk.0.ffn_gate_exps.weight | 163840 | 2560 | 0.337057 | 0.337057 | 4.08e-10 | 0.039050 | 1.73e-2 | kernel matches the GGML decode; the host decoder differs (recipe-dev#1110) |
| IQ2_XS | blk.0.ffn_gate_exps.weight | 327679 | 2560 | -0.062102 | -0.062102 | 3.46e-10 | -0.006994 | 4.57e-3 | kernel matches the GGML decode; the host decoder differs (recipe-dev#1110) |
| IQ3_XXS | blk.2.ffn_gate_exps.weight | 0 | 2560 | 0.857196 | 0.857196 | 1.14e-11 | 0.213543 | 4.05e-2 | kernel matches the GGML decode; the host decoder differs (recipe-dev#1110) |
| IQ3_XXS | blk.2.ffn_gate_exps.weight | 163840 | 2560 | -0.750884 | -0.750884 | 1.98e-9 | -0.185386 | 4.26e-2 | kernel matches the GGML decode; the host decoder differs (recipe-dev#1110) |
| IQ3_XXS | blk.2.ffn_gate_exps.weight | 327679 | 2560 | 0.174005 | 0.174005 | 1.58e-9 | 0.042909 | 1.09e-2 | kernel matches the GGML decode; the host decoder differs (recipe-dev#1110) |
| IQ4_NL | blk.0.ffn_down_exps.weight | 0 | 640 | 0.170487 | 0.170486 | 5.77e-9 | 0.170486 | 0.00e0 | ok |
| IQ4_NL | blk.0.ffn_down_exps.weight | 655360 | 640 | -0.148682 | -0.148682 | 6.38e-10 | -0.148682 | 0.00e0 | ok |
| IQ4_NL | blk.0.ffn_down_exps.weight | 1310719 | 640 | -0.369220 | -0.369220 | 1.25e-8 | -0.369220 | 0.00e0 | ok |

## target: /mnt/sentry-nfs/flash-next-q2/Qwen3.8-Flash-Next-UD-Q2_K_XL-00001-of-00003.gguf

### Weights by block value width, per tensor (routed expert tensors summed over their experts)

| tensor | format | weights | value width: weights | sub-scale width: groups | sub-offset width: groups | recipe decoder check |
|---|---|---|---|---|---|---|
| output.weight | Q4_K | 635699200 | 4:635699200 | 3:11 4:1299 5:539336 6:19324954 | 2:4 3:369 4:30332 5:2643637 6:17191258 | ok |
| output_hc_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| output_hc_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.0.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:15 3:37 4:971 5:34083 6:456414 | 1:2 2:22 3:381 4:5163 5:89177 6:396775 | ok |
| blk.0.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:1 3:176 4:2825 5:68261 6:747937 | 1:3 2:50 3:1085 4:11196 5:166924 6:639942 | ok |
| blk.0.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.0.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.0.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1488 6:25976640 7:812882672 | 1:16437 2:707769 3:16690929 4:35013153 | 0:52428288 | MISMATCH 7.60e0 |
| blk.0.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.0.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:12 3:142 4:955 5:6026 6:44065 | 1:5 2:87 3:408 4:1670 5:10496 6:38534 | ok |
| blk.0.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1776 6:26654048 7:812204976 | 1:7316 2:494620 3:15768338 4:36158329 | 0:52428603 | MISMATCH 7.60e0 |
| blk.0.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:15 3:71 4:769 5:6347 6:43998 | 1:6 2:34 3:263 4:1572 5:11483 6:37842 | ok |
| blk.0.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.0.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.0.hc_attn_up.weight | Q8_0 | 3276800 | 7:96 8:3276704 |  |  | ok |
| blk.0.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.0.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.0.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.0.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.0.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.0.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.0.ssm_out.weight | Q6_K | 15728640 | 6:5987152 7:9741488 | 2:22 3:497 4:4032 5:32271 6:198004 7:428721 8:257450 9:62043 | 0:983040 | ok |
| blk.1.attn_gate.weight | Q5_K | 15728640 | 4:128 5:15728512 | 1:8 2:38 3:443 4:5646 5:80194 6:405111 | 0:1 1:23 2:213 3:2200 4:18396 5:138286 6:332321 | ok |
| blk.1.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 0:240 1:1 2:22 3:654 4:7992 5:128700 6:681431 | 1:26 2:506 3:3779 4:29327 5:228112 6:557290 | ok |
| blk.1.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.1.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.1.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1712 6:28131328 7:810727760 | 1:17810 2:387677 3:13882543 4:38138923 | 0:52426953 | MISMATCH 7.60e0 |
| blk.1.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.1.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:5 3:164 4:1313 5:9260 6:40458 | 1:1 2:100 3:576 4:2647 5:13297 6:34579 | ok |
| blk.1.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1744 6:28601248 7:810257808 | 1:10495 2:280132 3:13250534 4:38886768 | 0:52427929 | MISMATCH 7.60e0 |
| blk.1.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:13 3:99 4:850 5:8169 6:42069 | 1:6 2:52 3:327 4:2237 5:12913 6:35665 | ok |
| blk.1.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.1.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.1.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.1.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.1.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.1.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.1.ple_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.1.ple_key.weight | Q8_0 | 26214400 | 8:26214400 |  |  | ok |
| blk.1.ple_value.weight | Q8_0 | 6553600 | 8:6553600 |  |  | ok |
| blk.1.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.1.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.1.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.1.ssm_out.weight | Q6_K | 15728640 | 6:5976800 7:9751840 | 2:19 3:210 4:1763 5:15805 6:150688 7:442724 8:309667 9:62164 | 0:983040 | ok |
| blk.2.attn_gate.weight | Q6_K | 15728640 | 6:6009392 7:9719248 | 3:54 4:1520 5:17780 6:172289 7:442598 8:286246 9:62073 | 0:982560 | ok |
| blk.2.attn_qkv.weight | Q6_K | 26214400 | 6:9985120 7:16229280 | 2:18 3:428 4:4127 5:34831 6:290484 7:731993 8:472798 9:103401 | 0:1638080 | ok |
| blk.2.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:32 8:838860768 |  |  | ok |
| blk.2.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.2.ffn_gate_exps.weight | IQ3_XXS | 838860800 | 6:32 7:838860768 | 1:3376 2:51980 3:3766603 4:22392167 | 0:26214126 | MISMATCH 3.13e0 |
| blk.2.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.2.ffn_gate_shexp.weight | Q6_K | 1638400 | 6:628608 7:1009792 | 1:2 2:25 3:197 4:1573 5:9037 6:27809 7:38749 8:18555 9:6452 | 0:102399 | ok |
| blk.2.ffn_up_exps.weight | IQ3_XXS | 838860800 | 6:96 7:838860704 | 1:2137 2:34288 3:3518319 4:22659469 | 0:26214213 | MISMATCH 3.13e0 |
| blk.2.ffn_up_shexp.weight | Q6_K | 1638400 | 6:622960 7:1015440 | 2:18 3:135 4:1221 5:7346 6:27703 7:40390 8:19148 9:6439 | 0:102400 | ok |
| blk.2.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.2.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.2.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.2.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.2.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.2.hc_ffn_up.weight | Q8_0 | 3276800 | 7:32 8:3276768 |  |  | ok |
| blk.2.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.2.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.2.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.2.ssm_out.weight | Q6_K | 15728640 | 6:5965056 7:9763584 | 2:9 3:239 4:1774 5:12683 6:147885 7:446606 8:311711 9:62133 | 0:983040 | ok |
| blk.3.attn_k.weight | Q6_K | 1310720 | 6:505312 7:805408 | 3:5 4:53 5:2513 6:18821 7:35660 8:19701 9:5167 | 0:81920 | ok |
| blk.3.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 3:41 4:796 5:26531 6:464152 | 2:25 3:288 4:3436 5:86491 6:401280 | ok |
| blk.3.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 3:47 4:3141 5:89487 6:890365 | 1:1 2:16 3:995 4:17124 5:205460 6:759444 | ok |
| blk.3.attn_v.weight | Q6_K | 1310720 | 6:498000 7:812720 | 2:8 3:89 4:565 5:4370 6:20987 7:33809 8:16944 9:5148 | 0:81920 | ok |
| blk.3.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.3.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.3.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1776 6:28146560 7:810712464 | 1:6065 2:214422 3:12701384 4:39506352 | 0:52428223 | MISMATCH 7.60e0 |
| blk.3.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.3.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:26 4:301 5:5350 6:45523 | 2:13 3:90 4:866 5:11704 6:38527 | ok |
| blk.3.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1648 6:28561088 7:810298064 | 1:5064 2:173014 3:12244518 4:40005683 | 0:52428279 | MISMATCH 7.60e0 |
| blk.3.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:36 4:254 5:5712 6:45198 | 2:7 3:119 4:1014 5:12257 6:37803 | ok |
| blk.3.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.3.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.3.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.3.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.3.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.3.hc_ffn_up.weight | Q8_0 | 3276800 | 7:64 8:3276736 |  |  | ok |
| blk.3.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.3.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.4.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:144 4:2063 5:51978 6:437335 | 1:1 2:50 3:777 4:8704 5:110427 6:371561 | ok |
| blk.4.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:7 3:253 4:3855 5:88268 6:726817 | 2:126 3:1391 4:15890 5:187858 6:613935 | ok |
| blk.4.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:288 8:838860512 |  |  | ok |
| blk.4.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.4.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1616 6:28497216 7:810361968 | 1:6223 2:233862 3:12685183 4:39503179 | 0:52428447 | MISMATCH 7.60e0 |
| blk.4.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.4.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:5 3:43 4:255 5:5189 6:45708 | 2:17 3:79 4:817 5:12149 6:38138 | ok |
| blk.4.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1872 6:28936480 7:809922448 | 1:4667 2:185008 3:12201052 4:40037795 | 0:52428522 | MISMATCH 7.60e0 |
| blk.4.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:7 3:56 4:267 5:5764 6:45106 | 2:16 3:98 4:1024 5:12666 6:37396 | ok |
| blk.4.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.4.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.4.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.4.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.4.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.4.hc_ffn_up.weight | Q8_0 | 3276800 | 7:32 8:3276768 |  |  | ok |
| blk.4.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.4.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.4.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.4.ssm_out.weight | Q6_K | 15728640 | 6:5922496 7:9806144 | 2:17 3:245 4:2037 5:14844 6:151734 7:443833 8:308222 9:62108 | 0:983040 | ok |
| blk.5.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:12 3:144 4:2244 5:54208 6:434912 | 1:6 2:64 3:809 4:9224 5:112888 6:368529 | ok |
| blk.5.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 0:4 1:3 2:30 3:725 4:8805 5:111891 6:697742 | 1:6 2:257 3:3435 4:26511 5:205804 6:583187 | ok |
| blk.5.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.5.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.5.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1568 6:28876496 7:809982736 | 1:14428 2:254897 3:12412591 4:39743698 | 0:52425614 | MISMATCH 7.60e0 |
| blk.5.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.5.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:13 3:89 4:652 5:5971 6:44475 | 1:9 2:42 3:288 4:1523 5:11808 6:37530 | ok |
| blk.5.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1824 6:29139120 7:809719856 | 1:11556 2:238494 3:12070513 4:40105002 | 0:52425565 | MISMATCH 7.60e0 |
| blk.5.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:28 3:119 4:492 5:5866 6:44695 | 0:1 1:17 2:95 3:233 4:1334 5:12590 6:36930 | ok |
| blk.5.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.5.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.5.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.5.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.5.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.5.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.5.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.5.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.5.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.5.ssm_out.weight | Q6_K | 15728640 | 6:5932064 7:9796576 | 2:52 3:531 4:2987 5:17388 6:159543 7:441549 8:298871 9:62119 | 0:983040 | ok |
| blk.6.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:5 3:167 4:2187 5:48212 6:440949 | 2:77 3:727 4:7670 5:109745 6:373301 | ok |
| blk.6.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:28 3:876 4:8928 5:115452 6:693916 | 1:10 2:336 3:3774 4:26467 5:213951 6:574662 | ok |
| blk.6.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.6.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.6.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1552 6:29191216 7:809668032 | 1:10720 2:260214 3:12326009 4:39831080 | 0:52428023 | MISMATCH 7.60e0 |
| blk.6.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.6.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:36 4:445 5:6760 6:43959 | 2:15 3:223 4:1375 5:12241 6:37346 | ok |
| blk.6.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1872 6:29607872 7:809251056 | 1:8298 2:194978 3:11723262 4:40501578 | 0:52428116 | MISMATCH 7.60e0 |
| blk.6.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:7 3:31 4:390 5:6940 6:43832 | 1:2 2:10 3:128 4:1326 5:13168 6:36566 | ok |
| blk.6.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.6.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.6.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.6.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.6.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.6.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.6.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.6.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.6.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.6.ssm_out.weight | Q6_K | 15728640 | 6:5923472 7:9805168 | 1:3 2:54 3:371 4:2301 5:16943 6:160029 7:442911 8:298330 9:62098 | 0:983040 | ok |
| blk.7.attn_k.weight | Q6_K | 1310720 | 6:505872 7:804848 | 3:5 4:583 5:5707 6:21695 7:32886 8:15882 9:5162 | 0:81920 | ok |
| blk.7.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:3 3:81 4:1034 5:25962 6:464440 | 2:59 3:471 4:3926 5:83195 6:403869 | ok |
| blk.7.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 3:41 4:4287 5:110811 6:867901 | 2:27 3:1305 4:21990 5:225990 6:733728 | ok |
| blk.7.attn_v.weight | Q6_K | 1310720 | 6:502688 7:808032 | 2:6 3:158 4:918 5:4812 6:19991 7:33524 8:17357 9:5154 | 0:81920 | ok |
| blk.7.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:96 8:838860704 |  |  | ok |
| blk.7.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.7.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1760 6:29677824 7:809181216 | 1:7366 2:178845 3:11477669 4:40764507 | 0:52428387 | MISMATCH 7.60e0 |
| blk.7.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.7.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:19 4:331 5:5943 6:44906 | 3:97 4:1177 5:11847 6:38079 | ok |
| blk.7.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1808 6:29898464 7:808960528 | 1:5898 2:150764 3:11178554 4:41093288 | 0:52428504 | MISMATCH 7.60e0 |
| blk.7.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:29 4:322 5:6188 6:44661 | 1:1 2:11 3:125 4:1172 5:12190 6:37701 | ok |
| blk.7.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.7.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.7.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.7.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.7.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.7.hc_ffn_up.weight | Q8_0 | 3276800 | 7:384 8:3276416 |  |  | ok |
| blk.7.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.7.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.8.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:82 4:2303 5:60091 6:429044 | 2:30 3:780 4:10495 5:123496 6:356719 | ok |
| blk.8.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 1:6 2:34 3:535 4:6813 5:110898 6:700914 | 1:20 2:237 3:2912 4:24889 5:213190 6:577952 | ok |
| blk.8.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.8.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.8.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1744 6:29620112 7:809238944 | 1:2815 2:129165 3:11272602 4:41024105 | 0:52428687 | MISMATCH 7.60e0 |
| blk.8.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.8.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:6 4:242 5:3961 6:46991 | 2:2 3:100 4:629 5:9829 6:40640 | ok |
| blk.8.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1856 6:29711552 7:809147392 | 1:2658 2:119198 3:11151053 4:41155761 | 0:52428670 | MISMATCH 7.60e0 |
| blk.8.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:12 4:202 5:3839 6:47147 | 2:5 3:54 4:633 5:10012 6:40496 | ok |
| blk.8.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.8.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.8.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.8.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.8.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.8.hc_ffn_up.weight | Q8_0 | 3276800 | 7:2144 8:3274656 |  |  | ok |
| blk.8.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.8.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.8.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.8.ssm_out.weight | Q6_K | 15728640 | 6:5966544 7:9762096 | 1:1 2:52 3:212 4:1216 5:10141 6:139197 7:448569 8:321411 9:62241 | 0:983040 | ok |
| blk.9.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:39 4:659 5:31730 6:459092 | 2:13 3:229 4:3847 5:90160 6:397271 | ok |
| blk.9.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:6 3:473 4:5812 5:84361 6:728548 | 1:2 2:201 3:2235 4:16330 5:181537 6:618895 | ok |
| blk.9.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.9.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.9.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1632 6:28836528 7:810022640 | 1:3201 2:158222 3:11953224 4:40313948 | 0:52428595 | MISMATCH 7.60e0 |
| blk.9.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.9.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:3 3:15 4:105 5:3133 6:47944 | 1:1 2:8 3:46 4:441 5:9043 6:41661 | ok |
| blk.9.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:2160 6:28933328 7:809925312 | 1:2632 2:144771 3:11814698 4:40466514 | 0:52428615 | MISMATCH 7.60e0 |
| blk.9.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:3 3:24 4:124 5:3350 6:47699 | 2:13 3:51 4:522 5:9608 6:41006 | ok |
| blk.9.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.9.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.9.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.9.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.9.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.9.hc_ffn_up.weight | Q8_0 | 3276800 | 7:448 8:3276352 |  |  | ok |
| blk.9.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.9.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.9.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.9.ssm_out.weight | Q6_K | 15728640 | 6:5937472 7:9791168 | 2:9 3:168 4:1126 5:10457 6:139890 7:449626 8:319516 9:62248 | 0:983040 | ok |
| blk.10.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:92 4:1702 5:39827 6:449898 | 1:1 2:38 3:532 4:5922 5:95685 6:389342 | ok |
| blk.10.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:20 3:688 4:6786 5:95461 6:716245 | 1:9 2:285 3:2483 4:20068 5:189763 6:606592 | ok |
| blk.10.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.10.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.10.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1744 6:30112288 7:808746768 | 1:4898 2:131524 3:10877274 4:41414832 | 0:52428528 | MISMATCH 7.60e0 |
| blk.10.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.10.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:8 4:160 5:3715 6:47317 | 2:7 3:65 4:666 5:9405 6:41057 | ok |
| blk.10.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1920 6:30102176 7:808756704 | 1:4504 2:116657 3:10810927 4:41496396 | 0:52428484 | MISMATCH 7.60e0 |
| blk.10.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:11 4:204 5:3600 6:47385 | 2:14 3:83 4:594 5:9507 6:41002 | ok |
| blk.10.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.10.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.10.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.10.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.10.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.10.hc_ffn_up.weight | Q8_0 | 3276800 | 7:704 8:3276096 |  |  | ok |
| blk.10.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.10.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.10.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.10.ssm_out.weight | Q6_K | 15728640 | 6:5928048 7:9800592 | 2:7 3:208 4:1523 5:9093 6:127865 7:451152 8:330979 9:62213 | 0:983040 | ok |
| blk.11.attn_k.weight | Q6_K | 1310720 | 6:507456 7:803264 | 3:1 4:68 5:2467 6:20986 7:35838 8:17392 9:5168 | 0:81920 | ok |
| blk.11.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:76 4:974 5:18248 6:472221 | 1:2 2:72 3:529 4:2815 5:69406 6:418696 | ok |
| blk.11.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 3:33 4:2351 5:80872 6:899784 | 2:22 3:789 4:13930 5:188688 6:779611 | ok |
| blk.11.attn_v.weight | Q6_K | 1310720 | 6:496256 7:814464 | 2:14 3:85 4:617 5:2658 6:15861 7:35551 8:21964 9:5170 | 0:81920 | ok |
| blk.11.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.11.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.11.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1728 6:29917280 7:808941792 | 1:2434 2:108512 3:10825805 4:41491927 | 0:52428678 | MISMATCH 7.60e0 |
| blk.11.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.11.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:18 4:161 5:3678 6:47343 | 2:4 3:64 4:738 5:9394 6:41000 | ok |
| blk.11.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1568 6:29942560 7:808916672 | 1:2152 2:102390 3:10765031 4:41559074 | 0:52428647 | MISMATCH 7.60e0 |
| blk.11.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:34 4:173 5:3134 6:47859 | 1:1 2:18 3:89 4:447 5:9063 6:41582 | ok |
| blk.11.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.11.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.11.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.11.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.11.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.11.hc_ffn_up.weight | Q8_0 | 3276800 | 7:384 8:3276416 |  |  | ok |
| blk.11.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.11.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.12.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:35 4:1173 5:38026 6:452286 | 2:16 3:366 4:5413 5:94698 6:391027 | ok |
| blk.12.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:4 3:214 4:4076 5:79497 6:735409 | 2:78 3:1486 4:14633 5:174844 6:628159 | ok |
| blk.12.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.12.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.12.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1648 6:30125024 7:808734128 | 1:8270 2:192027 3:11249403 4:40978623 | 0:52428323 | MISMATCH 7.60e0 |
| blk.12.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.12.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:2 3:14 4:199 5:4269 6:46716 | 2:14 3:76 4:617 5:10367 6:40126 | ok |
| blk.12.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1904 6:30214128 7:808644768 | 1:6519 2:167967 3:11108813 4:41145167 | 0:52428466 | MISMATCH 7.60e0 |
| blk.12.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:9 3:20 4:200 5:4381 6:46590 | 1:6 2:8 3:77 4:774 5:10677 6:39658 | ok |
| blk.12.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.12.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.12.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.12.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.12.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.12.hc_ffn_up.weight | Q8_0 | 3276800 | 7:416 8:3276384 |  |  | ok |
| blk.12.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.12.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.12.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.12.ssm_out.weight | Q6_K | 15728640 | 6:5933264 7:9795376 | 1:1 2:16 3:155 4:807 5:5939 6:112306 7:453531 8:348039 9:62246 | 0:983040 | ok |
| blk.13.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:27 4:429 5:27391 6:463673 | 2:11 3:133 4:2804 5:84071 6:404501 | ok |
| blk.13.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:2 3:361 4:4324 5:73894 6:740619 | 1:1 2:147 3:1641 4:13678 5:167887 6:635846 | ok |
| blk.13.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.13.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.13.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1728 6:30186816 7:808672256 | 1:3031 2:113310 3:10858833 4:41453452 | 0:52428626 | MISMATCH 7.60e0 |
| blk.13.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.13.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:5 4:105 5:3174 6:47916 | 3:30 4:543 5:9137 6:41490 | ok |
| blk.13.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1536 6:30246848 7:808612416 | 1:2141 2:101232 3:10763029 4:41562252 | 0:52428654 | MISMATCH 7.60e0 |
| blk.13.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:3 3:23 4:131 5:2825 6:48218 | 2:11 3:31 4:382 5:8614 6:42162 | ok |
| blk.13.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.13.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.13.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.13.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.13.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.13.hc_ffn_up.weight | Q8_0 | 3276800 | 7:704 8:3276096 |  |  | ok |
| blk.13.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.13.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.13.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.13.ssm_out.weight | Q6_K | 15728640 | 6:5936640 7:9792000 | 2:15 3:182 4:883 5:5399 6:108161 7:454754 8:351402 9:62244 | 0:983040 | ok |
| blk.14.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:48 4:836 5:28754 6:461882 | 2:9 3:322 4:3841 5:85544 6:401804 | ok |
| blk.14.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:18 3:839 4:7885 5:89894 6:720564 | 1:8 2:359 3:3166 4:20147 5:182665 6:612855 | ok |
| blk.14.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.14.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.14.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1536 6:29608832 7:809250432 | 1:5445 2:173502 3:11588763 4:40660806 | 0:52428516 | MISMATCH 7.60e0 |
| blk.14.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.14.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:2 3:22 4:186 5:3831 6:47159 | 2:6 3:56 4:624 5:10010 6:40504 | ok |
| blk.14.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1728 6:29666608 7:809192464 | 1:4176 2:159039 3:11558313 4:40706984 | 0:52428512 | MISMATCH 7.60e0 |
| blk.14.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:2 3:70 4:215 5:3859 6:47054 | 2:20 3:98 4:610 5:10215 6:40257 | ok |
| blk.14.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.14.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.14.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.14.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.14.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.14.hc_ffn_up.weight | Q8_0 | 3276800 | 7:416 8:3276384 |  |  | ok |
| blk.14.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.14.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.14.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.14.ssm_out.weight | Q6_K | 15728640 | 6:5935072 7:9793568 | 1:3 2:44 3:465 4:2740 5:16206 6:150533 7:444980 8:305841 9:62228 | 0:983040 | ok |
| blk.15.attn_k.weight | Q6_K | 1310720 | 6:506432 7:804288 | 3:8 4:319 5:4277 6:21843 7:33957 8:16367 9:5149 | 0:81920 | ok |
| blk.15.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:7 3:64 4:728 5:21125 6:469596 | 1:1 2:37 3:306 4:3269 5:71980 6:415927 | ok |
| blk.15.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 3:9 4:1639 5:63281 6:918111 | 2:18 3:531 4:9135 5:175006 6:798350 | ok |
| blk.15.attn_v.weight | Q6_K | 1310720 | 6:494848 7:815872 | 2:9 3:97 4:438 5:2612 6:17492 7:35716 8:20381 9:5175 | 0:81920 | ok |
| blk.15.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.15.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.15.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1792 6:29376400 7:809482608 | 1:1526 2:119957 3:11518371 4:40788844 | 0:52428698 | MISMATCH 7.60e0 |
| blk.15.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.15.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:6 4:48 5:2881 6:48265 | 2:5 3:24 4:322 5:9568 6:41281 | ok |
| blk.15.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1632 6:29323472 7:809535696 | 1:1408 2:121219 3:11587987 4:40718111 | 0:52428725 | MISMATCH 7.60e0 |
| blk.15.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:2 3:14 4:116 5:3031 6:48037 | 2:9 3:60 4:366 5:9312 6:41453 | ok |
| blk.15.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.15.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.15.hc_attn_up.weight | Q8_0 | 3276800 | 7:64 8:3276736 |  |  | ok |
| blk.15.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.15.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.15.hc_ffn_up.weight | Q8_0 | 3276800 | 7:224 8:3276576 |  |  | ok |
| blk.15.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.15.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.16.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:61 4:993 5:35031 6:455434 | 1:1 2:29 3:310 4:4458 5:93858 6:392864 | ok |
| blk.16.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:4 3:192 4:5092 5:96623 6:717289 | 1:4 2:59 3:1676 4:20860 5:193262 6:603339 | ok |
| blk.16.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.16.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.16.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1904 6:29337088 7:809521808 | 1:5414 2:120077 3:11055533 4:41246958 | 0:52427982 | MISMATCH 7.60e0 |
| blk.16.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.16.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 4:12 5:3258 6:47930 | 3:11 4:419 5:10107 6:40663 | ok |
| blk.16.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1984 6:29404704 7:809454112 | 1:3838 2:111304 3:11015333 4:41297733 | 0:52428208 | MISMATCH 7.60e0 |
| blk.16.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:15 4:62 5:3117 6:48006 | 2:3 3:31 4:374 5:9646 6:41146 | ok |
| blk.16.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.16.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.16.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.16.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.16.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.16.hc_ffn_up.weight | Q8_0 | 3276800 | 7:800 8:3276000 |  |  | ok |
| blk.16.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.16.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.16.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.16.ssm_out.weight | Q6_K | 15728640 | 6:5934912 7:9793728 | 1:5 2:14 3:138 4:1092 5:8499 6:125629 7:452948 8:332429 9:62286 | 0:983040 | ok |
| blk.17.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:4 3:37 4:1098 5:42072 6:448309 | 2:17 3:362 4:6578 5:101786 6:382777 | ok |
| blk.17.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 1:1 2:29 3:528 4:6471 5:101113 6:711058 | 1:19 2:215 3:2360 4:21789 5:199396 6:595421 | ok |
| blk.17.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.17.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.17.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1632 6:29905280 7:808953888 | 1:7238 2:120396 3:10689202 4:41611131 | 0:52427967 | MISMATCH 7.60e0 |
| blk.17.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.17.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 4:50 5:3677 6:47473 | 2:1 3:19 4:606 5:10151 6:40423 | ok |
| blk.17.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1984 6:29975504 7:808883312 | 1:4948 2:110290 3:10629946 4:41683202 | 0:52428386 | MISMATCH 7.60e0 |
| blk.17.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:8 4:82 5:3121 6:47988 | 1:2 2:4 3:26 4:357 5:9495 6:41316 | ok |
| blk.17.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.17.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.17.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.17.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.17.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.17.hc_ffn_up.weight | Q8_0 | 3276800 | 7:288 8:3276512 |  |  | ok |
| blk.17.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.17.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.17.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.17.ssm_out.weight | Q6_K | 15728640 | 6:5954960 7:9773680 | 1:9 2:36 3:129 4:868 5:8137 6:130986 7:451216 8:329475 9:62184 | 0:983040 | ok |
| blk.18.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:6 3:92 4:1399 5:41493 6:448530 | 1:1 2:41 3:507 4:6192 5:102611 6:382168 | ok |
| blk.18.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:22 3:717 4:8328 5:95626 6:714507 | 1:10 2:328 3:3316 4:22075 5:189247 6:604224 | ok |
| blk.18.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.18.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.18.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1776 6:29879648 7:808979376 | 1:20169 2:271012 3:11575704 4:40558791 | 0:52425676 | MISMATCH 7.60e0 |
| blk.18.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.18.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:15 4:162 5:5537 6:45486 | 2:2 3:48 4:903 5:12349 6:37898 | ok |
| blk.18.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:2080 6:29983712 7:808875008 | 1:13457 2:224863 3:11426451 4:40762813 | 0:52427584 | MISMATCH 7.60e0 |
| blk.18.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:2 3:13 4:208 5:4953 6:46024 | 2:2 3:72 4:731 5:11799 6:38596 | ok |
| blk.18.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.18.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.18.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.18.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.18.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.18.hc_ffn_up.weight | Q8_0 | 3276800 | 7:1024 8:3275776 |  |  | ok |
| blk.18.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.18.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.18.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.18.ssm_out.weight | Q6_K | 15728640 | 6:5966688 7:9761952 | 1:3 2:31 3:246 4:1357 5:9087 6:133618 7:449998 8:326456 9:62244 | 0:983040 | ok |
| blk.19.attn_k.weight | Q6_K | 1310720 | 6:506848 7:803872 | 3:3 4:118 5:2805 6:19850 7:35616 8:18376 9:5152 | 0:81920 | ok |
| blk.19.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:86 4:873 5:18172 6:472388 | 1:3 2:53 3:439 4:3013 5:68974 6:419038 | ok |
| blk.19.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 3:34 4:2436 5:69492 6:911078 | 2:17 3:872 4:11039 5:180987 6:790125 | ok |
| blk.19.attn_v.weight | Q6_K | 1310720 | 6:499792 7:810928 | 1:2 2:44 3:246 4:897 5:3387 6:16509 7:34979 8:20692 9:5164 | 0:81920 | ok |
| blk.19.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.19.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.19.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1728 6:30133568 7:808725504 | 1:6348 2:121775 3:10656011 4:41642761 | 0:52426895 | MISMATCH 7.60e0 |
| blk.19.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.19.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:17 4:146 5:4539 6:46498 | 2:14 3:56 4:712 5:11195 6:39223 | ok |
| blk.19.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1888 6:30168304 7:808690608 | 1:5413 2:113965 3:10580661 4:41727567 | 0:52427606 | MISMATCH 7.60e0 |
| blk.19.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:28 4:207 5:4287 6:46678 | 2:6 3:82 4:742 5:10522 6:39848 | ok |
| blk.19.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.19.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.19.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.19.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.19.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.19.hc_ffn_up.weight | Q8_0 | 3276800 | 7:416 8:3276384 |  |  | ok |
| blk.19.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.19.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.20.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:22 4:600 5:35531 6:455367 | 2:8 3:241 4:4820 5:98481 6:387970 | ok |
| blk.20.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:7 3:485 4:7494 5:96597 6:714617 | 1:2 2:215 3:2783 4:21773 5:194525 6:599902 | ok |
| blk.20.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.20.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.20.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1984 6:29997840 7:808860976 | 1:3560 2:138278 3:10932693 4:41354084 | 0:52428615 | MISMATCH 7.60e0 |
| blk.20.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.20.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:13 4:118 5:4181 6:46888 | 2:6 3:72 4:601 5:11212 6:39309 | ok |
| blk.20.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1696 6:30133168 7:808725936 | 1:3683 2:128783 3:10761821 4:41534355 | 0:52428642 | MISMATCH 7.60e0 |
| blk.20.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:6 3:44 4:223 5:4141 6:46786 | 2:15 3:103 4:654 5:10681 6:39747 | ok |
| blk.20.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.20.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.20.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.20.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.20.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.20.hc_ffn_up.weight | Q8_0 | 3276800 | 7:64 8:3276736 |  |  | ok |
| blk.20.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.20.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.20.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.20.ssm_out.weight | Q6_K | 15728640 | 6:5991136 7:9737504 | 2:20 3:355 4:2463 5:16688 6:149020 7:442587 8:309742 9:62165 | 0:983040 | ok |
| blk.21.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:11 3:137 4:2212 5:56890 6:432270 | 2:46 3:423 4:7576 5:114916 6:368559 | ok |
| blk.21.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:38 3:375 4:4690 5:96259 6:717838 | 1:18 2:157 3:1650 4:18961 5:198469 6:599945 | ok |
| blk.21.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:32 8:838860768 |  |  | ok |
| blk.21.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.21.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:2000 6:30222112 7:808636688 | 1:10132 2:191570 3:11019081 4:41207055 | 0:52427838 | MISMATCH 7.60e0 |
| blk.21.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.21.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:25 4:82 5:3607 6:47486 | 2:10 3:40 4:497 5:10572 6:40081 | ok |
| blk.21.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1520 6:30387904 7:808471376 | 1:8975 2:172461 3:10852390 4:41394290 | 0:52428116 | MISMATCH 7.60e0 |
| blk.21.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:10 3:29 4:188 5:3773 6:47200 | 2:11 3:87 4:575 5:10257 6:40270 | ok |
| blk.21.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.21.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.21.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.21.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.21.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.21.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.21.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.21.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.21.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.21.ssm_out.weight | Q6_K | 15728640 | 6:5958160 7:9770480 | 2:3 3:116 4:1081 5:9670 6:128449 7:449836 8:331693 9:62192 | 0:983040 | ok |
| blk.22.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:24 3:302 4:4653 5:70216 6:416325 | 1:6 2:138 3:1674 4:16101 5:127193 6:346408 | ok |
| blk.22.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:41 3:1688 4:14460 5:124251 6:678760 | 0:1 1:16 2:803 3:6439 4:32947 5:209907 6:569087 | ok |
| blk.22.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:128 8:838860672 |  |  | ok |
| blk.22.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.22.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1776 6:30039888 7:808819136 | 1:21779 2:300353 3:11695346 4:40408661 | 0:52426139 | MISMATCH 7.60e0 |
| blk.22.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.22.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:3 3:30 4:334 5:6064 6:44769 | 2:13 3:111 4:1134 5:12946 6:36996 | ok |
| blk.22.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1952 6:30259056 7:808599792 | 1:15367 2:247974 3:11484722 4:40679488 | 0:52427551 | MISMATCH 7.60e0 |
| blk.22.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:15 4:237 5:5758 6:45190 | 2:3 3:71 4:1031 5:12017 6:38078 | ok |
| blk.22.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.22.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.22.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.22.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.22.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.22.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.22.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.22.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.22.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.22.ssm_out.weight | Q6_K | 15728640 | 6:5956096 7:9772544 | 1:4 2:38 3:317 4:2038 5:15816 6:165110 7:445392 8:292210 9:62115 | 0:983040 | ok |
| blk.23.attn_k.weight | Q6_K | 1310720 | 6:502688 7:808032 | 3:3 4:134 5:3037 6:20199 7:35337 8:18051 9:5159 | 0:81920 | ok |
| blk.23.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:4 3:90 4:830 5:22604 6:467992 | 1:2 2:43 3:442 4:3347 5:75115 6:412571 | ok |
| blk.23.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 3:38 4:2304 5:91341 6:889357 | 2:7 3:717 4:13950 5:212005 6:756361 | ok |
| blk.23.attn_v.weight | Q6_K | 1310720 | 6:499040 7:811680 | 2:26 3:170 4:1033 5:5335 6:21304 7:32626 8:16266 9:5160 | 0:81920 | ok |
| blk.23.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.23.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.23.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1808 6:30023360 7:808835632 | 1:1252 2:98886 3:10914870 4:41413529 | 0:52428537 | MISMATCH 7.60e0 |
| blk.23.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.23.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:4 4:95 5:4434 6:46667 | 3:22 4:581 5:10788 6:39809 | ok |
| blk.23.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1808 6:30258416 7:808600576 | 1:1150 2:89802 3:10680888 4:41656795 | 0:52428635 | MISMATCH 7.60e0 |
| blk.23.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:6 3:35 4:189 5:4700 6:46270 | 1:3 2:12 3:59 4:664 5:11103 6:39359 | ok |
| blk.23.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.23.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.23.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.23.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.23.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.23.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.23.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.23.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.24.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:3 3:99 4:2160 5:64497 6:424761 | 2:35 3:790 4:10944 5:125338 6:354413 | ok |
| blk.24.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:7 3:572 4:8031 5:111657 6:698933 | 1:6 2:269 3:3621 4:25502 5:208770 6:581032 | ok |
| blk.24.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.24.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.24.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1856 6:29896912 7:808962032 | 1:3080 2:125816 3:11013134 4:41286624 | 0:52428654 | MISMATCH 7.60e0 |
| blk.24.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.24.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:38 4:326 5:5455 6:45381 | 2:16 3:114 4:1019 5:11771 6:38280 | ok |
| blk.24.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1568 6:29883504 7:808975728 | 1:2899 2:118271 3:10983310 4:41324104 | 0:52428584 | MISMATCH 7.60e0 |
| blk.24.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:22 4:266 5:5171 6:45740 | 2:8 3:78 4:985 5:11711 6:38418 | ok |
| blk.24.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.24.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.24.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.24.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.24.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.24.hc_ffn_up.weight | Q8_0 | 3276800 | 7:1120 8:3275680 |  |  | ok |
| blk.24.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.24.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.24.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.24.ssm_out.weight | Q6_K | 15728640 | 6:5960256 7:9768384 | 1:1 2:26 3:209 4:1322 5:10436 6:137465 7:448144 8:323188 9:62249 | 0:983040 | ok |
| blk.25.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:36 4:869 5:37423 6:453192 | 2:9 3:286 4:4902 5:96503 6:389820 | ok |
| blk.25.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:19 3:798 4:7500 5:98096 6:712787 | 1:10 2:324 3:3026 4:20973 5:194370 6:600497 | ok |
| blk.25.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.25.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.25.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1872 6:29193936 7:809664992 | 1:4243 2:157274 3:11577742 4:40689308 | 0:52428567 | MISMATCH 7.60e0 |
| blk.25.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.25.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:31 4:201 5:4260 6:46708 | 1:1 2:10 3:75 4:637 5:10731 6:39746 | ok |
| blk.25.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1824 6:29173600 7:809685376 | 1:3468 2:144170 3:11523731 4:40757186 | 0:52428555 | MISMATCH 7.60e0 |
| blk.25.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:5 3:34 4:215 5:4523 6:46423 | 1:2 2:20 3:73 4:783 5:11001 6:39321 | ok |
| blk.25.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.25.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.25.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.25.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.25.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.25.hc_ffn_up.weight | Q8_0 | 3276800 | 7:352 8:3276448 |  |  | ok |
| blk.25.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.25.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.25.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.25.ssm_out.weight | Q6_K | 15728640 | 6:5982080 7:9746560 | 2:14 3:214 4:1372 5:12143 6:142953 7:448065 8:316043 9:62236 | 0:983040 | ok |
| blk.26.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:172 4:2264 5:46537 6:442546 | 2:67 3:711 4:7292 5:103756 6:379694 | ok |
| blk.26.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:39 3:1368 4:10346 5:111465 6:695982 | 1:17 2:557 3:4277 4:26344 5:204036 6:583969 | ok |
| blk.26.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.26.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.26.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1616 6:29914256 7:808944928 | 1:6486 2:144163 3:10956416 4:41321191 | 0:52428256 | MISMATCH 7.60e0 |
| blk.26.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.26.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:4 3:22 4:306 5:5156 6:45712 | 2:16 3:110 4:993 5:11281 6:38800 | ok |
| blk.26.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1792 6:29877104 7:808981904 | 1:5500 2:130688 3:10942349 4:41349748 | 0:52428285 | MISMATCH 7.60e0 |
| blk.26.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:36 4:307 5:4862 6:45994 | 1:2 2:23 3:122 4:904 5:10925 6:39224 | ok |
| blk.26.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.26.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.26.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.26.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.26.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.26.hc_ffn_up.weight | Q8_0 | 3276800 | 7:512 8:3276288 |  |  | ok |
| blk.26.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.26.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.26.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.26.ssm_out.weight | Q6_K | 15728640 | 6:5949776 7:9778864 | 2:29 3:468 4:2191 5:10395 6:130729 7:449328 8:327668 9:62232 | 0:983040 | ok |
| blk.27.attn_k.weight | Q6_K | 1310720 | 6:505424 7:805296 | 3:1 4:129 5:3875 6:23097 7:34493 8:15172 9:5153 | 0:81920 | ok |
| blk.27.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 3:95 4:1119 5:18800 6:471506 | 1:1 2:95 3:649 4:3155 5:67776 6:419844 | ok |
| blk.27.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 2:1 3:228 4:4705 5:91703 6:886403 | 1:1 2:127 3:1949 4:17484 5:200193 6:763286 | ok |
| blk.27.attn_v.weight | Q6_K | 1310720 | 6:504176 7:806544 | 1:4 2:33 3:195 4:992 5:3069 6:15444 7:35302 8:21713 9:5168 | 0:81920 | ok |
| blk.27.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.27.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.27.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:2160 6:29876688 7:808981952 | 1:2543 2:115888 3:10799659 4:41510610 | 0:52428700 | MISMATCH 7.60e0 |
| blk.27.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.27.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:5 3:29 4:293 5:5286 6:45587 | 2:10 3:129 4:1271 5:10895 6:38895 | ok |
| blk.27.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1616 6:29823104 7:809036080 | 1:2056 2:109824 3:10796507 4:41520335 | 0:52428722 | MISMATCH 7.60e0 |
| blk.27.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:6 3:42 4:232 5:4700 6:46220 | 1:6 2:26 3:113 4:748 5:10434 6:39873 | ok |
| blk.27.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.27.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.27.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.27.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.27.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.27.hc_ffn_up.weight | Q8_0 | 3276800 | 7:288 8:3276512 |  |  | ok |
| blk.27.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.27.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.28.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:65 4:1549 5:43325 6:446581 | 2:16 3:460 4:6810 5:100638 6:383596 | ok |
| blk.28.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:12 3:395 4:6240 5:92056 6:720497 | 1:1 2:170 3:2164 4:19320 5:184661 6:612884 | ok |
| blk.28.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.28.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.28.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1504 6:29953312 7:808905984 | 1:8693 2:194778 3:11205169 4:41019660 | 0:52428300 | MISMATCH 7.60e0 |
| blk.28.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.28.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:3 3:19 4:196 5:5123 6:45859 | 2:13 3:71 4:798 5:11440 6:38878 | ok |
| blk.28.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1536 6:30047408 7:808811856 | 1:6481 2:169125 3:11096126 4:41156697 | 0:52428429 | MISMATCH 7.60e0 |
| blk.28.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:26 4:226 5:5045 6:45903 | 2:15 3:96 4:859 5:11687 6:38543 | ok |
| blk.28.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.28.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.28.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.28.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.28.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.28.hc_ffn_up.weight | Q8_0 | 3276800 | 7:320 8:3276480 |  |  | ok |
| blk.28.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.28.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.28.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.28.ssm_out.weight | Q6_K | 15728640 | 6:5956576 7:9772064 | 2:19 3:214 4:1049 5:6077 6:112518 7:453402 8:347486 9:62275 | 0:983040 | ok |
| blk.29.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:24 4:576 5:30912 6:460007 | 2:11 3:172 4:3564 5:89400 6:398373 | ok |
| blk.29.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:19 3:673 4:6271 5:82731 6:729506 | 1:6 2:298 3:2401 4:17253 5:174292 6:624950 | ok |
| blk.29.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.29.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.29.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1904 6:30256080 7:808602816 | 1:3718 2:120168 3:10757104 4:41547515 | 0:52428505 | MISMATCH 7.60e0 |
| blk.29.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.29.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:16 4:149 5:4077 6:46958 | 2:8 3:44 4:784 5:10004 6:40360 | ok |
| blk.29.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:2032 6:30253760 7:808605008 | 1:2389 2:105313 3:10691245 4:41629652 | 0:52428599 | MISMATCH 7.60e0 |
| blk.29.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:4 3:29 4:173 5:3540 6:47454 | 2:7 3:55 4:513 5:9584 6:41041 | ok |
| blk.29.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.29.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.29.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.29.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.29.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.29.hc_ffn_up.weight | Q8_0 | 3276800 | 7:544 8:3276256 |  |  | ok |
| blk.29.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.29.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.29.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.29.ssm_out.weight | Q6_K | 15728640 | 6:5955904 7:9772736 | 2:41 3:262 4:1104 5:5885 6:110783 7:453237 8:349507 9:62221 | 0:983040 | ok |
| blk.30.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:54 4:943 5:30992 6:459531 | 2:18 3:351 4:4417 5:90686 6:396048 | ok |
| blk.30.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:67 3:1643 4:10585 5:96295 6:710610 | 1:26 2:656 3:4711 4:23684 5:187045 6:603078 | ok |
| blk.30.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.30.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.30.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1712 6:29807552 7:809051536 | 1:5516 2:159241 3:11319337 4:40944396 | 0:52428490 | MISMATCH 7.60e0 |
| blk.30.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.30.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:14 3:40 4:234 5:5389 6:45523 | 1:1 2:17 3:96 4:960 5:11890 6:38236 | ok |
| blk.30.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1920 6:29729680 7:809129200 | 1:4289 2:147333 3:11338579 4:40938312 | 0:52428513 | MISMATCH 7.60e0 |
| blk.30.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:40 3:101 4:310 5:5376 6:45373 | 1:11 2:52 3:152 4:992 5:11702 6:38291 | ok |
| blk.30.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.30.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.30.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.30.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.30.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.30.hc_ffn_up.weight | Q8_0 | 3276800 | 7:224 8:3276576 |  |  | ok |
| blk.30.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.30.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.30.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.30.ssm_out.weight | Q6_K | 15728640 | 6:5962576 7:9766064 | 1:10 2:133 3:841 4:3549 5:17114 6:147418 7:443173 8:308601 9:62201 | 0:983040 | ok |
| blk.31.attn_k.weight | Q6_K | 1310720 | 6:507760 7:802960 | 3:17 4:694 5:6501 6:24133 7:31872 8:13551 9:5152 | 0:81920 | ok |
| blk.31.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:12 3:83 4:1014 5:20974 6:469437 | 1:2 2:54 3:389 4:3589 5:70772 6:416714 | ok |
| blk.31.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 2:1 3:75 4:2458 5:64918 6:915588 | 1:2 2:56 3:880 4:10193 5:174631 6:797278 | ok |
| blk.31.attn_v.weight | Q6_K | 1310720 | 6:492288 7:818432 | 2:27 3:171 4:601 5:2805 6:17345 7:35575 8:20233 9:5163 | 0:81920 | ok |
| blk.31.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.31.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.31.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1888 6:29549936 7:809308976 | 1:1717 2:113972 3:11291309 4:41021708 | 0:52428706 | MISMATCH 7.60e0 |
| blk.31.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.31.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:12 4:117 5:4048 6:47022 | 2:11 3:62 4:605 5:10678 6:39844 | ok |
| blk.31.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1920 6:29449808 7:809409072 | 1:1774 2:112567 3:11339578 4:40974740 | 0:52428659 | MISMATCH 7.60e0 |
| blk.31.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:26 4:195 5:3900 6:47078 | 2:15 3:84 4:558 5:10597 6:39946 | ok |
| blk.31.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.31.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.31.hc_attn_up.weight | Q8_0 | 3276800 | 7:64 8:3276736 |  |  | ok |
| blk.31.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.31.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.31.hc_ffn_up.weight | Q8_0 | 3276800 | 7:96 8:3276704 |  |  | ok |
| blk.31.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.31.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.32.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:66 4:1067 5:37681 6:452705 | 2:36 3:333 4:4954 5:97811 6:388386 | ok |
| blk.32.attn_qkv.weight | Q5_K | 26214400 | 3:32 4:96 5:26214272 | 1:7 2:6 3:311 4:6413 5:101518 6:710945 | 0:7 1:6 2:122 3:2262 4:22957 5:195625 6:598221 | ok |
| blk.32.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:96 8:838860704 |  |  | ok |
| blk.32.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.32.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:2016 6:29398512 7:809460272 | 1:4567 2:115406 3:10964052 4:41343945 | 0:52427970 | MISMATCH 7.60e0 |
| blk.32.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.32.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 4:53 5:4190 6:46957 | 2:1 3:26 4:748 5:11314 6:39111 | ok |
| blk.32.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1840 6:29488448 7:809370512 | 1:2975 2:103940 3:10872750 4:41448624 | 0:52428289 | MISMATCH 7.60e0 |
| blk.32.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:9 4:82 5:4092 6:47017 | 2:1 3:30 4:565 5:10630 6:39974 | ok |
| blk.32.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.32.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.32.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.32.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.32.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.32.hc_ffn_up.weight | Q8_0 | 3276800 | 7:640 8:3276160 |  |  | ok |
| blk.32.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.32.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.32.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.32.ssm_out.weight | Q6_K | 15728640 | 6:5952896 7:9775744 | 1:4 2:47 3:288 4:1549 5:9750 6:126665 7:451016 8:331507 9:62214 | 0:983040 | ok |
| blk.33.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:3 3:55 4:1418 5:47441 6:442603 | 2:27 3:484 4:8253 5:108515 6:374241 | ok |
| blk.33.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 1:5 2:42 3:813 4:7624 5:108177 6:702539 | 1:33 2:354 3:2944 4:24602 5:204118 6:587149 | ok |
| blk.33.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.33.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.33.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1376 6:29933680 7:808925744 | 1:6554 2:127841 3:10782607 4:41510997 | 0:52427999 | MISMATCH 7.60e0 |
| blk.33.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.33.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:1 4:86 5:4524 6:46589 | 2:1 3:38 4:846 5:10912 6:39403 | ok |
| blk.33.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1776 6:30030240 7:808828784 | 1:4476 2:115840 3:10722074 4:41586120 | 0:52428510 | MISMATCH 7.60e0 |
| blk.33.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:2 3:11 4:109 5:3928 6:47150 | 1:2 2:6 3:39 4:540 5:10536 6:40077 | ok |
| blk.33.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.33.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.33.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.33.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.33.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.33.hc_ffn_up.weight | Q8_0 | 3276800 | 7:224 8:3276576 |  |  | ok |
| blk.33.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.33.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.33.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.33.ssm_out.weight | Q6_K | 15728640 | 6:5985712 7:9742928 | 1:6 2:39 3:176 4:1067 5:8087 6:127840 7:451152 8:332478 9:62195 | 0:983040 | ok |
| blk.34.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:94 4:1376 5:42449 6:447601 | 1:1 2:39 3:488 4:6408 5:104678 6:379906 | ok |
| blk.34.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:72 3:1617 4:10682 5:99407 6:707422 | 1:33 2:729 3:4700 4:24779 5:190021 6:598938 | ok |
| blk.34.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.34.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.34.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1712 6:29892944 7:808966144 | 1:20183 2:273702 3:11630834 4:40501015 | 0:52425734 | MISMATCH 7.60e0 |
| blk.34.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.34.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:16 4:197 5:5841 6:45146 | 2:5 3:53 4:992 5:12350 6:37800 | ok |
| blk.34.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1776 6:29963616 7:808895408 | 1:12860 2:226427 3:11468820 4:40719417 | 0:52427524 | MISMATCH 7.60e0 |
| blk.34.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:2 3:17 4:229 5:5269 6:45683 | 2:6 3:85 4:820 5:12104 6:38185 | ok |
| blk.34.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.34.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.34.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.34.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.34.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.34.hc_ffn_up.weight | Q8_0 | 3276800 | 7:992 8:3275808 |  |  | ok |
| blk.34.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.34.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.34.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.34.ssm_out.weight | Q6_K | 15728640 | 6:5989264 7:9739376 | 1:1 2:51 3:403 4:1745 5:9567 6:132262 7:449698 8:327092 9:62221 | 0:983040 | ok |
| blk.35.attn_k.weight | Q6_K | 1310720 | 6:504880 7:805840 | 3:6 4:303 5:4537 6:23031 7:33828 8:15061 9:5154 | 0:81920 | ok |
| blk.35.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:2 3:116 4:882 5:18229 6:472291 | 1:1 2:81 3:500 4:3065 5:68617 6:419256 | ok |
| blk.35.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 3:116 4:3472 5:72311 6:907141 | 2:63 3:1333 4:11964 5:184330 6:785350 | ok |
| blk.35.attn_v.weight | Q6_K | 1310720 | 6:497200 7:813520 | 1:12 2:50 3:308 4:951 5:3517 6:17209 7:34635 8:20072 9:5166 | 0:81920 | ok |
| blk.35.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.35.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.35.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1744 6:29964656 7:808894400 | 1:7069 2:149581 3:10937796 4:41332412 | 0:52426858 | MISMATCH 7.60e0 |
| blk.35.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.35.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:33 4:178 5:5594 6:45394 | 2:19 3:91 4:1015 5:12277 6:37798 | ok |
| blk.35.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1888 6:30131168 7:808727744 | 1:6000 2:136090 3:10805196 4:41480142 | 0:52427428 | MISMATCH 7.60e0 |
| blk.35.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:28 4:274 5:5304 6:45593 | 2:14 3:96 4:889 5:11431 6:38770 | ok |
| blk.35.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.35.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.35.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.35.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.35.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.35.hc_ffn_up.weight | Q8_0 | 3276800 | 7:448 8:3276352 |  |  | ok |
| blk.35.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.35.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.36.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:49 4:891 5:45380 6:445199 | 2:19 3:399 4:7233 5:109398 6:374471 | ok |
| blk.36.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 1:1 2:39 3:1024 4:9114 5:106695 6:702327 | 1:15 2:466 3:3610 4:25947 5:203619 6:585543 | ok |
| blk.36.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.36.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.36.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1712 6:29767856 7:809091232 | 1:5168 2:161597 3:11193512 4:41068253 | 0:52428530 | MISMATCH 7.60e0 |
| blk.36.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.36.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:17 4:122 5:4707 6:46354 | 2:13 3:56 4:731 5:11795 6:38605 | ok |
| blk.36.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1696 6:29936112 7:808922992 | 1:4974 2:149995 3:11012020 4:41261591 | 0:52428580 | MISMATCH 7.60e0 |
| blk.36.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:37 4:205 5:4510 6:46447 | 2:8 3:97 4:693 5:11352 6:39050 | ok |
| blk.36.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.36.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.36.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.36.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.36.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.36.hc_ffn_up.weight | Q8_0 | 3276800 | 7:160 8:3276640 |  |  | ok |
| blk.36.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.36.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.36.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.36.ssm_out.weight | Q6_K | 15728640 | 6:5992928 7:9735712 | 1:14 2:131 3:1100 4:5165 5:27110 6:167983 7:430470 8:288876 9:62191 | 0:983040 | ok |
| blk.37.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:30 3:180 4:2059 5:59039 6:430212 | 1:4 2:76 3:495 4:8261 5:117472 6:365212 | ok |
| blk.37.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:69 3:469 4:5043 5:100574 6:713045 | 1:22 2:181 3:1773 4:20308 5:202556 6:594360 | ok |
| blk.37.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.37.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.37.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1568 6:29926624 7:808932608 | 1:12913 2:236831 3:11437261 4:40740517 | 0:52427522 | MISMATCH 7.60e0 |
| blk.37.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.37.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:15 4:98 5:4544 6:46543 | 2:7 3:38 4:668 5:11687 6:38800 | ok |
| blk.37.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1840 6:30060272 7:808798688 | 1:11485 2:215798 3:11248605 4:40952007 | 0:52427895 | MISMATCH 7.60e0 |
| blk.37.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:9 3:29 4:203 5:4567 6:46392 | 2:16 3:73 4:746 5:11414 6:38951 | ok |
| blk.37.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.37.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.37.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.37.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.37.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.37.hc_ffn_up.weight | Q8_0 | 3276800 | 7:96 8:3276704 |  |  | ok |
| blk.37.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.37.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.37.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.37.ssm_out.weight | Q6_K | 15728640 | 6:5989008 7:9739632 | 2:24 3:242 4:1507 5:11272 6:136629 7:448440 8:322735 9:62191 | 0:983040 | ok |
| blk.38.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 1:1 2:20 3:297 4:4668 5:80703 6:405831 | 1:5 2:141 3:1743 4:17285 5:137619 6:334727 | ok |
| blk.38.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 1:2 2:159 3:2976 4:18980 5:139142 6:657941 | 1:79 2:1531 3:8682 4:39871 5:219901 6:549136 | ok |
| blk.38.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:64 8:838860736 |  |  | ok |
| blk.38.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.38.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1952 6:29491424 7:809367424 | 1:31877 2:413364 3:12318622 4:39661257 | 0:52425120 | MISMATCH 7.60e0 |
| blk.38.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.38.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:2 3:25 4:488 5:7769 6:42916 | 2:11 3:147 4:1665 5:14017 6:35360 | ok |
| blk.38.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:2000 6:29676960 7:809181840 | 1:24130 2:351840 3:12091622 4:39958777 | 0:52426369 | MISMATCH 7.60e0 |
| blk.38.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:6 4:318 5:7261 6:43615 | 2:6 3:103 4:1399 5:13386 6:36306 | ok |
| blk.38.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.38.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.38.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.38.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.38.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.38.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.38.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.38.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.38.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.38.ssm_out.weight | Q6_K | 15728640 | 6:5958000 7:9770640 | 1:1 2:34 3:315 4:2286 5:20229 6:180663 7:441265 8:276180 9:62067 | 0:983040 | ok |
| blk.39.attn_k.weight | Q6_K | 1310720 | 6:508640 7:802080 | 3:23 4:487 5:6223 6:23938 7:32460 8:13623 9:5166 | 0:81920 | ok |
| blk.39.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:3 3:234 4:2533 5:29159 6:459591 | 1:1 2:101 3:1215 4:6900 5:83143 6:400160 | ok |
| blk.39.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 3:30 4:2361 5:111561 6:869088 | 2:13 3:769 4:16852 5:241049 6:724357 | ok |
| blk.39.attn_v.weight | Q6_K | 1310720 | 6:482496 7:828224 | 1:2 2:43 3:314 4:1548 5:6796 6:22494 7:31108 8:14465 9:5150 | 0:81920 | ok |
| blk.39.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.39.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.39.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1808 6:29678112 7:809180880 | 1:3383 2:143740 3:11377286 4:40903936 | 0:52428345 | MISMATCH 7.60e0 |
| blk.39.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.39.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:10 4:243 5:6689 6:44258 | 2:6 3:96 4:1370 5:12783 6:36945 | ok |
| blk.39.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1536 6:30017536 7:808841728 | 1:3173 2:132305 3:11041478 4:41251593 | 0:52428549 | MISMATCH 7.60e0 |
| blk.39.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:21 3:44 4:436 5:7431 6:43268 | 0:1 1:3 2:24 3:144 4:1541 5:13575 6:35912 | ok |
| blk.39.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.39.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.39.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.39.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.39.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.39.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.39.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.39.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.40.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:95 4:2933 5:53509 6:434983 | 2:31 3:770 4:9264 5:105603 6:375852 | ok |
| blk.40.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:33 3:925 4:8090 5:97655 6:712497 | 1:10 2:422 3:3516 4:23171 5:183558 6:608523 | ok |
| blk.40.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.40.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.40.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1872 6:30562528 7:808296400 | 1:3918 2:127637 3:10974692 4:41322264 | 0:52428511 | MISMATCH 7.60e0 |
| blk.40.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.40.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:2 4:151 5:4921 6:46126 | 3:50 4:905 5:11102 6:39143 | ok |
| blk.40.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:2192 6:31002544 7:807856064 | 1:4636 2:119380 3:10716012 4:41588371 | 0:52428399 | MISMATCH 7.60e0 |
| blk.40.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:12 4:179 5:4778 6:46230 | 2:11 3:55 4:752 5:10899 6:39483 | ok |
| blk.40.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.40.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.40.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.40.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.40.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.40.hc_ffn_up.weight | Q8_0 | 3276800 | 7:32 8:3276768 |  |  | ok |
| blk.40.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.40.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.40.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.40.ssm_out.weight | Q6_K | 15728640 | 6:5956736 7:9771904 | 2:16 3:159 4:1173 5:8435 6:127931 7:452380 8:330751 9:62195 | 0:983040 | ok |
| blk.41.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:2 3:91 4:1569 5:42127 6:447731 | 2:26 3:464 4:6392 5:96124 6:388514 | ok |
| blk.41.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:10 3:393 4:5031 5:83996 6:729770 | 1:3 2:143 3:1663 4:15691 5:174402 6:627298 | ok |
| blk.41.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:32 8:838860768 |  |  | ok |
| blk.41.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.41.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1648 6:30536848 7:808322304 | 1:15588 2:213486 3:11156697 4:41041494 | 0:52427265 | MISMATCH 7.60e0 |
| blk.41.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.41.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:5 3:20 4:275 5:5218 6:45682 | 1:2 2:9 3:108 4:1085 5:11686 6:38310 | ok |
| blk.41.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1968 6:30872480 7:807986352 | 1:7629 2:179879 3:10934155 4:41306596 | 0:52428259 | MISMATCH 7.60e0 |
| blk.41.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:9 3:24 4:245 5:5425 6:45497 | 1:4 2:9 3:77 4:949 5:11724 6:38437 | ok |
| blk.41.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.41.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.41.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.41.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.41.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.41.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.41.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.41.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.41.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.41.ssm_out.weight | Q6_K | 15728640 | 6:5975152 7:9753488 | 1:1 2:29 3:218 4:1291 5:9244 6:136388 7:450267 8:323432 9:62170 | 0:983040 | ok |
| blk.42.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:4 3:71 4:1418 5:44558 6:445469 | 1:4 2:24 3:359 4:6646 5:102863 6:381624 | ok |
| blk.42.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 1:22 2:236 3:1065 4:6147 5:91200 6:720530 | 0:4 1:117 2:615 3:2452 4:18573 5:185031 6:612408 | ok |
| blk.42.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.42.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.42.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1840 6:30320064 7:808538896 | 1:12513 2:247505 3:11471214 4:40696797 | 0:52428029 | MISMATCH 7.60e0 |
| blk.42.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.42.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 1:1 2:10 3:61 4:383 5:5995 6:44750 | 2:30 3:183 4:1134 5:12369 6:37484 | ok |
| blk.42.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:2048 6:30485376 7:808373376 | 1:11010 2:235080 3:11329231 4:40852754 | 0:52428075 | MISMATCH 7.60e0 |
| blk.42.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:7 3:57 4:411 5:6330 6:44395 | 1:2 2:27 3:161 4:1118 5:12890 6:37002 | ok |
| blk.42.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.42.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.42.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.42.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.42.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.42.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.42.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.42.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.42.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.42.ssm_out.weight | Q6_K | 15728640 | 6:5923728 7:9804912 | 1:1 2:39 3:341 4:1844 5:10763 6:134280 7:448046 8:325538 9:62188 | 0:983040 | ok |
| blk.43.attn_k.weight | Q6_K | 1310720 | 6:509472 7:801248 | 2:3 3:53 4:672 5:6927 6:24645 7:31556 8:12920 9:5144 | 0:81920 | ok |
| blk.43.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:22 3:461 4:2681 5:20943 6:467413 | 1:8 2:218 3:1322 4:5012 5:65974 6:418986 | ok |
| blk.43.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 2:2 3:288 4:5695 5:138181 6:838874 | 1:1 2:151 3:2162 4:28432 5:255082 6:697212 | ok |
| blk.43.attn_v.weight | Q6_K | 1310720 | 6:472384 7:838336 | 2:2 3:59 4:566 5:3373 6:18832 7:34824 8:19099 9:5165 | 0:81920 | ok |
| blk.43.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.43.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.43.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1888 6:30653856 7:808205056 | 1:5465 2:163375 3:11105735 4:41153571 | 0:52428146 | MISMATCH 7.60e0 |
| blk.43.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.43.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 1:1 2:11 3:70 4:447 5:6493 6:44178 | 2:35 3:198 4:1399 5:12345 6:37223 | ok |
| blk.43.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1888 6:30862880 7:807996032 | 1:6272 2:170281 3:10967265 4:41284327 | 0:52428145 | MISMATCH 7.60e0 |
| blk.43.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:12 3:91 4:373 5:7296 6:43428 | 1:7 2:32 3:141 4:1347 5:14113 6:35560 | ok |
| blk.43.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.43.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.43.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.43.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.43.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.43.hc_ffn_up.weight | Q8_0 | 3276800 | 7:192 8:3276608 |  |  | ok |
| blk.43.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.43.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.44.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 3:110 4:4126 5:78627 6:408657 | 2:29 3:1121 4:17535 5:130016 6:342819 | ok |
| blk.44.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 1:8 2:195 3:3951 4:27391 5:154582 6:633073 | 0:1 1:106 2:1935 3:11936 4:56157 5:227768 6:521297 | ok |
| blk.44.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.44.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.44.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1824 6:30654064 7:808204912 | 1:15930 2:240515 3:11536001 4:40633824 | 0:52426270 | MISMATCH 7.60e0 |
| blk.44.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.44.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 1:4 2:6 3:48 4:342 5:4762 6:46038 | 1:6 2:19 3:153 4:905 5:10998 6:39119 | ok |
| blk.44.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1712 6:30875408 7:807983680 | 1:12454 2:222080 3:11335982 4:40856975 | 0:52427491 | MISMATCH 7.60e0 |
| blk.44.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 1:2 2:27 3:71 4:314 5:6582 6:44204 | 1:24 2:21 3:109 4:1114 5:13166 6:36766 | ok |
| blk.44.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.44.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.44.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.44.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.44.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.44.hc_ffn_up.weight | Q8_0 | 3276800 | 7:96 8:3276704 |  |  | ok |
| blk.44.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.44.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.44.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.44.ssm_out.weight | Q6_K | 15728640 | 6:5892384 7:9836256 | 1:3 2:106 3:671 4:3325 5:28382 6:179887 7:434003 8:274508 9:62155 | 0:983040 | ok |
| blk.45.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:12 3:78 4:1556 5:49966 6:439908 | 1:7 2:39 3:558 4:7906 5:104673 6:378337 | ok |
| blk.45.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:7 3:262 4:4493 5:88160 6:726278 | 1:2 2:158 3:1673 4:18045 5:177434 6:621888 | ok |
| blk.45.ffn_down_exps.weight | IQ4_NL | 838860800 | 7:32 8:838860768 |  |  | ok |
| blk.45.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.45.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1872 6:31129136 7:807729792 | 1:34458 2:352455 3:11931424 4:40106740 | 0:52425077 | MISMATCH 7.60e0 |
| blk.45.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.45.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 2:1 3:24 4:315 5:4132 6:46728 | 1:1 2:15 3:128 4:793 5:10033 6:40230 | ok |
| blk.45.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1952 6:31476944 7:807381904 | 1:21108 2:285069 3:11626205 4:40495010 | 0:52427392 | MISMATCH 7.60e0 |
| blk.45.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 1:2 2:5 3:29 4:365 5:5239 6:45560 | 1:8 2:21 3:135 4:939 5:11637 6:38460 | ok |
| blk.45.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.45.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.45.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.45.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.45.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.45.hc_ffn_up.weight | Q8_0 | 3276800 | 7:832 8:3275968 |  |  | ok |
| blk.45.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.45.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.45.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.45.ssm_out.weight | Q6_K | 15728640 | 6:5900944 7:9827696 | 2:24 3:344 4:2346 5:20862 6:189258 7:440093 8:268047 9:62066 | 0:983040 | ok |
| blk.46.attn_gate.weight | Q5_K | 15728640 | 5:15728640 | 2:17 3:469 4:8584 5:95797 6:386653 | 1:13 2:238 3:3720 4:25356 5:145084 6:317109 | ok |
| blk.46.attn_qkv.weight | Q5_K | 26214400 | 5:26214400 | 2:72 3:1500 4:12649 5:136236 6:668743 | 1:33 2:810 3:5767 4:36028 5:230189 6:546373 | ok |
| blk.46.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.46.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.46.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1920 6:30715440 7:808143440 | 1:44318 2:440738 3:12239633 4:39700424 | 0:52425113 | MISMATCH 7.60e0 |
| blk.46.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.46.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:36 4:368 5:5302 6:45494 | 2:12 3:119 4:1153 5:11243 6:38673 | ok |
| blk.46.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:2096 6:31032576 7:807826128 | 1:25279 2:336240 3:11899797 4:40166012 | 0:52427328 | MISMATCH 7.60e0 |
| blk.46.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:21 4:258 5:4953 6:45968 | 2:3 3:91 4:1007 5:11180 6:38919 | ok |
| blk.46.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.46.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.46.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.46.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.46.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.46.hc_ffn_up.weight | Q8_0 | 3276800 | 7:160 8:3276640 |  |  | ok |
| blk.46.ssm_alpha.weight | F32 | 122880 | float |  |  | float |
| blk.46.ssm_beta.weight | F32 | 122880 | float |  |  | float |
| blk.46.ssm_conv1d.weight | F32 | 40960 | float |  |  | float |
| blk.46.ssm_out.weight | Q6_K | 15728640 | 6:5933056 7:9795584 | 1:1 2:43 3:545 4:4696 5:32776 6:201824 7:427367 8:253712 9:62076 | 0:983040 | ok |
| blk.47.attn_k.weight | Q6_K | 1310720 | 6:499600 7:811120 | 1:1 2:9 3:145 4:2299 5:12438 6:26018 7:25920 8:9945 9:5145 | 0:81920 | ok |
| blk.47.attn_output.weight | Q5_K | 15728640 | 5:15728640 | 2:1 3:88 4:1362 5:37280 6:452789 | 1:2 2:48 3:543 4:7101 5:96868 6:386958 | ok |
| blk.47.attn_q.weight | Q5_K | 31457280 | 5:31457280 | 2:13 3:806 4:14348 5:175606 6:792267 | 1:6 2:421 3:4866 4:48064 5:281801 6:647882 | ok |
| blk.47.attn_v.weight | Q6_K | 1310720 | 6:490704 7:820016 | 1:3 2:60 3:314 4:1715 5:7383 6:20545 7:30879 8:15854 9:5167 | 0:81920 | ok |
| blk.47.ffn_down_exps.weight | IQ4_NL | 838860800 | 8:838860800 |  |  | ok |
| blk.47.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.47.ffn_gate_exps.weight | IQ2_XS | 838860800 | 5:1792 6:31006032 7:807852976 | 1:34110 2:444436 3:12584165 4:39363983 | 0:52426694 | MISMATCH 7.60e0 |
| blk.47.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.47.ffn_gate_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:38 4:646 5:7656 6:42860 | 2:15 3:258 4:2197 5:13023 6:35707 | ok |
| blk.47.ffn_up_exps.weight | IQ2_XS | 838860800 | 5:1872 6:31135600 7:807723328 | 1:21263 2:348462 3:12395760 4:39661579 | 0:52427064 | MISMATCH 7.60e0 |
| blk.47.ffn_up_shexp.weight | Q5_K | 1638400 | 5:1638400 | 3:28 4:437 5:7210 6:43525 | 2:8 3:153 4:1840 5:13123 6:36076 | ok |
| blk.47.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.47.hc_attn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.47.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.47.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.47.hc_ffn_inject.weight | F32 | 40960 | float |  |  | float |
| blk.47.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.47.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.47.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |

### Multiply-adds per decoded token by weight value width

One position; dense tensors count every weight once; routed experts weighted by the picks file (47 layers measured, sum of expected picks per layer 10.000; 3 expert tensors without a measured layer use 10/experts); 141 expert tensors measured. Derived from the file.

| format | value width (bits) | multiply-adds | share |
|---|---|---|---|
| BF16 | float | 19660800 | 0.29% |
| F32 | float | 77209600 | 1.16% |
| IQ2_XS | 5 | 3327 | 0.00% |
| IQ2_XS | 6 | 54995769 | 0.82% |
| IQ2_XS | 7 | 1485096905 | 22.26% |
| IQ3_XXS | 6 | 2 | 0.00% |
| IQ3_XXS | 7 | 32767998 | 0.49% |
| IQ4_NL | 7 | 5 | 0.00% |
| IQ4_NL | 8 | 786431995 | 11.79% |
| Q4_K | 4 | 635699200 | 9.53% |
| Q5_K | 3 | 32 | 0.00% |
| Q5_K | 4 | 224 | 0.00% |
| Q5_K | 5 | 2188246784 | 32.81% |
| Q6_K | 6 | 243569344 | 3.65% |
| Q6_K | 7 | 399338816 | 5.99% |
| Q8_0 | 7 | 16096 | 0.00% |
| Q8_0 | 8 | 747094304 | 11.20% |
| **total** | | **6670131200** | 100% |

### Weighted-sum types per decoded token

A type is (format, weight value width, activation width, accumulator width, sum length). Weighted sums, multiply-adds, widths and sum lengths are derived from the file; instructions per multiply-add are measured from the SASS above (today: the task loop of the span matvec; XMAD design: the inner loop of the kernel of the format, or today's loop for float formats). Accumulator minimum = weight + activation + log2(length) bits; both designs accumulate in 32. n terms/XMAD is the most products of the two widths one 16x16 multiply can sum (derived); the kernels use one term per XMAD at every width.

| format | weight bits | activation bits | accumulator bits (min/used) | sum length | weighted sums | multiply-adds | n terms/XMAD (spacing) | today instructions per multiply-add | XMAD-design instructions per multiply-add | today instructions | XMAD-design instructions | reduction |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| F32 | float | f32 | 32/f32 | 4 | 378880 | 1515520 | 1 (0) | 2.625 | 2.625 | 3978240 | 3978240 | 0.0% |
| F32 | float | f32 | 32/f32 | 2560 | 28032 | 71761920 | 1 (0) | 2.625 | 2.625 | 188375040 | 188375040 | 0.0% |
| F32 | float | f32 | 32/f32 | 10240 | 384 | 3932160 | 1 (0) | 2.625 | 2.625 | 10321920 | 10321920 | 0.0% |
| Q8_0 (64-value pass) | 7 | 8 | 20/s32 | 32 | 503 | 16096 | 1 (15) | 5.500 | 2.312 | 88528 | 37222 | 58.0% |
| Q8_0 | 8 | 8 | 21/s32 | 32 | 13414400 | 429260800 | 1 (16) | 5.500 | 2.062 | 2360934400 | 885350400 | 62.5% |
| Q8_0 (64-value pass) | 8 | 8 | 21/s32 | 32 | 9932297 | 317833504 | 1 (16) | 5.500 | 2.312 | 1748084272 | 734989978 | 58.0% |
| Q4_K | 4 | 8 | 17/s32 | 32 | 19865600 | 635699200 | 1 (12) | 5.953 | 1.973 | 3784396800 | 1254016000 | 66.9% |
| Q5_K | 3 | 8 | 16/s32 | 32 | 1 | 32 | 1 (11) | 7.234 | 2.578 | 232 | 82 | 64.4% |
| Q5_K | 4 | 8 | 17/s32 | 32 | 7 | 224 | 1 (12) | 7.234 | 2.578 | 1620 | 578 | 64.4% |
| Q5_K | 5 | 8 | 18/s32 | 32 | 68382712 | 2188246784 | 1 (13) | 7.234 | 2.578 | 15830597828 | 5641573740 | 64.4% |
| Q6_K | 6 | 8 | 18/s32 | 16 | 15223084 | 243569344 | 1 (14) | 7.844 | 2.848 | 1910497042 | 693601765 | 63.7% |
| Q6_K | 7 | 8 | 19/s32 | 16 | 24958676 | 399338816 | 1 (15) | 7.844 | 2.848 | 3132313838 | 1137179675 | 63.7% |
| IQ2_XS | 5 | 8 | 17/s32 | 16 | 208 | 3327 | 1 (13) | 9.500 | 3.344 | 31604 | 11124 | 64.8% |
| IQ2_XS | 6 | 8 | 18/s32 | 16 | 3437236 | 54995769 | 1 (14) | 9.500 | 3.344 | 522459803 | 183892102 | 64.8% |
| IQ2_XS | 7 | 8 | 19/s32 | 16 | 92818557 | 1485096905 | 1 (15) | 9.500 | 3.344 | 14108420593 | 4965792775 | 64.8% |
| IQ3_XXS | 6 | 8 | 19/s32 | 32 | 0 | 2 | 1 (14) | 9.859 | 3.613 | 19 | 7 | 63.4% |
| IQ3_XXS | 7 | 8 | 20/s32 | 32 | 1024000 | 32767998 | 1 (15) | 9.859 | 3.613 | 323071981 | 118399993 | 63.4% |
| IQ4_NL | 7 | 8 | 20/s32 | 32 | 0 | 5 | 1 (15) | 15.953 | 3.406 | 86 | 18 | 78.6% |
| IQ4_NL | 8 | 8 | 21/s32 | 32 | 24576000 | 786431995 | 1 (16) | 15.953 | 3.406 | 12546047914 | 2678783982 | 78.6% |
| BF16 | float | f32 | 32/f32 | 2560 | 7680 | 19660800 | 1 (0) | 3.719 | 3.719 | 73113600 | 73113600 | 0.0% |
| **20 types** | | | | | **274048256** | **6670131200** | | **8.477** | **2.784** | **56542735360** | **18569418240** | **67.2%** |

XMAD kernel coverage: every quantized weight tensor has rows of whole passes.

### Instructions per decoded token, weighted sums

Thread-instructions of one decoded position by SASS mnemonic: each type's multiply-adds times the measured instructions per multiply-add of its format. Derived multiply-adds times measured loop counts; the activation staging, cross-lane reductions and output stores outside the loops are not counted here.

```
design: today (fp32 FFMA kernels, sm_52)
	LOP32I	10.730 G
	FFMA	9.720 G
	FADD	5.132 G
	SHR	4.721 G
	BFE	4.243 G
	ISETP	2.527 G
	SHL	2.302 G
	FADD32I	2.257 G
	MOV32I	1.951 G
	LOP3	1.887 G
	LDS	1.668 G
	SEL	1.573 G
	LDG	1.312 G
	IADD	1.224 G
	LEA	1.175 G
	LOP	0.640 G
	PRMT	0.545 G
	FMUL	0.451 G
	XMAD	0.439 G
	DEPBAR	0.433 G
	IADD32I	0.431 G
	ISCADD	0.278 G
	I2F	0.274 G
	F2F	0.205 G
	POPC	0.197 G
	BRA	0.108 G
	ISET	0.060 G
	IADD3	0.059 G
	total	56.543 G
```

```
design: least-instruction XMAD (int8 activations, sm_52)
	XMAD	6.724 G
	PRMT	2.377 G
	LOP32I	2.351 G
	LDS	1.293 G
	SHR	1.191 G
	LOP3	0.926 G
	LDG	0.581 G
	I2F	0.519 G
	IADD	0.451 G
	SHL	0.426 G
	FFMA	0.421 G
	LOP	0.394 G
	DEPBAR	0.343 G
	IADD32I	0.098 G
	BFE	0.094 G
	FMUL	0.090 G
	F2F	0.079 G
	MOV32I	0.047 G
	FADD	0.046 G
	IADD3	0.042 G
	ISETP	0.036 G
	BRA	0.035 G
	ISCADD	0.002 G
	ISET	0.001 G
	total	18.569 G
```

Weighted sums per token: 274048256; instructions today 56542735360; instructions with the XMAD kernels 18569418240; reduction 67.2%.

## mtp head: /mnt/sentry-nfs/flash-next-q2/mtp-Qwen3.8-Flash-Next-Q8_0.gguf

### Weights by block value width, per tensor (routed expert tensors summed over their experts)

| tensor | format | weights | value width: weights | sub-scale width: groups | sub-offset width: groups | recipe decoder check |
|---|---|---|---|---|---|---|
| output.weight | Q8_0 | 635699200 | 8:635699200 |  |  | ok |
| blk.48.attn_k.weight | Q8_0 | 1310720 | 8:1310720 |  |  | ok |
| blk.48.attn_output.weight | Q8_0 | 15728640 | 8:15728640 |  |  | ok |
| blk.48.attn_q.weight | Q8_0 | 31457280 | 8:31457280 |  |  | ok |
| blk.48.attn_v.weight | Q8_0 | 1310720 | 8:1310720 |  |  | ok |
| blk.48.ffn_down_exps.weight | Q8_0 | 838860800 | 8:838860800 |  |  | ok |
| blk.48.ffn_down_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.48.ffn_gate_exps.weight | Q8_0 | 838860800 | 8:838860800 |  |  | ok |
| blk.48.ffn_gate_inp.weight | F32 | 1310720 | float |  |  | float |
| blk.48.ffn_gate_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.48.ffn_up_exps.weight | Q8_0 | 838860800 | 8:838860800 |  |  | ok |
| blk.48.ffn_up_shexp.weight | Q8_0 | 1638400 | 8:1638400 |  |  | ok |
| blk.48.hc_attn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.48.hc_attn_inject.weight | Q8_0 | 40960 | 8:40960 |  |  | ok |
| blk.48.hc_attn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.48.hc_ffn_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.48.hc_ffn_inject.weight | Q8_0 | 40960 | 8:40960 |  |  | ok |
| blk.48.hc_ffn_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.48.indexer.k_proj.weight | BF16 | 327680 | float |  |  | float |
| blk.48.indexer.q_proj.weight | BF16 | 1310720 | float |  |  | float |
| blk.48.nextn.eh_proj.weight | Q8_0 | 13107200 | 8:13107200 |  |  | ok |
| blk.48.nextn.hc_head_down.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |
| blk.48.nextn.hc_head_up.weight | Q8_0 | 3276800 | 8:3276800 |  |  | ok |

### Multiply-adds per decoded token by weight value width

One position; dense tensors count every weight once; routed experts weighted by the picks file (47 layers measured, sum of expected picks per layer 10.000; 3 expert tensors without a measured layer use 10/experts); 0 expert tensors measured. Derived from the file.

| format | value width (bits) | multiply-adds | share |
|---|---|---|---|
| BF16 | float | 1638400 | 0.21% |
| F32 | float | 1310720 | 0.17% |
| Q8_0 | 8 | 772423680 | 99.62% |
| **total** | | **775372800** | 100% |

### Weighted-sum types per decoded token

A type is (format, weight value width, activation width, accumulator width, sum length). Weighted sums, multiply-adds, widths and sum lengths are derived from the file; instructions per multiply-add are measured from the SASS above (today: the task loop of the span matvec; XMAD design: the inner loop of the kernel of the format, or today's loop for float formats). Accumulator minimum = weight + activation + log2(length) bits; both designs accumulate in 32. n terms/XMAD is the most products of the two widths one 16x16 multiply can sum (derived); the kernels use one term per XMAD at every width.

| format | weight bits | activation bits | accumulator bits (min/used) | sum length | weighted sums | multiply-adds | n terms/XMAD (spacing) | today instructions per multiply-add | XMAD-design instructions per multiply-add | today instructions | XMAD-design instructions | reduction |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| F32 | float | f32 | 32/f32 | 2560 | 512 | 1310720 | 1 (0) | 2.625 | 2.625 | 3440640 | 3440640 | 0.0% |
| Q8_0 | 8 | 8 | 21/s32 | 32 | 23831040 | 762593280 | 1 (16) | 5.500 | 2.062 | 4194263040 | 1572848640 | 62.5% |
| Q8_0 (64-value pass) | 8 | 8 | 21/s32 | 32 | 307200 | 9830400 | 1 (16) | 5.500 | 2.312 | 54067200 | 22732800 | 58.0% |
| BF16 | float | f32 | 32/f32 | 2560 | 640 | 1638400 | 1 (0) | 3.719 | 3.719 | 6092800 | 6092800 | 0.0% |
| **4 types** | | | | | **24139392** | **775372800** | | **5.491** | **2.070** | **4257863680** | **1605114880** | **62.3%** |

XMAD kernel coverage: every quantized weight tensor has rows of whole passes.

### Instructions per decoded token, weighted sums

Thread-instructions of one decoded position by SASS mnemonic: each type's multiply-adds times the measured instructions per multiply-add of its format. Derived multiply-adds times measured loop counts; the activation staging, cross-lane reductions and output stores outside the loops are not counted here.

```
design: today (fp32 FFMA kernels, sm_52)
	LOP32I	0.991 G
	FFMA	0.800 G
	FADD32I	0.772 G
	BFE	0.386 G
	LDG	0.242 G
	LDS	0.194 G
	LEA	0.193 G
	PRMT	0.193 G
	IADD	0.109 G
	XMAD	0.097 G
	FADD	0.074 G
	IADD32I	0.061 G
	MOV32I	0.036 G
	ISETP	0.024 G
	F2F	0.024 G
	SHL	0.013 G
	BRA	0.012 G
	ISET	0.012 G
	LOP	0.012 G
	IADD3	0.012 G
	DEPBAR	0.000 G
	ISCADD	0.000 G
	SHR	0.000 G
	total	4.258 G
```

```
design: least-instruction XMAD (int8 activations, sm_52)
	XMAD	0.772 G
	PRMT	0.386 G
	LDG	0.104 G
	LDS	0.103 G
	DEPBAR	0.098 G
	FFMA	0.027 G
	F2F	0.024 G
	FMUL	0.024 G
	I2F	0.024 G
	IADD32I	0.019 G
	IADD	0.007 G
	ISETP	0.006 G
	BRA	0.006 G
	FADD	0.001 G
	LOP32I	0.001 G
	SHL	0.001 G
	ISCADD	0.000 G
	ISET	0.000 G
	LOP	0.000 G
	SHR	0.000 G
	total	1.605 G
```

Weighted sums per token: 24139392; instructions today 4257863680; instructions with the XMAD kernels 1605114880; reduction 62.3%.

