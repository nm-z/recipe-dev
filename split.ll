declare i32 @llvm.nvvm.read.ptx.sreg.tid.x()
declare i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
declare i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
declare i32 @llvm.nvvm.read.ptx.sreg.nctaid.x()
declare float @llvm.fma.f32(float, float, float)
declare i32 @p2p_publish(i64, i64, i32, i64)
declare i32 @p2p_publish_tagged(i64, i64, i32, i32, i64)
declare i32 @p2p_wait(i64, i32, i64)

define external i32 @split_send(ptr addrspace(1) %hidden, ptr addrspace(1) %selected, ptr addrspace(1) %coefficients, ptr addrspace(1) %owners, ptr addrspace(1) %request, ptr addrspace(1) %records, ptr addrspace(1) %routing, i64 %slots, i64 %remote_sequence, i32 %sequence, i64 %deadline, i32 %die, i32 %experts, i32 %top_k, i32 %rows, i32 %positions, i32 %packet_rows) {
entry:
	%tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%cta = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
	%ntid = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
	%nctaid = call i32 @llvm.nvvm.read.ptx.sreg.nctaid.x()
	%first.cta = mul i32 %cta, %ntid
	%first = add i32 %first.cta, %tid
	%stride = mul i32 %ntid, %nctaid
	%lead = or i32 %tid, %cta
	%thread0 = icmp eq i32 %lead, 0
	%record.stride = add i32 %top_k, 1
	%bad.top.zero = icmp eq i32 %top_k, 0
	%bad.top = icmp ugt i32 %top_k, 16
	%bad.packet.high = icmp ugt i32 %packet_rows, 10240
	%bad.packet.low = icmp ult i32 %packet_rows, 4096
	%bad.rows.zero = icmp eq i32 %rows, 0
	%bad.rows = icmp ugt i32 %rows, %packet_rows
	%bad.positions.zero = icmp eq i32 %positions, 0
	%bad.positions = icmp ugt i32 %positions, 5
	%bad.die = icmp uge i32 %die, 8
	%bad.0 = or i1 %bad.top.zero, %bad.top
	%bad.1 = or i1 %bad.0, %bad.packet.high
	%bad.2 = or i1 %bad.1, %bad.packet.low
	%bad.3 = or i1 %bad.2, %bad.rows.zero
	%bad.4 = or i1 %bad.3, %bad.rows
	%bad.5 = or i1 %bad.4, %bad.positions.zero
	%bad.6 = or i1 %bad.5, %bad.positions
	%bad.7 = or i1 %bad.6, %bad.die
	br i1 %bad.7, label %reject, label %position
position:
	%pos = phi i32 [0, %entry], [%pos.next, %position.done]
	%record = mul i32 %pos, %record.stride
	%record.ptr = getelementptr i32, ptr addrspace(1) %selected, i32 %record
	%count = call i32 asm sideeffect "ld.global.cg.u32 $0, [$1];", "=r,l,~{memory}"(ptr addrspace(1) %record.ptr)
	%bad.count = icmp ugt i32 %count, %top_k
	br i1 %bad.count, label %reject, label %slot.start
slot.start:
	br label %slot
slot:
	%slot.index = phi i32 [0, %slot.start], [%slot.next, %slot.latch]
	%compact = phi i32 [0, %slot.start], [%compact.next, %slot.latch]
	%slot.more = icmp ult i32 %slot.index, %count
	br i1 %slot.more, label %slot.body, label %slot.done
slot.body:
	%slot.ptr = getelementptr i32, ptr addrspace(1) %record.ptr, i32 %slot.index
	%expert = call i32 asm sideeffect "ld.global.cg.u32 $0, [$1+4];", "=r,l,~{memory}"(ptr addrspace(1) %slot.ptr)
	%bad.expert = icmp uge i32 %expert, %experts
	br i1 %bad.expert, label %reject, label %owner
owner:
	%owner.ptr = getelementptr i32, ptr addrspace(1) %owners, i32 %expert
	%owner.id = call i32 asm sideeffect "ld.global.cg.u32 $0, [$1];", "=r,l,~{memory}"(ptr addrspace(1) %owner.ptr)
	%mine = icmp eq i32 %owner.id, %die
	br i1 %mine, label %owned, label %slot.latch
owned:
	br i1 %thread0, label %owned.write, label %owned.count
owned.write:
	%write.index = add i32 %record, %compact
	%write.slot = getelementptr i32, ptr addrspace(1) %records, i32 %write.index
	%write.expert = getelementptr i8, ptr addrspace(1) %write.slot, i64 4
	store volatile i32 %expert, ptr addrspace(1) %write.expert, align 4
	%coef.row = mul i32 %pos, %top_k
	%coef.index = add i32 %coef.row, %slot.index
	%coef.ptr = getelementptr float, ptr addrspace(1) %coefficients, i32 %coef.index
	%coef = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{memory}"(ptr addrspace(1) %coef.ptr)
	%route.index = add i32 %coef.row, %compact
	%route.ptr = getelementptr float, ptr addrspace(1) %routing, i32 %route.index
	store volatile float %coef, ptr addrspace(1) %route.ptr, align 4
	br label %owned.count
owned.count:
	%counted = add i32 %compact, 1
	br label %slot.latch
slot.latch:
	%compact.next = phi i32 [%compact, %owner], [%counted, %owned.count]
	%slot.next = add i32 %slot.index, 1
	br label %slot, !llvm.loop !0
slot.done:
	br i1 %thread0, label %count.write, label %count.done
count.write:
	%count.ptr = getelementptr i32, ptr addrspace(1) %records, i32 %record
	store volatile i32 %compact, ptr addrspace(1) %count.ptr, align 4
	br label %count.done
count.done:
	%empty = icmp eq i32 %compact, 0
	br i1 %empty, label %position.done, label %copy
copy:
	br label %copy.loop
copy.loop:
	%k = phi i32 [%first, %copy], [%k.next, %copy.store]
	%k.more = icmp ult i32 %k, %packet_rows
	br i1 %k.more, label %copy.body, label %position.done
copy.body:
	%k.in = icmp ult i32 %k, %rows
	br i1 %k.in, label %copy.load, label %copy.zero
copy.load:
	%src.row = mul i32 %pos, %rows
	%src.index = add i32 %src.row, %k
	%src.ptr = getelementptr float, ptr addrspace(1) %hidden, i32 %src.index
	%loaded = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{memory}"(ptr addrspace(1) %src.ptr)
	br label %copy.store
copy.zero:
	br label %copy.store
copy.store:
	%value = phi float [%loaded, %copy.load], [0.0, %copy.zero]
	%dst.row = mul i32 %pos, %packet_rows
	%dst.index = add i32 %dst.row, %k
	%dst.ptr = getelementptr float, ptr addrspace(1) %request, i32 %dst.index
	store volatile float %value, ptr addrspace(1) %dst.ptr, align 4
	%k.next = add i32 %k, %stride
	br label %copy.loop, !llvm.loop !0
position.done:
	%pos.next = add i32 %pos, 1
	%pos.more = icmp ult i32 %pos.next, %positions
	br i1 %pos.more, label %position, label %publish, !llvm.loop !0
publish:
	%ok = call i32 @p2p_publish(i64 %slots, i64 %remote_sequence, i32 %sequence, i64 %deadline)
	ret i32 %ok
reject:
	ret i32 0
}

