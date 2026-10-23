define external float @a(ptr addrspace(1) %p, ptr addrspace(1) %q) {
entry:
  %x = load float, ptr addrspace(1) %p, align 4, !invariant.load !0
  %y = load float, ptr addrspace(1) %q, align 4, !nontemporal !1
  %s = fadd float %x, %y
  store float %s, ptr addrspace(1) %q, align 4, !nontemporal !1
  ret float %s
}
define external void @b(ptr addrspace(1) %p, <2 x float> %v) {
entry:
  store <2 x float> %v, ptr addrspace(1) %p, align 8
  ret void
}
define external float @c(ptr addrspace(1) %p) {
entry:
  %x = load float, ptr addrspace(1) %p, align 4
  %y = bitcast float %x to i32
  %z = bitcast i32 %y to float
  ret float %z
}
!0 = !{}
!1 = !{i32 1}
