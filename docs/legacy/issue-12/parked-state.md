## State

Parked for the assembly port. Shared-tree changes are in `recipe.rs` and `build.rs`; they are uncommitted. Elision requires `RECIPE_BARRIER_ELIDE=1`, fusion requires `RECIPE_SCALAR_FUSION=1`, and the device profiler requires `RECIPE_BARRIER_PROBE=1` at build time. The combined guarded tree has not been rebuilt or exercised. The separate A and B scratch builds compiled; their GPU comparisons did not start before the cutoff.

## Measurements

4-block Flash Next, nv2, 32 generated tokens and 31 executed decode steps: 308 grid barriers per step; mean first-to-last workgroup arrival spread 2718.125419 us per step; probe reduction overhead 1231.740 us per step; head and full-kernel intervals are in the exact result table. Profiled decode was 35.14 tok/s. The 32 greedy IDs match the existing owner run. These are instrumented baseline measurements, not evidence that A or B improves performance.

## Evidence

- `/home/nate/codex/recipe-barrier/results/base-probe-fn4.err`: complete baseline output and compact device-clock rows.
- `/home/nate/codex/recipe-barrier/results/before.json`: exact aggregate measurements.
- `/home/nate/codex/recipe-barrier/results/before.md` and `before-gate.json`: result table and anti-slop PASS.
- `/home/nate/codex/recipe-barrier/recipe.rs.patch` and `build.rs.patch`: exact guarded shared-tree changes.
- `/home/nate/codex/recipe-barrier/park-gate.json`: anti-slop results for the new Rust hunks.
- `/home/nate/codex/recipe-barrier/old-elision-patch.json`: recovered Sep 27 elision source from the owner's transcript.
- archy: `/home/nate/codex/flashnext/barrier-a-build.log`, `barrier-b-build.log`, `barrier-a-probe-build.log`, and `barrier-b-probe-build.log`: successful separate scratch builds.

## Remaining work

A and B need paired GPU barrier counts, arrival spread, tok/s, and greedy ID checks on 4-block Flash Next and Qwen2.5-1.5B. The final-head tuner endpoint issue is not fixed. No new GPU work is queued.
