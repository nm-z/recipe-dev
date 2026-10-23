.intel_syntax noprefix
.ifndef CASE
.set CASE,0
.endif
.section .rodata.fixture,"a",@progbits
.if CASE==1
.ascii "FAIL"
.else
.ascii "GGUF"
.endif
.if CASE==2
.long 2
.else
.long 3
.endif
.if CASE==12 || CASE==14 || CASE==16
.quad 3,2
.else
.quad 3,1
.endif
.quad 20
.ascii "general.architecture"
.long 8
.quad 8
.ascii "qwen4exp"
.if CASE==12
.quad 8
.ascii "badarray"
.long 9,9
.quad 0
.endif
.if CASE==14
.quad 17
.ascii "general.alignment"
.long 4,3
.endif
.if CASE==16
.quad 8
.ascii "split.no"
.long 2
.short 0
.endif
.quad 15
.if CASE==10
.byte 0xc0
.ascii "ixture.experts"
.elseif CASE==11
.byte 0
.ascii "ixture.experts"
.else
.ascii "fixture.experts"
.endif
.if CASE==3
.long 0
.else
.long 3
.endif
.if CASE==4
.quad 0,7,3
.elseif CASE==6
.quad 3,7,3
.elseif CASE==9
.quad 4,0xffffffffffffffff,3
.else
.quad 4,7,3
.endif
.if CASE==5
.long 31
.elseif CASE==6
.long 8
.else
.long 0
.endif
.if CASE==7
.quad 1
.else
.quad 0
.endif
.if CASE==15
.quad 15
.ascii "fixture.experts"
.else
.quad 14
.ascii "fixture.vector"
.endif
.long 1
.quad 4
.long 0
.if CASE==8
.quad 320
.else
.quad 352
.endif
.quad 27
.ascii "per_layer_token_embd.weight"
.long 2
.quad 4,5
.long 0
.quad 384
.balign 32
.set fixture_i,0
.rept 84
 .long 0x3f800000+fixture_i
 .set fixture_i,fixture_i+1
.endr
.zero 16
.float 1,2,3,4
.zero 16
.if CASE==13
.set fixture_host_count,16
.else
.set fixture_host_count,20
.endif
.rept fixture_host_count
 .long 0x40000000+fixture_i
 .set fixture_i,fixture_i+1
.endr
.section .note.GNU-stack,"",@progbits
