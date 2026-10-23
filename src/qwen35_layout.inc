.ifndef QWEN35_LAYOUT_INCLUDED
.set QWEN35_LAYOUT_INCLUDED, 1
.include "src/qwen_layout.inc"
# qwen35_prepare(path, capacity, out_model) binds the dense hybrid graph in
# machine RAM. It maps source bytes and validates every required tensor before
# any placement can create a device context. It does not dispatch inference.
# qwen35_release(model) releases this CPU metadata ownership.
# qwen35_rows(tensor, first, rows, view) constructs a borrowed packed row view.
# Its 96-byte output owns only its two shape integers, not weights or a device
# allocation. Complete rows retain the original quantization block layout.
.equ Q35_VIEW_SIZE, QT_SIZE+16
.equ Q35_MAP, 0
.equ Q35_BYTES, 8
.equ Q35_CONFIG, 16
.equ C35_LAYERS, 0
.equ C35_WIDTH, 4
.equ C35_FF, 8
.equ C35_HEADS, 12
.equ C35_KV_HEADS, 16
.equ C35_CONTEXT, 20
.equ C35_EPS, 24
.equ C35_BASE, 28
.equ C35_HEAD_DIM, 32
.equ C35_VALUE_DIM, 36
.equ C35_ROPE, 40
.equ C35_INTERVAL, 44
.equ C35_CONV, 48
.equ C35_STATE, 52
.equ C35_KEY_HEADS, 56
.equ C35_VALUE_HEADS, 60
.equ C35_INNER, 64
.equ C35_VOCAB, 68
.equ C35_SIZE, 72
.equ Q35_CAPACITY, 88
.equ Q35_BLOCKS, 96
.equ Q35_EMBED, 104
.equ Q35_NORM, 184
.equ Q35_OUTPUT, 264
.equ Q35_SIZE, 344
.equ B35_ATTN_NORM, 0
.equ B35_FFN_NORM, 1
.equ B35_GATE, 2
.equ B35_UP, 3
.equ B35_DOWN, 4
.equ B35_QKV, 5
.equ B35_ATTN_GATE, 6
.equ B35_ALPHA, 7
.equ B35_BETA, 8
.equ B35_DT, 9
.equ B35_A, 10
.equ B35_CONV, 11
.equ B35_SSM_NORM, 12
.equ B35_SSM_OUT, 13
.equ B35_Q, 14
.equ B35_K, 15
.equ B35_V, 16
.equ B35_Q_NORM, 17
.equ B35_K_NORM, 18
.equ B35_ATTN_OUT, 19
.equ B35_COUNT, 20
.equ B35_SIZE, B35_COUNT*QT_SIZE
.endif
