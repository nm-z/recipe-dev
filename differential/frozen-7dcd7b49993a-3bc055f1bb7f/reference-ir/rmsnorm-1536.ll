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




declare float @llvm.fma.f32(float, float, float)
declare double @llvm.floor.f64(double) declare double @llvm.fabs.f64(double) declare double @llvm.fma.f64(double, double, double)






















declare <1 x float> @llvm.fma.v1f32(<1 x float>, <1 x float>, <1 x float>)
































































; NUMERIC END
declare i32 @llvm.nvvm.read.ptx.sreg.tid.x()
declare void @llvm.nvvm.barrier0() declare i64 @__ockl_steadyctr_u64()
declare i32 @llvm.nvvm.shfl.sync.idx.i32(i32, i32, i32, i32)
declare i64 @llvm.nvvm.read.ptx.sreg.globaltimer()
define internal i32 @recipe.wavefront.width() #1 { entry: ret i32 32 }

define internal i64 @recipe.clock() #1 { entry: %now = call i64 @llvm.nvvm.read.ptx.sreg.globaltimer() ret i64 %now }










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
@grid.count_f32_acc64 = internal addrspace(1) global i32 0, align 4
@grid.phase_f32_acc64 = internal addrspace(1) global i32 0, align 4
; NUMERIC BEGIN
declare double @llvm.sqrt.f64(double)   declare double @llvm.roundeven.f64(double)
define internal float @recipe.decode.narrow_f32_acc64(float %value) #1 { entry: ret float %value  }

define internal double @recipe.decode_f32_acc64(float %value) #1 { entry: %narrow = call float @recipe.decode.narrow_f32_acc64(float %value) %result = fpext float %narrow to double ret double %result }
define internal float @recipe.encode_f32_acc64(double %value) #1 { entry: %result = fptrunc double %value to float ret float %result }














define internal float @recipe.add_f32_acc64(float %left, float %right) #1 { entry: %left.wide = call double @recipe.decode_f32_acc64(float %left) %right.wide = call double @recipe.decode_f32_acc64(float %right) %wide = fadd double %left.wide, %right.wide %result = call float @recipe.encode_f32_acc64(double %wide) ret float %result }
define internal float @recipe.sub_f32_acc64(float %left, float %right) #1 { entry: %left.wide = call double @recipe.decode_f32_acc64(float %left) %right.wide = call double @recipe.decode_f32_acc64(float %right) %wide = fsub double %left.wide, %right.wide %result = call float @recipe.encode_f32_acc64(double %wide) ret float %result }
define internal float @recipe.mul_f32_acc64(float %left, float %right) #1 { entry: %left.wide = call double @recipe.decode_f32_acc64(float %left) %right.wide = call double @recipe.decode_f32_acc64(float %right) %wide = fmul double %left.wide, %right.wide %result = call float @recipe.encode_f32_acc64(double %wide) ret float %result }
define internal float @recipe.div_f32_acc64(float %left, float %right) #1 { entry: %left.wide = call double @recipe.decode_f32_acc64(float %left) %right.wide = call double @recipe.decode_f32_acc64(float %right) %wide = fdiv double %left.wide, %right.wide %result = call float @recipe.encode_f32_acc64(double %wide) ret float %result }






















define internal float @recipe.sqrt_f32_acc64(float %value) #1 { entry: %wide = call double @recipe.decode_f32_acc64(float %value) %computed = call double @llvm.sqrt.f64(double %wide) %result = call float @recipe.encode_f32_acc64(double %computed) ret float %result }







define internal double @recipe.state.add_f32_acc64(double %left, double %right) #1 { entry: %result = fadd double %left, %right ret double %result }


define internal double @recipe.state.div_f32_acc64(double %left, double %right) #1 { entry: %result = fdiv double %left, %right ret double %result }

declare <1 x double> @llvm.fma.v1f64(<1 x double>, <1 x double>, <1 x double>)




























define internal double @recipe.state.from.model_f32_acc64(float %value) #1 { entry: %result = call double @recipe.decode_f32_acc64(float %value) ret double %result }
define internal float @recipe.model.from.state_f32_acc64(double %value) #1 { entry: %result = call float @recipe.encode_f32_acc64(double %value) ret float %result }
; NUMERIC END


