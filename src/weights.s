.intel_syntax noprefix
.include "src/weight_decode.inc"
.text
.globl weight_half, weight_row_decode
.type weight_half,@function
.type weight_row_decode,@function
WEIGHT_DECODER weight_
.size weight_half,weight_row_decode-weight_half
.size weight_row_decode,.-weight_row_decode
.section .note.GNU-stack,"",@progbits
