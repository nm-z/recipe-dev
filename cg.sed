s/%count = load i32, ptr addrspace(1) %count\.p, align 4/%count = call i32 asm sideeffect "ld.global.cg.u32 $0, [$1];", "=r,l,~{{memory}}"(ptr addrspace(1) %count.p)/
s/%id = load i32, ptr addrspace(1) %expert\.p, align 4/%id = call i32 asm sideeffect "ld.global.cg.u32 $0, [$1];", "=r,l,~{{memory}}"(ptr addrspace(1) %expert.p)/
s/%coefficient = load float, ptr addrspace(1) %router\.p, align 4/%coefficient = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{{memory}}"(ptr addrspace(1) %router.p)/
s/%activation = load float, ptr addrspace(1) %down\.p, align 4/%activation = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{{memory}}"(ptr addrspace(1) %down.p)/
s/%partial = load float, ptr addrspace(1) %partial\.p, align 4/%partial = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{{memory}}"(ptr addrspace(1) %partial.p)/
