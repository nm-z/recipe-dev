# Native Qwen decode check

`make check-qwen-decode` now builds an x86-64 assembly checker. Supply `MODEL`, `PROMPT_IDS`, and `EXPECTED_IDS`, and set `RECIPE_LARGE_ALLOC_OK=1` after coordinating resources. The tracked prompt and expected IDs are in `tests/fixtures/qwen-decode` and preserve the issue 26 regression's 40 prompt tokens and 24 generated tokens.

The checker loads the full model, prefills the complete prompt, runs 23 subsequent decode steps, and compares all 24 generated IDs. It scans every final vocabulary logit for finiteness and requires the expected cache position and successful model close. End-to-end prefill and decode timings use the monotonic host clock after synchronized steps. These timings describe full decode, rather than isolated matvec execution.

The launcher defaults to nv4. `RECIPE_QWEN_GPU=6` selects the checked nv6 K80 UUID and holds its lock in addition to both canonical locks. This allows correctness checks while the preserved Flash Next holder occupies nv4. A K80 receipt does not establish nv4 performance. Other override values are rejected.

`make check-qwen-decode-gates` checks the native acceptance program without GPU calls. A separate assembly model stub must pass the valid receipt and fail wrong IDs, a nonfinite logit, incorrect position, close failure, and model-open failure. These controlled checks validate the acceptance boundary; the full-model command provides runtime evidence.