define external i32 @split_local_combine(ptr addrspace(1) %records, ptr addrspace(1) %coefficients, ptr addrspace(1) %expert_outputs, ptr addrspace(1) %partial, i32 %top_k, i32 %rows, i32 %positions) {
entry:
	%tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%cta = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
	%ntid = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
	%nctaid = call i32 @llvm.nvvm.read.ptx.sreg.nctaid.x()
	%first.cta = mul i32 %cta, %ntid
	%first = add i32 %first.cta, %tid
	%stride = mul i32 %ntid, %nctaid
	%total = mul i32 %rows, %positions
	%record.stride = add i32 %top_k, 1
	br label %row
row:
	%idx = phi i32 [%first, %entry], [%idx.next, %row.store]
	%idx.more = icmp ult i32 %idx, %total
	br i1 %idx.more, label %row.body, label %done
row.body:
	%pos = udiv i32 %idx, %rows
	%col = urem i32 %idx, %rows
	%record = mul i32 %pos, %record.stride
	%count.ptr = getelementptr i32, ptr addrspace(1) %records, i32 %record
	%count = load volatile i32, ptr addrspace(1) %count.ptr, align 4
	%bad.count = icmp ugt i32 %count, %top_k
	br i1 %bad.count, label %reject, label %slot
slot:
	%slot.index = phi i32 [0, %row.body], [%slot.next, %slot.body]
	%acc = phi float [0.0, %row.body], [%acc.next, %slot.body]
	%slot.more = icmp ult i32 %slot.index, %count
	br i1 %slot.more, label %slot.body, label %row.store
slot.body:
	%pair.row = mul i32 %pos, %top_k
	%pair = add i32 %pair.row, %slot.index
	%coef.ptr = getelementptr float, ptr addrspace(1) %coefficients, i32 %pair
	%coef = load volatile float, ptr addrspace(1) %coef.ptr, align 4
	%out.row = mul i32 %pair, %rows
	%out.index = add i32 %out.row, %col
	%out.ptr = getelementptr float, ptr addrspace(1) %expert_outputs, i32 %out.index
	%out = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{memory}"(ptr addrspace(1) %out.ptr)
	%acc.next = call float @llvm.fma.f32(float %coef, float %out, float %acc)
	%slot.next = add i32 %slot.index, 1
	br label %slot, !llvm.loop !0
row.store:
	%partial.ptr = getelementptr float, ptr addrspace(1) %partial, i32 %idx
	store float %acc, ptr addrspace(1) %partial.ptr, align 4
	%idx.next = add i32 %idx, %stride
	br label %row, !llvm.loop !0
done:
	ret i32 1
reject:
	ret i32 0
}

