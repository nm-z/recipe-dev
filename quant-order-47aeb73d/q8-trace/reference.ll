target triple = "nvptx64-nvidia-cuda"
declare i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
declare i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
define internal i32 @global_id() #1 { entry:
%lane = call i32 @llvm.nvvm.read.ptx.sreg.tid.x() %group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
%width = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x() %base = mul i32 %group, %width %id = add i32 %base, %lane ret i32 %id }
@grid.count = internal addrspace(1) global i32 0, align 4
@grid.phase = internal addrspace(1) global i32 0, align 4
declare void @llvm.nvvm.bar.warp.sync(i32)
define internal void @grid_barrier(i32 %threads) #1 { entry:
%phase = load atomic i32, ptr addrspace(1) @grid.phase monotonic, align 4
call void @llvm.nvvm.barrier0() %tid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
%leader = icmp eq i32 %tid, 0 br i1 %leader, label %arrive, label %check arrive:
%width = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x() %groups = udiv i32 %threads, %width
fence syncscope("device") release
%prior = atomicrmw add ptr addrspace(1) @grid.count, i32 1 monotonic %limit = sub i32 %groups, 1
%last = icmp eq i32 %prior, %limit br i1 %last, label %release, label %wait release:
fence syncscope("device") acquire
store atomic i32 0, ptr addrspace(1) @grid.count monotonic, align 4 %next = xor i32 %phase, 1
fence syncscope("device") release
store atomic i32 %next, ptr addrspace(1) @grid.phase monotonic, align 4 br label %wait check:
br label %waited wait:
%seen = load atomic i32, ptr addrspace(1) @grid.phase monotonic, align 4 %ready = icmp ne i32 %seen, %phase
br i1 %ready, label %acquired, label %wait acquired:
fence syncscope("device") acquire br label %waited waited:
call void @llvm.nvvm.barrier0()
ret void }
; NUMERIC BEGIN
declare float @llvm.sqrt.f32(float) declare float @llvm.fabs.f32(float) declare float @llvm.floor.f32(float) declare float @llvm.roundeven.f32(float)
define internal float @recipe.decode(float %value) #1 { entry: ret float %value  }
define internal float @recipe.encode(float %value) #1 { entry: ret float %value  }


declare float @llvm.fma.f32(float, float, float)
declare double @llvm.floor.f64(double) declare double @llvm.fabs.f64(double) declare double @llvm.fma.f64(double, double, double)






















declare <2 x float> @llvm.fma.v2f32(<2 x float>, <2 x float>, <2 x float>)


define internal i1 @recipe.oeq(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %result = fcmp oeq float %left.wide, %right.wide ret i1 %result }

define internal i1 @recipe.ogt(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %result = fcmp ogt float %left.wide, %right.wide ret i1 %result }
























define internal float @recipe.state.add(float %left, float %right) #1 { entry: %result = fadd float %left, %right ret float %result }

define internal float @recipe.state.mul(float %left, float %right) #1 { entry: %result = fmul float %left, %right ret float %result }

define internal float @recipe.state.madd(float %sum, float %left, float %right) #1 { entry: %result = call float @llvm.fma.f32(float %left, float %right, float %sum) ret float %result }









define internal float @recipe.state.from.u1(i1 %value) #1 { entry: %result = uitofp i1 %value to float ret float %result }

define internal float @recipe.state.from.s32(i32 %value) #1 { entry: %result = sitofp i32 %value to float ret float %result }



define internal float @recipe.state.from.f16(half %value) #1 { entry: %wide = fpext half %value to float ret float %wide }













define internal float @recipe.model.from.state(float %value) #1 { entry: %result = call float @recipe.encode(float %value) ret float %result }
; NUMERIC END
declare i32 @llvm.nvvm.read.ptx.sreg.tid.x()
declare void @llvm.nvvm.barrier0() declare i64 @__ockl_steadyctr_u64()
declare i32 @llvm.nvvm.shfl.sync.idx.i32(i32, i32, i32, i32)
declare i64 @llvm.nvvm.read.ptx.sreg.globaltimer()
define internal i32 @recipe.wavefront.width() #1 { entry: ret i32 32 }

define internal i64 @recipe.clock() #1 { entry: %now = call i64 @llvm.nvvm.read.ptx.sreg.globaltimer() ret i64 %now }
define internal float @recipe.wave.partner(float %value, i32 %index) #1 { entry: %lane = lshr i32 %index, 2 %bits = bitcast float %value to i32 %partner.bits = call i32 @llvm.nvvm.shfl.sync.idx.i32(i32 -1, i32 %bits, i32 %lane, i32 31) %partner = bitcast i32 %partner.bits to float ret float %partner }









; GLIBC BEGIN
@recipe_glibc_exp2f_tab = private unnamed_addr constant [32 x i64] [i64 4607182418800017408, i64 4607140297302181236, i64 4607100335213349135, i64 4607062579818421073, i64 4607027079437701499, i64 4606993883449571754, i64 4606963042313658936, i64 4606934607594512097, i64 4606908631985796885, i64 4606885169335019979, i64 4606864274668794914, i64 4606846004218661165, i64 4606830415447468583, i64 4606817567076339586, i64 4606807519112221737, i64 4606800332876043653, i64 4606796071031487437, i64 4606794797614391156, i64 4606796578062795143, i64 4606801479247646227, i64 4606809569504174299, i64 4606820918663955941, i64 4606835598087680144, i64 4606853680698631517, i64 4606875241016906669, i64 4606900355194379847, i64 4606929101050434204, i64 4606961558108475497, i64 4606997807633245319, i64 4607037932668951391, i64 4607082018078232794, i64 4607130150581978432]
@recipe_glibc_inv_pio4 = private unnamed_addr constant [24 x i32] [i32 162, i32 41721, i32 10680707, i32 -1560706194, i32 -108827058, i32 -2089923004, i32 1850622997, i32 1313084713, i32 1142237692, i32 355073063, i32 704390999, i32 -64530479, i32 660066805, i32 1473377588, i32 -772459299, i32 -181084736, i32 886948059, i32 -574563486, i32 -1059364203, i32 -614296167, i32 1653971260, i32 -1785119677, i32 -1724103792, i32 1011060801]
@recipe_glibc_sign = private unnamed_addr constant [4 x double] [double 1.0, double -1.0, double -1.0, double 1.0]





; GLIBC END









@recipe_block32_iq4_levels = private unnamed_addr constant [16 x i8] [i8 -127, i8 -104, i8 -83, i8 -65, i8 -49, i8 -35, i8 -22, i8 -10, i8 1, i8 13, i8 25, i8 38, i8 53, i8 69, i8 89, i8 113]
declare i32 @llvm.fshr.i32(i32, i32, i32)




declare void @llvm.trap() @contraction_tile_f32 = external addrspace(3) global [0 x float], align 16


; The backward passes read the delta in the arithmetic type: nothing on the adjoint
; side is ever rounded to the model type. The relu gate still reads the model output.



; The staged B tile is addressed as k-major rows of %tile.n terms. One layout is
; the whole contract: every producer and consumer of the tile routes through this
; function so a vector-loaded K fragment can never assume contiguous slots.












; Stage a fragment of consecutive K for one channel. The B tile is k-major, so
; consecutive K lands one %tile.n row apart and the elements are placed through
; @contraction_b_index rather than stored as one contiguous vector.




; Backward tiles hold the adjoint operand in float. The gradient pass keeps
; A (the input) in the model type at its usual index and puts B (the delta) in a
; state region that starts after the model A region; the previous pass puts A (the
; delta) in a state region at the tile's start and B (the weights) in the model
; type after it. Each base is whole elements of its region's own type, and the
; backward passes always take the vector layout.

















; The K walk is cut into fixed chunks of 64 elements. Each chunk
; is summed in ascending order into a private partial and the partials are
; folded into the running sums in ascending chunk order, so the partial values
; and the final parenthesisation follow the K extent and one program constant
; and nothing else. A job whose output fills the workgroup has a single k lane
; that owns every chunk: it folds each finished chunk locally, its accumulator
; indices are compile-time constants, and no barrier or local memory is
; involved. A one-chunk job also stays local because only its first k lane owns
; work. A job with spare lanes and several chunks gives each k lane a stride of chunks and
; exchanges the partials through the staged-tile region of local memory once
; every lane has consumed the staged operands; one owner lane then folds them.
; The k lane count is uniform across the workgroup, so the two paths never
; split a barrier, and both walk the same chunks in the same order, so the
; bytes agree between them and between backends.



; Bias gradients consume the same staged delta tile as the weight product.
; Each lane carries one sum for every output channel in its workgroup stride.


; Widen a staged A fragment to the arithmetic type once per K step, so the inner
; register loop never converts.



declare <8 x float> @recipe.wmma(<16 x float>, <16 x float>, <8 x float>)
; Matrix arithmetic consumes the operands staged by the common contraction
; composer, writes one state-width partial tile beside them, then maps that tile
; back into the composer's register ownership. Scheduling, tails, K tiling, and
; the epilogue therefore remain identical to the vector method.

; The model compiler replaces this with one arm per packed node.

; The dot of one run of consecutive stored weights of a node (a whole block,
; or 32 values of smaller blocks), from %index on, with as many staged
; activations %stride apart: the node's format decodes each value where it lies.


; One weight of a node-relative span: a dense node loads it, a packed node decodes it.
define internal float @recipe.model.weight(ptr addrspace(1) %weights, i64 %index, i32 %decode) #1 { entry:
%packed = icmp ne i32 %decode, 0 br i1 %packed, label %decoded, label %direct
direct: %ptr = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %index %loaded = load float, ptr addrspace(1) %ptr, align 4 ret float %loaded
decoded: %value = call float @recipe.model.decode(ptr addrspace(1) %weights, i64 %index, i32 %decode) ret float %value }
; Single-position GEMV. Decode appends one position at a time, so one output
; row can be assigned to each lane without staging a full input vector or
; synchronizing every K tile. The wrapper below selects this only for the
; exact one-position, non-activation forward case.

; One output row per wave. The two waves in the normal gfx11 workgroup each
; walk adjacent K elements, then use the wave fadd reduction without LDS.


; The part of one unit (a block, or a run of smaller blocks) of row %row of a
; packed sum: the run dot of every place in the unit against the staged column,
; scaled by the slot's routing weight for an expert's down table; zero when the
; unit is inactive.
define internal float @packed_unit_dot( ptr addrspace(1) %weights, i32 %node, i1 %expert, i1 %down, i32 %hidden.nonzero, i64 %hidden.wide, i64 %rows.wide, i64 %terms.wide, i64 %weight.base,
i32 %chunk.base, i64 %chunk.base.wide, i32 %unit, i32 %cases, i32 %upr, ptr addrspace(3) %ids.base, ptr addrspace(3) %scales.base, i32 %row, i32 %unit.index, i1 %active ) #1 { entry:
%state.zero = call float @recipe.state.from.u1(i1 false)
; The row length of the stored table: a down table stores rows of the hidden width.
%row.length = select i1 %down, i64 %hidden.wide, i64 %terms.wide
%row.safe = select i1 %active, i32 %row, i32 0
%unit.safe = select i1 %active, i32 %unit.index, i32 0
%unit.start = mul i32 %unit.safe, %unit
%k0 = add i32 %chunk.base, %unit.start
; The weight row this unit reads, as the index of its first value less k0.
%in.slot = udiv i32 %row.safe, %hidden.nonzero
%down.slot = udiv i32 %k0, %hidden.nonzero
%slot.any = select i1 %down, i32 %down.slot, i32 %in.slot
%slot = select i1 %expert, i32 %slot.any, i32 0
%slot.id.ptr = getelementptr i32, ptr addrspace(3) %ids.base, i32 %slot
%slot.id = load i32, ptr addrspace(3) %slot.id.ptr, align 4
%slot.scale.ptr = getelementptr float, ptr addrspace(3) %scales.base, i32 %slot
%slot.scale = load float, ptr addrspace(3) %slot.scale.ptr, align 4
%slot.id.wide = zext i32 %slot.id to i64
%row.wide = zext i32 %row.safe to i64
%in.f = urem i32 %row.safe, %hidden.nonzero
%in.f.wide = zext i32 %in.f to i64
%in.erow.base = mul i64 %slot.id.wide, %hidden.wide
%in.erow = add i64 %in.erow.base, %in.f.wide
%in.row.index = mul i64 %in.erow, %terms.wide
%down.erow.base = mul i64 %slot.id.wide, %rows.wide
%down.erow = add i64 %down.erow.base, %row.wide
%down.row.index = mul i64 %down.erow, %hidden.wide
%down.slot.wide = zext i32 %slot to i64
%down.slot.start = mul i64 %down.slot.wide, %hidden.wide
%down.row.shifted = sub i64 %down.row.index, %down.slot.start
%plain.row.index = mul i64 %row.wide, %terms.wide
%expert.row.index = select i1 %down, i64 %down.row.shifted, i64 %in.row.index
%row.index = select i1 %expert, i64 %expert.row.index, i64 %plain.row.index
%row.base = add i64 %weight.base, %row.index
%k0.wide = zext i32 %k0 to i64
%run.first = add i64 %row.base, %k0.wide
br label %case.loop
case.loop:
%case = phi i32 [ 0, %entry ], [ %case.next, %case.step ]
%part = phi float [ %state.zero, %entry ], [ %part.next, %case.step ]
%case.more = icmp ult i32 %case, %cases
br i1 %case.more, label %case.step, label %case.done
case.step:
%case.values = mul i32 %case, %unit
%case.wide = zext i32 %case.values to i64
%run.index = add i64 %run.first, %case.wide
%x.pitch = add i32 %unit, 1
%x.row = mul i32 %unit.safe, %x.pitch
%x.at = add i32 %x.row, %case.values
%x = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %x.at
%run.row = udiv i64 %run.index, %row.length
%run.k = urem i64 %run.index, %row.length
%value = call float @recipe.model.dot.run(ptr addrspace(1) %weights, i64 %run.row, i64 %run.k, i32 %node, ptr addrspace(3) %x, i32 1, i64 %row.length)
%part.next = call float @recipe.state.add(float %part, float %value)
%case.next = add i32 %case, 1
br label %case.loop
case.done:
%part.scaled = call float @recipe.state.mul(float %part, float %slot.scale)
%part.add = select i1 %down, float %part.scaled, float %part
%part.active = select i1 %active, float %part.add, float %state.zero
ret float %part.active
}
; Row %out.row of a packed sum at %position: the sum plus the bias on the first
; chunk, plus what earlier chunks left in the output, rectified on the last chunk.
define internal void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 %chunk.first, i1 %chunk.last,
i32 %out.row, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position, i64 %weight.base, float %sum, i32 %row.first, i32 %row.period, i32 %row.share ) #1 { entry:
%row.share.zero = icmp eq i32 %row.share, 0
%row.share.nonzero = select i1 %row.share.zero, i32 1, i32 %row.share
%bias.row = mul i32 %rows, %terms
%bias.at = add i32 %bias.row, %out.row
%bias.wide = zext i32 %bias.at to i64
%bias.index = add i64 %weight.base, %bias.wide
%bias.now = and i1 %has.bias, %chunk.first
br i1 %bias.now, label %bias, label %biased
bias:
%bias.model = call float @recipe.model.weight(ptr addrspace(1) %weights, i64 %bias.index, i32 %decode)
%bias.state = call float @recipe.decode(float %bias.model)
%sum.bias = call float @recipe.state.add(float %sum, float %bias.state)
br label %biased
biased:
%sum.b = phi float [ %sum, %entry ], [ %sum.bias, %bias ]
; A die of a tensor split holds a share of the rows and writes each at its
; place: rows from %row.first on, or with a %row.period the %row.share rows
; from %row.first on of every period (a share of each expert's rows).
%out.period.index = udiv i32 %out.row, %row.share.nonzero
%out.period.within = urem i32 %out.row, %row.share.nonzero
%out.period.base = mul i32 %out.period.index, %row.period
%out.period.row = add i32 %out.period.base, %out.period.within
%out.periodic = icmp ne i32 %row.period, 0
%out.row.share = select i1 %out.periodic, i32 %out.period.row, i32 %out.row
%out.row.global = add i32 %out.row.share, %row.first
%out.channel = zext i32 %out.row.global to i64
%out.base = mul i64 %out.channel, %out.length.wide
%out.index = add i64 %out.base, %position
%out.ptr = getelementptr inbounds float, ptr addrspace(1) %output, i64 %out.index
br i1 %chunk.first, label %store, label %carry
carry:
%prior.model = load float, ptr addrspace(1) %out.ptr, align 4
%prior = call float @recipe.decode(float %prior.model)
%sum.carried = call float @recipe.state.add(float %sum.b, float %prior)
br label %store
store:
%total = phi float [ %sum.b, %biased ], [ %sum.carried, %carry ]
%result.model = call float @recipe.encode(float %total)
%positive = call i1 @recipe.ogt(float %result.model, float 0.0)
%activated = select i1 %positive, float %result.model, float 0.0
%relu.now = and i1 %relu, %chunk.last
%result = select i1 %relu.now, float %activated, float %result.model
store float %result, ptr addrspace(1) %out.ptr, align 4
ret void
}
; Rows of a plain sum over stored weights at tiles of four positions from
; %out.begin, one row per lane as in the lane body: each decoded weight adds
; into the lane's four positions, the last tile's past the window left unused.
; It takes a window of two positions or more whole, and none when the window
; is one position or the tile cannot hold a unit for four positions.

; Rows of a sum over stored weights at the positions %out.begin to
; %out.begin + %out.span, one row per lane: the lanes of a wave take adjacent
; rows and decode the same unit of their rows at a time, reading one staged
; input value together. A team of waves takes a group of rows and splits their
; units; the team's first wave adds the parts and stores the rows. The modes
; are the row body's: a plain sum, an expert's gate or up table, and an
; expert's down table. It returns the positions it took: none when the tile
; cannot hold a unit, a position routes to more than 64 slots, or a unit of a
; down table would reach into the next slot.

; Rows of a sum over stored weights at the positions %out.begin to %out.begin +
; %out.span, for any stored format with a run dot. Mode 0 reads row r of the
; weight; mode 1 (an expert's gate or up table) reads row r % hidden of the
; expert the position routed to slot r / hidden; mode 2 (an expert's down
; table) reads, for the inputs of slot s, row r of slot s's expert and scales
; that slot's part by its routing weight. A wave takes as many whole rows as
; fill its lanes with units (a block, or a run of smaller blocks): lane l works
; on unit l of the wave's rows, every lane runs the same place in its unit at
; a time, and each adds its row's part into the wave's row sums.
define internal void @packed_rows_body(
ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %routing, i32 %rows, i32 %terms, i32 %in.length, i32 %out.length, i32 %out.begin, i32 %out.span,
i1 %has.bias, i1 %relu, i32 %threads, i64 %weight.base, i32 %decode, i32 %node, i32 %mode, i32 %hidden, i32 %experts, i32 %top, ptr addrspace(1) %split.scratch, i32 %row.first, i32 %row.period, i32 %row.share, i32 %in.first, i32 %in.period, i32 %in.share ) #3 { entry:
%lid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
%in.share.zero = icmp eq i32 %in.share, 0
%in.share.nonzero = select i1 %in.share.zero, i32 1, i32 %in.share
%group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
%block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
%groups = udiv i32 %threads, %block
%width = call i32 @recipe.wavefront.width()
%waves = udiv i32 %block, %width
%wave = udiv i32 %lid, %width
%lane = urem i32 %lid, %width
%state.zero = call float @recipe.state.from.u1(i1 false)
%terms.wide = zext i32 %terms to i64
%in.length.wide = zext i32 %in.length to i64
%out.length.wide = zext i32 %out.length to i64
%hidden.wide = zext i32 %hidden to i64
%rows.wide = zext i32 %rows to i64
%hidden.zero = icmp eq i32 %hidden, 0
%hidden.nonzero = select i1 %hidden.zero, i32 1, i32 %hidden
%out.end = add i32 %out.begin, %out.span
%cases = add i32 1, 0
%unit = call i32 @recipe.model.dot.run.length(i32 %node)
%expert = icmp ne i32 %mode, 0
%down = icmp eq i32 %mode, 2
; The tile holds the staged column, then per wave 32 row sums, 32 slot experts
; and 32 slot routing weights.
%tile.bytes = call i32 @recipe.tile.bytes()
%scratch.values = mul i32 %waves, 96
%scratch.room = mul i32 %scratch.values, 4
%tile.fits = icmp ugt i32 %tile.bytes, %scratch.room
%tile.left = sub i32 %tile.bytes, %scratch.room
%tile.room = select i1 %tile.fits, i32 %tile.left, i32 0
%tile.some = icmp ugt i32 %tile.room, 16
%tile.clear = sub i32 %tile.room, 16
%tile.usable = select i1 %tile.some, i32 %tile.clear, i32 0
%tile.values = udiv i32 %tile.usable, 4
; Each unit of at least 32 values is staged with one value of padding.
%tile.padding.part = udiv i32 %tile.values, 32
%tile.padding = add i32 %tile.padding.part, 1
%tile.budget = sub i32 %tile.values, %tile.padding
%tile.blocks = udiv i32 %tile.budget, 256
%tile.chunk = mul i32 %tile.blocks, 256
%tile.chunk.some = icmp ugt i32 %tile.chunk, 256
%chunk.span = select i1 %tile.chunk.some, i32 %tile.chunk, i32 256
%x.pad = udiv i32 %chunk.span, 32
%x.values = add i32 %chunk.span, %x.pad
%x.bytes = mul i32 %x.values, 4
%x.over = add i32 %x.bytes, 15
%x.aligned = and i32 %x.over, -16
%scratch = getelementptr i8, ptr addrspace(3) @contraction_tile_f32, i32 %x.aligned
%wave.base = mul i32 %wave, 96
%sums.base = getelementptr float, ptr addrspace(3) %scratch, i32 %wave.base
%ids.base = getelementptr float, ptr addrspace(3) %sums.base, i32 32
%scales.base = getelementptr float, ptr addrspace(3) %sums.base, i32 64
%lane.sum = getelementptr float, ptr addrspace(3) %sums.base, i32 %lane
%lane.owns.m = icmp ult i32 %lane, 32
br label %position.loop
position.loop:
%position.index = phi i32 [ %out.begin, %entry ], [ %position.next, %position.done ]
%position.more = icmp ult i32 %position.index, %out.end
br i1 %position.more, label %position.step, label %exit
position.step:
%position = zext i32 %position.index to i64
br i1 %expert, label %route.clear, label %chunk.entry
; A slot no expert fills reads expert 0 and adds nothing, as the serial bodies do.
; Each lane scans an equal, contiguous share of the experts, so the experts a
; position routed to are listed in ascending order: a lane counts its routed
; experts, publishes the count, and writes its experts after the counts of the
; lanes before it.
route.clear:
%route.clear.in = icmp ult i32 %lane, %top
br i1 %route.clear.in, label %route.clear.store, label %route.count.entry
route.clear.store:
%route.c.id = getelementptr i32, ptr addrspace(3) %ids.base, i32 %lane
store i32 0, ptr addrspace(3) %route.c.id, align 4
%route.c.scale = getelementptr float, ptr addrspace(3) %scales.base, i32 %lane
store float %state.zero, ptr addrspace(3) %route.c.scale, align 4
br label %route.count.entry
route.count.entry:
%route.share.over = add i32 %experts, %width
%route.share.raised = sub i32 %route.share.over, 1
%route.share = udiv i32 %route.share.raised, %width
%route.first = mul i32 %lane, %route.share
%route.first.end = add i32 %route.first, %route.share
%route.end.over = icmp ugt i32 %route.first.end, %experts
%route.end = select i1 %route.end.over, i32 %experts, i32 %route.first.end
br label %route.count
route.count:
%route.ce = phi i32 [ %route.first, %route.count.entry ], [ %route.ce.next, %route.count.step ]
%route.count.value = phi i32 [ 0, %route.count.entry ], [ %route.count.next, %route.count.step ]
%route.count.more = icmp ult i32 %route.ce, %route.end
br i1 %route.count.more, label %route.count.step, label %route.count.done
route.count.step:
%route.ce.wide = zext i32 %route.ce to i64
%route.ce.row = mul i64 %route.ce.wide, %out.length.wide
%route.ce.index = add i64 %route.ce.row, %position
%route.ce.ptr = getelementptr inbounds float, ptr addrspace(1) %routing, i64 %route.ce.index
%route.ce.weight = load float, ptr addrspace(1) %route.ce.ptr, align 4
%route.ce.zero = call i1 @recipe.oeq(float %route.ce.weight, float 0.0)
%route.ce.taken = xor i1 %route.ce.zero, true
%route.ce.add = zext i1 %route.ce.taken to i32
%route.count.next = add i32 %route.count.value, %route.ce.add
%route.ce.next = add i32 %route.ce, 1
br label %route.count
route.count.done:
%route.count.slot = getelementptr i32, ptr addrspace(3) %sums.base, i32 %lane
store i32 %route.count.value, ptr addrspace(3) %route.count.slot, align 4
call void @llvm.nvvm.barrier0()
br label %route.prefix
route.prefix:
%route.pl = phi i32 [ 0, %route.count.done ], [ %route.pl.next, %route.prefix.step ]
%route.offset = phi i32 [ 0, %route.count.done ], [ %route.offset.next, %route.prefix.step ]
%route.prefix.more = icmp ult i32 %route.pl, %lane
br i1 %route.prefix.more, label %route.prefix.step, label %route.write.entry
route.prefix.step:
%route.pl.slot = getelementptr i32, ptr addrspace(3) %sums.base, i32 %route.pl
%route.pl.count = load i32, ptr addrspace(3) %route.pl.slot, align 4
%route.offset.next = add i32 %route.offset, %route.pl.count
%route.pl.next = add i32 %route.pl, 1
br label %route.prefix
route.write.entry:
br label %route.loop
route.loop:
%route.e = phi i32 [ %route.first, %route.write.entry ], [ %route.e.next, %route.advance ]
%route.slot = phi i32 [ %route.offset, %route.write.entry ], [ %route.slot.next, %route.advance ]
%route.more.e = icmp ult i32 %route.e, %route.end
%route.more.slot = icmp ult i32 %route.slot, %top
%route.more = and i1 %route.more.e, %route.more.slot
br i1 %route.more, label %route.step, label %route.written
route.step:
%route.e.wide = zext i32 %route.e to i64
%route.row = mul i64 %route.e.wide, %out.length.wide
%route.index = add i64 %route.row, %position
%route.ptr = getelementptr inbounds float, ptr addrspace(1) %routing, i64 %route.index
%route.weight = load float, ptr addrspace(1) %route.ptr, align 4
%route.zero = call i1 @recipe.oeq(float %route.weight, float 0.0)
br i1 %route.zero, label %route.advance, label %route.take
route.take:
%route.id.ptr = getelementptr i32, ptr addrspace(3) %ids.base, i32 %route.slot
store i32 %route.e, ptr addrspace(3) %route.id.ptr, align 4
%route.scale = call float @recipe.decode(float %route.weight)
%route.scale.ptr = getelementptr float, ptr addrspace(3) %scales.base, i32 %route.slot
store float %route.scale, ptr addrspace(3) %route.scale.ptr, align 4
br label %route.advance
route.advance:
%route.took = xor i1 %route.zero, true
%route.step.slot = zext i1 %route.took to i32
%route.slot.next = add i32 %route.slot, %route.step.slot
%route.e.next = add i32 %route.e, 1
br label %route.loop
route.written:
br label %chunk.entry
chunk.entry:
br label %chunk.loop
chunk.loop:
%chunk.base = phi i32 [ 0, %chunk.entry ], [ %chunk.next, %chunk.done ]
%chunk.remaining = sub i32 %terms, %chunk.base
%chunk.over = icmp ugt i32 %chunk.remaining, %chunk.span
%chunk.terms = select i1 %chunk.over, i32 %chunk.span, i32 %chunk.remaining
%chunk.end = add i32 %chunk.base, %chunk.terms
%chunk.first = icmp eq i32 %chunk.base, 0
%chunk.last = icmp eq i32 %chunk.end, %terms
%chunk.base.wide = zext i32 %chunk.base to i64
%upr = udiv i32 %chunk.terms, %unit
br label %stage.loop
; Value v of unit u sits at u * (unit + 1) + v: a lane reads its unit at
; constant offsets, and lanes on adjacent units land in adjacent banks.
stage.loop:
%stage.c = phi i32 [ %lid, %chunk.loop ], [ %stage.c.next, %stage.step ]
%stage.more = icmp ult i32 %stage.c, %chunk.terms
br i1 %stage.more, label %stage.step, label %stage.done
stage.step:
; A die summing a share of the inputs reads input k at its place: channels
; %in.first on, %in.share of every %in.period (or from %in.first on).
%stage.k = add i32 %stage.c, %chunk.base
%stage.k.period = udiv i32 %stage.k, %in.share.nonzero
%stage.k.within = urem i32 %stage.k, %in.share.nonzero
%stage.k.base = mul i32 %stage.k.period, %in.period
%stage.k.placed = add i32 %stage.k.base, %stage.k.within
%stage.k.periodic = icmp ne i32 %in.period, 0
%stage.k.share = select i1 %stage.k.periodic, i32 %stage.k.placed, i32 %stage.k
%stage.k.global = add i32 %stage.k.share, %in.first
%stage.c.wide = zext i32 %stage.k.global to i64
%stage.index = mul i64 %stage.c.wide, %in.length.wide
%stage.at = add i64 %stage.index, %position
%stage.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %stage.at
%stage.value = load float, ptr addrspace(1) %stage.ptr, align 4
%stage.unit = udiv i32 %stage.c, %unit
%stage.within = urem i32 %stage.c, %unit
%stage.pitch = add i32 %unit, 1
%stage.row = mul i32 %stage.unit, %stage.pitch
%stage.place = add i32 %stage.row, %stage.within
%stage.slot = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %stage.place
store float %stage.value, ptr addrspace(3) %stage.slot, align 4
%stage.c.next = add i32 %stage.c, %block
br label %stage.loop
stage.done:
call void @llvm.nvvm.barrier0()
; Every chunk gives a wave the rows a whole chunk does, so one lane sums a
; row in every chunk with no barrier across workgroups between chunks.
%full.units = udiv i32 %chunk.span, %unit
%full.some = icmp ugt i32 %full.units, 0
%full.upr = select i1 %full.some, i32 %full.units, i32 1
%m.fill = udiv i32 %width, %full.upr
%m.some = icmp ugt i32 %m.fill, 0
%m = select i1 %m.some, i32 %m.fill, i32 1
%items = mul i32 %m, %upr
%sweeps.over = add i32 %items, %width
%sweeps.raised = sub i32 %sweeps.over, 1
%sweeps = udiv i32 %sweeps.raised, %width
%rowgroups.over = add i32 %rows, %m
%rowgroups.raised = sub i32 %rowgroups.over, 1
%rowgroups = udiv i32 %rowgroups.raised, %m
%jobs.over = add i32 %rowgroups, %waves
%jobs.raised = sub i32 %jobs.over, 1
%jobs = udiv i32 %jobs.raised, %waves
%lane.owns = icmp ult i32 %lane, %m
; Too few rows to give every wave work: each row splits into segments of up to
; a wave of units, each wave writes its segment's part, and after a grid
; barrier every row sums its parts in segment order.
%total.units = mul i32 %rows, %full.upr
%all.waves = udiv i32 %threads, %width
%target.jobs = mul i32 %all.waves, 2
%per.job.over = add i32 %total.units, %target.jobs
%per.job.raised = sub i32 %per.job.over, 1
%per.job.raw = udiv i32 %per.job.raised, %target.jobs
%per.job.some = icmp ugt i32 %per.job.raw, 0
%per.job.min = select i1 %per.job.some, i32 %per.job.raw, i32 1
%per.job.big = icmp ugt i32 %per.job.min, %width
%per.job = select i1 %per.job.big, i32 %width, i32 %per.job.min
%split.fewer = icmp ult i32 %per.job, %full.upr
%split.able = icmp ne ptr addrspace(1) %split.scratch, null
%split = and i1 %split.fewer, %split.able
br i1 %split, label %split.entry, label %job.loop
split.entry:
%segments.over = add i32 %upr, %per.job
%segments.raised = sub i32 %segments.over, 1
%segments = udiv i32 %segments.raised, %per.job
%split.jobs = mul i32 %rows, %segments
%split.wave.base = mul i32 %group, %waves
%split.wave = add i32 %split.wave.base, %wave
%reduce.start = udiv i32 %width, 2
br label %split.loop
split.loop:
%sj = phi i32 [ %split.wave, %split.entry ], [ %sj.next, %split.next ]
%sj.more = icmp ult i32 %sj, %split.jobs
br i1 %sj.more, label %split.step, label %split.gather
split.step:
%sj.row = udiv i32 %sj, %segments
%sj.segment = urem i32 %sj, %segments
%sj.first = mul i32 %sj.segment, %per.job
%sj.unit = add i32 %sj.first, %lane
%sj.unit.in = icmp ult i32 %sj.unit, %upr
%sj.lane.in = icmp ult i32 %lane, %per.job
%sj.active = and i1 %sj.unit.in, %sj.lane.in
%sj.part = call float @packed_unit_dot( ptr addrspace(1) %weights, i32 %node, i1 %expert, i1 %down, i32 %hidden.nonzero, i64 %hidden.wide, i64 %rows.wide, i64 %terms.wide, i64 %weight.base, i32 %chunk.base, i64 %chunk.base.wide, i32 %unit, i32 %cases, i32 %upr, ptr addrspace(3) %ids.base, ptr addrspace(3) %scales.base, i32 %sj.row, i32 %sj.unit, i1 %sj.active )
br label %split.reduce
split.reduce:
%sr.offset = phi i32 [ %reduce.start, %split.step ], [ %sr.offset.next, %split.reduce.step ]
%sr.value = phi float [ %sj.part, %split.step ], [ %sr.value.next, %split.reduce.step ]
%sr.more = icmp ugt i32 %sr.offset, 0
br i1 %sr.more, label %split.reduce.step, label %split.write
split.reduce.step:
%sr.partner.lane = xor i32 %lane, %sr.offset
%sr.partner.index = mul i32 %sr.partner.lane, 4
%sr.partner = call float @recipe.wave.partner(float %sr.value, i32 %sr.partner.index)
%sr.value.next = call float @recipe.state.add(float %sr.value, float %sr.partner)
%sr.offset.next = udiv i32 %sr.offset, 2
br label %split.reduce
split.write:
%sj.leader = icmp eq i32 %lane, 0
br i1 %sj.leader, label %split.store, label %split.next
split.store:
%sj.slot = getelementptr float, ptr addrspace(1) %split.scratch, i32 %sj
store float %sr.value, ptr addrspace(1) %sj.slot, align 4
br label %split.next
split.next:
%sj.next = add i32 %sj, %all.waves
br label %split.loop
split.gather:
call void @grid_barrier(i32 %threads)
%gather.base = mul i32 %group, %block
%gather.first = add i32 %gather.base, %lid
br label %gather.loop
gather.loop:
%gr = phi i32 [ %gather.first, %split.gather ], [ %gr.next, %gather.stored ]
%gr.more = icmp ult i32 %gr, %rows
br i1 %gr.more, label %gather.row, label %split.done
gather.row:
%gr.first = mul i32 %gr, %segments
br label %gather.sum
gather.sum:
%gs = phi i32 [ 0, %gather.row ], [ %gs.next, %gather.add ]
%gs.total = phi float [ %state.zero, %gather.row ], [ %gs.total.next, %gather.add ]
%gs.more = icmp ult i32 %gs, %segments
br i1 %gs.more, label %gather.add, label %gather.store
gather.add:
%gs.at = add i32 %gr.first, %gs
%gs.slot = getelementptr float, ptr addrspace(1) %split.scratch, i32 %gs.at
%gs.part = load float, ptr addrspace(1) %gs.slot, align 4
%gs.total.next = call float @recipe.state.add(float %gs.total, float %gs.part)
%gs.next = add i32 %gs, 1
br label %gather.sum
gather.store:
call void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 %chunk.first, i1 %chunk.last, i32 %gr, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position, i64 %weight.base, float %gs.total, i32 %row.first, i32 %row.period, i32 %row.share )
br label %gather.stored
gather.stored:
%gr.next = add i32 %gr, %threads
br label %gather.loop
split.done:
; The next chunk or position writes the scratch again only after every row read it.
call void @grid_barrier(i32 %threads)
br label %chunk.done
job.loop:
%job = phi i32 [ %group, %stage.done ], [ %job.next, %job.done ]
%job.more = icmp ult i32 %job, %jobs
br i1 %job.more, label %job.step, label %chunk.done
job.step:
%rowgroup.base = mul i32 %job, %waves
%rowgroup = add i32 %rowgroup.base, %wave
%row0 = mul i32 %rowgroup, %m
br i1 %lane.owns, label %zero, label %sweep.loop
zero:
store float %state.zero, ptr addrspace(3) %lane.sum, align 4
br label %sweep.loop
sweep.loop:
%sweep = phi i32 [ 0, %job.step ], [ 0, %zero ], [ %sweep.next, %sweep.done ]
%sweep.more = icmp ult i32 %sweep, %sweeps
br i1 %sweep.more, label %sweep.step, label %sweep.exit
sweep.step:
%sweep.base = mul i32 %sweep, %width
%item = add i32 %sweep.base, %lane
%row.local = udiv i32 %item, %upr
%unit.index = urem i32 %item, %upr
%row = add i32 %row0, %row.local
%item.in = icmp ult i32 %item, %items
%row.in = icmp ult i32 %row, %rows
%active = and i1 %item.in, %row.in
%part.add = call float @packed_unit_dot( ptr addrspace(1) %weights, i32 %node, i1 %expert, i1 %down, i32 %hidden.nonzero, i64 %hidden.wide, i64 %rows.wide, i64 %terms.wide, i64 %weight.base, i32 %chunk.base, i64 %chunk.base.wide, i32 %unit, i32 %cases, i32 %upr, ptr addrspace(3) %ids.base, ptr addrspace(3) %scales.base, i32 %row, i32 %unit.index, i1 %active )
br i1 %active, label %add, label %sweep.done
add:
%add.ptr = getelementptr float, ptr addrspace(3) %sums.base, i32 %row.local
%add.prior = atomicrmw fadd ptr addrspace(3) %add.ptr, float %part.add monotonic
br label %sweep.done
sweep.done:
%sweep.next = add i32 %sweep, 1
br label %sweep.loop
sweep.exit:
%out.row = add i32 %row0, %lane
%out.in = icmp ult i32 %out.row, %rows
%out.write = and i1 %lane.owns, %out.in
br i1 %out.write, label %write, label %job.done
write:
%sum = load float, ptr addrspace(3) %lane.sum, align 4
call void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 %chunk.first, i1 %chunk.last, i32 %out.row, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position, i64 %weight.base, float %sum, i32 %row.first, i32 %row.period, i32 %row.share )
br label %job.done
job.done:
%job.next = add i32 %job, %groups
br label %job.loop
chunk.done:
call void @llvm.nvvm.barrier0()
%chunk.next = add i32 %chunk.base, %chunk.terms
%chunk.more = icmp ult i32 %chunk.next, %terms
br i1 %chunk.more, label %chunk.loop, label %position.done
position.done:
%position.next = add i32 %position.index, 1
br label %position.loop
exit:
ret void
}



; Rotary embedding over the first %rotated channels of a fused QKV row: inside
; each head the channel pairs (i, i + dims/2) below %dims rotate by
; position * base^(-2i/dims). With %reverse the transpose rotation is added
; into %output, which makes the same body the adjoint pass.

; The adjoint twin: the same angles and coefficients, read from a state-typed delta
; and added into a state-typed previous, so nothing on the adjoint side is rounded.

; Hyper-connection stream bodies. A stream row holds %lanes copies of
; %channels channels, lane l at channels [l * channels, (l + 1) * channels).
; Reverse bodies add into their adjoints; every element belongs to one thread.
; Output element %p of the widened batch copies the input channel of its lane.

; Source element %p of the narrow batch sums the adjoints of its lanes in lane order.

; Output element %p of the narrow batch is the gate-weighted mean of its lanes: the sum in lane order times 1 / lanes; without a gate every lane weighs one.
; A pick of lane l + 1 reads lane l alone; pick 0 is the gated mean of the lanes.

; Stream element %p receives gate * dh / lanes, and its gate receives stream * dh / lanes.

; Output element %p of the widened batch is its lane's write gate times the branch output channel.
; A pick of lane l + 1 writes the branch into lane l and zeros every other lane.

; Branch element %p sums gate * adjoint over its lanes in lane order.

; Gate element %p (one per row, lane, and position) sums branch * adjoint over its channels in channel order.

; Channel-group sum. Output element %p of a [rows][groups][length] batch sums the
; %width channels of its group at its position, in channel order.

; Input element %p receives the adjoint of its group at its position.

; Causal depthwise convolution. Output element %p of a [rows][channels][length]
; batch sums %kernel positions of its own channel, tap j reading position
; t - (kernel - 1 - j) * dilation, with positions before the start reading zero.

; One position of a depthwise causal convolution over a buffer that holds only
; its window: a tap behind the window reads the channel's history, the last
; (kernel - 1) * dilation inputs before the window, or zero when %fresh.

; After the first %span positions of a window, %target takes channel %channel's
; history, the last %tail inputs, in place when it is %history itself: from the
; window as far back as it reaches, then from the older history (zero when %fresh).
; One thread walks a channel in order, so each slot reads an older slot first.

; Input element %p receives tap j times the adjoint at position t + (kernel - 1 - j) * dilation while that position exists.

; Tap %p (channel * kernel + j) sums input * adjoint over every row and position in order and writes its gradient.

; log(1 + exp(x)) taken on the negative side so a large x cannot overflow.

; One position of the gated delta rule for one head. The state at %work.base is
; read and written in place: S <- decay * S + write * k' (v - k S), and the
; output o = q S is stored when %store is set. Every sum walks the head in
; ascending order, so the position update never depends on the chunk it sits in.
; One value column of one position of the gated delta rule: the column's
; cells of the state at %work.base are read and written in place, and the
; column's output is stored when %store is set. Columns never read each other.


; Copies one value column of a pair's live state to the kept copy at %at.

; One row, head and value column of the gated delta rule at inference: the
; live state carries across windows, starts at zero at position 0, and walks
; only the window's positions.

; One row and head of the gated delta rule. The sequence walks in chunks of
; %chunk positions and the carried state is committed at every chunk start, so a
; chunk of one commits each decode step. The chunk never reaches the arithmetic.

; One position of the gated delta rule in reverse. %previous indexes the state
; before the position and the state adjoint at %adjoint.base is carried
; backward. The two head vectors at %vector.base hold the readout error and the
; key adjoint weight in that order. The return value is this position's
; contribution to the decay scale gradient.

; One row and head of the gated delta rule in reverse. Each chunk is replayed
; forward from its committed entry state so the state before every position is
; available, then the chunk is walked backward. The decay scale gradient lands
; in this pair's partial for the fold below.

; Decay scale %p sums its per-row partials in row order and writes the gradient.

; Mixture routing bodies. Scores and weights hold %experts values per position,
; expert e of position t at [e * length + t] within the row.
; Position %p keeps its %top highest scores, ties to the lower expert, under a
; softmax over the kept scores, and zero elsewhere. The weights buffer holds
; the selection marks until the last pass overwrites them.
; One expert unnormalized routing score: exp(score - maximum) under a softmax,
; the logistic of the score under a sigmoid.

; The router of one position on one wave: each lane holds the experts
; lane, lane + width, ..., and the wave picks the top scores one at a time by
; a wave maximum that prefers the lower expert on a tie, as the serial scan
; does. The maximum, the total and the written weights follow the serial body.

; The routing weights of one position. The top scores are kept by rank, scored
; by softmax over every expert or by sigmoid, and divided by the kept total when
; the block renormalizes. A plain softmax divides by every expert instead, which
; is the evaluate-all-then-mask reference; a plain sigmoid divides by nothing.

; The routing adjoint of one position. Each score receives its own slope over
; the divisor times its delta less the kept mean; renormalizing confines that to
; the kept experts, while a plain softmax also reaches the experts it dropped.

; Mixture dispatch bodies. A position selects the experts whose routing weight
; is not zero; slot j is the j-th of those in ascending expert order. The gate
; and up tables hold [expert][hidden][channel], the down table holds
; [expert][channel][hidden].
; Expert %p lists the positions routed to it, in ascending position order, as
; (position, slot) pairs after the per-expert counts at the front of %context.

; Output element %p of a gate or up projection reads one row of the slice
; belonging to the (slot + 1)-th selected expert of its position.

; Input element %p of a gate or up projection collects every selected expert's
; column, in ascending expert order.

; Weight element %p of a gate or up table sums over the positions routed to its
; own expert, in the bucket order.

; The bucket of an expert starts after every lower expert's positions.

; Output element %p sums the selected experts' down projections under their
; routing weights, in ascending expert order.

; Hidden element %p of the gated product receives its own expert's column of
; the down table under its routing weight.

; Weight element %p of the down table sums over the positions routed to its own
; expert, in the bucket order.

; Position %p sends each selected expert's down projection back to its own
; routing weight, in ascending expert order.







; Whole-grid inference attention for one query. The ordinary context's two
; statistics planes temporarily hold one packed state float per score; the
; dedicated K/V context keeps the settled history in the cache type.



; True when the query keeps the block that holds this key. Each query owns one
; row of block scores followed by one admission flag per block.

; The indexer planes live in their own arena, the side projection's output: one
; row holds %index.heads query heads of %index.width channels, then one raw key
; plane of %index.width channels, each channel %length positions long. The
; reference caches the raw key plane, pools a block by mean, then applies the
; key norm and rotary at the block position.

; Normalize one indexed key dimension. A trained score uses the deferred key
; scale from the normalization node (the query scales occupy the first
; index.heads*width entries), and receives a raw pooled mean. The unscored path
; returns its cached mean because the key plane was normalized before pooling.

; Rotate one normalized pooled key dimension at its block position. This is the
; same half-width pairing as rope_body, with the block start as position.

; Compatibility wrapper retained for callers that need one transformed
; representative dimension.

; The running sum of indexer keys of one key block, extended by the keys of the
; block that lie in the forward window `begin..end`. A block whose first key
; lies in the window starts from zero; one that began earlier keeps the sum an
; earlier window left, so a decode step adds one key to one block. When
; %block.cached, a block whose last key the window reaches also stores its
; representative, which no later query changes, in %block.cache.

; The representative of query %p's own block in dimension %d, pooled over the
; block's keys up to the query and stored in the query's slot after the
; complete blocks' representatives.

; Block scores and the selection threshold of one query. Every indexer query
; head scores every causal block representative, the heads' scores add, and
; the threshold is the score of the keep-th best, so a query keeps every block
; whose score reaches it.
; Block %block's score for query %p: the sum over indexer heads of the rectified
; dot of the head's query with the block representative, rounded to the model
; type after each head as the whole-row body stores it.

; Block %block is kept for query %p while fewer than %keep blocks score above it,
; an equal score ranking the earlier block first.




; One query of llama.cpp's CPU attention, in its order: the query rounded to
; the cache type, each key's dot in four 16-lane accumulators of fused
; multiply-adds folded by halves, the keys walked in position order under an
; online softmax whose exponentials come from the CPU's libm, the values
; accumulated in the cache type (one fma, rounded, per key), the sum as
; fma(S, ms, vs), and the output the accumulator times one over the sum.









 attributes #0 = { nounwind } attributes #1 = { alwaysinline nounwind } attributes #3 = { noinline nounwind }
; Fully unroll the product loop so each insertelement uses a constant lane index
; and the accumulator vector remains in registers.
!0 = distinct !{!0, !1}
!1 = !{!"llvm.loop.unroll.full"}
; A router wave scans its experts with every load issued at once, so each
; pick waits on one load latency rather than one per expert slot.
!2 = distinct !{!2, !1}
!3 = distinct !{!3, !1}
!4 = distinct !{!4, !1}
!5 = distinct !{!5, !1}







declare float @llvm.copysign.f32(float, float)


define internal float @recipe_model_quantized_q8_0(ptr addrspace(1) %matrix, i64 %row, i64 %column, i64 %columns) #1 {
entry:
%blocks = udiv i64 %columns, 32
%row.base = mul i64 %row, %blocks
%block.local = udiv i64 %column, 32
%block.index = add i64 %row.base, %block.local
%block.offset = mul i64 %block.index, 34
%block = getelementptr inbounds i8, ptr addrspace(1) %matrix, i64 %block.offset
%local = urem i64 %column, 32
%quant.0 = add i64 %local, 2
%quant.1 = getelementptr inbounds i8, ptr addrspace(1) %block, i64 %quant.0
%quant.2 = load i8, ptr addrspace(1) %quant.1, align 1
%quant.3 = zext i8 %quant.2 to i64
%quant.4 = getelementptr inbounds i8, ptr addrspace(1) %block, i64 0
%quant.5 = load half, ptr addrspace(1) %quant.4, align 2
%quant.6 = call float @recipe.state.from.f16(half %quant.5)
%quant.7 = trunc i64 %quant.3 to i8
%quant.8 = sext i8 %quant.7 to i64
%quant.9 = trunc i64 %quant.8 to i32
%quant.10 = call float @recipe.state.from.s32(i32 %quant.9)
%quant.11 = call float @recipe.state.mul(float %quant.10, float %quant.6)
%quant.12 = call float @recipe.model.from.state(float %quant.11)
ret float %quant.12
}
define internal float @recipe.model.decode(ptr addrspace(1) %matrix, i64 %index, i32 %node) #1 {
entry:
switch i32 %node, label %decode.absent [
i32 1, label %decode.n0
]
decode.n0:
%decode.n0.s0.index = sub i64 %index, 0
%decode.n0.s0.matrix = getelementptr i8, ptr addrspace(1) %matrix, i64 0
%decode.n0.s0.value = call float @recipe_model_quantized_q8_0(ptr addrspace(1) %decode.n0.s0.matrix, i64 0, i64 %decode.n0.s0.index, i64 1792)
ret float %decode.n0.s0.value
decode.absent:
unreachable
}

define internal i32 @recipe.model.dot.run.length(i32 %node) #1 {
entry:
switch i32 %node, label %c0 [
i32 1, label %c32
]
c32:
ret i32 32
c0:
ret i32 32
}
define internal i32 @recipe.model.lane.node(i32 %node) #1 {
entry:
switch i32 %node, label %native [
]
native:
ret i32 %node
}
@recipe_knobs = addrspace(1) externally_initialized global i64 0, align 8
define internal i32 @recipe.model.lane.team(i32 %node) #1 {
entry:
%bits = load volatile i64, ptr addrspace(1) @recipe_knobs, align 8
%bound = icmp ne i64 %bits, 0
br i1 %bound, label %read, label %none
read:
%base = inttoptr i64 %bits to ptr addrspace(1)
%owner = call i32 @recipe.model.lane.node(i32 %node)
%slot = getelementptr i32, ptr addrspace(1) %base, i32 %owner
%value = load volatile i32, ptr addrspace(1) %slot, align 4
ret i32 %value
none:
ret i32 0
}
define internal float @recipe_model_run_q8_0(ptr addrspace(1) %matrix, i64 %row, i64 %k, ptr addrspace(3) %x, i32 %stride, i64 %length) #1 {
entry:
%run.row.start = mul i64 %row, %length
%index = add i64 %run.row.start, %k
%run.block = udiv i64 %index, 32
%run.offset = mul i64 %run.block, 34
%run.base = getelementptr inbounds i8, ptr addrspace(1) %matrix, i64 %run.offset
%quant.0 = call float @recipe.state.from.u1(i1 false)
%run.address = ptrtoint ptr addrspace(1) %run.base to i64
%run.place = and i64 %run.address, 3
switch i64 %run.place, label %run.skew0 [ i64 2, label %run.skew2 ]
run.skew0:
%run.aligned0 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 -0
%quant.1 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 0
%quant.2 = load i32, ptr addrspace(1) %quant.1, align 4, !invariant.load !{}
%quant.3 = zext i32 %quant.2 to i64
%quant.4 = lshr i64 %quant.3, 16
%quant.5 = and i64 %quant.4, 255
%quant.6 = shl i64 %quant.5, 0
%quant.7 = or i64 0, %quant.6
%quant.8 = lshr i64 %quant.3, 0
%quant.9 = and i64 %quant.8, 255
%quant.10 = shl i64 %quant.9, 0
%quant.11 = or i64 0, %quant.10
%quant.12 = lshr i64 %quant.3, 8
%quant.13 = and i64 %quant.12, 255
%quant.14 = shl i64 %quant.13, 8
%quant.15 = or i64 %quant.11, %quant.14
%quant.16 = trunc i64 %quant.15 to i16
%quant.17 = bitcast i16 %quant.16 to half
%quant.18 = call float @recipe.state.from.f16(half %quant.17)
%quant.19 = trunc i64 %quant.7 to i8
%quant.20 = sext i8 %quant.19 to i64
%quant.21 = trunc i64 %quant.20 to i32
%quant.22 = call float @recipe.state.from.s32(i32 %quant.21)
%quant.23 = call float @recipe.state.mul(float %quant.22, float %quant.18)
%quant.24 = call float @recipe.model.from.state(float %quant.23)
%quant.25 = call float @recipe.decode(float %quant.24)
%quant.26 = mul i32 %stride, 0
%quant.27 = getelementptr float, ptr addrspace(3) %x, i32 %quant.26
%quant.28 = load float, ptr addrspace(3) %quant.27
%quant.29 = call float @recipe.decode(float %quant.28)
%quant.30 = call float @recipe.state.madd(float %quant.0, float %quant.25, float %quant.29)
%quant.31 = lshr i64 %quant.3, 24
%quant.32 = and i64 %quant.31, 255
%quant.33 = shl i64 %quant.32, 0
%quant.34 = or i64 0, %quant.33
%quant.35 = lshr i64 %quant.3, 0
%quant.36 = and i64 %quant.35, 255
%quant.37 = shl i64 %quant.36, 0
%quant.38 = or i64 0, %quant.37
%quant.39 = lshr i64 %quant.3, 8
%quant.40 = and i64 %quant.39, 255
%quant.41 = shl i64 %quant.40, 8
%quant.42 = or i64 %quant.38, %quant.41
%quant.43 = trunc i64 %quant.42 to i16
%quant.44 = bitcast i16 %quant.43 to half
%quant.45 = call float @recipe.state.from.f16(half %quant.44)
%quant.46 = trunc i64 %quant.34 to i8
%quant.47 = sext i8 %quant.46 to i64
%quant.48 = trunc i64 %quant.47 to i32
%quant.49 = call float @recipe.state.from.s32(i32 %quant.48)
%quant.50 = call float @recipe.state.mul(float %quant.49, float %quant.45)
%quant.51 = call float @recipe.model.from.state(float %quant.50)
%quant.52 = call float @recipe.decode(float %quant.51)
%quant.53 = mul i32 %stride, 1
%quant.54 = getelementptr float, ptr addrspace(3) %x, i32 %quant.53
%quant.55 = load float, ptr addrspace(3) %quant.54
%quant.56 = call float @recipe.decode(float %quant.55)
%quant.57 = call float @recipe.state.madd(float %quant.30, float %quant.52, float %quant.56)
%quant.58 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 4
%quant.59 = load i32, ptr addrspace(1) %quant.58, align 4, !invariant.load !{}
%quant.60 = zext i32 %quant.59 to i64
%quant.61 = lshr i64 %quant.60, 0
%quant.62 = and i64 %quant.61, 255
%quant.63 = shl i64 %quant.62, 0
%quant.64 = or i64 0, %quant.63
%quant.65 = lshr i64 %quant.3, 0
%quant.66 = and i64 %quant.65, 255
%quant.67 = shl i64 %quant.66, 0
%quant.68 = or i64 0, %quant.67
%quant.69 = lshr i64 %quant.3, 8
%quant.70 = and i64 %quant.69, 255
%quant.71 = shl i64 %quant.70, 8
%quant.72 = or i64 %quant.68, %quant.71
%quant.73 = trunc i64 %quant.72 to i16
%quant.74 = bitcast i16 %quant.73 to half
%quant.75 = call float @recipe.state.from.f16(half %quant.74)
%quant.76 = trunc i64 %quant.64 to i8
%quant.77 = sext i8 %quant.76 to i64
%quant.78 = trunc i64 %quant.77 to i32
%quant.79 = call float @recipe.state.from.s32(i32 %quant.78)
%quant.80 = call float @recipe.state.mul(float %quant.79, float %quant.75)
%quant.81 = call float @recipe.model.from.state(float %quant.80)
%quant.82 = call float @recipe.decode(float %quant.81)
%quant.83 = mul i32 %stride, 2
%quant.84 = getelementptr float, ptr addrspace(3) %x, i32 %quant.83
%quant.85 = load float, ptr addrspace(3) %quant.84
%quant.86 = call float @recipe.decode(float %quant.85)
%quant.87 = call float @recipe.state.madd(float %quant.57, float %quant.82, float %quant.86)
%quant.88 = lshr i64 %quant.60, 8
%quant.89 = and i64 %quant.88, 255
%quant.90 = shl i64 %quant.89, 0
%quant.91 = or i64 0, %quant.90
%quant.92 = lshr i64 %quant.3, 0
%quant.93 = and i64 %quant.92, 255
%quant.94 = shl i64 %quant.93, 0
%quant.95 = or i64 0, %quant.94
%quant.96 = lshr i64 %quant.3, 8
%quant.97 = and i64 %quant.96, 255
%quant.98 = shl i64 %quant.97, 8
%quant.99 = or i64 %quant.95, %quant.98
%quant.100 = trunc i64 %quant.99 to i16
%quant.101 = bitcast i16 %quant.100 to half
%quant.102 = call float @recipe.state.from.f16(half %quant.101)
%quant.103 = trunc i64 %quant.91 to i8
%quant.104 = sext i8 %quant.103 to i64
%quant.105 = trunc i64 %quant.104 to i32
%quant.106 = call float @recipe.state.from.s32(i32 %quant.105)
%quant.107 = call float @recipe.state.mul(float %quant.106, float %quant.102)
%quant.108 = call float @recipe.model.from.state(float %quant.107)
%quant.109 = call float @recipe.decode(float %quant.108)
%quant.110 = mul i32 %stride, 3
%quant.111 = getelementptr float, ptr addrspace(3) %x, i32 %quant.110
%quant.112 = load float, ptr addrspace(3) %quant.111
%quant.113 = call float @recipe.decode(float %quant.112)
%quant.114 = call float @recipe.state.madd(float %quant.87, float %quant.109, float %quant.113)
%quant.115 = lshr i64 %quant.60, 16
%quant.116 = and i64 %quant.115, 255
%quant.117 = shl i64 %quant.116, 0
%quant.118 = or i64 0, %quant.117
%quant.119 = lshr i64 %quant.3, 0
%quant.120 = and i64 %quant.119, 255
%quant.121 = shl i64 %quant.120, 0
%quant.122 = or i64 0, %quant.121
%quant.123 = lshr i64 %quant.3, 8
%quant.124 = and i64 %quant.123, 255
%quant.125 = shl i64 %quant.124, 8
%quant.126 = or i64 %quant.122, %quant.125
%quant.127 = trunc i64 %quant.126 to i16
%quant.128 = bitcast i16 %quant.127 to half
%quant.129 = call float @recipe.state.from.f16(half %quant.128)
%quant.130 = trunc i64 %quant.118 to i8
%quant.131 = sext i8 %quant.130 to i64
%quant.132 = trunc i64 %quant.131 to i32
%quant.133 = call float @recipe.state.from.s32(i32 %quant.132)
%quant.134 = call float @recipe.state.mul(float %quant.133, float %quant.129)
%quant.135 = call float @recipe.model.from.state(float %quant.134)
%quant.136 = call float @recipe.decode(float %quant.135)
%quant.137 = mul i32 %stride, 4
%quant.138 = getelementptr float, ptr addrspace(3) %x, i32 %quant.137
%quant.139 = load float, ptr addrspace(3) %quant.138
%quant.140 = call float @recipe.decode(float %quant.139)
%quant.141 = call float @recipe.state.madd(float %quant.114, float %quant.136, float %quant.140)
%quant.142 = lshr i64 %quant.60, 24
%quant.143 = and i64 %quant.142, 255
%quant.144 = shl i64 %quant.143, 0
%quant.145 = or i64 0, %quant.144
%quant.146 = lshr i64 %quant.3, 0
%quant.147 = and i64 %quant.146, 255
%quant.148 = shl i64 %quant.147, 0
%quant.149 = or i64 0, %quant.148
%quant.150 = lshr i64 %quant.3, 8
%quant.151 = and i64 %quant.150, 255
%quant.152 = shl i64 %quant.151, 8
%quant.153 = or i64 %quant.149, %quant.152
%quant.154 = trunc i64 %quant.153 to i16
%quant.155 = bitcast i16 %quant.154 to half
%quant.156 = call float @recipe.state.from.f16(half %quant.155)
%quant.157 = trunc i64 %quant.145 to i8
%quant.158 = sext i8 %quant.157 to i64
%quant.159 = trunc i64 %quant.158 to i32
%quant.160 = call float @recipe.state.from.s32(i32 %quant.159)
%quant.161 = call float @recipe.state.mul(float %quant.160, float %quant.156)
%quant.162 = call float @recipe.model.from.state(float %quant.161)
%quant.163 = call float @recipe.decode(float %quant.162)
%quant.164 = mul i32 %stride, 5
%quant.165 = getelementptr float, ptr addrspace(3) %x, i32 %quant.164
%quant.166 = load float, ptr addrspace(3) %quant.165
%quant.167 = call float @recipe.decode(float %quant.166)
%quant.168 = call float @recipe.state.madd(float %quant.141, float %quant.163, float %quant.167)
%quant.169 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 8
%quant.170 = load i32, ptr addrspace(1) %quant.169, align 4, !invariant.load !{}
%quant.171 = zext i32 %quant.170 to i64
%quant.172 = lshr i64 %quant.171, 0
%quant.173 = and i64 %quant.172, 255
%quant.174 = shl i64 %quant.173, 0
%quant.175 = or i64 0, %quant.174
%quant.176 = lshr i64 %quant.3, 0
%quant.177 = and i64 %quant.176, 255
%quant.178 = shl i64 %quant.177, 0
%quant.179 = or i64 0, %quant.178
%quant.180 = lshr i64 %quant.3, 8
%quant.181 = and i64 %quant.180, 255
%quant.182 = shl i64 %quant.181, 8
%quant.183 = or i64 %quant.179, %quant.182
%quant.184 = trunc i64 %quant.183 to i16
%quant.185 = bitcast i16 %quant.184 to half
%quant.186 = call float @recipe.state.from.f16(half %quant.185)
%quant.187 = trunc i64 %quant.175 to i8
%quant.188 = sext i8 %quant.187 to i64
%quant.189 = trunc i64 %quant.188 to i32
%quant.190 = call float @recipe.state.from.s32(i32 %quant.189)
%quant.191 = call float @recipe.state.mul(float %quant.190, float %quant.186)
%quant.192 = call float @recipe.model.from.state(float %quant.191)
%quant.193 = call float @recipe.decode(float %quant.192)
%quant.194 = mul i32 %stride, 6
%quant.195 = getelementptr float, ptr addrspace(3) %x, i32 %quant.194
%quant.196 = load float, ptr addrspace(3) %quant.195
%quant.197 = call float @recipe.decode(float %quant.196)
%quant.198 = call float @recipe.state.madd(float %quant.168, float %quant.193, float %quant.197)
%quant.199 = lshr i64 %quant.171, 8
%quant.200 = and i64 %quant.199, 255
%quant.201 = shl i64 %quant.200, 0
%quant.202 = or i64 0, %quant.201
%quant.203 = lshr i64 %quant.3, 0
%quant.204 = and i64 %quant.203, 255
%quant.205 = shl i64 %quant.204, 0
%quant.206 = or i64 0, %quant.205
%quant.207 = lshr i64 %quant.3, 8
%quant.208 = and i64 %quant.207, 255
%quant.209 = shl i64 %quant.208, 8
%quant.210 = or i64 %quant.206, %quant.209
%quant.211 = trunc i64 %quant.210 to i16
%quant.212 = bitcast i16 %quant.211 to half
%quant.213 = call float @recipe.state.from.f16(half %quant.212)
%quant.214 = trunc i64 %quant.202 to i8
%quant.215 = sext i8 %quant.214 to i64
%quant.216 = trunc i64 %quant.215 to i32
%quant.217 = call float @recipe.state.from.s32(i32 %quant.216)
%quant.218 = call float @recipe.state.mul(float %quant.217, float %quant.213)
%quant.219 = call float @recipe.model.from.state(float %quant.218)
%quant.220 = call float @recipe.decode(float %quant.219)
%quant.221 = mul i32 %stride, 7
%quant.222 = getelementptr float, ptr addrspace(3) %x, i32 %quant.221
%quant.223 = load float, ptr addrspace(3) %quant.222
%quant.224 = call float @recipe.decode(float %quant.223)
%quant.225 = call float @recipe.state.madd(float %quant.198, float %quant.220, float %quant.224)
%quant.226 = lshr i64 %quant.171, 16
%quant.227 = and i64 %quant.226, 255
%quant.228 = shl i64 %quant.227, 0
%quant.229 = or i64 0, %quant.228
%quant.230 = lshr i64 %quant.3, 0
%quant.231 = and i64 %quant.230, 255
%quant.232 = shl i64 %quant.231, 0
%quant.233 = or i64 0, %quant.232
%quant.234 = lshr i64 %quant.3, 8
%quant.235 = and i64 %quant.234, 255
%quant.236 = shl i64 %quant.235, 8
%quant.237 = or i64 %quant.233, %quant.236
%quant.238 = trunc i64 %quant.237 to i16
%quant.239 = bitcast i16 %quant.238 to half
%quant.240 = call float @recipe.state.from.f16(half %quant.239)
%quant.241 = trunc i64 %quant.229 to i8
%quant.242 = sext i8 %quant.241 to i64
%quant.243 = trunc i64 %quant.242 to i32
%quant.244 = call float @recipe.state.from.s32(i32 %quant.243)
%quant.245 = call float @recipe.state.mul(float %quant.244, float %quant.240)
%quant.246 = call float @recipe.model.from.state(float %quant.245)
%quant.247 = call float @recipe.decode(float %quant.246)
%quant.248 = mul i32 %stride, 8
%quant.249 = getelementptr float, ptr addrspace(3) %x, i32 %quant.248
%quant.250 = load float, ptr addrspace(3) %quant.249
%quant.251 = call float @recipe.decode(float %quant.250)
%quant.252 = call float @recipe.state.madd(float %quant.225, float %quant.247, float %quant.251)
%quant.253 = lshr i64 %quant.171, 24
%quant.254 = and i64 %quant.253, 255
%quant.255 = shl i64 %quant.254, 0
%quant.256 = or i64 0, %quant.255
%quant.257 = lshr i64 %quant.3, 0
%quant.258 = and i64 %quant.257, 255
%quant.259 = shl i64 %quant.258, 0
%quant.260 = or i64 0, %quant.259
%quant.261 = lshr i64 %quant.3, 8
%quant.262 = and i64 %quant.261, 255
%quant.263 = shl i64 %quant.262, 8
%quant.264 = or i64 %quant.260, %quant.263
%quant.265 = trunc i64 %quant.264 to i16
%quant.266 = bitcast i16 %quant.265 to half
%quant.267 = call float @recipe.state.from.f16(half %quant.266)
%quant.268 = trunc i64 %quant.256 to i8
%quant.269 = sext i8 %quant.268 to i64
%quant.270 = trunc i64 %quant.269 to i32
%quant.271 = call float @recipe.state.from.s32(i32 %quant.270)
%quant.272 = call float @recipe.state.mul(float %quant.271, float %quant.267)
%quant.273 = call float @recipe.model.from.state(float %quant.272)
%quant.274 = call float @recipe.decode(float %quant.273)
%quant.275 = mul i32 %stride, 9
%quant.276 = getelementptr float, ptr addrspace(3) %x, i32 %quant.275
%quant.277 = load float, ptr addrspace(3) %quant.276
%quant.278 = call float @recipe.decode(float %quant.277)
%quant.279 = call float @recipe.state.madd(float %quant.252, float %quant.274, float %quant.278)
%quant.280 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 12
%quant.281 = load i32, ptr addrspace(1) %quant.280, align 4, !invariant.load !{}
%quant.282 = zext i32 %quant.281 to i64
%quant.283 = lshr i64 %quant.282, 0
%quant.284 = and i64 %quant.283, 255
%quant.285 = shl i64 %quant.284, 0
%quant.286 = or i64 0, %quant.285
%quant.287 = lshr i64 %quant.3, 0
%quant.288 = and i64 %quant.287, 255
%quant.289 = shl i64 %quant.288, 0
%quant.290 = or i64 0, %quant.289
%quant.291 = lshr i64 %quant.3, 8
%quant.292 = and i64 %quant.291, 255
%quant.293 = shl i64 %quant.292, 8
%quant.294 = or i64 %quant.290, %quant.293
%quant.295 = trunc i64 %quant.294 to i16
%quant.296 = bitcast i16 %quant.295 to half
%quant.297 = call float @recipe.state.from.f16(half %quant.296)
%quant.298 = trunc i64 %quant.286 to i8
%quant.299 = sext i8 %quant.298 to i64
%quant.300 = trunc i64 %quant.299 to i32
%quant.301 = call float @recipe.state.from.s32(i32 %quant.300)
%quant.302 = call float @recipe.state.mul(float %quant.301, float %quant.297)
%quant.303 = call float @recipe.model.from.state(float %quant.302)
%quant.304 = call float @recipe.decode(float %quant.303)
%quant.305 = mul i32 %stride, 10
%quant.306 = getelementptr float, ptr addrspace(3) %x, i32 %quant.305
%quant.307 = load float, ptr addrspace(3) %quant.306
%quant.308 = call float @recipe.decode(float %quant.307)
%quant.309 = call float @recipe.state.madd(float %quant.279, float %quant.304, float %quant.308)
%quant.310 = lshr i64 %quant.282, 8
%quant.311 = and i64 %quant.310, 255
%quant.312 = shl i64 %quant.311, 0
%quant.313 = or i64 0, %quant.312
%quant.314 = lshr i64 %quant.3, 0
%quant.315 = and i64 %quant.314, 255
%quant.316 = shl i64 %quant.315, 0
%quant.317 = or i64 0, %quant.316
%quant.318 = lshr i64 %quant.3, 8
%quant.319 = and i64 %quant.318, 255
%quant.320 = shl i64 %quant.319, 8
%quant.321 = or i64 %quant.317, %quant.320
%quant.322 = trunc i64 %quant.321 to i16
%quant.323 = bitcast i16 %quant.322 to half
%quant.324 = call float @recipe.state.from.f16(half %quant.323)
%quant.325 = trunc i64 %quant.313 to i8
%quant.326 = sext i8 %quant.325 to i64
%quant.327 = trunc i64 %quant.326 to i32
%quant.328 = call float @recipe.state.from.s32(i32 %quant.327)
%quant.329 = call float @recipe.state.mul(float %quant.328, float %quant.324)
%quant.330 = call float @recipe.model.from.state(float %quant.329)
%quant.331 = call float @recipe.decode(float %quant.330)
%quant.332 = mul i32 %stride, 11
%quant.333 = getelementptr float, ptr addrspace(3) %x, i32 %quant.332
%quant.334 = load float, ptr addrspace(3) %quant.333
%quant.335 = call float @recipe.decode(float %quant.334)
%quant.336 = call float @recipe.state.madd(float %quant.309, float %quant.331, float %quant.335)
%quant.337 = lshr i64 %quant.282, 16
%quant.338 = and i64 %quant.337, 255
%quant.339 = shl i64 %quant.338, 0
%quant.340 = or i64 0, %quant.339
%quant.341 = lshr i64 %quant.3, 0
%quant.342 = and i64 %quant.341, 255
%quant.343 = shl i64 %quant.342, 0
%quant.344 = or i64 0, %quant.343
%quant.345 = lshr i64 %quant.3, 8
%quant.346 = and i64 %quant.345, 255
%quant.347 = shl i64 %quant.346, 8
%quant.348 = or i64 %quant.344, %quant.347
%quant.349 = trunc i64 %quant.348 to i16
%quant.350 = bitcast i16 %quant.349 to half
%quant.351 = call float @recipe.state.from.f16(half %quant.350)
%quant.352 = trunc i64 %quant.340 to i8
%quant.353 = sext i8 %quant.352 to i64
%quant.354 = trunc i64 %quant.353 to i32
%quant.355 = call float @recipe.state.from.s32(i32 %quant.354)
%quant.356 = call float @recipe.state.mul(float %quant.355, float %quant.351)
%quant.357 = call float @recipe.model.from.state(float %quant.356)
%quant.358 = call float @recipe.decode(float %quant.357)
%quant.359 = mul i32 %stride, 12
%quant.360 = getelementptr float, ptr addrspace(3) %x, i32 %quant.359
%quant.361 = load float, ptr addrspace(3) %quant.360
%quant.362 = call float @recipe.decode(float %quant.361)
%quant.363 = call float @recipe.state.madd(float %quant.336, float %quant.358, float %quant.362)
%quant.364 = lshr i64 %quant.282, 24
%quant.365 = and i64 %quant.364, 255
%quant.366 = shl i64 %quant.365, 0
%quant.367 = or i64 0, %quant.366
%quant.368 = lshr i64 %quant.3, 0
%quant.369 = and i64 %quant.368, 255
%quant.370 = shl i64 %quant.369, 0
%quant.371 = or i64 0, %quant.370
%quant.372 = lshr i64 %quant.3, 8
%quant.373 = and i64 %quant.372, 255
%quant.374 = shl i64 %quant.373, 8
%quant.375 = or i64 %quant.371, %quant.374
%quant.376 = trunc i64 %quant.375 to i16
%quant.377 = bitcast i16 %quant.376 to half
%quant.378 = call float @recipe.state.from.f16(half %quant.377)
%quant.379 = trunc i64 %quant.367 to i8
%quant.380 = sext i8 %quant.379 to i64
%quant.381 = trunc i64 %quant.380 to i32
%quant.382 = call float @recipe.state.from.s32(i32 %quant.381)
%quant.383 = call float @recipe.state.mul(float %quant.382, float %quant.378)
%quant.384 = call float @recipe.model.from.state(float %quant.383)
%quant.385 = call float @recipe.decode(float %quant.384)
%quant.386 = mul i32 %stride, 13
%quant.387 = getelementptr float, ptr addrspace(3) %x, i32 %quant.386
%quant.388 = load float, ptr addrspace(3) %quant.387
%quant.389 = call float @recipe.decode(float %quant.388)
%quant.390 = call float @recipe.state.madd(float %quant.363, float %quant.385, float %quant.389)
%quant.391 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 16
%quant.392 = load i32, ptr addrspace(1) %quant.391, align 4, !invariant.load !{}
%quant.393 = zext i32 %quant.392 to i64
%quant.394 = lshr i64 %quant.393, 0
%quant.395 = and i64 %quant.394, 255
%quant.396 = shl i64 %quant.395, 0
%quant.397 = or i64 0, %quant.396
%quant.398 = lshr i64 %quant.3, 0
%quant.399 = and i64 %quant.398, 255
%quant.400 = shl i64 %quant.399, 0
%quant.401 = or i64 0, %quant.400
%quant.402 = lshr i64 %quant.3, 8
%quant.403 = and i64 %quant.402, 255
%quant.404 = shl i64 %quant.403, 8
%quant.405 = or i64 %quant.401, %quant.404
%quant.406 = trunc i64 %quant.405 to i16
%quant.407 = bitcast i16 %quant.406 to half
%quant.408 = call float @recipe.state.from.f16(half %quant.407)
%quant.409 = trunc i64 %quant.397 to i8
%quant.410 = sext i8 %quant.409 to i64
%quant.411 = trunc i64 %quant.410 to i32
%quant.412 = call float @recipe.state.from.s32(i32 %quant.411)
%quant.413 = call float @recipe.state.mul(float %quant.412, float %quant.408)
%quant.414 = call float @recipe.model.from.state(float %quant.413)
%quant.415 = call float @recipe.decode(float %quant.414)
%quant.416 = mul i32 %stride, 14
%quant.417 = getelementptr float, ptr addrspace(3) %x, i32 %quant.416
%quant.418 = load float, ptr addrspace(3) %quant.417
%quant.419 = call float @recipe.decode(float %quant.418)
%quant.420 = call float @recipe.state.madd(float %quant.390, float %quant.415, float %quant.419)
%quant.421 = lshr i64 %quant.393, 8
%quant.422 = and i64 %quant.421, 255
%quant.423 = shl i64 %quant.422, 0
%quant.424 = or i64 0, %quant.423
%quant.425 = lshr i64 %quant.3, 0
%quant.426 = and i64 %quant.425, 255
%quant.427 = shl i64 %quant.426, 0
%quant.428 = or i64 0, %quant.427
%quant.429 = lshr i64 %quant.3, 8
%quant.430 = and i64 %quant.429, 255
%quant.431 = shl i64 %quant.430, 8
%quant.432 = or i64 %quant.428, %quant.431
%quant.433 = trunc i64 %quant.432 to i16
%quant.434 = bitcast i16 %quant.433 to half
%quant.435 = call float @recipe.state.from.f16(half %quant.434)
%quant.436 = trunc i64 %quant.424 to i8
%quant.437 = sext i8 %quant.436 to i64
%quant.438 = trunc i64 %quant.437 to i32
%quant.439 = call float @recipe.state.from.s32(i32 %quant.438)
%quant.440 = call float @recipe.state.mul(float %quant.439, float %quant.435)
%quant.441 = call float @recipe.model.from.state(float %quant.440)
%quant.442 = call float @recipe.decode(float %quant.441)
%quant.443 = mul i32 %stride, 15
%quant.444 = getelementptr float, ptr addrspace(3) %x, i32 %quant.443
%quant.445 = load float, ptr addrspace(3) %quant.444
%quant.446 = call float @recipe.decode(float %quant.445)
%quant.447 = call float @recipe.state.madd(float %quant.420, float %quant.442, float %quant.446)
%quant.448 = lshr i64 %quant.393, 16
%quant.449 = and i64 %quant.448, 255
%quant.450 = shl i64 %quant.449, 0
%quant.451 = or i64 0, %quant.450
%quant.452 = lshr i64 %quant.3, 0
%quant.453 = and i64 %quant.452, 255
%quant.454 = shl i64 %quant.453, 0
%quant.455 = or i64 0, %quant.454
%quant.456 = lshr i64 %quant.3, 8
%quant.457 = and i64 %quant.456, 255
%quant.458 = shl i64 %quant.457, 8
%quant.459 = or i64 %quant.455, %quant.458
%quant.460 = trunc i64 %quant.459 to i16
%quant.461 = bitcast i16 %quant.460 to half
%quant.462 = call float @recipe.state.from.f16(half %quant.461)
%quant.463 = trunc i64 %quant.451 to i8
%quant.464 = sext i8 %quant.463 to i64
%quant.465 = trunc i64 %quant.464 to i32
%quant.466 = call float @recipe.state.from.s32(i32 %quant.465)
%quant.467 = call float @recipe.state.mul(float %quant.466, float %quant.462)
%quant.468 = call float @recipe.model.from.state(float %quant.467)
%quant.469 = call float @recipe.decode(float %quant.468)
%quant.470 = mul i32 %stride, 16
%quant.471 = getelementptr float, ptr addrspace(3) %x, i32 %quant.470
%quant.472 = load float, ptr addrspace(3) %quant.471
%quant.473 = call float @recipe.decode(float %quant.472)
%quant.474 = call float @recipe.state.madd(float %quant.447, float %quant.469, float %quant.473)
%quant.475 = lshr i64 %quant.393, 24
%quant.476 = and i64 %quant.475, 255
%quant.477 = shl i64 %quant.476, 0
%quant.478 = or i64 0, %quant.477
%quant.479 = lshr i64 %quant.3, 0
%quant.480 = and i64 %quant.479, 255
%quant.481 = shl i64 %quant.480, 0
%quant.482 = or i64 0, %quant.481
%quant.483 = lshr i64 %quant.3, 8
%quant.484 = and i64 %quant.483, 255
%quant.485 = shl i64 %quant.484, 8
%quant.486 = or i64 %quant.482, %quant.485
%quant.487 = trunc i64 %quant.486 to i16
%quant.488 = bitcast i16 %quant.487 to half
%quant.489 = call float @recipe.state.from.f16(half %quant.488)
%quant.490 = trunc i64 %quant.478 to i8
%quant.491 = sext i8 %quant.490 to i64
%quant.492 = trunc i64 %quant.491 to i32
%quant.493 = call float @recipe.state.from.s32(i32 %quant.492)
%quant.494 = call float @recipe.state.mul(float %quant.493, float %quant.489)
%quant.495 = call float @recipe.model.from.state(float %quant.494)
%quant.496 = call float @recipe.decode(float %quant.495)
%quant.497 = mul i32 %stride, 17
%quant.498 = getelementptr float, ptr addrspace(3) %x, i32 %quant.497
%quant.499 = load float, ptr addrspace(3) %quant.498
%quant.500 = call float @recipe.decode(float %quant.499)
%quant.501 = call float @recipe.state.madd(float %quant.474, float %quant.496, float %quant.500)
%quant.502 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 20
%quant.503 = load i32, ptr addrspace(1) %quant.502, align 4, !invariant.load !{}
%quant.504 = zext i32 %quant.503 to i64
%quant.505 = lshr i64 %quant.504, 0
%quant.506 = and i64 %quant.505, 255
%quant.507 = shl i64 %quant.506, 0
%quant.508 = or i64 0, %quant.507
%quant.509 = lshr i64 %quant.3, 0
%quant.510 = and i64 %quant.509, 255
%quant.511 = shl i64 %quant.510, 0
%quant.512 = or i64 0, %quant.511
%quant.513 = lshr i64 %quant.3, 8
%quant.514 = and i64 %quant.513, 255
%quant.515 = shl i64 %quant.514, 8
%quant.516 = or i64 %quant.512, %quant.515
%quant.517 = trunc i64 %quant.516 to i16
%quant.518 = bitcast i16 %quant.517 to half
%quant.519 = call float @recipe.state.from.f16(half %quant.518)
%quant.520 = trunc i64 %quant.508 to i8
%quant.521 = sext i8 %quant.520 to i64
%quant.522 = trunc i64 %quant.521 to i32
%quant.523 = call float @recipe.state.from.s32(i32 %quant.522)
%quant.524 = call float @recipe.state.mul(float %quant.523, float %quant.519)
%quant.525 = call float @recipe.model.from.state(float %quant.524)
%quant.526 = call float @recipe.decode(float %quant.525)
%quant.527 = mul i32 %stride, 18
%quant.528 = getelementptr float, ptr addrspace(3) %x, i32 %quant.527
%quant.529 = load float, ptr addrspace(3) %quant.528
%quant.530 = call float @recipe.decode(float %quant.529)
%quant.531 = call float @recipe.state.madd(float %quant.501, float %quant.526, float %quant.530)
%quant.532 = lshr i64 %quant.504, 8
%quant.533 = and i64 %quant.532, 255
%quant.534 = shl i64 %quant.533, 0
%quant.535 = or i64 0, %quant.534
%quant.536 = lshr i64 %quant.3, 0
%quant.537 = and i64 %quant.536, 255
%quant.538 = shl i64 %quant.537, 0
%quant.539 = or i64 0, %quant.538
%quant.540 = lshr i64 %quant.3, 8
%quant.541 = and i64 %quant.540, 255
%quant.542 = shl i64 %quant.541, 8
%quant.543 = or i64 %quant.539, %quant.542
%quant.544 = trunc i64 %quant.543 to i16
%quant.545 = bitcast i16 %quant.544 to half
%quant.546 = call float @recipe.state.from.f16(half %quant.545)
%quant.547 = trunc i64 %quant.535 to i8
%quant.548 = sext i8 %quant.547 to i64
%quant.549 = trunc i64 %quant.548 to i32
%quant.550 = call float @recipe.state.from.s32(i32 %quant.549)
%quant.551 = call float @recipe.state.mul(float %quant.550, float %quant.546)
%quant.552 = call float @recipe.model.from.state(float %quant.551)
%quant.553 = call float @recipe.decode(float %quant.552)
%quant.554 = mul i32 %stride, 19
%quant.555 = getelementptr float, ptr addrspace(3) %x, i32 %quant.554
%quant.556 = load float, ptr addrspace(3) %quant.555
%quant.557 = call float @recipe.decode(float %quant.556)
%quant.558 = call float @recipe.state.madd(float %quant.531, float %quant.553, float %quant.557)
%quant.559 = lshr i64 %quant.504, 16
%quant.560 = and i64 %quant.559, 255
%quant.561 = shl i64 %quant.560, 0
%quant.562 = or i64 0, %quant.561
%quant.563 = lshr i64 %quant.3, 0
%quant.564 = and i64 %quant.563, 255
%quant.565 = shl i64 %quant.564, 0
%quant.566 = or i64 0, %quant.565
%quant.567 = lshr i64 %quant.3, 8
%quant.568 = and i64 %quant.567, 255
%quant.569 = shl i64 %quant.568, 8
%quant.570 = or i64 %quant.566, %quant.569
%quant.571 = trunc i64 %quant.570 to i16
%quant.572 = bitcast i16 %quant.571 to half
%quant.573 = call float @recipe.state.from.f16(half %quant.572)
%quant.574 = trunc i64 %quant.562 to i8
%quant.575 = sext i8 %quant.574 to i64
%quant.576 = trunc i64 %quant.575 to i32
%quant.577 = call float @recipe.state.from.s32(i32 %quant.576)
%quant.578 = call float @recipe.state.mul(float %quant.577, float %quant.573)
%quant.579 = call float @recipe.model.from.state(float %quant.578)
%quant.580 = call float @recipe.decode(float %quant.579)
%quant.581 = mul i32 %stride, 20
%quant.582 = getelementptr float, ptr addrspace(3) %x, i32 %quant.581
%quant.583 = load float, ptr addrspace(3) %quant.582
%quant.584 = call float @recipe.decode(float %quant.583)
%quant.585 = call float @recipe.state.madd(float %quant.558, float %quant.580, float %quant.584)
%quant.586 = lshr i64 %quant.504, 24
%quant.587 = and i64 %quant.586, 255
%quant.588 = shl i64 %quant.587, 0
%quant.589 = or i64 0, %quant.588
%quant.590 = lshr i64 %quant.3, 0
%quant.591 = and i64 %quant.590, 255
%quant.592 = shl i64 %quant.591, 0
%quant.593 = or i64 0, %quant.592
%quant.594 = lshr i64 %quant.3, 8
%quant.595 = and i64 %quant.594, 255
%quant.596 = shl i64 %quant.595, 8
%quant.597 = or i64 %quant.593, %quant.596
%quant.598 = trunc i64 %quant.597 to i16
%quant.599 = bitcast i16 %quant.598 to half
%quant.600 = call float @recipe.state.from.f16(half %quant.599)
%quant.601 = trunc i64 %quant.589 to i8
%quant.602 = sext i8 %quant.601 to i64
%quant.603 = trunc i64 %quant.602 to i32
%quant.604 = call float @recipe.state.from.s32(i32 %quant.603)
%quant.605 = call float @recipe.state.mul(float %quant.604, float %quant.600)
%quant.606 = call float @recipe.model.from.state(float %quant.605)
%quant.607 = call float @recipe.decode(float %quant.606)
%quant.608 = mul i32 %stride, 21
%quant.609 = getelementptr float, ptr addrspace(3) %x, i32 %quant.608
%quant.610 = load float, ptr addrspace(3) %quant.609
%quant.611 = call float @recipe.decode(float %quant.610)
%quant.612 = call float @recipe.state.madd(float %quant.585, float %quant.607, float %quant.611)
%quant.613 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 24
%quant.614 = load i32, ptr addrspace(1) %quant.613, align 4, !invariant.load !{}
%quant.615 = zext i32 %quant.614 to i64
%quant.616 = lshr i64 %quant.615, 0
%quant.617 = and i64 %quant.616, 255
%quant.618 = shl i64 %quant.617, 0
%quant.619 = or i64 0, %quant.618
%quant.620 = lshr i64 %quant.3, 0
%quant.621 = and i64 %quant.620, 255
%quant.622 = shl i64 %quant.621, 0
%quant.623 = or i64 0, %quant.622
%quant.624 = lshr i64 %quant.3, 8
%quant.625 = and i64 %quant.624, 255
%quant.626 = shl i64 %quant.625, 8
%quant.627 = or i64 %quant.623, %quant.626
%quant.628 = trunc i64 %quant.627 to i16
%quant.629 = bitcast i16 %quant.628 to half
%quant.630 = call float @recipe.state.from.f16(half %quant.629)
%quant.631 = trunc i64 %quant.619 to i8
%quant.632 = sext i8 %quant.631 to i64
%quant.633 = trunc i64 %quant.632 to i32
%quant.634 = call float @recipe.state.from.s32(i32 %quant.633)
%quant.635 = call float @recipe.state.mul(float %quant.634, float %quant.630)
%quant.636 = call float @recipe.model.from.state(float %quant.635)
%quant.637 = call float @recipe.decode(float %quant.636)
%quant.638 = mul i32 %stride, 22
%quant.639 = getelementptr float, ptr addrspace(3) %x, i32 %quant.638
%quant.640 = load float, ptr addrspace(3) %quant.639
%quant.641 = call float @recipe.decode(float %quant.640)
%quant.642 = call float @recipe.state.madd(float %quant.612, float %quant.637, float %quant.641)
%quant.643 = lshr i64 %quant.615, 8
%quant.644 = and i64 %quant.643, 255
%quant.645 = shl i64 %quant.644, 0
%quant.646 = or i64 0, %quant.645
%quant.647 = lshr i64 %quant.3, 0
%quant.648 = and i64 %quant.647, 255
%quant.649 = shl i64 %quant.648, 0
%quant.650 = or i64 0, %quant.649
%quant.651 = lshr i64 %quant.3, 8
%quant.652 = and i64 %quant.651, 255
%quant.653 = shl i64 %quant.652, 8
%quant.654 = or i64 %quant.650, %quant.653
%quant.655 = trunc i64 %quant.654 to i16
%quant.656 = bitcast i16 %quant.655 to half
%quant.657 = call float @recipe.state.from.f16(half %quant.656)
%quant.658 = trunc i64 %quant.646 to i8
%quant.659 = sext i8 %quant.658 to i64
%quant.660 = trunc i64 %quant.659 to i32
%quant.661 = call float @recipe.state.from.s32(i32 %quant.660)
%quant.662 = call float @recipe.state.mul(float %quant.661, float %quant.657)
%quant.663 = call float @recipe.model.from.state(float %quant.662)
%quant.664 = call float @recipe.decode(float %quant.663)
%quant.665 = mul i32 %stride, 23
%quant.666 = getelementptr float, ptr addrspace(3) %x, i32 %quant.665
%quant.667 = load float, ptr addrspace(3) %quant.666
%quant.668 = call float @recipe.decode(float %quant.667)
%quant.669 = call float @recipe.state.madd(float %quant.642, float %quant.664, float %quant.668)
%quant.670 = lshr i64 %quant.615, 16
%quant.671 = and i64 %quant.670, 255
%quant.672 = shl i64 %quant.671, 0
%quant.673 = or i64 0, %quant.672
%quant.674 = lshr i64 %quant.3, 0
%quant.675 = and i64 %quant.674, 255
%quant.676 = shl i64 %quant.675, 0
%quant.677 = or i64 0, %quant.676
%quant.678 = lshr i64 %quant.3, 8
%quant.679 = and i64 %quant.678, 255
%quant.680 = shl i64 %quant.679, 8
%quant.681 = or i64 %quant.677, %quant.680
%quant.682 = trunc i64 %quant.681 to i16
%quant.683 = bitcast i16 %quant.682 to half
%quant.684 = call float @recipe.state.from.f16(half %quant.683)
%quant.685 = trunc i64 %quant.673 to i8
%quant.686 = sext i8 %quant.685 to i64
%quant.687 = trunc i64 %quant.686 to i32
%quant.688 = call float @recipe.state.from.s32(i32 %quant.687)
%quant.689 = call float @recipe.state.mul(float %quant.688, float %quant.684)
%quant.690 = call float @recipe.model.from.state(float %quant.689)
%quant.691 = call float @recipe.decode(float %quant.690)
%quant.692 = mul i32 %stride, 24
%quant.693 = getelementptr float, ptr addrspace(3) %x, i32 %quant.692
%quant.694 = load float, ptr addrspace(3) %quant.693
%quant.695 = call float @recipe.decode(float %quant.694)
%quant.696 = call float @recipe.state.madd(float %quant.669, float %quant.691, float %quant.695)
%quant.697 = lshr i64 %quant.615, 24
%quant.698 = and i64 %quant.697, 255
%quant.699 = shl i64 %quant.698, 0
%quant.700 = or i64 0, %quant.699
%quant.701 = lshr i64 %quant.3, 0
%quant.702 = and i64 %quant.701, 255
%quant.703 = shl i64 %quant.702, 0
%quant.704 = or i64 0, %quant.703
%quant.705 = lshr i64 %quant.3, 8
%quant.706 = and i64 %quant.705, 255
%quant.707 = shl i64 %quant.706, 8
%quant.708 = or i64 %quant.704, %quant.707
%quant.709 = trunc i64 %quant.708 to i16
%quant.710 = bitcast i16 %quant.709 to half
%quant.711 = call float @recipe.state.from.f16(half %quant.710)
%quant.712 = trunc i64 %quant.700 to i8
%quant.713 = sext i8 %quant.712 to i64
%quant.714 = trunc i64 %quant.713 to i32
%quant.715 = call float @recipe.state.from.s32(i32 %quant.714)
%quant.716 = call float @recipe.state.mul(float %quant.715, float %quant.711)
%quant.717 = call float @recipe.model.from.state(float %quant.716)
%quant.718 = call float @recipe.decode(float %quant.717)
%quant.719 = mul i32 %stride, 25
%quant.720 = getelementptr float, ptr addrspace(3) %x, i32 %quant.719
%quant.721 = load float, ptr addrspace(3) %quant.720
%quant.722 = call float @recipe.decode(float %quant.721)
%quant.723 = call float @recipe.state.madd(float %quant.696, float %quant.718, float %quant.722)
%quant.724 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 28
%quant.725 = load i32, ptr addrspace(1) %quant.724, align 4, !invariant.load !{}
%quant.726 = zext i32 %quant.725 to i64
%quant.727 = lshr i64 %quant.726, 0
%quant.728 = and i64 %quant.727, 255
%quant.729 = shl i64 %quant.728, 0
%quant.730 = or i64 0, %quant.729
%quant.731 = lshr i64 %quant.3, 0
%quant.732 = and i64 %quant.731, 255
%quant.733 = shl i64 %quant.732, 0
%quant.734 = or i64 0, %quant.733
%quant.735 = lshr i64 %quant.3, 8
%quant.736 = and i64 %quant.735, 255
%quant.737 = shl i64 %quant.736, 8
%quant.738 = or i64 %quant.734, %quant.737
%quant.739 = trunc i64 %quant.738 to i16
%quant.740 = bitcast i16 %quant.739 to half
%quant.741 = call float @recipe.state.from.f16(half %quant.740)
%quant.742 = trunc i64 %quant.730 to i8
%quant.743 = sext i8 %quant.742 to i64
%quant.744 = trunc i64 %quant.743 to i32
%quant.745 = call float @recipe.state.from.s32(i32 %quant.744)
%quant.746 = call float @recipe.state.mul(float %quant.745, float %quant.741)
%quant.747 = call float @recipe.model.from.state(float %quant.746)
%quant.748 = call float @recipe.decode(float %quant.747)
%quant.749 = mul i32 %stride, 26
%quant.750 = getelementptr float, ptr addrspace(3) %x, i32 %quant.749
%quant.751 = load float, ptr addrspace(3) %quant.750
%quant.752 = call float @recipe.decode(float %quant.751)
%quant.753 = call float @recipe.state.madd(float %quant.723, float %quant.748, float %quant.752)
%quant.754 = lshr i64 %quant.726, 8
%quant.755 = and i64 %quant.754, 255
%quant.756 = shl i64 %quant.755, 0
%quant.757 = or i64 0, %quant.756
%quant.758 = lshr i64 %quant.3, 0
%quant.759 = and i64 %quant.758, 255
%quant.760 = shl i64 %quant.759, 0
%quant.761 = or i64 0, %quant.760
%quant.762 = lshr i64 %quant.3, 8
%quant.763 = and i64 %quant.762, 255
%quant.764 = shl i64 %quant.763, 8
%quant.765 = or i64 %quant.761, %quant.764
%quant.766 = trunc i64 %quant.765 to i16
%quant.767 = bitcast i16 %quant.766 to half
%quant.768 = call float @recipe.state.from.f16(half %quant.767)
%quant.769 = trunc i64 %quant.757 to i8
%quant.770 = sext i8 %quant.769 to i64
%quant.771 = trunc i64 %quant.770 to i32
%quant.772 = call float @recipe.state.from.s32(i32 %quant.771)
%quant.773 = call float @recipe.state.mul(float %quant.772, float %quant.768)
%quant.774 = call float @recipe.model.from.state(float %quant.773)
%quant.775 = call float @recipe.decode(float %quant.774)
%quant.776 = mul i32 %stride, 27
%quant.777 = getelementptr float, ptr addrspace(3) %x, i32 %quant.776
%quant.778 = load float, ptr addrspace(3) %quant.777
%quant.779 = call float @recipe.decode(float %quant.778)
%quant.780 = call float @recipe.state.madd(float %quant.753, float %quant.775, float %quant.779)
%quant.781 = lshr i64 %quant.726, 16
%quant.782 = and i64 %quant.781, 255
%quant.783 = shl i64 %quant.782, 0
%quant.784 = or i64 0, %quant.783
%quant.785 = lshr i64 %quant.3, 0
%quant.786 = and i64 %quant.785, 255
%quant.787 = shl i64 %quant.786, 0
%quant.788 = or i64 0, %quant.787
%quant.789 = lshr i64 %quant.3, 8
%quant.790 = and i64 %quant.789, 255
%quant.791 = shl i64 %quant.790, 8
%quant.792 = or i64 %quant.788, %quant.791
%quant.793 = trunc i64 %quant.792 to i16
%quant.794 = bitcast i16 %quant.793 to half
%quant.795 = call float @recipe.state.from.f16(half %quant.794)
%quant.796 = trunc i64 %quant.784 to i8
%quant.797 = sext i8 %quant.796 to i64
%quant.798 = trunc i64 %quant.797 to i32
%quant.799 = call float @recipe.state.from.s32(i32 %quant.798)
%quant.800 = call float @recipe.state.mul(float %quant.799, float %quant.795)
%quant.801 = call float @recipe.model.from.state(float %quant.800)
%quant.802 = call float @recipe.decode(float %quant.801)
%quant.803 = mul i32 %stride, 28
%quant.804 = getelementptr float, ptr addrspace(3) %x, i32 %quant.803
%quant.805 = load float, ptr addrspace(3) %quant.804
%quant.806 = call float @recipe.decode(float %quant.805)
%quant.807 = call float @recipe.state.madd(float %quant.780, float %quant.802, float %quant.806)
%quant.808 = lshr i64 %quant.726, 24
%quant.809 = and i64 %quant.808, 255
%quant.810 = shl i64 %quant.809, 0
%quant.811 = or i64 0, %quant.810
%quant.812 = lshr i64 %quant.3, 0
%quant.813 = and i64 %quant.812, 255
%quant.814 = shl i64 %quant.813, 0
%quant.815 = or i64 0, %quant.814
%quant.816 = lshr i64 %quant.3, 8
%quant.817 = and i64 %quant.816, 255
%quant.818 = shl i64 %quant.817, 8
%quant.819 = or i64 %quant.815, %quant.818
%quant.820 = trunc i64 %quant.819 to i16
%quant.821 = bitcast i16 %quant.820 to half
%quant.822 = call float @recipe.state.from.f16(half %quant.821)
%quant.823 = trunc i64 %quant.811 to i8
%quant.824 = sext i8 %quant.823 to i64
%quant.825 = trunc i64 %quant.824 to i32
%quant.826 = call float @recipe.state.from.s32(i32 %quant.825)
%quant.827 = call float @recipe.state.mul(float %quant.826, float %quant.822)
%quant.828 = call float @recipe.model.from.state(float %quant.827)
%quant.829 = call float @recipe.decode(float %quant.828)
%quant.830 = mul i32 %stride, 29
%quant.831 = getelementptr float, ptr addrspace(3) %x, i32 %quant.830
%quant.832 = load float, ptr addrspace(3) %quant.831
%quant.833 = call float @recipe.decode(float %quant.832)
%quant.834 = call float @recipe.state.madd(float %quant.807, float %quant.829, float %quant.833)
%quant.835 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 32
%quant.836 = load i32, ptr addrspace(1) %quant.835, align 4, !invariant.load !{}
%quant.837 = zext i32 %quant.836 to i64
%quant.838 = lshr i64 %quant.837, 0
%quant.839 = and i64 %quant.838, 255
%quant.840 = shl i64 %quant.839, 0
%quant.841 = or i64 0, %quant.840
%quant.842 = lshr i64 %quant.3, 0
%quant.843 = and i64 %quant.842, 255
%quant.844 = shl i64 %quant.843, 0
%quant.845 = or i64 0, %quant.844
%quant.846 = lshr i64 %quant.3, 8
%quant.847 = and i64 %quant.846, 255
%quant.848 = shl i64 %quant.847, 8
%quant.849 = or i64 %quant.845, %quant.848
%quant.850 = trunc i64 %quant.849 to i16
%quant.851 = bitcast i16 %quant.850 to half
%quant.852 = call float @recipe.state.from.f16(half %quant.851)
%quant.853 = trunc i64 %quant.841 to i8
%quant.854 = sext i8 %quant.853 to i64
%quant.855 = trunc i64 %quant.854 to i32
%quant.856 = call float @recipe.state.from.s32(i32 %quant.855)
%quant.857 = call float @recipe.state.mul(float %quant.856, float %quant.852)
%quant.858 = call float @recipe.model.from.state(float %quant.857)
%quant.859 = call float @recipe.decode(float %quant.858)
%quant.860 = mul i32 %stride, 30
%quant.861 = getelementptr float, ptr addrspace(3) %x, i32 %quant.860
%quant.862 = load float, ptr addrspace(3) %quant.861
%quant.863 = call float @recipe.decode(float %quant.862)
%quant.864 = call float @recipe.state.madd(float %quant.834, float %quant.859, float %quant.863)
%quant.865 = lshr i64 %quant.837, 8
%quant.866 = and i64 %quant.865, 255
%quant.867 = shl i64 %quant.866, 0
%quant.868 = or i64 0, %quant.867
%quant.869 = lshr i64 %quant.3, 0
%quant.870 = and i64 %quant.869, 255
%quant.871 = shl i64 %quant.870, 0
%quant.872 = or i64 0, %quant.871
%quant.873 = lshr i64 %quant.3, 8
%quant.874 = and i64 %quant.873, 255
%quant.875 = shl i64 %quant.874, 8
%quant.876 = or i64 %quant.872, %quant.875
%quant.877 = trunc i64 %quant.876 to i16
%quant.878 = bitcast i16 %quant.877 to half
%quant.879 = call float @recipe.state.from.f16(half %quant.878)
%quant.880 = trunc i64 %quant.868 to i8
%quant.881 = sext i8 %quant.880 to i64
%quant.882 = trunc i64 %quant.881 to i32
%quant.883 = call float @recipe.state.from.s32(i32 %quant.882)
%quant.884 = call float @recipe.state.mul(float %quant.883, float %quant.879)
%quant.885 = call float @recipe.model.from.state(float %quant.884)
%quant.886 = call float @recipe.decode(float %quant.885)
%quant.887 = mul i32 %stride, 31
%quant.888 = getelementptr float, ptr addrspace(3) %x, i32 %quant.887
%quant.889 = load float, ptr addrspace(3) %quant.888
%quant.890 = call float @recipe.decode(float %quant.889)
%quant.891 = call float @recipe.state.madd(float %quant.864, float %quant.886, float %quant.890)
ret float %quant.891
run.skew2:
%run.aligned2 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 -2
%quant.892 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 4
%quant.893 = load i32, ptr addrspace(1) %quant.892, align 4, !invariant.load !{}
%quant.894 = zext i32 %quant.893 to i64
%quant.895 = lshr i64 %quant.894, 0
%quant.896 = and i64 %quant.895, 255
%quant.897 = shl i64 %quant.896, 0
%quant.898 = or i64 0, %quant.897
%quant.899 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 0
%quant.900 = load i32, ptr addrspace(1) %quant.899, align 4, !invariant.load !{}
%quant.901 = zext i32 %quant.900 to i64
%quant.902 = lshr i64 %quant.901, 16
%quant.903 = and i64 %quant.902, 255
%quant.904 = shl i64 %quant.903, 0
%quant.905 = or i64 0, %quant.904
%quant.906 = lshr i64 %quant.901, 24
%quant.907 = and i64 %quant.906, 255
%quant.908 = shl i64 %quant.907, 8
%quant.909 = or i64 %quant.905, %quant.908
%quant.910 = trunc i64 %quant.909 to i16
%quant.911 = bitcast i16 %quant.910 to half
%quant.912 = call float @recipe.state.from.f16(half %quant.911)
%quant.913 = trunc i64 %quant.898 to i8
%quant.914 = sext i8 %quant.913 to i64
%quant.915 = trunc i64 %quant.914 to i32
%quant.916 = call float @recipe.state.from.s32(i32 %quant.915)
%quant.917 = call float @recipe.state.mul(float %quant.916, float %quant.912)
%quant.918 = call float @recipe.model.from.state(float %quant.917)
%quant.919 = call float @recipe.decode(float %quant.918)
%quant.920 = mul i32 %stride, 0
%quant.921 = getelementptr float, ptr addrspace(3) %x, i32 %quant.920
%quant.922 = load float, ptr addrspace(3) %quant.921
%quant.923 = call float @recipe.decode(float %quant.922)
%quant.924 = call float @recipe.state.madd(float %quant.0, float %quant.919, float %quant.923)
%quant.925 = lshr i64 %quant.894, 8
%quant.926 = and i64 %quant.925, 255
%quant.927 = shl i64 %quant.926, 0
%quant.928 = or i64 0, %quant.927
%quant.929 = lshr i64 %quant.901, 16
%quant.930 = and i64 %quant.929, 255
%quant.931 = shl i64 %quant.930, 0
%quant.932 = or i64 0, %quant.931
%quant.933 = lshr i64 %quant.901, 24
%quant.934 = and i64 %quant.933, 255
%quant.935 = shl i64 %quant.934, 8
%quant.936 = or i64 %quant.932, %quant.935
%quant.937 = trunc i64 %quant.936 to i16
%quant.938 = bitcast i16 %quant.937 to half
%quant.939 = call float @recipe.state.from.f16(half %quant.938)
%quant.940 = trunc i64 %quant.928 to i8
%quant.941 = sext i8 %quant.940 to i64
%quant.942 = trunc i64 %quant.941 to i32
%quant.943 = call float @recipe.state.from.s32(i32 %quant.942)
%quant.944 = call float @recipe.state.mul(float %quant.943, float %quant.939)
%quant.945 = call float @recipe.model.from.state(float %quant.944)
%quant.946 = call float @recipe.decode(float %quant.945)
%quant.947 = mul i32 %stride, 1
%quant.948 = getelementptr float, ptr addrspace(3) %x, i32 %quant.947
%quant.949 = load float, ptr addrspace(3) %quant.948
%quant.950 = call float @recipe.decode(float %quant.949)
%quant.951 = call float @recipe.state.madd(float %quant.924, float %quant.946, float %quant.950)
%quant.952 = lshr i64 %quant.894, 16
%quant.953 = and i64 %quant.952, 255
%quant.954 = shl i64 %quant.953, 0
%quant.955 = or i64 0, %quant.954
%quant.956 = lshr i64 %quant.901, 16
%quant.957 = and i64 %quant.956, 255
%quant.958 = shl i64 %quant.957, 0
%quant.959 = or i64 0, %quant.958
%quant.960 = lshr i64 %quant.901, 24
%quant.961 = and i64 %quant.960, 255
%quant.962 = shl i64 %quant.961, 8
%quant.963 = or i64 %quant.959, %quant.962
%quant.964 = trunc i64 %quant.963 to i16
%quant.965 = bitcast i16 %quant.964 to half
%quant.966 = call float @recipe.state.from.f16(half %quant.965)
%quant.967 = trunc i64 %quant.955 to i8
%quant.968 = sext i8 %quant.967 to i64
%quant.969 = trunc i64 %quant.968 to i32
%quant.970 = call float @recipe.state.from.s32(i32 %quant.969)
%quant.971 = call float @recipe.state.mul(float %quant.970, float %quant.966)
%quant.972 = call float @recipe.model.from.state(float %quant.971)
%quant.973 = call float @recipe.decode(float %quant.972)
%quant.974 = mul i32 %stride, 2
%quant.975 = getelementptr float, ptr addrspace(3) %x, i32 %quant.974
%quant.976 = load float, ptr addrspace(3) %quant.975
%quant.977 = call float @recipe.decode(float %quant.976)
%quant.978 = call float @recipe.state.madd(float %quant.951, float %quant.973, float %quant.977)
%quant.979 = lshr i64 %quant.894, 24
%quant.980 = and i64 %quant.979, 255
%quant.981 = shl i64 %quant.980, 0
%quant.982 = or i64 0, %quant.981
%quant.983 = lshr i64 %quant.901, 16
%quant.984 = and i64 %quant.983, 255
%quant.985 = shl i64 %quant.984, 0
%quant.986 = or i64 0, %quant.985
%quant.987 = lshr i64 %quant.901, 24
%quant.988 = and i64 %quant.987, 255
%quant.989 = shl i64 %quant.988, 8
%quant.990 = or i64 %quant.986, %quant.989
%quant.991 = trunc i64 %quant.990 to i16
%quant.992 = bitcast i16 %quant.991 to half
%quant.993 = call float @recipe.state.from.f16(half %quant.992)
%quant.994 = trunc i64 %quant.982 to i8
%quant.995 = sext i8 %quant.994 to i64
%quant.996 = trunc i64 %quant.995 to i32
%quant.997 = call float @recipe.state.from.s32(i32 %quant.996)
%quant.998 = call float @recipe.state.mul(float %quant.997, float %quant.993)
%quant.999 = call float @recipe.model.from.state(float %quant.998)
%quant.1000 = call float @recipe.decode(float %quant.999)
%quant.1001 = mul i32 %stride, 3
%quant.1002 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1001
%quant.1003 = load float, ptr addrspace(3) %quant.1002
%quant.1004 = call float @recipe.decode(float %quant.1003)
%quant.1005 = call float @recipe.state.madd(float %quant.978, float %quant.1000, float %quant.1004)
%quant.1006 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 8
%quant.1007 = load i32, ptr addrspace(1) %quant.1006, align 4, !invariant.load !{}
%quant.1008 = zext i32 %quant.1007 to i64
%quant.1009 = lshr i64 %quant.1008, 0
%quant.1010 = and i64 %quant.1009, 255
%quant.1011 = shl i64 %quant.1010, 0
%quant.1012 = or i64 0, %quant.1011
%quant.1013 = lshr i64 %quant.901, 16
%quant.1014 = and i64 %quant.1013, 255
%quant.1015 = shl i64 %quant.1014, 0
%quant.1016 = or i64 0, %quant.1015
%quant.1017 = lshr i64 %quant.901, 24
%quant.1018 = and i64 %quant.1017, 255
%quant.1019 = shl i64 %quant.1018, 8
%quant.1020 = or i64 %quant.1016, %quant.1019
%quant.1021 = trunc i64 %quant.1020 to i16
%quant.1022 = bitcast i16 %quant.1021 to half
%quant.1023 = call float @recipe.state.from.f16(half %quant.1022)
%quant.1024 = trunc i64 %quant.1012 to i8
%quant.1025 = sext i8 %quant.1024 to i64
%quant.1026 = trunc i64 %quant.1025 to i32
%quant.1027 = call float @recipe.state.from.s32(i32 %quant.1026)
%quant.1028 = call float @recipe.state.mul(float %quant.1027, float %quant.1023)
%quant.1029 = call float @recipe.model.from.state(float %quant.1028)
%quant.1030 = call float @recipe.decode(float %quant.1029)
%quant.1031 = mul i32 %stride, 4
%quant.1032 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1031
%quant.1033 = load float, ptr addrspace(3) %quant.1032
%quant.1034 = call float @recipe.decode(float %quant.1033)
%quant.1035 = call float @recipe.state.madd(float %quant.1005, float %quant.1030, float %quant.1034)
%quant.1036 = lshr i64 %quant.1008, 8
%quant.1037 = and i64 %quant.1036, 255
%quant.1038 = shl i64 %quant.1037, 0
%quant.1039 = or i64 0, %quant.1038
%quant.1040 = lshr i64 %quant.901, 16
%quant.1041 = and i64 %quant.1040, 255
%quant.1042 = shl i64 %quant.1041, 0
%quant.1043 = or i64 0, %quant.1042
%quant.1044 = lshr i64 %quant.901, 24
%quant.1045 = and i64 %quant.1044, 255
%quant.1046 = shl i64 %quant.1045, 8
%quant.1047 = or i64 %quant.1043, %quant.1046
%quant.1048 = trunc i64 %quant.1047 to i16
%quant.1049 = bitcast i16 %quant.1048 to half
%quant.1050 = call float @recipe.state.from.f16(half %quant.1049)
%quant.1051 = trunc i64 %quant.1039 to i8
%quant.1052 = sext i8 %quant.1051 to i64
%quant.1053 = trunc i64 %quant.1052 to i32
%quant.1054 = call float @recipe.state.from.s32(i32 %quant.1053)
%quant.1055 = call float @recipe.state.mul(float %quant.1054, float %quant.1050)
%quant.1056 = call float @recipe.model.from.state(float %quant.1055)
%quant.1057 = call float @recipe.decode(float %quant.1056)
%quant.1058 = mul i32 %stride, 5
%quant.1059 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1058
%quant.1060 = load float, ptr addrspace(3) %quant.1059
%quant.1061 = call float @recipe.decode(float %quant.1060)
%quant.1062 = call float @recipe.state.madd(float %quant.1035, float %quant.1057, float %quant.1061)
%quant.1063 = lshr i64 %quant.1008, 16
%quant.1064 = and i64 %quant.1063, 255
%quant.1065 = shl i64 %quant.1064, 0
%quant.1066 = or i64 0, %quant.1065
%quant.1067 = lshr i64 %quant.901, 16
%quant.1068 = and i64 %quant.1067, 255
%quant.1069 = shl i64 %quant.1068, 0
%quant.1070 = or i64 0, %quant.1069
%quant.1071 = lshr i64 %quant.901, 24
%quant.1072 = and i64 %quant.1071, 255
%quant.1073 = shl i64 %quant.1072, 8
%quant.1074 = or i64 %quant.1070, %quant.1073
%quant.1075 = trunc i64 %quant.1074 to i16
%quant.1076 = bitcast i16 %quant.1075 to half
%quant.1077 = call float @recipe.state.from.f16(half %quant.1076)
%quant.1078 = trunc i64 %quant.1066 to i8
%quant.1079 = sext i8 %quant.1078 to i64
%quant.1080 = trunc i64 %quant.1079 to i32
%quant.1081 = call float @recipe.state.from.s32(i32 %quant.1080)
%quant.1082 = call float @recipe.state.mul(float %quant.1081, float %quant.1077)
%quant.1083 = call float @recipe.model.from.state(float %quant.1082)
%quant.1084 = call float @recipe.decode(float %quant.1083)
%quant.1085 = mul i32 %stride, 6
%quant.1086 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1085
%quant.1087 = load float, ptr addrspace(3) %quant.1086
%quant.1088 = call float @recipe.decode(float %quant.1087)
%quant.1089 = call float @recipe.state.madd(float %quant.1062, float %quant.1084, float %quant.1088)
%quant.1090 = lshr i64 %quant.1008, 24
%quant.1091 = and i64 %quant.1090, 255
%quant.1092 = shl i64 %quant.1091, 0
%quant.1093 = or i64 0, %quant.1092
%quant.1094 = lshr i64 %quant.901, 16
%quant.1095 = and i64 %quant.1094, 255
%quant.1096 = shl i64 %quant.1095, 0
%quant.1097 = or i64 0, %quant.1096
%quant.1098 = lshr i64 %quant.901, 24
%quant.1099 = and i64 %quant.1098, 255
%quant.1100 = shl i64 %quant.1099, 8
%quant.1101 = or i64 %quant.1097, %quant.1100
%quant.1102 = trunc i64 %quant.1101 to i16
%quant.1103 = bitcast i16 %quant.1102 to half
%quant.1104 = call float @recipe.state.from.f16(half %quant.1103)
%quant.1105 = trunc i64 %quant.1093 to i8
%quant.1106 = sext i8 %quant.1105 to i64
%quant.1107 = trunc i64 %quant.1106 to i32
%quant.1108 = call float @recipe.state.from.s32(i32 %quant.1107)
%quant.1109 = call float @recipe.state.mul(float %quant.1108, float %quant.1104)
%quant.1110 = call float @recipe.model.from.state(float %quant.1109)
%quant.1111 = call float @recipe.decode(float %quant.1110)
%quant.1112 = mul i32 %stride, 7
%quant.1113 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1112
%quant.1114 = load float, ptr addrspace(3) %quant.1113
%quant.1115 = call float @recipe.decode(float %quant.1114)
%quant.1116 = call float @recipe.state.madd(float %quant.1089, float %quant.1111, float %quant.1115)
%quant.1117 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 12
%quant.1118 = load i32, ptr addrspace(1) %quant.1117, align 4, !invariant.load !{}
%quant.1119 = zext i32 %quant.1118 to i64
%quant.1120 = lshr i64 %quant.1119, 0
%quant.1121 = and i64 %quant.1120, 255
%quant.1122 = shl i64 %quant.1121, 0
%quant.1123 = or i64 0, %quant.1122
%quant.1124 = lshr i64 %quant.901, 16
%quant.1125 = and i64 %quant.1124, 255
%quant.1126 = shl i64 %quant.1125, 0
%quant.1127 = or i64 0, %quant.1126
%quant.1128 = lshr i64 %quant.901, 24
%quant.1129 = and i64 %quant.1128, 255
%quant.1130 = shl i64 %quant.1129, 8
%quant.1131 = or i64 %quant.1127, %quant.1130
%quant.1132 = trunc i64 %quant.1131 to i16
%quant.1133 = bitcast i16 %quant.1132 to half
%quant.1134 = call float @recipe.state.from.f16(half %quant.1133)
%quant.1135 = trunc i64 %quant.1123 to i8
%quant.1136 = sext i8 %quant.1135 to i64
%quant.1137 = trunc i64 %quant.1136 to i32
%quant.1138 = call float @recipe.state.from.s32(i32 %quant.1137)
%quant.1139 = call float @recipe.state.mul(float %quant.1138, float %quant.1134)
%quant.1140 = call float @recipe.model.from.state(float %quant.1139)
%quant.1141 = call float @recipe.decode(float %quant.1140)
%quant.1142 = mul i32 %stride, 8
%quant.1143 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1142
%quant.1144 = load float, ptr addrspace(3) %quant.1143
%quant.1145 = call float @recipe.decode(float %quant.1144)
%quant.1146 = call float @recipe.state.madd(float %quant.1116, float %quant.1141, float %quant.1145)
%quant.1147 = lshr i64 %quant.1119, 8
%quant.1148 = and i64 %quant.1147, 255
%quant.1149 = shl i64 %quant.1148, 0
%quant.1150 = or i64 0, %quant.1149
%quant.1151 = lshr i64 %quant.901, 16
%quant.1152 = and i64 %quant.1151, 255
%quant.1153 = shl i64 %quant.1152, 0
%quant.1154 = or i64 0, %quant.1153
%quant.1155 = lshr i64 %quant.901, 24
%quant.1156 = and i64 %quant.1155, 255
%quant.1157 = shl i64 %quant.1156, 8
%quant.1158 = or i64 %quant.1154, %quant.1157
%quant.1159 = trunc i64 %quant.1158 to i16
%quant.1160 = bitcast i16 %quant.1159 to half
%quant.1161 = call float @recipe.state.from.f16(half %quant.1160)
%quant.1162 = trunc i64 %quant.1150 to i8
%quant.1163 = sext i8 %quant.1162 to i64
%quant.1164 = trunc i64 %quant.1163 to i32
%quant.1165 = call float @recipe.state.from.s32(i32 %quant.1164)
%quant.1166 = call float @recipe.state.mul(float %quant.1165, float %quant.1161)
%quant.1167 = call float @recipe.model.from.state(float %quant.1166)
%quant.1168 = call float @recipe.decode(float %quant.1167)
%quant.1169 = mul i32 %stride, 9
%quant.1170 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1169
%quant.1171 = load float, ptr addrspace(3) %quant.1170
%quant.1172 = call float @recipe.decode(float %quant.1171)
%quant.1173 = call float @recipe.state.madd(float %quant.1146, float %quant.1168, float %quant.1172)
%quant.1174 = lshr i64 %quant.1119, 16
%quant.1175 = and i64 %quant.1174, 255
%quant.1176 = shl i64 %quant.1175, 0
%quant.1177 = or i64 0, %quant.1176
%quant.1178 = lshr i64 %quant.901, 16
%quant.1179 = and i64 %quant.1178, 255
%quant.1180 = shl i64 %quant.1179, 0
%quant.1181 = or i64 0, %quant.1180
%quant.1182 = lshr i64 %quant.901, 24
%quant.1183 = and i64 %quant.1182, 255
%quant.1184 = shl i64 %quant.1183, 8
%quant.1185 = or i64 %quant.1181, %quant.1184
%quant.1186 = trunc i64 %quant.1185 to i16
%quant.1187 = bitcast i16 %quant.1186 to half
%quant.1188 = call float @recipe.state.from.f16(half %quant.1187)
%quant.1189 = trunc i64 %quant.1177 to i8
%quant.1190 = sext i8 %quant.1189 to i64
%quant.1191 = trunc i64 %quant.1190 to i32
%quant.1192 = call float @recipe.state.from.s32(i32 %quant.1191)
%quant.1193 = call float @recipe.state.mul(float %quant.1192, float %quant.1188)
%quant.1194 = call float @recipe.model.from.state(float %quant.1193)
%quant.1195 = call float @recipe.decode(float %quant.1194)
%quant.1196 = mul i32 %stride, 10
%quant.1197 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1196
%quant.1198 = load float, ptr addrspace(3) %quant.1197
%quant.1199 = call float @recipe.decode(float %quant.1198)
%quant.1200 = call float @recipe.state.madd(float %quant.1173, float %quant.1195, float %quant.1199)
%quant.1201 = lshr i64 %quant.1119, 24
%quant.1202 = and i64 %quant.1201, 255
%quant.1203 = shl i64 %quant.1202, 0
%quant.1204 = or i64 0, %quant.1203
%quant.1205 = lshr i64 %quant.901, 16
%quant.1206 = and i64 %quant.1205, 255
%quant.1207 = shl i64 %quant.1206, 0
%quant.1208 = or i64 0, %quant.1207
%quant.1209 = lshr i64 %quant.901, 24
%quant.1210 = and i64 %quant.1209, 255
%quant.1211 = shl i64 %quant.1210, 8
%quant.1212 = or i64 %quant.1208, %quant.1211
%quant.1213 = trunc i64 %quant.1212 to i16
%quant.1214 = bitcast i16 %quant.1213 to half
%quant.1215 = call float @recipe.state.from.f16(half %quant.1214)
%quant.1216 = trunc i64 %quant.1204 to i8
%quant.1217 = sext i8 %quant.1216 to i64
%quant.1218 = trunc i64 %quant.1217 to i32
%quant.1219 = call float @recipe.state.from.s32(i32 %quant.1218)
%quant.1220 = call float @recipe.state.mul(float %quant.1219, float %quant.1215)
%quant.1221 = call float @recipe.model.from.state(float %quant.1220)
%quant.1222 = call float @recipe.decode(float %quant.1221)
%quant.1223 = mul i32 %stride, 11
%quant.1224 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1223
%quant.1225 = load float, ptr addrspace(3) %quant.1224
%quant.1226 = call float @recipe.decode(float %quant.1225)
%quant.1227 = call float @recipe.state.madd(float %quant.1200, float %quant.1222, float %quant.1226)
%quant.1228 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 16
%quant.1229 = load i32, ptr addrspace(1) %quant.1228, align 4, !invariant.load !{}
%quant.1230 = zext i32 %quant.1229 to i64
%quant.1231 = lshr i64 %quant.1230, 0
%quant.1232 = and i64 %quant.1231, 255
%quant.1233 = shl i64 %quant.1232, 0
%quant.1234 = or i64 0, %quant.1233
%quant.1235 = lshr i64 %quant.901, 16
%quant.1236 = and i64 %quant.1235, 255
%quant.1237 = shl i64 %quant.1236, 0
%quant.1238 = or i64 0, %quant.1237
%quant.1239 = lshr i64 %quant.901, 24
%quant.1240 = and i64 %quant.1239, 255
%quant.1241 = shl i64 %quant.1240, 8
%quant.1242 = or i64 %quant.1238, %quant.1241
%quant.1243 = trunc i64 %quant.1242 to i16
%quant.1244 = bitcast i16 %quant.1243 to half
%quant.1245 = call float @recipe.state.from.f16(half %quant.1244)
%quant.1246 = trunc i64 %quant.1234 to i8
%quant.1247 = sext i8 %quant.1246 to i64
%quant.1248 = trunc i64 %quant.1247 to i32
%quant.1249 = call float @recipe.state.from.s32(i32 %quant.1248)
%quant.1250 = call float @recipe.state.mul(float %quant.1249, float %quant.1245)
%quant.1251 = call float @recipe.model.from.state(float %quant.1250)
%quant.1252 = call float @recipe.decode(float %quant.1251)
%quant.1253 = mul i32 %stride, 12
%quant.1254 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1253
%quant.1255 = load float, ptr addrspace(3) %quant.1254
%quant.1256 = call float @recipe.decode(float %quant.1255)
%quant.1257 = call float @recipe.state.madd(float %quant.1227, float %quant.1252, float %quant.1256)
%quant.1258 = lshr i64 %quant.1230, 8
%quant.1259 = and i64 %quant.1258, 255
%quant.1260 = shl i64 %quant.1259, 0
%quant.1261 = or i64 0, %quant.1260
%quant.1262 = lshr i64 %quant.901, 16
%quant.1263 = and i64 %quant.1262, 255
%quant.1264 = shl i64 %quant.1263, 0
%quant.1265 = or i64 0, %quant.1264
%quant.1266 = lshr i64 %quant.901, 24
%quant.1267 = and i64 %quant.1266, 255
%quant.1268 = shl i64 %quant.1267, 8
%quant.1269 = or i64 %quant.1265, %quant.1268
%quant.1270 = trunc i64 %quant.1269 to i16
%quant.1271 = bitcast i16 %quant.1270 to half
%quant.1272 = call float @recipe.state.from.f16(half %quant.1271)
%quant.1273 = trunc i64 %quant.1261 to i8
%quant.1274 = sext i8 %quant.1273 to i64
%quant.1275 = trunc i64 %quant.1274 to i32
%quant.1276 = call float @recipe.state.from.s32(i32 %quant.1275)
%quant.1277 = call float @recipe.state.mul(float %quant.1276, float %quant.1272)
%quant.1278 = call float @recipe.model.from.state(float %quant.1277)
%quant.1279 = call float @recipe.decode(float %quant.1278)
%quant.1280 = mul i32 %stride, 13
%quant.1281 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1280
%quant.1282 = load float, ptr addrspace(3) %quant.1281
%quant.1283 = call float @recipe.decode(float %quant.1282)
%quant.1284 = call float @recipe.state.madd(float %quant.1257, float %quant.1279, float %quant.1283)
%quant.1285 = lshr i64 %quant.1230, 16
%quant.1286 = and i64 %quant.1285, 255
%quant.1287 = shl i64 %quant.1286, 0
%quant.1288 = or i64 0, %quant.1287
%quant.1289 = lshr i64 %quant.901, 16
%quant.1290 = and i64 %quant.1289, 255
%quant.1291 = shl i64 %quant.1290, 0
%quant.1292 = or i64 0, %quant.1291
%quant.1293 = lshr i64 %quant.901, 24
%quant.1294 = and i64 %quant.1293, 255
%quant.1295 = shl i64 %quant.1294, 8
%quant.1296 = or i64 %quant.1292, %quant.1295
%quant.1297 = trunc i64 %quant.1296 to i16
%quant.1298 = bitcast i16 %quant.1297 to half
%quant.1299 = call float @recipe.state.from.f16(half %quant.1298)
%quant.1300 = trunc i64 %quant.1288 to i8
%quant.1301 = sext i8 %quant.1300 to i64
%quant.1302 = trunc i64 %quant.1301 to i32
%quant.1303 = call float @recipe.state.from.s32(i32 %quant.1302)
%quant.1304 = call float @recipe.state.mul(float %quant.1303, float %quant.1299)
%quant.1305 = call float @recipe.model.from.state(float %quant.1304)
%quant.1306 = call float @recipe.decode(float %quant.1305)
%quant.1307 = mul i32 %stride, 14
%quant.1308 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1307
%quant.1309 = load float, ptr addrspace(3) %quant.1308
%quant.1310 = call float @recipe.decode(float %quant.1309)
%quant.1311 = call float @recipe.state.madd(float %quant.1284, float %quant.1306, float %quant.1310)
%quant.1312 = lshr i64 %quant.1230, 24
%quant.1313 = and i64 %quant.1312, 255
%quant.1314 = shl i64 %quant.1313, 0
%quant.1315 = or i64 0, %quant.1314
%quant.1316 = lshr i64 %quant.901, 16
%quant.1317 = and i64 %quant.1316, 255
%quant.1318 = shl i64 %quant.1317, 0
%quant.1319 = or i64 0, %quant.1318
%quant.1320 = lshr i64 %quant.901, 24
%quant.1321 = and i64 %quant.1320, 255
%quant.1322 = shl i64 %quant.1321, 8
%quant.1323 = or i64 %quant.1319, %quant.1322
%quant.1324 = trunc i64 %quant.1323 to i16
%quant.1325 = bitcast i16 %quant.1324 to half
%quant.1326 = call float @recipe.state.from.f16(half %quant.1325)
%quant.1327 = trunc i64 %quant.1315 to i8
%quant.1328 = sext i8 %quant.1327 to i64
%quant.1329 = trunc i64 %quant.1328 to i32
%quant.1330 = call float @recipe.state.from.s32(i32 %quant.1329)
%quant.1331 = call float @recipe.state.mul(float %quant.1330, float %quant.1326)
%quant.1332 = call float @recipe.model.from.state(float %quant.1331)
%quant.1333 = call float @recipe.decode(float %quant.1332)
%quant.1334 = mul i32 %stride, 15
%quant.1335 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1334
%quant.1336 = load float, ptr addrspace(3) %quant.1335
%quant.1337 = call float @recipe.decode(float %quant.1336)
%quant.1338 = call float @recipe.state.madd(float %quant.1311, float %quant.1333, float %quant.1337)
%quant.1339 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 20
%quant.1340 = load i32, ptr addrspace(1) %quant.1339, align 4, !invariant.load !{}
%quant.1341 = zext i32 %quant.1340 to i64
%quant.1342 = lshr i64 %quant.1341, 0
%quant.1343 = and i64 %quant.1342, 255
%quant.1344 = shl i64 %quant.1343, 0
%quant.1345 = or i64 0, %quant.1344
%quant.1346 = lshr i64 %quant.901, 16
%quant.1347 = and i64 %quant.1346, 255
%quant.1348 = shl i64 %quant.1347, 0
%quant.1349 = or i64 0, %quant.1348
%quant.1350 = lshr i64 %quant.901, 24
%quant.1351 = and i64 %quant.1350, 255
%quant.1352 = shl i64 %quant.1351, 8
%quant.1353 = or i64 %quant.1349, %quant.1352
%quant.1354 = trunc i64 %quant.1353 to i16
%quant.1355 = bitcast i16 %quant.1354 to half
%quant.1356 = call float @recipe.state.from.f16(half %quant.1355)
%quant.1357 = trunc i64 %quant.1345 to i8
%quant.1358 = sext i8 %quant.1357 to i64
%quant.1359 = trunc i64 %quant.1358 to i32
%quant.1360 = call float @recipe.state.from.s32(i32 %quant.1359)
%quant.1361 = call float @recipe.state.mul(float %quant.1360, float %quant.1356)
%quant.1362 = call float @recipe.model.from.state(float %quant.1361)
%quant.1363 = call float @recipe.decode(float %quant.1362)
%quant.1364 = mul i32 %stride, 16
%quant.1365 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1364
%quant.1366 = load float, ptr addrspace(3) %quant.1365
%quant.1367 = call float @recipe.decode(float %quant.1366)
%quant.1368 = call float @recipe.state.madd(float %quant.1338, float %quant.1363, float %quant.1367)
%quant.1369 = lshr i64 %quant.1341, 8
%quant.1370 = and i64 %quant.1369, 255
%quant.1371 = shl i64 %quant.1370, 0
%quant.1372 = or i64 0, %quant.1371
%quant.1373 = lshr i64 %quant.901, 16
%quant.1374 = and i64 %quant.1373, 255
%quant.1375 = shl i64 %quant.1374, 0
%quant.1376 = or i64 0, %quant.1375
%quant.1377 = lshr i64 %quant.901, 24
%quant.1378 = and i64 %quant.1377, 255
%quant.1379 = shl i64 %quant.1378, 8
%quant.1380 = or i64 %quant.1376, %quant.1379
%quant.1381 = trunc i64 %quant.1380 to i16
%quant.1382 = bitcast i16 %quant.1381 to half
%quant.1383 = call float @recipe.state.from.f16(half %quant.1382)
%quant.1384 = trunc i64 %quant.1372 to i8
%quant.1385 = sext i8 %quant.1384 to i64
%quant.1386 = trunc i64 %quant.1385 to i32
%quant.1387 = call float @recipe.state.from.s32(i32 %quant.1386)
%quant.1388 = call float @recipe.state.mul(float %quant.1387, float %quant.1383)
%quant.1389 = call float @recipe.model.from.state(float %quant.1388)
%quant.1390 = call float @recipe.decode(float %quant.1389)
%quant.1391 = mul i32 %stride, 17
%quant.1392 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1391
%quant.1393 = load float, ptr addrspace(3) %quant.1392
%quant.1394 = call float @recipe.decode(float %quant.1393)
%quant.1395 = call float @recipe.state.madd(float %quant.1368, float %quant.1390, float %quant.1394)
%quant.1396 = lshr i64 %quant.1341, 16
%quant.1397 = and i64 %quant.1396, 255
%quant.1398 = shl i64 %quant.1397, 0
%quant.1399 = or i64 0, %quant.1398
%quant.1400 = lshr i64 %quant.901, 16
%quant.1401 = and i64 %quant.1400, 255
%quant.1402 = shl i64 %quant.1401, 0
%quant.1403 = or i64 0, %quant.1402
%quant.1404 = lshr i64 %quant.901, 24
%quant.1405 = and i64 %quant.1404, 255
%quant.1406 = shl i64 %quant.1405, 8
%quant.1407 = or i64 %quant.1403, %quant.1406
%quant.1408 = trunc i64 %quant.1407 to i16
%quant.1409 = bitcast i16 %quant.1408 to half
%quant.1410 = call float @recipe.state.from.f16(half %quant.1409)
%quant.1411 = trunc i64 %quant.1399 to i8
%quant.1412 = sext i8 %quant.1411 to i64
%quant.1413 = trunc i64 %quant.1412 to i32
%quant.1414 = call float @recipe.state.from.s32(i32 %quant.1413)
%quant.1415 = call float @recipe.state.mul(float %quant.1414, float %quant.1410)
%quant.1416 = call float @recipe.model.from.state(float %quant.1415)
%quant.1417 = call float @recipe.decode(float %quant.1416)
%quant.1418 = mul i32 %stride, 18
%quant.1419 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1418
%quant.1420 = load float, ptr addrspace(3) %quant.1419
%quant.1421 = call float @recipe.decode(float %quant.1420)
%quant.1422 = call float @recipe.state.madd(float %quant.1395, float %quant.1417, float %quant.1421)
%quant.1423 = lshr i64 %quant.1341, 24
%quant.1424 = and i64 %quant.1423, 255
%quant.1425 = shl i64 %quant.1424, 0
%quant.1426 = or i64 0, %quant.1425
%quant.1427 = lshr i64 %quant.901, 16
%quant.1428 = and i64 %quant.1427, 255
%quant.1429 = shl i64 %quant.1428, 0
%quant.1430 = or i64 0, %quant.1429
%quant.1431 = lshr i64 %quant.901, 24
%quant.1432 = and i64 %quant.1431, 255
%quant.1433 = shl i64 %quant.1432, 8
%quant.1434 = or i64 %quant.1430, %quant.1433
%quant.1435 = trunc i64 %quant.1434 to i16
%quant.1436 = bitcast i16 %quant.1435 to half
%quant.1437 = call float @recipe.state.from.f16(half %quant.1436)
%quant.1438 = trunc i64 %quant.1426 to i8
%quant.1439 = sext i8 %quant.1438 to i64
%quant.1440 = trunc i64 %quant.1439 to i32
%quant.1441 = call float @recipe.state.from.s32(i32 %quant.1440)
%quant.1442 = call float @recipe.state.mul(float %quant.1441, float %quant.1437)
%quant.1443 = call float @recipe.model.from.state(float %quant.1442)
%quant.1444 = call float @recipe.decode(float %quant.1443)
%quant.1445 = mul i32 %stride, 19
%quant.1446 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1445
%quant.1447 = load float, ptr addrspace(3) %quant.1446
%quant.1448 = call float @recipe.decode(float %quant.1447)
%quant.1449 = call float @recipe.state.madd(float %quant.1422, float %quant.1444, float %quant.1448)
%quant.1450 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 24
%quant.1451 = load i32, ptr addrspace(1) %quant.1450, align 4, !invariant.load !{}
%quant.1452 = zext i32 %quant.1451 to i64
%quant.1453 = lshr i64 %quant.1452, 0
%quant.1454 = and i64 %quant.1453, 255
%quant.1455 = shl i64 %quant.1454, 0
%quant.1456 = or i64 0, %quant.1455
%quant.1457 = lshr i64 %quant.901, 16
%quant.1458 = and i64 %quant.1457, 255
%quant.1459 = shl i64 %quant.1458, 0
%quant.1460 = or i64 0, %quant.1459
%quant.1461 = lshr i64 %quant.901, 24
%quant.1462 = and i64 %quant.1461, 255
%quant.1463 = shl i64 %quant.1462, 8
%quant.1464 = or i64 %quant.1460, %quant.1463
%quant.1465 = trunc i64 %quant.1464 to i16
%quant.1466 = bitcast i16 %quant.1465 to half
%quant.1467 = call float @recipe.state.from.f16(half %quant.1466)
%quant.1468 = trunc i64 %quant.1456 to i8
%quant.1469 = sext i8 %quant.1468 to i64
%quant.1470 = trunc i64 %quant.1469 to i32
%quant.1471 = call float @recipe.state.from.s32(i32 %quant.1470)
%quant.1472 = call float @recipe.state.mul(float %quant.1471, float %quant.1467)
%quant.1473 = call float @recipe.model.from.state(float %quant.1472)
%quant.1474 = call float @recipe.decode(float %quant.1473)
%quant.1475 = mul i32 %stride, 20
%quant.1476 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1475
%quant.1477 = load float, ptr addrspace(3) %quant.1476
%quant.1478 = call float @recipe.decode(float %quant.1477)
%quant.1479 = call float @recipe.state.madd(float %quant.1449, float %quant.1474, float %quant.1478)
%quant.1480 = lshr i64 %quant.1452, 8
%quant.1481 = and i64 %quant.1480, 255
%quant.1482 = shl i64 %quant.1481, 0
%quant.1483 = or i64 0, %quant.1482
%quant.1484 = lshr i64 %quant.901, 16
%quant.1485 = and i64 %quant.1484, 255
%quant.1486 = shl i64 %quant.1485, 0
%quant.1487 = or i64 0, %quant.1486
%quant.1488 = lshr i64 %quant.901, 24
%quant.1489 = and i64 %quant.1488, 255
%quant.1490 = shl i64 %quant.1489, 8
%quant.1491 = or i64 %quant.1487, %quant.1490
%quant.1492 = trunc i64 %quant.1491 to i16
%quant.1493 = bitcast i16 %quant.1492 to half
%quant.1494 = call float @recipe.state.from.f16(half %quant.1493)
%quant.1495 = trunc i64 %quant.1483 to i8
%quant.1496 = sext i8 %quant.1495 to i64
%quant.1497 = trunc i64 %quant.1496 to i32
%quant.1498 = call float @recipe.state.from.s32(i32 %quant.1497)
%quant.1499 = call float @recipe.state.mul(float %quant.1498, float %quant.1494)
%quant.1500 = call float @recipe.model.from.state(float %quant.1499)
%quant.1501 = call float @recipe.decode(float %quant.1500)
%quant.1502 = mul i32 %stride, 21
%quant.1503 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1502
%quant.1504 = load float, ptr addrspace(3) %quant.1503
%quant.1505 = call float @recipe.decode(float %quant.1504)
%quant.1506 = call float @recipe.state.madd(float %quant.1479, float %quant.1501, float %quant.1505)
%quant.1507 = lshr i64 %quant.1452, 16
%quant.1508 = and i64 %quant.1507, 255
%quant.1509 = shl i64 %quant.1508, 0
%quant.1510 = or i64 0, %quant.1509
%quant.1511 = lshr i64 %quant.901, 16
%quant.1512 = and i64 %quant.1511, 255
%quant.1513 = shl i64 %quant.1512, 0
%quant.1514 = or i64 0, %quant.1513
%quant.1515 = lshr i64 %quant.901, 24
%quant.1516 = and i64 %quant.1515, 255
%quant.1517 = shl i64 %quant.1516, 8
%quant.1518 = or i64 %quant.1514, %quant.1517
%quant.1519 = trunc i64 %quant.1518 to i16
%quant.1520 = bitcast i16 %quant.1519 to half
%quant.1521 = call float @recipe.state.from.f16(half %quant.1520)
%quant.1522 = trunc i64 %quant.1510 to i8
%quant.1523 = sext i8 %quant.1522 to i64
%quant.1524 = trunc i64 %quant.1523 to i32
%quant.1525 = call float @recipe.state.from.s32(i32 %quant.1524)
%quant.1526 = call float @recipe.state.mul(float %quant.1525, float %quant.1521)
%quant.1527 = call float @recipe.model.from.state(float %quant.1526)
%quant.1528 = call float @recipe.decode(float %quant.1527)
%quant.1529 = mul i32 %stride, 22
%quant.1530 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1529
%quant.1531 = load float, ptr addrspace(3) %quant.1530
%quant.1532 = call float @recipe.decode(float %quant.1531)
%quant.1533 = call float @recipe.state.madd(float %quant.1506, float %quant.1528, float %quant.1532)
%quant.1534 = lshr i64 %quant.1452, 24
%quant.1535 = and i64 %quant.1534, 255
%quant.1536 = shl i64 %quant.1535, 0
%quant.1537 = or i64 0, %quant.1536
%quant.1538 = lshr i64 %quant.901, 16
%quant.1539 = and i64 %quant.1538, 255
%quant.1540 = shl i64 %quant.1539, 0
%quant.1541 = or i64 0, %quant.1540
%quant.1542 = lshr i64 %quant.901, 24
%quant.1543 = and i64 %quant.1542, 255
%quant.1544 = shl i64 %quant.1543, 8
%quant.1545 = or i64 %quant.1541, %quant.1544
%quant.1546 = trunc i64 %quant.1545 to i16
%quant.1547 = bitcast i16 %quant.1546 to half
%quant.1548 = call float @recipe.state.from.f16(half %quant.1547)
%quant.1549 = trunc i64 %quant.1537 to i8
%quant.1550 = sext i8 %quant.1549 to i64
%quant.1551 = trunc i64 %quant.1550 to i32
%quant.1552 = call float @recipe.state.from.s32(i32 %quant.1551)
%quant.1553 = call float @recipe.state.mul(float %quant.1552, float %quant.1548)
%quant.1554 = call float @recipe.model.from.state(float %quant.1553)
%quant.1555 = call float @recipe.decode(float %quant.1554)
%quant.1556 = mul i32 %stride, 23
%quant.1557 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1556
%quant.1558 = load float, ptr addrspace(3) %quant.1557
%quant.1559 = call float @recipe.decode(float %quant.1558)
%quant.1560 = call float @recipe.state.madd(float %quant.1533, float %quant.1555, float %quant.1559)
%quant.1561 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 28
%quant.1562 = load i32, ptr addrspace(1) %quant.1561, align 4, !invariant.load !{}
%quant.1563 = zext i32 %quant.1562 to i64
%quant.1564 = lshr i64 %quant.1563, 0
%quant.1565 = and i64 %quant.1564, 255
%quant.1566 = shl i64 %quant.1565, 0
%quant.1567 = or i64 0, %quant.1566
%quant.1568 = lshr i64 %quant.901, 16
%quant.1569 = and i64 %quant.1568, 255
%quant.1570 = shl i64 %quant.1569, 0
%quant.1571 = or i64 0, %quant.1570
%quant.1572 = lshr i64 %quant.901, 24
%quant.1573 = and i64 %quant.1572, 255
%quant.1574 = shl i64 %quant.1573, 8
%quant.1575 = or i64 %quant.1571, %quant.1574
%quant.1576 = trunc i64 %quant.1575 to i16
%quant.1577 = bitcast i16 %quant.1576 to half
%quant.1578 = call float @recipe.state.from.f16(half %quant.1577)
%quant.1579 = trunc i64 %quant.1567 to i8
%quant.1580 = sext i8 %quant.1579 to i64
%quant.1581 = trunc i64 %quant.1580 to i32
%quant.1582 = call float @recipe.state.from.s32(i32 %quant.1581)
%quant.1583 = call float @recipe.state.mul(float %quant.1582, float %quant.1578)
%quant.1584 = call float @recipe.model.from.state(float %quant.1583)
%quant.1585 = call float @recipe.decode(float %quant.1584)
%quant.1586 = mul i32 %stride, 24
%quant.1587 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1586
%quant.1588 = load float, ptr addrspace(3) %quant.1587
%quant.1589 = call float @recipe.decode(float %quant.1588)
%quant.1590 = call float @recipe.state.madd(float %quant.1560, float %quant.1585, float %quant.1589)
%quant.1591 = lshr i64 %quant.1563, 8
%quant.1592 = and i64 %quant.1591, 255
%quant.1593 = shl i64 %quant.1592, 0
%quant.1594 = or i64 0, %quant.1593
%quant.1595 = lshr i64 %quant.901, 16
%quant.1596 = and i64 %quant.1595, 255
%quant.1597 = shl i64 %quant.1596, 0
%quant.1598 = or i64 0, %quant.1597
%quant.1599 = lshr i64 %quant.901, 24
%quant.1600 = and i64 %quant.1599, 255
%quant.1601 = shl i64 %quant.1600, 8
%quant.1602 = or i64 %quant.1598, %quant.1601
%quant.1603 = trunc i64 %quant.1602 to i16
%quant.1604 = bitcast i16 %quant.1603 to half
%quant.1605 = call float @recipe.state.from.f16(half %quant.1604)
%quant.1606 = trunc i64 %quant.1594 to i8
%quant.1607 = sext i8 %quant.1606 to i64
%quant.1608 = trunc i64 %quant.1607 to i32
%quant.1609 = call float @recipe.state.from.s32(i32 %quant.1608)
%quant.1610 = call float @recipe.state.mul(float %quant.1609, float %quant.1605)
%quant.1611 = call float @recipe.model.from.state(float %quant.1610)
%quant.1612 = call float @recipe.decode(float %quant.1611)
%quant.1613 = mul i32 %stride, 25
%quant.1614 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1613
%quant.1615 = load float, ptr addrspace(3) %quant.1614
%quant.1616 = call float @recipe.decode(float %quant.1615)
%quant.1617 = call float @recipe.state.madd(float %quant.1590, float %quant.1612, float %quant.1616)
%quant.1618 = lshr i64 %quant.1563, 16
%quant.1619 = and i64 %quant.1618, 255
%quant.1620 = shl i64 %quant.1619, 0
%quant.1621 = or i64 0, %quant.1620
%quant.1622 = lshr i64 %quant.901, 16
%quant.1623 = and i64 %quant.1622, 255
%quant.1624 = shl i64 %quant.1623, 0
%quant.1625 = or i64 0, %quant.1624
%quant.1626 = lshr i64 %quant.901, 24
%quant.1627 = and i64 %quant.1626, 255
%quant.1628 = shl i64 %quant.1627, 8
%quant.1629 = or i64 %quant.1625, %quant.1628
%quant.1630 = trunc i64 %quant.1629 to i16
%quant.1631 = bitcast i16 %quant.1630 to half
%quant.1632 = call float @recipe.state.from.f16(half %quant.1631)
%quant.1633 = trunc i64 %quant.1621 to i8
%quant.1634 = sext i8 %quant.1633 to i64
%quant.1635 = trunc i64 %quant.1634 to i32
%quant.1636 = call float @recipe.state.from.s32(i32 %quant.1635)
%quant.1637 = call float @recipe.state.mul(float %quant.1636, float %quant.1632)
%quant.1638 = call float @recipe.model.from.state(float %quant.1637)
%quant.1639 = call float @recipe.decode(float %quant.1638)
%quant.1640 = mul i32 %stride, 26
%quant.1641 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1640
%quant.1642 = load float, ptr addrspace(3) %quant.1641
%quant.1643 = call float @recipe.decode(float %quant.1642)
%quant.1644 = call float @recipe.state.madd(float %quant.1617, float %quant.1639, float %quant.1643)
%quant.1645 = lshr i64 %quant.1563, 24
%quant.1646 = and i64 %quant.1645, 255
%quant.1647 = shl i64 %quant.1646, 0
%quant.1648 = or i64 0, %quant.1647
%quant.1649 = lshr i64 %quant.901, 16
%quant.1650 = and i64 %quant.1649, 255
%quant.1651 = shl i64 %quant.1650, 0
%quant.1652 = or i64 0, %quant.1651
%quant.1653 = lshr i64 %quant.901, 24
%quant.1654 = and i64 %quant.1653, 255
%quant.1655 = shl i64 %quant.1654, 8
%quant.1656 = or i64 %quant.1652, %quant.1655
%quant.1657 = trunc i64 %quant.1656 to i16
%quant.1658 = bitcast i16 %quant.1657 to half
%quant.1659 = call float @recipe.state.from.f16(half %quant.1658)
%quant.1660 = trunc i64 %quant.1648 to i8
%quant.1661 = sext i8 %quant.1660 to i64
%quant.1662 = trunc i64 %quant.1661 to i32
%quant.1663 = call float @recipe.state.from.s32(i32 %quant.1662)
%quant.1664 = call float @recipe.state.mul(float %quant.1663, float %quant.1659)
%quant.1665 = call float @recipe.model.from.state(float %quant.1664)
%quant.1666 = call float @recipe.decode(float %quant.1665)
%quant.1667 = mul i32 %stride, 27
%quant.1668 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1667
%quant.1669 = load float, ptr addrspace(3) %quant.1668
%quant.1670 = call float @recipe.decode(float %quant.1669)
%quant.1671 = call float @recipe.state.madd(float %quant.1644, float %quant.1666, float %quant.1670)
%quant.1672 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 32
%quant.1673 = load i32, ptr addrspace(1) %quant.1672, align 4, !invariant.load !{}
%quant.1674 = zext i32 %quant.1673 to i64
%quant.1675 = lshr i64 %quant.1674, 0
%quant.1676 = and i64 %quant.1675, 255
%quant.1677 = shl i64 %quant.1676, 0
%quant.1678 = or i64 0, %quant.1677
%quant.1679 = lshr i64 %quant.901, 16
%quant.1680 = and i64 %quant.1679, 255
%quant.1681 = shl i64 %quant.1680, 0
%quant.1682 = or i64 0, %quant.1681
%quant.1683 = lshr i64 %quant.901, 24
%quant.1684 = and i64 %quant.1683, 255
%quant.1685 = shl i64 %quant.1684, 8
%quant.1686 = or i64 %quant.1682, %quant.1685
%quant.1687 = trunc i64 %quant.1686 to i16
%quant.1688 = bitcast i16 %quant.1687 to half
%quant.1689 = call float @recipe.state.from.f16(half %quant.1688)
%quant.1690 = trunc i64 %quant.1678 to i8
%quant.1691 = sext i8 %quant.1690 to i64
%quant.1692 = trunc i64 %quant.1691 to i32
%quant.1693 = call float @recipe.state.from.s32(i32 %quant.1692)
%quant.1694 = call float @recipe.state.mul(float %quant.1693, float %quant.1689)
%quant.1695 = call float @recipe.model.from.state(float %quant.1694)
%quant.1696 = call float @recipe.decode(float %quant.1695)
%quant.1697 = mul i32 %stride, 28
%quant.1698 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1697
%quant.1699 = load float, ptr addrspace(3) %quant.1698
%quant.1700 = call float @recipe.decode(float %quant.1699)
%quant.1701 = call float @recipe.state.madd(float %quant.1671, float %quant.1696, float %quant.1700)
%quant.1702 = lshr i64 %quant.1674, 8
%quant.1703 = and i64 %quant.1702, 255
%quant.1704 = shl i64 %quant.1703, 0
%quant.1705 = or i64 0, %quant.1704
%quant.1706 = lshr i64 %quant.901, 16
%quant.1707 = and i64 %quant.1706, 255
%quant.1708 = shl i64 %quant.1707, 0
%quant.1709 = or i64 0, %quant.1708
%quant.1710 = lshr i64 %quant.901, 24
%quant.1711 = and i64 %quant.1710, 255
%quant.1712 = shl i64 %quant.1711, 8
%quant.1713 = or i64 %quant.1709, %quant.1712
%quant.1714 = trunc i64 %quant.1713 to i16
%quant.1715 = bitcast i16 %quant.1714 to half
%quant.1716 = call float @recipe.state.from.f16(half %quant.1715)
%quant.1717 = trunc i64 %quant.1705 to i8
%quant.1718 = sext i8 %quant.1717 to i64
%quant.1719 = trunc i64 %quant.1718 to i32
%quant.1720 = call float @recipe.state.from.s32(i32 %quant.1719)
%quant.1721 = call float @recipe.state.mul(float %quant.1720, float %quant.1716)
%quant.1722 = call float @recipe.model.from.state(float %quant.1721)
%quant.1723 = call float @recipe.decode(float %quant.1722)
%quant.1724 = mul i32 %stride, 29
%quant.1725 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1724
%quant.1726 = load float, ptr addrspace(3) %quant.1725
%quant.1727 = call float @recipe.decode(float %quant.1726)
%quant.1728 = call float @recipe.state.madd(float %quant.1701, float %quant.1723, float %quant.1727)
%quant.1729 = lshr i64 %quant.1674, 16
%quant.1730 = and i64 %quant.1729, 255
%quant.1731 = shl i64 %quant.1730, 0
%quant.1732 = or i64 0, %quant.1731
%quant.1733 = lshr i64 %quant.901, 16
%quant.1734 = and i64 %quant.1733, 255
%quant.1735 = shl i64 %quant.1734, 0
%quant.1736 = or i64 0, %quant.1735
%quant.1737 = lshr i64 %quant.901, 24
%quant.1738 = and i64 %quant.1737, 255
%quant.1739 = shl i64 %quant.1738, 8
%quant.1740 = or i64 %quant.1736, %quant.1739
%quant.1741 = trunc i64 %quant.1740 to i16
%quant.1742 = bitcast i16 %quant.1741 to half
%quant.1743 = call float @recipe.state.from.f16(half %quant.1742)
%quant.1744 = trunc i64 %quant.1732 to i8
%quant.1745 = sext i8 %quant.1744 to i64
%quant.1746 = trunc i64 %quant.1745 to i32
%quant.1747 = call float @recipe.state.from.s32(i32 %quant.1746)
%quant.1748 = call float @recipe.state.mul(float %quant.1747, float %quant.1743)
%quant.1749 = call float @recipe.model.from.state(float %quant.1748)
%quant.1750 = call float @recipe.decode(float %quant.1749)
%quant.1751 = mul i32 %stride, 30
%quant.1752 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1751
%quant.1753 = load float, ptr addrspace(3) %quant.1752
%quant.1754 = call float @recipe.decode(float %quant.1753)
%quant.1755 = call float @recipe.state.madd(float %quant.1728, float %quant.1750, float %quant.1754)
%quant.1756 = lshr i64 %quant.1674, 24
%quant.1757 = and i64 %quant.1756, 255
%quant.1758 = shl i64 %quant.1757, 0
%quant.1759 = or i64 0, %quant.1758
%quant.1760 = lshr i64 %quant.901, 16
%quant.1761 = and i64 %quant.1760, 255
%quant.1762 = shl i64 %quant.1761, 0
%quant.1763 = or i64 0, %quant.1762
%quant.1764 = lshr i64 %quant.901, 24
%quant.1765 = and i64 %quant.1764, 255
%quant.1766 = shl i64 %quant.1765, 8
%quant.1767 = or i64 %quant.1763, %quant.1766
%quant.1768 = trunc i64 %quant.1767 to i16
%quant.1769 = bitcast i16 %quant.1768 to half
%quant.1770 = call float @recipe.state.from.f16(half %quant.1769)
%quant.1771 = trunc i64 %quant.1759 to i8
%quant.1772 = sext i8 %quant.1771 to i64
%quant.1773 = trunc i64 %quant.1772 to i32
%quant.1774 = call float @recipe.state.from.s32(i32 %quant.1773)
%quant.1775 = call float @recipe.state.mul(float %quant.1774, float %quant.1770)
%quant.1776 = call float @recipe.model.from.state(float %quant.1775)
%quant.1777 = call float @recipe.decode(float %quant.1776)
%quant.1778 = mul i32 %stride, 31
%quant.1779 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1778
%quant.1780 = load float, ptr addrspace(3) %quant.1779
%quant.1781 = call float @recipe.decode(float %quant.1780)
%quant.1782 = call float @recipe.state.madd(float %quant.1755, float %quant.1777, float %quant.1781)
ret float %quant.1782
}
define internal <4 x float> @recipe_model_run4_q8_0(ptr addrspace(1) %matrix, i64 %row, i64 %k, ptr addrspace(3) %x, i32 %stride, i32 %pitch, i64 %length) #1 {
entry:
%run.row.start = mul i64 %row, %length
%index = add i64 %run.row.start, %k
%run.block = udiv i64 %index, 32
%run.offset = mul i64 %run.block, 34
%run.base = getelementptr inbounds i8, ptr addrspace(1) %matrix, i64 %run.offset
%quant.0 = call float @recipe.state.from.u1(i1 false)
%quant.1 = mul i32 %pitch, 1
%quant.2 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1
%quant.3 = mul i32 %pitch, 2
%quant.4 = getelementptr float, ptr addrspace(3) %x, i32 %quant.3
%quant.5 = mul i32 %pitch, 3
%quant.6 = getelementptr float, ptr addrspace(3) %x, i32 %quant.5
%run.address = ptrtoint ptr addrspace(1) %run.base to i64
%run.place = and i64 %run.address, 3
switch i64 %run.place, label %run.skew0 [ i64 2, label %run.skew2 ]
run.skew0:
%run.aligned0 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 -0
%quant.7 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 0
%quant.8 = load i32, ptr addrspace(1) %quant.7, align 4, !invariant.load !{}
%quant.9 = zext i32 %quant.8 to i64
%quant.10 = lshr i64 %quant.9, 16
%quant.11 = and i64 %quant.10, 255
%quant.12 = shl i64 %quant.11, 0
%quant.13 = or i64 0, %quant.12
%quant.14 = lshr i64 %quant.9, 0
%quant.15 = and i64 %quant.14, 255
%quant.16 = shl i64 %quant.15, 0
%quant.17 = or i64 0, %quant.16
%quant.18 = lshr i64 %quant.9, 8
%quant.19 = and i64 %quant.18, 255
%quant.20 = shl i64 %quant.19, 8
%quant.21 = or i64 %quant.17, %quant.20
%quant.22 = trunc i64 %quant.21 to i16
%quant.23 = bitcast i16 %quant.22 to half
%quant.24 = call float @recipe.state.from.f16(half %quant.23)
%quant.25 = trunc i64 %quant.13 to i8
%quant.26 = sext i8 %quant.25 to i64
%quant.27 = trunc i64 %quant.26 to i32
%quant.28 = call float @recipe.state.from.s32(i32 %quant.27)
%quant.29 = call float @recipe.state.mul(float %quant.28, float %quant.24)
%quant.30 = call float @recipe.model.from.state(float %quant.29)
%quant.31 = call float @recipe.decode(float %quant.30)
%quant.32 = mul i32 %stride, 0
%quant.33 = getelementptr float, ptr addrspace(3) %x, i32 %quant.32
%quant.34 = load float, ptr addrspace(3) %quant.33
%quant.35 = call float @recipe.decode(float %quant.34)
%quant.36 = call float @recipe.state.madd(float %quant.0, float %quant.31, float %quant.35)
%quant.37 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.32
%quant.38 = load float, ptr addrspace(3) %quant.37
%quant.39 = call float @recipe.decode(float %quant.38)
%quant.40 = call float @recipe.state.madd(float %quant.0, float %quant.31, float %quant.39)
%quant.41 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.32
%quant.42 = load float, ptr addrspace(3) %quant.41
%quant.43 = call float @recipe.decode(float %quant.42)
%quant.44 = call float @recipe.state.madd(float %quant.0, float %quant.31, float %quant.43)
%quant.45 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.32
%quant.46 = load float, ptr addrspace(3) %quant.45
%quant.47 = call float @recipe.decode(float %quant.46)
%quant.48 = call float @recipe.state.madd(float %quant.0, float %quant.31, float %quant.47)
%quant.49 = lshr i64 %quant.9, 24
%quant.50 = and i64 %quant.49, 255
%quant.51 = shl i64 %quant.50, 0
%quant.52 = or i64 0, %quant.51
%quant.53 = lshr i64 %quant.9, 0
%quant.54 = and i64 %quant.53, 255
%quant.55 = shl i64 %quant.54, 0
%quant.56 = or i64 0, %quant.55
%quant.57 = lshr i64 %quant.9, 8
%quant.58 = and i64 %quant.57, 255
%quant.59 = shl i64 %quant.58, 8
%quant.60 = or i64 %quant.56, %quant.59
%quant.61 = trunc i64 %quant.60 to i16
%quant.62 = bitcast i16 %quant.61 to half
%quant.63 = call float @recipe.state.from.f16(half %quant.62)
%quant.64 = trunc i64 %quant.52 to i8
%quant.65 = sext i8 %quant.64 to i64
%quant.66 = trunc i64 %quant.65 to i32
%quant.67 = call float @recipe.state.from.s32(i32 %quant.66)
%quant.68 = call float @recipe.state.mul(float %quant.67, float %quant.63)
%quant.69 = call float @recipe.model.from.state(float %quant.68)
%quant.70 = call float @recipe.decode(float %quant.69)
%quant.71 = mul i32 %stride, 1
%quant.72 = getelementptr float, ptr addrspace(3) %x, i32 %quant.71
%quant.73 = load float, ptr addrspace(3) %quant.72
%quant.74 = call float @recipe.decode(float %quant.73)
%quant.75 = call float @recipe.state.madd(float %quant.36, float %quant.70, float %quant.74)
%quant.76 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.71
%quant.77 = load float, ptr addrspace(3) %quant.76
%quant.78 = call float @recipe.decode(float %quant.77)
%quant.79 = call float @recipe.state.madd(float %quant.40, float %quant.70, float %quant.78)
%quant.80 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.71
%quant.81 = load float, ptr addrspace(3) %quant.80
%quant.82 = call float @recipe.decode(float %quant.81)
%quant.83 = call float @recipe.state.madd(float %quant.44, float %quant.70, float %quant.82)
%quant.84 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.71
%quant.85 = load float, ptr addrspace(3) %quant.84
%quant.86 = call float @recipe.decode(float %quant.85)
%quant.87 = call float @recipe.state.madd(float %quant.48, float %quant.70, float %quant.86)
%quant.88 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 4
%quant.89 = load i32, ptr addrspace(1) %quant.88, align 4, !invariant.load !{}
%quant.90 = zext i32 %quant.89 to i64
%quant.91 = lshr i64 %quant.90, 0
%quant.92 = and i64 %quant.91, 255
%quant.93 = shl i64 %quant.92, 0
%quant.94 = or i64 0, %quant.93
%quant.95 = lshr i64 %quant.9, 0
%quant.96 = and i64 %quant.95, 255
%quant.97 = shl i64 %quant.96, 0
%quant.98 = or i64 0, %quant.97
%quant.99 = lshr i64 %quant.9, 8
%quant.100 = and i64 %quant.99, 255
%quant.101 = shl i64 %quant.100, 8
%quant.102 = or i64 %quant.98, %quant.101
%quant.103 = trunc i64 %quant.102 to i16
%quant.104 = bitcast i16 %quant.103 to half
%quant.105 = call float @recipe.state.from.f16(half %quant.104)
%quant.106 = trunc i64 %quant.94 to i8
%quant.107 = sext i8 %quant.106 to i64
%quant.108 = trunc i64 %quant.107 to i32
%quant.109 = call float @recipe.state.from.s32(i32 %quant.108)
%quant.110 = call float @recipe.state.mul(float %quant.109, float %quant.105)
%quant.111 = call float @recipe.model.from.state(float %quant.110)
%quant.112 = call float @recipe.decode(float %quant.111)
%quant.113 = mul i32 %stride, 2
%quant.114 = getelementptr float, ptr addrspace(3) %x, i32 %quant.113
%quant.115 = load float, ptr addrspace(3) %quant.114
%quant.116 = call float @recipe.decode(float %quant.115)
%quant.117 = call float @recipe.state.madd(float %quant.75, float %quant.112, float %quant.116)
%quant.118 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.113
%quant.119 = load float, ptr addrspace(3) %quant.118
%quant.120 = call float @recipe.decode(float %quant.119)
%quant.121 = call float @recipe.state.madd(float %quant.79, float %quant.112, float %quant.120)
%quant.122 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.113
%quant.123 = load float, ptr addrspace(3) %quant.122
%quant.124 = call float @recipe.decode(float %quant.123)
%quant.125 = call float @recipe.state.madd(float %quant.83, float %quant.112, float %quant.124)
%quant.126 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.113
%quant.127 = load float, ptr addrspace(3) %quant.126
%quant.128 = call float @recipe.decode(float %quant.127)
%quant.129 = call float @recipe.state.madd(float %quant.87, float %quant.112, float %quant.128)
%quant.130 = lshr i64 %quant.90, 8
%quant.131 = and i64 %quant.130, 255
%quant.132 = shl i64 %quant.131, 0
%quant.133 = or i64 0, %quant.132
%quant.134 = lshr i64 %quant.9, 0
%quant.135 = and i64 %quant.134, 255
%quant.136 = shl i64 %quant.135, 0
%quant.137 = or i64 0, %quant.136
%quant.138 = lshr i64 %quant.9, 8
%quant.139 = and i64 %quant.138, 255
%quant.140 = shl i64 %quant.139, 8
%quant.141 = or i64 %quant.137, %quant.140
%quant.142 = trunc i64 %quant.141 to i16
%quant.143 = bitcast i16 %quant.142 to half
%quant.144 = call float @recipe.state.from.f16(half %quant.143)
%quant.145 = trunc i64 %quant.133 to i8
%quant.146 = sext i8 %quant.145 to i64
%quant.147 = trunc i64 %quant.146 to i32
%quant.148 = call float @recipe.state.from.s32(i32 %quant.147)
%quant.149 = call float @recipe.state.mul(float %quant.148, float %quant.144)
%quant.150 = call float @recipe.model.from.state(float %quant.149)
%quant.151 = call float @recipe.decode(float %quant.150)
%quant.152 = mul i32 %stride, 3
%quant.153 = getelementptr float, ptr addrspace(3) %x, i32 %quant.152
%quant.154 = load float, ptr addrspace(3) %quant.153
%quant.155 = call float @recipe.decode(float %quant.154)
%quant.156 = call float @recipe.state.madd(float %quant.117, float %quant.151, float %quant.155)
%quant.157 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.152
%quant.158 = load float, ptr addrspace(3) %quant.157
%quant.159 = call float @recipe.decode(float %quant.158)
%quant.160 = call float @recipe.state.madd(float %quant.121, float %quant.151, float %quant.159)
%quant.161 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.152
%quant.162 = load float, ptr addrspace(3) %quant.161
%quant.163 = call float @recipe.decode(float %quant.162)
%quant.164 = call float @recipe.state.madd(float %quant.125, float %quant.151, float %quant.163)
%quant.165 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.152
%quant.166 = load float, ptr addrspace(3) %quant.165
%quant.167 = call float @recipe.decode(float %quant.166)
%quant.168 = call float @recipe.state.madd(float %quant.129, float %quant.151, float %quant.167)
%quant.169 = lshr i64 %quant.90, 16
%quant.170 = and i64 %quant.169, 255
%quant.171 = shl i64 %quant.170, 0
%quant.172 = or i64 0, %quant.171
%quant.173 = lshr i64 %quant.9, 0
%quant.174 = and i64 %quant.173, 255
%quant.175 = shl i64 %quant.174, 0
%quant.176 = or i64 0, %quant.175
%quant.177 = lshr i64 %quant.9, 8
%quant.178 = and i64 %quant.177, 255
%quant.179 = shl i64 %quant.178, 8
%quant.180 = or i64 %quant.176, %quant.179
%quant.181 = trunc i64 %quant.180 to i16
%quant.182 = bitcast i16 %quant.181 to half
%quant.183 = call float @recipe.state.from.f16(half %quant.182)
%quant.184 = trunc i64 %quant.172 to i8
%quant.185 = sext i8 %quant.184 to i64
%quant.186 = trunc i64 %quant.185 to i32
%quant.187 = call float @recipe.state.from.s32(i32 %quant.186)
%quant.188 = call float @recipe.state.mul(float %quant.187, float %quant.183)
%quant.189 = call float @recipe.model.from.state(float %quant.188)
%quant.190 = call float @recipe.decode(float %quant.189)
%quant.191 = mul i32 %stride, 4
%quant.192 = getelementptr float, ptr addrspace(3) %x, i32 %quant.191
%quant.193 = load float, ptr addrspace(3) %quant.192
%quant.194 = call float @recipe.decode(float %quant.193)
%quant.195 = call float @recipe.state.madd(float %quant.156, float %quant.190, float %quant.194)
%quant.196 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.191
%quant.197 = load float, ptr addrspace(3) %quant.196
%quant.198 = call float @recipe.decode(float %quant.197)
%quant.199 = call float @recipe.state.madd(float %quant.160, float %quant.190, float %quant.198)
%quant.200 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.191
%quant.201 = load float, ptr addrspace(3) %quant.200
%quant.202 = call float @recipe.decode(float %quant.201)
%quant.203 = call float @recipe.state.madd(float %quant.164, float %quant.190, float %quant.202)
%quant.204 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.191
%quant.205 = load float, ptr addrspace(3) %quant.204
%quant.206 = call float @recipe.decode(float %quant.205)
%quant.207 = call float @recipe.state.madd(float %quant.168, float %quant.190, float %quant.206)
%quant.208 = lshr i64 %quant.90, 24
%quant.209 = and i64 %quant.208, 255
%quant.210 = shl i64 %quant.209, 0
%quant.211 = or i64 0, %quant.210
%quant.212 = lshr i64 %quant.9, 0
%quant.213 = and i64 %quant.212, 255
%quant.214 = shl i64 %quant.213, 0
%quant.215 = or i64 0, %quant.214
%quant.216 = lshr i64 %quant.9, 8
%quant.217 = and i64 %quant.216, 255
%quant.218 = shl i64 %quant.217, 8
%quant.219 = or i64 %quant.215, %quant.218
%quant.220 = trunc i64 %quant.219 to i16
%quant.221 = bitcast i16 %quant.220 to half
%quant.222 = call float @recipe.state.from.f16(half %quant.221)
%quant.223 = trunc i64 %quant.211 to i8
%quant.224 = sext i8 %quant.223 to i64
%quant.225 = trunc i64 %quant.224 to i32
%quant.226 = call float @recipe.state.from.s32(i32 %quant.225)
%quant.227 = call float @recipe.state.mul(float %quant.226, float %quant.222)
%quant.228 = call float @recipe.model.from.state(float %quant.227)
%quant.229 = call float @recipe.decode(float %quant.228)
%quant.230 = mul i32 %stride, 5
%quant.231 = getelementptr float, ptr addrspace(3) %x, i32 %quant.230
%quant.232 = load float, ptr addrspace(3) %quant.231
%quant.233 = call float @recipe.decode(float %quant.232)
%quant.234 = call float @recipe.state.madd(float %quant.195, float %quant.229, float %quant.233)
%quant.235 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.230
%quant.236 = load float, ptr addrspace(3) %quant.235
%quant.237 = call float @recipe.decode(float %quant.236)
%quant.238 = call float @recipe.state.madd(float %quant.199, float %quant.229, float %quant.237)
%quant.239 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.230
%quant.240 = load float, ptr addrspace(3) %quant.239
%quant.241 = call float @recipe.decode(float %quant.240)
%quant.242 = call float @recipe.state.madd(float %quant.203, float %quant.229, float %quant.241)
%quant.243 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.230
%quant.244 = load float, ptr addrspace(3) %quant.243
%quant.245 = call float @recipe.decode(float %quant.244)
%quant.246 = call float @recipe.state.madd(float %quant.207, float %quant.229, float %quant.245)
%quant.247 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 8
%quant.248 = load i32, ptr addrspace(1) %quant.247, align 4, !invariant.load !{}
%quant.249 = zext i32 %quant.248 to i64
%quant.250 = lshr i64 %quant.249, 0
%quant.251 = and i64 %quant.250, 255
%quant.252 = shl i64 %quant.251, 0
%quant.253 = or i64 0, %quant.252
%quant.254 = lshr i64 %quant.9, 0
%quant.255 = and i64 %quant.254, 255
%quant.256 = shl i64 %quant.255, 0
%quant.257 = or i64 0, %quant.256
%quant.258 = lshr i64 %quant.9, 8
%quant.259 = and i64 %quant.258, 255
%quant.260 = shl i64 %quant.259, 8
%quant.261 = or i64 %quant.257, %quant.260
%quant.262 = trunc i64 %quant.261 to i16
%quant.263 = bitcast i16 %quant.262 to half
%quant.264 = call float @recipe.state.from.f16(half %quant.263)
%quant.265 = trunc i64 %quant.253 to i8
%quant.266 = sext i8 %quant.265 to i64
%quant.267 = trunc i64 %quant.266 to i32
%quant.268 = call float @recipe.state.from.s32(i32 %quant.267)
%quant.269 = call float @recipe.state.mul(float %quant.268, float %quant.264)
%quant.270 = call float @recipe.model.from.state(float %quant.269)
%quant.271 = call float @recipe.decode(float %quant.270)
%quant.272 = mul i32 %stride, 6
%quant.273 = getelementptr float, ptr addrspace(3) %x, i32 %quant.272
%quant.274 = load float, ptr addrspace(3) %quant.273
%quant.275 = call float @recipe.decode(float %quant.274)
%quant.276 = call float @recipe.state.madd(float %quant.234, float %quant.271, float %quant.275)
%quant.277 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.272
%quant.278 = load float, ptr addrspace(3) %quant.277
%quant.279 = call float @recipe.decode(float %quant.278)
%quant.280 = call float @recipe.state.madd(float %quant.238, float %quant.271, float %quant.279)
%quant.281 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.272
%quant.282 = load float, ptr addrspace(3) %quant.281
%quant.283 = call float @recipe.decode(float %quant.282)
%quant.284 = call float @recipe.state.madd(float %quant.242, float %quant.271, float %quant.283)
%quant.285 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.272
%quant.286 = load float, ptr addrspace(3) %quant.285
%quant.287 = call float @recipe.decode(float %quant.286)
%quant.288 = call float @recipe.state.madd(float %quant.246, float %quant.271, float %quant.287)
%quant.289 = lshr i64 %quant.249, 8
%quant.290 = and i64 %quant.289, 255
%quant.291 = shl i64 %quant.290, 0
%quant.292 = or i64 0, %quant.291
%quant.293 = lshr i64 %quant.9, 0
%quant.294 = and i64 %quant.293, 255
%quant.295 = shl i64 %quant.294, 0
%quant.296 = or i64 0, %quant.295
%quant.297 = lshr i64 %quant.9, 8
%quant.298 = and i64 %quant.297, 255
%quant.299 = shl i64 %quant.298, 8
%quant.300 = or i64 %quant.296, %quant.299
%quant.301 = trunc i64 %quant.300 to i16
%quant.302 = bitcast i16 %quant.301 to half
%quant.303 = call float @recipe.state.from.f16(half %quant.302)
%quant.304 = trunc i64 %quant.292 to i8
%quant.305 = sext i8 %quant.304 to i64
%quant.306 = trunc i64 %quant.305 to i32
%quant.307 = call float @recipe.state.from.s32(i32 %quant.306)
%quant.308 = call float @recipe.state.mul(float %quant.307, float %quant.303)
%quant.309 = call float @recipe.model.from.state(float %quant.308)
%quant.310 = call float @recipe.decode(float %quant.309)
%quant.311 = mul i32 %stride, 7
%quant.312 = getelementptr float, ptr addrspace(3) %x, i32 %quant.311
%quant.313 = load float, ptr addrspace(3) %quant.312
%quant.314 = call float @recipe.decode(float %quant.313)
%quant.315 = call float @recipe.state.madd(float %quant.276, float %quant.310, float %quant.314)
%quant.316 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.311
%quant.317 = load float, ptr addrspace(3) %quant.316
%quant.318 = call float @recipe.decode(float %quant.317)
%quant.319 = call float @recipe.state.madd(float %quant.280, float %quant.310, float %quant.318)
%quant.320 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.311
%quant.321 = load float, ptr addrspace(3) %quant.320
%quant.322 = call float @recipe.decode(float %quant.321)
%quant.323 = call float @recipe.state.madd(float %quant.284, float %quant.310, float %quant.322)
%quant.324 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.311
%quant.325 = load float, ptr addrspace(3) %quant.324
%quant.326 = call float @recipe.decode(float %quant.325)
%quant.327 = call float @recipe.state.madd(float %quant.288, float %quant.310, float %quant.326)
%quant.328 = lshr i64 %quant.249, 16
%quant.329 = and i64 %quant.328, 255
%quant.330 = shl i64 %quant.329, 0
%quant.331 = or i64 0, %quant.330
%quant.332 = lshr i64 %quant.9, 0
%quant.333 = and i64 %quant.332, 255
%quant.334 = shl i64 %quant.333, 0
%quant.335 = or i64 0, %quant.334
%quant.336 = lshr i64 %quant.9, 8
%quant.337 = and i64 %quant.336, 255
%quant.338 = shl i64 %quant.337, 8
%quant.339 = or i64 %quant.335, %quant.338
%quant.340 = trunc i64 %quant.339 to i16
%quant.341 = bitcast i16 %quant.340 to half
%quant.342 = call float @recipe.state.from.f16(half %quant.341)
%quant.343 = trunc i64 %quant.331 to i8
%quant.344 = sext i8 %quant.343 to i64
%quant.345 = trunc i64 %quant.344 to i32
%quant.346 = call float @recipe.state.from.s32(i32 %quant.345)
%quant.347 = call float @recipe.state.mul(float %quant.346, float %quant.342)
%quant.348 = call float @recipe.model.from.state(float %quant.347)
%quant.349 = call float @recipe.decode(float %quant.348)
%quant.350 = mul i32 %stride, 8
%quant.351 = getelementptr float, ptr addrspace(3) %x, i32 %quant.350
%quant.352 = load float, ptr addrspace(3) %quant.351
%quant.353 = call float @recipe.decode(float %quant.352)
%quant.354 = call float @recipe.state.madd(float %quant.315, float %quant.349, float %quant.353)
%quant.355 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.350
%quant.356 = load float, ptr addrspace(3) %quant.355
%quant.357 = call float @recipe.decode(float %quant.356)
%quant.358 = call float @recipe.state.madd(float %quant.319, float %quant.349, float %quant.357)
%quant.359 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.350
%quant.360 = load float, ptr addrspace(3) %quant.359
%quant.361 = call float @recipe.decode(float %quant.360)
%quant.362 = call float @recipe.state.madd(float %quant.323, float %quant.349, float %quant.361)
%quant.363 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.350
%quant.364 = load float, ptr addrspace(3) %quant.363
%quant.365 = call float @recipe.decode(float %quant.364)
%quant.366 = call float @recipe.state.madd(float %quant.327, float %quant.349, float %quant.365)
%quant.367 = lshr i64 %quant.249, 24
%quant.368 = and i64 %quant.367, 255
%quant.369 = shl i64 %quant.368, 0
%quant.370 = or i64 0, %quant.369
%quant.371 = lshr i64 %quant.9, 0
%quant.372 = and i64 %quant.371, 255
%quant.373 = shl i64 %quant.372, 0
%quant.374 = or i64 0, %quant.373
%quant.375 = lshr i64 %quant.9, 8
%quant.376 = and i64 %quant.375, 255
%quant.377 = shl i64 %quant.376, 8
%quant.378 = or i64 %quant.374, %quant.377
%quant.379 = trunc i64 %quant.378 to i16
%quant.380 = bitcast i16 %quant.379 to half
%quant.381 = call float @recipe.state.from.f16(half %quant.380)
%quant.382 = trunc i64 %quant.370 to i8
%quant.383 = sext i8 %quant.382 to i64
%quant.384 = trunc i64 %quant.383 to i32
%quant.385 = call float @recipe.state.from.s32(i32 %quant.384)
%quant.386 = call float @recipe.state.mul(float %quant.385, float %quant.381)
%quant.387 = call float @recipe.model.from.state(float %quant.386)
%quant.388 = call float @recipe.decode(float %quant.387)
%quant.389 = mul i32 %stride, 9
%quant.390 = getelementptr float, ptr addrspace(3) %x, i32 %quant.389
%quant.391 = load float, ptr addrspace(3) %quant.390
%quant.392 = call float @recipe.decode(float %quant.391)
%quant.393 = call float @recipe.state.madd(float %quant.354, float %quant.388, float %quant.392)
%quant.394 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.389
%quant.395 = load float, ptr addrspace(3) %quant.394
%quant.396 = call float @recipe.decode(float %quant.395)
%quant.397 = call float @recipe.state.madd(float %quant.358, float %quant.388, float %quant.396)
%quant.398 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.389
%quant.399 = load float, ptr addrspace(3) %quant.398
%quant.400 = call float @recipe.decode(float %quant.399)
%quant.401 = call float @recipe.state.madd(float %quant.362, float %quant.388, float %quant.400)
%quant.402 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.389
%quant.403 = load float, ptr addrspace(3) %quant.402
%quant.404 = call float @recipe.decode(float %quant.403)
%quant.405 = call float @recipe.state.madd(float %quant.366, float %quant.388, float %quant.404)
%quant.406 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 12
%quant.407 = load i32, ptr addrspace(1) %quant.406, align 4, !invariant.load !{}
%quant.408 = zext i32 %quant.407 to i64
%quant.409 = lshr i64 %quant.408, 0
%quant.410 = and i64 %quant.409, 255
%quant.411 = shl i64 %quant.410, 0
%quant.412 = or i64 0, %quant.411
%quant.413 = lshr i64 %quant.9, 0
%quant.414 = and i64 %quant.413, 255
%quant.415 = shl i64 %quant.414, 0
%quant.416 = or i64 0, %quant.415
%quant.417 = lshr i64 %quant.9, 8
%quant.418 = and i64 %quant.417, 255
%quant.419 = shl i64 %quant.418, 8
%quant.420 = or i64 %quant.416, %quant.419
%quant.421 = trunc i64 %quant.420 to i16
%quant.422 = bitcast i16 %quant.421 to half
%quant.423 = call float @recipe.state.from.f16(half %quant.422)
%quant.424 = trunc i64 %quant.412 to i8
%quant.425 = sext i8 %quant.424 to i64
%quant.426 = trunc i64 %quant.425 to i32
%quant.427 = call float @recipe.state.from.s32(i32 %quant.426)
%quant.428 = call float @recipe.state.mul(float %quant.427, float %quant.423)
%quant.429 = call float @recipe.model.from.state(float %quant.428)
%quant.430 = call float @recipe.decode(float %quant.429)
%quant.431 = mul i32 %stride, 10
%quant.432 = getelementptr float, ptr addrspace(3) %x, i32 %quant.431
%quant.433 = load float, ptr addrspace(3) %quant.432
%quant.434 = call float @recipe.decode(float %quant.433)
%quant.435 = call float @recipe.state.madd(float %quant.393, float %quant.430, float %quant.434)
%quant.436 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.431
%quant.437 = load float, ptr addrspace(3) %quant.436
%quant.438 = call float @recipe.decode(float %quant.437)
%quant.439 = call float @recipe.state.madd(float %quant.397, float %quant.430, float %quant.438)
%quant.440 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.431
%quant.441 = load float, ptr addrspace(3) %quant.440
%quant.442 = call float @recipe.decode(float %quant.441)
%quant.443 = call float @recipe.state.madd(float %quant.401, float %quant.430, float %quant.442)
%quant.444 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.431
%quant.445 = load float, ptr addrspace(3) %quant.444
%quant.446 = call float @recipe.decode(float %quant.445)
%quant.447 = call float @recipe.state.madd(float %quant.405, float %quant.430, float %quant.446)
%quant.448 = lshr i64 %quant.408, 8
%quant.449 = and i64 %quant.448, 255
%quant.450 = shl i64 %quant.449, 0
%quant.451 = or i64 0, %quant.450
%quant.452 = lshr i64 %quant.9, 0
%quant.453 = and i64 %quant.452, 255
%quant.454 = shl i64 %quant.453, 0
%quant.455 = or i64 0, %quant.454
%quant.456 = lshr i64 %quant.9, 8
%quant.457 = and i64 %quant.456, 255
%quant.458 = shl i64 %quant.457, 8
%quant.459 = or i64 %quant.455, %quant.458
%quant.460 = trunc i64 %quant.459 to i16
%quant.461 = bitcast i16 %quant.460 to half
%quant.462 = call float @recipe.state.from.f16(half %quant.461)
%quant.463 = trunc i64 %quant.451 to i8
%quant.464 = sext i8 %quant.463 to i64
%quant.465 = trunc i64 %quant.464 to i32
%quant.466 = call float @recipe.state.from.s32(i32 %quant.465)
%quant.467 = call float @recipe.state.mul(float %quant.466, float %quant.462)
%quant.468 = call float @recipe.model.from.state(float %quant.467)
%quant.469 = call float @recipe.decode(float %quant.468)
%quant.470 = mul i32 %stride, 11
%quant.471 = getelementptr float, ptr addrspace(3) %x, i32 %quant.470
%quant.472 = load float, ptr addrspace(3) %quant.471
%quant.473 = call float @recipe.decode(float %quant.472)
%quant.474 = call float @recipe.state.madd(float %quant.435, float %quant.469, float %quant.473)
%quant.475 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.470
%quant.476 = load float, ptr addrspace(3) %quant.475
%quant.477 = call float @recipe.decode(float %quant.476)
%quant.478 = call float @recipe.state.madd(float %quant.439, float %quant.469, float %quant.477)
%quant.479 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.470
%quant.480 = load float, ptr addrspace(3) %quant.479
%quant.481 = call float @recipe.decode(float %quant.480)
%quant.482 = call float @recipe.state.madd(float %quant.443, float %quant.469, float %quant.481)
%quant.483 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.470
%quant.484 = load float, ptr addrspace(3) %quant.483
%quant.485 = call float @recipe.decode(float %quant.484)
%quant.486 = call float @recipe.state.madd(float %quant.447, float %quant.469, float %quant.485)
%quant.487 = lshr i64 %quant.408, 16
%quant.488 = and i64 %quant.487, 255
%quant.489 = shl i64 %quant.488, 0
%quant.490 = or i64 0, %quant.489
%quant.491 = lshr i64 %quant.9, 0
%quant.492 = and i64 %quant.491, 255
%quant.493 = shl i64 %quant.492, 0
%quant.494 = or i64 0, %quant.493
%quant.495 = lshr i64 %quant.9, 8
%quant.496 = and i64 %quant.495, 255
%quant.497 = shl i64 %quant.496, 8
%quant.498 = or i64 %quant.494, %quant.497
%quant.499 = trunc i64 %quant.498 to i16
%quant.500 = bitcast i16 %quant.499 to half
%quant.501 = call float @recipe.state.from.f16(half %quant.500)
%quant.502 = trunc i64 %quant.490 to i8
%quant.503 = sext i8 %quant.502 to i64
%quant.504 = trunc i64 %quant.503 to i32
%quant.505 = call float @recipe.state.from.s32(i32 %quant.504)
%quant.506 = call float @recipe.state.mul(float %quant.505, float %quant.501)
%quant.507 = call float @recipe.model.from.state(float %quant.506)
%quant.508 = call float @recipe.decode(float %quant.507)
%quant.509 = mul i32 %stride, 12
%quant.510 = getelementptr float, ptr addrspace(3) %x, i32 %quant.509
%quant.511 = load float, ptr addrspace(3) %quant.510
%quant.512 = call float @recipe.decode(float %quant.511)
%quant.513 = call float @recipe.state.madd(float %quant.474, float %quant.508, float %quant.512)
%quant.514 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.509
%quant.515 = load float, ptr addrspace(3) %quant.514
%quant.516 = call float @recipe.decode(float %quant.515)
%quant.517 = call float @recipe.state.madd(float %quant.478, float %quant.508, float %quant.516)
%quant.518 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.509
%quant.519 = load float, ptr addrspace(3) %quant.518
%quant.520 = call float @recipe.decode(float %quant.519)
%quant.521 = call float @recipe.state.madd(float %quant.482, float %quant.508, float %quant.520)
%quant.522 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.509
%quant.523 = load float, ptr addrspace(3) %quant.522
%quant.524 = call float @recipe.decode(float %quant.523)
%quant.525 = call float @recipe.state.madd(float %quant.486, float %quant.508, float %quant.524)
%quant.526 = lshr i64 %quant.408, 24
%quant.527 = and i64 %quant.526, 255
%quant.528 = shl i64 %quant.527, 0
%quant.529 = or i64 0, %quant.528
%quant.530 = lshr i64 %quant.9, 0
%quant.531 = and i64 %quant.530, 255
%quant.532 = shl i64 %quant.531, 0
%quant.533 = or i64 0, %quant.532
%quant.534 = lshr i64 %quant.9, 8
%quant.535 = and i64 %quant.534, 255
%quant.536 = shl i64 %quant.535, 8
%quant.537 = or i64 %quant.533, %quant.536
%quant.538 = trunc i64 %quant.537 to i16
%quant.539 = bitcast i16 %quant.538 to half
%quant.540 = call float @recipe.state.from.f16(half %quant.539)
%quant.541 = trunc i64 %quant.529 to i8
%quant.542 = sext i8 %quant.541 to i64
%quant.543 = trunc i64 %quant.542 to i32
%quant.544 = call float @recipe.state.from.s32(i32 %quant.543)
%quant.545 = call float @recipe.state.mul(float %quant.544, float %quant.540)
%quant.546 = call float @recipe.model.from.state(float %quant.545)
%quant.547 = call float @recipe.decode(float %quant.546)
%quant.548 = mul i32 %stride, 13
%quant.549 = getelementptr float, ptr addrspace(3) %x, i32 %quant.548
%quant.550 = load float, ptr addrspace(3) %quant.549
%quant.551 = call float @recipe.decode(float %quant.550)
%quant.552 = call float @recipe.state.madd(float %quant.513, float %quant.547, float %quant.551)
%quant.553 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.548
%quant.554 = load float, ptr addrspace(3) %quant.553
%quant.555 = call float @recipe.decode(float %quant.554)
%quant.556 = call float @recipe.state.madd(float %quant.517, float %quant.547, float %quant.555)
%quant.557 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.548
%quant.558 = load float, ptr addrspace(3) %quant.557
%quant.559 = call float @recipe.decode(float %quant.558)
%quant.560 = call float @recipe.state.madd(float %quant.521, float %quant.547, float %quant.559)
%quant.561 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.548
%quant.562 = load float, ptr addrspace(3) %quant.561
%quant.563 = call float @recipe.decode(float %quant.562)
%quant.564 = call float @recipe.state.madd(float %quant.525, float %quant.547, float %quant.563)
%quant.565 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 16
%quant.566 = load i32, ptr addrspace(1) %quant.565, align 4, !invariant.load !{}
%quant.567 = zext i32 %quant.566 to i64
%quant.568 = lshr i64 %quant.567, 0
%quant.569 = and i64 %quant.568, 255
%quant.570 = shl i64 %quant.569, 0
%quant.571 = or i64 0, %quant.570
%quant.572 = lshr i64 %quant.9, 0
%quant.573 = and i64 %quant.572, 255
%quant.574 = shl i64 %quant.573, 0
%quant.575 = or i64 0, %quant.574
%quant.576 = lshr i64 %quant.9, 8
%quant.577 = and i64 %quant.576, 255
%quant.578 = shl i64 %quant.577, 8
%quant.579 = or i64 %quant.575, %quant.578
%quant.580 = trunc i64 %quant.579 to i16
%quant.581 = bitcast i16 %quant.580 to half
%quant.582 = call float @recipe.state.from.f16(half %quant.581)
%quant.583 = trunc i64 %quant.571 to i8
%quant.584 = sext i8 %quant.583 to i64
%quant.585 = trunc i64 %quant.584 to i32
%quant.586 = call float @recipe.state.from.s32(i32 %quant.585)
%quant.587 = call float @recipe.state.mul(float %quant.586, float %quant.582)
%quant.588 = call float @recipe.model.from.state(float %quant.587)
%quant.589 = call float @recipe.decode(float %quant.588)
%quant.590 = mul i32 %stride, 14
%quant.591 = getelementptr float, ptr addrspace(3) %x, i32 %quant.590
%quant.592 = load float, ptr addrspace(3) %quant.591
%quant.593 = call float @recipe.decode(float %quant.592)
%quant.594 = call float @recipe.state.madd(float %quant.552, float %quant.589, float %quant.593)
%quant.595 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.590
%quant.596 = load float, ptr addrspace(3) %quant.595
%quant.597 = call float @recipe.decode(float %quant.596)
%quant.598 = call float @recipe.state.madd(float %quant.556, float %quant.589, float %quant.597)
%quant.599 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.590
%quant.600 = load float, ptr addrspace(3) %quant.599
%quant.601 = call float @recipe.decode(float %quant.600)
%quant.602 = call float @recipe.state.madd(float %quant.560, float %quant.589, float %quant.601)
%quant.603 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.590
%quant.604 = load float, ptr addrspace(3) %quant.603
%quant.605 = call float @recipe.decode(float %quant.604)
%quant.606 = call float @recipe.state.madd(float %quant.564, float %quant.589, float %quant.605)
%quant.607 = lshr i64 %quant.567, 8
%quant.608 = and i64 %quant.607, 255
%quant.609 = shl i64 %quant.608, 0
%quant.610 = or i64 0, %quant.609
%quant.611 = lshr i64 %quant.9, 0
%quant.612 = and i64 %quant.611, 255
%quant.613 = shl i64 %quant.612, 0
%quant.614 = or i64 0, %quant.613
%quant.615 = lshr i64 %quant.9, 8
%quant.616 = and i64 %quant.615, 255
%quant.617 = shl i64 %quant.616, 8
%quant.618 = or i64 %quant.614, %quant.617
%quant.619 = trunc i64 %quant.618 to i16
%quant.620 = bitcast i16 %quant.619 to half
%quant.621 = call float @recipe.state.from.f16(half %quant.620)
%quant.622 = trunc i64 %quant.610 to i8
%quant.623 = sext i8 %quant.622 to i64
%quant.624 = trunc i64 %quant.623 to i32
%quant.625 = call float @recipe.state.from.s32(i32 %quant.624)
%quant.626 = call float @recipe.state.mul(float %quant.625, float %quant.621)
%quant.627 = call float @recipe.model.from.state(float %quant.626)
%quant.628 = call float @recipe.decode(float %quant.627)
%quant.629 = mul i32 %stride, 15
%quant.630 = getelementptr float, ptr addrspace(3) %x, i32 %quant.629
%quant.631 = load float, ptr addrspace(3) %quant.630
%quant.632 = call float @recipe.decode(float %quant.631)
%quant.633 = call float @recipe.state.madd(float %quant.594, float %quant.628, float %quant.632)
%quant.634 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.629
%quant.635 = load float, ptr addrspace(3) %quant.634
%quant.636 = call float @recipe.decode(float %quant.635)
%quant.637 = call float @recipe.state.madd(float %quant.598, float %quant.628, float %quant.636)
%quant.638 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.629
%quant.639 = load float, ptr addrspace(3) %quant.638
%quant.640 = call float @recipe.decode(float %quant.639)
%quant.641 = call float @recipe.state.madd(float %quant.602, float %quant.628, float %quant.640)
%quant.642 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.629
%quant.643 = load float, ptr addrspace(3) %quant.642
%quant.644 = call float @recipe.decode(float %quant.643)
%quant.645 = call float @recipe.state.madd(float %quant.606, float %quant.628, float %quant.644)
%quant.646 = lshr i64 %quant.567, 16
%quant.647 = and i64 %quant.646, 255
%quant.648 = shl i64 %quant.647, 0
%quant.649 = or i64 0, %quant.648
%quant.650 = lshr i64 %quant.9, 0
%quant.651 = and i64 %quant.650, 255
%quant.652 = shl i64 %quant.651, 0
%quant.653 = or i64 0, %quant.652
%quant.654 = lshr i64 %quant.9, 8
%quant.655 = and i64 %quant.654, 255
%quant.656 = shl i64 %quant.655, 8
%quant.657 = or i64 %quant.653, %quant.656
%quant.658 = trunc i64 %quant.657 to i16
%quant.659 = bitcast i16 %quant.658 to half
%quant.660 = call float @recipe.state.from.f16(half %quant.659)
%quant.661 = trunc i64 %quant.649 to i8
%quant.662 = sext i8 %quant.661 to i64
%quant.663 = trunc i64 %quant.662 to i32
%quant.664 = call float @recipe.state.from.s32(i32 %quant.663)
%quant.665 = call float @recipe.state.mul(float %quant.664, float %quant.660)
%quant.666 = call float @recipe.model.from.state(float %quant.665)
%quant.667 = call float @recipe.decode(float %quant.666)
%quant.668 = mul i32 %stride, 16
%quant.669 = getelementptr float, ptr addrspace(3) %x, i32 %quant.668
%quant.670 = load float, ptr addrspace(3) %quant.669
%quant.671 = call float @recipe.decode(float %quant.670)
%quant.672 = call float @recipe.state.madd(float %quant.633, float %quant.667, float %quant.671)
%quant.673 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.668
%quant.674 = load float, ptr addrspace(3) %quant.673
%quant.675 = call float @recipe.decode(float %quant.674)
%quant.676 = call float @recipe.state.madd(float %quant.637, float %quant.667, float %quant.675)
%quant.677 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.668
%quant.678 = load float, ptr addrspace(3) %quant.677
%quant.679 = call float @recipe.decode(float %quant.678)
%quant.680 = call float @recipe.state.madd(float %quant.641, float %quant.667, float %quant.679)
%quant.681 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.668
%quant.682 = load float, ptr addrspace(3) %quant.681
%quant.683 = call float @recipe.decode(float %quant.682)
%quant.684 = call float @recipe.state.madd(float %quant.645, float %quant.667, float %quant.683)
%quant.685 = lshr i64 %quant.567, 24
%quant.686 = and i64 %quant.685, 255
%quant.687 = shl i64 %quant.686, 0
%quant.688 = or i64 0, %quant.687
%quant.689 = lshr i64 %quant.9, 0
%quant.690 = and i64 %quant.689, 255
%quant.691 = shl i64 %quant.690, 0
%quant.692 = or i64 0, %quant.691
%quant.693 = lshr i64 %quant.9, 8
%quant.694 = and i64 %quant.693, 255
%quant.695 = shl i64 %quant.694, 8
%quant.696 = or i64 %quant.692, %quant.695
%quant.697 = trunc i64 %quant.696 to i16
%quant.698 = bitcast i16 %quant.697 to half
%quant.699 = call float @recipe.state.from.f16(half %quant.698)
%quant.700 = trunc i64 %quant.688 to i8
%quant.701 = sext i8 %quant.700 to i64
%quant.702 = trunc i64 %quant.701 to i32
%quant.703 = call float @recipe.state.from.s32(i32 %quant.702)
%quant.704 = call float @recipe.state.mul(float %quant.703, float %quant.699)
%quant.705 = call float @recipe.model.from.state(float %quant.704)
%quant.706 = call float @recipe.decode(float %quant.705)
%quant.707 = mul i32 %stride, 17
%quant.708 = getelementptr float, ptr addrspace(3) %x, i32 %quant.707
%quant.709 = load float, ptr addrspace(3) %quant.708
%quant.710 = call float @recipe.decode(float %quant.709)
%quant.711 = call float @recipe.state.madd(float %quant.672, float %quant.706, float %quant.710)
%quant.712 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.707
%quant.713 = load float, ptr addrspace(3) %quant.712
%quant.714 = call float @recipe.decode(float %quant.713)
%quant.715 = call float @recipe.state.madd(float %quant.676, float %quant.706, float %quant.714)
%quant.716 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.707
%quant.717 = load float, ptr addrspace(3) %quant.716
%quant.718 = call float @recipe.decode(float %quant.717)
%quant.719 = call float @recipe.state.madd(float %quant.680, float %quant.706, float %quant.718)
%quant.720 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.707
%quant.721 = load float, ptr addrspace(3) %quant.720
%quant.722 = call float @recipe.decode(float %quant.721)
%quant.723 = call float @recipe.state.madd(float %quant.684, float %quant.706, float %quant.722)
%quant.724 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 20
%quant.725 = load i32, ptr addrspace(1) %quant.724, align 4, !invariant.load !{}
%quant.726 = zext i32 %quant.725 to i64
%quant.727 = lshr i64 %quant.726, 0
%quant.728 = and i64 %quant.727, 255
%quant.729 = shl i64 %quant.728, 0
%quant.730 = or i64 0, %quant.729
%quant.731 = lshr i64 %quant.9, 0
%quant.732 = and i64 %quant.731, 255
%quant.733 = shl i64 %quant.732, 0
%quant.734 = or i64 0, %quant.733
%quant.735 = lshr i64 %quant.9, 8
%quant.736 = and i64 %quant.735, 255
%quant.737 = shl i64 %quant.736, 8
%quant.738 = or i64 %quant.734, %quant.737
%quant.739 = trunc i64 %quant.738 to i16
%quant.740 = bitcast i16 %quant.739 to half
%quant.741 = call float @recipe.state.from.f16(half %quant.740)
%quant.742 = trunc i64 %quant.730 to i8
%quant.743 = sext i8 %quant.742 to i64
%quant.744 = trunc i64 %quant.743 to i32
%quant.745 = call float @recipe.state.from.s32(i32 %quant.744)
%quant.746 = call float @recipe.state.mul(float %quant.745, float %quant.741)
%quant.747 = call float @recipe.model.from.state(float %quant.746)
%quant.748 = call float @recipe.decode(float %quant.747)
%quant.749 = mul i32 %stride, 18
%quant.750 = getelementptr float, ptr addrspace(3) %x, i32 %quant.749
%quant.751 = load float, ptr addrspace(3) %quant.750
%quant.752 = call float @recipe.decode(float %quant.751)
%quant.753 = call float @recipe.state.madd(float %quant.711, float %quant.748, float %quant.752)
%quant.754 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.749
%quant.755 = load float, ptr addrspace(3) %quant.754
%quant.756 = call float @recipe.decode(float %quant.755)
%quant.757 = call float @recipe.state.madd(float %quant.715, float %quant.748, float %quant.756)
%quant.758 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.749
%quant.759 = load float, ptr addrspace(3) %quant.758
%quant.760 = call float @recipe.decode(float %quant.759)
%quant.761 = call float @recipe.state.madd(float %quant.719, float %quant.748, float %quant.760)
%quant.762 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.749
%quant.763 = load float, ptr addrspace(3) %quant.762
%quant.764 = call float @recipe.decode(float %quant.763)
%quant.765 = call float @recipe.state.madd(float %quant.723, float %quant.748, float %quant.764)
%quant.766 = lshr i64 %quant.726, 8
%quant.767 = and i64 %quant.766, 255
%quant.768 = shl i64 %quant.767, 0
%quant.769 = or i64 0, %quant.768
%quant.770 = lshr i64 %quant.9, 0
%quant.771 = and i64 %quant.770, 255
%quant.772 = shl i64 %quant.771, 0
%quant.773 = or i64 0, %quant.772
%quant.774 = lshr i64 %quant.9, 8
%quant.775 = and i64 %quant.774, 255
%quant.776 = shl i64 %quant.775, 8
%quant.777 = or i64 %quant.773, %quant.776
%quant.778 = trunc i64 %quant.777 to i16
%quant.779 = bitcast i16 %quant.778 to half
%quant.780 = call float @recipe.state.from.f16(half %quant.779)
%quant.781 = trunc i64 %quant.769 to i8
%quant.782 = sext i8 %quant.781 to i64
%quant.783 = trunc i64 %quant.782 to i32
%quant.784 = call float @recipe.state.from.s32(i32 %quant.783)
%quant.785 = call float @recipe.state.mul(float %quant.784, float %quant.780)
%quant.786 = call float @recipe.model.from.state(float %quant.785)
%quant.787 = call float @recipe.decode(float %quant.786)
%quant.788 = mul i32 %stride, 19
%quant.789 = getelementptr float, ptr addrspace(3) %x, i32 %quant.788
%quant.790 = load float, ptr addrspace(3) %quant.789
%quant.791 = call float @recipe.decode(float %quant.790)
%quant.792 = call float @recipe.state.madd(float %quant.753, float %quant.787, float %quant.791)
%quant.793 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.788
%quant.794 = load float, ptr addrspace(3) %quant.793
%quant.795 = call float @recipe.decode(float %quant.794)
%quant.796 = call float @recipe.state.madd(float %quant.757, float %quant.787, float %quant.795)
%quant.797 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.788
%quant.798 = load float, ptr addrspace(3) %quant.797
%quant.799 = call float @recipe.decode(float %quant.798)
%quant.800 = call float @recipe.state.madd(float %quant.761, float %quant.787, float %quant.799)
%quant.801 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.788
%quant.802 = load float, ptr addrspace(3) %quant.801
%quant.803 = call float @recipe.decode(float %quant.802)
%quant.804 = call float @recipe.state.madd(float %quant.765, float %quant.787, float %quant.803)
%quant.805 = lshr i64 %quant.726, 16
%quant.806 = and i64 %quant.805, 255
%quant.807 = shl i64 %quant.806, 0
%quant.808 = or i64 0, %quant.807
%quant.809 = lshr i64 %quant.9, 0
%quant.810 = and i64 %quant.809, 255
%quant.811 = shl i64 %quant.810, 0
%quant.812 = or i64 0, %quant.811
%quant.813 = lshr i64 %quant.9, 8
%quant.814 = and i64 %quant.813, 255
%quant.815 = shl i64 %quant.814, 8
%quant.816 = or i64 %quant.812, %quant.815
%quant.817 = trunc i64 %quant.816 to i16
%quant.818 = bitcast i16 %quant.817 to half
%quant.819 = call float @recipe.state.from.f16(half %quant.818)
%quant.820 = trunc i64 %quant.808 to i8
%quant.821 = sext i8 %quant.820 to i64
%quant.822 = trunc i64 %quant.821 to i32
%quant.823 = call float @recipe.state.from.s32(i32 %quant.822)
%quant.824 = call float @recipe.state.mul(float %quant.823, float %quant.819)
%quant.825 = call float @recipe.model.from.state(float %quant.824)
%quant.826 = call float @recipe.decode(float %quant.825)
%quant.827 = mul i32 %stride, 20
%quant.828 = getelementptr float, ptr addrspace(3) %x, i32 %quant.827
%quant.829 = load float, ptr addrspace(3) %quant.828
%quant.830 = call float @recipe.decode(float %quant.829)
%quant.831 = call float @recipe.state.madd(float %quant.792, float %quant.826, float %quant.830)
%quant.832 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.827
%quant.833 = load float, ptr addrspace(3) %quant.832
%quant.834 = call float @recipe.decode(float %quant.833)
%quant.835 = call float @recipe.state.madd(float %quant.796, float %quant.826, float %quant.834)
%quant.836 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.827
%quant.837 = load float, ptr addrspace(3) %quant.836
%quant.838 = call float @recipe.decode(float %quant.837)
%quant.839 = call float @recipe.state.madd(float %quant.800, float %quant.826, float %quant.838)
%quant.840 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.827
%quant.841 = load float, ptr addrspace(3) %quant.840
%quant.842 = call float @recipe.decode(float %quant.841)
%quant.843 = call float @recipe.state.madd(float %quant.804, float %quant.826, float %quant.842)
%quant.844 = lshr i64 %quant.726, 24
%quant.845 = and i64 %quant.844, 255
%quant.846 = shl i64 %quant.845, 0
%quant.847 = or i64 0, %quant.846
%quant.848 = lshr i64 %quant.9, 0
%quant.849 = and i64 %quant.848, 255
%quant.850 = shl i64 %quant.849, 0
%quant.851 = or i64 0, %quant.850
%quant.852 = lshr i64 %quant.9, 8
%quant.853 = and i64 %quant.852, 255
%quant.854 = shl i64 %quant.853, 8
%quant.855 = or i64 %quant.851, %quant.854
%quant.856 = trunc i64 %quant.855 to i16
%quant.857 = bitcast i16 %quant.856 to half
%quant.858 = call float @recipe.state.from.f16(half %quant.857)
%quant.859 = trunc i64 %quant.847 to i8
%quant.860 = sext i8 %quant.859 to i64
%quant.861 = trunc i64 %quant.860 to i32
%quant.862 = call float @recipe.state.from.s32(i32 %quant.861)
%quant.863 = call float @recipe.state.mul(float %quant.862, float %quant.858)
%quant.864 = call float @recipe.model.from.state(float %quant.863)
%quant.865 = call float @recipe.decode(float %quant.864)
%quant.866 = mul i32 %stride, 21
%quant.867 = getelementptr float, ptr addrspace(3) %x, i32 %quant.866
%quant.868 = load float, ptr addrspace(3) %quant.867
%quant.869 = call float @recipe.decode(float %quant.868)
%quant.870 = call float @recipe.state.madd(float %quant.831, float %quant.865, float %quant.869)
%quant.871 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.866
%quant.872 = load float, ptr addrspace(3) %quant.871
%quant.873 = call float @recipe.decode(float %quant.872)
%quant.874 = call float @recipe.state.madd(float %quant.835, float %quant.865, float %quant.873)
%quant.875 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.866
%quant.876 = load float, ptr addrspace(3) %quant.875
%quant.877 = call float @recipe.decode(float %quant.876)
%quant.878 = call float @recipe.state.madd(float %quant.839, float %quant.865, float %quant.877)
%quant.879 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.866
%quant.880 = load float, ptr addrspace(3) %quant.879
%quant.881 = call float @recipe.decode(float %quant.880)
%quant.882 = call float @recipe.state.madd(float %quant.843, float %quant.865, float %quant.881)
%quant.883 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 24
%quant.884 = load i32, ptr addrspace(1) %quant.883, align 4, !invariant.load !{}
%quant.885 = zext i32 %quant.884 to i64
%quant.886 = lshr i64 %quant.885, 0
%quant.887 = and i64 %quant.886, 255
%quant.888 = shl i64 %quant.887, 0
%quant.889 = or i64 0, %quant.888
%quant.890 = lshr i64 %quant.9, 0
%quant.891 = and i64 %quant.890, 255
%quant.892 = shl i64 %quant.891, 0
%quant.893 = or i64 0, %quant.892
%quant.894 = lshr i64 %quant.9, 8
%quant.895 = and i64 %quant.894, 255
%quant.896 = shl i64 %quant.895, 8
%quant.897 = or i64 %quant.893, %quant.896
%quant.898 = trunc i64 %quant.897 to i16
%quant.899 = bitcast i16 %quant.898 to half
%quant.900 = call float @recipe.state.from.f16(half %quant.899)
%quant.901 = trunc i64 %quant.889 to i8
%quant.902 = sext i8 %quant.901 to i64
%quant.903 = trunc i64 %quant.902 to i32
%quant.904 = call float @recipe.state.from.s32(i32 %quant.903)
%quant.905 = call float @recipe.state.mul(float %quant.904, float %quant.900)
%quant.906 = call float @recipe.model.from.state(float %quant.905)
%quant.907 = call float @recipe.decode(float %quant.906)
%quant.908 = mul i32 %stride, 22
%quant.909 = getelementptr float, ptr addrspace(3) %x, i32 %quant.908
%quant.910 = load float, ptr addrspace(3) %quant.909
%quant.911 = call float @recipe.decode(float %quant.910)
%quant.912 = call float @recipe.state.madd(float %quant.870, float %quant.907, float %quant.911)
%quant.913 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.908
%quant.914 = load float, ptr addrspace(3) %quant.913
%quant.915 = call float @recipe.decode(float %quant.914)
%quant.916 = call float @recipe.state.madd(float %quant.874, float %quant.907, float %quant.915)
%quant.917 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.908
%quant.918 = load float, ptr addrspace(3) %quant.917
%quant.919 = call float @recipe.decode(float %quant.918)
%quant.920 = call float @recipe.state.madd(float %quant.878, float %quant.907, float %quant.919)
%quant.921 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.908
%quant.922 = load float, ptr addrspace(3) %quant.921
%quant.923 = call float @recipe.decode(float %quant.922)
%quant.924 = call float @recipe.state.madd(float %quant.882, float %quant.907, float %quant.923)
%quant.925 = lshr i64 %quant.885, 8
%quant.926 = and i64 %quant.925, 255
%quant.927 = shl i64 %quant.926, 0
%quant.928 = or i64 0, %quant.927
%quant.929 = lshr i64 %quant.9, 0
%quant.930 = and i64 %quant.929, 255
%quant.931 = shl i64 %quant.930, 0
%quant.932 = or i64 0, %quant.931
%quant.933 = lshr i64 %quant.9, 8
%quant.934 = and i64 %quant.933, 255
%quant.935 = shl i64 %quant.934, 8
%quant.936 = or i64 %quant.932, %quant.935
%quant.937 = trunc i64 %quant.936 to i16
%quant.938 = bitcast i16 %quant.937 to half
%quant.939 = call float @recipe.state.from.f16(half %quant.938)
%quant.940 = trunc i64 %quant.928 to i8
%quant.941 = sext i8 %quant.940 to i64
%quant.942 = trunc i64 %quant.941 to i32
%quant.943 = call float @recipe.state.from.s32(i32 %quant.942)
%quant.944 = call float @recipe.state.mul(float %quant.943, float %quant.939)
%quant.945 = call float @recipe.model.from.state(float %quant.944)
%quant.946 = call float @recipe.decode(float %quant.945)
%quant.947 = mul i32 %stride, 23
%quant.948 = getelementptr float, ptr addrspace(3) %x, i32 %quant.947
%quant.949 = load float, ptr addrspace(3) %quant.948
%quant.950 = call float @recipe.decode(float %quant.949)
%quant.951 = call float @recipe.state.madd(float %quant.912, float %quant.946, float %quant.950)
%quant.952 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.947
%quant.953 = load float, ptr addrspace(3) %quant.952
%quant.954 = call float @recipe.decode(float %quant.953)
%quant.955 = call float @recipe.state.madd(float %quant.916, float %quant.946, float %quant.954)
%quant.956 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.947
%quant.957 = load float, ptr addrspace(3) %quant.956
%quant.958 = call float @recipe.decode(float %quant.957)
%quant.959 = call float @recipe.state.madd(float %quant.920, float %quant.946, float %quant.958)
%quant.960 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.947
%quant.961 = load float, ptr addrspace(3) %quant.960
%quant.962 = call float @recipe.decode(float %quant.961)
%quant.963 = call float @recipe.state.madd(float %quant.924, float %quant.946, float %quant.962)
%quant.964 = lshr i64 %quant.885, 16
%quant.965 = and i64 %quant.964, 255
%quant.966 = shl i64 %quant.965, 0
%quant.967 = or i64 0, %quant.966
%quant.968 = lshr i64 %quant.9, 0
%quant.969 = and i64 %quant.968, 255
%quant.970 = shl i64 %quant.969, 0
%quant.971 = or i64 0, %quant.970
%quant.972 = lshr i64 %quant.9, 8
%quant.973 = and i64 %quant.972, 255
%quant.974 = shl i64 %quant.973, 8
%quant.975 = or i64 %quant.971, %quant.974
%quant.976 = trunc i64 %quant.975 to i16
%quant.977 = bitcast i16 %quant.976 to half
%quant.978 = call float @recipe.state.from.f16(half %quant.977)
%quant.979 = trunc i64 %quant.967 to i8
%quant.980 = sext i8 %quant.979 to i64
%quant.981 = trunc i64 %quant.980 to i32
%quant.982 = call float @recipe.state.from.s32(i32 %quant.981)
%quant.983 = call float @recipe.state.mul(float %quant.982, float %quant.978)
%quant.984 = call float @recipe.model.from.state(float %quant.983)
%quant.985 = call float @recipe.decode(float %quant.984)
%quant.986 = mul i32 %stride, 24
%quant.987 = getelementptr float, ptr addrspace(3) %x, i32 %quant.986
%quant.988 = load float, ptr addrspace(3) %quant.987
%quant.989 = call float @recipe.decode(float %quant.988)
%quant.990 = call float @recipe.state.madd(float %quant.951, float %quant.985, float %quant.989)
%quant.991 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.986
%quant.992 = load float, ptr addrspace(3) %quant.991
%quant.993 = call float @recipe.decode(float %quant.992)
%quant.994 = call float @recipe.state.madd(float %quant.955, float %quant.985, float %quant.993)
%quant.995 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.986
%quant.996 = load float, ptr addrspace(3) %quant.995
%quant.997 = call float @recipe.decode(float %quant.996)
%quant.998 = call float @recipe.state.madd(float %quant.959, float %quant.985, float %quant.997)
%quant.999 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.986
%quant.1000 = load float, ptr addrspace(3) %quant.999
%quant.1001 = call float @recipe.decode(float %quant.1000)
%quant.1002 = call float @recipe.state.madd(float %quant.963, float %quant.985, float %quant.1001)
%quant.1003 = lshr i64 %quant.885, 24
%quant.1004 = and i64 %quant.1003, 255
%quant.1005 = shl i64 %quant.1004, 0
%quant.1006 = or i64 0, %quant.1005
%quant.1007 = lshr i64 %quant.9, 0
%quant.1008 = and i64 %quant.1007, 255
%quant.1009 = shl i64 %quant.1008, 0
%quant.1010 = or i64 0, %quant.1009
%quant.1011 = lshr i64 %quant.9, 8
%quant.1012 = and i64 %quant.1011, 255
%quant.1013 = shl i64 %quant.1012, 8
%quant.1014 = or i64 %quant.1010, %quant.1013
%quant.1015 = trunc i64 %quant.1014 to i16
%quant.1016 = bitcast i16 %quant.1015 to half
%quant.1017 = call float @recipe.state.from.f16(half %quant.1016)
%quant.1018 = trunc i64 %quant.1006 to i8
%quant.1019 = sext i8 %quant.1018 to i64
%quant.1020 = trunc i64 %quant.1019 to i32
%quant.1021 = call float @recipe.state.from.s32(i32 %quant.1020)
%quant.1022 = call float @recipe.state.mul(float %quant.1021, float %quant.1017)
%quant.1023 = call float @recipe.model.from.state(float %quant.1022)
%quant.1024 = call float @recipe.decode(float %quant.1023)
%quant.1025 = mul i32 %stride, 25
%quant.1026 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1025
%quant.1027 = load float, ptr addrspace(3) %quant.1026
%quant.1028 = call float @recipe.decode(float %quant.1027)
%quant.1029 = call float @recipe.state.madd(float %quant.990, float %quant.1024, float %quant.1028)
%quant.1030 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1025
%quant.1031 = load float, ptr addrspace(3) %quant.1030
%quant.1032 = call float @recipe.decode(float %quant.1031)
%quant.1033 = call float @recipe.state.madd(float %quant.994, float %quant.1024, float %quant.1032)
%quant.1034 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1025
%quant.1035 = load float, ptr addrspace(3) %quant.1034
%quant.1036 = call float @recipe.decode(float %quant.1035)
%quant.1037 = call float @recipe.state.madd(float %quant.998, float %quant.1024, float %quant.1036)
%quant.1038 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1025
%quant.1039 = load float, ptr addrspace(3) %quant.1038
%quant.1040 = call float @recipe.decode(float %quant.1039)
%quant.1041 = call float @recipe.state.madd(float %quant.1002, float %quant.1024, float %quant.1040)
%quant.1042 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 28
%quant.1043 = load i32, ptr addrspace(1) %quant.1042, align 4, !invariant.load !{}
%quant.1044 = zext i32 %quant.1043 to i64
%quant.1045 = lshr i64 %quant.1044, 0
%quant.1046 = and i64 %quant.1045, 255
%quant.1047 = shl i64 %quant.1046, 0
%quant.1048 = or i64 0, %quant.1047
%quant.1049 = lshr i64 %quant.9, 0
%quant.1050 = and i64 %quant.1049, 255
%quant.1051 = shl i64 %quant.1050, 0
%quant.1052 = or i64 0, %quant.1051
%quant.1053 = lshr i64 %quant.9, 8
%quant.1054 = and i64 %quant.1053, 255
%quant.1055 = shl i64 %quant.1054, 8
%quant.1056 = or i64 %quant.1052, %quant.1055
%quant.1057 = trunc i64 %quant.1056 to i16
%quant.1058 = bitcast i16 %quant.1057 to half
%quant.1059 = call float @recipe.state.from.f16(half %quant.1058)
%quant.1060 = trunc i64 %quant.1048 to i8
%quant.1061 = sext i8 %quant.1060 to i64
%quant.1062 = trunc i64 %quant.1061 to i32
%quant.1063 = call float @recipe.state.from.s32(i32 %quant.1062)
%quant.1064 = call float @recipe.state.mul(float %quant.1063, float %quant.1059)
%quant.1065 = call float @recipe.model.from.state(float %quant.1064)
%quant.1066 = call float @recipe.decode(float %quant.1065)
%quant.1067 = mul i32 %stride, 26
%quant.1068 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1067
%quant.1069 = load float, ptr addrspace(3) %quant.1068
%quant.1070 = call float @recipe.decode(float %quant.1069)
%quant.1071 = call float @recipe.state.madd(float %quant.1029, float %quant.1066, float %quant.1070)
%quant.1072 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1067
%quant.1073 = load float, ptr addrspace(3) %quant.1072
%quant.1074 = call float @recipe.decode(float %quant.1073)
%quant.1075 = call float @recipe.state.madd(float %quant.1033, float %quant.1066, float %quant.1074)
%quant.1076 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1067
%quant.1077 = load float, ptr addrspace(3) %quant.1076
%quant.1078 = call float @recipe.decode(float %quant.1077)
%quant.1079 = call float @recipe.state.madd(float %quant.1037, float %quant.1066, float %quant.1078)
%quant.1080 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1067
%quant.1081 = load float, ptr addrspace(3) %quant.1080
%quant.1082 = call float @recipe.decode(float %quant.1081)
%quant.1083 = call float @recipe.state.madd(float %quant.1041, float %quant.1066, float %quant.1082)
%quant.1084 = lshr i64 %quant.1044, 8
%quant.1085 = and i64 %quant.1084, 255
%quant.1086 = shl i64 %quant.1085, 0
%quant.1087 = or i64 0, %quant.1086
%quant.1088 = lshr i64 %quant.9, 0
%quant.1089 = and i64 %quant.1088, 255
%quant.1090 = shl i64 %quant.1089, 0
%quant.1091 = or i64 0, %quant.1090
%quant.1092 = lshr i64 %quant.9, 8
%quant.1093 = and i64 %quant.1092, 255
%quant.1094 = shl i64 %quant.1093, 8
%quant.1095 = or i64 %quant.1091, %quant.1094
%quant.1096 = trunc i64 %quant.1095 to i16
%quant.1097 = bitcast i16 %quant.1096 to half
%quant.1098 = call float @recipe.state.from.f16(half %quant.1097)
%quant.1099 = trunc i64 %quant.1087 to i8
%quant.1100 = sext i8 %quant.1099 to i64
%quant.1101 = trunc i64 %quant.1100 to i32
%quant.1102 = call float @recipe.state.from.s32(i32 %quant.1101)
%quant.1103 = call float @recipe.state.mul(float %quant.1102, float %quant.1098)
%quant.1104 = call float @recipe.model.from.state(float %quant.1103)
%quant.1105 = call float @recipe.decode(float %quant.1104)
%quant.1106 = mul i32 %stride, 27
%quant.1107 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1106
%quant.1108 = load float, ptr addrspace(3) %quant.1107
%quant.1109 = call float @recipe.decode(float %quant.1108)
%quant.1110 = call float @recipe.state.madd(float %quant.1071, float %quant.1105, float %quant.1109)
%quant.1111 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1106
%quant.1112 = load float, ptr addrspace(3) %quant.1111
%quant.1113 = call float @recipe.decode(float %quant.1112)
%quant.1114 = call float @recipe.state.madd(float %quant.1075, float %quant.1105, float %quant.1113)
%quant.1115 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1106
%quant.1116 = load float, ptr addrspace(3) %quant.1115
%quant.1117 = call float @recipe.decode(float %quant.1116)
%quant.1118 = call float @recipe.state.madd(float %quant.1079, float %quant.1105, float %quant.1117)
%quant.1119 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1106
%quant.1120 = load float, ptr addrspace(3) %quant.1119
%quant.1121 = call float @recipe.decode(float %quant.1120)
%quant.1122 = call float @recipe.state.madd(float %quant.1083, float %quant.1105, float %quant.1121)
%quant.1123 = lshr i64 %quant.1044, 16
%quant.1124 = and i64 %quant.1123, 255
%quant.1125 = shl i64 %quant.1124, 0
%quant.1126 = or i64 0, %quant.1125
%quant.1127 = lshr i64 %quant.9, 0
%quant.1128 = and i64 %quant.1127, 255
%quant.1129 = shl i64 %quant.1128, 0
%quant.1130 = or i64 0, %quant.1129
%quant.1131 = lshr i64 %quant.9, 8
%quant.1132 = and i64 %quant.1131, 255
%quant.1133 = shl i64 %quant.1132, 8
%quant.1134 = or i64 %quant.1130, %quant.1133
%quant.1135 = trunc i64 %quant.1134 to i16
%quant.1136 = bitcast i16 %quant.1135 to half
%quant.1137 = call float @recipe.state.from.f16(half %quant.1136)
%quant.1138 = trunc i64 %quant.1126 to i8
%quant.1139 = sext i8 %quant.1138 to i64
%quant.1140 = trunc i64 %quant.1139 to i32
%quant.1141 = call float @recipe.state.from.s32(i32 %quant.1140)
%quant.1142 = call float @recipe.state.mul(float %quant.1141, float %quant.1137)
%quant.1143 = call float @recipe.model.from.state(float %quant.1142)
%quant.1144 = call float @recipe.decode(float %quant.1143)
%quant.1145 = mul i32 %stride, 28
%quant.1146 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1145
%quant.1147 = load float, ptr addrspace(3) %quant.1146
%quant.1148 = call float @recipe.decode(float %quant.1147)
%quant.1149 = call float @recipe.state.madd(float %quant.1110, float %quant.1144, float %quant.1148)
%quant.1150 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1145
%quant.1151 = load float, ptr addrspace(3) %quant.1150
%quant.1152 = call float @recipe.decode(float %quant.1151)
%quant.1153 = call float @recipe.state.madd(float %quant.1114, float %quant.1144, float %quant.1152)
%quant.1154 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1145
%quant.1155 = load float, ptr addrspace(3) %quant.1154
%quant.1156 = call float @recipe.decode(float %quant.1155)
%quant.1157 = call float @recipe.state.madd(float %quant.1118, float %quant.1144, float %quant.1156)
%quant.1158 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1145
%quant.1159 = load float, ptr addrspace(3) %quant.1158
%quant.1160 = call float @recipe.decode(float %quant.1159)
%quant.1161 = call float @recipe.state.madd(float %quant.1122, float %quant.1144, float %quant.1160)
%quant.1162 = lshr i64 %quant.1044, 24
%quant.1163 = and i64 %quant.1162, 255
%quant.1164 = shl i64 %quant.1163, 0
%quant.1165 = or i64 0, %quant.1164
%quant.1166 = lshr i64 %quant.9, 0
%quant.1167 = and i64 %quant.1166, 255
%quant.1168 = shl i64 %quant.1167, 0
%quant.1169 = or i64 0, %quant.1168
%quant.1170 = lshr i64 %quant.9, 8
%quant.1171 = and i64 %quant.1170, 255
%quant.1172 = shl i64 %quant.1171, 8
%quant.1173 = or i64 %quant.1169, %quant.1172
%quant.1174 = trunc i64 %quant.1173 to i16
%quant.1175 = bitcast i16 %quant.1174 to half
%quant.1176 = call float @recipe.state.from.f16(half %quant.1175)
%quant.1177 = trunc i64 %quant.1165 to i8
%quant.1178 = sext i8 %quant.1177 to i64
%quant.1179 = trunc i64 %quant.1178 to i32
%quant.1180 = call float @recipe.state.from.s32(i32 %quant.1179)
%quant.1181 = call float @recipe.state.mul(float %quant.1180, float %quant.1176)
%quant.1182 = call float @recipe.model.from.state(float %quant.1181)
%quant.1183 = call float @recipe.decode(float %quant.1182)
%quant.1184 = mul i32 %stride, 29
%quant.1185 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1184
%quant.1186 = load float, ptr addrspace(3) %quant.1185
%quant.1187 = call float @recipe.decode(float %quant.1186)
%quant.1188 = call float @recipe.state.madd(float %quant.1149, float %quant.1183, float %quant.1187)
%quant.1189 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1184
%quant.1190 = load float, ptr addrspace(3) %quant.1189
%quant.1191 = call float @recipe.decode(float %quant.1190)
%quant.1192 = call float @recipe.state.madd(float %quant.1153, float %quant.1183, float %quant.1191)
%quant.1193 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1184
%quant.1194 = load float, ptr addrspace(3) %quant.1193
%quant.1195 = call float @recipe.decode(float %quant.1194)
%quant.1196 = call float @recipe.state.madd(float %quant.1157, float %quant.1183, float %quant.1195)
%quant.1197 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1184
%quant.1198 = load float, ptr addrspace(3) %quant.1197
%quant.1199 = call float @recipe.decode(float %quant.1198)
%quant.1200 = call float @recipe.state.madd(float %quant.1161, float %quant.1183, float %quant.1199)
%quant.1201 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned0, i64 32
%quant.1202 = load i32, ptr addrspace(1) %quant.1201, align 4, !invariant.load !{}
%quant.1203 = zext i32 %quant.1202 to i64
%quant.1204 = lshr i64 %quant.1203, 0
%quant.1205 = and i64 %quant.1204, 255
%quant.1206 = shl i64 %quant.1205, 0
%quant.1207 = or i64 0, %quant.1206
%quant.1208 = lshr i64 %quant.9, 0
%quant.1209 = and i64 %quant.1208, 255
%quant.1210 = shl i64 %quant.1209, 0
%quant.1211 = or i64 0, %quant.1210
%quant.1212 = lshr i64 %quant.9, 8
%quant.1213 = and i64 %quant.1212, 255
%quant.1214 = shl i64 %quant.1213, 8
%quant.1215 = or i64 %quant.1211, %quant.1214
%quant.1216 = trunc i64 %quant.1215 to i16
%quant.1217 = bitcast i16 %quant.1216 to half
%quant.1218 = call float @recipe.state.from.f16(half %quant.1217)
%quant.1219 = trunc i64 %quant.1207 to i8
%quant.1220 = sext i8 %quant.1219 to i64
%quant.1221 = trunc i64 %quant.1220 to i32
%quant.1222 = call float @recipe.state.from.s32(i32 %quant.1221)
%quant.1223 = call float @recipe.state.mul(float %quant.1222, float %quant.1218)
%quant.1224 = call float @recipe.model.from.state(float %quant.1223)
%quant.1225 = call float @recipe.decode(float %quant.1224)
%quant.1226 = mul i32 %stride, 30
%quant.1227 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1226
%quant.1228 = load float, ptr addrspace(3) %quant.1227
%quant.1229 = call float @recipe.decode(float %quant.1228)
%quant.1230 = call float @recipe.state.madd(float %quant.1188, float %quant.1225, float %quant.1229)
%quant.1231 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1226
%quant.1232 = load float, ptr addrspace(3) %quant.1231
%quant.1233 = call float @recipe.decode(float %quant.1232)
%quant.1234 = call float @recipe.state.madd(float %quant.1192, float %quant.1225, float %quant.1233)
%quant.1235 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1226
%quant.1236 = load float, ptr addrspace(3) %quant.1235
%quant.1237 = call float @recipe.decode(float %quant.1236)
%quant.1238 = call float @recipe.state.madd(float %quant.1196, float %quant.1225, float %quant.1237)
%quant.1239 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1226
%quant.1240 = load float, ptr addrspace(3) %quant.1239
%quant.1241 = call float @recipe.decode(float %quant.1240)
%quant.1242 = call float @recipe.state.madd(float %quant.1200, float %quant.1225, float %quant.1241)
%quant.1243 = lshr i64 %quant.1203, 8
%quant.1244 = and i64 %quant.1243, 255
%quant.1245 = shl i64 %quant.1244, 0
%quant.1246 = or i64 0, %quant.1245
%quant.1247 = lshr i64 %quant.9, 0
%quant.1248 = and i64 %quant.1247, 255
%quant.1249 = shl i64 %quant.1248, 0
%quant.1250 = or i64 0, %quant.1249
%quant.1251 = lshr i64 %quant.9, 8
%quant.1252 = and i64 %quant.1251, 255
%quant.1253 = shl i64 %quant.1252, 8
%quant.1254 = or i64 %quant.1250, %quant.1253
%quant.1255 = trunc i64 %quant.1254 to i16
%quant.1256 = bitcast i16 %quant.1255 to half
%quant.1257 = call float @recipe.state.from.f16(half %quant.1256)
%quant.1258 = trunc i64 %quant.1246 to i8
%quant.1259 = sext i8 %quant.1258 to i64
%quant.1260 = trunc i64 %quant.1259 to i32
%quant.1261 = call float @recipe.state.from.s32(i32 %quant.1260)
%quant.1262 = call float @recipe.state.mul(float %quant.1261, float %quant.1257)
%quant.1263 = call float @recipe.model.from.state(float %quant.1262)
%quant.1264 = call float @recipe.decode(float %quant.1263)
%quant.1265 = mul i32 %stride, 31
%quant.1266 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1265
%quant.1267 = load float, ptr addrspace(3) %quant.1266
%quant.1268 = call float @recipe.decode(float %quant.1267)
%quant.1269 = call float @recipe.state.madd(float %quant.1230, float %quant.1264, float %quant.1268)
%quant.1270 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1265
%quant.1271 = load float, ptr addrspace(3) %quant.1270
%quant.1272 = call float @recipe.decode(float %quant.1271)
%quant.1273 = call float @recipe.state.madd(float %quant.1234, float %quant.1264, float %quant.1272)
%quant.1274 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1265
%quant.1275 = load float, ptr addrspace(3) %quant.1274
%quant.1276 = call float @recipe.decode(float %quant.1275)
%quant.1277 = call float @recipe.state.madd(float %quant.1238, float %quant.1264, float %quant.1276)
%quant.1278 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1265
%quant.1279 = load float, ptr addrspace(3) %quant.1278
%quant.1280 = call float @recipe.decode(float %quant.1279)
%quant.1281 = call float @recipe.state.madd(float %quant.1242, float %quant.1264, float %quant.1280)
%quant.1282 = insertelement <4 x float> poison, float %quant.1269, i32 0
%quant.1283 = insertelement <4 x float> %quant.1282, float %quant.1273, i32 1
%quant.1284 = insertelement <4 x float> %quant.1283, float %quant.1277, i32 2
%quant.1285 = insertelement <4 x float> %quant.1284, float %quant.1281, i32 3
ret <4 x float> %quant.1285
run.skew2:
%run.aligned2 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 -2
%quant.1286 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 4
%quant.1287 = load i32, ptr addrspace(1) %quant.1286, align 4, !invariant.load !{}
%quant.1288 = zext i32 %quant.1287 to i64
%quant.1289 = lshr i64 %quant.1288, 0
%quant.1290 = and i64 %quant.1289, 255
%quant.1291 = shl i64 %quant.1290, 0
%quant.1292 = or i64 0, %quant.1291
%quant.1293 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 0
%quant.1294 = load i32, ptr addrspace(1) %quant.1293, align 4, !invariant.load !{}
%quant.1295 = zext i32 %quant.1294 to i64
%quant.1296 = lshr i64 %quant.1295, 16
%quant.1297 = and i64 %quant.1296, 255
%quant.1298 = shl i64 %quant.1297, 0
%quant.1299 = or i64 0, %quant.1298
%quant.1300 = lshr i64 %quant.1295, 24
%quant.1301 = and i64 %quant.1300, 255
%quant.1302 = shl i64 %quant.1301, 8
%quant.1303 = or i64 %quant.1299, %quant.1302
%quant.1304 = trunc i64 %quant.1303 to i16
%quant.1305 = bitcast i16 %quant.1304 to half
%quant.1306 = call float @recipe.state.from.f16(half %quant.1305)
%quant.1307 = trunc i64 %quant.1292 to i8
%quant.1308 = sext i8 %quant.1307 to i64
%quant.1309 = trunc i64 %quant.1308 to i32
%quant.1310 = call float @recipe.state.from.s32(i32 %quant.1309)
%quant.1311 = call float @recipe.state.mul(float %quant.1310, float %quant.1306)
%quant.1312 = call float @recipe.model.from.state(float %quant.1311)
%quant.1313 = call float @recipe.decode(float %quant.1312)
%quant.1314 = mul i32 %stride, 0
%quant.1315 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1314
%quant.1316 = load float, ptr addrspace(3) %quant.1315
%quant.1317 = call float @recipe.decode(float %quant.1316)
%quant.1318 = call float @recipe.state.madd(float %quant.0, float %quant.1313, float %quant.1317)
%quant.1319 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1314
%quant.1320 = load float, ptr addrspace(3) %quant.1319
%quant.1321 = call float @recipe.decode(float %quant.1320)
%quant.1322 = call float @recipe.state.madd(float %quant.0, float %quant.1313, float %quant.1321)
%quant.1323 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1314
%quant.1324 = load float, ptr addrspace(3) %quant.1323
%quant.1325 = call float @recipe.decode(float %quant.1324)
%quant.1326 = call float @recipe.state.madd(float %quant.0, float %quant.1313, float %quant.1325)
%quant.1327 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1314
%quant.1328 = load float, ptr addrspace(3) %quant.1327
%quant.1329 = call float @recipe.decode(float %quant.1328)
%quant.1330 = call float @recipe.state.madd(float %quant.0, float %quant.1313, float %quant.1329)
%quant.1331 = lshr i64 %quant.1288, 8
%quant.1332 = and i64 %quant.1331, 255
%quant.1333 = shl i64 %quant.1332, 0
%quant.1334 = or i64 0, %quant.1333
%quant.1335 = lshr i64 %quant.1295, 16
%quant.1336 = and i64 %quant.1335, 255
%quant.1337 = shl i64 %quant.1336, 0
%quant.1338 = or i64 0, %quant.1337
%quant.1339 = lshr i64 %quant.1295, 24
%quant.1340 = and i64 %quant.1339, 255
%quant.1341 = shl i64 %quant.1340, 8
%quant.1342 = or i64 %quant.1338, %quant.1341
%quant.1343 = trunc i64 %quant.1342 to i16
%quant.1344 = bitcast i16 %quant.1343 to half
%quant.1345 = call float @recipe.state.from.f16(half %quant.1344)
%quant.1346 = trunc i64 %quant.1334 to i8
%quant.1347 = sext i8 %quant.1346 to i64
%quant.1348 = trunc i64 %quant.1347 to i32
%quant.1349 = call float @recipe.state.from.s32(i32 %quant.1348)
%quant.1350 = call float @recipe.state.mul(float %quant.1349, float %quant.1345)
%quant.1351 = call float @recipe.model.from.state(float %quant.1350)
%quant.1352 = call float @recipe.decode(float %quant.1351)
%quant.1353 = mul i32 %stride, 1
%quant.1354 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1353
%quant.1355 = load float, ptr addrspace(3) %quant.1354
%quant.1356 = call float @recipe.decode(float %quant.1355)
%quant.1357 = call float @recipe.state.madd(float %quant.1318, float %quant.1352, float %quant.1356)
%quant.1358 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1353
%quant.1359 = load float, ptr addrspace(3) %quant.1358
%quant.1360 = call float @recipe.decode(float %quant.1359)
%quant.1361 = call float @recipe.state.madd(float %quant.1322, float %quant.1352, float %quant.1360)
%quant.1362 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1353
%quant.1363 = load float, ptr addrspace(3) %quant.1362
%quant.1364 = call float @recipe.decode(float %quant.1363)
%quant.1365 = call float @recipe.state.madd(float %quant.1326, float %quant.1352, float %quant.1364)
%quant.1366 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1353
%quant.1367 = load float, ptr addrspace(3) %quant.1366
%quant.1368 = call float @recipe.decode(float %quant.1367)
%quant.1369 = call float @recipe.state.madd(float %quant.1330, float %quant.1352, float %quant.1368)
%quant.1370 = lshr i64 %quant.1288, 16
%quant.1371 = and i64 %quant.1370, 255
%quant.1372 = shl i64 %quant.1371, 0
%quant.1373 = or i64 0, %quant.1372
%quant.1374 = lshr i64 %quant.1295, 16
%quant.1375 = and i64 %quant.1374, 255
%quant.1376 = shl i64 %quant.1375, 0
%quant.1377 = or i64 0, %quant.1376
%quant.1378 = lshr i64 %quant.1295, 24
%quant.1379 = and i64 %quant.1378, 255
%quant.1380 = shl i64 %quant.1379, 8
%quant.1381 = or i64 %quant.1377, %quant.1380
%quant.1382 = trunc i64 %quant.1381 to i16
%quant.1383 = bitcast i16 %quant.1382 to half
%quant.1384 = call float @recipe.state.from.f16(half %quant.1383)
%quant.1385 = trunc i64 %quant.1373 to i8
%quant.1386 = sext i8 %quant.1385 to i64
%quant.1387 = trunc i64 %quant.1386 to i32
%quant.1388 = call float @recipe.state.from.s32(i32 %quant.1387)
%quant.1389 = call float @recipe.state.mul(float %quant.1388, float %quant.1384)
%quant.1390 = call float @recipe.model.from.state(float %quant.1389)
%quant.1391 = call float @recipe.decode(float %quant.1390)
%quant.1392 = mul i32 %stride, 2
%quant.1393 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1392
%quant.1394 = load float, ptr addrspace(3) %quant.1393
%quant.1395 = call float @recipe.decode(float %quant.1394)
%quant.1396 = call float @recipe.state.madd(float %quant.1357, float %quant.1391, float %quant.1395)
%quant.1397 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1392
%quant.1398 = load float, ptr addrspace(3) %quant.1397
%quant.1399 = call float @recipe.decode(float %quant.1398)
%quant.1400 = call float @recipe.state.madd(float %quant.1361, float %quant.1391, float %quant.1399)
%quant.1401 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1392
%quant.1402 = load float, ptr addrspace(3) %quant.1401
%quant.1403 = call float @recipe.decode(float %quant.1402)
%quant.1404 = call float @recipe.state.madd(float %quant.1365, float %quant.1391, float %quant.1403)
%quant.1405 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1392
%quant.1406 = load float, ptr addrspace(3) %quant.1405
%quant.1407 = call float @recipe.decode(float %quant.1406)
%quant.1408 = call float @recipe.state.madd(float %quant.1369, float %quant.1391, float %quant.1407)
%quant.1409 = lshr i64 %quant.1288, 24
%quant.1410 = and i64 %quant.1409, 255
%quant.1411 = shl i64 %quant.1410, 0
%quant.1412 = or i64 0, %quant.1411
%quant.1413 = lshr i64 %quant.1295, 16
%quant.1414 = and i64 %quant.1413, 255
%quant.1415 = shl i64 %quant.1414, 0
%quant.1416 = or i64 0, %quant.1415
%quant.1417 = lshr i64 %quant.1295, 24
%quant.1418 = and i64 %quant.1417, 255
%quant.1419 = shl i64 %quant.1418, 8
%quant.1420 = or i64 %quant.1416, %quant.1419
%quant.1421 = trunc i64 %quant.1420 to i16
%quant.1422 = bitcast i16 %quant.1421 to half
%quant.1423 = call float @recipe.state.from.f16(half %quant.1422)
%quant.1424 = trunc i64 %quant.1412 to i8
%quant.1425 = sext i8 %quant.1424 to i64
%quant.1426 = trunc i64 %quant.1425 to i32
%quant.1427 = call float @recipe.state.from.s32(i32 %quant.1426)
%quant.1428 = call float @recipe.state.mul(float %quant.1427, float %quant.1423)
%quant.1429 = call float @recipe.model.from.state(float %quant.1428)
%quant.1430 = call float @recipe.decode(float %quant.1429)
%quant.1431 = mul i32 %stride, 3
%quant.1432 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1431
%quant.1433 = load float, ptr addrspace(3) %quant.1432
%quant.1434 = call float @recipe.decode(float %quant.1433)
%quant.1435 = call float @recipe.state.madd(float %quant.1396, float %quant.1430, float %quant.1434)
%quant.1436 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1431
%quant.1437 = load float, ptr addrspace(3) %quant.1436
%quant.1438 = call float @recipe.decode(float %quant.1437)
%quant.1439 = call float @recipe.state.madd(float %quant.1400, float %quant.1430, float %quant.1438)
%quant.1440 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1431
%quant.1441 = load float, ptr addrspace(3) %quant.1440
%quant.1442 = call float @recipe.decode(float %quant.1441)
%quant.1443 = call float @recipe.state.madd(float %quant.1404, float %quant.1430, float %quant.1442)
%quant.1444 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1431
%quant.1445 = load float, ptr addrspace(3) %quant.1444
%quant.1446 = call float @recipe.decode(float %quant.1445)
%quant.1447 = call float @recipe.state.madd(float %quant.1408, float %quant.1430, float %quant.1446)
%quant.1448 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 8
%quant.1449 = load i32, ptr addrspace(1) %quant.1448, align 4, !invariant.load !{}
%quant.1450 = zext i32 %quant.1449 to i64
%quant.1451 = lshr i64 %quant.1450, 0
%quant.1452 = and i64 %quant.1451, 255
%quant.1453 = shl i64 %quant.1452, 0
%quant.1454 = or i64 0, %quant.1453
%quant.1455 = lshr i64 %quant.1295, 16
%quant.1456 = and i64 %quant.1455, 255
%quant.1457 = shl i64 %quant.1456, 0
%quant.1458 = or i64 0, %quant.1457
%quant.1459 = lshr i64 %quant.1295, 24
%quant.1460 = and i64 %quant.1459, 255
%quant.1461 = shl i64 %quant.1460, 8
%quant.1462 = or i64 %quant.1458, %quant.1461
%quant.1463 = trunc i64 %quant.1462 to i16
%quant.1464 = bitcast i16 %quant.1463 to half
%quant.1465 = call float @recipe.state.from.f16(half %quant.1464)
%quant.1466 = trunc i64 %quant.1454 to i8
%quant.1467 = sext i8 %quant.1466 to i64
%quant.1468 = trunc i64 %quant.1467 to i32
%quant.1469 = call float @recipe.state.from.s32(i32 %quant.1468)
%quant.1470 = call float @recipe.state.mul(float %quant.1469, float %quant.1465)
%quant.1471 = call float @recipe.model.from.state(float %quant.1470)
%quant.1472 = call float @recipe.decode(float %quant.1471)
%quant.1473 = mul i32 %stride, 4
%quant.1474 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1473
%quant.1475 = load float, ptr addrspace(3) %quant.1474
%quant.1476 = call float @recipe.decode(float %quant.1475)
%quant.1477 = call float @recipe.state.madd(float %quant.1435, float %quant.1472, float %quant.1476)
%quant.1478 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1473
%quant.1479 = load float, ptr addrspace(3) %quant.1478
%quant.1480 = call float @recipe.decode(float %quant.1479)
%quant.1481 = call float @recipe.state.madd(float %quant.1439, float %quant.1472, float %quant.1480)
%quant.1482 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1473
%quant.1483 = load float, ptr addrspace(3) %quant.1482
%quant.1484 = call float @recipe.decode(float %quant.1483)
%quant.1485 = call float @recipe.state.madd(float %quant.1443, float %quant.1472, float %quant.1484)
%quant.1486 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1473
%quant.1487 = load float, ptr addrspace(3) %quant.1486
%quant.1488 = call float @recipe.decode(float %quant.1487)
%quant.1489 = call float @recipe.state.madd(float %quant.1447, float %quant.1472, float %quant.1488)
%quant.1490 = lshr i64 %quant.1450, 8
%quant.1491 = and i64 %quant.1490, 255
%quant.1492 = shl i64 %quant.1491, 0
%quant.1493 = or i64 0, %quant.1492
%quant.1494 = lshr i64 %quant.1295, 16
%quant.1495 = and i64 %quant.1494, 255
%quant.1496 = shl i64 %quant.1495, 0
%quant.1497 = or i64 0, %quant.1496
%quant.1498 = lshr i64 %quant.1295, 24
%quant.1499 = and i64 %quant.1498, 255
%quant.1500 = shl i64 %quant.1499, 8
%quant.1501 = or i64 %quant.1497, %quant.1500
%quant.1502 = trunc i64 %quant.1501 to i16
%quant.1503 = bitcast i16 %quant.1502 to half
%quant.1504 = call float @recipe.state.from.f16(half %quant.1503)
%quant.1505 = trunc i64 %quant.1493 to i8
%quant.1506 = sext i8 %quant.1505 to i64
%quant.1507 = trunc i64 %quant.1506 to i32
%quant.1508 = call float @recipe.state.from.s32(i32 %quant.1507)
%quant.1509 = call float @recipe.state.mul(float %quant.1508, float %quant.1504)
%quant.1510 = call float @recipe.model.from.state(float %quant.1509)
%quant.1511 = call float @recipe.decode(float %quant.1510)
%quant.1512 = mul i32 %stride, 5
%quant.1513 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1512
%quant.1514 = load float, ptr addrspace(3) %quant.1513
%quant.1515 = call float @recipe.decode(float %quant.1514)
%quant.1516 = call float @recipe.state.madd(float %quant.1477, float %quant.1511, float %quant.1515)
%quant.1517 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1512
%quant.1518 = load float, ptr addrspace(3) %quant.1517
%quant.1519 = call float @recipe.decode(float %quant.1518)
%quant.1520 = call float @recipe.state.madd(float %quant.1481, float %quant.1511, float %quant.1519)
%quant.1521 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1512
%quant.1522 = load float, ptr addrspace(3) %quant.1521
%quant.1523 = call float @recipe.decode(float %quant.1522)
%quant.1524 = call float @recipe.state.madd(float %quant.1485, float %quant.1511, float %quant.1523)
%quant.1525 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1512
%quant.1526 = load float, ptr addrspace(3) %quant.1525
%quant.1527 = call float @recipe.decode(float %quant.1526)
%quant.1528 = call float @recipe.state.madd(float %quant.1489, float %quant.1511, float %quant.1527)
%quant.1529 = lshr i64 %quant.1450, 16
%quant.1530 = and i64 %quant.1529, 255
%quant.1531 = shl i64 %quant.1530, 0
%quant.1532 = or i64 0, %quant.1531
%quant.1533 = lshr i64 %quant.1295, 16
%quant.1534 = and i64 %quant.1533, 255
%quant.1535 = shl i64 %quant.1534, 0
%quant.1536 = or i64 0, %quant.1535
%quant.1537 = lshr i64 %quant.1295, 24
%quant.1538 = and i64 %quant.1537, 255
%quant.1539 = shl i64 %quant.1538, 8
%quant.1540 = or i64 %quant.1536, %quant.1539
%quant.1541 = trunc i64 %quant.1540 to i16
%quant.1542 = bitcast i16 %quant.1541 to half
%quant.1543 = call float @recipe.state.from.f16(half %quant.1542)
%quant.1544 = trunc i64 %quant.1532 to i8
%quant.1545 = sext i8 %quant.1544 to i64
%quant.1546 = trunc i64 %quant.1545 to i32
%quant.1547 = call float @recipe.state.from.s32(i32 %quant.1546)
%quant.1548 = call float @recipe.state.mul(float %quant.1547, float %quant.1543)
%quant.1549 = call float @recipe.model.from.state(float %quant.1548)
%quant.1550 = call float @recipe.decode(float %quant.1549)
%quant.1551 = mul i32 %stride, 6
%quant.1552 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1551
%quant.1553 = load float, ptr addrspace(3) %quant.1552
%quant.1554 = call float @recipe.decode(float %quant.1553)
%quant.1555 = call float @recipe.state.madd(float %quant.1516, float %quant.1550, float %quant.1554)
%quant.1556 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1551
%quant.1557 = load float, ptr addrspace(3) %quant.1556
%quant.1558 = call float @recipe.decode(float %quant.1557)
%quant.1559 = call float @recipe.state.madd(float %quant.1520, float %quant.1550, float %quant.1558)
%quant.1560 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1551
%quant.1561 = load float, ptr addrspace(3) %quant.1560
%quant.1562 = call float @recipe.decode(float %quant.1561)
%quant.1563 = call float @recipe.state.madd(float %quant.1524, float %quant.1550, float %quant.1562)
%quant.1564 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1551
%quant.1565 = load float, ptr addrspace(3) %quant.1564
%quant.1566 = call float @recipe.decode(float %quant.1565)
%quant.1567 = call float @recipe.state.madd(float %quant.1528, float %quant.1550, float %quant.1566)
%quant.1568 = lshr i64 %quant.1450, 24
%quant.1569 = and i64 %quant.1568, 255
%quant.1570 = shl i64 %quant.1569, 0
%quant.1571 = or i64 0, %quant.1570
%quant.1572 = lshr i64 %quant.1295, 16
%quant.1573 = and i64 %quant.1572, 255
%quant.1574 = shl i64 %quant.1573, 0
%quant.1575 = or i64 0, %quant.1574
%quant.1576 = lshr i64 %quant.1295, 24
%quant.1577 = and i64 %quant.1576, 255
%quant.1578 = shl i64 %quant.1577, 8
%quant.1579 = or i64 %quant.1575, %quant.1578
%quant.1580 = trunc i64 %quant.1579 to i16
%quant.1581 = bitcast i16 %quant.1580 to half
%quant.1582 = call float @recipe.state.from.f16(half %quant.1581)
%quant.1583 = trunc i64 %quant.1571 to i8
%quant.1584 = sext i8 %quant.1583 to i64
%quant.1585 = trunc i64 %quant.1584 to i32
%quant.1586 = call float @recipe.state.from.s32(i32 %quant.1585)
%quant.1587 = call float @recipe.state.mul(float %quant.1586, float %quant.1582)
%quant.1588 = call float @recipe.model.from.state(float %quant.1587)
%quant.1589 = call float @recipe.decode(float %quant.1588)
%quant.1590 = mul i32 %stride, 7
%quant.1591 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1590
%quant.1592 = load float, ptr addrspace(3) %quant.1591
%quant.1593 = call float @recipe.decode(float %quant.1592)
%quant.1594 = call float @recipe.state.madd(float %quant.1555, float %quant.1589, float %quant.1593)
%quant.1595 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1590
%quant.1596 = load float, ptr addrspace(3) %quant.1595
%quant.1597 = call float @recipe.decode(float %quant.1596)
%quant.1598 = call float @recipe.state.madd(float %quant.1559, float %quant.1589, float %quant.1597)
%quant.1599 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1590
%quant.1600 = load float, ptr addrspace(3) %quant.1599
%quant.1601 = call float @recipe.decode(float %quant.1600)
%quant.1602 = call float @recipe.state.madd(float %quant.1563, float %quant.1589, float %quant.1601)
%quant.1603 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1590
%quant.1604 = load float, ptr addrspace(3) %quant.1603
%quant.1605 = call float @recipe.decode(float %quant.1604)
%quant.1606 = call float @recipe.state.madd(float %quant.1567, float %quant.1589, float %quant.1605)
%quant.1607 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 12
%quant.1608 = load i32, ptr addrspace(1) %quant.1607, align 4, !invariant.load !{}
%quant.1609 = zext i32 %quant.1608 to i64
%quant.1610 = lshr i64 %quant.1609, 0
%quant.1611 = and i64 %quant.1610, 255
%quant.1612 = shl i64 %quant.1611, 0
%quant.1613 = or i64 0, %quant.1612
%quant.1614 = lshr i64 %quant.1295, 16
%quant.1615 = and i64 %quant.1614, 255
%quant.1616 = shl i64 %quant.1615, 0
%quant.1617 = or i64 0, %quant.1616
%quant.1618 = lshr i64 %quant.1295, 24
%quant.1619 = and i64 %quant.1618, 255
%quant.1620 = shl i64 %quant.1619, 8
%quant.1621 = or i64 %quant.1617, %quant.1620
%quant.1622 = trunc i64 %quant.1621 to i16
%quant.1623 = bitcast i16 %quant.1622 to half
%quant.1624 = call float @recipe.state.from.f16(half %quant.1623)
%quant.1625 = trunc i64 %quant.1613 to i8
%quant.1626 = sext i8 %quant.1625 to i64
%quant.1627 = trunc i64 %quant.1626 to i32
%quant.1628 = call float @recipe.state.from.s32(i32 %quant.1627)
%quant.1629 = call float @recipe.state.mul(float %quant.1628, float %quant.1624)
%quant.1630 = call float @recipe.model.from.state(float %quant.1629)
%quant.1631 = call float @recipe.decode(float %quant.1630)
%quant.1632 = mul i32 %stride, 8
%quant.1633 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1632
%quant.1634 = load float, ptr addrspace(3) %quant.1633
%quant.1635 = call float @recipe.decode(float %quant.1634)
%quant.1636 = call float @recipe.state.madd(float %quant.1594, float %quant.1631, float %quant.1635)
%quant.1637 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1632
%quant.1638 = load float, ptr addrspace(3) %quant.1637
%quant.1639 = call float @recipe.decode(float %quant.1638)
%quant.1640 = call float @recipe.state.madd(float %quant.1598, float %quant.1631, float %quant.1639)
%quant.1641 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1632
%quant.1642 = load float, ptr addrspace(3) %quant.1641
%quant.1643 = call float @recipe.decode(float %quant.1642)
%quant.1644 = call float @recipe.state.madd(float %quant.1602, float %quant.1631, float %quant.1643)
%quant.1645 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1632
%quant.1646 = load float, ptr addrspace(3) %quant.1645
%quant.1647 = call float @recipe.decode(float %quant.1646)
%quant.1648 = call float @recipe.state.madd(float %quant.1606, float %quant.1631, float %quant.1647)
%quant.1649 = lshr i64 %quant.1609, 8
%quant.1650 = and i64 %quant.1649, 255
%quant.1651 = shl i64 %quant.1650, 0
%quant.1652 = or i64 0, %quant.1651
%quant.1653 = lshr i64 %quant.1295, 16
%quant.1654 = and i64 %quant.1653, 255
%quant.1655 = shl i64 %quant.1654, 0
%quant.1656 = or i64 0, %quant.1655
%quant.1657 = lshr i64 %quant.1295, 24
%quant.1658 = and i64 %quant.1657, 255
%quant.1659 = shl i64 %quant.1658, 8
%quant.1660 = or i64 %quant.1656, %quant.1659
%quant.1661 = trunc i64 %quant.1660 to i16
%quant.1662 = bitcast i16 %quant.1661 to half
%quant.1663 = call float @recipe.state.from.f16(half %quant.1662)
%quant.1664 = trunc i64 %quant.1652 to i8
%quant.1665 = sext i8 %quant.1664 to i64
%quant.1666 = trunc i64 %quant.1665 to i32
%quant.1667 = call float @recipe.state.from.s32(i32 %quant.1666)
%quant.1668 = call float @recipe.state.mul(float %quant.1667, float %quant.1663)
%quant.1669 = call float @recipe.model.from.state(float %quant.1668)
%quant.1670 = call float @recipe.decode(float %quant.1669)
%quant.1671 = mul i32 %stride, 9
%quant.1672 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1671
%quant.1673 = load float, ptr addrspace(3) %quant.1672
%quant.1674 = call float @recipe.decode(float %quant.1673)
%quant.1675 = call float @recipe.state.madd(float %quant.1636, float %quant.1670, float %quant.1674)
%quant.1676 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1671
%quant.1677 = load float, ptr addrspace(3) %quant.1676
%quant.1678 = call float @recipe.decode(float %quant.1677)
%quant.1679 = call float @recipe.state.madd(float %quant.1640, float %quant.1670, float %quant.1678)
%quant.1680 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1671
%quant.1681 = load float, ptr addrspace(3) %quant.1680
%quant.1682 = call float @recipe.decode(float %quant.1681)
%quant.1683 = call float @recipe.state.madd(float %quant.1644, float %quant.1670, float %quant.1682)
%quant.1684 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1671
%quant.1685 = load float, ptr addrspace(3) %quant.1684
%quant.1686 = call float @recipe.decode(float %quant.1685)
%quant.1687 = call float @recipe.state.madd(float %quant.1648, float %quant.1670, float %quant.1686)
%quant.1688 = lshr i64 %quant.1609, 16
%quant.1689 = and i64 %quant.1688, 255
%quant.1690 = shl i64 %quant.1689, 0
%quant.1691 = or i64 0, %quant.1690
%quant.1692 = lshr i64 %quant.1295, 16
%quant.1693 = and i64 %quant.1692, 255
%quant.1694 = shl i64 %quant.1693, 0
%quant.1695 = or i64 0, %quant.1694
%quant.1696 = lshr i64 %quant.1295, 24
%quant.1697 = and i64 %quant.1696, 255
%quant.1698 = shl i64 %quant.1697, 8
%quant.1699 = or i64 %quant.1695, %quant.1698
%quant.1700 = trunc i64 %quant.1699 to i16
%quant.1701 = bitcast i16 %quant.1700 to half
%quant.1702 = call float @recipe.state.from.f16(half %quant.1701)
%quant.1703 = trunc i64 %quant.1691 to i8
%quant.1704 = sext i8 %quant.1703 to i64
%quant.1705 = trunc i64 %quant.1704 to i32
%quant.1706 = call float @recipe.state.from.s32(i32 %quant.1705)
%quant.1707 = call float @recipe.state.mul(float %quant.1706, float %quant.1702)
%quant.1708 = call float @recipe.model.from.state(float %quant.1707)
%quant.1709 = call float @recipe.decode(float %quant.1708)
%quant.1710 = mul i32 %stride, 10
%quant.1711 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1710
%quant.1712 = load float, ptr addrspace(3) %quant.1711
%quant.1713 = call float @recipe.decode(float %quant.1712)
%quant.1714 = call float @recipe.state.madd(float %quant.1675, float %quant.1709, float %quant.1713)
%quant.1715 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1710
%quant.1716 = load float, ptr addrspace(3) %quant.1715
%quant.1717 = call float @recipe.decode(float %quant.1716)
%quant.1718 = call float @recipe.state.madd(float %quant.1679, float %quant.1709, float %quant.1717)
%quant.1719 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1710
%quant.1720 = load float, ptr addrspace(3) %quant.1719
%quant.1721 = call float @recipe.decode(float %quant.1720)
%quant.1722 = call float @recipe.state.madd(float %quant.1683, float %quant.1709, float %quant.1721)
%quant.1723 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1710
%quant.1724 = load float, ptr addrspace(3) %quant.1723
%quant.1725 = call float @recipe.decode(float %quant.1724)
%quant.1726 = call float @recipe.state.madd(float %quant.1687, float %quant.1709, float %quant.1725)
%quant.1727 = lshr i64 %quant.1609, 24
%quant.1728 = and i64 %quant.1727, 255
%quant.1729 = shl i64 %quant.1728, 0
%quant.1730 = or i64 0, %quant.1729
%quant.1731 = lshr i64 %quant.1295, 16
%quant.1732 = and i64 %quant.1731, 255
%quant.1733 = shl i64 %quant.1732, 0
%quant.1734 = or i64 0, %quant.1733
%quant.1735 = lshr i64 %quant.1295, 24
%quant.1736 = and i64 %quant.1735, 255
%quant.1737 = shl i64 %quant.1736, 8
%quant.1738 = or i64 %quant.1734, %quant.1737
%quant.1739 = trunc i64 %quant.1738 to i16
%quant.1740 = bitcast i16 %quant.1739 to half
%quant.1741 = call float @recipe.state.from.f16(half %quant.1740)
%quant.1742 = trunc i64 %quant.1730 to i8
%quant.1743 = sext i8 %quant.1742 to i64
%quant.1744 = trunc i64 %quant.1743 to i32
%quant.1745 = call float @recipe.state.from.s32(i32 %quant.1744)
%quant.1746 = call float @recipe.state.mul(float %quant.1745, float %quant.1741)
%quant.1747 = call float @recipe.model.from.state(float %quant.1746)
%quant.1748 = call float @recipe.decode(float %quant.1747)
%quant.1749 = mul i32 %stride, 11
%quant.1750 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1749
%quant.1751 = load float, ptr addrspace(3) %quant.1750
%quant.1752 = call float @recipe.decode(float %quant.1751)
%quant.1753 = call float @recipe.state.madd(float %quant.1714, float %quant.1748, float %quant.1752)
%quant.1754 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1749
%quant.1755 = load float, ptr addrspace(3) %quant.1754
%quant.1756 = call float @recipe.decode(float %quant.1755)
%quant.1757 = call float @recipe.state.madd(float %quant.1718, float %quant.1748, float %quant.1756)
%quant.1758 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1749
%quant.1759 = load float, ptr addrspace(3) %quant.1758
%quant.1760 = call float @recipe.decode(float %quant.1759)
%quant.1761 = call float @recipe.state.madd(float %quant.1722, float %quant.1748, float %quant.1760)
%quant.1762 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1749
%quant.1763 = load float, ptr addrspace(3) %quant.1762
%quant.1764 = call float @recipe.decode(float %quant.1763)
%quant.1765 = call float @recipe.state.madd(float %quant.1726, float %quant.1748, float %quant.1764)
%quant.1766 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 16
%quant.1767 = load i32, ptr addrspace(1) %quant.1766, align 4, !invariant.load !{}
%quant.1768 = zext i32 %quant.1767 to i64
%quant.1769 = lshr i64 %quant.1768, 0
%quant.1770 = and i64 %quant.1769, 255
%quant.1771 = shl i64 %quant.1770, 0
%quant.1772 = or i64 0, %quant.1771
%quant.1773 = lshr i64 %quant.1295, 16
%quant.1774 = and i64 %quant.1773, 255
%quant.1775 = shl i64 %quant.1774, 0
%quant.1776 = or i64 0, %quant.1775
%quant.1777 = lshr i64 %quant.1295, 24
%quant.1778 = and i64 %quant.1777, 255
%quant.1779 = shl i64 %quant.1778, 8
%quant.1780 = or i64 %quant.1776, %quant.1779
%quant.1781 = trunc i64 %quant.1780 to i16
%quant.1782 = bitcast i16 %quant.1781 to half
%quant.1783 = call float @recipe.state.from.f16(half %quant.1782)
%quant.1784 = trunc i64 %quant.1772 to i8
%quant.1785 = sext i8 %quant.1784 to i64
%quant.1786 = trunc i64 %quant.1785 to i32
%quant.1787 = call float @recipe.state.from.s32(i32 %quant.1786)
%quant.1788 = call float @recipe.state.mul(float %quant.1787, float %quant.1783)
%quant.1789 = call float @recipe.model.from.state(float %quant.1788)
%quant.1790 = call float @recipe.decode(float %quant.1789)
%quant.1791 = mul i32 %stride, 12
%quant.1792 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1791
%quant.1793 = load float, ptr addrspace(3) %quant.1792
%quant.1794 = call float @recipe.decode(float %quant.1793)
%quant.1795 = call float @recipe.state.madd(float %quant.1753, float %quant.1790, float %quant.1794)
%quant.1796 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1791
%quant.1797 = load float, ptr addrspace(3) %quant.1796
%quant.1798 = call float @recipe.decode(float %quant.1797)
%quant.1799 = call float @recipe.state.madd(float %quant.1757, float %quant.1790, float %quant.1798)
%quant.1800 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1791
%quant.1801 = load float, ptr addrspace(3) %quant.1800
%quant.1802 = call float @recipe.decode(float %quant.1801)
%quant.1803 = call float @recipe.state.madd(float %quant.1761, float %quant.1790, float %quant.1802)
%quant.1804 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1791
%quant.1805 = load float, ptr addrspace(3) %quant.1804
%quant.1806 = call float @recipe.decode(float %quant.1805)
%quant.1807 = call float @recipe.state.madd(float %quant.1765, float %quant.1790, float %quant.1806)
%quant.1808 = lshr i64 %quant.1768, 8
%quant.1809 = and i64 %quant.1808, 255
%quant.1810 = shl i64 %quant.1809, 0
%quant.1811 = or i64 0, %quant.1810
%quant.1812 = lshr i64 %quant.1295, 16
%quant.1813 = and i64 %quant.1812, 255
%quant.1814 = shl i64 %quant.1813, 0
%quant.1815 = or i64 0, %quant.1814
%quant.1816 = lshr i64 %quant.1295, 24
%quant.1817 = and i64 %quant.1816, 255
%quant.1818 = shl i64 %quant.1817, 8
%quant.1819 = or i64 %quant.1815, %quant.1818
%quant.1820 = trunc i64 %quant.1819 to i16
%quant.1821 = bitcast i16 %quant.1820 to half
%quant.1822 = call float @recipe.state.from.f16(half %quant.1821)
%quant.1823 = trunc i64 %quant.1811 to i8
%quant.1824 = sext i8 %quant.1823 to i64
%quant.1825 = trunc i64 %quant.1824 to i32
%quant.1826 = call float @recipe.state.from.s32(i32 %quant.1825)
%quant.1827 = call float @recipe.state.mul(float %quant.1826, float %quant.1822)
%quant.1828 = call float @recipe.model.from.state(float %quant.1827)
%quant.1829 = call float @recipe.decode(float %quant.1828)
%quant.1830 = mul i32 %stride, 13
%quant.1831 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1830
%quant.1832 = load float, ptr addrspace(3) %quant.1831
%quant.1833 = call float @recipe.decode(float %quant.1832)
%quant.1834 = call float @recipe.state.madd(float %quant.1795, float %quant.1829, float %quant.1833)
%quant.1835 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1830
%quant.1836 = load float, ptr addrspace(3) %quant.1835
%quant.1837 = call float @recipe.decode(float %quant.1836)
%quant.1838 = call float @recipe.state.madd(float %quant.1799, float %quant.1829, float %quant.1837)
%quant.1839 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1830
%quant.1840 = load float, ptr addrspace(3) %quant.1839
%quant.1841 = call float @recipe.decode(float %quant.1840)
%quant.1842 = call float @recipe.state.madd(float %quant.1803, float %quant.1829, float %quant.1841)
%quant.1843 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1830
%quant.1844 = load float, ptr addrspace(3) %quant.1843
%quant.1845 = call float @recipe.decode(float %quant.1844)
%quant.1846 = call float @recipe.state.madd(float %quant.1807, float %quant.1829, float %quant.1845)
%quant.1847 = lshr i64 %quant.1768, 16
%quant.1848 = and i64 %quant.1847, 255
%quant.1849 = shl i64 %quant.1848, 0
%quant.1850 = or i64 0, %quant.1849
%quant.1851 = lshr i64 %quant.1295, 16
%quant.1852 = and i64 %quant.1851, 255
%quant.1853 = shl i64 %quant.1852, 0
%quant.1854 = or i64 0, %quant.1853
%quant.1855 = lshr i64 %quant.1295, 24
%quant.1856 = and i64 %quant.1855, 255
%quant.1857 = shl i64 %quant.1856, 8
%quant.1858 = or i64 %quant.1854, %quant.1857
%quant.1859 = trunc i64 %quant.1858 to i16
%quant.1860 = bitcast i16 %quant.1859 to half
%quant.1861 = call float @recipe.state.from.f16(half %quant.1860)
%quant.1862 = trunc i64 %quant.1850 to i8
%quant.1863 = sext i8 %quant.1862 to i64
%quant.1864 = trunc i64 %quant.1863 to i32
%quant.1865 = call float @recipe.state.from.s32(i32 %quant.1864)
%quant.1866 = call float @recipe.state.mul(float %quant.1865, float %quant.1861)
%quant.1867 = call float @recipe.model.from.state(float %quant.1866)
%quant.1868 = call float @recipe.decode(float %quant.1867)
%quant.1869 = mul i32 %stride, 14
%quant.1870 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1869
%quant.1871 = load float, ptr addrspace(3) %quant.1870
%quant.1872 = call float @recipe.decode(float %quant.1871)
%quant.1873 = call float @recipe.state.madd(float %quant.1834, float %quant.1868, float %quant.1872)
%quant.1874 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1869
%quant.1875 = load float, ptr addrspace(3) %quant.1874
%quant.1876 = call float @recipe.decode(float %quant.1875)
%quant.1877 = call float @recipe.state.madd(float %quant.1838, float %quant.1868, float %quant.1876)
%quant.1878 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1869
%quant.1879 = load float, ptr addrspace(3) %quant.1878
%quant.1880 = call float @recipe.decode(float %quant.1879)
%quant.1881 = call float @recipe.state.madd(float %quant.1842, float %quant.1868, float %quant.1880)
%quant.1882 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1869
%quant.1883 = load float, ptr addrspace(3) %quant.1882
%quant.1884 = call float @recipe.decode(float %quant.1883)
%quant.1885 = call float @recipe.state.madd(float %quant.1846, float %quant.1868, float %quant.1884)
%quant.1886 = lshr i64 %quant.1768, 24
%quant.1887 = and i64 %quant.1886, 255
%quant.1888 = shl i64 %quant.1887, 0
%quant.1889 = or i64 0, %quant.1888
%quant.1890 = lshr i64 %quant.1295, 16
%quant.1891 = and i64 %quant.1890, 255
%quant.1892 = shl i64 %quant.1891, 0
%quant.1893 = or i64 0, %quant.1892
%quant.1894 = lshr i64 %quant.1295, 24
%quant.1895 = and i64 %quant.1894, 255
%quant.1896 = shl i64 %quant.1895, 8
%quant.1897 = or i64 %quant.1893, %quant.1896
%quant.1898 = trunc i64 %quant.1897 to i16
%quant.1899 = bitcast i16 %quant.1898 to half
%quant.1900 = call float @recipe.state.from.f16(half %quant.1899)
%quant.1901 = trunc i64 %quant.1889 to i8
%quant.1902 = sext i8 %quant.1901 to i64
%quant.1903 = trunc i64 %quant.1902 to i32
%quant.1904 = call float @recipe.state.from.s32(i32 %quant.1903)
%quant.1905 = call float @recipe.state.mul(float %quant.1904, float %quant.1900)
%quant.1906 = call float @recipe.model.from.state(float %quant.1905)
%quant.1907 = call float @recipe.decode(float %quant.1906)
%quant.1908 = mul i32 %stride, 15
%quant.1909 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1908
%quant.1910 = load float, ptr addrspace(3) %quant.1909
%quant.1911 = call float @recipe.decode(float %quant.1910)
%quant.1912 = call float @recipe.state.madd(float %quant.1873, float %quant.1907, float %quant.1911)
%quant.1913 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1908
%quant.1914 = load float, ptr addrspace(3) %quant.1913
%quant.1915 = call float @recipe.decode(float %quant.1914)
%quant.1916 = call float @recipe.state.madd(float %quant.1877, float %quant.1907, float %quant.1915)
%quant.1917 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1908
%quant.1918 = load float, ptr addrspace(3) %quant.1917
%quant.1919 = call float @recipe.decode(float %quant.1918)
%quant.1920 = call float @recipe.state.madd(float %quant.1881, float %quant.1907, float %quant.1919)
%quant.1921 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1908
%quant.1922 = load float, ptr addrspace(3) %quant.1921
%quant.1923 = call float @recipe.decode(float %quant.1922)
%quant.1924 = call float @recipe.state.madd(float %quant.1885, float %quant.1907, float %quant.1923)
%quant.1925 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 20
%quant.1926 = load i32, ptr addrspace(1) %quant.1925, align 4, !invariant.load !{}
%quant.1927 = zext i32 %quant.1926 to i64
%quant.1928 = lshr i64 %quant.1927, 0
%quant.1929 = and i64 %quant.1928, 255
%quant.1930 = shl i64 %quant.1929, 0
%quant.1931 = or i64 0, %quant.1930
%quant.1932 = lshr i64 %quant.1295, 16
%quant.1933 = and i64 %quant.1932, 255
%quant.1934 = shl i64 %quant.1933, 0
%quant.1935 = or i64 0, %quant.1934
%quant.1936 = lshr i64 %quant.1295, 24
%quant.1937 = and i64 %quant.1936, 255
%quant.1938 = shl i64 %quant.1937, 8
%quant.1939 = or i64 %quant.1935, %quant.1938
%quant.1940 = trunc i64 %quant.1939 to i16
%quant.1941 = bitcast i16 %quant.1940 to half
%quant.1942 = call float @recipe.state.from.f16(half %quant.1941)
%quant.1943 = trunc i64 %quant.1931 to i8
%quant.1944 = sext i8 %quant.1943 to i64
%quant.1945 = trunc i64 %quant.1944 to i32
%quant.1946 = call float @recipe.state.from.s32(i32 %quant.1945)
%quant.1947 = call float @recipe.state.mul(float %quant.1946, float %quant.1942)
%quant.1948 = call float @recipe.model.from.state(float %quant.1947)
%quant.1949 = call float @recipe.decode(float %quant.1948)
%quant.1950 = mul i32 %stride, 16
%quant.1951 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1950
%quant.1952 = load float, ptr addrspace(3) %quant.1951
%quant.1953 = call float @recipe.decode(float %quant.1952)
%quant.1954 = call float @recipe.state.madd(float %quant.1912, float %quant.1949, float %quant.1953)
%quant.1955 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1950
%quant.1956 = load float, ptr addrspace(3) %quant.1955
%quant.1957 = call float @recipe.decode(float %quant.1956)
%quant.1958 = call float @recipe.state.madd(float %quant.1916, float %quant.1949, float %quant.1957)
%quant.1959 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1950
%quant.1960 = load float, ptr addrspace(3) %quant.1959
%quant.1961 = call float @recipe.decode(float %quant.1960)
%quant.1962 = call float @recipe.state.madd(float %quant.1920, float %quant.1949, float %quant.1961)
%quant.1963 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1950
%quant.1964 = load float, ptr addrspace(3) %quant.1963
%quant.1965 = call float @recipe.decode(float %quant.1964)
%quant.1966 = call float @recipe.state.madd(float %quant.1924, float %quant.1949, float %quant.1965)
%quant.1967 = lshr i64 %quant.1927, 8
%quant.1968 = and i64 %quant.1967, 255
%quant.1969 = shl i64 %quant.1968, 0
%quant.1970 = or i64 0, %quant.1969
%quant.1971 = lshr i64 %quant.1295, 16
%quant.1972 = and i64 %quant.1971, 255
%quant.1973 = shl i64 %quant.1972, 0
%quant.1974 = or i64 0, %quant.1973
%quant.1975 = lshr i64 %quant.1295, 24
%quant.1976 = and i64 %quant.1975, 255
%quant.1977 = shl i64 %quant.1976, 8
%quant.1978 = or i64 %quant.1974, %quant.1977
%quant.1979 = trunc i64 %quant.1978 to i16
%quant.1980 = bitcast i16 %quant.1979 to half
%quant.1981 = call float @recipe.state.from.f16(half %quant.1980)
%quant.1982 = trunc i64 %quant.1970 to i8
%quant.1983 = sext i8 %quant.1982 to i64
%quant.1984 = trunc i64 %quant.1983 to i32
%quant.1985 = call float @recipe.state.from.s32(i32 %quant.1984)
%quant.1986 = call float @recipe.state.mul(float %quant.1985, float %quant.1981)
%quant.1987 = call float @recipe.model.from.state(float %quant.1986)
%quant.1988 = call float @recipe.decode(float %quant.1987)
%quant.1989 = mul i32 %stride, 17
%quant.1990 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1989
%quant.1991 = load float, ptr addrspace(3) %quant.1990
%quant.1992 = call float @recipe.decode(float %quant.1991)
%quant.1993 = call float @recipe.state.madd(float %quant.1954, float %quant.1988, float %quant.1992)
%quant.1994 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1989
%quant.1995 = load float, ptr addrspace(3) %quant.1994
%quant.1996 = call float @recipe.decode(float %quant.1995)
%quant.1997 = call float @recipe.state.madd(float %quant.1958, float %quant.1988, float %quant.1996)
%quant.1998 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1989
%quant.1999 = load float, ptr addrspace(3) %quant.1998
%quant.2000 = call float @recipe.decode(float %quant.1999)
%quant.2001 = call float @recipe.state.madd(float %quant.1962, float %quant.1988, float %quant.2000)
%quant.2002 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1989
%quant.2003 = load float, ptr addrspace(3) %quant.2002
%quant.2004 = call float @recipe.decode(float %quant.2003)
%quant.2005 = call float @recipe.state.madd(float %quant.1966, float %quant.1988, float %quant.2004)
%quant.2006 = lshr i64 %quant.1927, 16
%quant.2007 = and i64 %quant.2006, 255
%quant.2008 = shl i64 %quant.2007, 0
%quant.2009 = or i64 0, %quant.2008
%quant.2010 = lshr i64 %quant.1295, 16
%quant.2011 = and i64 %quant.2010, 255
%quant.2012 = shl i64 %quant.2011, 0
%quant.2013 = or i64 0, %quant.2012
%quant.2014 = lshr i64 %quant.1295, 24
%quant.2015 = and i64 %quant.2014, 255
%quant.2016 = shl i64 %quant.2015, 8
%quant.2017 = or i64 %quant.2013, %quant.2016
%quant.2018 = trunc i64 %quant.2017 to i16
%quant.2019 = bitcast i16 %quant.2018 to half
%quant.2020 = call float @recipe.state.from.f16(half %quant.2019)
%quant.2021 = trunc i64 %quant.2009 to i8
%quant.2022 = sext i8 %quant.2021 to i64
%quant.2023 = trunc i64 %quant.2022 to i32
%quant.2024 = call float @recipe.state.from.s32(i32 %quant.2023)
%quant.2025 = call float @recipe.state.mul(float %quant.2024, float %quant.2020)
%quant.2026 = call float @recipe.model.from.state(float %quant.2025)
%quant.2027 = call float @recipe.decode(float %quant.2026)
%quant.2028 = mul i32 %stride, 18
%quant.2029 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2028
%quant.2030 = load float, ptr addrspace(3) %quant.2029
%quant.2031 = call float @recipe.decode(float %quant.2030)
%quant.2032 = call float @recipe.state.madd(float %quant.1993, float %quant.2027, float %quant.2031)
%quant.2033 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2028
%quant.2034 = load float, ptr addrspace(3) %quant.2033
%quant.2035 = call float @recipe.decode(float %quant.2034)
%quant.2036 = call float @recipe.state.madd(float %quant.1997, float %quant.2027, float %quant.2035)
%quant.2037 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2028
%quant.2038 = load float, ptr addrspace(3) %quant.2037
%quant.2039 = call float @recipe.decode(float %quant.2038)
%quant.2040 = call float @recipe.state.madd(float %quant.2001, float %quant.2027, float %quant.2039)
%quant.2041 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2028
%quant.2042 = load float, ptr addrspace(3) %quant.2041
%quant.2043 = call float @recipe.decode(float %quant.2042)
%quant.2044 = call float @recipe.state.madd(float %quant.2005, float %quant.2027, float %quant.2043)
%quant.2045 = lshr i64 %quant.1927, 24
%quant.2046 = and i64 %quant.2045, 255
%quant.2047 = shl i64 %quant.2046, 0
%quant.2048 = or i64 0, %quant.2047
%quant.2049 = lshr i64 %quant.1295, 16
%quant.2050 = and i64 %quant.2049, 255
%quant.2051 = shl i64 %quant.2050, 0
%quant.2052 = or i64 0, %quant.2051
%quant.2053 = lshr i64 %quant.1295, 24
%quant.2054 = and i64 %quant.2053, 255
%quant.2055 = shl i64 %quant.2054, 8
%quant.2056 = or i64 %quant.2052, %quant.2055
%quant.2057 = trunc i64 %quant.2056 to i16
%quant.2058 = bitcast i16 %quant.2057 to half
%quant.2059 = call float @recipe.state.from.f16(half %quant.2058)
%quant.2060 = trunc i64 %quant.2048 to i8
%quant.2061 = sext i8 %quant.2060 to i64
%quant.2062 = trunc i64 %quant.2061 to i32
%quant.2063 = call float @recipe.state.from.s32(i32 %quant.2062)
%quant.2064 = call float @recipe.state.mul(float %quant.2063, float %quant.2059)
%quant.2065 = call float @recipe.model.from.state(float %quant.2064)
%quant.2066 = call float @recipe.decode(float %quant.2065)
%quant.2067 = mul i32 %stride, 19
%quant.2068 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2067
%quant.2069 = load float, ptr addrspace(3) %quant.2068
%quant.2070 = call float @recipe.decode(float %quant.2069)
%quant.2071 = call float @recipe.state.madd(float %quant.2032, float %quant.2066, float %quant.2070)
%quant.2072 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2067
%quant.2073 = load float, ptr addrspace(3) %quant.2072
%quant.2074 = call float @recipe.decode(float %quant.2073)
%quant.2075 = call float @recipe.state.madd(float %quant.2036, float %quant.2066, float %quant.2074)
%quant.2076 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2067
%quant.2077 = load float, ptr addrspace(3) %quant.2076
%quant.2078 = call float @recipe.decode(float %quant.2077)
%quant.2079 = call float @recipe.state.madd(float %quant.2040, float %quant.2066, float %quant.2078)
%quant.2080 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2067
%quant.2081 = load float, ptr addrspace(3) %quant.2080
%quant.2082 = call float @recipe.decode(float %quant.2081)
%quant.2083 = call float @recipe.state.madd(float %quant.2044, float %quant.2066, float %quant.2082)
%quant.2084 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 24
%quant.2085 = load i32, ptr addrspace(1) %quant.2084, align 4, !invariant.load !{}
%quant.2086 = zext i32 %quant.2085 to i64
%quant.2087 = lshr i64 %quant.2086, 0
%quant.2088 = and i64 %quant.2087, 255
%quant.2089 = shl i64 %quant.2088, 0
%quant.2090 = or i64 0, %quant.2089
%quant.2091 = lshr i64 %quant.1295, 16
%quant.2092 = and i64 %quant.2091, 255
%quant.2093 = shl i64 %quant.2092, 0
%quant.2094 = or i64 0, %quant.2093
%quant.2095 = lshr i64 %quant.1295, 24
%quant.2096 = and i64 %quant.2095, 255
%quant.2097 = shl i64 %quant.2096, 8
%quant.2098 = or i64 %quant.2094, %quant.2097
%quant.2099 = trunc i64 %quant.2098 to i16
%quant.2100 = bitcast i16 %quant.2099 to half
%quant.2101 = call float @recipe.state.from.f16(half %quant.2100)
%quant.2102 = trunc i64 %quant.2090 to i8
%quant.2103 = sext i8 %quant.2102 to i64
%quant.2104 = trunc i64 %quant.2103 to i32
%quant.2105 = call float @recipe.state.from.s32(i32 %quant.2104)
%quant.2106 = call float @recipe.state.mul(float %quant.2105, float %quant.2101)
%quant.2107 = call float @recipe.model.from.state(float %quant.2106)
%quant.2108 = call float @recipe.decode(float %quant.2107)
%quant.2109 = mul i32 %stride, 20
%quant.2110 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2109
%quant.2111 = load float, ptr addrspace(3) %quant.2110
%quant.2112 = call float @recipe.decode(float %quant.2111)
%quant.2113 = call float @recipe.state.madd(float %quant.2071, float %quant.2108, float %quant.2112)
%quant.2114 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2109
%quant.2115 = load float, ptr addrspace(3) %quant.2114
%quant.2116 = call float @recipe.decode(float %quant.2115)
%quant.2117 = call float @recipe.state.madd(float %quant.2075, float %quant.2108, float %quant.2116)
%quant.2118 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2109
%quant.2119 = load float, ptr addrspace(3) %quant.2118
%quant.2120 = call float @recipe.decode(float %quant.2119)
%quant.2121 = call float @recipe.state.madd(float %quant.2079, float %quant.2108, float %quant.2120)
%quant.2122 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2109
%quant.2123 = load float, ptr addrspace(3) %quant.2122
%quant.2124 = call float @recipe.decode(float %quant.2123)
%quant.2125 = call float @recipe.state.madd(float %quant.2083, float %quant.2108, float %quant.2124)
%quant.2126 = lshr i64 %quant.2086, 8
%quant.2127 = and i64 %quant.2126, 255
%quant.2128 = shl i64 %quant.2127, 0
%quant.2129 = or i64 0, %quant.2128
%quant.2130 = lshr i64 %quant.1295, 16
%quant.2131 = and i64 %quant.2130, 255
%quant.2132 = shl i64 %quant.2131, 0
%quant.2133 = or i64 0, %quant.2132
%quant.2134 = lshr i64 %quant.1295, 24
%quant.2135 = and i64 %quant.2134, 255
%quant.2136 = shl i64 %quant.2135, 8
%quant.2137 = or i64 %quant.2133, %quant.2136
%quant.2138 = trunc i64 %quant.2137 to i16
%quant.2139 = bitcast i16 %quant.2138 to half
%quant.2140 = call float @recipe.state.from.f16(half %quant.2139)
%quant.2141 = trunc i64 %quant.2129 to i8
%quant.2142 = sext i8 %quant.2141 to i64
%quant.2143 = trunc i64 %quant.2142 to i32
%quant.2144 = call float @recipe.state.from.s32(i32 %quant.2143)
%quant.2145 = call float @recipe.state.mul(float %quant.2144, float %quant.2140)
%quant.2146 = call float @recipe.model.from.state(float %quant.2145)
%quant.2147 = call float @recipe.decode(float %quant.2146)
%quant.2148 = mul i32 %stride, 21
%quant.2149 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2148
%quant.2150 = load float, ptr addrspace(3) %quant.2149
%quant.2151 = call float @recipe.decode(float %quant.2150)
%quant.2152 = call float @recipe.state.madd(float %quant.2113, float %quant.2147, float %quant.2151)
%quant.2153 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2148
%quant.2154 = load float, ptr addrspace(3) %quant.2153
%quant.2155 = call float @recipe.decode(float %quant.2154)
%quant.2156 = call float @recipe.state.madd(float %quant.2117, float %quant.2147, float %quant.2155)
%quant.2157 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2148
%quant.2158 = load float, ptr addrspace(3) %quant.2157
%quant.2159 = call float @recipe.decode(float %quant.2158)
%quant.2160 = call float @recipe.state.madd(float %quant.2121, float %quant.2147, float %quant.2159)
%quant.2161 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2148
%quant.2162 = load float, ptr addrspace(3) %quant.2161
%quant.2163 = call float @recipe.decode(float %quant.2162)
%quant.2164 = call float @recipe.state.madd(float %quant.2125, float %quant.2147, float %quant.2163)
%quant.2165 = lshr i64 %quant.2086, 16
%quant.2166 = and i64 %quant.2165, 255
%quant.2167 = shl i64 %quant.2166, 0
%quant.2168 = or i64 0, %quant.2167
%quant.2169 = lshr i64 %quant.1295, 16
%quant.2170 = and i64 %quant.2169, 255
%quant.2171 = shl i64 %quant.2170, 0
%quant.2172 = or i64 0, %quant.2171
%quant.2173 = lshr i64 %quant.1295, 24
%quant.2174 = and i64 %quant.2173, 255
%quant.2175 = shl i64 %quant.2174, 8
%quant.2176 = or i64 %quant.2172, %quant.2175
%quant.2177 = trunc i64 %quant.2176 to i16
%quant.2178 = bitcast i16 %quant.2177 to half
%quant.2179 = call float @recipe.state.from.f16(half %quant.2178)
%quant.2180 = trunc i64 %quant.2168 to i8
%quant.2181 = sext i8 %quant.2180 to i64
%quant.2182 = trunc i64 %quant.2181 to i32
%quant.2183 = call float @recipe.state.from.s32(i32 %quant.2182)
%quant.2184 = call float @recipe.state.mul(float %quant.2183, float %quant.2179)
%quant.2185 = call float @recipe.model.from.state(float %quant.2184)
%quant.2186 = call float @recipe.decode(float %quant.2185)
%quant.2187 = mul i32 %stride, 22
%quant.2188 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2187
%quant.2189 = load float, ptr addrspace(3) %quant.2188
%quant.2190 = call float @recipe.decode(float %quant.2189)
%quant.2191 = call float @recipe.state.madd(float %quant.2152, float %quant.2186, float %quant.2190)
%quant.2192 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2187
%quant.2193 = load float, ptr addrspace(3) %quant.2192
%quant.2194 = call float @recipe.decode(float %quant.2193)
%quant.2195 = call float @recipe.state.madd(float %quant.2156, float %quant.2186, float %quant.2194)
%quant.2196 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2187
%quant.2197 = load float, ptr addrspace(3) %quant.2196
%quant.2198 = call float @recipe.decode(float %quant.2197)
%quant.2199 = call float @recipe.state.madd(float %quant.2160, float %quant.2186, float %quant.2198)
%quant.2200 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2187
%quant.2201 = load float, ptr addrspace(3) %quant.2200
%quant.2202 = call float @recipe.decode(float %quant.2201)
%quant.2203 = call float @recipe.state.madd(float %quant.2164, float %quant.2186, float %quant.2202)
%quant.2204 = lshr i64 %quant.2086, 24
%quant.2205 = and i64 %quant.2204, 255
%quant.2206 = shl i64 %quant.2205, 0
%quant.2207 = or i64 0, %quant.2206
%quant.2208 = lshr i64 %quant.1295, 16
%quant.2209 = and i64 %quant.2208, 255
%quant.2210 = shl i64 %quant.2209, 0
%quant.2211 = or i64 0, %quant.2210
%quant.2212 = lshr i64 %quant.1295, 24
%quant.2213 = and i64 %quant.2212, 255
%quant.2214 = shl i64 %quant.2213, 8
%quant.2215 = or i64 %quant.2211, %quant.2214
%quant.2216 = trunc i64 %quant.2215 to i16
%quant.2217 = bitcast i16 %quant.2216 to half
%quant.2218 = call float @recipe.state.from.f16(half %quant.2217)
%quant.2219 = trunc i64 %quant.2207 to i8
%quant.2220 = sext i8 %quant.2219 to i64
%quant.2221 = trunc i64 %quant.2220 to i32
%quant.2222 = call float @recipe.state.from.s32(i32 %quant.2221)
%quant.2223 = call float @recipe.state.mul(float %quant.2222, float %quant.2218)
%quant.2224 = call float @recipe.model.from.state(float %quant.2223)
%quant.2225 = call float @recipe.decode(float %quant.2224)
%quant.2226 = mul i32 %stride, 23
%quant.2227 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2226
%quant.2228 = load float, ptr addrspace(3) %quant.2227
%quant.2229 = call float @recipe.decode(float %quant.2228)
%quant.2230 = call float @recipe.state.madd(float %quant.2191, float %quant.2225, float %quant.2229)
%quant.2231 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2226
%quant.2232 = load float, ptr addrspace(3) %quant.2231
%quant.2233 = call float @recipe.decode(float %quant.2232)
%quant.2234 = call float @recipe.state.madd(float %quant.2195, float %quant.2225, float %quant.2233)
%quant.2235 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2226
%quant.2236 = load float, ptr addrspace(3) %quant.2235
%quant.2237 = call float @recipe.decode(float %quant.2236)
%quant.2238 = call float @recipe.state.madd(float %quant.2199, float %quant.2225, float %quant.2237)
%quant.2239 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2226
%quant.2240 = load float, ptr addrspace(3) %quant.2239
%quant.2241 = call float @recipe.decode(float %quant.2240)
%quant.2242 = call float @recipe.state.madd(float %quant.2203, float %quant.2225, float %quant.2241)
%quant.2243 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 28
%quant.2244 = load i32, ptr addrspace(1) %quant.2243, align 4, !invariant.load !{}
%quant.2245 = zext i32 %quant.2244 to i64
%quant.2246 = lshr i64 %quant.2245, 0
%quant.2247 = and i64 %quant.2246, 255
%quant.2248 = shl i64 %quant.2247, 0
%quant.2249 = or i64 0, %quant.2248
%quant.2250 = lshr i64 %quant.1295, 16
%quant.2251 = and i64 %quant.2250, 255
%quant.2252 = shl i64 %quant.2251, 0
%quant.2253 = or i64 0, %quant.2252
%quant.2254 = lshr i64 %quant.1295, 24
%quant.2255 = and i64 %quant.2254, 255
%quant.2256 = shl i64 %quant.2255, 8
%quant.2257 = or i64 %quant.2253, %quant.2256
%quant.2258 = trunc i64 %quant.2257 to i16
%quant.2259 = bitcast i16 %quant.2258 to half
%quant.2260 = call float @recipe.state.from.f16(half %quant.2259)
%quant.2261 = trunc i64 %quant.2249 to i8
%quant.2262 = sext i8 %quant.2261 to i64
%quant.2263 = trunc i64 %quant.2262 to i32
%quant.2264 = call float @recipe.state.from.s32(i32 %quant.2263)
%quant.2265 = call float @recipe.state.mul(float %quant.2264, float %quant.2260)
%quant.2266 = call float @recipe.model.from.state(float %quant.2265)
%quant.2267 = call float @recipe.decode(float %quant.2266)
%quant.2268 = mul i32 %stride, 24
%quant.2269 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2268
%quant.2270 = load float, ptr addrspace(3) %quant.2269
%quant.2271 = call float @recipe.decode(float %quant.2270)
%quant.2272 = call float @recipe.state.madd(float %quant.2230, float %quant.2267, float %quant.2271)
%quant.2273 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2268
%quant.2274 = load float, ptr addrspace(3) %quant.2273
%quant.2275 = call float @recipe.decode(float %quant.2274)
%quant.2276 = call float @recipe.state.madd(float %quant.2234, float %quant.2267, float %quant.2275)
%quant.2277 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2268
%quant.2278 = load float, ptr addrspace(3) %quant.2277
%quant.2279 = call float @recipe.decode(float %quant.2278)
%quant.2280 = call float @recipe.state.madd(float %quant.2238, float %quant.2267, float %quant.2279)
%quant.2281 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2268
%quant.2282 = load float, ptr addrspace(3) %quant.2281
%quant.2283 = call float @recipe.decode(float %quant.2282)
%quant.2284 = call float @recipe.state.madd(float %quant.2242, float %quant.2267, float %quant.2283)
%quant.2285 = lshr i64 %quant.2245, 8
%quant.2286 = and i64 %quant.2285, 255
%quant.2287 = shl i64 %quant.2286, 0
%quant.2288 = or i64 0, %quant.2287
%quant.2289 = lshr i64 %quant.1295, 16
%quant.2290 = and i64 %quant.2289, 255
%quant.2291 = shl i64 %quant.2290, 0
%quant.2292 = or i64 0, %quant.2291
%quant.2293 = lshr i64 %quant.1295, 24
%quant.2294 = and i64 %quant.2293, 255
%quant.2295 = shl i64 %quant.2294, 8
%quant.2296 = or i64 %quant.2292, %quant.2295
%quant.2297 = trunc i64 %quant.2296 to i16
%quant.2298 = bitcast i16 %quant.2297 to half
%quant.2299 = call float @recipe.state.from.f16(half %quant.2298)
%quant.2300 = trunc i64 %quant.2288 to i8
%quant.2301 = sext i8 %quant.2300 to i64
%quant.2302 = trunc i64 %quant.2301 to i32
%quant.2303 = call float @recipe.state.from.s32(i32 %quant.2302)
%quant.2304 = call float @recipe.state.mul(float %quant.2303, float %quant.2299)
%quant.2305 = call float @recipe.model.from.state(float %quant.2304)
%quant.2306 = call float @recipe.decode(float %quant.2305)
%quant.2307 = mul i32 %stride, 25
%quant.2308 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2307
%quant.2309 = load float, ptr addrspace(3) %quant.2308
%quant.2310 = call float @recipe.decode(float %quant.2309)
%quant.2311 = call float @recipe.state.madd(float %quant.2272, float %quant.2306, float %quant.2310)
%quant.2312 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2307
%quant.2313 = load float, ptr addrspace(3) %quant.2312
%quant.2314 = call float @recipe.decode(float %quant.2313)
%quant.2315 = call float @recipe.state.madd(float %quant.2276, float %quant.2306, float %quant.2314)
%quant.2316 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2307
%quant.2317 = load float, ptr addrspace(3) %quant.2316
%quant.2318 = call float @recipe.decode(float %quant.2317)
%quant.2319 = call float @recipe.state.madd(float %quant.2280, float %quant.2306, float %quant.2318)
%quant.2320 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2307
%quant.2321 = load float, ptr addrspace(3) %quant.2320
%quant.2322 = call float @recipe.decode(float %quant.2321)
%quant.2323 = call float @recipe.state.madd(float %quant.2284, float %quant.2306, float %quant.2322)
%quant.2324 = lshr i64 %quant.2245, 16
%quant.2325 = and i64 %quant.2324, 255
%quant.2326 = shl i64 %quant.2325, 0
%quant.2327 = or i64 0, %quant.2326
%quant.2328 = lshr i64 %quant.1295, 16
%quant.2329 = and i64 %quant.2328, 255
%quant.2330 = shl i64 %quant.2329, 0
%quant.2331 = or i64 0, %quant.2330
%quant.2332 = lshr i64 %quant.1295, 24
%quant.2333 = and i64 %quant.2332, 255
%quant.2334 = shl i64 %quant.2333, 8
%quant.2335 = or i64 %quant.2331, %quant.2334
%quant.2336 = trunc i64 %quant.2335 to i16
%quant.2337 = bitcast i16 %quant.2336 to half
%quant.2338 = call float @recipe.state.from.f16(half %quant.2337)
%quant.2339 = trunc i64 %quant.2327 to i8
%quant.2340 = sext i8 %quant.2339 to i64
%quant.2341 = trunc i64 %quant.2340 to i32
%quant.2342 = call float @recipe.state.from.s32(i32 %quant.2341)
%quant.2343 = call float @recipe.state.mul(float %quant.2342, float %quant.2338)
%quant.2344 = call float @recipe.model.from.state(float %quant.2343)
%quant.2345 = call float @recipe.decode(float %quant.2344)
%quant.2346 = mul i32 %stride, 26
%quant.2347 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2346
%quant.2348 = load float, ptr addrspace(3) %quant.2347
%quant.2349 = call float @recipe.decode(float %quant.2348)
%quant.2350 = call float @recipe.state.madd(float %quant.2311, float %quant.2345, float %quant.2349)
%quant.2351 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2346
%quant.2352 = load float, ptr addrspace(3) %quant.2351
%quant.2353 = call float @recipe.decode(float %quant.2352)
%quant.2354 = call float @recipe.state.madd(float %quant.2315, float %quant.2345, float %quant.2353)
%quant.2355 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2346
%quant.2356 = load float, ptr addrspace(3) %quant.2355
%quant.2357 = call float @recipe.decode(float %quant.2356)
%quant.2358 = call float @recipe.state.madd(float %quant.2319, float %quant.2345, float %quant.2357)
%quant.2359 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2346
%quant.2360 = load float, ptr addrspace(3) %quant.2359
%quant.2361 = call float @recipe.decode(float %quant.2360)
%quant.2362 = call float @recipe.state.madd(float %quant.2323, float %quant.2345, float %quant.2361)
%quant.2363 = lshr i64 %quant.2245, 24
%quant.2364 = and i64 %quant.2363, 255
%quant.2365 = shl i64 %quant.2364, 0
%quant.2366 = or i64 0, %quant.2365
%quant.2367 = lshr i64 %quant.1295, 16
%quant.2368 = and i64 %quant.2367, 255
%quant.2369 = shl i64 %quant.2368, 0
%quant.2370 = or i64 0, %quant.2369
%quant.2371 = lshr i64 %quant.1295, 24
%quant.2372 = and i64 %quant.2371, 255
%quant.2373 = shl i64 %quant.2372, 8
%quant.2374 = or i64 %quant.2370, %quant.2373
%quant.2375 = trunc i64 %quant.2374 to i16
%quant.2376 = bitcast i16 %quant.2375 to half
%quant.2377 = call float @recipe.state.from.f16(half %quant.2376)
%quant.2378 = trunc i64 %quant.2366 to i8
%quant.2379 = sext i8 %quant.2378 to i64
%quant.2380 = trunc i64 %quant.2379 to i32
%quant.2381 = call float @recipe.state.from.s32(i32 %quant.2380)
%quant.2382 = call float @recipe.state.mul(float %quant.2381, float %quant.2377)
%quant.2383 = call float @recipe.model.from.state(float %quant.2382)
%quant.2384 = call float @recipe.decode(float %quant.2383)
%quant.2385 = mul i32 %stride, 27
%quant.2386 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2385
%quant.2387 = load float, ptr addrspace(3) %quant.2386
%quant.2388 = call float @recipe.decode(float %quant.2387)
%quant.2389 = call float @recipe.state.madd(float %quant.2350, float %quant.2384, float %quant.2388)
%quant.2390 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2385
%quant.2391 = load float, ptr addrspace(3) %quant.2390
%quant.2392 = call float @recipe.decode(float %quant.2391)
%quant.2393 = call float @recipe.state.madd(float %quant.2354, float %quant.2384, float %quant.2392)
%quant.2394 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2385
%quant.2395 = load float, ptr addrspace(3) %quant.2394
%quant.2396 = call float @recipe.decode(float %quant.2395)
%quant.2397 = call float @recipe.state.madd(float %quant.2358, float %quant.2384, float %quant.2396)
%quant.2398 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2385
%quant.2399 = load float, ptr addrspace(3) %quant.2398
%quant.2400 = call float @recipe.decode(float %quant.2399)
%quant.2401 = call float @recipe.state.madd(float %quant.2362, float %quant.2384, float %quant.2400)
%quant.2402 = getelementptr inbounds i8, ptr addrspace(1) %run.aligned2, i64 32
%quant.2403 = load i32, ptr addrspace(1) %quant.2402, align 4, !invariant.load !{}
%quant.2404 = zext i32 %quant.2403 to i64
%quant.2405 = lshr i64 %quant.2404, 0
%quant.2406 = and i64 %quant.2405, 255
%quant.2407 = shl i64 %quant.2406, 0
%quant.2408 = or i64 0, %quant.2407
%quant.2409 = lshr i64 %quant.1295, 16
%quant.2410 = and i64 %quant.2409, 255
%quant.2411 = shl i64 %quant.2410, 0
%quant.2412 = or i64 0, %quant.2411
%quant.2413 = lshr i64 %quant.1295, 24
%quant.2414 = and i64 %quant.2413, 255
%quant.2415 = shl i64 %quant.2414, 8
%quant.2416 = or i64 %quant.2412, %quant.2415
%quant.2417 = trunc i64 %quant.2416 to i16
%quant.2418 = bitcast i16 %quant.2417 to half
%quant.2419 = call float @recipe.state.from.f16(half %quant.2418)
%quant.2420 = trunc i64 %quant.2408 to i8
%quant.2421 = sext i8 %quant.2420 to i64
%quant.2422 = trunc i64 %quant.2421 to i32
%quant.2423 = call float @recipe.state.from.s32(i32 %quant.2422)
%quant.2424 = call float @recipe.state.mul(float %quant.2423, float %quant.2419)
%quant.2425 = call float @recipe.model.from.state(float %quant.2424)
%quant.2426 = call float @recipe.decode(float %quant.2425)
%quant.2427 = mul i32 %stride, 28
%quant.2428 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2427
%quant.2429 = load float, ptr addrspace(3) %quant.2428
%quant.2430 = call float @recipe.decode(float %quant.2429)
%quant.2431 = call float @recipe.state.madd(float %quant.2389, float %quant.2426, float %quant.2430)
%quant.2432 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2427
%quant.2433 = load float, ptr addrspace(3) %quant.2432
%quant.2434 = call float @recipe.decode(float %quant.2433)
%quant.2435 = call float @recipe.state.madd(float %quant.2393, float %quant.2426, float %quant.2434)
%quant.2436 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2427
%quant.2437 = load float, ptr addrspace(3) %quant.2436
%quant.2438 = call float @recipe.decode(float %quant.2437)
%quant.2439 = call float @recipe.state.madd(float %quant.2397, float %quant.2426, float %quant.2438)
%quant.2440 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2427
%quant.2441 = load float, ptr addrspace(3) %quant.2440
%quant.2442 = call float @recipe.decode(float %quant.2441)
%quant.2443 = call float @recipe.state.madd(float %quant.2401, float %quant.2426, float %quant.2442)
%quant.2444 = lshr i64 %quant.2404, 8
%quant.2445 = and i64 %quant.2444, 255
%quant.2446 = shl i64 %quant.2445, 0
%quant.2447 = or i64 0, %quant.2446
%quant.2448 = lshr i64 %quant.1295, 16
%quant.2449 = and i64 %quant.2448, 255
%quant.2450 = shl i64 %quant.2449, 0
%quant.2451 = or i64 0, %quant.2450
%quant.2452 = lshr i64 %quant.1295, 24
%quant.2453 = and i64 %quant.2452, 255
%quant.2454 = shl i64 %quant.2453, 8
%quant.2455 = or i64 %quant.2451, %quant.2454
%quant.2456 = trunc i64 %quant.2455 to i16
%quant.2457 = bitcast i16 %quant.2456 to half
%quant.2458 = call float @recipe.state.from.f16(half %quant.2457)
%quant.2459 = trunc i64 %quant.2447 to i8
%quant.2460 = sext i8 %quant.2459 to i64
%quant.2461 = trunc i64 %quant.2460 to i32
%quant.2462 = call float @recipe.state.from.s32(i32 %quant.2461)
%quant.2463 = call float @recipe.state.mul(float %quant.2462, float %quant.2458)
%quant.2464 = call float @recipe.model.from.state(float %quant.2463)
%quant.2465 = call float @recipe.decode(float %quant.2464)
%quant.2466 = mul i32 %stride, 29
%quant.2467 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2466
%quant.2468 = load float, ptr addrspace(3) %quant.2467
%quant.2469 = call float @recipe.decode(float %quant.2468)
%quant.2470 = call float @recipe.state.madd(float %quant.2431, float %quant.2465, float %quant.2469)
%quant.2471 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2466
%quant.2472 = load float, ptr addrspace(3) %quant.2471
%quant.2473 = call float @recipe.decode(float %quant.2472)
%quant.2474 = call float @recipe.state.madd(float %quant.2435, float %quant.2465, float %quant.2473)
%quant.2475 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2466
%quant.2476 = load float, ptr addrspace(3) %quant.2475
%quant.2477 = call float @recipe.decode(float %quant.2476)
%quant.2478 = call float @recipe.state.madd(float %quant.2439, float %quant.2465, float %quant.2477)
%quant.2479 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2466
%quant.2480 = load float, ptr addrspace(3) %quant.2479
%quant.2481 = call float @recipe.decode(float %quant.2480)
%quant.2482 = call float @recipe.state.madd(float %quant.2443, float %quant.2465, float %quant.2481)
%quant.2483 = lshr i64 %quant.2404, 16
%quant.2484 = and i64 %quant.2483, 255
%quant.2485 = shl i64 %quant.2484, 0
%quant.2486 = or i64 0, %quant.2485
%quant.2487 = lshr i64 %quant.1295, 16
%quant.2488 = and i64 %quant.2487, 255
%quant.2489 = shl i64 %quant.2488, 0
%quant.2490 = or i64 0, %quant.2489
%quant.2491 = lshr i64 %quant.1295, 24
%quant.2492 = and i64 %quant.2491, 255
%quant.2493 = shl i64 %quant.2492, 8
%quant.2494 = or i64 %quant.2490, %quant.2493
%quant.2495 = trunc i64 %quant.2494 to i16
%quant.2496 = bitcast i16 %quant.2495 to half
%quant.2497 = call float @recipe.state.from.f16(half %quant.2496)
%quant.2498 = trunc i64 %quant.2486 to i8
%quant.2499 = sext i8 %quant.2498 to i64
%quant.2500 = trunc i64 %quant.2499 to i32
%quant.2501 = call float @recipe.state.from.s32(i32 %quant.2500)
%quant.2502 = call float @recipe.state.mul(float %quant.2501, float %quant.2497)
%quant.2503 = call float @recipe.model.from.state(float %quant.2502)
%quant.2504 = call float @recipe.decode(float %quant.2503)
%quant.2505 = mul i32 %stride, 30
%quant.2506 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2505
%quant.2507 = load float, ptr addrspace(3) %quant.2506
%quant.2508 = call float @recipe.decode(float %quant.2507)
%quant.2509 = call float @recipe.state.madd(float %quant.2470, float %quant.2504, float %quant.2508)
%quant.2510 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2505
%quant.2511 = load float, ptr addrspace(3) %quant.2510
%quant.2512 = call float @recipe.decode(float %quant.2511)
%quant.2513 = call float @recipe.state.madd(float %quant.2474, float %quant.2504, float %quant.2512)
%quant.2514 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2505
%quant.2515 = load float, ptr addrspace(3) %quant.2514
%quant.2516 = call float @recipe.decode(float %quant.2515)
%quant.2517 = call float @recipe.state.madd(float %quant.2478, float %quant.2504, float %quant.2516)
%quant.2518 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2505
%quant.2519 = load float, ptr addrspace(3) %quant.2518
%quant.2520 = call float @recipe.decode(float %quant.2519)
%quant.2521 = call float @recipe.state.madd(float %quant.2482, float %quant.2504, float %quant.2520)
%quant.2522 = lshr i64 %quant.2404, 24
%quant.2523 = and i64 %quant.2522, 255
%quant.2524 = shl i64 %quant.2523, 0
%quant.2525 = or i64 0, %quant.2524
%quant.2526 = lshr i64 %quant.1295, 16
%quant.2527 = and i64 %quant.2526, 255
%quant.2528 = shl i64 %quant.2527, 0
%quant.2529 = or i64 0, %quant.2528
%quant.2530 = lshr i64 %quant.1295, 24
%quant.2531 = and i64 %quant.2530, 255
%quant.2532 = shl i64 %quant.2531, 8
%quant.2533 = or i64 %quant.2529, %quant.2532
%quant.2534 = trunc i64 %quant.2533 to i16
%quant.2535 = bitcast i16 %quant.2534 to half
%quant.2536 = call float @recipe.state.from.f16(half %quant.2535)
%quant.2537 = trunc i64 %quant.2525 to i8
%quant.2538 = sext i8 %quant.2537 to i64
%quant.2539 = trunc i64 %quant.2538 to i32
%quant.2540 = call float @recipe.state.from.s32(i32 %quant.2539)
%quant.2541 = call float @recipe.state.mul(float %quant.2540, float %quant.2536)
%quant.2542 = call float @recipe.model.from.state(float %quant.2541)
%quant.2543 = call float @recipe.decode(float %quant.2542)
%quant.2544 = mul i32 %stride, 31
%quant.2545 = getelementptr float, ptr addrspace(3) %x, i32 %quant.2544
%quant.2546 = load float, ptr addrspace(3) %quant.2545
%quant.2547 = call float @recipe.decode(float %quant.2546)
%quant.2548 = call float @recipe.state.madd(float %quant.2509, float %quant.2543, float %quant.2547)
%quant.2549 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.2544
%quant.2550 = load float, ptr addrspace(3) %quant.2549
%quant.2551 = call float @recipe.decode(float %quant.2550)
%quant.2552 = call float @recipe.state.madd(float %quant.2513, float %quant.2543, float %quant.2551)
%quant.2553 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.2544
%quant.2554 = load float, ptr addrspace(3) %quant.2553
%quant.2555 = call float @recipe.decode(float %quant.2554)
%quant.2556 = call float @recipe.state.madd(float %quant.2517, float %quant.2543, float %quant.2555)
%quant.2557 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.2544
%quant.2558 = load float, ptr addrspace(3) %quant.2557
%quant.2559 = call float @recipe.decode(float %quant.2558)
%quant.2560 = call float @recipe.state.madd(float %quant.2521, float %quant.2543, float %quant.2559)
%quant.2561 = insertelement <4 x float> poison, float %quant.2548, i32 0
%quant.2562 = insertelement <4 x float> %quant.2561, float %quant.2552, i32 1
%quant.2563 = insertelement <4 x float> %quant.2562, float %quant.2556, i32 2
%quant.2564 = insertelement <4 x float> %quant.2563, float %quant.2560, i32 3
ret <4 x float> %quant.2564
}
define internal float @recipe.model.dot.run(ptr addrspace(1) %matrix, i64 %row, i64 %k, i32 %node, ptr addrspace(3) %x, i32 %stride, i64 %length) #1 {
entry:
switch i32 %node, label %absent [
i32 1, label %q8_0
]
q8_0:
%q8_0.sum = call float @recipe_model_run_q8_0(ptr addrspace(1) %matrix, i64 %row, i64 %k, ptr addrspace(3) %x, i32 %stride, i64 %length)
ret float %q8_0.sum
absent:
unreachable
}







define internal i32 @recipe.tile.bytes() #1 {
entry:
ret i32 10240
}






declare void @llvm.assume(i1)
attributes #4 = { nounwind "nvvm.maxnreg"="128" }
define internal void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.span, i32 %n0.begin) #3 {
entry:
%n0.value = getelementptr i8, ptr addrspace(1) %values, i64 0
%n0.context = getelementptr i8, ptr addrspace(1) %values, i64 32
%n0.weights = getelementptr i8, ptr addrspace(1) %weights, i64 0
%clk.n0.zero = icmp eq i32 %tid, 0
%clk.n0.value = call i64 @recipe.clock()
%clk.n0.slot = select i1 %clk.n0.zero, i64 56, i64 64
%clk.n0.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n0.slot
store i64 %clk.n0.value, ptr addrspace(1) %clk.n0.ptr, align 8
%n0.split = getelementptr i8, ptr addrspace(1) %contexts, i64 120
br label %n0.p0.pre
n0.p0.pre:
%n0.p0.tiling = icmp uge i32 %n0.span, 2
br i1 %n0.p0.tiling, label %n0.p0.tile, label %n0.p0.untiled
n0.p0.tile:
%n0.p0.tiled.count = call i32 @packed_lanes4_body.q8_0( ptr addrspace(1) %samples, ptr addrspace(1) %n0.weights, ptr addrspace(1) %n0.value, i32 7, i32 256, i32 1, i32 1, i32 %n0.begin, i32 %n0.span, i1 false, i1 false, i32 %threads, i64 0, i32 1, i32 1, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0 )
br label %n0.p0.untiled
n0.p0.untiled:
%n0.p0.tiled = phi i32 [ 0, %n0.p0.pre ], [ %n0.p0.tiled.count, %n0.p0.tile ]
%n0.p0.rest.begin = add i32 %n0.begin, %n0.p0.tiled
%n0.p0.rest.span = sub i32 %n0.span, %n0.p0.tiled
%n0.p0.laned = call i32 @packed_lanes_body.q8_0( ptr addrspace(1) %samples, ptr addrspace(1) %n0.weights, ptr addrspace(1) %n0.value, ptr addrspace(1) %samples, i32 7, i32 256, i32 1, i32 1, i32 %n0.p0.rest.begin, i32 %n0.p0.rest.span, i1 false, i1 false, i32 %threads, i64 0, i32 1, i32 1, i32 0, i32 0, i32 0, i32 0, ptr addrspace(1) %n0.split, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0 )
%n0.p0.last.begin = add i32 %n0.p0.rest.begin, %n0.p0.laned
%n0.p0.last.span = sub i32 %n0.p0.rest.span, %n0.p0.laned
%n0.p0.rows.some = icmp ne i32 %n0.p0.last.span, 0
br i1 %n0.p0.rows.some, label %n0.p0.rows, label %n0.p0.rows.done
n0.p0.rows:
call void @packed_rows_body( ptr addrspace(1) %samples, ptr addrspace(1) %n0.weights, ptr addrspace(1) %n0.value, ptr addrspace(1) %samples, i32 7, i32 256, i32 1, i32 1, i32 %n0.p0.last.begin, i32 %n0.p0.last.span, i1 false, i1 false, i32 %threads, i64 0, i32 1, i32 1, i32 0, i32 0, i32 0, i32 0, ptr addrspace(1) %n0.split, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0 )
br label %n0.p0.rows.done
n0.p0.rows.done:
call void @grid_barrier(i32 %threads)
ret void
}
define internal void @recipe_model_inference_forward_body(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end) #1 {
entry:
%tid = call i32 @global_id()
%timing.inference.start.leader = icmp eq i32 %tid, 0
br i1 %timing.inference.start.leader, label %timing.inference.start.write, label %timing.inference.start.done
timing.inference.start.write:
%timing.inference.start.clock = call i64 @recipe.clock()
%timing.inference.start.base = getelementptr i8, ptr addrspace(1) %contexts, i64 40
store i64 %timing.inference.start.clock, ptr addrspace(1) %timing.inference.start.base, align 8
br label %timing.inference.start.done
timing.inference.start.done:
%n0.begin = add i32 %begin, 0
%n0.end = add i32 %end, 0
%n0.span = sub i32 %n0.end, %n0.begin
call void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.span, i32 %n0.begin)
%lc.values = getelementptr i8, ptr addrspace(1) %values, i64 0
%lc.column = getelementptr i8, ptr addrspace(1) %contexts, i64 88
%lc.position = sub i32 %n0.end, 1
%lc.position.wide = zext i32 %lc.position to i64
br label %lc.entry
lc.entry:
br label %lc.loop
lc.loop:
%lc.c = phi i32 [ %tid, %lc.entry ], [ %lc.c.next, %lc.step ]
%lc.more = icmp ult i32 %lc.c, 7
br i1 %lc.more, label %lc.step, label %lc.done
lc.step:
%lc.c.wide = zext i32 %lc.c to i64
%lc.row = mul i64 %lc.c.wide, 1
%lc.index = add i64 %lc.row, %lc.position.wide
%lc.from = getelementptr inbounds float, ptr addrspace(1) %lc.values, i64 %lc.index
%lc.value = load float, ptr addrspace(1) %lc.from
%lc.to = getelementptr inbounds float, ptr addrspace(1) %lc.column, i64 %lc.c.wide
store float %lc.value, ptr addrspace(1) %lc.to
%lc.c.next = add i32 %lc.c, %threads
br label %lc.loop
lc.done:
%timing.inference.end.clock = call i64 @recipe.clock()
%timing.inference.end.base = getelementptr i8, ptr addrspace(1) %contexts, i64 48
%timing.inference.end.prior = atomicrmw umax ptr addrspace(1) %timing.inference.end.base, i64 %timing.inference.end.clock monotonic
ret void
}
define protected ptx_kernel void @recipe_model_step(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %training) #4 {
entry:
%step.valid = icmp ult i32 %begin, 1
call void @llvm.assume(i1 %step.valid)
%rows.valid = icmp ule i32 %rows, 1
%rows.nonzero = icmp ne i32 %rows, 0
%rows.bounded = and i1 %rows.valid, %rows.nonzero
call void @llvm.assume(i1 %rows.bounded)
%step.end = add nuw i32 %begin, 1
call void @recipe_model_inference_forward_body(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %step.end)
ret void
}
define protected ptx_kernel void @recipe_model_forward(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %training) #4 {
entry:
call void @recipe_model_inference_forward_body(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end)
ret void
}

define internal i32 @packed_lanes_body.q8_0(
ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %routing, i32 %rows, i32 %terms, i32 %in.length, i32 %out.length, i32 %out.begin, i32 %out.span,
i1 %has.bias, i1 %relu, i32 %threads, i64 %weight.base, i32 %decode, i32 %node, i32 %mode, i32 %hidden, i32 %experts, i32 %top,
ptr addrspace(1) %split.scratch, i32 %row.first, i32 %row.period, i32 %row.share, i32 %in.first, i32 %in.period, i32 %in.share ) #3 { entry:
%lid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
%group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
%block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
%groups = udiv i32 %threads, %block
%width = call i32 @recipe.wavefront.width()
%waves = udiv i32 %block, %width
%wave = udiv i32 %lid, %width
%lane = urem i32 %lid, %width
%wave.first = icmp eq i32 %wave, 0
%state.zero = call float @recipe.state.from.u1(i1 false)
%terms.wide = zext i32 %terms to i64
%rows.wide = zext i32 %rows to i64
%in.length.wide = zext i32 %in.length to i64
%out.length.wide = zext i32 %out.length to i64
%in.share.zero = icmp eq i32 %in.share, 0
%in.share.nonzero = select i1 %in.share.zero, i32 1, i32 %in.share
%hidden.zero = icmp eq i32 %hidden, 0
%hidden.nonzero = select i1 %hidden.zero, i32 1, i32 %hidden
%hidden.wide = zext i32 %hidden.nonzero to i64
%expert = icmp ne i32 %mode, 0
%down = icmp eq i32 %mode, 2
%unit = call i32 @recipe.model.dot.run.length(i32 %node)
%unit.wide = zext i32 %unit to i64
; The tile holds the staged input, one part per lane of the workgroup, then
; 64 slot experts and their 64 routing weights.
%tile.bytes = call i32 @recipe.tile.bytes()
%parts.room = mul i32 %block, 4
%routes.room = mul i32 64, 4
%routes.room.ids = add i32 %routes.room, 256
%fixed.room.parts = add i32 %parts.room, %routes.room.ids
%fixed.room = add i32 %fixed.room.parts, 32
%tile.fits = icmp ugt i32 %tile.bytes, %fixed.room
%tile.left = sub i32 %tile.bytes, %fixed.room
%tile.spare = select i1 %tile.fits, i32 %tile.left, i32 0
%tile.values = udiv i32 %tile.spare, 4
%chunk.units.room = udiv i32 %tile.values, %unit
%units = udiv i32 %terms, %unit
%chunk.units.over = icmp ugt i32 %chunk.units.room, %units
%chunk.units = select i1 %chunk.units.over, i32 %units, i32 %chunk.units.room
%chunk.span = mul i32 %chunk.units, %unit
%x.bytes = mul i32 %chunk.span, 4
%x.over = add i32 %x.bytes, 15
%x.aligned = and i32 %x.over, -16
%parts = getelementptr i8, ptr addrspace(3) @contraction_tile_f32, i32 %x.aligned
%ids = getelementptr i8, ptr addrspace(3) %parts, i32 %parts.room
%scales = getelementptr i8, ptr addrspace(3) %ids, i32 256
; Each workgroup takes every %groups-th group of rows; its teams take them in
; rounds, and with fewer groups than waves a team is several waves.
%row.groups.over = add i32 %rows, %width
%row.groups.raised = sub i32 %row.groups.over, 1
%row.groups = udiv i32 %row.groups.raised, %width
%per.group.over = add i32 %row.groups, %groups
%per.group.raised = sub i32 %per.group.over, 1
%per.group.raw = udiv i32 %per.group.raised, %groups
%per.group.some = icmp ugt i32 %per.group.raw, 0
%per.group = select i1 %per.group.some, i32 %per.group.raw, i32 1
%teams.over = icmp ugt i32 %per.group, %waves
%teams.plain = select i1 %teams.over, i32 %waves, i32 %per.group
%team.knob = call i32 @recipe.model.lane.team(i32 %node)
%team.knob.set = icmp ne i32 %team.knob, 0
%team.knob.over = icmp ugt i32 %team.knob, %waves
%team.knob.size = select i1 %team.knob.over, i32 %waves, i32 %team.knob
%team.knob.size.nz = select i1 %team.knob.set, i32 %team.knob.size, i32 1
%team.knob.teams = udiv i32 %waves, %team.knob.size.nz
%team.knob.fewer = icmp ult i32 %per.group, %team.knob.teams
%team.knob.teams.used = select i1 %team.knob.fewer, i32 %per.group, i32 %team.knob.teams
%teams = select i1 %team.knob.set, i32 %team.knob.teams.used, i32 %teams.plain
%team.size.plain = udiv i32 %waves, %teams
%team.size = select i1 %team.knob.set, i32 %team.knob.size, i32 %team.size.plain
%team = udiv i32 %wave, %team.size
%part = urem i32 %wave, %team.size
%team.in = icmp ult i32 %team, %teams
%rounds.over = add i32 %per.group, %teams
%rounds.raised = sub i32 %rounds.over, 1
%rounds = udiv i32 %rounds.raised, %teams
%leads = icmp eq i32 %part, 0
%chunk.some = icmp ugt i32 %chunk.units, 0
%top.over = icmp ugt i32 %top, 64
%top.fails = and i1 %expert, %top.over
%down.straddle = urem i32 %hidden.nonzero, %unit
%down.straddles = icmp ne i32 %down.straddle, 0
%down.fails = and i1 %down, %down.straddles
%fails.some = or i1 %top.fails, %down.fails
%fails.none = xor i1 %fails.some, true
%takes = and i1 %chunk.some, %fails.none
; A plain sum with fewer groups of rows than workgroups, whose inputs fit one
; chunk, splits each row's units across workgroups too: each takes a group of
; rows and a slice of their units, leaves its parts in the split scratch, and
; after a grid barrier every thread adds up rows.
%split.fewer = icmp ult i32 %row.groups, %groups
%split.able = icmp ne ptr addrspace(1) %split.scratch, null
%split.whole = icmp eq i32 %chunk.units, %units
%split.plain = icmp eq i32 %mode, 0
%split.a = and i1 %split.fewer, %split.able
%split.b = and i1 %split.whole, %split.plain
%split = and i1 %split.a, %split.b
%slices = udiv i32 %groups, %row.groups
%split.row.group = urem i32 %group, %row.groups
%split.slice = udiv i32 %group, %row.groups
%split.live = icmp ult i32 %split.slice, %slices
%split.step.waves = mul i32 %slices, %waves
%split.slice.waves = mul i32 %split.slice, %waves
%split.first.unit = add i32 %split.slice.waves, %wave
%split.row.lane0 = mul i32 %split.row.group, %width
%split.row = add i32 %split.row.lane0, %lane
%split.row.in = icmp ult i32 %split.row, %rows
%split.row.live = and i1 %split.live, %split.row.in
%split.row.safe = select i1 %split.row.live, i32 %split.row, i32 0
%split.row.wide = zext i32 %split.row.safe to i64
%split.row.index = mul i64 %split.row.wide, %terms.wide
%split.row.base = add i64 %weight.base, %split.row.index
%split.threads.id.base = mul i32 %group, %block
%split.thread = add i32 %split.threads.id.base, %lid
%position.end = add i32 %out.begin, %out.span
br i1 %takes, label %position.loop, label %exit
position.loop:
%position.index = phi i32 [ %out.begin, %entry ], [ %position.next, %chunk.done ]
%position.more = icmp ult i32 %position.index, %position.end
br i1 %position.more, label %position.step, label %exit
position.step:
%position = zext i32 %position.index to i64
br i1 %split, label %split.stage, label %position.route
position.route:
br i1 %expert, label %route.entry, label %chunk.enter
split.stage:
%ss.c = phi i32 [ %lid, %position.step ], [ %ss.c.next, %split.stage.step ]
%ss.more = icmp ult i32 %ss.c, %terms
br i1 %ss.more, label %split.stage.step, label %split.staged
split.stage.step:
%ss.k.period = udiv i32 %ss.c, %in.share.nonzero
%ss.k.within = urem i32 %ss.c, %in.share.nonzero
%ss.k.base = mul i32 %ss.k.period, %in.period
%ss.k.placed = add i32 %ss.k.base, %ss.k.within
%ss.k.periodic = icmp ne i32 %in.period, 0
%ss.k.share = select i1 %ss.k.periodic, i32 %ss.k.placed, i32 %ss.c
%ss.k.global = add i32 %ss.k.share, %in.first
%ss.channel = zext i32 %ss.k.global to i64
%ss.index = mul i64 %ss.channel, %in.length.wide
%ss.at = add i64 %ss.index, %position
%ss.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %ss.at
%ss.value = load float, ptr addrspace(1) %ss.ptr, align 4
%ss.slot = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %ss.c
store float %ss.value, ptr addrspace(3) %ss.slot, align 4
%ss.c.next = add i32 %ss.c, %block
br label %split.stage
split.staged:
call void @llvm.nvvm.barrier0()
br label %split.unit
split.unit:
%su = phi i32 [ %split.first.unit, %split.staged ], [ %su.next, %split.unit.step ]
%su.sum = phi float [ %state.zero, %split.staged ], [ %su.sum.next, %split.unit.step ]
%su.more = icmp ult i32 %su, %units
%su.go = and i1 %su.more, %split.live
br i1 %su.go, label %split.unit.step, label %split.unit.done
split.unit.step:
%su.start = mul i32 %su, %unit
%su.start.wide = zext i32 %su.start to i64
%su.index = add i64 %split.row.base, %su.start.wide
%su.x = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %su.start
%su.k = sub i64 %su.index, %split.row.index
%su.run = call float @recipe_model_run_q8_0(ptr addrspace(1) %weights, i64 %split.row.wide, i64 %su.k, ptr addrspace(3) %su.x, i32 1, i64 %terms.wide)
%su.sum.next = call float @recipe.state.add(float %su.sum, float %su.run)
%su.next = add i32 %su, %split.step.waves
br label %split.unit
split.unit.done:
%sp.ptr = getelementptr float, ptr addrspace(3) %parts, i32 %lid
store float %su.sum, ptr addrspace(3) %sp.ptr, align 4
call void @llvm.nvvm.barrier0()
%sp.lead = icmp eq i32 %wave, 0
%sp.write = and i1 %sp.lead, %split.row.live
br i1 %sp.write, label %split.parts, label %split.written
split.parts:
%sw = phi i32 [ 1, %split.unit.done ], [ %sw.next, %split.parts.step ]
%sw.total = phi float [ %su.sum, %split.unit.done ], [ %sw.total.next, %split.parts.step ]
%sw.more = icmp ult i32 %sw, %waves
br i1 %sw.more, label %split.parts.step, label %split.parts.store
split.parts.step:
%sw.lane0 = mul i32 %sw, %width
%sw.slot = add i32 %sw.lane0, %lane
%sw.ptr = getelementptr float, ptr addrspace(3) %parts, i32 %sw.slot
%sw.value = load float, ptr addrspace(3) %sw.ptr, align 4
%sw.total.next = call float @recipe.state.add(float %sw.total, float %sw.value)
%sw.next = add i32 %sw, 1
br label %split.parts
split.parts.store:
%sg.slice = mul i32 %split.slice, %rows
%sg.at = add i32 %sg.slice, %split.row
%sg.ptr = getelementptr float, ptr addrspace(1) %split.scratch, i32 %sg.at
store float %sw.total, ptr addrspace(1) %sg.ptr, align 4
br label %split.written
split.written:
call void @grid_barrier(i32 %threads)
br label %split.gather
split.gather:
%sr = phi i32 [ %split.thread, %split.written ], [ %sr.next, %split.gathered ]
%sr.more = icmp ult i32 %sr, %rows
br i1 %sr.more, label %split.gather.row, label %split.done
split.gather.row:
%sa = phi i32 [ 0, %split.gather ], [ %sa.next, %split.gather.add ]
%sa.total = phi float [ %state.zero, %split.gather ], [ %sa.total.next, %split.gather.add ]
%sa.more = icmp ult i32 %sa, %slices
br i1 %sa.more, label %split.gather.add, label %split.gathered.store
split.gather.add:
%sa.slice = mul i32 %sa, %rows
%sa.at = add i32 %sa.slice, %sr
%sa.ptr = getelementptr float, ptr addrspace(1) %split.scratch, i32 %sa.at
%sa.value = load volatile float, ptr addrspace(1) %sa.ptr, align 4
%sa.total.next = call float @recipe.state.add(float %sa.total, float %sa.value)
%sa.next = add i32 %sa, 1
br label %split.gather.row
split.gathered.store:
call void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 true, i1 true, i32 %sr, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position, i64 %weight.base, float %sa.total, i32 %row.first, i32 %row.period, i32 %row.share )
br label %split.gathered
split.gathered:
%sr.next = add i32 %sr, %threads
br label %split.gather
split.done:
call void @grid_barrier(i32 %threads)
br label %chunk.done
; The first wave lists the experts the position routed to in ascending order,
; as the row body does; a slot no expert fills reads expert 0 and adds nothing.
route.entry:
%route.share.over = add i32 %experts, %width
%route.share.raised = sub i32 %route.share.over, 1
%route.share = udiv i32 %route.share.raised, %width
%route.first = mul i32 %lane, %route.share
%route.first.end = add i32 %route.first, %route.share
%route.end.over = icmp ugt i32 %route.first.end, %experts
%route.end = select i1 %route.end.over, i32 %experts, i32 %route.first.end
br i1 %wave.first, label %route.clear, label %route.counted
route.clear:
%clear.c = phi i32 [ %lane, %route.entry ], [ %clear.c.next, %route.clear.step ]
%clear.more = icmp ult i32 %clear.c, %top
br i1 %clear.more, label %route.clear.step, label %route.count.entry
route.clear.step:
%clear.id = getelementptr i32, ptr addrspace(3) %ids, i32 %clear.c
store i32 0, ptr addrspace(3) %clear.id, align 4
%clear.scale = getelementptr float, ptr addrspace(3) %scales, i32 %clear.c
store float %state.zero, ptr addrspace(3) %clear.scale, align 4
%clear.c.next = add i32 %clear.c, %width
br label %route.clear
route.count.entry:
br label %route.count
route.count:
%route.ce = phi i32 [ %route.first, %route.count.entry ], [ %route.ce.next, %route.count.step ]
%route.count.value = phi i32 [ 0, %route.count.entry ], [ %route.count.next, %route.count.step ]
%route.count.more = icmp ult i32 %route.ce, %route.end
br i1 %route.count.more, label %route.count.step, label %route.count.done
route.count.step:
%route.ce.wide = zext i32 %route.ce to i64
%route.ce.row = mul i64 %route.ce.wide, %out.length.wide
%route.ce.index = add i64 %route.ce.row, %position
%route.ce.ptr = getelementptr inbounds float, ptr addrspace(1) %routing, i64 %route.ce.index
%route.ce.weight = load float, ptr addrspace(1) %route.ce.ptr, align 4
%route.ce.zero = call i1 @recipe.oeq(float %route.ce.weight, float 0.0)
%route.ce.taken = xor i1 %route.ce.zero, true
%route.ce.add = zext i1 %route.ce.taken to i32
%route.count.next = add i32 %route.count.value, %route.ce.add
%route.ce.next = add i32 %route.ce, 1
br label %route.count
route.count.done:
%route.count.slot = getelementptr i32, ptr addrspace(3) %parts, i32 %lane
store i32 %route.count.value, ptr addrspace(3) %route.count.slot, align 4
br label %route.counted
route.counted:
call void @llvm.nvvm.barrier0()
br i1 %wave.first, label %route.prefix, label %route.written
route.prefix:
%route.pl = phi i32 [ 0, %route.counted ], [ %route.pl.next, %route.prefix.step ]
%route.offset = phi i32 [ 0, %route.counted ], [ %route.offset.next, %route.prefix.step ]
%route.prefix.more = icmp ult i32 %route.pl, %lane
br i1 %route.prefix.more, label %route.prefix.step, label %route.loop
route.prefix.step:
%route.pl.slot = getelementptr i32, ptr addrspace(3) %parts, i32 %route.pl
%route.pl.count = load i32, ptr addrspace(3) %route.pl.slot, align 4
%route.offset.next = add i32 %route.offset, %route.pl.count
%route.pl.next = add i32 %route.pl, 1
br label %route.prefix
route.loop:
%route.e = phi i32 [ %route.first, %route.prefix ], [ %route.e.next, %route.advance ]
%route.slot = phi i32 [ %route.offset, %route.prefix ], [ %route.slot.next, %route.advance ]
%route.more.e = icmp ult i32 %route.e, %route.end
%route.more.slot = icmp ult i32 %route.slot, %top
%route.more = and i1 %route.more.e, %route.more.slot
br i1 %route.more, label %route.step, label %route.written
route.step:
%route.e.wide = zext i32 %route.e to i64
%route.row = mul i64 %route.e.wide, %out.length.wide
%route.index = add i64 %route.row, %position
%route.ptr = getelementptr inbounds float, ptr addrspace(1) %routing, i64 %route.index
%route.weight = load float, ptr addrspace(1) %route.ptr, align 4
%route.zero = call i1 @recipe.oeq(float %route.weight, float 0.0)
br i1 %route.zero, label %route.advance, label %route.take
route.take:
%route.id.ptr = getelementptr i32, ptr addrspace(3) %ids, i32 %route.slot
store i32 %route.e, ptr addrspace(3) %route.id.ptr, align 4
%route.scale = call float @recipe.decode(float %route.weight)
%route.scale.ptr = getelementptr float, ptr addrspace(3) %scales, i32 %route.slot
store float %route.scale, ptr addrspace(3) %route.scale.ptr, align 4
br label %route.advance
route.advance:
%route.took = xor i1 %route.zero, true
%route.step.slot = zext i1 %route.took to i32
%route.slot.next = add i32 %route.slot, %route.step.slot
%route.e.next = add i32 %route.e, 1
br label %route.loop
route.written:
call void @llvm.nvvm.barrier0()
br label %chunk.enter
chunk.enter:
br label %chunk.loop
chunk.loop:
%chunk.base = phi i32 [ 0, %chunk.enter ], [ %chunk.next, %round.loop.end ]
%chunk.remaining = sub i32 %terms, %chunk.base
%chunk.over = icmp ugt i32 %chunk.remaining, %chunk.span
%chunk.terms = select i1 %chunk.over, i32 %chunk.span, i32 %chunk.remaining
%chunk.end = add i32 %chunk.base, %chunk.terms
%chunk.first = icmp eq i32 %chunk.base, 0
%chunk.last = icmp eq i32 %chunk.end, %terms
%chunk.units.here = udiv i32 %chunk.terms, %unit
br label %stage.loop
stage.loop:
%stage.c = phi i32 [ %lid, %chunk.loop ], [ %stage.c.next, %stage.step ]
%stage.more = icmp ult i32 %stage.c, %chunk.terms
br i1 %stage.more, label %stage.step, label %stage.done
stage.step:
%stage.k = add i32 %stage.c, %chunk.base
%stage.k.period = udiv i32 %stage.k, %in.share.nonzero
%stage.k.within = urem i32 %stage.k, %in.share.nonzero
%stage.k.base = mul i32 %stage.k.period, %in.period
%stage.k.placed = add i32 %stage.k.base, %stage.k.within
%stage.k.periodic = icmp ne i32 %in.period, 0
%stage.k.share = select i1 %stage.k.periodic, i32 %stage.k.placed, i32 %stage.k
%stage.k.global = add i32 %stage.k.share, %in.first
%stage.channel = zext i32 %stage.k.global to i64
%stage.index = mul i64 %stage.channel, %in.length.wide
%stage.at = add i64 %stage.index, %position
%stage.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %stage.at
%stage.value = load float, ptr addrspace(1) %stage.ptr, align 4
%stage.slot = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %stage.c
store float %stage.value, ptr addrspace(3) %stage.slot, align 4
%stage.c.next = add i32 %stage.c, %block
br label %stage.loop
stage.done:
call void @llvm.nvvm.barrier0()
br label %round.loop
round.loop:
%round = phi i32 [ 0, %stage.done ], [ %round.next, %round.done ]
%round.more = icmp ult i32 %round, %rounds
br i1 %round.more, label %round.step, label %round.loop.end
round.step:
%slot.base = mul i32 %round, %teams
%slot = add i32 %slot.base, %team
%slot.stride = mul i32 %slot, %groups
%row.group = add i32 %slot.stride, %group
%row.group.in = icmp ult i32 %row.group, %row.groups
%team.live = and i1 %team.in, %row.group.in
%row.lane0 = mul i32 %row.group, %width
%row = add i32 %row.lane0, %lane
%row.in = icmp ult i32 %row, %rows
%row.live = and i1 %team.live, %row.in
%row.safe = select i1 %row.live, i32 %row, i32 0
%row.wide = zext i32 %row.safe to i64
; A gate or up table reads row r % hidden of the expert in slot r / hidden.
%in.slot = udiv i32 %row.safe, %hidden.nonzero
%in.slot.safe = select i1 %expert, i32 %in.slot, i32 0
%in.id.ptr = getelementptr i32, ptr addrspace(3) %ids, i32 %in.slot.safe
%in.id = load i32, ptr addrspace(3) %in.id.ptr, align 4
%in.id.wide = zext i32 %in.id to i64
%in.f = urem i32 %row.safe, %hidden.nonzero
%in.f.wide = zext i32 %in.f to i64
%in.erow.base = mul i64 %in.id.wide, %hidden.wide
%in.erow = add i64 %in.erow.base, %in.f.wide
%weight.row = select i1 %expert, i64 %in.erow, i64 %row.wide
br label %unit.loop
unit.loop:
%u = phi i32 [ %part, %round.step ], [ %u.next, %unit.step ]
%sum = phi float [ %state.zero, %round.step ], [ %sum.next, %unit.step ]
%u.more = icmp ult i32 %u, %chunk.units.here
%u.go = and i1 %u.more, %team.live
br i1 %u.go, label %unit.step, label %unit.done
unit.step:
%u.start = mul i32 %u, %unit
%k0 = add i32 %chunk.base, %u.start
%k0.wide = zext i32 %k0 to i64
; A down table reads, for the inputs of slot s, row r of slot s's expert, and
; scales the part by the slot's routing weight.
%down.slot = udiv i32 %k0, %hidden.nonzero
%down.slot.safe = select i1 %down, i32 %down.slot, i32 0
%down.id.ptr = getelementptr i32, ptr addrspace(3) %ids, i32 %down.slot.safe
%down.id = load i32, ptr addrspace(3) %down.id.ptr, align 4
%down.scale.ptr = getelementptr float, ptr addrspace(3) %scales, i32 %down.slot.safe
%down.scale = load float, ptr addrspace(3) %down.scale.ptr, align 4
%down.id.wide = zext i32 %down.id to i64
%down.erow.base = mul i64 %down.id.wide, %rows.wide
%down.erow = add i64 %down.erow.base, %row.wide
%down.slot.wide = zext i32 %down.slot.safe to i64
%down.slot.start = mul i64 %down.slot.wide, %hidden.wide
%down.within = sub i64 %k0.wide, %down.slot.start
%plain.within = add i64 %weight.base, %k0.wide
%down.k = add i64 %weight.base, %down.within
%run.row = select i1 %down, i64 %down.erow, i64 %weight.row
%run.k = select i1 %down, i64 %down.k, i64 %plain.within
%x = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %u.start
%run.length = select i1 %down, i64 %hidden.wide, i64 %terms.wide
%run = call float @recipe_model_run_q8_0(ptr addrspace(1) %weights, i64 %run.row, i64 %run.k, ptr addrspace(3) %x, i32 1, i64 %run.length)
%run.scaled = call float @recipe.state.mul(float %run, float %down.scale)
%run.part = select i1 %down, float %run.scaled, float %run
%sum.next = call float @recipe.state.add(float %sum, float %run.part)
%u.next = add i32 %u, %team.size
br label %unit.loop
unit.done:
%part.ptr = getelementptr float, ptr addrspace(3) %parts, i32 %lid
store float %sum, ptr addrspace(3) %part.ptr, align 4
call void @llvm.nvvm.barrier0()
%store.now = and i1 %leads, %row.live
br i1 %store.now, label %gather.loop, label %round.done
gather.loop:
%g = phi i32 [ 1, %unit.done ], [ %g.next, %gather.step ]
%total = phi float [ %sum, %unit.done ], [ %total.next, %gather.step ]
%g.more = icmp ult i32 %g, %team.size
br i1 %g.more, label %gather.step, label %gather.store
gather.step:
%g.wave = add i32 %wave, %g
%g.lane0 = mul i32 %g.wave, %width
%g.slot = add i32 %g.lane0, %lane
%g.ptr = getelementptr float, ptr addrspace(3) %parts, i32 %g.slot
%g.value = load float, ptr addrspace(3) %g.ptr, align 4
%total.next = call float @recipe.state.add(float %total, float %g.value)
%g.next = add i32 %g, 1
br label %gather.loop
gather.store:
call void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 %chunk.first, i1 %chunk.last, i32 %row, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position, i64 %weight.base, float %total, i32 %row.first, i32 %row.period, i32 %row.share )
br label %round.done
round.done:
call void @llvm.nvvm.barrier0()
%round.next = add i32 %round, 1
br label %round.loop
round.loop.end:
%chunk.next = add i32 %chunk.base, %chunk.terms
%chunk.more = icmp ult i32 %chunk.next, %terms
br i1 %chunk.more, label %chunk.loop, label %chunk.done
chunk.done:
%position.next = add i32 %position.index, 1
br label %position.loop
exit:
%handled = select i1 %takes, i32 %out.span, i32 0
ret i32 %handled
}

define internal i32 @packed_lanes4_body.q8_0(
ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %rows, i32 %terms, i32 %in.length, i32 %out.length, i32 %out.begin, i32 %out.span,
i1 %has.bias, i1 %relu, i32 %threads, i64 %weight.base, i32 %decode, i32 %node, i32 %row.first, i32 %row.period, i32 %row.share, i32 %in.first, i32 %in.period, i32 %in.share ) #3 { entry:
%lid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
%group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
%block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
%groups = udiv i32 %threads, %block
%width = call i32 @recipe.wavefront.width()
%waves = udiv i32 %block, %width
%wave = udiv i32 %lid, %width
%lane = urem i32 %lid, %width
%state.zero = call float @recipe.state.from.u1(i1 false)
%terms.wide = zext i32 %terms to i64
%in.length.wide = zext i32 %in.length to i64
%out.length.wide = zext i32 %out.length to i64
%in.share.zero = icmp eq i32 %in.share, 0
%in.share.nonzero = select i1 %in.share.zero, i32 1, i32 %in.share
%unit = call i32 @recipe.model.dot.run.length(i32 %node)
%unit.wide = zext i32 %unit to i64
; The tile holds four staged columns, then four parts per lane of the workgroup.
%tile.bytes = call i32 @recipe.tile.bytes()
%parts.lane = mul i32 %block, 4
%parts.room = mul i32 %parts.lane, 4
%fixed.room = add i32 %parts.room, 32
%tile.fits = icmp ugt i32 %tile.bytes, %fixed.room
%tile.left = sub i32 %tile.bytes, %fixed.room
%tile.spare = select i1 %tile.fits, i32 %tile.left, i32 0
%tile.values = udiv i32 %tile.spare, 4
%unit.four = mul i32 %unit, 4
%chunk.units.room = udiv i32 %tile.values, %unit.four
%units = udiv i32 %terms, %unit
%chunk.units.over = icmp ugt i32 %chunk.units.room, %units
%chunk.units = select i1 %chunk.units.over, i32 %units, i32 %chunk.units.room
%chunk.span = mul i32 %chunk.units, %unit
%x.values = mul i32 %chunk.span, 4
%x.bytes = mul i32 %x.values, 4
%x.over = add i32 %x.bytes, 15
%x.aligned = and i32 %x.over, -16
%parts = getelementptr i8, ptr addrspace(3) @contraction_tile_f32, i32 %x.aligned
%row.groups.over = add i32 %rows, %width
%row.groups.raised = sub i32 %row.groups.over, 1
%row.groups = udiv i32 %row.groups.raised, %width
%per.group.over = add i32 %row.groups, %groups
%per.group.raised = sub i32 %per.group.over, 1
%per.group.raw = udiv i32 %per.group.raised, %groups
%per.group.some = icmp ugt i32 %per.group.raw, 0
%per.group = select i1 %per.group.some, i32 %per.group.raw, i32 1
%teams.over = icmp ugt i32 %per.group, %waves
%teams = select i1 %teams.over, i32 %waves, i32 %per.group
%team.size = udiv i32 %waves, %teams
%team = udiv i32 %wave, %team.size
%part = urem i32 %wave, %team.size
%team.in = icmp ult i32 %team, %teams
%rounds.over = add i32 %per.group, %teams
%rounds.raised = sub i32 %rounds.over, 1
%rounds = udiv i32 %rounds.raised, %teams
%leads = icmp eq i32 %part, 0
%chunk.some = icmp ugt i32 %chunk.units, 0
; A window of two or more positions takes tiles of four, the last one partial.
%tiles.over = add i32 %out.span, 3
%tiles.raw = udiv i32 %tiles.over, 4
%tiles.span = icmp uge i32 %out.span, 2
%tiles.take = and i1 %chunk.some, %tiles.span
%tiles = select i1 %tiles.take, i32 %tiles.raw, i32 0
%lane.parts = mul i32 %lid, 4
br label %tile.loop
tile.loop:
%tile = phi i32 [ 0, %entry ], [ %tile.next, %chunk.done ]
%tile.more = icmp ult i32 %tile, %tiles
br i1 %tile.more, label %tile.step, label %exit
tile.step:
%tile.first = mul i32 %tile, 4
%tile.remaining = sub i32 %out.span, %tile.first
%tile.whole = icmp ugt i32 %tile.remaining, 4
%tile.count = select i1 %tile.whole, i32 4, i32 %tile.remaining
%position0.index = add i32 %out.begin, %tile.first
%position0 = zext i32 %position0.index to i64
br label %chunk.loop
chunk.loop:
%chunk.base = phi i32 [ 0, %tile.step ], [ %chunk.next, %round.loop.end ]
%chunk.remaining = sub i32 %terms, %chunk.base
%chunk.over = icmp ugt i32 %chunk.remaining, %chunk.span
%chunk.terms = select i1 %chunk.over, i32 %chunk.span, i32 %chunk.remaining
%chunk.end = add i32 %chunk.base, %chunk.terms
%chunk.first = icmp eq i32 %chunk.base, 0
%chunk.last = icmp eq i32 %chunk.end, %terms
%chunk.units.here = udiv i32 %chunk.terms, %unit
%chunk.base.wide = zext i32 %chunk.base to i64
%stage.count = mul i32 %chunk.terms, 4
br label %stage.loop
stage.loop:
%stage.c = phi i32 [ %lid, %chunk.loop ], [ %stage.c.next, %stage.step ]
%stage.more = icmp ult i32 %stage.c, %stage.count
br i1 %stage.more, label %stage.step, label %stage.done
stage.step:
%stage.t = udiv i32 %stage.c, %chunk.terms
%stage.local = urem i32 %stage.c, %chunk.terms
%stage.k = add i32 %stage.local, %chunk.base
%stage.k.period = udiv i32 %stage.k, %in.share.nonzero
%stage.k.within = urem i32 %stage.k, %in.share.nonzero
%stage.k.base = mul i32 %stage.k.period, %in.period
%stage.k.placed = add i32 %stage.k.base, %stage.k.within
%stage.k.periodic = icmp ne i32 %in.period, 0
%stage.k.share = select i1 %stage.k.periodic, i32 %stage.k.placed, i32 %stage.k
%stage.k.global = add i32 %stage.k.share, %in.first
%stage.channel = zext i32 %stage.k.global to i64
%stage.index = mul i64 %stage.channel, %in.length.wide
%stage.t.wide = zext i32 %stage.t to i64
%stage.position = add i64 %position0, %stage.t.wide
%stage.at = add i64 %stage.index, %stage.position
%stage.in = icmp ult i32 %stage.t, %tile.count
%stage.at.safe = select i1 %stage.in, i64 %stage.at, i64 %stage.index
%stage.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %stage.at.safe
%stage.loaded = load float, ptr addrspace(1) %stage.ptr, align 4
%stage.value = select i1 %stage.in, float %stage.loaded, float 0.0
%stage.column = mul i32 %stage.t, %chunk.span
%stage.place = add i32 %stage.column, %stage.local
%stage.slot = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %stage.place
store float %stage.value, ptr addrspace(3) %stage.slot, align 4
%stage.c.next = add i32 %stage.c, %block
br label %stage.loop
stage.done:
call void @llvm.nvvm.barrier0()
br label %round.loop
round.loop:
%round = phi i32 [ 0, %stage.done ], [ %round.next, %round.done ]
%round.more = icmp ult i32 %round, %rounds
br i1 %round.more, label %round.step, label %round.loop.end
round.step:
%slot.base = mul i32 %round, %teams
%slot = add i32 %slot.base, %team
%slot.stride = mul i32 %slot, %groups
%row.group = add i32 %slot.stride, %group
%row.group.in = icmp ult i32 %row.group, %row.groups
%team.live = and i1 %team.in, %row.group.in
%row.lane0 = mul i32 %row.group, %width
%row = add i32 %row.lane0, %lane
%row.in = icmp ult i32 %row, %rows
%row.live = and i1 %team.live, %row.in
%row.safe = select i1 %row.live, i32 %row, i32 0
%row.wide = zext i32 %row.safe to i64
%row.index = mul i64 %row.wide, %terms.wide
%row.base = add i64 %weight.base, %row.index
%row.chunk = add i64 %row.base, %chunk.base.wide
br label %unit.loop
unit.loop:
%u = phi i32 [ %part, %round.step ], [ %u.next, %unit.step ]
%sum0 = phi float [ %state.zero, %round.step ], [ %sum0.next, %unit.step ]
%sum1 = phi float [ %state.zero, %round.step ], [ %sum1.next, %unit.step ]
%sum2 = phi float [ %state.zero, %round.step ], [ %sum2.next, %unit.step ]
%sum3 = phi float [ %state.zero, %round.step ], [ %sum3.next, %unit.step ]
%u.more = icmp ult i32 %u, %chunk.units.here
%u.go = and i1 %u.more, %team.live
br i1 %u.go, label %unit.step, label %unit.done
unit.step:
%u.start = mul i32 %u, %unit
%u.start.wide = zext i32 %u.start to i64
%run.index = add i64 %row.chunk, %u.start.wide
%x = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %u.start
%run.k = sub i64 %run.index, %row.index
%runs = call <4 x float> @recipe_model_run4_q8_0(ptr addrspace(1) %weights, i64 %row.wide, i64 %run.k, ptr addrspace(3) %x, i32 1, i32 %chunk.span, i64 %terms.wide)
%run0 = extractelement <4 x float> %runs, i32 0
%run1 = extractelement <4 x float> %runs, i32 1
%run2 = extractelement <4 x float> %runs, i32 2
%run3 = extractelement <4 x float> %runs, i32 3
%sum0.next = call float @recipe.state.add(float %sum0, float %run0)
%sum1.next = call float @recipe.state.add(float %sum1, float %run1)
%sum2.next = call float @recipe.state.add(float %sum2, float %run2)
%sum3.next = call float @recipe.state.add(float %sum3, float %run3)
%u.next = add i32 %u, %team.size
br label %unit.loop
unit.done:
%part0.ptr = getelementptr float, ptr addrspace(3) %parts, i32 %lane.parts
store float %sum0, ptr addrspace(3) %part0.ptr, align 4
%part1.ptr = getelementptr float, ptr addrspace(3) %part0.ptr, i32 1
store float %sum1, ptr addrspace(3) %part1.ptr, align 4
%part2.ptr = getelementptr float, ptr addrspace(3) %part0.ptr, i32 2
store float %sum2, ptr addrspace(3) %part2.ptr, align 4
%part3.ptr = getelementptr float, ptr addrspace(3) %part0.ptr, i32 3
store float %sum3, ptr addrspace(3) %part3.ptr, align 4
call void @llvm.nvvm.barrier0()
%store.now = and i1 %leads, %row.live
br i1 %store.now, label %gather.loop, label %round.done
gather.loop:
%g = phi i32 [ 1, %unit.done ], [ %g.next, %gather.step ]
%total0 = phi float [ %sum0, %unit.done ], [ %total0.next, %gather.step ]
%total1 = phi float [ %sum1, %unit.done ], [ %total1.next, %gather.step ]
%total2 = phi float [ %sum2, %unit.done ], [ %total2.next, %gather.step ]
%total3 = phi float [ %sum3, %unit.done ], [ %total3.next, %gather.step ]
%g.more = icmp ult i32 %g, %team.size
br i1 %g.more, label %gather.step, label %gather.store
gather.step:
%g.wave = add i32 %wave, %g
%g.lane0 = mul i32 %g.wave, %width
%g.lid = add i32 %g.lane0, %lane
%g.slot = mul i32 %g.lid, 4
%g0.ptr = getelementptr float, ptr addrspace(3) %parts, i32 %g.slot
%g0 = load float, ptr addrspace(3) %g0.ptr, align 4
%g1.ptr = getelementptr float, ptr addrspace(3) %g0.ptr, i32 1
%g1 = load float, ptr addrspace(3) %g1.ptr, align 4
%g2.ptr = getelementptr float, ptr addrspace(3) %g0.ptr, i32 2
%g2 = load float, ptr addrspace(3) %g2.ptr, align 4
%g3.ptr = getelementptr float, ptr addrspace(3) %g0.ptr, i32 3
%g3 = load float, ptr addrspace(3) %g3.ptr, align 4
%total0.next = call float @recipe.state.add(float %total0, float %g0)
%total1.next = call float @recipe.state.add(float %total1, float %g1)
%total2.next = call float @recipe.state.add(float %total2, float %g2)
%total3.next = call float @recipe.state.add(float %total3, float %g3)
%g.next = add i32 %g, 1
br label %gather.loop
gather.store:
%position1 = add i64 %position0, 1
%position2 = add i64 %position0, 2
%position3 = add i64 %position0, 3
call void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 %chunk.first, i1 %chunk.last, i32 %row, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position0, i64 %weight.base, float %total0, i32 %row.first, i32 %row.period, i32 %row.share )
%store1 = icmp ugt i32 %tile.count, 1
br i1 %store1, label %gather.store1, label %round.done
gather.store1:
call void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 %chunk.first, i1 %chunk.last, i32 %row, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position1, i64 %weight.base, float %total1, i32 %row.first, i32 %row.period, i32 %row.share )
%store2 = icmp ugt i32 %tile.count, 2
br i1 %store2, label %gather.store2, label %round.done
gather.store2:
call void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 %chunk.first, i1 %chunk.last, i32 %row, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position2, i64 %weight.base, float %total2, i32 %row.first, i32 %row.period, i32 %row.share )
%store3 = icmp ugt i32 %tile.count, 3
br i1 %store3, label %gather.store3, label %round.done
gather.store3:
call void @packed_row_store( ptr addrspace(1) %weights, ptr addrspace(1) %output, i32 %decode, i1 %has.bias, i1 %relu, i1 %chunk.first, i1 %chunk.last, i32 %row, i32 %rows, i32 %terms, i64 %out.length.wide, i64 %position3, i64 %weight.base, float %total3, i32 %row.first, i32 %row.period, i32 %row.share )
br label %round.done
round.done:
call void @llvm.nvvm.barrier0()
%round.next = add i32 %round, 1
br label %round.loop
round.loop.end:
%chunk.next = add i32 %chunk.base, %chunk.terms
%chunk.more = icmp ult i32 %chunk.next, %terms
br i1 %chunk.more, label %chunk.loop, label %chunk.done
chunk.done:
%tile.next = add i32 %tile, 1
br label %tile.loop
exit:
%tiles.none = icmp eq i32 %tiles, 0
%handled = select i1 %tiles.none, i32 0, i32 %out.span
ret i32 %handled
}
