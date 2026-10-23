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

build/check-matvec-bounds: tests/check_matvec_bounds.rs build/ptx.o build/ptx_q4.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/ptx_q4.o -C relocation-model=static -o $@

check-matvec-bounds: build/check-matvec-bounds
	cd build && ./check-matvec-bounds

build/check-legacy-matvec: tests/check_legacy_matvec.rs tests/cuda_identity.rs build/ptx.o build/cuda.o build/cuda_runtime.o
	rustc --edition 2024 -O $< -C link-arg=build/ptx.o -C link-arg=build/cuda.o -C link-arg=build/cuda_runtime.o -C relocation-model=static -o $@

check-legacy-matvec: build/check-legacy-matvec
	./build/check-legacy-matvec

.PHONY: clean check-cuda check-transformer check-attention check-qwen-config check-q6 check-q6-bounds check-qwen-model check-qwen-decode check-weights check-cuda-budget check-matvec-bounds check-legacy-matvec
