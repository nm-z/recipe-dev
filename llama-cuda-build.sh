#!/bin/bash
# llama.cpp CUDA build for the M60 (sm_52) with clang 18 as the CUDA compiler and the CUDA 11.8 toolkit (runs on driver 470).
set -euo pipefail
T=/mnt/sentry-nfs/flash-next-q2/cuda-11.8
cd /home/nate/claude/llama.cpp-cuda
cmake -B build -DCMAKE_BUILD_TYPE=Release -DGGML_CUDA=ON -DLLAMA_CURL=OFF -DGGML_NATIVE=ON \
	-DCMAKE_C_COMPILER=/usr/bin/clang -DCMAKE_CXX_COMPILER=/usr/bin/clang++ \
	-DCMAKE_CUDA_COMPILER=/usr/bin/clang++ -DCMAKE_CUDA_ARCHITECTURES=52 \
	-DCUDAToolkit_ROOT=$T -DCMAKE_CUDA_FLAGS="--cuda-path=$T -I/home/nate/claude/cuda-stub" -DCMAKE_EXE_LINKER_FLAGS="-Wl,-rpath-link,$T/lib -Wl,-rpath,$T/lib" -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-rpath-link,$T/lib -Wl,-rpath,$T/lib"
nice -n 5 cmake --build build -j 10 --target llama-bench llama-cli llama-simple
