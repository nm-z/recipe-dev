.ifndef FLASH_LAYOUT_INCLUDED
.set FLASH_LAYOUT_INCLUDED, 1

# Assembly Flash-Next ABI. Integers and pointers are little-endian 64-bit unless
# a field explicitly says u32. Arrays are contiguous records, not pointer arrays.
# All functions use the System V AMD64 ABI. Status functions return 0 on success.
# flash_model_open(socket) -> Model* or NULL; flash_model_close(Model*) -> status.
# flash_tensor(Model*, name) -> Tensor* or NULL.
# flash_host_row(Model*, Tensor*, row, packed_out) -> status.
# resident_main(argv_pointer, argument_count) -> status (plan/serve/attach/verify).
# flash_engine_open(Model*) -> Engine* or NULL; flash_engine_close(Engine*) -> status.
# flash_mv(Engine*, Tensor*, expert, input_f32, output_f32) -> status.
# flash_mv_batch(Engine*, Tensor*, ids_u32, count, input, output, stride_floats) -> status.
# Batch output is [count][FT_ROWS]; input stride 0 repeats a single input.
# flash_row(Engine*, Tensor*, expert, row, output_f32) -> status; includes host PLE.
# flash_read_f32(Engine*, Tensor*, output_f32) -> status.
# flash_gdn(Engine*, layer, input, conv_weights_f32, norm_f32, output) -> status.
# GDN input contains QKV[10240], Z[6144], beta[48], decay_exp[48], in that order.
# flash_engine_persist(Engine*) -> status; called after prefill allocates all state.
.equ FM_RANKS,       0
.equ FM_DEVICES,     8
.equ FM_NTENSORS,   16
.equ FM_TENSORS,    24
.equ FM_SOCKET,     32
.equ FM_FULL,       40
.equ FM_SIZE,       48

.equ FD_ORDINAL,     0
.equ FD_BYTES,       8
.equ FD_HANDLE,     16       # 64-byte CUDA IPC handle
.equ FD_CONTEXT,    80
.equ FD_POINTER,    88
.equ FD_SMS,        96
.equ FD_SIZE,      112

.equ FT_NAME,        0
.equ FT_PATH,        8
.equ FT_TYPE,       16       # u32 GGUF type
.equ FT_NDIM,       20       # u32
.equ FT_DIMS,       24       # four u64 dimensions
.equ FT_OFFSET,     56       # source file byte offset
.equ FT_ROWS,       64
.equ FT_ROW_BYTES,  72
.equ FT_OUTER,      80
.equ FT_SLICES,     88       # FM_RANKS slice records, or NULL for host PLE
.equ FT_BYTES,      96
.equ FT_HOST,      104
.equ FT_SIZE,      112

.equ FS_OFFSET,      0
.equ FS_FIRST,       8
.equ FS_ROWS,       16
.equ FS_SIZE,       24

.equ FLASH_WIDTH,   2560
.equ FLASH_HC,      4
.equ FLASH_WIDE,    10240
.equ FLASH_LAYERS,  48
.equ FLASH_VOCAB,   248320
.equ FLASH_EXPERTS, 512
.equ FLASH_ACTIVE,  10
.equ FLASH_FF,      640
.equ FLASH_CONV,    10240
.equ FLASH_VHEADS,  48
.equ FLASH_KHEADS,  16
.equ FLASH_GDN_DIM, 128
.equ FLASH_HEADS,   24
.equ FLASH_KVHEADS, 2
.equ FLASH_HEAD_DIM,256
.endif
