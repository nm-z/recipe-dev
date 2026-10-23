target datalayout = "e-i64:64-i128:128-v16:16-v32:32-n16:32:64"
target triple = "nvptx64-nvidia-cuda"

@__mtp_routing_result = internal addrspace(3) global i64 0, align 8
@__mtp_columns = internal addrspace(4) constant [32 x i32] [i32 4294967295, i32 4294967280, i32 4294967281, i32 4294967056, i32 4294967282, i32 4294967072, i32 4294967073, i32 4294963728, i32 4294967283, i32 4294967088, i32 4294967089, i32 4294963984, i32 4294967090, i32 4294964000, i32 4294964001, i32 4294914576, i32 4294967284, i32 4294967104, i32 4294967105, i32 4294964240, i32 4294967106, i32 4294964256, i32 4294964257, i32 4294918672, i32 4294967107, i32 4294964272, i32 4294964273, i32 4294918928, i32 4294964274, i32 4294918944, i32 4294918945, i32 4294193680], align 4

declare i32 @llvm.nvvm.read.ptx.sreg.tid.x()
declare i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
declare i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
declare i32 @llvm.nvvm.read.ptx.sreg.nctaid.x()
declare i32 @llvm.nvvm.shfl.bfly.i32(i32, i32, i32)
declare void @llvm.nvvm.barrier0()
declare i32 @llvm.ctpop.i32(i32)

define i64 @mtp_group_warp(ptr addrspace(1) %selected, i32 %positions, i32 %top_k, i32 %expert) noinline {
entry:
	%tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%lane = and i32 %tid, 31
	%stride = add i32 %top_k, 1
	%total = mul i32 %stride, %positions
	br label %scan
scan:
	%i = phi i32 [ %lane, %entry ], [ %i.next, %next ]
	%mask = phi i32 [ 0, %entry ], [ %mask.next, %next ]
	%slots = phi i32 [ 0, %entry ], [ %slots.next, %next ]
	%more = icmp ult i32 %i, %total
	br i1 %more, label %record, label %reduce
record:
	%rec = udiv i32 %i, %stride
	%off = urem i32 %i, %stride
	%counted = icmp ne i32 %off, 0
	br i1 %counted, label %load, label %next
load:
	%rec.index = mul i32 %rec, %stride
	%count.p = getelementptr i32, ptr addrspace(1) %selected, i32 %rec.index
	%count = call i32 asm sideeffect "ld.global.cg.u32 $0, [$1];", "=r,l,~{memory}"(ptr addrspace(1) %count.p)
	%expert.p = getelementptr i32, ptr addrspace(1) %selected, i32 %i
	%id = call i32 asm sideeffect "ld.global.cg.u32 $0, [$1];", "=r,l,~{memory}"(ptr addrspace(1) %expert.p)
	%slot = sub i32 %off, 1
	%in.count = icmp ult i32 %slot, %count
	%wanted = icmp eq i32 %id, %expert
	%hit = and i1 %in.count, %wanted
	br i1 %hit, label %set, label %next
set:
	%bit = shl i32 1, %rec
	%mask.set = or i32 %mask, %bit
	%nibble.shift = mul i32 %rec, 4
	%nibble.value = shl i32 %slot, %nibble.shift
	%slots.set = or i32 %slots, %nibble.value
	br label %next
next:
	%mask.next = phi i32 [ %mask, %record ], [ %mask, %load ], [ %mask.set, %set ]
	%slots.next = phi i32 [ %slots, %record ], [ %slots, %load ], [ %slots.set, %set ]
	%i.next = add i32 %i, 32
	br label %scan, !llvm.loop !10
reduce:
	%mask.x0 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %mask, i32 16, i32 31)
	%slots.x0 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %slots, i32 16, i32 31)
	%mask.0 = or i32 %mask, %mask.x0
	%slots.0 = or i32 %slots, %slots.x0
	%mask.x1 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %mask.0, i32 8, i32 31)
	%slots.x1 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %slots.0, i32 8, i32 31)
	%mask.1 = or i32 %mask.0, %mask.x1
	%slots.1 = or i32 %slots.0, %slots.x1
	%mask.x2 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %mask.1, i32 4, i32 31)
	%slots.x2 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %slots.1, i32 4, i32 31)
	%mask.2 = or i32 %mask.1, %mask.x2
	%slots.2 = or i32 %slots.1, %slots.x2
	%mask.x3 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %mask.2, i32 2, i32 31)
	%slots.x3 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %slots.2, i32 2, i32 31)
	%mask.3 = or i32 %mask.2, %mask.x3
	%slots.3 = or i32 %slots.2, %slots.x3
	%mask.x4 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %mask.3, i32 1, i32 31)
	%slots.x4 = call i32 @llvm.nvvm.shfl.bfly.i32(i32 %slots.3, i32 1, i32 31)
	%mask.4 = or i32 %mask.3, %mask.x4
	%slots.4 = or i32 %slots.3, %slots.x4
	%low = zext i32 %mask.4 to i64
	%high.wide = zext i32 %slots.4 to i64
	%high = shl i64 %high.wide, 32
	%routing = or i64 %low, %high
	ret i64 %routing
}

