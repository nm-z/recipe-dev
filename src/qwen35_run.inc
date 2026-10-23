.ifndef QWEN35_RUN_INCLUDED
.set QWEN35_RUN_INCLUDED,1
.include "src/qwen35_layout.inc"
.include "src/placement.inc"
# Matrix records borrow named tensor storage, slice allocations, and die records.
# They are prepared by the placement owner; graph teardown never frees them.
.equ M35_TENSOR,0
.equ M35_SLICES,8
.equ M35_COUNT,16
.equ M35_HOME,24
.equ M35_INPUT,32
.equ M35_OUTPUT,40
.equ M35_SIZE,48
.equ E35_MATRICES,0
.equ E35_COUNT,8
.equ E35_SIZE,16
# A prepared placement owns its matrix/slice/view records. upload borrows
# already approved, locked, UUID-verified contexts with allocation exclusion
# established by their owner. cuda_alloc's UUID budget is not that exclusion.
# qwen35_plan(model, dies, mode, layer_counts_or_null, out) is CPU-only.
# mode 0 is layer placement, mode 1 is tensor placement; dies is 1..4.
.equ P35_MODEL,16
.equ P35_N,24
.equ P35_MODE,28
.equ P35_DIES,32
.equ P35_VIEWS,40
.equ P35_SLICES,48
.equ P35_MODULES,56
.equ P35_BUFFERS,64
.equ P35_READY,72
.equ P35_STARTED,76
.equ P35_RESERVE,80
.equ P35_INPUT_BYTES,88
.equ P35_OUTPUT_BYTES,96
.equ P35_RANK_BYTES,104
.equ P35_SIZE,112
# The graph owns machine RAM scratch, convolution/GDN state, and FP16 KV caches.
# qwen35_run_open(model, placement, out), qwen35_run_close(run).
# qwen35_step(run, token, output_requested) updates R35_NEXT only on success.
# A failed step poisons R35_ERROR; the owner must close that graph.
.equ R35_MODEL,0
.equ R35_PLACE,8
.equ R35_LAYERS,16
.equ R35_POSITION,24
.equ R35_ERROR,28
.equ R35_NEXT,32
.equ R35_HIDDEN,40
.equ R35_NORM,48
.equ R35_Q,56
.equ R35_K,64
.equ R35_V,72
.equ R35_GATE,80
.equ R35_UP,88
.equ R35_PROJECT,96
.equ R35_QKV,104
.equ R35_ALPHA,112
.equ R35_BETA,120
.equ R35_GATES,128
.equ R35_GDN,136
.equ R35_LOGITS,144
.equ R35_COS,152
.equ R35_SIN,160
.equ R35_SCORES,168
.equ R35_BUFFER_COUNT,17
.equ R35_QSCALE,176
.equ R35_SIZE,184
.equ S35_CONV,0
.equ S35_DELTA,8
.equ S35_KCACHE,16
.equ S35_VCACHE,24
.equ S35_DECAY,32
.equ S35_SIZE,40
.endif
