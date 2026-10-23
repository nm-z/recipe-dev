# Issue 10 CPU training proof packet

Scope: native script parser, sequential reverse-mode graph, MSE, and AdamW. Owned implementation files: `src/train.s`, `tools/train_main.s`, `tools/check_train.s`, `tools/check_train.sh`, and `examples/training/`. No commits, pushes, GPU work, external trainer, or Makefile/dispatcher changes.

The packet contains frozen source copies, test scripts, the exact original CSV fixture, the executable training script, actual host information, GNU as/ld commands in `real-output.txt`, compiled CPU binaries, test outputs, actual trained weights, and SHA256SUMS. The training/check binaries link only libc/libm with the libc startup objects.

Execution host: archy, Intel Xeon E5-2620 v3, x86_64, GNU Binutils 2.47. Files reside on local ext4 `/dev/sdb3`. Execution timestamp: 2026-10-04 00:28:32 UTC.

Requested graph: input 2, linear 8, tanh, linear 2, MSE. CSV rows: 8. Epochs: 80. AdamW learning rate: 0.02. Initialization seed: 7. Actual parameters: 42.

Actual initial loss: 0.48824709791552523.
Actual final loss: 0.00062876433254936573.
Requested aim: final loss <= 0.0013. The observed result satisfies this aim.

Saved artifact: `examples/training/run/tiny.weights`.
Saved weights SHA256: `cc9b23f25159f86ed57ed12be9e8e3d9357dab33d2c02f83632a7228af876b42`.
Original fixture SHA256: `49d772b1270be6086e7cb13d7048d935b478b9ee790d955149f0bd9eccf553f2`.

Central finite-difference checks at initialization perturb every parameter by +/-1e-6:

- Requested graph, 42 parameters: maximum absolute error 5.9023091969478969e-11.
- Deeper graph, 35 parameters: maximum absolute error 1.1932509841328098e-10.
- Eight-node graph at maximum width 16, 626 parameters: maximum absolute error 2.2287420520239465e-10.

All are below the required absolute error tolerance of 1e-6. This checks the analytic reverse pass against scalar loss differences. It does not claim equivalence with another framework's initialization or optimizer defaults.

Repeated 80-epoch training produces the same saved weights hash. Malformed scripts, excessive dimensions/nodes/rows, nonfinite CSV values and learning rates, empty data, extra CSV fields, trailing tokens, missing files, unwritable output, and incorrect argument counts return status 1. Each training/check case is bounded by a 10-second timeout, and timeout/crash status does not count as rejection. The archy test exit status is 0.

The native format, parameter order, initialization, optimizer constants, parser limits, and ABI are documented in `examples/training/README.md`. Input/output widths are fixed at 2; intermediate widths and the sequential graph are generic within documented limits. The trainer uses global scratch storage and is non-reentrant.

For independent QC, first verify `sha256sum -c SHA256SUMS`. Copy the packet to a writable directory, then run `sh tools/check_train.sh` there. The frozen packet itself is read-only. The lead integrates `train_main(argv_pointer,path_count)->status` and owns Makefile/dispatcher changes. This packet is QC-ready; independent QC and issue closure remain outstanding.
