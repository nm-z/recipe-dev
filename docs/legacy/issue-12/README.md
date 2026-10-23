# Issue 12: publish the parked barrier work

This repository preserves the complete parked state in [parked-state.md](parked-state.md), with the exact guarded recipe.rs/build.rs patches, recovered elision patch and historical evidence, raw baseline output, aggregate measurements, and historical gate results in [the evidence directory](../../evidence/issue-12/). The files are archival evidence. No prototype performance acceptance follows from them.

The saved upstream snapshot reports recipe-dev archived and issues 980, 981, 982, and 988 open and locked. This packet provides the repository publication content for lead integration. It does not claim that upstream was modified or that publication has already happened.

The parked combined tree was unbuilt and unmeasured. Separate A/B scratch builds compiled, but their GPU comparisons did not start. Elision, fusion, and profiling remain opt-in through the exact environment flags in the parked state. The paired Flash Next/Qwen comparisons and final-head tuner endpoint fix remain outstanding. No GPU work is queued by this packet.

Check: `bash docs/legacy/issue-12/check.sh`. The check verifies the saved archive/lock state and retained patch/evidence files. Independent QC and lead publication remain required.
