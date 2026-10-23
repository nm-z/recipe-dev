.ifndef FLASH_DEVICE_STATE_INCLUDED
.set FLASH_DEVICE_STATE_INCLUDED,1
# Device checkpoint allocation/lifetime belongs to the rank command owner.
# Numerical primitives never allocate or free its storage.
.equ DCK_OWNER,0
.equ DCK_GRAPH,8
.equ DCK_LAYERS,16
.equ DCK_GDN,24
.equ DCK_VALID,32
.equ DCK_ERROR,36
.equ DCK_POS,40
.equ DCK_GRAPH_BYTES,48
.equ DCK_LAYER_COUNT,56
.equ DCK_LAYER_STRIDE,60
.equ DCK_SIZE,64
.equ DCL_LEN,0
.equ DCL_KEY,8
.equ DCL_VALUE,16
.equ DCL_KEY_ROW,24
.equ DCL_VALUE_ROW,1048
.equ DCL_SIZE,2072
.equ DCG_META,0
.equ DCG_CONV,48
.equ DCG_STATE,56
.equ DCG_SIZE,64
.equ FL_DEVICE_GDN,43*8
.endif