define internal double @recipe.wave.partner_f32_acc64(double %value, i32 %index) #1 { entry: %lane = lshr i32 %index, 2 %bits = bitcast double %value to i64 %low.bits = trunc i64 %bits to i32 %high.shift = lshr i64 %bits, 32 %high.bits = trunc i64 %high.shift to i32 %partner.low = call i32 @llvm.nvvm.shfl.sync.idx.i32(i32 -1, i32 %low.bits, i32 %lane, i32 31) %partner.high = call i32 @llvm.nvvm.shfl.sync.idx.i32(i32 -1, i32 %high.bits, i32 %lane, i32 31) %partner.high.wide = zext i32 %partner.high to i64 %partner.high.shift = shl i64 %partner.high.wide, 32 %partner.low.wide = zext i32 %partner.low to i64 %partner.bits = or i64 %partner.high.shift, %partner.low.wide %partner = bitcast i64 %partner.bits to double ret double %partner }

















@recipe_block32_iq4_levels_f32_acc64 = private unnamed_addr constant [16 x i8] [i8 -127, i8 -104, i8 -83, i8 -65, i8 -49, i8 -35, i8 -22, i8 -10, i8 1, i8 13, i8 25, i8 38, i8 53, i8 69, i8 89, i8 113]



 @contraction_tile_f32_acc64_f32_acc64 = external addrspace(3) global [0 x float], align 16

; The backward passes read the delta in the arithmetic type: nothing on the adjoint
; side is ever rounded to the model type. The relu gate still reads the model output.



; The staged B tile is addressed as k-major rows of %tile.n terms. One layout is
; the whole contract: every producer and consumer of the tile routes through this
; function so a vector-loaded K fragment can never assume contiguous slots.












; Stage a fragment of consecutive K for one channel. The B tile is k-major, so
; consecutive K lands one %tile.n row apart and the elements are placed through
; @contraction_b_index rather than stored as one contiguous vector.



; Backward tiles hold the adjoint operand in double. The gradient pass keeps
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
; statistics planes temporarily hold one packed state double per score; the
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
; A router wave scans its experts with every load issued at once, so each
; pick waits on one load latency rather than one per expert slot.















@recipe_knobs = addrspace(1) externally_initialized global i64 0, align 8





















