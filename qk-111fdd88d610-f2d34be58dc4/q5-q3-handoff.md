# `Q5_K_Q3_K`

| `field` | `value` |
| --- | --- |
| `issues` | `4,25` |
| `Q5_K_source` | `/home/nate/Desktop/recipe-asm/src/ptx_q5.s` |
| `Q5_K_sha256` | `111fdd88d6109ee7e9ed26c786175b8b126dc0ee81b0725e40ee544f3fe439fb` |
| `Q3_K_source` | `/home/nate/Desktop/recipe-asm/src/ptx_q3.s` |
| `Q3_K_sha256` | `f2d34be58dc47b933ec69b44b28408f1e3f333ea330431bc9680fb5b29934ca0` |
| `source_state` | `untracked,unstaged,uncommitted` |
| `check_source` | `/home/nate/claude/asm-port/check_q5_q3.rs` |
| `check_sha256` | `9bb289f5e59e8840b6d4fd69551a33c09fc08223166b977c91fb5aa0453b9601` |
| `build` | `node=archy,build_exit=0,GNU_as_and_Rust` |
| `proof_root` | `archy:/home/nate/codex/asm-port/recipe-predict/qk-111fdd88d610-f2d34be58dc4` |
| `accepted_scope` | `packed_fixtures,three_selected_real_rows_per_format` |
| `M02_source_sha256` | `7b1c510aef0cc5eb318fc3717a01407ebb0670cc23d63cb00594fd02a9de912f` |

## `ABI`

| `symbol` | `input` | `return` |
| --- | --- | --- |
| `ptx_emit_matvec_q5_k` | `rdi=buffer,esi=sm,rdx=NUL_name` | `rax=PTX_length_excluding_NUL` |
| `ptx_emit_matvec_q3_k` | `rdi=buffer,esi=sm,rdx=NUL_name` | `rax=PTX_length_excluding_NUL` |

| `field` | `value` |
| --- | --- |
| `kernel_parameters` | `w=u64,x=u64,y=u64,rows=u32,cols=u32` |
| `storage` | `row_major_packed_weights,f32_input,f32_output` |
| `block_items` | `256` |
| `Q5_K_block_bytes` | `176` |
| `Q3_K_block_bytes` | `110` |
| `row_stride` | `ceil(cols/256)*block_bytes` |
| `launch` | `threads=256,blocks=max(ceil(rows/8),1),one_warp_per_row` |
| `buffer_checks` | `buffer[len]=0,buffer_suffix_unchanged` |
| `PTX_lengths` | `Q5_K=2777,Q3_K=2643` |
| `compile_path` | `assembly_text_emitter,libcuda_driver_JIT` |
| `layout_reference` | https://raw.githubusercontent.com/ggml-org/llama.cpp/master/ggml/src/ggml-quants.c |

## `GPU`

| `field` | `value` |
| --- | --- |
| `node_device` | `archy:nv0` |
| `ordinal` | `0` |
| `sm` | `52` |
| `UUID` | `GPU-c767d250-4454-d181-d648-8706b5f2fb64` |
| `lock` | `/home/nate/codex/asm-port/nv0.lock` |
| `lock_command` | `flock,-x` |
| `environment` | `CUDA_DEVICE_ORDER=PCI_BUS_ID,CUDA_VISIBLE_DEVICES=0` |

## `Packed_fixtures`

| `field` | `value` |
| --- | --- |
| `cases_per_format` | `10` |
| `rows_cols` | `[(0,256),(1,0),(1,1),(3,255),(7,256),(9,257),(17,511),(33,768),(129,4096),(1024,4096)]` |
| `reference` | `logical_quant_scale_min_values_before_packing,integer_dot_product,f32_bit_comparison` |
| `roundtrip` | `independent_packed_block_decoder_equals_logical_weights` |
| `Q5_K_positive` | `exit=0,total_mismatches=0,guard_mismatches=0` |
| `Q3_K_positive` | `exit=0,total_mismatches=0,guard_mismatches=0` |
| `Q5_K_negative_high` | `exit=1,total_mismatches=1220,guard_mismatches=0` |
| `Q5_K_negative_low` | `exit=1,total_mismatches=1220,guard_mismatches=0` |
| `Q5_K_negative_scale` | `exit=1,total_mismatches=1220,guard_mismatches=0` |
| `Q3_K_negative_high` | `exit=1,total_mismatches=1217,guard_mismatches=0` |
| `Q3_K_negative_low` | `exit=1,total_mismatches=1219,guard_mismatches=0` |
| `Q3_K_negative_scale` | `exit=1,total_mismatches=1214,guard_mismatches=0` |

## `Real_packed_rows`

| `field` | `value` |
| --- | --- |
| `Q5_K_model` | `/home/nate/mnt/sentry-models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-00002-of-00003.gguf` |
| `Q5_K_tensor` | `blk.23.attn_output.weight,type=13,shape=[6144,2560]` |
| `Q5_K_file_offset` | `49980004928` |
| `Q5_K_selected_rows` | `[0,1280,2559]` |
| `Q5_K_result` | `exit=0,max_relative_error=0,total_mismatches=0,guard_mismatches=0` |
| `Q3_K_model` | `/home/nate/models/qwen27b/Qwen3.8-27B-UD-IQ2_XXS.gguf` |
| `Q3_K_tensor` | `output.weight,type=11,shape=[5120,248320]` |
| `Q3_K_file_offset` | `10995712` |
| `Q3_K_selected_rows` | `[0,124160,248319]` |
| `Q3_K_result` | `exit=0,max_relative_error=0,total_mismatches=0,guard_mismatches=0` |
| `reference` | `independent_GGUF_table_reader,packed_block_decoder,f64_dot_accumulator,f32_result` |
| `input` | `x[k]=((k*5)%3-1)/8` |

## `Proof_paths`

| `field` | `value` |
| --- | --- |
| `build` | `results/build.log` |
| `Q5_K_positive` | `results/q5-positive.log` |
| `Q5_K_negative_controls` | `results/q5-negative-high.log,results/q5-negative-low.log,results/q5-negative-scale.log` |
| `Q5_K_real` | `results/q5-real.log` |
| `Q3_K_positive` | `results/q3-positive.log` |
| `Q3_K_negative_controls` | `results/q3-negative-high.log,results/q3-negative-low.log,results/q3-negative-scale.log` |
| `Q3_K_real` | `results/q3-real.log` |
| `summary` | `results/acceptance.txt` |
| `source_and_log_hashes` | `results/proof.sha256` |
| `packed_fixture_hashes` | `results/fixtures.sha256` |
| `emitted_PTX_hashes` | `results/ptx.sha256` |
| `handoff_hashes` | `results/handoff.sha256` |