define external i32 @split_return(ptr addrspace(1) %partial, ptr addrspace(1) %response, i64 %slots, i64 %remote_sequence, i32 %sequence, i64 %deadline, i32 %rows, i32 %positions, i32 %packet_rows) {
entry:
	%tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%cta = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
	%ntid = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
	%nctaid = call i32 @llvm.nvvm.read.ptx.sreg.nctaid.x()
	%first.cta = mul i32 %cta, %ntid
	%first = add i32 %first.cta, %tid
	%stride = mul i32 %ntid, %nctaid
	%total = mul i32 %positions, %packet_rows
	%tag.scaled = mul i32 %sequence, 64
	%tag = add i32 %tag.scaled, 63
	br label %return.loop
return.loop:
	%idx = phi i32 [%first, %entry], [%idx.next, %return.store]
	%idx.more = icmp ult i32 %idx, %total
	br i1 %idx.more, label %return.body, label %return.publish
return.body:
	%pos = udiv i32 %idx, %packet_rows
	%col = urem i32 %idx, %packet_rows
	%col.in = icmp ult i32 %col, %rows
	br i1 %col.in, label %return.read, label %return.zero
return.read:
	%src.row = mul i32 %pos, %rows
	%src.index = add i32 %src.row, %col
	%src.ptr = getelementptr float, ptr addrspace(1) %partial, i32 %src.index
	%loaded = call float asm sideeffect "ld.global.cg.f32 $0, [$1];", "=f,l,~{memory}"(ptr addrspace(1) %src.ptr)
	br label %return.store
return.zero:
	br label %return.store
return.store:
	%value = phi float [%loaded, %return.read], [0.0, %return.zero]
	%dst.ptr = getelementptr float, ptr addrspace(1) %response, i32 %idx
	store volatile float %value, ptr addrspace(1) %dst.ptr, align 4
	%idx.next = add i32 %idx, %stride
	br label %return.loop, !llvm.loop !0
return.publish:
	%ok = call i32 @p2p_publish_tagged(i64 %slots, i64 %remote_sequence, i32 %tag, i32 %sequence, i64 %deadline)
	ret i32 %ok
}

