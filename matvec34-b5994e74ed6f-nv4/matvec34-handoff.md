# `Matvec_34`

| `field` | `value` |
| --- | --- |
| `issues` | `4,25,34,36` |
| `source_state` | `untracked,unstaged,uncommitted` |
| `proof_root` | `archy:/home/nate/codex/asm-port/recipe-predict/matvec34-b5994e74ed6f-nv4` |
| `build` | `node=archy,build_exit=0,GNU_as_and_Rust` |
| `GPU_device` | `nv4,visible_ordinal=0,driver_device=0,sm=52` |
| `GPU_UUID` | `GPU-906e6ede-6cde-d0dd-5110-d1bb8bf2458d` |
| `GPU_lock` | `/home/nate/codex/asm-port/nv4.lock` |
| `GPU_environment` | `CUDA_DEVICE_ORDER=PCI_BUS_ID,CUDA_VISIBLE_DEVICES=4` |
| `job_bound` | `timeout_seconds=180,kill_grace_seconds=5` |
| `max_fixture_weight_bytes` | `3063808` |
| `GGUF_source_sha256` | `7b1c510aef0cc5eb318fc3717a01407ebb0670cc23d63cb00594fd02a9de912f` |

## `Owned_files`

| `path` | `SHA256` |
| --- | --- |
| `/home/nate/Desktop/recipe-asm/src/ptx_q5.s` | `b5994e74ed6f8cc123feb779b5584384c55fa2995306495ff360f168e9212e66` |
| `/home/nate/Desktop/recipe-asm/src/ptx_q3.s` | `bf634b7b08b111614c8bfb69c11535de7739b334fa5eca04d15d40d0b48f873c` |
| `/home/nate/Desktop/recipe-asm/src/ptx_f16.s` | `af12bd7bb36abaf55ea5a8c47298ce276d508082c61c5b508034a0e92d0149f0` |
| `/home/nate/Desktop/recipe-asm/tests/check_q5_q3.rs` | `1d9b976ad6800edba7f2e4883dcb6dbf66ef63a53791b7a17a85ee16ee28316a` |
| `/home/nate/Desktop/recipe-asm/tests/check_f16.rs` | `1b9b6721e901ec678c2409c122d3395d90851a675f6791bbd0dbf8b7fc25c98c` |
| `/home/nate/Desktop/recipe-asm/tests/check_qk_f16_bounds.rs` | `894e9b8c8ccf82e49ef64986fda21e620ce26ba98b1d8369fa5d1d68a7c83315` |

## `Arithmetic_contract`

| `field` | `value` |
| --- | --- |
| `global_thread_index` | `u64(block_id)*threads+thread_id` |
| `row_index` | `global_thread_index>>5` |
| `row_guard` | `u64_row>=u64_rows,branch_DONE_before_u32_narrowing` |
| `column_cursor` | `u64_lane,step=32,u64_cols_guard_before_u32_narrowing` |
| `Q5_K_max_row_stride` | `2952790016` |
| `Q3_K_max_row_stride` | `1845493760` |
| `F16_BF16_supported_bound` | `u64(rows)*u64(cols)<=9223372036854775807` |
| `F16_BF16_outside_bound` | `branch_DONE_before_weight_access_and_byte_shift` |
| `kernel_ABI` | `w=u64,x=u64,y=u64,rows=u32,cols=u32` |
| `emitter_ABI` | `rdi=buffer,esi=sm,rdx=NUL_name,rax=length_excluding_NUL` |

## `Arithmetic_only_proof`

