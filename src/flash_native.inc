.include "src/flash_layout.inc"
.include "src/flash_cuda_api.inc"
# Private ownership fields follow the public model record.
.equ FN_MODE,48                 # 0 metadata, 1 imported IPC, 2 owned arenas
.equ FN_HOST_BYTES,56           # logical table storage, not retained RAM
.equ FN_FENCES,64               # six device blocker pointers
.equ FN_PLE_MAP,112             # owned readonly file mapping; never pinned
.equ FN_PLE_MAP_BYTES,120
.equ FN_SIZE,128
.equ FG_COUNT,0
.equ FG_TENSORS,8
.equ FG_ARCH,16
.equ FG_SPLIT_NO,24
.equ FG_SPLIT_COUNT,32
.equ FG_EXPECTED,40
.equ FG_SPLIT_MASK,48
.equ FG_SIZE,56
.macro FN_ENTER locals=0
 push rbp
 push rbx
 push r12
 push r13
 push r14
 push r15
 sub rsp, \locals+8
.endm
.macro FN_LEAVE locals=0
 add rsp, \locals+8
 pop r15
 pop r14
 pop r13
 pop r12
 pop rbx
 pop rbp
 ret
.endm
