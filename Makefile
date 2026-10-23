AS = as
LD = ld
SOURCES = $(wildcard src/*.s)
OBJECTS = $(SOURCES:src/%.s=build/%.o)
QWEN_OBJECTS = $(addprefix build/,qwen.o qwen_weights.o qwen_model.o qwen_step.o weights.o gguf.o sys.o fmt.o heap.o ptx.o ptx_q4.o ptx_q6.o ptx_transformer.o ptx_attention.o rope.o cuda.o cuda_runtime.o)

recipe: $(OBJECTS)
	$(LD) -o $@ -dynamic-linker /lib64/ld-linux-x86-64.so.2 $(OBJECTS) -lc

build/%.o: src/%.s
	@mkdir -p build
	$(AS) --64 -o $@ $<

build/qwen_model.o build/qwen_step.o: src/qwen_layout.inc

clean:
	rm -rf build recipe

build/check-cuda: tests/check_cuda.rs tests/cuda_identity.rs build/ptx.o build/ptx_q4.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_q4.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-cuda: build/check-cuda
	./build/check-cuda
	./build/check-cuda --negative; test $$? -eq 1
	./build/check-cuda --negative-nibble; test $$? -eq 1

build/check-transformer: tests/check_transformer.rs build/ptx.o build/ptx_transformer.o build/rope.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_transformer.o -C link-arg=build/rope.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-transformer: build/check-transformer
	./build/check-transformer
	./build/check-transformer --negative-rmsnorm; test $$? -eq 1
	./build/check-transformer --negative-silu; test $$? -eq 1
	./build/check-transformer --negative-rope; test $$? -eq 1

build/check-attention: tests/check_attention.rs build/ptx.o build/ptx_attention.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_attention.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-attention: build/check-attention
	./build/check-attention
	./build/check-attention --negative-gqa; test $$? -eq 1

build/check-qwen-config: tests/check_qwen_config.rs build/qwen.o build/gguf.o build/sys.o build/fmt.o build/heap.o
	rustc --edition 2024 -O $< -C link-arg=build/qwen.o -C link-arg=build/gguf.o -C link-arg=build/sys.o -C link-arg=build/fmt.o -C link-arg=build/heap.o -C relocation-model=static -o $@

check-qwen-config: build/check-qwen-config
	./build/check-qwen-config "$(MODEL)"

build/check-q6: tests/check_q6.rs build/ptx.o build/ptx_q6.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_q6.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-q6: build/check-q6
	cd build && EXPECTED_GPU_UUID="$(EXPECTED_GPU_UUID)" ./check-q6 positive
	cd build && EXPECTED_GPU_UUID="$(EXPECTED_GPU_UUID)" ./check-q6 negative-high; test $$? -eq 1
	cd build && EXPECTED_GPU_UUID="$(EXPECTED_GPU_UUID)" ./check-q6 negative-low; test $$? -eq 1
	cd build && EXPECTED_GPU_UUID="$(EXPECTED_GPU_UUID)" ./check-q6 negative-scale; test $$? -eq 1
	cd build && EXPECTED_GPU_UUID="$(EXPECTED_GPU_UUID)" ./check-q6 negative-guard; test $$? -eq 1

build/check-q6-bounds: tests/check_q6_bounds.rs build/ptx.o build/ptx_q6.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_q6.o -C relocation-model=static -o $@

check-q6-bounds: build/check-q6-bounds
	cd build && ./check-q6-bounds

build/check-qwen-model: tests/check_qwen_model.rs tests/cuda_identity.rs $(QWEN_OBJECTS)
	rustc --edition 2024 -O $< $(foreach object,$(QWEN_OBJECTS),-C link-arg=$(object)) -C relocation-model=static -o $@

build/check-qwen-decode: tests/check_qwen_decode.rs tests/cuda_identity.rs $(QWEN_OBJECTS)
	rustc --edition 2024 -O $< $(foreach object,$(QWEN_OBJECTS),-C link-arg=$(object)) -C relocation-model=static -o $@

check-qwen-model: build/check-qwen-model
	./build/check-qwen-model "$(MODEL)"

check-qwen-decode: build/check-qwen-decode
	./build/check-qwen-decode "$(MODEL)" "$(PROMPT_IDS)" "$(EXPECTED_IDS)"

build/check-weights: tests/check_weights.rs build/weights.o
	rustc --edition 2024 -O $< -C link-arg=build/weights.o -C relocation-model=static -o $@

check-weights: build/check-weights
	./build/check-weights

build/check-cuda-budget: tests/check_cuda_budget.rs build/ptx.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-cuda-budget: build/check-cuda-budget
	./build/check-cuda-budget

build/check-matvec-bounds: tests/check_matvec_bounds.rs build/ptx.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C relocation-model=static -o $@

check-matvec-bounds: build/check-matvec-bounds build/check-scalar-bounds
	cd build && ./check-matvec-bounds
	./build/check-scalar-bounds

build/check-scalar-bounds: tests/check_scalar_bounds.rs build/ptx.o build/ptx_q4.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_q4.o -C relocation-model=static -o $@

build/check-legacy-matvec: tests/check_legacy_matvec.rs tests/cuda_identity.rs build/ptx.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-legacy-matvec: build/check-legacy-matvec
	./build/check-legacy-matvec

build/check-iq%: tests/check_iq%.rs tests/fixtures/iq-codebooks.txt build/ptx_iq%.o build/ptx.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx_iq$*.o -C link-arg=build/ptx.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-iq1: build/check-iq1
	@mkdir -p build/iq1
	cd build/iq1 && ../check-iq1 positive
	cd build/iq1 && for mode in negative-grid negative-index negative-delta negative-sign negative-scale negative-guard; do ../check-iq1 "$$mode"; result=$$?; test $$result -eq 1 || exit 1; done

check-iq2: build/check-iq2
	@mkdir -p build/iq2
	cd build/iq2 && ../check-iq2 positive
	cd build/iq2 && for mode in negative-grid negative-sign negative-parity negative-scale negative-guard; do ../check-iq2 "$$mode"; result=$$?; test $$result -eq 1 || exit 1; done

check-iq4: build/check-iq4
	@mkdir -p build/iq4
	cd build/iq4 && ../check-iq4 positive
	cd build/iq4 && for mode in negative-table negative-nibble negative-sign negative-guard; do ../check-iq4 "$$mode"; result=$$?; test $$result -eq 1 || exit 1; done

build/check-q5-q3: tests/check_q5_q3.rs build/ptx_q5.o build/ptx_q3.o build/ptx.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx_q5.o -C link-arg=build/ptx_q3.o -C link-arg=build/ptx.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

build/check-f16: tests/check_f16.rs build/ptx_f16.o build/ptx.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx_f16.o -C link-arg=build/ptx.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

build/check-qk-f16-bounds: tests/check_qk_f16_bounds.rs build/ptx_q5.o build/ptx_q3.o build/ptx_f16.o build/ptx.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx_q5.o -C link-arg=build/ptx_q3.o -C link-arg=build/ptx_f16.o -C link-arg=build/ptx.o -C relocation-model=static -o $@

check-qk-f16-bounds: build/check-qk-f16-bounds
	cd build && ./check-qk-f16-bounds

check-q5-q3: build/check-q5-q3
	@mkdir -p build/q5-q3
	cd build/q5-q3 && for format in q5 q3; do NV4_UUID="$(EXPECTED_GPU_UUID)" ../check-q5-q3 "$$format" positive || exit 1; for mode in negative-high negative-low negative-scale; do NV4_UUID="$(EXPECTED_GPU_UUID)" ../check-q5-q3 "$$format" "$$mode"; result=$$?; test $$result -eq 1 || exit 1; done; done

check-f16: build/check-f16 check-f16-order
	@mkdir -p build/f16
	cd build/f16 && for format in f16 bf16; do NV4_UUID="$(EXPECTED_GPU_UUID)" ../check-f16 "$$format" positive || exit 1; for mode in negative-sign negative-convert negative-stride negative-column-guard negative-row-guard negative-subnormal; do NV4_UUID="$(EXPECTED_GPU_UUID)" ../check-f16 "$$format" "$$mode"; result=$$?; test $$result -eq 1 || exit 1; done; done

check-f16-order: build/check-f16
	@mkdir -p build/f16-order
	cd build/f16-order && for format in f16 bf16; do for mode in recipe negative-fused; do case_dir="$$format/$$mode"; mkdir -p "$$case_dir" || exit 1; cp ../../tests/fixtures/$$format-order/shape.txt ../../tests/fixtures/$$format-order/weights.bin ../../tests/fixtures/$$format-order/input.bin ../../tests/fixtures/$$format-order/recipe-output.bin "$$case_dir/" || exit 1; NV4_UUID="$(EXPECTED_GPU_UUID)" ../check-f16 "$$format" "$$mode" "$$case_dir"; result=$$?; expected=0; test "$$mode" != negative-fused || expected=1; test $$result -eq $$expected || exit 1; done; done

build/check-f32-order: tests/check_contract_order.rs tests/cuda_identity.rs $(wildcard tests/fixtures/*-order/*) build/ptx.o build/ptx_q4.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_q4.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-f32-order: build/check-f32-order
	./build/check-f32-order
	./build/check-f32-order --old-reduction; test $$? -eq 1

check-quant-order: build/check-f32-order
	for format in q8 q4; do ./build/check-f32-order "$$format" || exit 1; ./build/check-f32-order "$$format" --old-reduction; result=$$?; test $$result -eq 1 || exit 1; done

.PHONY: clean check-cuda check-transformer check-attention check-qwen-config check-q6 check-q6-bounds check-qwen-model check-qwen-decode check-weights check-cuda-budget check-matvec-bounds check-legacy-matvec check-iq1 check-iq2 check-iq4 check-qk-f16-bounds check-q5-q3 check-f16 check-f16-order check-f32-order check-quant-order

BPE_TEST_OBJECTS = $(addprefix build/,bpe.o bpe_unicode.o gguf.o sys.o fmt.o)

build/check-bpe-alloc: tests/check_bpe_alloc.rs $(BPE_TEST_OBJECTS)
	rustc --edition 2024 -O $< $(foreach obj,$(BPE_TEST_OBJECTS),-C link-arg=$(obj)) -C relocation-model=static -o $@

build/check-bpe-metadata: tests/check_bpe_metadata.rs $(BPE_TEST_OBJECTS)
	rustc --edition 2024 -O $< $(foreach obj,$(BPE_TEST_OBJECTS),-C link-arg=$(obj)) -C relocation-model=static -o $@

check-bpe: build/check-bpe-alloc build/check-bpe-metadata
	./build/check-bpe-alloc
	./build/check-bpe-metadata

.PHONY: check-bpe

build/check-transformer-recipe: tests/check_transformer_recipe.rs tests/transformer_fixture.rs build/ptx.o build/ptx_transformer.o build/ptx_attention.o build/rope.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_transformer.o -C link-arg=build/ptx_attention.o -C link-arg=build/rope.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

build/check-transformer-fixtures: tests/transformer_fixture.rs
	rustc --edition 2024 --test $< -o $@

build/check-rope-table: tests/check_rope_table.rs build/rope.o
	rustc --edition 2024 -O $< -C link-arg=build/rope.o -C relocation-model=static -o $@

build/check-qwen-step: tests/check_qwen_step.rs build/qwen_step.o
	rustc --edition 2024 -O $< -C link-arg=build/qwen_step.o -C relocation-model=static -o $@

build/check-qwen-score-bytes: tests/check_qwen_score_bytes.rs $(QWEN_OBJECTS)
	rustc --edition 2024 -O $< $(foreach object,$(QWEN_OBJECTS),-C link-arg=$(object)) -C relocation-model=static -o $@

check-transformer-fixtures: build/check-transformer-fixtures build/check-transformer-recipe
	./build/check-transformer-fixtures
	./build/check-transformer-recipe --validate-fixtures tests/fixtures/transformer/fixtures positive

check-rope-table: build/check-rope-table
	./build/check-rope-table

check-qwen-step: build/check-qwen-step build/check-qwen-score-bytes
	./build/check-qwen-step
	./build/check-qwen-score-bytes

check-transformer-recipe: build/check-transformer-recipe
	@mkdir -p build/transformer-recipe
	cp -r tests/fixtures/transformer/. build/transformer-recipe/
	for mode in positive negative-rmsnorm negative-rmsnorm-legacy negative-rope negative-attention negative-add; do ./build/check-transformer-recipe build/transformer-recipe/fixtures "$$mode"; result=$$?; expected=1; test "$$mode" != positive || expected=0; test $$result -eq $$expected || exit 1; done

.PHONY: check-transformer-fixtures check-transformer-recipe check-rope-table check-qwen-step
