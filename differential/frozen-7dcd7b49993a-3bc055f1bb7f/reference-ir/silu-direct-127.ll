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






















declare <1 x float> @llvm.fma.v1f32(<1 x float>, <1 x float>, <1 x float>)





























define internal float @recipe.state.add(float %left, float %right) #1 { entry: %result = fadd float %left, %right ret float %result }

define internal float @recipe.state.mul(float %left, float %right) #1 { entry: %result = fmul float %left, %right ret float %result }






define internal i1 @recipe.state.ogt(float %left, float %right) #1 { entry: %result = fcmp ogt float %left, %right ret i1 %result }




define internal float @recipe.state.from.u1(i1 %value) #1 { entry: %result = uitofp i1 %value to float ret float %result }


















define internal float @recipe.state.from.model(float %value) #1 { entry: %result = call float @recipe.decode(float %value) ret float %result }
define internal float @recipe.model.from.state(float %value) #1 { entry: %result = call float @recipe.encode(float %value) ret float %result }
; NUMERIC END
declare i32 @llvm.nvvm.read.ptx.sreg.tid.x()
declare void @llvm.nvvm.barrier0() declare i64 @__ockl_steadyctr_u64()
declare i32 @llvm.nvvm.shfl.sync.idx.i32(i32, i32, i32, i32)
declare i64 @llvm.nvvm.read.ptx.sreg.globaltimer()


define internal i64 @recipe.clock() #1 { entry: %now = call i64 @llvm.nvvm.read.ptx.sreg.globaltimer() ret i64 %now }










; GLIBC BEGIN
@recipe_glibc_exp2f_tab = private unnamed_addr constant [32 x i64] [i64 4607182418800017408, i64 4607140297302181236, i64 4607100335213349135, i64 4607062579818421073, i64 4607027079437701499, i64 4606993883449571754, i64 4606963042313658936, i64 4606934607594512097, i64 4606908631985796885, i64 4606885169335019979, i64 4606864274668794914, i64 4606846004218661165, i64 4606830415447468583, i64 4606817567076339586, i64 4606807519112221737, i64 4606800332876043653, i64 4606796071031487437, i64 4606794797614391156, i64 4606796578062795143, i64 4606801479247646227, i64 4606809569504174299, i64 4606820918663955941, i64 4606835598087680144, i64 4606853680698631517, i64 4606875241016906669, i64 4606900355194379847, i64 4606929101050434204, i64 4606961558108475497, i64 4606997807633245319, i64 4607037932668951391, i64 4607082018078232794, i64 4607130150581978432]
@recipe_glibc_inv_pio4 = private unnamed_addr constant [24 x i32] [i32 162, i32 41721, i32 10680707, i32 -1560706194, i32 -108827058, i32 -2089923004, i32 1850622997, i32 1313084713, i32 1142237692, i32 355073063, i32 704390999, i32 -64530479, i32 660066805, i32 1473377588, i32 -772459299, i32 -181084736, i32 886948059, i32 -574563486, i32 -1059364203, i32 -614296167, i32 1653971260, i32 -1785119677, i32 -1724103792, i32 1011060801]
@recipe_glibc_sign = private unnamed_addr constant [4 x double] [double 1.0, double -1.0, double -1.0, double 1.0]




