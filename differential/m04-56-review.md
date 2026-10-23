| `issue` | `change` | `file` | `sha256` |
| --- | --- | --- | --- |
| 56 | `BF16_negative-subnormal:mul.rn.ftz_and_add.rn.ftz` | `/home/nate/codex/asm-port/m04-fuse/candidate56/tests/check_f16.rs` | `724db2214ff36a823bbbbf5a99ca701d35fecfe83e37e238fb5df06fa507e128` |
| 52 | `F16/BF16_emitter` | `/home/nate/Desktop/recipe-asm/src/ptx_f16.s` | `09f4240669d6ca9cbd232df3adee95460c24e00af4522cd5af68a055bde5df18` |

| `field` | `value` |
| --- | --- |
| `proof_root` | `archy:/home/nate/codex/asm-port/recipe-fuse/differential/candidate56` |
| `GPU_UUID` | `906e6ede6cded0dd5110d1bb8bf2458d` |
| `GPU_lock` | `/home/nate/codex/asm-port/nv4.lock` |
| `CUDA_DEVICE_ORDER` | `PCI_BUS_ID` |
| `CUDA_VISIBLE_DEVICES` | 4 |
| `test_binary_sha256` | `bf99b150cde0e1ee5c5635fb531d5e168ebbbbe8ee07fe21f94ecb3d7759c695` |
| `emitter_object_sha256` | `c1062c38d9f292c187221aeb80beb5270316589cf130b4cd49d0e4b6dc778883` |
| `old_test_sha256` | `9c640b20deabf4ee32d36620fcd744082d2a151815799d7e6526e65178aca167` |
| `old_packet` | `archy:/home/nate/codex/asm-port/recipe-fuse/differential/m04-review.md` |
| `old_results` | `archy:/home/nate/codex/asm-port/recipe-fuse/differential/candidate52/proof` |

| `mode` | `data_mismatches` | `guard_mismatches` | `actual_exit` | `expected_exit` |
| --- | --- | --- | --- | --- |
| `bf16_negative-subnormal` | 321 | 0 | 1 | 1 |

| `subnormal_shape` | `mismatches` | `first_actual_bits` | `first_reference_bits` |
| --- | --- | --- | --- |
| `1x1` | 1 | `00000000` | `80006000` |
| `7x17` | 7 | `00000000` | `004ae000` |
| `9x33` | 9 | `00000000` | `00544000` |
| `17x257` | 17 | `00000000` | `0010e000` |
| `33x1003` | 33 | `00000000` | `0054e000` |

| `proof` | `relative_path` |
| --- | --- |
| `actual_numerical_result` | `candidate56/proof/bf16-negative-subnormal/kernel.log` |
| `actual_exit` | `candidate56/proof/bf16-negative-subnormal/kernel.exit` |
| `mutated_PTX` | `candidate56/proof/bf16-negative-subnormal/bf16-negative-subnormal.ptx` |
| `build` | `candidate56/build.log` |
| `source_and_binary_hashes` | `candidate56/source.sha256` |
