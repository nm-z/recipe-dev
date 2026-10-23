# Native Qwen decode check

`make check-qwen-decode` now builds an x86-64 assembly checker. Supply `MODEL`, `PROMPT_IDS`, and `EXPECTED_IDS`, and set `RECIPE_LARGE_ALLOC_OK=1` after coordinating resources. The tracked prompt and expected IDs are in `tests/fixtures/qwen-decode` and preserve the issue 26 regression's 40 prompt tokens and 24 generated tokens.

The checker loads the full model, prefills the complete prompt, runs 23 subsequent decode steps, and compares all 24 generated IDs. It scans every final vocabulary logit for finiteness and requires the expected cache position and successful model close. End-to-end prefill and decode timings use the monotonic host clock after synchronized steps. These timings describe full decode, rather than isolated matvec execution.

The launcher defaults to nv4. `RECIPE_QWEN_GPU=6` selects the checked nv6 K80 UUID and holds its lock in addition to both canonical locks. This allows correctness checks while the preserved Flash Next holder occupies nv4. A K80 receipt does not establish nv4 performance. Other override values are rejected.

`make check-qwen-decode-gates` checks the native acceptance program without GPU calls. A separate assembly model stub must pass the valid receipt and fail wrong IDs, a nonfinite logit, incorrect position, close failure, and model-open failure. These controlled checks validate the acceptance boundary; the full-model command provides runtime evidence.

## CPU backend

The public CPU command accepts a GGUF model, an offline token ID file, a generation count, and an output module path:

```sh
./recipe cpu MODEL.gguf tests/fixtures/cpu-qwen/prompt.ids 24 build/cpu.so
make check-cpu-qwen MODEL=MODEL.gguf
```

The command writes an ELF64 `ET_DYN` shared object itself, loads it with `dlopen`, resolves `recipe_kernel`, and runs the existing Qwen graph with host buffers. The module contains position-independent x86-64 kernels for F32, Q8_0, Q4_K, and Q6_K contraction, addition, RMS normalization, SiLU multiplication, RoPE, and the three attention passes. AVX and FMA support and enabled OS vector state are required. Scalar `expf` and `tanhf` use the existing system math library. CPU execution does not enter GPU discovery or kernel compilation.

CPU contractions preserve independently rounded 32-element runs for F32 and Q8_0 and 256-element blocks for Q4_K and Q6_K. They sum the runs in CPU partition order. Attention scales the query before its 64-lane FMA reduction and preserves the online softmax and value accumulation order. The implementation executes these kernels serially.

The fixed CPU fixture contains 40 prompt IDs and 24 greedy output IDs from the established Recipe CPU reference with Qwen2.5-1.5B-Instruct Q4_K_M and `stored` configuration. `check-cpu-qwen` requires exact IDs, all 151936 final logits to be finite, position 63, and a successful public command. The assembly native checker is also available as:

```sh
./build/check-cpu-qwen MODEL.gguf tests/fixtures/cpu-qwen/prompt.ids \
  tests/fixtures/cpu-qwen/expected.ids build/cpu-native.so
make check-cpu-emitter
```

The emitter checks cover ELF metadata, exact emitted code bytes, `dlopen` execution, invalid calls, the 64-lane attention scratch reset, the archived bitwise F32 CPU contraction, and the existing `1e-6` quantized numerical gate. These checks support the model acceptance check; they do not establish full-model ID equality by themselves.

`qwen_open_cpu(model_path, capacity, module_path, out_model)` loads an already emitted module. `elf_write_so(path)` emits the complete CPU module, and `elf_write_kernel(path, code, byte_count)` writes a caller-supplied position-independent body. The exported kernel follows the SysV ABI: a parameter pointer array, a `QK_*` selector, and the model context. The existing Qwen field offsets remain stable; CPU metadata extends the model context to 704 bytes.
