target datalayout = "e-i64:64-i128:128-v16:16-v32:32-n16:32:64"
target triple = "nvptx64-nvidia-cuda"
@sh = internal addrspace(3) global i64 0, align 8
declare void @llvm.nvvm.barrier0()
define i64 @g(i64 %x) noinline {
	store volatile i64 %x, ptr addrspace(3) @sh, align 8
	call void @llvm.nvvm.barrier0()
	%v = load i64, ptr addrspace(3) @sh, align 8
	%w = add i64 %v, %x
	store i64 %w, ptr addrspace(3) @sh, align 8
	ret i64 %w
}
