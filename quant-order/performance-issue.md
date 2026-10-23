## Observation

The ordered Q8/Q4 candidate matches the saved seven-row actual Recipe fixtures and preserves the 24 Qwen IDs, but its saved full-model timing is substantially slower than the preceding F32-only candidate.

- Same model: Archy `/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf`.
- Same 40 prompt IDs and 24 expected generated IDs; 23 timed decode steps.
- Physical nv4 UUID `GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d`, serialized through `nv4.lock`.
- Before: `recipe-lead/f32-order39-98639647/decode.log`, decode_seconds=2.783070, decode_steps_per_second=8.264255.
- Candidate: `recipe-lead/quant-order/decode.log`, decode_seconds=16.202533, decode_steps_per_second=1.419531.
- Both: mismatches=0, finite_logits=151936, close=0.

These are saved sequential observations, not a randomized paired benchmark. Resident services were not changed. The candidate's Q4 implementation assigns a complete 256-element FMA run to each lane; for a 1536-column matrix only six lanes in each row warp have work. It also reloads scale metadata inside that run. Those source properties are concrete optimization targets; their individual time contributions have not been measured.

## Acceptance

Preserve the actual Recipe differential gate and model IDs while removing the observed full-model slowdown. Bind any claimed improvement to same-input, same-device paired timing and source identities. Keep the slow candidate and its proof unchanged. Do not relax the 1e-6 relative threshold.

Related: #41, #42, #4.
