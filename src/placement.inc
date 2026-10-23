.ifndef PLACEMENT_INCLUDED
.set PLACEMENT_INCLUDED, 1
.include "src/flash_cuda_api.inc"
# A die borrows its context and stream. It owns one event and one blocking
# completion worker. The caller serializes record/wait/stop for each die.
# qplace_die_start(die, context, stream), qplace_record(die),
# qplace_wait(die), qplace_die_stop(die) return status.
# qplace_hop(dst_die, dst, src_die, src, bytes, staging) stages a layer boundary.
# qplace_peer(dst_die, dst, src_die, src, bytes) requires enabled UVA peer access.
# qplace_peer_enable(dst_die, src_die) verifies and enables that directed edge.
# Both transfers wait for source completion and record destination completion.
# These records remain separate from the Qwen CPU/model/tensor ABI.
.equ PD_CONTEXT, 0
.equ PD_STREAM, 8
.equ PD_EVENT, 16
.equ PD_THREAD, 24
.equ PD_REQUEST, 32
.equ PD_DONE, 36
.equ PD_STATUS, 40
.equ PD_STARTED, 44
.equ PD_SIZE, 48
# A tensor slice owns contiguous complete rows. The kernel keeps the original
# column reduction order. FIRST/ROWS/COLS/THREADS/GRID are u32; pointers are u64.
# qplace_matvec(slices, count, home_die, input, output) returns status.
# The caller allocates all buffers and
# supplies the existing native format kernel for each die's compute capability.
.equ PS_DIE, 0
.equ PS_WEIGHTS, 8
.equ PS_INPUT, 16
.equ PS_OUTPUT, 24
.equ PS_FUNCTION, 32
.equ PS_FIRST, 40
.equ PS_ROWS, 44
.equ PS_COLS, 48
.equ PS_THREADS, 52
.equ PS_GRID, 56
.equ PS_RANK, 60
.equ PS_SIZE, 64
.endif