define external i32 @split_combine(ptr addrspace(1) %responses, ptr addrspace(1) %output, i32 %sequence, i64 %deadline, i32 %rows, i32 %workers, i32 %positions, i32 %packet_rows) {
entry:
	%tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
	%cta = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
	%ntid = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
	%nctaid = call i32 @llvm.nvvm.read.ptx.sreg.nctaid.x()
	%first.cta = mul i32 %cta, %ntid
	%first = add i32 %first.cta, %tid
	%stride = mul i32 %ntid, %nctaid
	%total = mul i32 %rows, %positions
	br label %wait.loop
wait.loop:
	%w = phi i32 [0, %entry], [%w.next, %wait.ok]
	%w.more = icmp ult i32 %w, %workers
	br i1 %w.more, label %wait.body, label %row
wait.body:
	%entry.offset = mul i32 %w, 16
	%entry.ptr = getelementptr i8, ptr addrspace(1) %responses, i32 %entry.offset
	%wait.payload = call i64 asm sideeffect "ld.global.cg.u64 $0, [$1];", "=l,l,~{memory}"(ptr addrspace(1) %entry.ptr)
	%flag = call i64 asm sideeffect "ld.global.cg.u64 $0, [$1+8];", "=l,l,~{memory}"(ptr addrspace(1) %entry.ptr)
	%waited = call i32 @p2p_wait(i64 %flag, i32 %sequence, i64 %deadline)
	%failed = icmp eq i32 %waited, 0
	br i1 %failed, label %reject, label %wait.ok
wait.ok:
	%w.next = add i32 %w, 1
	br label %wait.loop, !llvm.loop !0
row:
	%idx = phi i32 [%first, %wait.loop], [%idx.next, %row.store]
	%idx.more = icmp ult i32 %idx, %total
	br i1 %idx.more, label %row.body, label %done
row.body:
	%pos = udiv i32 %idx, %rows
	%col = urem i32 %idx, %rows
	%plane = mul i32 %pos, %packet_rows
	%plane.index = add i32 %plane, %col
	br label %sum
sum:
	%sum.w = phi i32 [0, %row.body], [%sum.next, %sum.body]
	%acc = phi float [0.0, %row.body], [%acc.next, %sum.body]
	%sum.more = icmp ult i32 %sum.w, %workers
	br i1 %sum.more, label %sum.body, label %row.store
sum.body:
	%record.offset = mul i32 %sum.w, 16
	%record.ptr = getelementptr i8, ptr addrspace(1) %responses, i32 %record.offset
	%payload = call i64 asm sideeffect "ld.global.cg.u64 $0, [$1];", "=l,l,~{memory}"(ptr addrspace(1) %record.ptr)
	%payload.ptr = inttoptr i64 %payload to ptr addrspace(1)
	%value.ptr = getelementptr float, ptr addrspace(1) %payload.ptr, i32 %plane.index
	%value = load volatile float, ptr addrspace(1) %value.ptr, align 4
	%acc.next = fadd float %acc, %value
	%sum.next = add i32 %sum.w, 1
	br label %sum, !llvm.loop !0
row.store:
	%out.ptr = getelementptr float, ptr addrspace(1) %output, i32 %idx
	store float %acc, ptr addrspace(1) %out.ptr, align 4
	%idx.next = add i32 %idx, %stride
	br label %row, !llvm.loop !0
done:
	ret i32 1
reject:
	ret i32 0
}
!0 = distinct !{!0, !1}
!1 = !{!"llvm.loop.unroll.disable"}
