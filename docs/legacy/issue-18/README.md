# Issue 18: reproduce parked barrier aggregates

Run `jq -Rs -f docs/legacy/issue-18/derive.jq docs/evidence/issue-18/base-probe-fn4.err`. The program reads the saved barrier_rows array and requires exactly 31 executed decode rows. Each row contains step index, barrier count, arrival spread in ns, probe overhead in ns, head interval in ns, full-kernel interval in ns, and the saved auxiliary value. Summed time columns are divided by 31 and 1000 to obtain microseconds per executed step.

| Measurement | Per executed step |
| --- | ---: |
| Grid barriers | 308 |
| First-to-last workgroup arrival spread | 2718.125419354839 us |
| Probe overhead | 1231.7398709677418 us |
| Head interval | 2942.9429677419357 us |
| Full-kernel interval | 14547.241290322581 us |

These are the corrected parked measurements for the instrumented 4-block Flash Next nv2 baseline: 32 generated tokens, 31 executed decode steps, and 35.14 tok/s. Per-token denominators differ: 298.375 barriers and 2633.184 us arrival spread per generated token. The saved 32 greedy IDs match the prior owner run as recorded in the parked handoff.

The combined guarded elision/fusion tree remained unbuilt and unmeasured. Separate scratch A/B builds compiled, but their GPU comparisons did not start. These baseline measurements do not establish prototype performance acceptance.

The real check recomputed all six aggregates from raw output and compared them to before.json. [recomputed.json](../../evidence/issue-18/recomputed.json) preserves the result; [recomputed-check.json](../../evidence/issue-18/recomputed-check.json) contains six true comparisons. No GPU command runs during derivation. Independent QC remains required.
