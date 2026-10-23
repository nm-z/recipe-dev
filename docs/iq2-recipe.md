# IQ2_XXS arithmetic

Run `make check-iq2-recipe` on archy. The GPU launcher holds both GPU locks and verifies nv4's UUID. The native packed fixture checker compares every uploaded weight and input byte before dispatch, checks both output guards, and applies the unchanged `1e-6` relative limit against actual archived Recipe output. Nonfinite values and nonzero results for zero references fail.

The six frozen fixtures use general and dyadic inputs at 7 by 256, 7 by 512, and 33 by 1536. Their packed bytes and reference results come from archy's archived `recipe-exch/differential/suite/iq2-general` and `recipe-exch/differential/ordered-unroll/cases` directories. The checker reuses the same native comparison and cleanup path as Q6.

The old warp reduction is preserved as a negative control. On the original general fixture, it has three failed rows, seven bit differences, and maximum relative error `2.306179808535e-6`. The corrected emitter uses one thread per row, actual Recipe's scale evaluation order, sequential FMA within each 256-column block, and ordered block accumulation. It unrolls groups of eight columns and uses a scalar tail. Its row indices, cursors, and addresses remain 64-bit.

The command requires all six corrected outputs to pass and the preserved old reduction to fail. It uses x86-64 assembly and the CUDA driver, without Rust, LLVM, the CUDA toolkit, or NVRTC.
