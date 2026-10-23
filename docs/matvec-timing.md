# Q6 matvec kernel timing

## API

`ptx_emit_matvec_q6_k_timed` takes the same host arguments as `ptx_emit_matvec_q6_k`: `rdi` is the output buffer, `esi` is the target SM, and `rdx` is the entry name. Both return the emitted byte count. The untimed emitter retains its host ABI and five PTX parameters. Issue 43 changes its arithmetic to match actual Recipe: one thread per row, sequential FMA within each Q6 block, then ordered block accumulation. Both emitters use that same arithmetic and row mapping. The tracked baseline contains the ordered untimed emitter.

The timed PTX entry adds a sixth parameter, `.param .u64 metrics`. It points to an aligned, writable 32-byte device record. Initialize it before each launch and read it after the normal launch synchronization:

| Byte offset | Type | Initial value | Kernel reduction |
| --- | --- | --- | --- |
| 0 | u64 | UINT64_MAX | Minimum start timestamp across completed row threads |
| 8 | u64 | 0 | Maximum end timestamp across completed row threads |
| 16 | u64 | 0 | Completed output rows |
| 24 | u64 | 0 | Completed Q6/input FMA terms |

Each valid row thread reads `%globaltimer` before Q6 row setup and arithmetic. It increments a counter immediately after each executed FMA, including both the unrolled groups and column tails. After storing the output and executing `membar.gl`, it reads the end timestamp and atomically reduces the timestamps and completed-work counters into the record. Invalid row threads return without updating the record. There is no grid barrier, spinning last-block protocol, additional measurement dispatch, or CUDA-event timing.

The interval is `end_ns - start_ns`. The check calculates terms per second as `completed_terms * 1e9 / interval` and FMA FLOPs per second as twice that rate. It uses the downloaded completed count, not the launch dimensions, as the rate numerator. The interval spans participating row work, including counter increments and the output fence. It excludes launch latency, host copies, and the final atomic metric publication. This instrumentation changes the timed kernel's instruction count and register use. The reported rate describes the instrumented kernel, not an estimate of uninstrumented throughput.

NVIDIA documents `%globaltimer` as a global nanosecond timer for SM 3.0 and later, with behavior that depends on the target. The 64-bit atomic min/max instructions require SM 3.2 or later. This API is intended for the checked SM 5.2 device. Other targets require their own validation. See the [NVIDIA PTX ISA timer and atomic definitions](https://docs.nvidia.com/cuda/archive/12.1.1/parallel-thread-execution/index.html).

For zero completed rows or a nonpositive interval, no rate is valid. Callers must validate the record and avoid reusing one record for concurrent launches.

## Focused check

Run on Archy:

```bash
bash -x tools/check_matvec_timing.sh > build/matvec-timing-proof/actual-archy.txt 2>&1
```

The script acquires `/home/nate/codex/asm-port/nv0.lock`, then `nv4.lock`, and retains both through the check. It sets PCI bus ordering and visible device 4. Before any fixture allocation or dispatch, the native harness compares all 16 UUID bytes against `906e6ede6cded0dd5110d1bb8bf2458d`.

The native `as`/`ld` harness assembles the preserved baseline emitter as `ptx_emit_matvec_q6_k_original`. Before JIT or dispatch, it compares the revised untimed emitter's PTX against baseline output for the same device and entry name. The tracked baseline is `tests/fixtures/q6-timing-baseline.s`, so the check runs from a fresh source archive. `Q6_BASELINE_SOURCE` can select an explicit preserved baseline.

One harness invocation checks fixtures `(rows, cols) = (1, 1), (9, 17), (37, 259), (257, 1025)`. These cover inactive lanes, column tails, Q6 block boundaries, padded row warps, and multiple CTAs. Each fixture uses one untimed and one timed arithmetic dispatch. The maximum simultaneous fixture allocations total 276198 bytes, below 16 MiB. No model is loaded.

For each fixture, the harness checks bitwise output equality, 32 output guard words across the two buffers, four counter guard words, nonzero nondecreasing timestamps, exact completed rows, and exact completed terms. It rejects a matching untouched first output. Smaller fixtures can complete within one timer tick. If their start and end timestamps match, the harness reports `rate_unavailable=timer_resolution` and does not calculate a rate. The largest fixture must have a positive interval. Failure diagnostics include the fixture dimensions and all four counters. The check writes both emitted PTX variants, source hashes, and binary hashes. Cleanup frees all five allocations, both modules, and the CUDA context.

## Original warp reduction evidence

The following receipt predates the ordered arithmetic introduced for issue 43. It records the original issue 55 implementation and does not measure the current ordered kernel.

The focused check passed on Archy, SM 5.2, with UUID `906e6ede6cded0dd5110d1bb8bf2458d`. The native harness ran once and returned zero. All four fixtures passed bitwise output equality, output and counter guards, nonzero ordered timestamps, exact completed rows and terms, and unchanged untimed PTX against the frozen original emitter.

| Rows | Columns | Completed terms | Elapsed ns | Terms per second | FMA FLOPs per second |
| --- | --- | --- | --- | --- | --- |
| 1 | 1 | 1 | 1024 | 976562.500 | 1953125.000 |
| 9 | 17 | 153 | 1024 | 149414062.500 | 298828125.000 |
| 37 | 259 | 9583 | 3072 | 3119466145.833 | 6238932291.667 |
| 257 | 1025 | 263425 | 18432 | 14291720920.139 | 28583441840.278 |

The observed timestamp differences are multiples of 1024 ns. These small fixtures provide correctness evidence for the timing API; coarse intervals and instrumentation overhead limit their usefulness as throughput measurements. No full-model or uninstrumented throughput claim follows from these results.

An initial assembly attempt rejected a three-register fixture address before linking or any GPU harness invocation. The owned harness address expression was corrected, and its failed build log is preserved as `evidence/assembly-blocker.txt`. The subsequent successful assembly/link produced the sole GPU harness invocation. No additional GPU check was run.

The isolated remote directory is `/home/nate/work/recipe-matvec-issue55-20261004`. The frozen local packet is `build/matvec-timing-proof/frozen`, with one `issue55.patch`, baseline and dependency sources, exact command/output, PTX variants, source hashes, binary, and `SHA256SUMS`.

| Artifact | SHA-256 |
| --- | --- |
| Native check binary | 68133d9e99042011d87a7ce21278c72c2cc1893cb00f6138af10c2f91ecb2749 |
| Untimed emitted PTX | 2e9c59af5b4a6aac6ac8aedeadc9fadca1dba7dd18fcd8433c76733a7eab48a7 |
| Timed emitted PTX | 69d5d44ec674ca7fb0facd648213fbd031a9456644557b7236b128492bb9283e |

The raw successful log preserves the start and end timestamps and every `as`/`ld` command. Runtime source hashes passed after the check. Issue 9 packets remain unchanged. No model, holder, driver, parent file, branch, commit, or push was changed.