define i32 @mtp_column_position(i32 %position_mask, i32 %column) noinline {
entry:
	%m = and i32 %position_mask, 31
	%p = getelementptr [32 x i32], ptr addrspace(4) @__mtp_columns, i32 0, i32 %m
	%word = call i32 asm sideeffect "ld.const.u32 $0, [$1];", "=r,l"(ptr addrspace(4) %p)
	%shift.raw = mul i32 %column, 4
	%shift = and i32 %shift.raw, 31
	%nibble.raw = lshr i32 %word, %shift
	%nibble.value = and i32 %nibble.raw, 15
	%inactive = icmp eq i32 %nibble.value, 15
	%beyond = icmp uge i32 %column, 8
	%absent = or i1 %inactive, %beyond
	%position = select i1 %absent, i32 -1, i32 %nibble.value
	ret i32 %position
}

define i64 @mtp_group_cta(ptr addrspace(1) %selected, i32 %positions, i32 %top_k, i32 %expert) noinline {
entry:
	%tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%warp0 = icmp ult i32 %tid, 32
	br i1 %warp0, label %route, label %wait
route:
	%warp.route = call i64 @mtp_group_warp(ptr addrspace(1) %selected, i32 %positions, i32 %top_k, i32 %expert)
	%lane0 = icmp eq i32 %tid, 0
	br i1 %lane0, label %publish, label %wait
publish:
	call void asm sideeffect "st.shared.u64 [$0], $1;", "r,l,~{memory}"(ptr addrspace(3) @__mtp_routing_result, i64 %warp.route)
	br label %wait
wait:
	call void @llvm.nvvm.barrier0()
	%routing = call i64 asm sideeffect "ld.shared.u64 $0, [$1];", "=l,r,~{memory}"(ptr addrspace(3) @__mtp_routing_result)
	call void @llvm.nvvm.barrier0()
	ret i64 %routing
}

