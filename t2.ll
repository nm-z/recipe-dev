target datalayout = "e-i64:64-i128:128-v16:16-v32:32-n16:32:64"
target triple = "nvptx64-nvidia-cuda"

@tab = internal addrspace(4) constant [4 x i32] [i32 1, i32 2, i32 3, i32 4], align 4
@sh = internal addrspace(3) global i64 0, align 8

define float @f_float(ptr addrspace(1) %q, float %x) noinline {
	%b = load float, ptr addrspace(1) %q, align 4
	%r = fadd float %b, %x
	store float %r, ptr addrspace(1) %q, align 4
	ret float %r
}

define i32 @f_const(i32 %m) noinline {
	%i = and i32 %m, 3
	%p = getelementptr [4 x i32], ptr addrspace(4) @tab, i32 0, i32 %i
	%v = load i32, ptr addrspace(4) %p, align 4
	ret i32 %v
}

define i64 @f_shared() noinline {
	%v = load i64, ptr addrspace(3) @sh, align 8
	store i64 %v, ptr addrspace(3) @sh, align 8
	ret i64 %v
}