define internal float @recipe.glibc.tanhf(float %x) #1 {
entry:
%bits = bitcast float %x to i32
%exponent.raw = lshr i32 %bits, 23
%magnitude = shl i32 %bits, 1
%exponent = and i32 %exponent.raw, 255
%nonfinite = icmp eq i32 %exponent, 255
br i1 %nonfinite, label %nonfinite.check, label %finite
nonfinite.check:
%payload = shl i32 %bits, 9
%is.nan = icmp ne i32 %payload, 0
br i1 %is.nan, label %nan, label %infinite
nan:
%doubled = fadd float %x, %x
ret float %doubled
infinite:
%negative = icmp slt i32 %bits, 0
%unit = select i1 %negative, float -1.0, float 1.0
ret float %unit
finite:
%small = icmp ult i32 %exponent, 115
br i1 %small, label %small.check, label %range
small.check:
%tiny = icmp ult i32 %exponent, 102
br i1 %tiny, label %tiny.check, label %cubic
tiny.check:
%zero = icmp eq i32 %magnitude, 0
br i1 %zero, label %identity, label %linear
identity:
ret float %x
linear:
%neg.x = fneg float %x
%abs.x = call float @llvm.fabs.f32(float %x)
%linear.value = call float @llvm.fma.f32(float %neg.x, float %abs.x, float %x)
ret float %linear.value
cubic:
%x2 = fmul float %x, %x
%cubic.scale = fmul float 0xBFD5555560000000, %x2
%cubic.value = call float @llvm.fma.f32(float %x, float %cubic.scale, float %x)
ret float %cubic.value
range:
%saturated = icmp ugt i32 %magnitude, 2183158118
br i1 %saturated, label %saturate, label %rational
saturate:
%one = call float @llvm.copysign.f32(float 1.0, float %x)
%step = call float @llvm.copysign.f32(float 0x3E60000000000000, float %x)
%saturated.value = fsub float %one, %step
ret float %saturated.value
rational:
%z = fpext float %x to double
%z2 = fmul double %z, %z
%z4 = fmul double %z2, %z2
%z8 = fmul double %z4, %z4
%n0.product = fmul double %z2, 0x3FC30877B8B72D33
%n0 = fadd double 0x3FF0000000000000, %n0.product
%n2.product = fmul double %z2, 0x3F14101377ABB729
%n2 = fadd double 0x3F7694AA09AE9E5E, %n2.product
%n4.product = fmul double %z2, 0x3E12533756E546F7
%n4 = fadd double 0x3E9E0392B1DB0018, %n4.product
%n6.product = fmul double %z2, 0x3C9B06BE534182DE
%n6 = fadd double 0x3D6D62E5ABE6AE8A, %n6.product
%n0.z4 = fmul double %z4, %n2
%n0.b = fadd double %n0, %n0.z4
%n4.z4 = fmul double %z4, %n6
%n4.b = fadd double %n4, %n4.z4
%n0.z8 = fmul double %z8, %n4.b
%n0.c = fadd double %n0.b, %n0.z8
%d0.product = fmul double %z2, 0x3FDED99131B0EBEA
%d0 = fadd double 0x3FF0000000000000, %d0.product
%d2.product = fmul double %z2, 0x3F47CBDACA0E9FCC
%d2 = fadd double 0x3FA0D27ED6C95A69, %d2.product
%d4.product = fmul double %z2, 0x3E5A6F707C5C71AB
%d4 = fadd double 0x3EDB4E60B892578E, %d4.product
%d6.product = fmul double %z2, 0x3D0CA8230677AA01
%d6 = fadd double 0x3DC35A8B6E2CD94C, %d6.product
%d0.z4 = fmul double %z4, %d2
%d0.b = fadd double %d0, %d0.z4
%d4.z4 = fmul double %z4, %d6
%d4.b = fadd double %d4, %d4.z4
%d0.z8 = fmul double %z8, %d4.b
%d0.c = fadd double %d0.b, %d0.z8
%numerator = fmul double %z, %n0.c
%ratio = fdiv double %numerator, %d0.c
%result = fptrunc double %ratio to float
ret float %result
}
; GLIBC END



define internal float @recipe.libm.tanh(float %value) #1 { entry: %result = call float @recipe.glibc.tanhf(float %value) ret float %result }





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

; Row %out.row of a packed sum at %position: the sum plus the bias on the first
; chunk, plus what earlier chunks left in the output, rectified on the last chunk.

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






@recipe_knobs = addrspace(1) externally_initialized global i64 0, align 8
















