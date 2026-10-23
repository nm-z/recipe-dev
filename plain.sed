s/call i32 asm sideeffect "ld\.global\.cg\.u32 \$0, \[\$1\];", "=r,l,~{{memory}}"(ptr addrspace(1) \(%[a-z.]*\))/load i32, ptr addrspace(1) \1, align 4/
s/call float asm sideeffect "ld\.global\.cg\.f32 \$0, \[\$1\];", "=f,l,~{{memory}}"(ptr addrspace(1) \(%[a-z.]*\))/load float, ptr addrspace(1) \1, align 4/
s/call void asm sideeffect "st\.global\.f32 \[\$0\], \$1;", "l,f,~{{memory}}"(ptr addrspace(1) \(%[a-z.]*\), float \(%[a-z.]*\))/store float \2, ptr addrspace(1) \1, align 4/
s/call i32 asm sideeffect "ld\.const\.u32 \$0, \[\$1\];", "=r,l"(ptr addrspace(4) \(%[a-z.]*\))/load i32, ptr addrspace(4) \1, align 4/
s/call void asm sideeffect "st\.shared\.u64 \[\$0\], \$1;", "r,l,~{{memory}}"(ptr addrspace(3) @__mtp_routing_result, i64 \(%[a-z.]*\))/store i64 \1, ptr addrspace(3) @__mtp_routing_result, align 8/
s/call i64 asm sideeffect "ld\.shared\.u64 \$0, \[\$1\];", "=l,r,~{{memory}}"(ptr addrspace(3) @__mtp_routing_result)/load i64, ptr addrspace(3) @__mtp_routing_result, align 8/
