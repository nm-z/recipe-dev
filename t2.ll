declare i32 @p2p_publish(ptr addrspace(1), ptr addrspace(1), i32 zeroext, ptr addrspace(1))
define external i32 @split_test(ptr addrspace(1) %a, ptr addrspace(1) %b, i32 zeroext %seq, i64 %deadline, i32 zeroext %n) {
entry:
  %ld = load volatile i32, ptr addrspace(1) %b, align 4
  %ld2 = load i32, ptr addrspace(1) %a, align 4, !range !0
  %g = getelementptr i8, ptr addrspace(1) %b, i64 4
  %ld3 = load volatile i32, ptr addrspace(1) %g, align 4
  store volatile i32 %ld3, ptr addrspace(1) %a, align 4
  %r = call i32 @p2p_publish(ptr addrspace(1) %a, ptr addrspace(1) %b, i32 %seq, ptr addrspace(1) null)
  ret i32 %r
}
!0 = !{i32 0, i32 -1}