| `field` | `value` |
| --- | --- |
| `method` | `emitted_instruction_sequence_checks,independent_CPU_u128_arithmetic` |
| `formats` | `Q5_K,Q3_K,F16,BF16` |
| `row_cases_per_format` | `756` |
| `cursor_cases_per_format` | `416` |
| `legacy_alias_example` | `old_row=0,wide_row=134217728` |
| `legacy_row_aliases_per_format` | `39` |
| `legacy_cursor_wraps_per_format` | `61` |
| `widest_next_cursor` | `4294967326` |
| `dense_span_cases_per_format` | `49,rejected=3` |
| `sequence_mutants` | `row,cursor,dense_span,rejected` |
| `giant_allocations` | `0` |
| `GPU_boundary_launches` | `0` |
| `exit` | `0` |
| `path` | `results/bounds.log` |

## `Ordinary_GPU_proof`

| `format` | `positive` | `negative_controls` | `selected_real_rows` |
| --- | --- | --- | --- |
| `Q5_K` | `cases=10,mismatches=0,guards=0` | `high=1220,low=1220,scale=1220,exit=1_each` | `rows=[0,1280,2559],cols=6144,max_relative_error=0,guards=0` |
| `Q3_K` | `cases=10,mismatches=0,guards=0` | `high=1217,low=1219,scale=1214,exit=1_each` | `rows=[0,124160,248319],cols=5120,max_relative_error=0,guards=0` |
| `F16` | `cases=17,mismatches=0,guards=0,uploads=0` | `six_controls,exit=1_each` | `rows=0` |
| `BF16` | `cases=17,mismatches=0,guards=0,uploads=0` | `six_controls,exit=1_each` | `rows=[0,256,511],cols=2560,max_relative_error=0,guards=0,uploads=0` |

| `field` | `value` |
| --- | --- |
| `F16_BF16_positive_cases` | `65536_encoding_patterns,11_exact_normal_matrices,5_signed_subnormal_matrices` |
| `normal_matrix_rows_cols` | `[(0,33),(1,0),(1,1),(3,3),(7,31),(9,33),(17,47),(33,257),(65,511),(129,1003),(19,6143)]` |
| `subnormal_matrix_rows_cols` | `[(1,1),(7,17),(9,33),(17,257),(33,1003)]` |
| `F16_encoded_nonzero_subnormals` | `2046` |
| `BF16_encoded_nonzero_subnormals` | `254` |
| `finite_and_infinity_comparison` | `f32_bits` |
| `NaN_comparison` | `is_nan` |
| `zero_dot_result` | `RN_accumulator_positive_zero` |
| `prelaunch_input_check` | `weights_and_x_readback_after_all_uploads` |
| `acceptance_scope` | `isolated_matvec_fixtures,selected_real_rows,arithmetic_contract` |

| `control` | `F16_data_mismatches` | `BF16_data_mismatches` | `guard_mismatches` |
| --- | --- | --- | --- |
| `conversion` | `65885` | `65758` | `0` |
| `sign` | `32093` | `32989` | `0` |
| `subnormal_flush` | `2113` | `321` | `0` |
| `row_stride` | `336` | `336` | `0` |
| `column_guard` | `63841` | `65633` | `0` |
| `row_guard` | `0` | `0` | `16_each` |

## `Proof_paths`

| `field` | `value` |
| --- | --- |
| `build` | `results/build.log` |
| `arithmetic` | `results/bounds.log,results/bounds.exit` |
| `summary` | `results/acceptance.txt` |
| `per_mode_logs` | `results/q5-*.log,results/q3-*.log,results/f16-*.log,results/bf16-*.log` |
| `actual_exit_codes` | `results/*.exit` |
| `source_and_log_hashes` | `results/proof.sha256` |
| `fixture_hashes` | `results/fixtures.sha256` |
| `emitted_PTX_hashes` | `results/ptx.sha256` |
| `handoff_hashes` | `results/handoff.sha256` |
| `preserved_Q5_Q3_baseline` | `archy:/home/nate/codex/asm-port/recipe-predict/qk-111fdd88d610-f2d34be58dc4` |
| `preserved_F16_BF16_baseline` | `archy:/home/nate/codex/asm-port/recipe-predict/f16-d9ce99c479ac-nv4` |