declare void @llvm.assume(i1)
attributes #4 = { nounwind "nvvm.maxnreg"="128" }
define internal void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.begin, i32 %n0.span, i32 %n1.begin, i32 %n1.span, i32 %n2.begin, i32 %n2.span) #3 {
entry:
%n0.value = getelementptr i8, ptr addrspace(1) %values, i64 0
%n0.context = getelementptr i8, ptr addrspace(1) %values, i64 512
%n0.weights = getelementptr i8, ptr addrspace(1) %weights, i64 0
%clk.n0.zero = icmp eq i32 %tid, 0
%clk.n0.value = call i64 @recipe.clock()
%clk.n0.slot = select i1 %clk.n0.zero, i64 16, i64 40
%clk.n0.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n0.slot
store i64 %clk.n0.value, ptr addrspace(1) %clk.n0.ptr, align 8
%n0.scalar.at.channels = zext i32 127 to i64
%n0.scalar.at.length = zext i32 1 to i64
%n0.scalar.at.begin = zext i32 %n0.begin to i64
%n0.scalar.at.span = zext i32 %n0.span to i64
%n0.scalar.at.threads = zext i32 %threads to i64
%n0.scalar.at.tid = zext i32 %tid to i64
%n0.scalar.at.plane = mul i64 %n0.scalar.at.channels, %n0.scalar.at.span
%n0.scalar.at.rows = zext i32 %rows to i64
%n0.scalar.at.count = mul i64 %n0.scalar.at.rows, %n0.scalar.at.plane
br label %n0.scalar.entry
n0.scalar.entry:
br label %n0.scalar.loop
n0.scalar.loop:
%n0.scalar.at.q = phi i64 [ %n0.scalar.at.tid, %n0.scalar.entry ], [ %n0.scalar.at.next, %n0.scalar.step ]
%n0.scalar.at.more = icmp ult i64 %n0.scalar.at.q, %n0.scalar.at.count
br i1 %n0.scalar.at.more, label %n0.scalar.body, label %n0.scalar.done
n0.scalar.body:
%n0.scalar.at.row = udiv i64 %n0.scalar.at.q, %n0.scalar.at.plane
%n0.scalar.at.within = urem i64 %n0.scalar.at.q, %n0.scalar.at.plane
%n0.scalar.at.channel = udiv i64 %n0.scalar.at.within, %n0.scalar.at.span
%n0.scalar.at.offset = urem i64 %n0.scalar.at.within, %n0.scalar.at.span
%n0.scalar.at.position = add i64 %n0.scalar.at.offset, %n0.scalar.at.begin
%n0.scalar.at.row.base = mul i64 %n0.scalar.at.row, 127
%n0.scalar.at.channel.base = mul i64 %n0.scalar.at.channel, %n0.scalar.at.length
%n0.scalar.at.local = add i64 %n0.scalar.at.channel.base, %n0.scalar.at.position
%n0.scalar.at.p = add i64 %n0.scalar.at.row.base, %n0.scalar.at.local
%n0.scalar.at.p.i32 = trunc i64 %n0.scalar.at.p to i32
%n0.scalar.first.ptr = getelementptr inbounds float, ptr addrspace(1) %samples, i64 %n0.scalar.at.p
%n0.scalar.first = load float, ptr addrspace(1) %n0.scalar.first.ptr, align 4
%n0.scalar.first.state = call float @recipe.state.from.model(float %n0.scalar.first)
%n0.scalar.second.state = call float @recipe.state.add(float %n0.scalar.first.state, float 0x0000000000000000)
%n0.scalar.scalar.2.condition = call i1 @recipe.state.ogt(float %n0.scalar.first.state, float 0x0000000000000000)
%n0.scalar.scalar.2 = call float @recipe.state.from.u1(i1 %n0.scalar.scalar.2.condition)
%n0.scalar.scalar.4 = call float @recipe.state.mul(float 0x3FF0000000000000, float %n0.scalar.first.state)
%n0.scalar.scalar.result = call float @recipe.model.from.state(float %n0.scalar.scalar.4)
%n0.scalar.output.ptr = getelementptr inbounds float, ptr addrspace(1) %n0.value, i64 %n0.scalar.at.p
store float %n0.scalar.scalar.result, ptr addrspace(1) %n0.scalar.output.ptr, align 4
br label %n0.scalar.step
n0.scalar.step:
%n0.scalar.at.next = add i64 %n0.scalar.at.q, %n0.scalar.at.threads
br label %n0.scalar.loop
n0.scalar.done:
call void @grid_barrier(i32 %threads)
%n1.source = getelementptr i8, ptr addrspace(1) %values, i64 0
%n1.value = getelementptr i8, ptr addrspace(1) %values, i64 520
%n1.context = getelementptr i8, ptr addrspace(1) %values, i64 1032
%n1.weights = getelementptr i8, ptr addrspace(1) %weights, i64 0
%clk.n1.zero = icmp eq i32 %tid, 0
%clk.n1.value = call i64 @recipe.clock()
%clk.n1.slot = select i1 %clk.n1.zero, i64 24, i64 40
%clk.n1.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n1.slot
store i64 %clk.n1.value, ptr addrspace(1) %clk.n1.ptr, align 8
%n1.scalar.at.channels = zext i32 127 to i64
%n1.scalar.at.length = zext i32 1 to i64
%n1.scalar.at.begin = zext i32 %n1.begin to i64
%n1.scalar.at.span = zext i32 %n1.span to i64
%n1.scalar.at.threads = zext i32 %threads to i64
%n1.scalar.at.tid = zext i32 %tid to i64
%n1.scalar.at.plane = mul i64 %n1.scalar.at.channels, %n1.scalar.at.span
%n1.scalar.at.rows = zext i32 %rows to i64
%n1.scalar.at.count = mul i64 %n1.scalar.at.rows, %n1.scalar.at.plane
br label %n1.scalar.entry
n1.scalar.entry:
br label %n1.scalar.loop
n1.scalar.loop:
%n1.scalar.at.q = phi i64 [ %n1.scalar.at.tid, %n1.scalar.entry ], [ %n1.scalar.at.next, %n1.scalar.step ]
%n1.scalar.at.more = icmp ult i64 %n1.scalar.at.q, %n1.scalar.at.count
br i1 %n1.scalar.at.more, label %n1.scalar.body, label %n1.scalar.done
n1.scalar.body:
%n1.scalar.at.row = udiv i64 %n1.scalar.at.q, %n1.scalar.at.plane
%n1.scalar.at.within = urem i64 %n1.scalar.at.q, %n1.scalar.at.plane
%n1.scalar.at.channel = udiv i64 %n1.scalar.at.within, %n1.scalar.at.span
%n1.scalar.at.offset = urem i64 %n1.scalar.at.within, %n1.scalar.at.span
%n1.scalar.at.position = add i64 %n1.scalar.at.offset, %n1.scalar.at.begin
%n1.scalar.at.row.base = mul i64 %n1.scalar.at.row, 127
%n1.scalar.at.channel.base = mul i64 %n1.scalar.at.channel, %n1.scalar.at.length
%n1.scalar.at.local = add i64 %n1.scalar.at.channel.base, %n1.scalar.at.position
%n1.scalar.at.p = add i64 %n1.scalar.at.row.base, %n1.scalar.at.local
%n1.scalar.at.p.i32 = trunc i64 %n1.scalar.at.p to i32
%n1.scalar.first.ptr = getelementptr inbounds float, ptr addrspace(1) %n1.source, i64 %n1.scalar.at.p
%n1.scalar.first = load float, ptr addrspace(1) %n1.scalar.first.ptr, align 4
%n1.scalar.first.state = call float @recipe.state.from.model(float %n1.scalar.first)
%n1.scalar.second.state = call float @recipe.state.add(float %n1.scalar.first.state, float 0x0000000000000000)
%n1.scalar.scalar.2.condition = call i1 @recipe.state.ogt(float %n1.scalar.first.state, float 0x0000000000000000)
%n1.scalar.scalar.2 = call float @recipe.state.from.u1(i1 %n1.scalar.scalar.2.condition)
%n1.scalar.scalar.4 = call float @recipe.state.mul(float 0x3FE0000000000000, float %n1.scalar.first.state)
%n1.scalar.scalar.5 = call float @recipe.libm.tanh(float %n1.scalar.scalar.4)
%n1.scalar.scalar.6 = call float @recipe.state.add(float %n1.scalar.scalar.5, float 0x3FF0000000000000)
%n1.scalar.scalar.7 = call float @recipe.state.mul(float 0x3FE0000000000000, float %n1.scalar.scalar.6)
%n1.scalar.scalar.8 = call float @recipe.state.mul(float %n1.scalar.first.state, float %n1.scalar.scalar.7)
%n1.scalar.scalar.result = call float @recipe.model.from.state(float %n1.scalar.scalar.8)
%n1.scalar.output.ptr = getelementptr inbounds float, ptr addrspace(1) %n1.value, i64 %n1.scalar.at.p
store float %n1.scalar.scalar.result, ptr addrspace(1) %n1.scalar.output.ptr, align 4
br label %n1.scalar.step
n1.scalar.step:
%n1.scalar.at.next = add i64 %n1.scalar.at.q, %n1.scalar.at.threads
br label %n1.scalar.loop
n1.scalar.done:
call void @grid_barrier(i32 %threads)
%n2.source = getelementptr i8, ptr addrspace(1) %values, i64 520
%n2.value = getelementptr i8, ptr addrspace(1) %values, i64 1040
%n2.context = getelementptr i8, ptr addrspace(1) %values, i64 1552
%n2.weights = getelementptr i8, ptr addrspace(1) %weights, i64 0
%clk.n2.zero = icmp eq i32 %tid, 0
%clk.n2.value = call i64 @recipe.clock()
%clk.n2.slot = select i1 %clk.n2.zero, i64 32, i64 40
%clk.n2.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n2.slot
store i64 %clk.n2.value, ptr addrspace(1) %clk.n2.ptr, align 8
%n2.scalar.at.channels = zext i32 127 to i64
%n2.scalar.at.length = zext i32 1 to i64
%n2.scalar.at.begin = zext i32 %n2.begin to i64
%n2.scalar.at.span = zext i32 %n2.span to i64
%n2.scalar.at.threads = zext i32 %threads to i64
%n2.scalar.at.tid = zext i32 %tid to i64
%n2.scalar.at.plane = mul i64 %n2.scalar.at.channels, %n2.scalar.at.span
%n2.scalar.at.rows = zext i32 %rows to i64
%n2.scalar.at.count = mul i64 %n2.scalar.at.rows, %n2.scalar.at.plane
br label %n2.scalar.entry
n2.scalar.entry:
br label %n2.scalar.loop
n2.scalar.loop:
%n2.scalar.at.q = phi i64 [ %n2.scalar.at.tid, %n2.scalar.entry ], [ %n2.scalar.at.next, %n2.scalar.step ]
%n2.scalar.at.more = icmp ult i64 %n2.scalar.at.q, %n2.scalar.at.count
br i1 %n2.scalar.at.more, label %n2.scalar.body, label %n2.scalar.done
n2.scalar.body:
%n2.scalar.at.row = udiv i64 %n2.scalar.at.q, %n2.scalar.at.plane
%n2.scalar.at.within = urem i64 %n2.scalar.at.q, %n2.scalar.at.plane
%n2.scalar.at.channel = udiv i64 %n2.scalar.at.within, %n2.scalar.at.span
%n2.scalar.at.offset = urem i64 %n2.scalar.at.within, %n2.scalar.at.span
%n2.scalar.at.position = add i64 %n2.scalar.at.offset, %n2.scalar.at.begin
%n2.scalar.at.row.base = mul i64 %n2.scalar.at.row, 127
%n2.scalar.at.channel.base = mul i64 %n2.scalar.at.channel, %n2.scalar.at.length
%n2.scalar.at.local = add i64 %n2.scalar.at.channel.base, %n2.scalar.at.position
%n2.scalar.at.p = add i64 %n2.scalar.at.row.base, %n2.scalar.at.local
%n2.scalar.at.p.i32 = trunc i64 %n2.scalar.at.p to i32
%n2.scalar.first.ptr = getelementptr inbounds float, ptr addrspace(1) %n2.source, i64 %n2.scalar.at.p
%n2.scalar.first = load float, ptr addrspace(1) %n2.scalar.first.ptr, align 4
%n2.scalar.first.state = call float @recipe.state.from.model(float %n2.scalar.first)
%n2.scalar.second.state = call float @recipe.state.add(float %n2.scalar.first.state, float 0x0000000000000000)
%n2.scalar.scalar.2.condition = call i1 @recipe.state.ogt(float %n2.scalar.first.state, float 0x0000000000000000)
%n2.scalar.scalar.2 = call float @recipe.state.from.u1(i1 %n2.scalar.scalar.2.condition)
%n2.scalar.scalar.4 = call float @recipe.state.mul(float 0xBFC8000000000000, float %n2.scalar.first.state)
%n2.scalar.scalar.result = call float @recipe.model.from.state(float %n2.scalar.scalar.4)
%n2.scalar.output.ptr = getelementptr inbounds float, ptr addrspace(1) %n2.value, i64 %n2.scalar.at.p
store float %n2.scalar.scalar.result, ptr addrspace(1) %n2.scalar.output.ptr, align 4
br label %n2.scalar.step
n2.scalar.step:
%n2.scalar.at.next = add i64 %n2.scalar.at.q, %n2.scalar.at.threads
br label %n2.scalar.loop
n2.scalar.done:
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
%timing.inference.start.base = getelementptr i8, ptr addrspace(1) %contexts, i64 0
store i64 %timing.inference.start.clock, ptr addrspace(1) %timing.inference.start.base, align 8
br label %timing.inference.start.done
timing.inference.start.done:
%n0.begin = add i32 %begin, 0
%n0.end = add i32 %end, 0
%n0.span = sub i32 %n0.end, %n0.begin
%n1.begin = add i32 %n0.begin, 0
%n1.end = add i32 %n0.end, 0
%n1.span = sub i32 %n1.end, %n1.begin
%n2.begin = add i32 %n1.begin, 0
%n2.end = add i32 %n1.end, 0
%n2.span = sub i32 %n2.end, %n2.begin
call void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.begin, i32 %n0.span, i32 %n1.begin, i32 %n1.span, i32 %n2.begin, i32 %n2.span)
%lc.values = getelementptr i8, ptr addrspace(1) %values, i64 1040
%lc.column = getelementptr i8, ptr addrspace(1) %contexts, i64 72
%lc.position = sub i32 %n2.end, 1
%lc.position.wide = zext i32 %lc.position to i64
br label %lc.entry
lc.entry:
br label %lc.loop
lc.loop:
%lc.c = phi i32 [ %tid, %lc.entry ], [ %lc.c.next, %lc.step ]
%lc.more = icmp ult i32 %lc.c, 127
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
%timing.inference.end.base = getelementptr i8, ptr addrspace(1) %contexts, i64 8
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
