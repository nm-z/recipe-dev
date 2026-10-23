define external float @fl(ptr addrspace(1) %p, ptr addrspace(1) %q, float %x) {
entry:
  %a = load volatile float, ptr addrspace(1) %p, align 4
  %b = load float, ptr addrspace(1) %q, align 4
  %s = fadd float %a, %b
  store volatile float %s, ptr addrspace(1) %p, align 4
  store float %x, ptr addrspace(1) %q, align 4
  %r = fmul float %s, %x
  ret float %r
}
define external i32 @il(ptr addrspace(1) %p, i32 %v) {
entry:
  %a = load volatile i32, ptr addrspace(1) %p, align 4
  store volatile i32 %v, ptr addrspace(1) %p, align 4
  ret i32 %a
}
