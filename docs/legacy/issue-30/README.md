# Issue 30: canonical GPU locks and retained legacy output

The launcher opens `/home/nate/codex/asm-port/nv0.lock` on descriptor 8, acquires it, then opens nv4.lock on descriptor 9 and acquires it. Both descriptors remain open across the selected check and its mutations. Device visibility is 4 with expected physical UUID `GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d`. The packet preserves the checks handoff's IQ1, IQ2, and IQ4 positive and mutation calls verbatim in tests/run_gpu.sh.

The saved [legacy-matvec.log](../../evidence/issue-30/legacy-matvec.log) reports both canonical locks, visible device 4, expected UUID, legacy add, F32 matvec, and Q8 matvec. Each output records zero mismatches. This is historical real GPU output, not a new GPU execution or throughput claim. The first unlocked failure remains excluded from performance evidence; the saved issue comment preserves that failure's history and the lock correction.

Check: `bash docs/legacy/issue-30/check.sh`. This checks launcher syntax and lock acquisition order, all IQ mutation lists, and the saved legacy output. The checks handoff launcher was copied exactly. No GPU check, other-model throughput run, allocation change, or holder reload occurs in this packet. Independent QC remains required.
