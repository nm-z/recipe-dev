# Additional M04 formats

Run `make check-extra-formats` on archy. The native packed checker covers Q3_K (GGUF type 11), Q5_K (type 13), and BF16 (type 30) with the existing product PTX emitters. It uses the same upload byte identity, output guards, nonfinite and zero-reference checks, and `1e-6` relative limit as the Q6 and IQ2 checks.

The ten frozen actual Recipe fixtures come from `archy:/home/nate/codex/asm-port/recipe-fuse/differential/cases`. Q3 and Q5 each cover dyadic, general, and real model rows. BF16 covers dyadic, general, subnormal, and real model rows. The check loads exact packed weights, input, output, and dimensions from the tracked fixture files. It does not rebuild or run the archived reference binary.

Three negative shader controls must return exit 1: remove Q3's high-bit contribution, remove Q5's high-bit contribution, and replace BF16's separate multiply and add with FMA. The latter reproduces the original fusion discrepancy. Negative controls use the same immutable input and reference bytes as their positive case.

The command assembles and links with `as` and `ld` and loads PTX through the CUDA driver. Both GPU locks and nv4's UUID are enforced. All contexts, modules, and allocations are cleaned up. These operator checks preserve the separate full-model requirements for M07 and M08.
