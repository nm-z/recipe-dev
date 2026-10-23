# Q6 arithmetic

Run `make check-q6-recipe` on archy. The launcher acquires both GPU locks and verifies nv4's UUID. It assembles and links the checker with `as` and `ld`; the CUDA driver compiles the emitted PTX.

The checker uploads the frozen packed weights and FP32 input, reads both back, and compares every byte before dispatch. It compares every output row with the archived actual Recipe output using the unchanged relative limit of `1e-6`. Nonfinite values and nonzero results for zero references fail. It also counts bit differences and checks eight output guard words on each side. Cleanup frees all device buffers, the module, the CUDA context, and host buffers.

The six fixtures use general and dyadic inputs at 7 by 256, 7 by 512, and 33 by 1536. Their bytes come from archy's archived `recipe-exch/differential/suite/q6-general` and `recipe-exch/differential/ordered-unroll/cases` directories. They contain actual Recipe results, not reconstructed scalar references.

The negative case runs the preserved old warp reduction on the original general fixture. It must fail the relative gate. Its observed maximum relative error is `1.021005833687e-6`, with one failed row and six bit differences. The ordered emitter matches all six frozen fixtures bit for bit.

The emitter maps one thread to each row, evaluates each 256-column Q6 block in column order with F32 FMA, and adds completed block totals in order. It unrolls groups of 16 columns and uses a scalar tail. Qwen's Q6 launch uses the corresponding scalar row grid. Row indices, cursors, and addresses remain 64-bit.

The timed emitter derives its PTX from the same untimed output. It inserts its counter increment after each FMA and publishes completed rows, completed terms, and kernel timestamps after the row store. The timing baseline tracks the ordered untimed emitter. The four timing fixtures verify tails, guards, exact completed work, and bitwise equivalence between timed and untimed outputs.
