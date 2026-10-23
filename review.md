| `issue` | `change` | `source` |
| --- | --- | --- |
| 27 | `bpe_init/bpe_encode/bpe_decode:error_cleanup,original_errno` | `/home/nate/Desktop/recipe-asm/src/bpe.s` |
| 27 | `bpe_destroy:owned_buffers_and_context` | `/home/nate/Desktop/recipe-asm/src/bpe.s` |
| 28 | `BOS/EOS:integer_type,scalar_count,vocabulary_range,enabled_missing_id` | `/home/nate/Desktop/recipe-asm/src/bpe.s` |
| 28 | `add_bos/add_eos:BOOL_type,scalar_count,value_0_or_1` | `/home/nate/Desktop/recipe-asm/src/bpe.s` |

| `file` | `sha256` |
| --- | --- |
| `/home/nate/codex/asm-port/tokenizer/review-fixes/bpe.s` | `45ef9a2ae39eb698e96bb02e9a502bedde118f8d54e39e64f854589a6f107a7b` |
| `/home/nate/Desktop/recipe-asm/src/bpe.s` | `45ef9a2ae39eb698e96bb02e9a502bedde118f8d54e39e64f854589a6f107a7b` |
| `archy:/home/nate/codex/asm-port/recipe-fuse/bpe-review.o` | `9d969a3c52086895e69c7d07f974d94223512cf84e9c4b87d41967df24d8b363` |
| `archy:/home/nate/codex/asm-port/recipe-fuse/build/bpe.o` | `9d969a3c52086895e69c7d07f974d94223512cf84e9c4b87d41967df24d8b363` |
| `archy:/home/nate/codex/asm-port/recipe-fuse/recipe` | `b15a43f2dafe821611fe70ad2bf0c552d8996ee6df0211202bf8e36cffb7c85b` |
| `archy:/home/nate/codex/asm-port/data/wiki.test.raw` | `173c87a53759e0201f33e0ccf978e510c2042d7f2cb78229d9a50d79b9e7dd08` |

| `issue` | `check` | `repetitions` | `allocation_failures` | `retained_allocations` | `errno` |
| --- | --- | --- | --- | --- | --- |
| 27 | `init_allocation` | 0 | 6 | 0 | -12 |
| 27 | `init_rejected` | 64 | 0 | 0 | -22 |
| 27 | `encode_rejected` | 128 | 2 | 0 | -22,-12 |
| 27 | `decode_rejected` | 128 | 1 | 0 | -22,-12 |

| `issue` | `other_live_allocation` | `final_allocations` | `final_bytes` | `proof` |
| --- | --- | --- | --- | --- |
| 27 | `preserved` | 0 | 0 | `/home/nate/codex/asm-port/tokenizer/review-fixes/check_alloc.log` |

| `issue` | `metadata_negative_cases` | `metadata_positive_cases` | `final_allocations` | `proof` |
| --- | --- | --- | --- | --- |
| 28 | 64 | 24 | 0 | `/home/nate/codex/asm-port/tokenizer/review-fixes/check_metadata.log` |

| `metadata_cases` | `values` |
| --- | --- |
| `BOS/EOS:accepted_integer_types` | `0,1,2,3,4,5,10,11` |
| `BOS/EOS:accepted_boundaries` | `0,255` |
| `BOS/EOS:negative_signed_types` | `1,3,5,11` |
| `BOS/EOS:rejected_vocabulary_limit` | 256 |
| `BOS/EOS:rejected_wide_ID` | 4294967296 |
| `BOS/EOS:rejected_noninteger_types` | `6,7,8,9,12` |
| `BOS/EOS:rejected_array_counts` | `0,1,2` |
| `BOS/EOS:enabled_missing_ID` | -22 |
| `BOS/EOS:invalid_BOOL_values` | `2,255` |
| `BOS/EOS:absent_or_disabled_flags` | `ids=[65]` |
| `BOS/EOS:both_enabled` | `ids=[0,65,255]` |

| `model` | `input_bytes` | `ids_count` | `cmp_exit` | `assembly_roundtrip` | `reference_roundtrip` | `ids_sha256` |
| --- | --- | --- | --- | --- | --- | --- |
| `qwen2.5-1.5b` | 2000 | 513 | 0 | 1 | 1 | `591b7d9861c28496f5092e5053368b17c8f5d92cfcf9343af069894bd1e71aba` |
| `flash-next-4blocks` | 2000 | 502 | 0 | 1 | 1 | `a8aeaa579b607e8097146481c17afdb0fa2b2e764e9fde109268ef636e2509d3` |

| `model` | `archy_path` |
| --- | --- |
| `qwen2.5-1.5b` | `/home/nate/models/qwen2/qwen2.5-1.5b-instruct-q4_k_m.gguf` |
| `flash-next-4blocks` | `/home/nate/models/flashnext-4blocks/Qwen3.8-Flash-Next-UD-IQ1_S-00001-of-00003.gguf` |
| `qwen_recipe_reference` | `/home/nate/codex/asm-port/recipe-fuse/qwen-reference.ids` |
| `flash_recipe_reference` | `/home/nate/codex/asm-port/recipe-fuse/flash-reference.ids` |

| `function` | `inputs` | `outputs` | `ownership` |
| --- | --- | --- | --- |
| `bpe_init` | `rdi=model_mapping,rsi=mapping_bytes` | `rax=context/-errno` | `borrowed_model_mapping` |
| `bpe_encode` | `rdi=context,rsi=utf8,rdx=bytes` | `rax=u32_ids,rdx=count` | `heap_alloc_result` |
| `bpe_decode` | `rdi=context,rsi=u32_ids,rdx=count` | `rax=utf8,rdx=bytes` | `heap_alloc_result` |
| `bpe_destroy` | `rdi=context_or_zero` | `rax=0` | `free:BP_TOKENS,BP_THASH,BP_MHASH,BP_SPECIAL,BP_SCRATCH,context` |

| `repro` | `file` |
| --- | --- |
| `allocator` | `/home/nate/codex/asm-port/tokenizer/review-fixes/check_alloc.rs` |
| `metadata` | `/home/nate/codex/asm-port/tokenizer/review-fixes/check_metadata.rs` |
| `models_makefile` | `/home/nate/codex/asm-port/tokenizer/review-fixes/check_models.sh` |
| `models_output` | `/home/nate/codex/asm-port/tokenizer/review-fixes/check_models.log` |
| `build_output` | `/home/nate/codex/asm-port/tokenizer/review-fixes/review-build.log` |
| `source_patch` | `/home/nate/codex/asm-port/tokenizer/review-fixes/bpe-review.patch` |