declare void @llvm.assume(i1)
attributes #4 = { nounwind "nvvm.maxnreg"="128" }
define internal void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.begin, i32 %n0.span) #3 {
entry:
%n0.value = getelementptr i8, ptr addrspace(1) %values, i64 0
%n0.context = getelementptr i8, ptr addrspace(1) %values, i64 6144
%n0.weights = getelementptr i8, ptr addrspace(1) %weights, i64 0
%clk.n0.zero = icmp eq i32 %tid, 0
%clk.n0.value = call i64 @recipe.clock()
%clk.n0.slot = select i1 %clk.n0.zero, i64 16, i64 24
%clk.n0.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n0.slot
store i64 %clk.n0.value, ptr addrspace(1) %clk.n0.ptr, align 8
%n0.normalize.stats.tid.wide = zext i32 %tid to i64
%n0.normalize.stats.rows.wide = zext i32 %rows to i64
%n0.normalize.stats.threads.wide = zext i32 %threads to i64
%n0.normalize.stats.groups = mul i64 %n0.normalize.stats.rows.wide, 1
%n0.normalize.stats.window.begin = zext i32 %n0.begin to i64
%n0.normalize.stats.window.span = zext i32 %n0.span to i64
%n0.normalize.stats.window.groups = mul i64 %n0.normalize.stats.window.span, 1
%n0.normalize.stats.window.count = mul i64 %n0.normalize.stats.rows.wide, %n0.normalize.stats.window.groups
%n0.normalize.stats.wave.width = call i32 @recipe.wavefront.width()
%n0.normalize.stats.wave.width.wide = zext i32 %n0.normalize.stats.wave.width to i64
%n0.normalize.stats.wave.width.half = udiv i64 %n0.normalize.stats.wave.width.wide, 2
%n0.normalize.stats.wave.lane = urem i64 %n0.normalize.stats.tid.wide, %n0.normalize.stats.wave.width.wide
%n0.normalize.stats.wave.id = udiv i64 %n0.normalize.stats.tid.wide, %n0.normalize.stats.wave.width.wide
%n0.normalize.stats.wave.count = udiv i64 %n0.normalize.stats.threads.wide, %n0.normalize.stats.wave.width.wide
br label %n0.normalize.stats.entry
n0.normalize.stats.entry:
br label %n0.normalize.stats.group.loop
n0.normalize.stats.group.loop:
%n0.normalize.stats.group.counter = phi i64 [ %n0.normalize.stats.wave.id, %n0.normalize.stats.entry ], [ %n0.normalize.stats.group.counter.next, %n0.normalize.stats.group.advance ]
%n0.normalize.stats.group.more = icmp ult i64 %n0.normalize.stats.group.counter, %n0.normalize.stats.window.count
br i1 %n0.normalize.stats.group.more, label %n0.normalize.stats.group.body, label %n0.normalize.stats.done
n0.normalize.stats.group.body:
%n0.normalize.stats.group.row = udiv i64 %n0.normalize.stats.group.counter, %n0.normalize.stats.window.groups
%n0.normalize.stats.group.local = urem i64 %n0.normalize.stats.group.counter, %n0.normalize.stats.window.groups
%n0.normalize.stats.group.head = udiv i64 %n0.normalize.stats.group.local, %n0.normalize.stats.window.span
%n0.normalize.stats.group.position = urem i64 %n0.normalize.stats.group.local, %n0.normalize.stats.window.span
%n0.normalize.stats.group.row.base = mul i64 %n0.normalize.stats.group.row, 1
%n0.normalize.stats.group.head.base = mul i64 %n0.normalize.stats.group.head, 1
%n0.normalize.stats.group.position.begin = add i64 %n0.normalize.stats.window.begin, %n0.normalize.stats.group.position
%n0.normalize.stats.group.offset = add i64 %n0.normalize.stats.group.row.base, %n0.normalize.stats.group.head.base
%n0.normalize.stats.group = add i64 %n0.normalize.stats.group.offset, %n0.normalize.stats.group.position.begin
br label %n0.normalize.stats.mean.loop
n0.normalize.stats.mean.loop:
%n0.normalize.stats.mean.p = phi i64 [ %n0.normalize.stats.wave.lane, %n0.normalize.stats.group.body ], [ %n0.normalize.stats.mean.p.next, %n0.normalize.stats.mean.step ]
%n0.normalize.stats.mean.sum = phi double [ 0x0000000000000000, %n0.normalize.stats.group.body ], [ %n0.normalize.stats.mean.sum.next, %n0.normalize.stats.mean.step ]
%n0.normalize.stats.mean.more = icmp ult i64 %n0.normalize.stats.mean.p, 1536
br i1 %n0.normalize.stats.mean.more, label %n0.normalize.stats.mean.step, label %n0.normalize.stats.mean.reduce.loop
n0.normalize.stats.mean.step:
%n0.normalize.stats.mean.row = udiv i64 %n0.normalize.stats.group, 1
%n0.normalize.stats.mean.row.local = urem i64 %n0.normalize.stats.group, 1
%n0.normalize.stats.mean.head = udiv i64 %n0.normalize.stats.mean.row.local, 1
%n0.normalize.stats.mean.position = urem i64 %n0.normalize.stats.mean.row.local, 1
%n0.normalize.stats.mean.head.base = mul i64 %n0.normalize.stats.mean.head, 1536
%n0.normalize.stats.mean.channel = add i64 %n0.normalize.stats.mean.head.base, %n0.normalize.stats.mean.p
%n0.normalize.stats.mean.channel.base = mul i64 %n0.normalize.stats.mean.channel, 1
%n0.normalize.stats.mean.row.base = mul i64 %n0.normalize.stats.mean.row, 1536
%n0.normalize.stats.mean.local = add i64 %n0.normalize.stats.mean.channel.base, %n0.normalize.stats.mean.position
%n0.normalize.stats.mean.index = add i64 %n0.normalize.stats.mean.row.base, %n0.normalize.stats.mean.local
%n0.normalize.stats.mean.ptr = getelementptr inbounds float, ptr addrspace(1) %samples, i64 %n0.normalize.stats.mean.index
%n0.normalize.stats.mean.model = load float, ptr addrspace(1) %n0.normalize.stats.mean.ptr, align 4
%n0.normalize.stats.mean.value = call double @recipe.state.from.model_f32_acc64(float %n0.normalize.stats.mean.model)
%n0.normalize.stats.mean.sum.next = call double @recipe.state.add_f32_acc64(double %n0.normalize.stats.mean.sum, double %n0.normalize.stats.mean.value)
%n0.normalize.stats.mean.p.next = add i64 %n0.normalize.stats.mean.p, %n0.normalize.stats.wave.width.wide
br label %n0.normalize.stats.mean.loop
n0.normalize.stats.mean.reduce.loop:
%n0.normalize.stats.mean.reduce.offset = phi i64 [ %n0.normalize.stats.wave.width.half, %n0.normalize.stats.mean.loop ], [ %n0.normalize.stats.mean.reduce.offset.next, %n0.normalize.stats.mean.reduce.step ]
%n0.normalize.stats.mean.reduced = phi double [ %n0.normalize.stats.mean.sum, %n0.normalize.stats.mean.loop ], [ %n0.normalize.stats.mean.reduced.next, %n0.normalize.stats.mean.reduce.step ]
%n0.normalize.stats.mean.reduce.more = icmp ugt i64 %n0.normalize.stats.mean.reduce.offset, 0
br i1 %n0.normalize.stats.mean.reduce.more, label %n0.normalize.stats.mean.reduce.step, label %n0.normalize.stats.mean.reduce.done
n0.normalize.stats.mean.reduce.step:
%n0.normalize.stats.mean.partner.lane = xor i64 %n0.normalize.stats.wave.lane, %n0.normalize.stats.mean.reduce.offset
%n0.normalize.stats.mean.partner.index = mul i64 %n0.normalize.stats.mean.partner.lane, 4
%n0.normalize.stats.mean.partner.index.i32 = trunc i64 %n0.normalize.stats.mean.partner.index to i32
%n0.normalize.stats.mean.partner = call double @recipe.wave.partner_f32_acc64(double %n0.normalize.stats.mean.reduced, i32 %n0.normalize.stats.mean.partner.index.i32)
%n0.normalize.stats.mean.reduced.next = call double @recipe.state.add_f32_acc64(double %n0.normalize.stats.mean.reduced, double %n0.normalize.stats.mean.partner)
%n0.normalize.stats.mean.reduce.offset.next = udiv i64 %n0.normalize.stats.mean.reduce.offset, 2
br label %n0.normalize.stats.mean.reduce.loop
n0.normalize.stats.mean.reduce.done:
%n0.normalize.stats.mean.broadcast = call double @recipe.wave.partner_f32_acc64(double %n0.normalize.stats.mean.reduced, i32 0)
br label %n0.normalize.stats.variance.loop
n0.normalize.stats.variance.loop:
%n0.normalize.stats.variance.p = phi i64 [ %n0.normalize.stats.wave.lane, %n0.normalize.stats.mean.reduce.done ], [ %n0.normalize.stats.variance.p.next, %n0.normalize.stats.variance.step ]
%n0.normalize.stats.variance.sum = phi double [ 0x0000000000000000, %n0.normalize.stats.mean.reduce.done ], [ %n0.normalize.stats.variance.sum.next, %n0.normalize.stats.variance.step ]
%n0.normalize.stats.variance.more = icmp ult i64 %n0.normalize.stats.variance.p, 1536
br i1 %n0.normalize.stats.variance.more, label %n0.normalize.stats.variance.step, label %n0.normalize.stats.variance.reduce.loop
n0.normalize.stats.variance.step:
%n0.normalize.stats.variance.row = udiv i64 %n0.normalize.stats.group, 1
%n0.normalize.stats.variance.row.local = urem i64 %n0.normalize.stats.group, 1
%n0.normalize.stats.variance.head = udiv i64 %n0.normalize.stats.variance.row.local, 1
%n0.normalize.stats.variance.position = urem i64 %n0.normalize.stats.variance.row.local, 1
%n0.normalize.stats.variance.head.base = mul i64 %n0.normalize.stats.variance.head, 1536
%n0.normalize.stats.variance.channel = add i64 %n0.normalize.stats.variance.head.base, %n0.normalize.stats.variance.p
%n0.normalize.stats.variance.channel.base = mul i64 %n0.normalize.stats.variance.channel, 1
%n0.normalize.stats.variance.row.base = mul i64 %n0.normalize.stats.variance.row, 1536
%n0.normalize.stats.variance.local = add i64 %n0.normalize.stats.variance.channel.base, %n0.normalize.stats.variance.position
%n0.normalize.stats.variance.index = add i64 %n0.normalize.stats.variance.row.base, %n0.normalize.stats.variance.local
%n0.normalize.stats.variance.ptr = getelementptr inbounds float, ptr addrspace(1) %samples, i64 %n0.normalize.stats.variance.index
%n0.normalize.stats.variance.model = load float, ptr addrspace(1) %n0.normalize.stats.variance.ptr, align 4
%n0.normalize.stats.variance.value = call double @recipe.state.from.model_f32_acc64(float %n0.normalize.stats.variance.model)
%n0.normalize.stats.variance.square.model = call float @recipe.mul_f32_acc64(float %n0.normalize.stats.variance.model, float %n0.normalize.stats.variance.model)
%n0.normalize.stats.variance.square = call double @recipe.state.from.model_f32_acc64(float %n0.normalize.stats.variance.square.model)
%n0.normalize.stats.variance.sum.next = call double @recipe.state.add_f32_acc64(double %n0.normalize.stats.variance.sum, double %n0.normalize.stats.variance.square)
%n0.normalize.stats.variance.p.next = add i64 %n0.normalize.stats.variance.p, %n0.normalize.stats.wave.width.wide
br label %n0.normalize.stats.variance.loop
n0.normalize.stats.variance.reduce.loop:
%n0.normalize.stats.variance.reduce.offset = phi i64 [ %n0.normalize.stats.wave.width.half, %n0.normalize.stats.variance.loop ], [ %n0.normalize.stats.variance.reduce.offset.next, %n0.normalize.stats.variance.reduce.step ]
%n0.normalize.stats.variance.reduced = phi double [ %n0.normalize.stats.variance.sum, %n0.normalize.stats.variance.loop ], [ %n0.normalize.stats.variance.reduced.next, %n0.normalize.stats.variance.reduce.step ]
%n0.normalize.stats.variance.reduce.more = icmp ugt i64 %n0.normalize.stats.variance.reduce.offset, 0
br i1 %n0.normalize.stats.variance.reduce.more, label %n0.normalize.stats.variance.reduce.step, label %n0.normalize.stats.store
n0.normalize.stats.variance.reduce.step:
%n0.normalize.stats.variance.partner.lane = xor i64 %n0.normalize.stats.wave.lane, %n0.normalize.stats.variance.reduce.offset
%n0.normalize.stats.variance.partner.index = mul i64 %n0.normalize.stats.variance.partner.lane, 4
%n0.normalize.stats.variance.partner.index.i32 = trunc i64 %n0.normalize.stats.variance.partner.index to i32
%n0.normalize.stats.variance.partner = call double @recipe.wave.partner_f32_acc64(double %n0.normalize.stats.variance.reduced, i32 %n0.normalize.stats.variance.partner.index.i32)
%n0.normalize.stats.variance.reduced.next = call double @recipe.state.add_f32_acc64(double %n0.normalize.stats.variance.reduced, double %n0.normalize.stats.variance.partner)
%n0.normalize.stats.variance.reduce.offset.next = udiv i64 %n0.normalize.stats.variance.reduce.offset, 2
br label %n0.normalize.stats.variance.reduce.loop
n0.normalize.stats.store:
%n0.normalize.stats.variance.wide = call double @recipe.state.div_f32_acc64(double %n0.normalize.stats.variance.reduced, double 0x4098000000000000)
%n0.normalize.stats.variance = call float @recipe.model.from.state_f32_acc64(double %n0.normalize.stats.variance.wide)
%n0.normalize.stats.adjusted = call float @recipe.add_f32_acc64(float %n0.normalize.stats.variance, float 0x3EB0C6F7A0000000)
%n0.normalize.stats.deviation.model = call float @recipe.sqrt_f32_acc64(float %n0.normalize.stats.adjusted)
%n0.normalize.stats.scale = call float @recipe.div_f32_acc64(float 0x3FF0000000000000, float %n0.normalize.stats.deviation.model)
%n0.normalize.stats.mean.context.ptr = getelementptr inbounds float, ptr addrspace(1) %n0.context, i64 %n0.normalize.stats.group
%n0.normalize.stats.scale.index = add i64 %n0.normalize.stats.groups, %n0.normalize.stats.group
%n0.normalize.stats.scale.ptr = getelementptr inbounds float, ptr addrspace(1) %n0.context, i64 %n0.normalize.stats.scale.index
%n0.normalize.stats.owner = icmp eq i64 %n0.normalize.stats.wave.lane, 0
br i1 %n0.normalize.stats.owner, label %n0.normalize.stats.store.context, label %n0.normalize.stats.group.advance
n0.normalize.stats.store.context:
store float 0x0000000000000000, ptr addrspace(1) %n0.normalize.stats.mean.context.ptr, align 4
store float %n0.normalize.stats.scale, ptr addrspace(1) %n0.normalize.stats.scale.ptr, align 4
br label %n0.normalize.stats.group.advance
n0.normalize.stats.group.advance:
%n0.normalize.stats.group.counter.next = add i64 %n0.normalize.stats.group.counter, %n0.normalize.stats.wave.count
br label %n0.normalize.stats.group.loop
n0.normalize.stats.done:
call void @grid_barrier(i32 %threads)
%n0.normalize.at.channels = zext i32 1536 to i64
%n0.normalize.at.length = zext i32 1 to i64
%n0.normalize.at.begin = zext i32 %n0.begin to i64
%n0.normalize.at.span = zext i32 %n0.span to i64
%n0.normalize.at.threads = zext i32 %threads to i64
%n0.normalize.at.tid = zext i32 %tid to i64
%n0.normalize.at.plane = mul i64 %n0.normalize.at.channels, %n0.normalize.at.span
%n0.normalize.at.rows = zext i32 %rows to i64
%n0.normalize.at.count = mul i64 %n0.normalize.at.rows, %n0.normalize.at.plane
br label %n0.normalize.entry
n0.normalize.entry:
br label %n0.normalize.loop
n0.normalize.loop:
%n0.normalize.at.q = phi i64 [ %n0.normalize.at.tid, %n0.normalize.entry ], [ %n0.normalize.at.next, %n0.normalize.step ]
%n0.normalize.at.more = icmp ult i64 %n0.normalize.at.q, %n0.normalize.at.count
br i1 %n0.normalize.at.more, label %n0.normalize.body, label %n0.normalize.done
n0.normalize.body:
%n0.normalize.at.row = udiv i64 %n0.normalize.at.q, %n0.normalize.at.plane
%n0.normalize.at.within = urem i64 %n0.normalize.at.q, %n0.normalize.at.plane
%n0.normalize.at.channel = udiv i64 %n0.normalize.at.within, %n0.normalize.at.span
%n0.normalize.at.offset = urem i64 %n0.normalize.at.within, %n0.normalize.at.span
%n0.normalize.at.position = add i64 %n0.normalize.at.offset, %n0.normalize.at.begin
%n0.normalize.at.row.base = mul i64 %n0.normalize.at.row, 1536
%n0.normalize.at.channel.base = mul i64 %n0.normalize.at.channel, %n0.normalize.at.length
%n0.normalize.at.local = add i64 %n0.normalize.at.channel.base, %n0.normalize.at.position
%n0.normalize.at.p = add i64 %n0.normalize.at.row.base, %n0.normalize.at.local
%n0.normalize.at.p.i32 = trunc i64 %n0.normalize.at.p to i32
%n0.normalize.source.ptr = getelementptr inbounds float, ptr addrspace(1) %samples, i64 %n0.normalize.at.p
%n0.normalize.source.value = load float, ptr addrspace(1) %n0.normalize.source.ptr, align 4
%n0.normalize.normalize.rows.wide = zext i32 %rows to i64
%n0.normalize.normalize.row = udiv i64 %n0.normalize.at.p, 1536
%n0.normalize.normalize.local = urem i64 %n0.normalize.at.p, 1536
%n0.normalize.normalize.position = urem i64 %n0.normalize.normalize.local, 1
%n0.normalize.normalize.channel = udiv i64 %n0.normalize.normalize.local, 1
%n0.normalize.normalize.head = udiv i64 %n0.normalize.normalize.channel, 1536
%n0.normalize.normalize.head.base = mul i64 %n0.normalize.normalize.head, 1
%n0.normalize.normalize.row.base = mul i64 %n0.normalize.normalize.row, 1
%n0.normalize.normalize.row.group = add i64 %n0.normalize.normalize.row.base, %n0.normalize.normalize.head.base
%n0.normalize.normalize.group = add i64 %n0.normalize.normalize.row.group, %n0.normalize.normalize.position
%n0.normalize.normalize.groups = mul i64 %n0.normalize.normalize.rows.wide, 1
%n0.normalize.normalize.scale.index = add i64 %n0.normalize.normalize.groups, %n0.normalize.normalize.group
%n0.normalize.normalize.mean.ptr = getelementptr inbounds float, ptr addrspace(1) %n0.context, i64 %n0.normalize.normalize.group
%n0.normalize.normalize.scale.ptr = getelementptr inbounds float, ptr addrspace(1) %n0.context, i64 %n0.normalize.normalize.scale.index
%n0.normalize.normalize.mean = load float, ptr addrspace(1) %n0.normalize.normalize.mean.ptr, align 4
%n0.normalize.normalize.scale = load float, ptr addrspace(1) %n0.normalize.normalize.scale.ptr, align 4
%n0.normalize.normalize.centered = call float @recipe.sub_f32_acc64(float %n0.normalize.source.value, float %n0.normalize.normalize.mean)
%n0.normalize.normalize.value = call float @recipe.mul_f32_acc64(float %n0.normalize.normalize.centered, float %n0.normalize.normalize.scale)
%n0.normalize.normalize.weight.ptr = getelementptr inbounds float, ptr addrspace(1) %n0.weights, i64 %n0.normalize.normalize.channel
%n0.normalize.normalize.weight = load float, ptr addrspace(1) %n0.normalize.normalize.weight.ptr, align 4
%n0.normalize.normalize.scaled = call float @recipe.mul_f32_acc64(float %n0.normalize.normalize.value, float %n0.normalize.normalize.weight)
%n0.normalize.output.ptr = getelementptr inbounds float, ptr addrspace(1) %n0.value, i64 %n0.normalize.at.p
store float %n0.normalize.normalize.scaled, ptr addrspace(1) %n0.normalize.output.ptr, align 4
br label %n0.normalize.step
n0.normalize.step:
%n0.normalize.at.next = add i64 %n0.normalize.at.q, %n0.normalize.at.threads
br label %n0.normalize.loop
n0.normalize.done:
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
call void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.begin, i32 %n0.span)
%lc.values = getelementptr i8, ptr addrspace(1) %values, i64 0
%lc.column = getelementptr i8, ptr addrspace(1) %contexts, i64 48
%lc.position = sub i32 %n0.end, 1
%lc.position.wide = zext i32 %lc.position to i64
br label %lc.entry
lc.entry:
br label %lc.loop
lc.loop:
%lc.c = phi i32 [ %tid, %lc.entry ], [ %lc.c.next, %lc.step ]
%lc.more = icmp ult i32 %lc.c, 1536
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




