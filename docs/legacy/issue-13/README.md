# Issue 13: frozen assembly ABI and delivery

The frozen System V AMD64 export table is [m01-exports.md](../../evidence/issue-13/m01-exports.md). The current assembly Flash Next record/API boundary and CUDA table are preserved verbatim in [flash_layout.inc](../../evidence/issue-13/flash_layout.inc) and [flash_cuda_api.inc](../../evidence/issue-13/flash_cuda_api.inc). The historical saved hashes are in frozen-api.sha256; this packet performs no source hash scan.

Counts and pointers are little-endian u64. FT_TYPE and FT_NDIM are u32; FT_DIMS contains four u64 values. Device, tensor, and slice arrays contain contiguous records. Model, device, tensor, and slice record sizes are 48, 112, 112, and 24 bytes. Existing CUDA slots 0 through 16 retain their offsets; appended slots end at F_CU_FUNC_ATTRIBUTE=328, with table size 336. Preserve FNRIPC01 compatibility. cuIpcOpenMemHandle receives its 64-byte handle by value on the stack under System V AMD64.

The saved native delivery receipt is `dr-fe90121c8ab60649eb1183a577203567836a7ed21797574637a43cf97fd91147`, for session `01a103df-be20-70d0-82d3-70632fb537f3` (recipe-native). Its phase and outcome are confirmed, with matching user-message transcript text after the saved baseline. This establishes current native delivery at the receipt's documented scope, not implementation acceptance or a TUI client acknowledgment.

The original M01 delivery failure remains in original-issue.json: recipient `01a0f5b0-2139-74f2-b8ba-f59e8d30a2c7`, role recipe-predict, error `Timed_out_waiting_for_asmux_pane_inventory`. Current native delivery does not rewrite that historical failure.

Check: `bash docs/legacy/issue-13/check.sh`. Independent QC must verify the delivery evidence and frozen boundary before closure.
