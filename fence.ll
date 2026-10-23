target triple = "nvptx64-nvidia-cuda"
define void @k(ptr addrspace(1) %p) {
  fence seq_cst
  store volatile i32 1, ptr addrspace(1) %p, align 4
  fence seq_cst
  fence syncscope("device") release
  ret void
}
