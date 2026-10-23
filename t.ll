declare i32 @p2p_publish(ptr, ptr, i32, ptr)
define external i32 @split_test(ptr %a, ptr %b, i32 %seq, i64 %deadline, i32 %n) {
entry:
  %ld = load volatile i32, ptr %b, align 4
  %r = call i32 @p2p_publish(ptr %a, ptr %b, i32 %seq, ptr null)
  ret i32 %r
}
