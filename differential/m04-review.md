| `issue` | `change` | `file` | `sha256` |
| --- | --- | --- | --- |
| 52 | `F16/BF16:fma.rn_to_mul.rn_then_add.rn` | `/home/nate/codex/asm-port/m04-fuse/candidate52/src/ptx_f16.s` | `09f4240669d6ca9cbd232df3adee95460c24e00af4522cd5af68a055bde5df18` |
| 52 | `recipe_mode:archived_outputs,exact_counts,1e-6_relative,bit_mismatches` | `/home/nate/codex/asm-port/m04-fuse/candidate52/tests/check_f16.rs` | `9c640b20deabf4ee32d36620fcd744082d2a151815799d7e6526e65178aca167` |
| 52 | `negative-fused:restore_FMA` | `/home/nate/codex/asm-port/m04-fuse/candidate52/tests/check_f16.rs` | `9c640b20deabf4ee32d36620fcd744082d2a151815799d7e6526e65178aca167` |

| `field` | `value` |
| --- | --- |
| `issues` | `4,25,51,52` |
| `proof_root` | `archy:/home/nate/codex/asm-port/recipe-fuse/differential` |
| `GPU_UUID` | `906e6ede6cded0dd5110d1bb8bf2458d` |
| `GPU_lock` | `/home/nate/codex/asm-port/nv4.lock` |
| `reference_device` | `nv4,CUDA_VISIBLE_DEVICES=unset` |
| `assembly_device` | `CUDA_VISIBLE_DEVICES=4` |
| `CUDA_DEVICE_ORDER` | `PCI_BUS_ID` |
| `HOME` | `/home/nate` |
| `reference_API` | `Gguf.contract` |
| `reference_CLI_sha256` | `9fb956e55eaeb5a18e32cdb8edb7fa69374b9162258fa01ff71f21d30f6926ae` |
| `reference_rlib_sha256` | `d092a3f9986339870688ab110648f841e7bb84b5cf11c73732d4f05524ede7ce` |
| `compiled_reference_helper_sha256` | `c3e26c41a8b801ee62f96b107ae86b4a085a8cc6a6c15c74da83d21d95dedfea` |
| `archived_manifest_entries_checked` | 6 |
| `input_manifest_entries_checked` | 52 |
| `reference_calls_per_baseline_case` | 1 |
| `Q5/Q3_source_edits` | 0 |
| `Q5/Q3_after_column` | `CPU_checked_baseline_outputs` |
| `Q5/Q3_GPU_replay_after_F16_fix` | 0 |
| `storage_format_relative_threshold` | `1e-6` |
| `archived_F16/BF16_promotion` | `stored_formats=fp32,packed=false,run_key=f32` |
| `lane_tuning_configuration` | `enabled=1,window=16,temperature=0.03,candidates=0,1,2,4,8,16` |
| `chosen_lane_team` | `not_exposed_by_archive_trace` |
| `cache_and_schedule_records` | `cases/*/cache-schedule.txt,recipe.trace,tuner-state.txt` |
| `retained_native_files` | `cases/*/reference.cubin,cases/*/reference.ll` |

| `case` | `rows` | `cols` | `relative_mismatches_before` | `relative_mismatches_after` | `bit_mismatches_after` | `max_relative_error_after` |
| --- | --- | --- | --- | --- | --- | --- |
| `q5-dyadic` | 7 | 256 | 0 | 0 | 0 | 0 |
| `q5-general` | 7 | 256 | 0 | 0 | 7 | `9.367328304e-7` |
| `q5-real` | 3 | 6144 | 0 | 0 | 0 | 0 |
| `q3-dyadic` | 7 | 256 | 0 | 0 | 0 | 0 |
| `q3-general` | 7 | 256 | 0 | 0 | 6 | `6.548361780e-7` |
| `q3-real` | 3 | 5120 | 0 | 0 | 0 | 0 |
| `f16-dyadic` | 33 | 257 | 0 | 0 | 0 | 0 |
| `f16-general` | 33 | 257 | 3 | 0 | 0 | 0 |
| `f16-subnormal` | 17 | 257 | 0 | 0 | 0 | 0 |
| `bf16-dyadic` | 33 | 257 | 0 | 0 | 0 | 0 |
| `bf16-general` | 33 | 257 | 3 | 0 | 0 | 0 |
| `bf16-subnormal` | 17 | 257 | 0 | 0 | 0 | 0 |
| `bf16-real` | 3 | 2560 | 0 | 0 | 1 | `1.436719682e-7` |

| `case` | `kernel_exit` | `comparison_exit` | `relative_mismatches` | `bit_mismatches` | `max_relative_error` |
| --- | --- | --- | --- | --- | --- |
| `f16-negative-fused` | 1 | 1 | 3 | 27 | `2.695802904e-6` |
| `bf16-negative-fused` | 1 | 1 | 3 | 27 | `2.695802904e-6` |

| `existing_positive_suite` | `cases` | `encoding_patterns` | `data_mismatches` | `guard_mismatches` | `upload_mismatches` | `exit` |
| --- | --- | --- | --- | --- | --- | --- |
| `f16` | 17 | 65536 | 0 | 0 | 0 | 0 |
| `bf16` | 17 | 65536 | 0 | 0 | 0 | 0 |

| `arithmetic_model` | `values` | `reference_bit_mismatches` | `original_assembly_bit_mismatches` |
| --- | --- | --- | --- |
| `strided_fma_butterfly` | 33 | 27 | 0 |
| `strided_mul_add_butterfly` | 33 | 0 | 27 |
| `consecutive_fma_ordered` | 33 | 28 | 31 |

| `comparator_51` | `value` |
| --- | --- |
| `source_sha256` | `305b232cae522777cf894dc5a08f6217dab7c8e009109717fb892a1f2a7a4816` |
| `binary_sha256` | `b40fe2c395dcbeacbbd85e347d42b9e467e7b15c70f36d318b73aa10880de076` |
| `independent_regression_checks` | 101 |
| `independent_failed_checks` | 0 |
| `baseline_cases_recomputed_CPU_only` | 13 |
| `baseline_changed_exit_statuses` | 0 |
| `baseline_output_count_rejections` | 0 |

| `proof` | `path` |
| --- | --- |
| `baseline` | `cases/*/comparison-checked.log` |
| `correction` | `candidate52/proof/*/comparison.log` |
| `negative_and_existing_suites` | `candidate52/proof/*/kernel.log` |
| `arithmetic_cause` | `arithmetic-cause.log,check_arithmetic.rs` |
| `candidate_build` | `candidate52/build-check-f16.log,candidate52/candidate52.sha256` |
| `comparator` | `comparator51/compare.rs,comparator51/compare,comparator51/regression.log` |
| `fixtures` | `make_fixtures.rs,fixture-generation.log,cases/*/case.txt` |
| `original_fixtures` | `/home/nate/codex/asm-port/recipe-predict/matvec34-b5994e74ed6f-nv4` |
| `new_object_sha256` | `c1062c38d9f292c187221aeb80beb5270316589cf130b4cd49d0e4b6dc778883` |
| `new_test_binary_sha256` | `43346781ea4e7d506e35d8eea7d9d9bf1a0468c14015b9b27aa84d14a718c748` |
