.ifndef FLASH_GRAPH_INCLUDED
.set FLASH_GRAPH_INCLUDED,1
.include "src/flash_layout.inc"
# Graph helper ABI:
# flash_small(graph, layer_record, slot) -> cached F32 pointer or NULL.
# flash_graph_mv(graph, tensor, expert, input, output, shape) -> status.
# shape packs expected columns in high32 and expected rows in low32.
# flash_attention(graph, layer_record, input_2560, output_2560) -> status.
# flash_ple(graph, layer_record) -> status; updates FG_RES at FG_POS.
# Canonical stored profile: [position][2][256] FP16 attention caches, F32 math,
# F64 normalization sums, chained F32 RoPE angles, and full softmax.
# Caches are allocated lazily by attention.
# PLE token history is FG_TOKENS[u64], including the current token at FG_POS.
# Helpers may use their named work buffers but preserve FG_RES/FG_MTPRES except
# flash_ple's documented update. Errors return nonzero; no process exit.

.equ FL_HC_ATTN_NORM,0
.equ FL_HC_ATTN_DOWN,1
.equ FL_HC_ATTN_UP,2
.equ FL_HC_ATTN_INJECT,3
.equ FL_HC_FFN_NORM,4
.equ FL_HC_FFN_DOWN,5
.equ FL_HC_FFN_UP,6
.equ FL_HC_FFN_INJECT,7
.equ FL_QKV,8
.equ FL_GATE,9
.equ FL_BETA,10
.equ FL_ALPHA,11
.equ FL_DT,12
.equ FL_A,13
.equ FL_CONV,14
.equ FL_SSM_NORM,15
.equ FL_SSM_OUT,16
.equ FL_Q,17
.equ FL_K,18
.equ FL_V,19
.equ FL_Q_NORM,20
.equ FL_K_NORM,21
.equ FL_ATTN_OUT,22
.equ FL_ROUTER,23
.equ FL_EXP_GATE,24
.equ FL_EXP_UP,25
.equ FL_EXP_DOWN,26
.equ FL_SHARE_GATE,27
.equ FL_SHARE_UP,28
.equ FL_SHARE_DOWN,29
.equ FL_SHARE_ROUTER,30
.equ FL_PLE_KEY,31
.equ FL_PLE_VALUE,32
.equ FL_PLE_NORM_KEY,33
.equ FL_PLE_NORM_QUERY,34
.equ FL_PLE_NORM_CONV,35
.equ FL_PLE_CONV,36
.equ FL_ENORM,37
.equ FL_HNORM,38
.equ FL_EHPROJ,39
.equ FL_HEAD_NORM,40
.equ FL_HEAD_DOWN,41
.equ FL_HEAD_UP,42
.equ FL_RESERVED,43
.equ FL_NSLOTS,44
.equ FL_SMALL,FL_NSLOTS*8
.equ FL_KCACHE,FL_SMALL+FL_NSLOTS*8
.equ FL_VCACHE,FL_KCACHE+8
.equ FL_KVLEN,FL_VCACHE+8
.equ FL_INDEX,FL_KVLEN+8
.equ FL_SIZE,FL_INDEX+8

