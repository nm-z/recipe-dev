/home/nate/codex/flashnext/barrier-b-probe-target/release/deps/recipe-81a14ada6d3f9576.d: recipe.rs build.rs reference.rs Cargo.toml

/home/nate/codex/flashnext/barrier-b-probe-target/release/deps/librecipe-81a14ada6d3f9576.rlib: recipe.rs build.rs reference.rs Cargo.toml

/home/nate/codex/flashnext/barrier-b-probe-target/release/deps/librecipe-81a14ada6d3f9576.rmeta: recipe.rs build.rs reference.rs Cargo.toml

recipe.rs:
build.rs:
reference.rs:
Cargo.toml:

# env-dep:CARGO_MANIFEST_DIR=/home/nate/codex/flashnext/barrier-b-probe-src
# env-dep:RECIPE_ADAMW_BETA1=0.9
# env-dep:RECIPE_ADAMW_BETA2=0.999
# env-dep:RECIPE_ADAMW_EPSILON=0.00000001
# env-dep:RECIPE_ADAMW_WEIGHT_DECAY=0.01
# env-dep:RECIPE_AMD_IR
# env-dep:RECIPE_ARCHITECTURE_PROFILES=llama:rope=pairs;gemma3:rope=neox,embed=sqrt-width;gemma4:rope=neox,embed=sqrt-width;lfm2:rope=neox;starcoder2:rope=neox,norms=layer,ffn=gelu;command-r:rope=pairs,block=parallel,norms=layer;plamo3:rope=neox;qwen2:rope=neox;qwen3:rope=neox;qwen2moe:rope=neox;qwen3moe:rope=neox;qwen3vlmoe:rope=neox;qwen35:rope=neox,conv=silu,qk=l2,norm=rms,decay=softplus,output=silu;qwen35moe:rope=neox,conv=silu,qk=l2,norm=rms,decay=softplus,output=silu;qwen3next:rope=neox,conv=silu,qk=l2,norm=rms,decay=softplus,output=silu;qwen4exp:rope=neox,conv=silu,qk=l2,norm=rms,decay=softplus,output=sigmoid
# env-dep:RECIPE_ATTENTION_QUERY_TILE=24
# env-dep:RECIPE_BAYES_NOISE_VARIANCE=1.0
# env-dep:RECIPE_BAYES_PRIOR_PRECISION=0.001
# env-dep:RECIPE_BAYES_VARIANCE_EPSILON=0.000001
# env-dep:RECIPE_BOOST_ITERATIONS=8
# env-dep:RECIPE_BOOST_LEARNING_RATE=0.1
# env-dep:RECIPE_CATBOOST_BORDER_COUNT=32
# env-dep:RECIPE_CATBOOST_ORDERED_PRIOR=1.0
# env-dep:RECIPE_CATEGORICAL_RATIO=0.5
# env-dep:RECIPE_COMPILE_MEMORY_PER_IR_BYTE=100
# env-dep:RECIPE_CONTRACTION_CHUNK_K=64
# env-dep:RECIPE_CONTRACTION_CPU_SHARED_VALUES=65536
# env-dep:RECIPE_CONTRACTION_FRAGMENT_K=16
# env-dep:RECIPE_CONTRACTION_K_PARTITIONS=32
# env-dep:RECIPE_CONTRACTION_MATRIX_MAX_WAVES_PER_WORKGROUP=4
# env-dep:RECIPE_CONTRACTION_MATRIX_SPLIT_SPAN=64
# env-dep:RECIPE_CONTRACTION_REGISTER_M=8
# env-dep:RECIPE_CONTRACTION_REGISTER_N=8
# env-dep:RECIPE_CONTRACTION_RESIDENT_WAVES_PER_WORKGROUP=2
# env-dep:RECIPE_CONTRACTION_SPLIT_SPAN=128
# env-dep:RECIPE_CPU_COMPILER=/usr/bin/clang
# env-dep:RECIPE_CPU_ENTRY_LINKAGE=
# env-dep:RECIPE_CPU_IR=default=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu.ll;-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-kvf16.ll;-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-kvbf16.ll;-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-kvf32.ll;-f32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f32.ll;-f32-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f32-kvf16.ll;-f32-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f32-kvbf16.ll;-f16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f16.ll;-f16-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f16-kvbf16.ll;-f16-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f16-kvf32.ll;-f8=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8.ll;-f8-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8-kvf16.ll;-f8-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8-kvbf16.ll;-f8-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8-kvf32.ll;-f8e5m2=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8e5m2.ll;-f8e5m2-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8e5m2-kvf16.ll;-f8e5m2-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8e5m2-kvbf16.ll;-f8e5m2-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8e5m2-kvf32.ll;-bf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-bf16.ll;-bf16-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-bf16-kvf16.ll;-bf16-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-bf16-kvf32.ll;-tf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-tf32.ll;-tf32-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-tf32-kvf16.ll;-tf32-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-tf32-kvbf16.ll;-tf32-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-tf32-kvf32.ll;-int8=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int8.ll;-int8-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int8-kvf16.ll;-int8-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int8-kvbf16.ll;-int8-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int8-kvf32.ll;-int4=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int4.ll;-int4-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int4-kvf16.ll;-int4-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int4-kvbf16.ll;-int4-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int4-kvf32.ll;-f32-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f32-acc64.ll;-f32-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f32-acc64-kvf16.ll;-f32-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f32-acc64-kvbf16.ll;-f16-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f16-acc64.ll;-f16-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f16-acc64-kvbf16.ll;-f16-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f16-acc64-kvf32.ll;-f8-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8-acc64.ll;-f8-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8-acc64-kvf16.ll;-f8-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8-acc64-kvbf16.ll;-f8-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8-acc64-kvf32.ll;-f8e5m2-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8e5m2-acc64.ll;-f8e5m2-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8e5m2-acc64-kvf16.ll;-f8e5m2-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8e5m2-acc64-kvbf16.ll;-f8e5m2-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-f8e5m2-acc64-kvf32.ll;-bf16-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-bf16-acc64.ll;-bf16-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-bf16-acc64-kvf16.ll;-bf16-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-bf16-acc64-kvf32.ll;-tf32-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-tf32-acc64.ll;-tf32-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-tf32-acc64-kvf16.ll;-tf32-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-tf32-acc64-kvbf16.ll;-tf32-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-tf32-acc64-kvf32.ll;-int8-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int8-acc64.ll;-int8-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int8-acc64-kvf16.ll;-int8-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int8-acc64-kvbf16.ll;-int8-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int8-acc64-kvf32.ll;-int4-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int4-acc64.ll;-int4-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int4-acc64-kvf16.ll;-int4-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int4-acc64-kvbf16.ll;-int4-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-cpu-int4-acc64-kvf32.ll
# env-dep:RECIPE_CPU_LIBRARY_FLAGS=-fPIC
# env-dep:RECIPE_CPU_LINKER=/usr/bin/ld
# env-dep:RECIPE_CPU_LINKER_DRIVER=ld
# env-dep:RECIPE_CPU_LINK_FLAGS=
# env-dep:RECIPE_CPU_MODULE_SUFFIX=
# env-dep:RECIPE_CPU_TARGET=x86_64-unknown-linux-gnu
# env-dep:RECIPE_CPU_WORKER_THREADS=0
# env-dep:RECIPE_DEFAULT_CONFIG=recipe
# env-dep:RECIPE_DELTA_CHUNK=8
# env-dep:RECIPE_DEVICE_SPLIT=auto
# env-dep:RECIPE_DEVICE_USABLE_BYTES=archy:nv0=6186598400
# env-dep:RECIPE_DRAFT_POSITIONS=4
# env-dep:RECIPE_ELU_ALPHA=1.0
# env-dep:RECIPE_FOREST_FEATURE_FRACTION=0.7
# env-dep:RECIPE_GELU_CUBIC=0.044715
# env-dep:RECIPE_GELU_SCALE=0.7978845608028654
# env-dep:RECIPE_HSA_ABI_LIBRARY
# env-dep:RECIPE_HSA_CLOCK_LIBRARY
# env-dep:RECIPE_HSA_COMPILER
# env-dep:RECIPE_HSA_DEVICE_LIBRARY
# env-dep:RECIPE_HSA_DEVICE_LIBRARY_DIRECTORY
# env-dep:RECIPE_HSA_FINITE_LIBRARY
# env-dep:RECIPE_HSA_MATH_LIBRARY
# env-dep:RECIPE_HUBER_THRESHOLD=1.0
# env-dep:RECIPE_KMEANS_ITERATIONS=8
# env-dep:RECIPE_LANE_TUNING=1
# env-dep:RECIPE_LANE_TUNING_TEMPERATURE=0.03
# env-dep:RECIPE_LANE_TUNING_WINDOW=16
# env-dep:RECIPE_LEAK_SLOPE=0.01
# env-dep:RECIPE_LIGHTGBM_HISTOGRAM_BINS=16
# env-dep:RECIPE_LIGHTGBM_LEAVES=8
# env-dep:RECIPE_LOOKUP_READERS=16
# env-dep:RECIPE_MULTI_DEVICE=auto
# env-dep:RECIPE_NATIVE_CONFIGURATION=096a3f2b60f7da08
# env-dep:RECIPE_NORMALIZATION_EPSILON=0.00001
# env-dep:RECIPE_NULL_DEVICE=/dev/null
# env-dep:RECIPE_NVIDIA_STEP_REGISTERS=128
# env-dep:RECIPE_NV_ASSEMBLER=/opt/cuda/bin/ptxas;/opt/cuda-11.4/bin/ptxas
# env-dep:RECIPE_NV_CODEGEN=/usr/bin/llc
# env-dep:RECIPE_NV_COMPILER=/usr/bin/clang
# env-dep:RECIPE_NV_DEVICE_LIBRARY=/opt/cuda/nvvm/libdevice/libdevice.10.bc
# env-dep:RECIPE_NV_IR=default=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia.ll;-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-kvf16.ll;-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-kvbf16.ll;-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-kvf32.ll;-f32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f32.ll;-f32-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f32-kvf16.ll;-f32-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f32-kvbf16.ll;-f16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f16.ll;-f16-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f16-kvbf16.ll;-f16-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f16-kvf32.ll;-f8=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8.ll;-f8-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8-kvf16.ll;-f8-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8-kvbf16.ll;-f8-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8-kvf32.ll;-f8e5m2=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8e5m2.ll;-f8e5m2-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8e5m2-kvf16.ll;-f8e5m2-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8e5m2-kvbf16.ll;-f8e5m2-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8e5m2-kvf32.ll;-bf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-bf16.ll;-bf16-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-bf16-kvf16.ll;-bf16-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-bf16-kvf32.ll;-tf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-tf32.ll;-tf32-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-tf32-kvf16.ll;-tf32-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-tf32-kvbf16.ll;-tf32-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-tf32-kvf32.ll;-int8=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int8.ll;-int8-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int8-kvf16.ll;-int8-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int8-kvbf16.ll;-int8-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int8-kvf32.ll;-int4=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int4.ll;-int4-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int4-kvf16.ll;-int4-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int4-kvbf16.ll;-int4-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int4-kvf32.ll;-f32-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f32-acc64.ll;-f32-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f32-acc64-kvf16.ll;-f32-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f32-acc64-kvbf16.ll;-f16-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f16-acc64.ll;-f16-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f16-acc64-kvbf16.ll;-f16-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f16-acc64-kvf32.ll;-f8-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8-acc64.ll;-f8-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8-acc64-kvf16.ll;-f8-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8-acc64-kvbf16.ll;-f8-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8-acc64-kvf32.ll;-f8e5m2-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8e5m2-acc64.ll;-f8e5m2-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8e5m2-acc64-kvf16.ll;-f8e5m2-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8e5m2-acc64-kvbf16.ll;-f8e5m2-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-f8e5m2-acc64-kvf32.ll;-bf16-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-bf16-acc64.ll;-bf16-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-bf16-acc64-kvf16.ll;-bf16-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-bf16-acc64-kvf32.ll;-tf32-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-tf32-acc64.ll;-tf32-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-tf32-acc64-kvf16.ll;-tf32-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-tf32-acc64-kvbf16.ll;-tf32-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-tf32-acc64-kvf32.ll;-int8-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int8-acc64.ll;-int8-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int8-acc64-kvf16.ll;-int8-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int8-acc64-kvbf16.ll;-int8-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int8-acc64-kvf32.ll;-int4-acc64=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int4-acc64.ll;-int4-acc64-kvf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int4-acc64-kvf16.ll;-int4-acc64-kvbf16=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int4-acc64-kvbf16.ll;-int4-acc64-kvf32=/home/nate/codex/flashnext/barrier-b-probe-target/release/build/recipe-d21c7d6c08a2569b/out/recipe-nvidia-int4-acc64-kvf32.ll
# env-dep:RECIPE_NV_PTX_VERSION=+ptx71
# env-dep:RECIPE_NV_RUNTIME=libcuda.so.1
# env-dep:RECIPE_PLACEMENT_LAUNCH_RESERVE_BYTES=134217728
# env-dep:RECIPE_PRECISION_PROFILES=recipe:sum=int8,embed=fp16,attn=fp16,rope=fp16,kv=fp16,atvn=fp16,norm=fp16,res=fp16,acc=fp32,train=fp32,fp8=e4m3,rope-angle=direct,attn-softmax=full,math=portable,gelu-table=none,exact-cpu=false,tolerance=0.05,step=32;llamacpp:fp8=e4m3,train=fp32,tolerance=0.05,exact-cpu=true,sum=int8,embed=fp32,attn=fp32,rope=fp32,kv=fp16,atvn=fp32,norm=fp32,res=fp32,acc=fp32,gelu-table=fp16,norm-acc=fp64,rope-angle=chain,attn-softmax=online,math=libm,step=256;stored:fp8=e4m3,train=fp32,tolerance=0.05,exact-cpu=true,sum=fp32,embed=fp32,attn=fp32,rope=fp32,kv=fp16,atvn=fp32,norm=fp32,res=fp32,acc=fp32,gelu-table=fp16,norm-acc=fp64,rope-angle=chain,attn-softmax=full,math=libm,step=256
# env-dep:RECIPE_PRELU_SLOPE=0.25
# env-dep:RECIPE_PROGRESS_REFRESH_HZ=240
# env-dep:RECIPE_QUANTIZATION_BLOCK_WEIGHTS=64
# env-dep:RECIPE_RANDOM_SEED=17
# env-dep:RECIPE_SCHEDULE_BUDGET=64
# env-dep:RECIPE_SCHEDULE_CANDIDATES=3
# env-dep:RECIPE_SCHEDULE_MEASUREMENTS=2
# env-dep:RECIPE_SCHEDULE_MINIMUM_IMPROVEMENT=0.05
# env-dep:RECIPE_SCHEDULE_WARMUPS=1
# env-dep:RECIPE_SELU_ALPHA=1.6732632423543772
# env-dep:RECIPE_SELU_SCALE=1.0507009873554805
# env-dep:RECIPE_SURROGATE_EPOCHS=8
# env-dep:RECIPE_SURROGATE_RATE=0.01
# env-dep:RECIPE_SURROGATE_WIDTH=8
# env-dep:RECIPE_SVM_EPSILON=0.1
# env-dep:RECIPE_SVM_ITERATIONS=128
# env-dep:RECIPE_SVM_LEARNING_RATE=0.1
# env-dep:RECIPE_SVM_REGULARIZATION=0.001
# env-dep:RECIPE_TENSOR_SPLIT_REGION_BYTES=8388608
# env-dep:RECIPE_TOPOLOGY_PROBE_BYTES=4194304
# env-dep:RECIPE_TRAIN_INITIAL_WEIGHT=0.01
# env-dep:RECIPE_TREE_DEPTH=5
# env-dep:RECIPE_TREE_MIN_ROWS=4
# env-dep:RECIPE_XGBOOST_L2_REGULARIZATION=1.0
# env-dep:RECIPE_XGBOOST_MINIMUM_GAIN=0.000001
