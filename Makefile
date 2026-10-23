AS = as
LD = ld
ASFLAGS = --64 -I .
DYNAMIC_LINKER ?= /lib64/ld-linux-x86-64.so.2
CRT_START ?= /usr/lib/crt1.o /usr/lib/crti.o
CRT_END ?= /usr/lib/crtn.o
LDLIBS = -lc -lm
SOURCES = $(wildcard src/*.s)
OBJECTS = $(SOURCES:src/%.s=build/%.o)
QWEN_OBJECTS = $(addprefix build/,qwen.o qwen_weights.o qwen_model.o qwen_step.o weights.o gguf.o sys.o fmt.o heap.o ptx.o ptx_q4.o ptx_q6.o ptx_transformer.o ptx_attention.o rope.o cuda.o cuda_runtime.o cpu.o)
CUDA_OBJECTS = $(addprefix build/,ptx.o cuda.o cuda_runtime.o)
QUANT_OBJECTS = $(addprefix build/,ptx_q4.o ptx_q6.o ptx_q5.o ptx_q3.o ptx_f16.o ptx_iq1.o ptx_iq2.o ptx_iq4.o)
TRANSFORMER_OBJECTS = $(addprefix build/,ptx_transformer.o ptx_attention.o rope.o)
FLASH_CLIENT_OBJECTS = $(addprefix build/,flash_resident.o flash_gguf.o flash_ple_map.o cuda.o ptx.o cuda_runtime.o sys.o)
FLASH_NATIVE_OBJECTS = $(FLASH_CLIENT_OBJECTS) $(addprefix build/,flash_holder.o flash_server.o flash_verify.o)
FLASH_ENGINE_OBJECTS = $(addprefix build/,flash_ptx.o flash_engine.o)
FLASH_MATH_OBJECTS = $(addprefix build/,flash_math.o flash_scalar.o flash_attention_dot.o weights.o)
BPE_TEST_OBJECTS = $(addprefix build/,bpe.o bpe_unicode.o gguf.o sys.o fmt.o test-test_heap.o test-bpe_fixture.o)

recipe: $(OBJECTS)
	$(LD) -o $@ -dynamic-linker $(DYNAMIC_LINKER) $(OBJECTS) $(LDLIBS)

build/%.o: src/%.s
	@mkdir -p build
	$(AS) $(ASFLAGS) -o $@ $<

build/test-%.o: tests/%.s tests/test.inc
	@mkdir -p build
	$(AS) $(ASFLAGS) -o $@ $<

build/tool-%.o: tools/%.s
	@mkdir -p build
	$(AS) $(ASFLAGS) -o $@ $<

build/qwen_model.o build/qwen_step.o build/cpu.o build/cpu_main.o build/x86.o: src/qwen_layout.inc
build/weights.o build/x86.o: src/weight_decode.inc
build/flash_resident.o build/flash_gguf.o build/flash_holder.o build/flash_ptx.o build/flash_engine.o: src/flash_layout.inc src/flash_cuda_api.inc
build/flash_resident.o build/flash_gguf.o build/flash_holder.o build/flash_server.o build/flash_verify.o build/flash_ple_map.o: src/flash_native.inc

# Members publish complete source snapshots before these targets can link.
build/resident: build/tool-resident_main.o $(FLASH_NATIVE_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)

build/ggufdump: build/tool-ggufdump.o $(FLASH_CLIENT_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)

build/flash-attach: build/tool-flash_attach.o build/flash_verify.o $(FLASH_CLIENT_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)

build/flash-emit: build/tool-flash_emit.o build/flash_ptx.o build/ptx.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)

build/flash-micro: build/tool-flash_micro.o build/flash_micro_ptx.o build/flash_ptx.o $(CUDA_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)

build/check-flash-graph: build/tool-flash_graph_check.o build/flash_attention.o build/flash_ple.o build/flash_ple_hash.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)

build/flash_attention.o build/flash_ple.o build/flash_ple_hash.o: src/flash_graph.inc

.PHONY: check-flash-graph
check-flash-graph: build/check-flash-graph
	./build/check-flash-graph

build/check-flash-math: build/tool-check_flash_math.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ -dynamic-linker $(DYNAMIC_LINKER) $^ $(LDLIBS)

.PHONY: check-flash-math
check-flash-math: build/check-flash-math
	./build/check-flash-math

# The first prerequisite is the harness; support code has no main entry point.
define harness
build/$(1): build/test-$(2).o build/test-test_support.o $(3)
	$$(LD) -o $$@ $$(CRT_START) $$^ -dynamic-linker $$(DYNAMIC_LINKER) $$(LDLIBS) $$(CRT_END)
endef
$(eval $(call harness,check-rope-table,check_rope_table,build/rope.o))
$(eval $(call harness,check-fixture-number,check_fixture_number,))
$(eval $(call harness,check-cuda-budget,check_cuda_budget,$(CUDA_OBJECTS)))
$(eval $(call harness,check-weights,check_weights,build/weights.o))
$(eval $(call harness,check-qwen-config,check_qwen_config,build/qwen.o build/gguf.o build/sys.o build/fmt.o build/heap.o))
$(eval $(call harness,check-qwen-step,check_qwen_step,build/qwen_step.o))
CPU_KERNEL_OBJECTS = $(addprefix build/,cpu.o elf.o x86.o)
$(eval $(call harness,check-cpu-kernels,check_cpu_kernels,$(CPU_KERNEL_OBJECTS)))
$(eval $(call harness,check-qwen-score-bytes,check_qwen_score_bytes,$(QWEN_OBJECTS)))
$(eval $(call harness,check-bpe-alloc,check_bpe_alloc,$(BPE_TEST_OBJECTS)))
$(eval $(call harness,check-bpe-metadata,check_bpe_metadata,$(BPE_TEST_OBJECTS)))
$(eval $(call harness,check-matvec-bounds,check_matvec_bounds,build/test-bounds_support.o build/ptx.o))
$(eval $(call harness,check-scalar-bounds,check_scalar_bounds,build/test-bounds_support.o build/ptx.o build/ptx_q4.o))
$(eval $(call harness,check-q6-bounds,check_q6_bounds,build/test-bounds_support.o build/ptx.o build/ptx_q6.o))
$(eval $(call harness,check-qk-f16-bounds,check_qk_f16_bounds,build/test-bounds_support.o build/ptx.o build/ptx_q5.o build/ptx_q3.o build/ptx_f16.o))
$(eval $(call harness,check-legacy-matvec,check_legacy_matvec,$(CUDA_OBJECTS) build/test-cuda_identity.o))
$(eval $(call harness,check-cuda,check_cuda,$(CUDA_OBJECTS) build/ptx_q4.o build/test-cuda_identity.o))
$(eval $(call harness,check-q6,check_q6,$(CUDA_OBJECTS) build/ptx_q6.o build/test-cuda_identity.o))
$(eval $(call harness,check-packed-recipe,check_packed_recipe,$(CUDA_OBJECTS) $(QUANT_OBJECTS) build/test-q6-original.o build/test-iq2-original.o build/test-cuda_identity.o))
build/test-iq2-original.o: tests/fixtures/iq2-recipe/old-emitter.s
	@mkdir -p build
	$(AS) $(ASFLAGS) -o $@ $<
	objcopy --redefine-sym ptx_emit_matvec_iq2_xxs=ptx_emit_matvec_iq2_xxs_original $@
build/test-q6-original.o: tests/fixtures/q6-recipe/old-emitter.s
	@mkdir -p build
	$(AS) $(ASFLAGS) -o $@ $<
	objcopy --redefine-sym ptx_emit_matvec_q6_k=ptx_emit_matvec_q6_k_original $@
$(eval $(call harness,check-q5-q3,check_q5_q3,$(CUDA_OBJECTS) build/ptx_q5.o build/ptx_q3.o build/test-cuda_identity.o))
$(eval $(call harness,check-f16,check_f16,$(CUDA_OBJECTS) build/ptx_f16.o build/test-cuda_identity.o))
$(foreach q,1 2 4,$(eval $(call harness,check-iq$(q),check_iq$(q),$(CUDA_OBJECTS) build/ptx_iq$(q).o build/test-cuda_identity.o)))
$(eval $(call harness,check-f32-order,check_contract_order,$(CUDA_OBJECTS) build/ptx_q4.o build/test-cuda_identity.o))
$(eval $(call harness,check-transformer,check_transformer,$(CUDA_OBJECTS) $(TRANSFORMER_OBJECTS) build/test-cuda_identity.o))
$(eval $(call harness,check-attention,check_attention,$(CUDA_OBJECTS) $(TRANSFORMER_OBJECTS) build/test-cuda_identity.o))
$(eval $(call harness,check-transformer-recipe,check_transformer_recipe,$(CUDA_OBJECTS) $(TRANSFORMER_OBJECTS) build/test-cuda_identity.o))
$(eval $(call harness,check-qwen-model,check_qwen_model,$(QWEN_OBJECTS) build/test-cuda_identity.o))
$(eval $(call harness,check-qwen-decode,check_qwen_decode,$(QWEN_OBJECTS) build/test-cuda_identity.o))
build/test-check_cpu_qwen.o: tests/check_qwen_decode.s tests/test.inc src/qwen_layout.inc
	@mkdir -p build
	$(AS) $(ASFLAGS) --defsym CPU_BACKEND=1 -o $@ $<
build/check-cpu-qwen: build/test-check_cpu_qwen.o build/test-test_support.o $(QWEN_OBJECTS) build/elf.o build/x86.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
$(eval $(call harness,check-qwen-decode-gates,check_qwen_decode,build/test-qwen_decode_stub.o))
$(eval $(call harness,check-resident-matvec,check_resident_matvec,$(FLASH_CLIENT_OBJECTS) $(FLASH_ENGINE_OBJECTS) build/test-oracle_row.o build/test-oracle_tables.o))
$(eval $(call harness,check-flash-f16,check_flash_f16,$(FLASH_CLIENT_OBJECTS) $(FLASH_ENGINE_OBJECTS) build/test-oracle_row.o build/test-oracle_tables.o))
build/flash_ptx.o: src/flash_kernels.ptx src/recipe_tanh_f32.ptx src/flash_libm.ptx src/flash_device.ptx
build/flash_micro_ptx.o: src/flash_micro_kernels.ptx src/persistent_barrier.ptx
.PHONY: check-persistent-p2p
check-persistent-p2p: build/flash-micro
	bash tools/check_persistent_p2p.sh

CPU_CHECKS = check-weights check-cuda-budget check-rope-table check-bpe-alloc check-bpe-metadata check-matvec-bounds check-scalar-bounds check-q6-bounds check-qk-f16-bounds check-qwen-step check-qwen-score-bytes
.PHONY: all clean check-cpu $(CPU_CHECKS)
all: recipe
check-cpu: $(CPU_CHECKS)
$(CPU_CHECKS): %: build/%
	./build/$@
check-bpe: check-bpe-alloc check-bpe-metadata
check-qwen-config: build/check-qwen-config
	./build/check-qwen-config "$(MODEL)"

# One launcher owns both canonical locks for every GPU command.
GPU_CHECKS = check-cuda check-transformer check-attention check-q6 check-legacy-matvec check-iq1 check-iq2 check-iq4 check-q5-q3 check-f16 check-f16-order check-f32-order check-quant-order check-transformer-recipe check-qwen-model check-qwen-decode check-resident-matvec
GPU_CHECKS += check-silu-recipe check-q6-recipe check-iq2-recipe check-extra-formats check-m04
.PHONY: $(GPU_CHECKS) check-bpe check-qwen-config check-transformer-fixtures
$(GPU_CHECKS):
	bash tests/run_gpu.sh "$@" "$(MODEL)" "$(PROMPT_IDS)" "$(EXPECTED_IDS)"
check-transformer-fixtures: build/check-fixture-number
	bash tests/transformer_fixture.sh tests/fixtures/transformer/fixtures positive
	bash tests/check_transformer_fixtures.sh
.PHONY: check-operator-inputs
check-operator-inputs: build/check-transformer-recipe build/check-fixture-number
	bash tests/check_operator_inputs.sh
.PHONY: check-qwen-decode-gates
check-qwen-decode-gates: build/check-qwen-decode-gates
	bash tests/check_qwen_decode_gates.sh
clean:
	rm -rf build recipe

FLASH_GRAPH_OBJECTS = $(addprefix build/,flash_graph.o weights.o flash_math.o flash_scalar.o flash_attention_dot.o flash_hc.o flash_forward.o flash_state.o flash_sample.o flash_attention.o flash_ple.o flash_ple_hash.o flash_blocks.o)
build/flash_graph.o build/flash_hc.o build/flash_forward.o build/flash_state.o build/flash_blocks.o: src/flash_graph.inc
build/check-flash-hc: build/tool-check_flash_hc.o build/flash_hc.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
build/check-flash-forward: build/tool-check_flash_forward.o build/flash_forward.o build/flash_hc.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
build/flash-decode: build/tool-flash_decode.o $(FLASH_GRAPH_OBJECTS) $(FLASH_ENGINE_OBJECTS) $(FLASH_CLIENT_OBJECTS) build/bpe.o build/bpe_unicode.o build/gguf.o build/fmt.o build/heap.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-hc check-flash-forward
check-flash-hc: build/check-flash-hc
	./build/check-flash-hc
check-flash-forward: build/check-flash-forward
	./build/check-flash-forward
build/check-flash-blocks: build/tool-flash_blocks_check.o build/flash_blocks.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-blocks
check-flash-blocks: build/check-flash-blocks
	./build/check-flash-blocks
build/flash-graph-schema: build/tool-flash_graph_schema.o build/flash_graph.o $(FLASH_NATIVE_OBJECTS) $(FLASH_ENGINE_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
$(eval $(call harness,check-iq-bounds,check_iq_bounds,build/test-bounds_support.o build/ptx.o build/ptx_iq1.o build/ptx_iq2.o build/ptx_iq4.o))
.PHONY: check-iq-bounds
check-iq-bounds: build/check-iq-bounds
	./build/check-iq-bounds

check-cpu: check-iq-bounds
build/check-flash-sample: build/tool-check_flash_sample.o build/flash_sample.o build/flash_forward.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-sample
check-flash-sample: build/check-flash-sample
	./build/check-flash-sample
build/train: build/tool-train_main.o build/train.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
build/check-train: build/tool-check_train.o build/train.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-training
check-training:
	sh tools/check_train.sh

$(eval $(call harness,check-cpu-elf,check_cpu_elf,$(CPU_KERNEL_OBJECTS)))
.PHONY: check-cpu-elf check-cpu-emitter check-cpu-qwen
check-cpu-elf: build/check-cpu-elf
	./build/check-cpu-elf
check-cpu-emitter: build/check-cpu-elf build/check-cpu-kernels
	./build/check-cpu-elf
	./build/check-cpu-kernels 0 tests/fixtures/cpu-f32 build/check-f32-cpu.so
	./build/check-cpu-kernels 12 tests/fixtures/m04/q4-general build/check-q4-cpu.so
	./build/check-cpu-kernels 14 tests/fixtures/q6-recipe/7x512-q6-general build/check-q6-cpu.so
	./build/check-cpu-kernels 8 tests/fixtures/m04/q8-general build/check-q8-cpu.so
check-cpu-qwen: recipe build/check-cpu-qwen
	bash tests/check_cpu_qwen.sh "$(MODEL)"

$(eval $(call harness,check-cpu-entry,check_cpu_entry,build/qwen_model.o build/test-test_heap.o))
.PHONY: check-cpu-entry
check-cpu-entry: build/check-cpu-entry
	./build/check-cpu-entry

build/check-flash-mtp: build/tool-check_flash_mtp.o build/flash_state.o build/flash_forward.o build/flash_hc.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-mtp
check-flash-mtp: build/check-flash-mtp
	./build/check-flash-mtp

build/flash_engine.o build/tool-check_flash_checkpoint.o: src/flash_engine.inc
build/flash_forward.o build/tool-check_flash_mtp.o build/tool-check_flash_forward.o: src/flash_engine.inc
build/tool-check_flash_sample.o: tests/fixtures/flashnext/sep27-prompt.ids
build/tool-check_flash_forward.o build/tool-check_flash_mtp.o build/tool-check_flash_hc.o build/tool-flash_blocks_check.o build/tool-flash_graph_check.o build/tool-flash_decode.o build/tool-flash_graph_schema.o: src/flash_graph.inc src/flash_layout.inc
build/check-flash-checkpoint: build/tool-check_flash_checkpoint.o build/flash_engine.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-checkpoint
check-flash-checkpoint: build/check-flash-checkpoint
	./build/check-flash-checkpoint

build/tool-check_flash_bridge.o: src/flash_engine.inc src/flash_graph.inc
build/check-flash-bridge: build/tool-check_flash_bridge.o build/flash_engine.o build/flash_graph.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-bridge
check-flash-bridge: build/check-flash-bridge
	./build/check-flash-bridge

build/tool-check_flash_profile.o: src/flash_graph.inc src/flash_layout.inc
build/check-flash-profile: build/tool-check_flash_profile.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-profile
check-flash-profile: build/check-flash-profile
	./build/check-flash-profile

build/check-flash-q0: build/tool-check_flash_q0.o build/weights.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-q0
check-flash-q0: build/check-flash-q0
	./build/check-flash-q0

build/tool-flash_gdn_reference.o: tools/flash_gdn_check.s src/flash_layout.inc
	@mkdir -p build
	$(AS) $(ASFLAGS) --defsym FLASH_GDN_REFERENCE_ONLY=1 -o $@ $<
build/check-flash-gdn-cpu: build/tool-check_flash_gdn_cpu.o build/tool-flash_gdn_reference.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-gdn-cpu
check-flash-gdn-cpu: build/check-flash-gdn-cpu
	./build/check-flash-gdn-cpu

build/tool-check_flash_policy.o: src/flash_cuda_api.inc
build/check-flash-policy: build/tool-check_flash_policy.o build/flash_engine.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-policy
check-flash-policy: build/check-flash-policy
	./build/check-flash-policy

build/tool-flash_graph_full_check.o: tools/flash_graph_check.s src/flash_graph.inc src/flash_layout.inc
	@mkdir -p build
	$(AS) $(ASFLAGS) --defsym FLASH_ATTENTION_FULL=1 -o $@ $<
build/check-flash-graph-full: build/tool-flash_graph_full_check.o build/flash_attention.o build/flash_ple.o build/flash_ple_hash.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-graph-full
check-flash-graph-full: build/check-flash-graph-full
	./build/check-flash-graph-full

build/check-flash-dense: build/tool-check_flash_dense.o build/flash_scalar.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-dense
check-flash-dense: build/check-flash-dense
	./build/check-flash-dense

build/check-flash-attention-dot: build/tool-check_flash_attention_dot.o $(FLASH_MATH_OBJECTS)
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-attention-dot
check-flash-attention-dot: build/check-flash-attention-dot
	./build/check-flash-attention-dot

build/tool-check_flash_gpu_ops.o: src/flash_cuda_api.inc
build/check-flash-gpu-ops: build/tool-check_flash_gpu_ops.o build/flash_ptx.o $(CUDA_OBJECTS) build/test-cuda_identity.o build/test-test_support.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)

build/check-flash-ple-decode: build/tool-check_flash_ple_decode.o build/flash_ple_decode.o build/weights.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
.PHONY: check-flash-ple-decode
check-flash-ple-decode: build/check-flash-ple-decode
	./build/check-flash-ple-decode

build/tool-check_flash_ple_map.o: src/flash_native.inc
build/check-flash-ple-map: build/tool-check_flash_ple_map.o build/flash_holder.o build/flash_server.o build/flash_verify.o build/flash_resident.o build/flash_gguf.o build/flash_ple_map.o build/flash_ple_decode.o build/weights.o build/sys.o
	$(LD) -o $@ $(CRT_START) $^ -dynamic-linker $(DYNAMIC_LINKER) $(LDLIBS) $(CRT_END)