.equ FG_ENGINE,0
.equ FG_MODEL,8
.equ FG_LAYERS,16
.equ FG_POS,24
.equ FG_MTP,32
.equ FG_EMBED,40
.equ FG_OUTPUT,48
.equ FG_PLE,56
.equ FG_HEAD,64
.equ FG_DRAFT_ID,72
.equ FG_MAXCTX,80
.equ FG_MTPMATCH,88
.equ FG_MTPSAMPLES,96
.equ FG_TARGET_ID,104
.equ FG_ERROR,112
.equ FG_MTPVALID,120
.equ FLASH_MAXCTX,2048
.equ FLASH_KV_ROW_BYTES,512*2
.equ FG_RES,128
.equ FG_PREV,FG_RES+FLASH_WIDE*4
.equ FG_MTPRES,FG_PREV+FLASH_WIDE*4
.equ FG_XN,FG_MTPRES+FLASH_WIDE*4
.equ FG_LOW,FG_XN+FLASH_WIDE*4
.equ FG_HCGATE,FG_LOW+320*4
.equ FG_MIX,FG_HCGATE+FLASH_WIDE*4
.equ FG_INJECT,FG_MIX+FLASH_WIDTH*4
.equ FG_BLOCK,(FG_INJECT+16+63)&-64
.equ FG_FFN,FG_BLOCK+FLASH_WIDTH*4
.equ FG_LOGITS,FG_FFN+FLASH_WIDTH*4
.equ FG_DRAFT,FG_LOGITS+FLASH_VOCAB*4
.equ FG_TEMP,FG_DRAFT+FLASH_VOCAB*4
.equ FG_Q,FG_TEMP+12288*4
.equ FG_K,FG_Q+6144*4
.equ FG_V,FG_K+512*4
.equ FG_ATTN_GATE,FG_V+512*4
.equ FG_ATTN_OUT,FG_ATTN_GATE+6144*4
.equ FG_SCORES,FG_ATTN_OUT+6144*4
.equ FG_GDN_INPUT,FG_SCORES+FLASH_MAXCTX*4
.equ FG_GDN_OUTPUT,FG_GDN_INPUT+16480*4
.equ FG_ALPHA,FG_GDN_OUTPUT+6144*4
.equ FG_ROUTER,FG_ALPHA+48*4
.equ FG_PROBS,FG_ROUTER+512*4
.equ FG_EXPERT_IDS,FG_PROBS+512*4
.equ FG_EXPERT_WEIGHTS,(FG_EXPERT_IDS+40+63)&-64
.equ FG_EXPGATE,(FG_EXPERT_WEIGHTS+40+63)&-64
.equ FG_EXPUP,FG_EXPGATE+6400*4
.equ FG_EXPH,FG_EXPUP+6400*4
.equ FG_EXPDOWN,FG_EXPH+6400*4
.equ FG_SHAREG,FG_EXPDOWN+25600*4
.equ FG_SHAREU,FG_SHAREG+640*4
.equ FG_SHAREH,FG_SHAREU+640*4
.equ FG_SHARED,FG_SHAREH+640*4
.equ FG_PLEEMB,FG_SHARED+2560*4
.equ FG_PLEKEY,FG_PLEEMB+2560*4
.equ FG_PLEVALUE,FG_PLEKEY+10240*4
.equ FG_PLEQUERY,FG_PLEVALUE+2560*4
.equ FG_PLEGATED,FG_PLEQUERY+10240*4
.equ FG_PLENORM,FG_PLEGATED+10240*4
.equ FG_PLEHIST,FG_PLENORM+10240*4
.equ FG_MTP_EMB,FG_PLEHIST+9*10240*4
.equ FG_MTP_NORM,FG_MTP_EMB+2560*4
.equ FG_MTP_CONCAT,FG_MTP_NORM+10240*4
.equ FG_ONES,FG_MTP_CONCAT+5120*4
.equ FG_TOKENS,FG_ONES+10240*4
.equ FG_MTPREJECT,FG_TOKENS+FLASH_MAXCTX*8
.equ FG_LAST_DRAFT,FG_MTPREJECT+8
.equ FG_LAST_TARGET,FG_LAST_DRAFT+8
.equ FG_EXPERT_COUNT,FG_LAST_TARGET+8
.equ FG_FORWARD_MODE,FG_EXPERT_COUNT+8
.equ FG_SIZE,FG_FORWARD_MODE+8
# flash_greedy_step(graph, input_token, output_u32, capacity) -> 1 or 2 IDs,
# or a negative status. It consumes input_token, then tentatively consumes one
# MTP draft when capacity >= 2. A rejected draft restores all carried state.
# The last emitted ID is unsettled and becomes the next call's input_token.
# FG_MTPSAMPLES/MTPMATCH/MTPREJECT count actual verified tentative tokens.
# FG_LAST_DRAFT and FG_LAST_TARGET retain the latest verification decision.
.endif