define void @mtp_scatter_warp(ptr addrspace(1) %down, ptr addrspace(1) %router, ptr addrspace(1) %partials, i64 %routing, i32 %expert, i32 %positions, i32 %top_k, i32 %rows) noinline {
entry:
	%mask = trunc i64 %routing to i32
	%slots.wide = lshr i64 %routing, 32
	%slots = trunc i64 %slots.wide to i32
	%columns = call i32 @llvm.ctpop.i32(i32 %mask)
	%total = mul i32 %columns, %rows
	%tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%ntid = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
	%ctaid = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
	%nctaid = call i32 @llvm.nvvm.read.ptx.sreg.nctaid.x()
	%start = mul i32 %ctaid, %ntid
	%first = add i32 %start, %tid
	%step = mul i32 %ntid, %nctaid
	br label %loop
loop:
	%idx = phi i32 [ %first, %entry ], [ %idx.next, %body ]
	%more = icmp ult i32 %idx, %total
	br i1 %more, label %body, label %done
body:
	%column = udiv i32 %idx, %rows
	%row = urem i32 %idx, %rows
	%position = call i32 @mtp_column_position(i32 %mask, i32 %column)
	%slot.shift.raw = mul i32 %position, 4
	%slot.shift = and i32 %slot.shift.raw, 31
	%slot.bits = lshr i32 %slots, %slot.shift
	%slot = and i32 %slot.bits, 15
	%router.base = mul i32 %expert, %positions
	%router.index = add i32 %router.base, %position
	%router.p = getelementptr float, ptr addrspace(1) %router, i32 %router.index
	%coefficient = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{memory}"(ptr addrspace(1) %router.p)
	%down.p = getelementptr float, ptr addrspace(1) %down, i32 %idx
	%activation = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{memory}"(ptr addrspace(1) %down.p)
	%weighted = fmul float %coefficient, %activation
	%slot.base = mul i32 %position, %top_k
	%slot.index = add i32 %slot.base, %slot
	%row.base = mul i32 %slot.index, %rows
	%out.index = add i32 %row.base, %row
	%out.p = getelementptr float, ptr addrspace(1) %partials, i32 %out.index
	call void asm sideeffect "st.global.f32 [$0], $1;", "l,f,~{memory}"(ptr addrspace(1) %out.p, float %weighted)
	%idx.next = add i32 %idx, %step
	br label %loop, !llvm.loop !10
done:
	ret void
}

define void @mtp_combine_experts(ptr addrspace(1) %selected, ptr addrspace(1) %partials, ptr addrspace(1) %output, i32 %positions, i32 %top_k, i32 %rows) noinline {
entry:
	%total = mul i32 %positions, %rows
	%tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%ntid = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
	%ctaid = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
	%nctaid = call i32 @llvm.nvvm.read.ptx.sreg.nctaid.x()
	%start = mul i32 %ctaid, %ntid
	%first = add i32 %start, %tid
	%step = mul i32 %ntid, %nctaid
	%stride = add i32 %top_k, 1
	br label %loop
loop:
	%idx = phi i32 [ %first, %entry ], [ %idx.next, %store ]
	%more = icmp ult i32 %idx, %total
	br i1 %more, label %body, label %done
body:
	%pos = udiv i32 %idx, %rows
	%row = urem i32 %idx, %rows
	%record = mul i32 %pos, %stride
	%count.p = getelementptr i32, ptr addrspace(1) %selected, i32 %record
	%count = call i32 asm sideeffect "ld.global.cg.u32 $0, [$1];", "=r,l,~{memory}"(ptr addrspace(1) %count.p)
	br label %slot
slot:
	%s = phi i32 [ 0, %body ], [ %s.next, %slot.body ]
	%sum = phi float [ 0.0, %body ], [ %sum.next, %slot.body ]
	%s.more = icmp ult i32 %s, %count
	br i1 %s.more, label %slot.body, label %store
slot.body:
	%pos.slot = mul i32 %pos, %top_k
	%pos.slot.index = add i32 %pos.slot, %s
	%partial.row = mul i32 %pos.slot.index, %rows
	%partial.index = add i32 %partial.row, %row
	%partial.p = getelementptr float, ptr addrspace(1) %partials, i32 %partial.index
	%partial = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{memory}"(ptr addrspace(1) %partial.p)
	%sum.next = fadd float %sum, %partial
	%s.next = add i32 %s, 1
	br label %slot, !llvm.loop !10
store:
	%out.p = getelementptr float, ptr addrspace(1) %output, i32 %idx
	call void asm sideeffect "st.global.f32 [$0], $1;", "l,f,~{memory}"(ptr addrspace(1) %out.p, float %sum)
	%idx.next = add i32 %idx, %step
	br label %loop, !llvm.loop !10
done:
	ret void
}

define i32 @mtp_column_word(i32 %position_mask) noinline {
entry:
	%m = and i32 %position_mask, 31
	%p = getelementptr [32 x i32], ptr addrspace(4) @__mtp_columns, i32 0, i32 %m
	%word = call i32 asm sideeffect "ld.const.u32 $0, [$1];", "=r,l"(ptr addrspace(4) %p)
	ret i32 %word
}

!10 = distinct !{!10, !11}
!11 = !{!"llvm.loop.unroll.disable"}
