target datalayout = "e-i64:64-i128:128-v16:16-v32:32-n16:32:64"
target triple = "nvptx64-nvidia-cuda"

@sh = internal addrspace(3) global i64 0, align 8

declare i32 @llvm.nvvm.read.ptx.sreg.tid.x()
declare i32 @llvm.nvvm.shfl.bfly.i32(i32, i32, i32)
declare void @llvm.nvvm.barrier0()

define noundef i32 @probe_cg(ptr addrspace(1) %p, ptr addrspace(1) %q) noinline {
	%a = load i32, ptr addrspace(1) %p, align 4, !nontemporal !0
	%b = load float, ptr addrspace(1) %q, align 4, !nontemporal !0
	%t = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%s = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %a, i32 16, i32 31)
	%c = fptosi float %b to i32
	%r = add i32 %s, %c
	ret i32 %r
}

define noundef i32 @probe_cg2(ptr addrspace(1) %p) noinline {
	%a = load i32, ptr addrspace(1) %p, align 4, !invariant.load !1
	%b = load atomic i32, ptr addrspace(1) %p monotonic, align 4
	%r = add i32 %a, %b
	ret i32 %r
}

define void @probe_shared() noinline {
	%v = load i64, ptr addrspace(3) @sh, align 8
	store i64 %v, ptr addrspace(3) @sh, align 8
	call void @llvm.nvvm.barrier0()
	ret void
}

!0 = !{i32 1}
!1 = !{}
