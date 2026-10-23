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



define internal float @recipe.math.exp.narrow.pow2(i32 %k) #1 {
entry:
%biased = add i32 %k, 127
%low = icmp slt i32 %biased, 0
%floor = select i1 %low, i32 0, i32 %biased
%high = icmp sgt i32 %floor, 254
%clamped = select i1 %high, i32 254, i32 %floor
%stored = add i32 %clamped, 0
%bits = shl i32 %stored, 23
%result = bitcast i32 %bits to float
ret float %result
}
define internal float @recipe.math.exp.narrow.scale(float %value, i32 %k) #1 {
entry:
%half = ashr i32 %k, 1
%rest = sub i32 %k, %half
%first = call float @recipe.math.exp.narrow.pow2(i32 %half)
%second = call float @recipe.math.exp.narrow.pow2(i32 %rest)
%scaled = fmul float %value, %first
%result = fmul float %scaled, %second
ret float %result
}
define internal float @recipe.math.exp.narrow(float %x) #1 {
entry:
%unordered = fcmp uno float %x, %x
br i1 %unordered, label %quiet, label %high.check
quiet:
ret float %x
high.check:
%high = fcmp ogt float %x, 0x40562E4300000000
br i1 %high, label %overflow, label %low.check
overflow:
ret float 0x7FF0000000000000
low.check:
%low = fcmp olt float %x, 0xC059FE36A0000000
br i1 %low, label %underflow, label %reduce
underflow:
ret float 0.0
reduce:
%scaled = fmul float %x, 0x3FF7154760000000
%shifted = fadd float %scaled, 0x3FE0000000000000
%kf = call float @llvm.floor.f32(float %shifted)
%k = fptosi float %kf to i32
%upper = fmul float %kf, 0x3FE62E4300000000
%partial = fsub float %x, %upper
%lower = fmul float %kf, 0x3DEA39EF40000000
%r = fsub float %partial, %lower
%exp.poly.0 = call float @llvm.fma.f32(float 0x3EFA01A020000000, float %r, float 0x3F2A01A020000000)
%exp.poly.1 = call float @llvm.fma.f32(float %exp.poly.0, float %r, float 0x3F56C16C20000000)
%exp.poly.2 = call float @llvm.fma.f32(float %exp.poly.1, float %r, float 0x3F81111120000000)
%exp.poly.3 = call float @llvm.fma.f32(float %exp.poly.2, float %r, float 0x3FA5555560000000)
%exp.poly.4 = call float @llvm.fma.f32(float %exp.poly.3, float %r, float 0x3FC5555560000000)
%exp.poly.5 = call float @llvm.fma.f32(float %exp.poly.4, float %r, float 0x3FE0000000000000)
%exp.poly.6 = call float @llvm.fma.f32(float %exp.poly.5, float %r, float 0x3FF0000000000000)
%body = fmul float %r, %exp.poly.6
%expanded = fadd float 0x3FF0000000000000, %body
%result = call float @recipe.math.exp.narrow.scale(float %expanded, i32 %k)
ret float %result
}


define internal double @recipe.math.log.wide(double %x) #1 {
entry:
%unordered = fcmp uno double %x, %x
br i1 %unordered, label %quiet, label %sign.check
quiet:
ret double %x
sign.check:
%negative = fcmp olt double %x, 0.0
br i1 %negative, label %invalid, label %zero.check
invalid:
ret double 0x7FF8000000000000
zero.check:
%zero = fcmp oeq double %x, 0.0
br i1 %zero, label %pole, label %infinite.check
pole:
ret double 0xFFF0000000000000
infinite.check:
%infinite = fcmp oeq double %x, 0x7FF0000000000000
br i1 %infinite, label %unbounded, label %normalize
unbounded:
ret double 0x7FF0000000000000
normalize:
%raw = bitcast double %x to i64
%subnormal = icmp ult i64 %raw, 4503599627370496
%boosted = fmul double %x, 0x4350000000000000
%source = select i1 %subnormal, double %boosted, double %x
%correction = select i1 %subnormal, i32 -54, i32 0
%bits = bitcast double %source to i64
%field = lshr i64 %bits, 52
%narrow = trunc i64 %field to i32
%unbiased = sub i32 %narrow, 1023
%exponent = add i32 %unbiased, %correction
%fraction = and i64 %bits, 4503599627370495
%unit = or i64 %fraction, 4607182418800017408
%m = bitcast i64 %unit to double
%large = fcmp ogt double %m, 0x3FF6A09E667F3BCD
%halved = fmul double %m, 0.5
%mantissa = select i1 %large, double %halved, double %m
%bump = select i1 %large, i32 1, i32 0
%e = add i32 %exponent, %bump
%ef = sitofp i32 %e to double
%numerator = fsub double %mantissa, 1.0
%denominator = fadd double %mantissa, 1.0
%s = fdiv double %numerator, %denominator
%z = fmul double %s, %s
%log.poly.0 = call double @llvm.fma.f64(double 0x3FA642C8590B2164, double %z, double 0x3FA8618618618618)
%log.poly.1 = call double @llvm.fma.f64(double %log.poly.0, double %z, double 0x3FAAF286BCA1AF28)
%log.poly.2 = call double @llvm.fma.f64(double %log.poly.1, double %z, double 0x3FAE1E1E1E1E1E1E)
%log.poly.3 = call double @llvm.fma.f64(double %log.poly.2, double %z, double 0x3FB1111111111111)
%log.poly.4 = call double @llvm.fma.f64(double %log.poly.3, double %z, double 0x3FB3B13B13B13B14)
%log.poly.5 = call double @llvm.fma.f64(double %log.poly.4, double %z, double 0x3FB745D1745D1746)
%log.poly.6 = call double @llvm.fma.f64(double %log.poly.5, double %z, double 0x3FBC71C71C71C71C)
%log.poly.7 = call double @llvm.fma.f64(double %log.poly.6, double %z, double 0x3FC2492492492492)
%log.poly.8 = call double @llvm.fma.f64(double %log.poly.7, double %z, double 0x3FC999999999999A)
%log.poly.9 = call double @llvm.fma.f64(double %log.poly.8, double %z, double 0x3FD5555555555555)
%log.poly.10 = call double @llvm.fma.f64(double %log.poly.9, double %z, double 0x3FF0000000000000)
%series = fmul double %s, %log.poly.10
%twice = fmul double %series, 2.0
%upper = fmul double %ef, 0x3FE62E42FEE00000
%lower = fmul double %ef, 0x3DEA39EF35793C76
%tail = fadd double %twice, %lower
%result = fadd double %upper, %tail
ret double %result
}
define internal double @recipe.math.trig(double %x, i32 %offset) #1 {
entry:
%unordered = fcmp uno double %x, %x
%absolute = call double @llvm.fabs.f64(double %x)
%infinite = fcmp oeq double %absolute, 0x7FF0000000000000
%invalid = or i1 %unordered, %infinite
br i1 %invalid, label %undefined, label %reduce
undefined:
ret double 0x7FF8000000000000
reduce:
%scaled = fmul double %x, 0x3FE45F306DC9C883
%shifted = fadd double %scaled, 0.5
%kf = call double @llvm.floor.f64(double %shifted)
%first = fmul double %kf, 0x3FF921FB54400000
%partial = fsub double %x, %first
%second = fmul double %kf, 0x3DD0B4611A600000
%closer = fsub double %partial, %second
%third = fmul double %kf, 0x3BA3198A2E000000
%r = fsub double %closer, %third
%quarter = fmul double %kf, 0.25
%whole = call double @llvm.floor.f64(double %quarter)
%rounds = fmul double %whole, 4.0
%residue = fsub double %kf, %rounds
%k = fptosi double %residue to i32
%shift = add i32 %k, %offset
%quadrant = and i32 %shift, 3
%z = fmul double %r, %r
%sin.poly.0 = call double @llvm.fma.f64(double 0xBC62F49B46814157, double %z, double 0x3CE952C77030AD4A)
%sin.poly.1 = call double @llvm.fma.f64(double %sin.poly.0, double %z, double 0xBD6AE7F3E733B81F)
%sin.poly.2 = call double @llvm.fma.f64(double %sin.poly.1, double %z, double 0x3DE6124613A86D09)
%sin.poly.3 = call double @llvm.fma.f64(double %sin.poly.2, double %z, double 0xBE5AE64567F544E4)
%sin.poly.4 = call double @llvm.fma.f64(double %sin.poly.3, double %z, double 0x3EC71DE3A556C734)
%sin.poly.5 = call double @llvm.fma.f64(double %sin.poly.4, double %z, double 0xBF2A01A01A01A01A)
%sin.poly.6 = call double @llvm.fma.f64(double %sin.poly.5, double %z, double 0x3F81111111111111)
%sin.poly.7 = call double @llvm.fma.f64(double %sin.poly.6, double %z, double 0xBFC5555555555555)
%sin.body = fmul double %z, %sin.poly.7
%sin.scaled = fmul double %r, %sin.body
%sin = fadd double %r, %sin.scaled
%cos.poly.0 = call double @llvm.fma.f64(double 0xBCA6827863B97D97, double %z, double 0x3D2AE7F3E733B81F)
%cos.poly.1 = call double @llvm.fma.f64(double %cos.poly.0, double %z, double 0xBDA93974A8C07C9D)
%cos.poly.2 = call double @llvm.fma.f64(double %cos.poly.1, double %z, double 0x3E21EED8EFF8D898)
%cos.poly.3 = call double @llvm.fma.f64(double %cos.poly.2, double %z, double 0xBE927E4FB7789F5C)
%cos.poly.4 = call double @llvm.fma.f64(double %cos.poly.3, double %z, double 0x3EFA01A01A01A01A)
%cos.poly.5 = call double @llvm.fma.f64(double %cos.poly.4, double %z, double 0xBF56C16C16C16C17)
%cos.poly.6 = call double @llvm.fma.f64(double %cos.poly.5, double %z, double 0x3FA5555555555555)
%cos.poly.7 = call double @llvm.fma.f64(double %cos.poly.6, double %z, double 0xBFE0000000000000)
%cos.body = fmul double %z, %cos.poly.7
%cos = fadd double 1.0, %cos.body
%parity = and i32 %quadrant, 1
%cosine = icmp eq i32 %parity, 1
%magnitude = select i1 %cosine, double %cos, double %sin
%upper = icmp uge i32 %quadrant, 2
%negated = fneg double %magnitude
%result = select i1 %upper, double %negated, double %magnitude
ret double %result
}
define internal double @recipe.math.sin.wide(double %x) #1 { entry: %result = call double @recipe.math.trig(double %x, i32 0) ret double %result }
define internal double @recipe.math.cos.wide(double %x) #1 { entry: %result = call double @recipe.math.trig(double %x, i32 1) ret double %result }
define internal float @recipe.math.exp(float %value) #1 { entry: %result = call float @recipe.math.exp.narrow(float %value) ret float %result }

define internal float @recipe.math.cos(float %value) #1 { entry: %wide = fpext float %value to double %computed = call double @recipe.math.cos.wide(double %wide) %result = fptrunc double %computed to float ret float %result }
define internal float @recipe.math.sin(float %value) #1 { entry: %wide = fpext float %value to double %computed = call double @recipe.math.sin.wide(double %wide) %result = fptrunc double %computed to float ret float %result }
define internal float @recipe.math.log(float %value) #1 { entry: %wide = fpext float %value to double %computed = call double @recipe.math.log.wide(double %wide) %result = fptrunc double %computed to float ret float %result }
define internal float @recipe.add(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %wide = fadd float %left.wide, %right.wide %result = call float @recipe.encode(float %wide) ret float %result }
define internal float @recipe.sub(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %wide = fsub float %left.wide, %right.wide %result = call float @recipe.encode(float %wide) ret float %result }
define internal float @recipe.mul(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %wide = fmul float %left.wide, %right.wide %result = call float @recipe.encode(float %wide) ret float %result }
define internal float @recipe.div(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %wide = fdiv float %left.wide, %right.wide %result = call float @recipe.encode(float %wide) ret float %result }

declare <2 x float> @llvm.fma.v2f32(<2 x float>, <2 x float>, <2 x float>)




define internal i1 @recipe.ogt(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %result = fcmp ogt float %left.wide, %right.wide ret i1 %result }





define internal float @recipe.from.u32(i32 %value) #1 { entry: %wide = uitofp i32 %value to float %result = call float @recipe.encode(float %wide) ret float %result }










define internal float @recipe.sqrt(float %value) #1 { entry: %wide = call float @recipe.decode(float %value) %computed = call float @llvm.sqrt.f32(float %wide) %result = call float @recipe.encode(float %computed) ret float %result }
define internal float @recipe.exp(float %value) #1 { entry: %wide = call float @recipe.decode(float %value) %computed = call float @recipe.math.exp(float %wide) %result = call float @recipe.encode(float %computed) ret float %result }






define internal float @recipe.state.add(float %left, float %right) #1 { entry: %result = fadd float %left, %right ret float %result }
define internal float @recipe.state.sub(float %left, float %right) #1 { entry: %result = fsub float %left, %right ret float %result }
define internal float @recipe.state.mul(float %left, float %right) #1 { entry: %result = fmul float %left, %right ret float %result }
define internal float @recipe.state.div(float %left, float %right) #1 { entry: %result = fdiv float %left, %right ret float %result }
define internal float @recipe.state.madd(float %sum, float %left, float %right) #1 { entry: %result = call float @llvm.fma.f32(float %left, float %right, float %sum) ret float %result }
define internal <2 x float> @recipe.state.madd.vector(<2 x float> %sum, <2 x float> %left, <2 x float> %right) #1 {
entry:
%result = call <2 x float> @llvm.fma.v2f32(<2 x float> %left, <2 x float> %right, <2 x float> %sum)
ret <2 x float> %result
}
define internal float @recipe.state.neg(float %value) #1 { entry: %result = fneg float %value ret float %result }


define internal i1 @recipe.state.ogt(float %left, float %right) #1 { entry: %result = fcmp ogt float %left, %right ret i1 %result }




define internal float @recipe.state.from.u1(i1 %value) #1 { entry: %result = uitofp i1 %value to float ret float %result }
define internal float @recipe.state.from.u32(i32 %value) #1 { entry: %result = uitofp i32 %value to float ret float %result }
define internal float @recipe.state.from.s32(i32 %value) #1 { entry: %result = sitofp i32 %value to float ret float %result }

define internal i32 @recipe.state.to.s32(float %value) #1 { entry: %result = fptosi float %value to i32 ret i32 %result }

define internal float @recipe.state.from.f16(half %value) #1 { entry: %wide = fpext half %value to float ret float %wide }


define internal float @recipe.state.abs(float %value) #1 { entry: %result = call float @llvm.fabs.f32(float %value) ret float %result }

define internal float @recipe.state.roundeven(float %value) #1 { entry: %result = call float @llvm.roundeven.f32(float %value) ret float %result }
define internal float @recipe.state.sqrt(float %value) #1 { entry: %result = call float @llvm.sqrt.f32(float %value) ret float %result }
define internal float @recipe.state.exp(float %value) #1 { entry: %result = call float @recipe.math.exp(float %value) ret float %result }

define internal float @recipe.state.cos(float %value) #1 { entry: %result = call float @recipe.math.cos(float %value) ret float %result }
define internal float @recipe.state.sin(float %value) #1 { entry: %result = call float @recipe.math.sin(float %value) ret float %result }
define internal float @recipe.state.log(float %value) #1 { entry: %result = call float @recipe.math.log(float %value) ret float %result }

define internal float @recipe.state.from.model(float %value) #1 { entry: %result = call float @recipe.decode(float %value) ret float %result }
define internal float @recipe.model.from.state(float %value) #1 { entry: %result = call float @recipe.encode(float %value) ret float %result }
; NUMERIC END
declare i32 @llvm.nvvm.read.ptx.sreg.tid.x()
declare void @llvm.nvvm.barrier0() declare i64 @__ockl_steadyctr_u64()
declare i32 @llvm.nvvm.shfl.sync.idx.i32(i32, i32, i32, i32)
declare i64 @llvm.nvvm.read.ptx.sreg.globaltimer()
define internal i32 @recipe.wavefront.width() #1 { entry: ret i32 32 }
define internal i1 @recipe.int8.dots() #1 { entry: ret i1 true }
define internal i64 @recipe.clock() #1 { entry: %now = call i64 @llvm.nvvm.read.ptx.sreg.globaltimer() ret i64 %now }
define internal float @recipe.wave.partner(float %value, i32 %index) #1 { entry: %lane = lshr i32 %index, 2 %bits = bitcast float %value to i32 %partner.bits = call i32 @llvm.nvvm.shfl.sync.idx.i32(i32 -1, i32 %bits, i32 %lane, i32 31) %partner = bitcast i32 %partner.bits to float ret float %partner }
define internal float @recipe.wave.partner.f32(float %value, i32 %index) #1 { entry: %lane = lshr i32 %index, 2 %bits = bitcast float %value to i32 %partner.bits = call i32 @llvm.nvvm.shfl.sync.idx.i32(i32 -1, i32 %bits, i32 %lane, i32 31) %partner = bitcast i32 %partner.bits to float ret float %partner }


define internal i32 @recipe.perm(i32 %hi, i32 %lo, i32 %sel) #1 { entry:
%s0.raw = lshr i32 %sel, 0
%s0 = and i32 %s0.raw, 7
%s0.high = icmp uge i32 %s0, 4
%s0.low.shift = mul i32 %s0, 8
%s0.high.index = sub i32 %s0, 4
%s0.high.shift = mul i32 %s0.high.index, 8
%s0.from.lo = lshr i32 %lo, %s0.low.shift
%s0.from.hi = lshr i32 %hi, %s0.high.shift
%s0.picked = select i1 %s0.high, i32 %s0.from.hi, i32 %s0.from.lo
%s0.byte = and i32 %s0.picked, 255
%s0.placed = shl i32 %s0.byte, 0
%o0 = or i32 0, %s0.placed
%s1.raw = lshr i32 %sel, 8
%s1 = and i32 %s1.raw, 7
%s1.high = icmp uge i32 %s1, 4
%s1.low.shift = mul i32 %s1, 8
%s1.high.index = sub i32 %s1, 4
%s1.high.shift = mul i32 %s1.high.index, 8
%s1.from.lo = lshr i32 %lo, %s1.low.shift
%s1.from.hi = lshr i32 %hi, %s1.high.shift
%s1.picked = select i1 %s1.high, i32 %s1.from.hi, i32 %s1.from.lo
%s1.byte = and i32 %s1.picked, 255
%s1.placed = shl i32 %s1.byte, 8
%o1 = or i32 %o0, %s1.placed
%s2.raw = lshr i32 %sel, 16
%s2 = and i32 %s2.raw, 7
%s2.high = icmp uge i32 %s2, 4
%s2.low.shift = mul i32 %s2, 8
%s2.high.index = sub i32 %s2, 4
%s2.high.shift = mul i32 %s2.high.index, 8
%s2.from.lo = lshr i32 %lo, %s2.low.shift
%s2.from.hi = lshr i32 %hi, %s2.high.shift
%s2.picked = select i1 %s2.high, i32 %s2.from.hi, i32 %s2.from.lo
%s2.byte = and i32 %s2.picked, 255
%s2.placed = shl i32 %s2.byte, 16
%o2 = or i32 %o1, %s2.placed
%s3.raw = lshr i32 %sel, 24
%s3 = and i32 %s3.raw, 7
%s3.high = icmp uge i32 %s3, 4
%s3.low.shift = mul i32 %s3, 8
%s3.high.index = sub i32 %s3, 4
%s3.high.shift = mul i32 %s3.high.index, 8
%s3.from.lo = lshr i32 %lo, %s3.low.shift
%s3.from.hi = lshr i32 %hi, %s3.high.shift
%s3.picked = select i1 %s3.high, i32 %s3.from.hi, i32 %s3.from.lo
%s3.byte = and i32 %s3.picked, 255
%s3.placed = shl i32 %s3.byte, 24
%o3 = or i32 %o2, %s3.placed
ret i32 %o3
}
define internal float @recipe.q4k.slice(ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %q8, i32 %slice) #1 { entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.ptr = getelementptr i8, ptr addrspace(1) %block, i64 0
%d.bits = load half, ptr addrspace(1) %d.ptr, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%dmin.ptr = getelementptr i8, ptr addrspace(1) %block, i64 2
%dmin.bits = load half, ptr addrspace(1) %dmin.ptr, align 2
%dmin = call float @recipe.state.from.f16(half %dmin.bits)
%group = udiv i32 %slice, 2
%group.wide = zext i32 %group to i64
%half = and i32 %slice, 1
%group.low = icmp ult i32 %group, 4
%group.plus = add i32 %group, 4
%group.minus = sub i32 %group, 4
%scale.index = select i1 %group.low, i32 %group, i32 %group.plus
%other.index = select i1 %group.low, i32 %group.plus, i32 %group.minus
%scale.index.wide = zext i32 %scale.index to i64
%other.index.wide = zext i32 %other.index to i64
%scale.offset = add i64 4, %scale.index.wide
%other.offset = add i64 4, %other.index.wide
%scale.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %scale.offset
%scale.byte = load i8, ptr addrspace(1) %scale.ptr, align 1
%other.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %other.offset
%other.byte = load i8, ptr addrspace(1) %other.ptr, align 1
%scale.raw = zext i8 %scale.byte to i32
%other.raw = zext i8 %other.byte to i32
%scale.low = and i32 %scale.raw, 63
%minimum.low = and i32 %other.raw, 63
%scale.high.low = and i32 %scale.raw, 15
%minimum.high.low = lshr i32 %scale.raw, 4
%high.bits = and i32 %other.raw, 192
%high = lshr i32 %high.bits, 2
%scale.high = or i32 %scale.high.low, %high
%minimum.high.offset = add i64 4, %group.wide
%minimum.high.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %minimum.high.offset
%minimum.high.byte = load i8, ptr addrspace(1) %minimum.high.ptr, align 1
%minimum.high.raw = zext i8 %minimum.high.byte to i32
%minimum.high.bits = and i32 %minimum.high.raw, 192
%minimum.high.top = lshr i32 %minimum.high.bits, 2
%minimum.high = or i32 %minimum.high.low, %minimum.high.top
%minimum = select i1 %group.low, i32 %minimum.low, i32 %minimum.high
%scale.code = select i1 %group.low, i32 %scale.low, i32 %scale.high
%scale.value = call float @recipe.state.from.u32(i32 %scale.code)
%minimum.value = call float @recipe.state.from.u32(i32 %minimum)
%group.d = call float @recipe.state.mul(float %d, float %scale.value)
%group.dmin = call float @recipe.state.mul(float %dmin, float %minimum.value)
%pair = udiv i32 %group, 2
%pair.wide = zext i32 %pair to i64
%q4.base.part = mul i64 %pair.wide, 32
%q4.base = add i64 %q4.base.part, 16
%group.shift = and i32 %group, 1
%q4.shift = mul i32 %group.shift, 4
%half.wide = zext i32 %half to i64
%q4.half.offset = mul i64 %half.wide, 16
%q4.base.half = add i64 %q4.base, %q4.half.offset
%q8.half.offset = mul i64 %half.wide, 16
%q8.group = zext i32 %group to i64
%q8.offset = mul i64 %q8.group, 36
%q8.block = getelementptr i8, ptr addrspace(3) %q8, i64 %q8.offset
%q8.d.state = load float, ptr addrspace(3) %q8.block, align 4
%dot.zero = add i32 0, 0
%q8.zero = add i32 0, 0
%w0.q4.offset = add i64 %q4.base.half, 0
%w0.q4.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w0.q4.offset
%w0.q4.word = load i32, ptr addrspace(1) %w0.q4.ptr, align 2
%w0.q4.shifted = lshr i32 %w0.q4.word, %q4.shift
%w0.q4.codes = and i32 %w0.q4.shifted, 252645135
%w0.q8.offset = add i64 %q8.half.offset, 4
%w0.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w0.q8.offset
%w0.q8.word = load i32, ptr addrspace(3) %w0.q8.ptr, align 4
%w0.dot = call i32 @recipe.dot4.su(i32 %w0.q4.codes, i32 %w0.q8.word)
%w0.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w0.q8.word)
%w0.dot.sum = add i32 %dot.zero, %w0.dot
%w0.q8.sum = add i32 %q8.zero, %w0.sum
%w1.q4.offset = add i64 %q4.base.half, 4
%w1.q4.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w1.q4.offset
%w1.q4.word = load i32, ptr addrspace(1) %w1.q4.ptr, align 2
%w1.q4.shifted = lshr i32 %w1.q4.word, %q4.shift
%w1.q4.codes = and i32 %w1.q4.shifted, 252645135
%w1.q8.offset = add i64 %q8.half.offset, 8
%w1.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w1.q8.offset
%w1.q8.word = load i32, ptr addrspace(3) %w1.q8.ptr, align 4
%w1.dot = call i32 @recipe.dot4.su(i32 %w1.q4.codes, i32 %w1.q8.word)
%w1.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w1.q8.word)
%w1.dot.sum = add i32 %w0.dot.sum, %w1.dot
%w1.q8.sum = add i32 %w0.q8.sum, %w1.sum
%w2.q4.offset = add i64 %q4.base.half, 8
%w2.q4.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w2.q4.offset
%w2.q4.word = load i32, ptr addrspace(1) %w2.q4.ptr, align 2
%w2.q4.shifted = lshr i32 %w2.q4.word, %q4.shift
%w2.q4.codes = and i32 %w2.q4.shifted, 252645135
%w2.q8.offset = add i64 %q8.half.offset, 12
%w2.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w2.q8.offset
%w2.q8.word = load i32, ptr addrspace(3) %w2.q8.ptr, align 4
%w2.dot = call i32 @recipe.dot4.su(i32 %w2.q4.codes, i32 %w2.q8.word)
%w2.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w2.q8.word)
%w2.dot.sum = add i32 %w1.dot.sum, %w2.dot
%w2.q8.sum = add i32 %w1.q8.sum, %w2.sum
%w3.q4.offset = add i64 %q4.base.half, 12
%w3.q4.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w3.q4.offset
%w3.q4.word = load i32, ptr addrspace(1) %w3.q4.ptr, align 2
%w3.q4.shifted = lshr i32 %w3.q4.word, %q4.shift
%w3.q4.codes = and i32 %w3.q4.shifted, 252645135
%w3.q8.offset = add i64 %q8.half.offset, 16
%w3.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w3.q8.offset
%w3.q8.word = load i32, ptr addrspace(3) %w3.q8.ptr, align 4
%w3.dot = call i32 @recipe.dot4.su(i32 %w3.q4.codes, i32 %w3.q8.word)
%w3.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w3.q8.word)
%w3.dot.sum = add i32 %w2.dot.sum, %w3.dot
%w3.q8.sum = add i32 %w2.q8.sum, %w3.sum
%dot.value = call float @recipe.state.from.s32(i32 %w3.dot.sum)
%q8.value = call float @recipe.state.from.s32(i32 %w3.q8.sum)
%dot.scaled = call float @recipe.state.mul(float %group.d, float %dot.value)
%minimum.scaled = call float @recipe.state.mul(float %group.dmin, float %q8.value)
%value = call float @recipe.state.sub(float %dot.scaled, float %minimum.scaled)
%result = call float @recipe.state.mul(float %q8.d.state, float %value)
ret float %result
}
define internal float @recipe.q6k.slice(ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %q8, i32 %slice) #1 { entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.ptr = getelementptr i8, ptr addrspace(1) %block, i64 208
%d.bits = load half, ptr addrspace(1) %d.ptr, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%chunk = udiv i32 %slice, 8
%group = udiv i32 %slice, 2
%local = urem i32 %group, 4
%half = and i32 %slice, 1
%chunk.wide = zext i32 %chunk to i64
%local.wide = zext i32 %local to i64
%half.wide = zext i32 %half to i64
%low.group = and i32 %local, 1
%low.group.wide = zext i32 %low.group to i64
%ql.extra = mul i64 %low.group.wide, 32
%ql.base.part = mul i64 %chunk.wide, 64
%ql.base = add i64 %ql.base.part, %ql.extra
%qh.base.part = mul i64 %chunk.wide, 32
%qh.base = add i64 %qh.base.part, 128
%ql.shift.group = udiv i32 %local, 2
%ql.shift = mul i32 %ql.shift.group, 4
%qh.shift = mul i32 %local, 2
%q8.group = zext i32 %group to i64
%q8.offset = mul i64 %q8.group, 36
%q8.block = getelementptr i8, ptr addrspace(3) %q8, i64 %q8.offset
%q8.d.state = load float, ptr addrspace(3) %q8.block, align 4
%scale.offset = add i32 %slice, 192
%scale.offset.wide = zext i32 %scale.offset to i64
%scale.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %scale.offset.wide
%scale.byte = load i8, ptr addrspace(1) %scale.ptr, align 1
%scale = sext i8 %scale.byte to i32
%scale.state = call float @recipe.state.from.s32(i32 %scale)
%half.offset = mul i64 %half.wide, 16
%half.ql.base = add i64 %ql.base, %half.offset
%half.qh.base = add i64 %qh.base, %half.offset
%q8.half.offset = mul i64 %half.wide, 16
%dot.zero = add i32 0, 0
%q8.zero = add i32 0, 0
%w0.ql.offset = add i64 %half.ql.base, 0
%w0.ql.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w0.ql.offset
%w0.ql = load i32, ptr addrspace(1) %w0.ql.ptr, align 2
%w0.ql.shifted = lshr i32 %w0.ql, %ql.shift
%w0.ql.codes = and i32 %w0.ql.shifted, 252645135
%w0.qh.offset = add i64 %half.qh.base, 0
%w0.qh.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w0.qh.offset
%w0.qh = load i32, ptr addrspace(1) %w0.qh.ptr, align 2
%w0.qh.shifted = lshr i32 %w0.qh, %qh.shift
%w0.qh.codes = and i32 %w0.qh.shifted, 50529027
%w0.qh.bits = shl i32 %w0.qh.codes, 4
%w0.codes = or i32 %w0.ql.codes, %w0.qh.bits
%w0.q8.offset = add i64 %q8.half.offset, 4
%w0.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w0.q8.offset
%w0.q8 = load i32, ptr addrspace(3) %w0.q8.ptr, align 4
%w0.dot.raw = call i32 @recipe.dot4.su(i32 %w0.codes, i32 %w0.q8)
%w0.sum.raw = call i32 @recipe.dot4.su(i32 16843009, i32 %w0.q8)
%w0.dot.sum = add i32 %dot.zero, %w0.dot.raw
%w0.q8.sum = add i32 %q8.zero, %w0.sum.raw
%w1.ql.offset = add i64 %half.ql.base, 4
%w1.ql.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w1.ql.offset
%w1.ql = load i32, ptr addrspace(1) %w1.ql.ptr, align 2
%w1.ql.shifted = lshr i32 %w1.ql, %ql.shift
%w1.ql.codes = and i32 %w1.ql.shifted, 252645135
%w1.qh.offset = add i64 %half.qh.base, 4
%w1.qh.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w1.qh.offset
%w1.qh = load i32, ptr addrspace(1) %w1.qh.ptr, align 2
%w1.qh.shifted = lshr i32 %w1.qh, %qh.shift
%w1.qh.codes = and i32 %w1.qh.shifted, 50529027
%w1.qh.bits = shl i32 %w1.qh.codes, 4
%w1.codes = or i32 %w1.ql.codes, %w1.qh.bits
%w1.q8.offset = add i64 %q8.half.offset, 8
%w1.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w1.q8.offset
%w1.q8 = load i32, ptr addrspace(3) %w1.q8.ptr, align 4
%w1.dot.raw = call i32 @recipe.dot4.su(i32 %w1.codes, i32 %w1.q8)
%w1.sum.raw = call i32 @recipe.dot4.su(i32 16843009, i32 %w1.q8)
%w1.dot.sum = add i32 %w0.dot.sum, %w1.dot.raw
%w1.q8.sum = add i32 %w0.q8.sum, %w1.sum.raw
%w2.ql.offset = add i64 %half.ql.base, 8
%w2.ql.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w2.ql.offset
%w2.ql = load i32, ptr addrspace(1) %w2.ql.ptr, align 2
%w2.ql.shifted = lshr i32 %w2.ql, %ql.shift
%w2.ql.codes = and i32 %w2.ql.shifted, 252645135
%w2.qh.offset = add i64 %half.qh.base, 8
%w2.qh.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w2.qh.offset
%w2.qh = load i32, ptr addrspace(1) %w2.qh.ptr, align 2
%w2.qh.shifted = lshr i32 %w2.qh, %qh.shift
%w2.qh.codes = and i32 %w2.qh.shifted, 50529027
%w2.qh.bits = shl i32 %w2.qh.codes, 4
%w2.codes = or i32 %w2.ql.codes, %w2.qh.bits
%w2.q8.offset = add i64 %q8.half.offset, 12
%w2.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w2.q8.offset
%w2.q8 = load i32, ptr addrspace(3) %w2.q8.ptr, align 4
%w2.dot.raw = call i32 @recipe.dot4.su(i32 %w2.codes, i32 %w2.q8)
%w2.sum.raw = call i32 @recipe.dot4.su(i32 16843009, i32 %w2.q8)
%w2.dot.sum = add i32 %w1.dot.sum, %w2.dot.raw
%w2.q8.sum = add i32 %w1.q8.sum, %w2.sum.raw
%w3.ql.offset = add i64 %half.ql.base, 12
%w3.ql.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w3.ql.offset
%w3.ql = load i32, ptr addrspace(1) %w3.ql.ptr, align 2
%w3.ql.shifted = lshr i32 %w3.ql, %ql.shift
%w3.ql.codes = and i32 %w3.ql.shifted, 252645135
%w3.qh.offset = add i64 %half.qh.base, 12
%w3.qh.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w3.qh.offset
%w3.qh = load i32, ptr addrspace(1) %w3.qh.ptr, align 2
%w3.qh.shifted = lshr i32 %w3.qh, %qh.shift
%w3.qh.codes = and i32 %w3.qh.shifted, 50529027
%w3.qh.bits = shl i32 %w3.qh.codes, 4
%w3.codes = or i32 %w3.ql.codes, %w3.qh.bits
%w3.q8.offset = add i64 %q8.half.offset, 16
%w3.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w3.q8.offset
%w3.q8 = load i32, ptr addrspace(3) %w3.q8.ptr, align 4
%w3.dot.raw = call i32 @recipe.dot4.su(i32 %w3.codes, i32 %w3.q8)
%w3.sum.raw = call i32 @recipe.dot4.su(i32 16843009, i32 %w3.q8)
%w3.dot.sum = add i32 %w2.dot.sum, %w3.dot.raw
%w3.q8.sum = add i32 %w2.q8.sum, %w3.sum.raw
%dot.offset = mul i32 %w3.q8.sum, 32
%dot.signed = sub i32 %w3.dot.sum, %dot.offset
%dot.value = call float @recipe.state.from.s32(i32 %dot.signed)
%scaled = call float @recipe.state.mul(float %scale.state, float %dot.value)
%value = call float @recipe.state.mul(float %q8.d.state, float %scaled)
%result = call float @recipe.state.mul(float %d, float %value)
ret float %result
}
define internal float @recipe.block32.slice(i32 %kind, ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %q8, i32 %slice) #1 { entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.bits = load half, ptr addrspace(1) %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%half.wide = zext i32 %slice to i64
%q8.half.offset = mul i64 %half.wide, 16
%q8.d.state = load float, ptr addrspace(3) %q8, align 4
%nibble.shift = mul i32 %slice, 4
%byte.half = mul i64 %half.wide, 16
%is.iq4 = icmp eq i32 %kind, 1
%is.q41 = icmp eq i32 %kind, 3
%is.q80 = icmp eq i32 %kind, 4
%data.q41 = select i1 %is.q41, i64 4, i64 2
%data.base = select i1 %is.q80, i64 %byte.half, i64 0
%data = add i64 %data.q41, %data.base
%m.ptr = getelementptr i8, ptr addrspace(1) %block, i64 2
%m.bits = load half, ptr addrspace(1) %m.ptr, align 2
%m.loaded = call float @recipe.state.from.f16(half %m.bits)
%zero = call float @recipe.state.from.u1(i1 false)
%m = select i1 %is.q41, float %m.loaded, float %zero
%dot.zero = add i32 0, 0
%q8.zero = add i32 0, 0
%w0.offset = add i64 %data, 0
%w0.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w0.offset
%w0.word = load i32, ptr addrspace(1) %w0.ptr, align 2
%w0.shifted = lshr i32 %w0.word, %nibble.shift
%w0.codes = and i32 %w0.shifted, 252645135
%w0.sel = and i32 %w0.codes, 117901063
%w0.lo = call i32 @recipe.perm(i32 4142587343, i32 3215825025, i32 %w0.sel)
%w0.hi = call i32 @recipe.perm(i32 1901675829, i32 639175937, i32 %w0.sel)
%w0.top = lshr i32 %w0.codes, 3
%w0.top.bits = and i32 %w0.top, 16843009
%w0.mask = mul i32 %w0.top.bits, 255
%w0.mask.not = xor i32 %w0.mask, -1
%w0.hi.masked = and i32 %w0.hi, %w0.mask
%w0.lo.masked = and i32 %w0.lo, %w0.mask.not
%w0.levels = or i32 %w0.hi.masked, %w0.lo.masked
%w0.q8.offset = add i64 %q8.half.offset, 4
%w0.q8.ptr = getelementptr i8, ptr addrspace(3) %q8, i64 %w0.q8.offset
%w0.q8 = load i32, ptr addrspace(3) %w0.q8.ptr, align 4
%w0.dot.iq4 = call i32 @recipe.dot4.ss(i32 %w0.levels, i32 %w0.q8)
%w0.dot.q80 = call i32 @recipe.dot4.ss(i32 %w0.word, i32 %w0.q8)
%w0.dot.q4 = call i32 @recipe.dot4.su(i32 %w0.codes, i32 %w0.q8)
%w0.dot.signed = select i1 %is.q80, i32 %w0.dot.q80, i32 %w0.dot.q4
%w0.dot = select i1 %is.iq4, i32 %w0.dot.iq4, i32 %w0.dot.signed
%w0.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w0.q8)
%w0.dot.acc = add i32 %dot.zero, %w0.dot
%w0.q8.acc = add i32 %q8.zero, %w0.sum
%w1.offset = add i64 %data, 4
%w1.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w1.offset
%w1.word = load i32, ptr addrspace(1) %w1.ptr, align 2
%w1.shifted = lshr i32 %w1.word, %nibble.shift
%w1.codes = and i32 %w1.shifted, 252645135
%w1.sel = and i32 %w1.codes, 117901063
%w1.lo = call i32 @recipe.perm(i32 4142587343, i32 3215825025, i32 %w1.sel)
%w1.hi = call i32 @recipe.perm(i32 1901675829, i32 639175937, i32 %w1.sel)
%w1.top = lshr i32 %w1.codes, 3
%w1.top.bits = and i32 %w1.top, 16843009
%w1.mask = mul i32 %w1.top.bits, 255
%w1.mask.not = xor i32 %w1.mask, -1
%w1.hi.masked = and i32 %w1.hi, %w1.mask
%w1.lo.masked = and i32 %w1.lo, %w1.mask.not
%w1.levels = or i32 %w1.hi.masked, %w1.lo.masked
%w1.q8.offset = add i64 %q8.half.offset, 8
%w1.q8.ptr = getelementptr i8, ptr addrspace(3) %q8, i64 %w1.q8.offset
%w1.q8 = load i32, ptr addrspace(3) %w1.q8.ptr, align 4
%w1.dot.iq4 = call i32 @recipe.dot4.ss(i32 %w1.levels, i32 %w1.q8)
%w1.dot.q80 = call i32 @recipe.dot4.ss(i32 %w1.word, i32 %w1.q8)
%w1.dot.q4 = call i32 @recipe.dot4.su(i32 %w1.codes, i32 %w1.q8)
%w1.dot.signed = select i1 %is.q80, i32 %w1.dot.q80, i32 %w1.dot.q4
%w1.dot = select i1 %is.iq4, i32 %w1.dot.iq4, i32 %w1.dot.signed
%w1.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w1.q8)
%w1.dot.acc = add i32 %w0.dot.acc, %w1.dot
%w1.q8.acc = add i32 %w0.q8.acc, %w1.sum
%w2.offset = add i64 %data, 8
%w2.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w2.offset
%w2.word = load i32, ptr addrspace(1) %w2.ptr, align 2
%w2.shifted = lshr i32 %w2.word, %nibble.shift
%w2.codes = and i32 %w2.shifted, 252645135
%w2.sel = and i32 %w2.codes, 117901063
%w2.lo = call i32 @recipe.perm(i32 4142587343, i32 3215825025, i32 %w2.sel)
%w2.hi = call i32 @recipe.perm(i32 1901675829, i32 639175937, i32 %w2.sel)
%w2.top = lshr i32 %w2.codes, 3
%w2.top.bits = and i32 %w2.top, 16843009
%w2.mask = mul i32 %w2.top.bits, 255
%w2.mask.not = xor i32 %w2.mask, -1
%w2.hi.masked = and i32 %w2.hi, %w2.mask
%w2.lo.masked = and i32 %w2.lo, %w2.mask.not
%w2.levels = or i32 %w2.hi.masked, %w2.lo.masked
%w2.q8.offset = add i64 %q8.half.offset, 12
%w2.q8.ptr = getelementptr i8, ptr addrspace(3) %q8, i64 %w2.q8.offset
%w2.q8 = load i32, ptr addrspace(3) %w2.q8.ptr, align 4
%w2.dot.iq4 = call i32 @recipe.dot4.ss(i32 %w2.levels, i32 %w2.q8)
%w2.dot.q80 = call i32 @recipe.dot4.ss(i32 %w2.word, i32 %w2.q8)
%w2.dot.q4 = call i32 @recipe.dot4.su(i32 %w2.codes, i32 %w2.q8)
%w2.dot.signed = select i1 %is.q80, i32 %w2.dot.q80, i32 %w2.dot.q4
%w2.dot = select i1 %is.iq4, i32 %w2.dot.iq4, i32 %w2.dot.signed
%w2.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w2.q8)
%w2.dot.acc = add i32 %w1.dot.acc, %w2.dot
%w2.q8.acc = add i32 %w1.q8.acc, %w2.sum
%w3.offset = add i64 %data, 12
%w3.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w3.offset
%w3.word = load i32, ptr addrspace(1) %w3.ptr, align 2
%w3.shifted = lshr i32 %w3.word, %nibble.shift
%w3.codes = and i32 %w3.shifted, 252645135
%w3.sel = and i32 %w3.codes, 117901063
%w3.lo = call i32 @recipe.perm(i32 4142587343, i32 3215825025, i32 %w3.sel)
%w3.hi = call i32 @recipe.perm(i32 1901675829, i32 639175937, i32 %w3.sel)
%w3.top = lshr i32 %w3.codes, 3
%w3.top.bits = and i32 %w3.top, 16843009
%w3.mask = mul i32 %w3.top.bits, 255
%w3.mask.not = xor i32 %w3.mask, -1
%w3.hi.masked = and i32 %w3.hi, %w3.mask
%w3.lo.masked = and i32 %w3.lo, %w3.mask.not
%w3.levels = or i32 %w3.hi.masked, %w3.lo.masked
%w3.q8.offset = add i64 %q8.half.offset, 16
%w3.q8.ptr = getelementptr i8, ptr addrspace(3) %q8, i64 %w3.q8.offset
%w3.q8 = load i32, ptr addrspace(3) %w3.q8.ptr, align 4
%w3.dot.iq4 = call i32 @recipe.dot4.ss(i32 %w3.levels, i32 %w3.q8)
%w3.dot.q80 = call i32 @recipe.dot4.ss(i32 %w3.word, i32 %w3.q8)
%w3.dot.q4 = call i32 @recipe.dot4.su(i32 %w3.codes, i32 %w3.q8)
%w3.dot.signed = select i1 %is.q80, i32 %w3.dot.q80, i32 %w3.dot.q4
%w3.dot = select i1 %is.iq4, i32 %w3.dot.iq4, i32 %w3.dot.signed
%w3.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w3.q8)
%w3.dot.acc = add i32 %w2.dot.acc, %w3.dot
%w3.q8.acc = add i32 %w2.q8.acc, %w3.sum
%is.q40 = icmp eq i32 %kind, 2
%q8.eight = mul i32 %w3.q8.acc, 8
%dot.q40 = sub i32 %w3.dot.acc, %q8.eight
%dot.final = select i1 %is.q40, i32 %dot.q40, i32 %w3.dot.acc
%dot.value = call float @recipe.state.from.s32(i32 %dot.final)
%q8.value = call float @recipe.state.from.s32(i32 %w3.q8.acc)
%dot.scaled = call float @recipe.state.mul(float %d, float %dot.value)
%minimum.scaled = call float @recipe.state.mul(float %m, float %q8.value)
%value = call float @recipe.state.add(float %dot.scaled, float %minimum.scaled)
%result = call float @recipe.state.mul(float %q8.d.state, float %value)
ret float %result
}
define internal i64 @recipe.q4k.ints(ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %q8, i32 %slice) #1 { entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.ptr = getelementptr i8, ptr addrspace(1) %block, i64 0
%d.bits = load half, ptr addrspace(1) %d.ptr, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%dmin.ptr = getelementptr i8, ptr addrspace(1) %block, i64 2
%dmin.bits = load half, ptr addrspace(1) %dmin.ptr, align 2
%dmin = call float @recipe.state.from.f16(half %dmin.bits)
%group = udiv i32 %slice, 2
%group.wide = zext i32 %group to i64
%half = and i32 %slice, 1
%group.low = icmp ult i32 %group, 4
%group.plus = add i32 %group, 4
%group.minus = sub i32 %group, 4
%scale.index = select i1 %group.low, i32 %group, i32 %group.plus
%other.index = select i1 %group.low, i32 %group.plus, i32 %group.minus
%scale.index.wide = zext i32 %scale.index to i64
%other.index.wide = zext i32 %other.index to i64
%scale.offset = add i64 4, %scale.index.wide
%other.offset = add i64 4, %other.index.wide
%scale.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %scale.offset
%scale.byte = load i8, ptr addrspace(1) %scale.ptr, align 1
%other.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %other.offset
%other.byte = load i8, ptr addrspace(1) %other.ptr, align 1
%scale.raw = zext i8 %scale.byte to i32
%other.raw = zext i8 %other.byte to i32
%scale.low = and i32 %scale.raw, 63
%minimum.low = and i32 %other.raw, 63
%scale.high.low = and i32 %scale.raw, 15
%minimum.high.low = lshr i32 %scale.raw, 4
%high.bits = and i32 %other.raw, 192
%high = lshr i32 %high.bits, 2
%scale.high = or i32 %scale.high.low, %high
%minimum.high.offset = add i64 4, %group.wide
%minimum.high.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %minimum.high.offset
%minimum.high.byte = load i8, ptr addrspace(1) %minimum.high.ptr, align 1
%minimum.high.raw = zext i8 %minimum.high.byte to i32
%minimum.high.bits = and i32 %minimum.high.raw, 192
%minimum.high.top = lshr i32 %minimum.high.bits, 2
%minimum.high = or i32 %minimum.high.low, %minimum.high.top
%minimum = select i1 %group.low, i32 %minimum.low, i32 %minimum.high
%scale.code = select i1 %group.low, i32 %scale.low, i32 %scale.high
%scale.value = call float @recipe.state.from.u32(i32 %scale.code)
%minimum.value = call float @recipe.state.from.u32(i32 %minimum)
%group.d = call float @recipe.state.mul(float %d, float %scale.value)
%group.dmin = call float @recipe.state.mul(float %dmin, float %minimum.value)
%pair = udiv i32 %group, 2
%pair.wide = zext i32 %pair to i64
%q4.base.part = mul i64 %pair.wide, 32
%q4.base = add i64 %q4.base.part, 16
%group.shift = and i32 %group, 1
%q4.shift = mul i32 %group.shift, 4
%half.wide = zext i32 %half to i64
%q4.half.offset = mul i64 %half.wide, 16
%q4.base.half = add i64 %q4.base, %q4.half.offset
%q8.half.offset = mul i64 %half.wide, 16
%q8.group = zext i32 %group to i64
%q8.offset = mul i64 %q8.group, 36
%q8.block = getelementptr i8, ptr addrspace(3) %q8, i64 %q8.offset
%q8.d.state = load float, ptr addrspace(3) %q8.block, align 4
%dot.zero = add i32 0, 0
%q8.zero = add i32 0, 0
%w0.q4.offset = add i64 %q4.base.half, 0
%w0.q4.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w0.q4.offset
%w0.q4.word = load i32, ptr addrspace(1) %w0.q4.ptr, align 2
%w0.q4.shifted = lshr i32 %w0.q4.word, %q4.shift
%w0.q4.codes = and i32 %w0.q4.shifted, 252645135
%w0.q8.offset = add i64 %q8.half.offset, 4
%w0.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w0.q8.offset
%w0.q8.word = load i32, ptr addrspace(3) %w0.q8.ptr, align 4
%w0.dot = call i32 @recipe.dot4.su(i32 %w0.q4.codes, i32 %w0.q8.word)
%w0.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w0.q8.word)
%w0.dot.sum = add i32 %dot.zero, %w0.dot
%w0.q8.sum = add i32 %q8.zero, %w0.sum
%w1.q4.offset = add i64 %q4.base.half, 4
%w1.q4.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w1.q4.offset
%w1.q4.word = load i32, ptr addrspace(1) %w1.q4.ptr, align 2
%w1.q4.shifted = lshr i32 %w1.q4.word, %q4.shift
%w1.q4.codes = and i32 %w1.q4.shifted, 252645135
%w1.q8.offset = add i64 %q8.half.offset, 8
%w1.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w1.q8.offset
%w1.q8.word = load i32, ptr addrspace(3) %w1.q8.ptr, align 4
%w1.dot = call i32 @recipe.dot4.su(i32 %w1.q4.codes, i32 %w1.q8.word)
%w1.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w1.q8.word)
%w1.dot.sum = add i32 %w0.dot.sum, %w1.dot
%w1.q8.sum = add i32 %w0.q8.sum, %w1.sum
%w2.q4.offset = add i64 %q4.base.half, 8
%w2.q4.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w2.q4.offset
%w2.q4.word = load i32, ptr addrspace(1) %w2.q4.ptr, align 2
%w2.q4.shifted = lshr i32 %w2.q4.word, %q4.shift
%w2.q4.codes = and i32 %w2.q4.shifted, 252645135
%w2.q8.offset = add i64 %q8.half.offset, 12
%w2.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w2.q8.offset
%w2.q8.word = load i32, ptr addrspace(3) %w2.q8.ptr, align 4
%w2.dot = call i32 @recipe.dot4.su(i32 %w2.q4.codes, i32 %w2.q8.word)
%w2.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w2.q8.word)
%w2.dot.sum = add i32 %w1.dot.sum, %w2.dot
%w2.q8.sum = add i32 %w1.q8.sum, %w2.sum
%w3.q4.offset = add i64 %q4.base.half, 12
%w3.q4.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %w3.q4.offset
%w3.q4.word = load i32, ptr addrspace(1) %w3.q4.ptr, align 2
%w3.q4.shifted = lshr i32 %w3.q4.word, %q4.shift
%w3.q4.codes = and i32 %w3.q4.shifted, 252645135
%w3.q8.offset = add i64 %q8.half.offset, 16
%w3.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %w3.q8.offset
%w3.q8.word = load i32, ptr addrspace(3) %w3.q8.ptr, align 4
%w3.dot = call i32 @recipe.dot4.su(i32 %w3.q4.codes, i32 %w3.q8.word)
%w3.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w3.q8.word)
%w3.dot.sum = add i32 %w2.dot.sum, %w3.dot
%w3.q8.sum = add i32 %w2.q8.sum, %w3.sum
%ints.dot = mul i32 %scale.code, %w3.dot.sum
%ints.min = mul i32 %minimum, %w3.q8.sum
%ints.dot.wide = sext i32 %ints.dot to i64
%ints.dot.high = shl i64 %ints.dot.wide, 32
%ints.min.wide = zext i32 %ints.min to i64
%ints = or i64 %ints.dot.high, %ints.min.wide
ret i64 %ints
}
define internal i64 @recipe.q6k.part(ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %q8, i32 %slice, i32 %word) #1 { entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.ptr = getelementptr i8, ptr addrspace(1) %block, i64 208
%d.bits = load half, ptr addrspace(1) %d.ptr, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%chunk = udiv i32 %slice, 8
%group = udiv i32 %slice, 2
%local = urem i32 %group, 4
%half = and i32 %slice, 1
%chunk.wide = zext i32 %chunk to i64
%local.wide = zext i32 %local to i64
%half.wide = zext i32 %half to i64
%low.group = and i32 %local, 1
%low.group.wide = zext i32 %low.group to i64
%ql.extra = mul i64 %low.group.wide, 32
%ql.base.part = mul i64 %chunk.wide, 64
%ql.base = add i64 %ql.base.part, %ql.extra
%qh.base.part = mul i64 %chunk.wide, 32
%qh.base = add i64 %qh.base.part, 128
%ql.shift.group = udiv i32 %local, 2
%ql.shift = mul i32 %ql.shift.group, 4
%qh.shift = mul i32 %local, 2
%q8.group = zext i32 %group to i64
%q8.offset = mul i64 %q8.group, 36
%q8.block = getelementptr i8, ptr addrspace(3) %q8, i64 %q8.offset
%q8.d.state = load float, ptr addrspace(3) %q8.block, align 4
%scale.offset = add i32 %slice, 192
%scale.offset.wide = zext i32 %scale.offset to i64
%scale.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %scale.offset.wide
%scale.byte = load i8, ptr addrspace(1) %scale.ptr, align 1
%scale = sext i8 %scale.byte to i32
%scale.state = call float @recipe.state.from.s32(i32 %scale)
%half.offset = mul i64 %half.wide, 16
%half.ql.base = add i64 %ql.base, %half.offset
%half.qh.base = add i64 %qh.base, %half.offset
%q8.half.offset = mul i64 %half.wide, 16
%word.wide = zext i32 %word to i64
%word.offset = mul i64 %word.wide, 4
%p.ql.offset = add i64 %half.ql.base, %word.offset
%p.ql.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %p.ql.offset
%p.ql = load i32, ptr addrspace(1) %p.ql.ptr, align 2
%p.ql.shifted = lshr i32 %p.ql, %ql.shift
%p.ql.codes = and i32 %p.ql.shifted, 252645135
%p.qh.offset = add i64 %half.qh.base, %word.offset
%p.qh.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %p.qh.offset
%p.qh = load i32, ptr addrspace(1) %p.qh.ptr, align 2
%p.qh.shifted = lshr i32 %p.qh, %qh.shift
%p.qh.codes = and i32 %p.qh.shifted, 50529027
%p.qh.bits = shl i32 %p.qh.codes, 4
%p.codes = or i32 %p.ql.codes, %p.qh.bits
%p.q8.offset.base = add i64 %q8.half.offset, 4
%p.q8.offset = add i64 %p.q8.offset.base, %word.offset
%p.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.block, i64 %p.q8.offset
%p.q8 = load i32, ptr addrspace(3) %p.q8.ptr, align 4
%p.dot = call i32 @recipe.dot4.su(i32 %p.codes, i32 %p.q8)
%p.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %p.q8)
%p.dot.scaled = mul i32 %scale, %p.dot
%p.sum.scaled = mul i32 %scale, %p.sum
%p.dot.wide = sext i32 %p.dot.scaled to i64
%p.dot.high = shl i64 %p.dot.wide, 32
%p.sum.wide = zext i32 %p.sum.scaled to i64
%p.ints = or i64 %p.dot.high, %p.sum.wide
ret i64 %p.ints
}
; GLIBC BEGIN
@recipe_glibc_exp2f_tab = private unnamed_addr constant [32 x i64] [i64 4607182418800017408, i64 4607140297302181236, i64 4607100335213349135, i64 4607062579818421073, i64 4607027079437701499, i64 4606993883449571754, i64 4606963042313658936, i64 4606934607594512097, i64 4606908631985796885, i64 4606885169335019979, i64 4606864274668794914, i64 4606846004218661165, i64 4606830415447468583, i64 4606817567076339586, i64 4606807519112221737, i64 4606800332876043653, i64 4606796071031487437, i64 4606794797614391156, i64 4606796578062795143, i64 4606801479247646227, i64 4606809569504174299, i64 4606820918663955941, i64 4606835598087680144, i64 4606853680698631517, i64 4606875241016906669, i64 4606900355194379847, i64 4606929101050434204, i64 4606961558108475497, i64 4606997807633245319, i64 4607037932668951391, i64 4607082018078232794, i64 4607130150581978432]
@recipe_glibc_inv_pio4 = private unnamed_addr constant [24 x i32] [i32 162, i32 41721, i32 10680707, i32 -1560706194, i32 -108827058, i32 -2089923004, i32 1850622997, i32 1313084713, i32 1142237692, i32 355073063, i32 704390999, i32 -64530479, i32 660066805, i32 1473377588, i32 -772459299, i32 -181084736, i32 886948059, i32 -574563486, i32 -1059364203, i32 -614296167, i32 1653971260, i32 -1785119677, i32 -1724103792, i32 1011060801]
@recipe_glibc_sign = private unnamed_addr constant [4 x double] [double 1.0, double -1.0, double -1.0, double 1.0]
define internal float @recipe.glibc.expf(float %x) #1 {
entry:
%bits = bitcast float %x to i32
%top = lshr i32 %bits, 20
%abstop = and i32 %top, 2047
%special = icmp uge i32 %abstop, 1067
br i1 %special, label %special.check, label %main
special.check:
%minus.inf = icmp eq i32 %bits, -8388608
br i1 %minus.inf, label %zero, label %special.nan
zero:
ret float 0.0
special.nan:
%nonfinite = icmp uge i32 %abstop, 2040
br i1 %nonfinite, label %nan, label %special.range
nan:
%doubled = fadd float %x, %x
ret float %doubled
special.range:
%over = fcmp ogt float %x, 0x40562E42E0000000
br i1 %over, label %overflow, label %under.check
overflow:
ret float 0x7FF0000000000000
under.check:
%under = fcmp olt float %x, 0xC059FE3680000000
br i1 %under, label %zero, label %main
main:
%xd = fpext float %x to double
%kd.shifted = call double @llvm.fma.f64(double 0x40471547652B82FE, double %xd, double 0x4338000000000000)
%ki = bitcast double %kd.shifted to i64
%kd = fsub double %kd.shifted, 0x4338000000000000
%neg.kd = fneg double %kd
%r = call double @llvm.fma.f64(double 0x40471547652B82FE, double %xd, double %neg.kd)
%index = and i64 %ki, 31
%tab.ptr = getelementptr inbounds [32 x i64], ptr @recipe_glibc_exp2f_tab, i64 0, i64 %index
%tab = load i64, ptr %tab.ptr, align 8
%scaled = shl i64 %ki, 47
%t = add i64 %tab, %scaled
%s = bitcast i64 %t to double
%z = call double @llvm.fma.f64(double 0x3EBC6AF84B912394, double %r, double 0x3F2EBFCE50FAC4F3)
%r2 = fmul double %r, %r
%y0 = call double @llvm.fma.f64(double 0x3F962E42FF0C52D6, double %r, double 1.0)
%y1 = call double @llvm.fma.f64(double %z, double %r2, double %y0)
%y = fmul double %y1, %s
%result = fptrunc double %y to float
ret float %result
}
define internal float @recipe.glibc.sincosf(float %y, i1 %want.cos) #1 {
entry:
%bits = bitcast float %y to i32
%top = lshr i32 %bits, 20
%abstop = and i32 %top, 2047
%x = fpext float %y to double
%small = icmp ult i32 %abstop, 1012
br i1 %small, label %small.check, label %mid.check
small.check:
%tiny = icmp ult i32 %abstop, 920
br i1 %tiny, label %tiny.exit, label %small.poly
tiny.exit:
%tiny.value = select i1 %want.cos, float 1.0, float %y
ret float %tiny.value
small.poly:
%x2.small = fmul double %x, %x
br i1 %want.cos, label %cos.poly, label %sin.poly
mid.check:
%mid = icmp ult i32 %abstop, 1071
br i1 %mid, label %mid.reduce, label %large.check
mid.reduce:
%r.mid = fmul double %x, 0x41645F306DC9C883
%r.int = fptosi double %r.mid to i32
%r.biased = add i32 %r.int, 8388608
%n.mid = ashr i32 %r.biased, 24
%n.mid.d = sitofp i32 %n.mid to double
%n.mid.neg = fneg double %n.mid.d
%xr.mid = call double @llvm.fma.f64(double %n.mid.neg, double 0x3FF921FB54442D18, double %x)
%table.mid = and i32 %n.mid, 2
%parity.mid = and i32 %n.mid, 1
%sign.mid = and i32 %n.mid, 3
br label %reduced
large.check:
%finite = icmp ult i32 %abstop, 2040
br i1 %finite, label %large.reduce, label %invalid
invalid:
%difference = fsub float %y, %y
%nan = fdiv float %difference, %difference
ret float %nan
large.reduce:
%arr.shift = lshr i32 %bits, 26
%arr.index = and i32 %arr.shift, 15
%shift.raw = lshr i32 %bits, 23
%shift = and i32 %shift.raw, 7
%mantissa.raw = and i32 %bits, 16777215
%mantissa = or i32 %mantissa.raw, 8388608
%xi = shl i32 %mantissa, %shift
%arr.index.wide = zext i32 %arr.index to i64
%arr.index.4 = add i64 %arr.index.wide, 4
%arr.index.8 = add i64 %arr.index.wide, 8
%a0.ptr = getelementptr inbounds [24 x i32], ptr @recipe_glibc_inv_pio4, i64 0, i64 %arr.index.wide
%a4.ptr = getelementptr inbounds [24 x i32], ptr @recipe_glibc_inv_pio4, i64 0, i64 %arr.index.4
%a8.ptr = getelementptr inbounds [24 x i32], ptr @recipe_glibc_inv_pio4, i64 0, i64 %arr.index.8
%a0 = load i32, ptr %a0.ptr, align 4
%a4 = load i32, ptr %a4.ptr, align 4
%a8 = load i32, ptr %a8.ptr, align 4
%res0.narrow = mul i32 %xi, %a0
%res0 = zext i32 %res0.narrow to i64
%xi.wide = zext i32 %xi to i64
%a4.wide = zext i32 %a4 to i64
%a8.wide = zext i32 %a8 to i64
%res1 = mul i64 %xi.wide, %a4.wide
%res2 = mul i64 %xi.wide, %a8.wide
%res2.high = lshr i64 %res2, 32
%res0.high = shl i64 %res0, 32
%res0.joined = or i64 %res2.high, %res0.high
%res0.sum = add i64 %res0.joined, %res1
%biased = add i64 %res0.sum, 2305843009213693952
%n.large.wide = lshr i64 %biased, 62
%n.large.shifted = shl i64 %n.large.wide, 62
%remainder = sub i64 %res0.sum, %n.large.shifted
%remainder.d = sitofp i64 %remainder to double
%xr.large = fmul double %remainder.d, 0x3C1921FB54442D18
%n.large = trunc i64 %n.large.wide to i32
%sign.bit = lshr i32 %bits, 31
%quadrant.large = add i32 %n.large, %sign.bit
%table.large = and i32 %quadrant.large, 2
%parity.large = and i32 %n.large, 1
%sign.large = and i32 %quadrant.large, 3
br label %reduced
reduced:
%xr = phi double [ %xr.mid, %mid.reduce ], [ %xr.large, %large.reduce ]
%table = phi i32 [ %table.mid, %mid.reduce ], [ %table.large, %large.reduce ]
%parity = phi i32 [ %parity.mid, %mid.reduce ], [ %parity.large, %large.reduce ]
%sign.index = phi i32 [ %sign.mid, %mid.reduce ], [ %sign.large, %large.reduce ]
%x2.reduced = fmul double %xr, %xr
%odd = icmp ne i32 %parity, 0
%use.cos = xor i1 %odd, %want.cos
%second = icmp ne i32 %table, 0
br i1 %use.cos, label %cos.poly, label %sin.signed
sin.signed:
%sign.index.wide = zext i32 %sign.index to i64
%sign.ptr = getelementptr inbounds [4 x double], ptr @recipe_glibc_sign, i64 0, i64 %sign.index.wide
%sign = load double, ptr %sign.ptr, align 8
%xs.signed = fmul double %xr, %sign
br label %sin.poly
sin.poly:
%xs = phi double [ %x, %small.poly ], [ %xs.signed, %sin.signed ]
%x2.sin = phi double [ %x2.small, %small.poly ], [ %x2.reduced, %sin.signed ]
%s1v = call double @llvm.fma.f64(double %x2.sin, double 0xBF2994EB3774CF24, double 0x3F81107605230BC4)
%x3 = fmul double %x2.sin, %xs
%x5 = fmul double %x2.sin, %x3
%s = call double @llvm.fma.f64(double %x3, double 0xBFC555545995A603, double %xs)
%sin.result = call double @llvm.fma.f64(double %s1v, double %x5, double %s)
%sin.narrow = fptrunc double %sin.result to float
ret float %sin.narrow
cos.poly:
%x2.cos = phi double [ %x2.small, %small.poly ], [ %x2.reduced, %reduced ]
%negated = phi i1 [ false, %small.poly ], [ %second, %reduced ]
%c0 = select i1 %negated, double -1.0, double 1.0
%c1 = select i1 %negated, double 0x3FDFFFFFFD0C621C, double 0xBFDFFFFFFD0C621C
%c2 = select i1 %negated, double 0xBFA55553E1068F19, double 0x3FA55553E1068F19
%c3 = select i1 %negated, double 0x3F56C087E89A359D, double 0xBF56C087E89A359D
%c4 = select i1 %negated, double 0xBEF99343027BF8C3, double 0x3EF99343027BF8C3
%x4 = fmul double %x2.cos, %x2.cos
%c2v = call double @llvm.fma.f64(double %x2.cos, double %c4, double %c3)
%x6 = fmul double %x2.cos, %x4
%c1v = call double @llvm.fma.f64(double %x2.cos, double %c1, double %c0)
%c = call double @llvm.fma.f64(double %x4, double %c2, double %c1v)
%cos.result = call double @llvm.fma.f64(double %c2v, double %x6, double %c)
%cos.narrow = fptrunc double %cos.result to float
ret float %cos.narrow
}
define internal float @recipe.glibc.sinf(float %y) #1 { entry: %result = call float @recipe.glibc.sincosf(float %y, i1 false) ret float %result }
define internal float @recipe.glibc.cosf(float %y) #1 { entry: %result = call float @recipe.glibc.sincosf(float %y, i1 true) ret float %result }

; GLIBC END
define internal float @recipe.libm.exp(float %value) #1 { entry: %result = call float @recipe.glibc.expf(float %value) ret float %result }
define internal float @recipe.libm.cos(float %value) #1 { entry: %result = call float @recipe.glibc.cosf(float %value) ret float %result }
define internal float @recipe.libm.sin(float %value) #1 { entry: %result = call float @recipe.glibc.sinf(float %value) ret float %result }




define internal float @recipe.block32.fp32(i32 %kind, ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %tile, i32 %column, i32 %pitch) #1 {
check:
%valid = icmp eq i32 %kind, 4
br i1 %valid, label %entry, label %invalid
invalid:
call void @llvm.trap()
unreachable
entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.bits = load half, ptr addrspace(1) %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%weight.codes = getelementptr i8, ptr addrspace(1) %block, i64 2
%base = mul i32 %column, 32
%zero = call float @recipe.state.from.u1(i1 false)
br label %loop
loop:
%i = phi i32 [ 0, %entry ], [ %next, %step ]
%sum = phi float [ %zero, %entry ], [ %added, %step ]
%more = icmp ult i32 %i, 32
br i1 %more, label %step, label %done
step:
%c = add i32 %base, %i
%within = and i32 %c, 15
%quad = lshr i32 %within, 2
%lane = and i32 %c, 3
%group = lshr i32 %c, 4
%row = mul i32 %quad, %pitch
%group.offset = mul i32 %group, 4
%row.group = add i32 %row, %group.offset
%slot = add i32 %row.group, %lane
%ap = getelementptr float, ptr addrspace(3) %tile, i32 %slot
%a = load float, ptr addrspace(3) %ap, align 4
%value = call float @recipe.decode(float %a)
%wp = getelementptr i8, ptr addrspace(1) %weight.codes, i32 %i
%w = load i8, ptr addrspace(1) %wp, align 1
%wi = sext i8 %w to i32
%weight = call float @recipe.state.from.s32(i32 %wi)
%product = call float @recipe.state.mul(float %weight, float %value)
%added = call float @recipe.state.add(float %sum, float %product)
%next = add i32 %i, 1
br label %loop
done:
%result = call float @recipe.state.mul(float %d, float %sum)
ret float %result
}
define internal float @recipe.block32.i16(i32 %kind, ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %activation, i32 %slice) #1 {
check:
%valid = icmp eq i32 %kind, 4
br i1 %valid, label %entry, label %invalid
invalid:
call void @llvm.trap()
unreachable
entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.bits = load half, ptr addrspace(1) %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%s = load float, ptr addrspace(3) %activation, align 4
%codes = getelementptr i8, ptr addrspace(3) %activation, i64 4
%weight.codes = getelementptr i8, ptr addrspace(1) %block, i64 2
br label %loop
loop:
%i = phi i32 [ 0, %entry ], [ %next, %step ]
%sum = phi i32 [ 0, %entry ], [ %added, %step ]
%more = icmp ult i32 %i, 32
br i1 %more, label %step, label %done
step:
%wp = getelementptr i8, ptr addrspace(1) %weight.codes, i32 %i
%w = load i8, ptr addrspace(1) %wp, align 1
%ap = getelementptr i16, ptr addrspace(3) %codes, i32 %i
%a = load i16, ptr addrspace(3) %ap, align 2
%wi = sext i8 %w to i32
%ai = sext i16 %a to i32
%product = mul i32 %wi, %ai
%added = add i32 %sum, %product
%next = add i32 %i, 1
br label %loop
done:
%integer = call float @recipe.state.from.s32(i32 %sum)
%scaled = call float @recipe.state.mul(float %d, float %integer)
%result = call float @recipe.state.mul(float %scaled, float %s)
ret float %result
}
@recipe_block32_iq4_levels = private unnamed_addr constant [16 x i8] [i8 -127, i8 -104, i8 -83, i8 -65, i8 -49, i8 -35, i8 -22, i8 -10, i8 1, i8 13, i8 25, i8 38, i8 53, i8 69, i8 89, i8 113]
declare i32 @llvm.fshr.i32(i32, i32, i32)
define internal float @recipe.q4k.exact(ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %tile, i32 %column, i32 %pitch, i32 %slice) #1 {
entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.bits = load half, ptr addrspace(1) %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%dmin.ptr = getelementptr i8, ptr addrspace(1) %block, i64 2
%dmin.bits = load half, ptr addrspace(1) %dmin.ptr, align 2
%dmin = call float @recipe.state.from.f16(half %dmin.bits)
%group = udiv i32 %slice, 2
%group.wide = zext i32 %group to i64
%half = and i32 %slice, 1
%group.low = icmp ult i32 %group, 4
%group.plus = add i32 %group, 4
%group.minus = sub i32 %group, 4
%scale.index = select i1 %group.low, i32 %group, i32 %group.plus
%other.index = select i1 %group.low, i32 %group.plus, i32 %group.minus
%scale.index.wide = zext i32 %scale.index to i64
%other.index.wide = zext i32 %other.index to i64
%scale.offset = add i64 4, %scale.index.wide
%other.offset = add i64 4, %other.index.wide
%scale.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %scale.offset
%scale.byte = load i8, ptr addrspace(1) %scale.ptr, align 1
%other.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %other.offset
%other.byte = load i8, ptr addrspace(1) %other.ptr, align 1
%scale.raw = zext i8 %scale.byte to i32
%other.raw = zext i8 %other.byte to i32
%scale.low = and i32 %scale.raw, 63
%minimum.low = and i32 %other.raw, 63
%scale.high.low = and i32 %scale.raw, 15
%minimum.high.low = lshr i32 %scale.raw, 4
%high.bits = and i32 %other.raw, 192
%high = lshr i32 %high.bits, 2
%scale.high = or i32 %scale.high.low, %high
%minimum.high.offset = add i64 4, %group.wide
%minimum.high.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %minimum.high.offset
%minimum.high.byte = load i8, ptr addrspace(1) %minimum.high.ptr, align 1
%minimum.high.raw = zext i8 %minimum.high.byte to i32
%minimum.high.bits = and i32 %minimum.high.raw, 192
%minimum.high.top = lshr i32 %minimum.high.bits, 2
%minimum.high = or i32 %minimum.high.low, %minimum.high.top
%minimum = select i1 %group.low, i32 %minimum.low, i32 %minimum.high
%scale.code = select i1 %group.low, i32 %scale.low, i32 %scale.high
%scale.value = call float @recipe.state.from.u32(i32 %scale.code)
%minimum.value = call float @recipe.state.from.u32(i32 %minimum)
%group.d = call float @recipe.state.mul(float %d, float %scale.value)
%group.dmin = call float @recipe.state.mul(float %dmin, float %minimum.value)
%pair = udiv i32 %group, 2
%pair.wide = zext i32 %pair to i64
%q4.base.part = mul i64 %pair.wide, 32
%q4.base = add i64 %q4.base.part, 16
%group.shift = and i32 %group, 1
%q4.shift = mul i32 %group.shift, 4
%half.wide = zext i32 %half to i64
%q4.half.offset = mul i64 %half.wide, 16
%q4.base.half = add i64 %q4.base, %q4.half.offset
%column.quad = mul i32 %column, 4
%xq0.row = mul i32 %pitch, 0
%xq0.slot = add i32 %xq0.row, %column.quad
%xq0.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq0.slot
%xq0 = load <4 x float>, ptr addrspace(3) %xq0.ptr, align 4
%x0.model = extractelement <4 x float> %xq0, i32 0
%x0 = call float @recipe.decode(float %x0.model)
%x1.model = extractelement <4 x float> %xq0, i32 1
%x1 = call float @recipe.decode(float %x1.model)
%x2.model = extractelement <4 x float> %xq0, i32 2
%x2 = call float @recipe.decode(float %x2.model)
%x3.model = extractelement <4 x float> %xq0, i32 3
%x3 = call float @recipe.decode(float %x3.model)
%xq1.row = mul i32 %pitch, 1
%xq1.slot = add i32 %xq1.row, %column.quad
%xq1.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq1.slot
%xq1 = load <4 x float>, ptr addrspace(3) %xq1.ptr, align 4
%x4.model = extractelement <4 x float> %xq1, i32 0
%x4 = call float @recipe.decode(float %x4.model)
%x5.model = extractelement <4 x float> %xq1, i32 1
%x5 = call float @recipe.decode(float %x5.model)
%x6.model = extractelement <4 x float> %xq1, i32 2
%x6 = call float @recipe.decode(float %x6.model)
%x7.model = extractelement <4 x float> %xq1, i32 3
%x7 = call float @recipe.decode(float %x7.model)
%xq2.row = mul i32 %pitch, 2
%xq2.slot = add i32 %xq2.row, %column.quad
%xq2.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq2.slot
%xq2 = load <4 x float>, ptr addrspace(3) %xq2.ptr, align 4
%x8.model = extractelement <4 x float> %xq2, i32 0
%x8 = call float @recipe.decode(float %x8.model)
%x9.model = extractelement <4 x float> %xq2, i32 1
%x9 = call float @recipe.decode(float %x9.model)
%x10.model = extractelement <4 x float> %xq2, i32 2
%x10 = call float @recipe.decode(float %x10.model)
%x11.model = extractelement <4 x float> %xq2, i32 3
%x11 = call float @recipe.decode(float %x11.model)
%xq3.row = mul i32 %pitch, 3
%xq3.slot = add i32 %xq3.row, %column.quad
%xq3.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq3.slot
%xq3 = load <4 x float>, ptr addrspace(3) %xq3.ptr, align 4
%x12.model = extractelement <4 x float> %xq3, i32 0
%x12 = call float @recipe.decode(float %x12.model)
%x13.model = extractelement <4 x float> %xq3, i32 1
%x13 = call float @recipe.decode(float %x13.model)
%x14.model = extractelement <4 x float> %xq3, i32 2
%x14 = call float @recipe.decode(float %x14.model)
%x15.model = extractelement <4 x float> %xq3, i32 3
%x15 = call float @recipe.decode(float %x15.model)
%qw.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %q4.base.half
%qw = load <4 x i32>, ptr addrspace(1) %qw.ptr, align 16
%qw0 = extractelement <4 x i32> %qw, i32 0
%q0.byte.shift = lshr i32 %qw0, 0
%q0.raw = and i32 %q0.byte.shift, 255
%q1.byte.shift = lshr i32 %qw0, 8
%q1.raw = and i32 %q1.byte.shift, 255
%q2.byte.shift = lshr i32 %qw0, 16
%q2.raw = and i32 %q2.byte.shift, 255
%q3.byte.shift = lshr i32 %qw0, 24
%q3.raw = and i32 %q3.byte.shift, 255
%qw1 = extractelement <4 x i32> %qw, i32 1
%q4.byte.shift = lshr i32 %qw1, 0
%q4.raw = and i32 %q4.byte.shift, 255
%q5.byte.shift = lshr i32 %qw1, 8
%q5.raw = and i32 %q5.byte.shift, 255
%q6.byte.shift = lshr i32 %qw1, 16
%q6.raw = and i32 %q6.byte.shift, 255
%q7.byte.shift = lshr i32 %qw1, 24
%q7.raw = and i32 %q7.byte.shift, 255
%qw2 = extractelement <4 x i32> %qw, i32 2
%q8.byte.shift = lshr i32 %qw2, 0
%q8.raw = and i32 %q8.byte.shift, 255
%q9.byte.shift = lshr i32 %qw2, 8
%q9.raw = and i32 %q9.byte.shift, 255
%q10.byte.shift = lshr i32 %qw2, 16
%q10.raw = and i32 %q10.byte.shift, 255
%q11.byte.shift = lshr i32 %qw2, 24
%q11.raw = and i32 %q11.byte.shift, 255
%qw3 = extractelement <4 x i32> %qw, i32 3
%q12.byte.shift = lshr i32 %qw3, 0
%q12.raw = and i32 %q12.byte.shift, 255
%q13.byte.shift = lshr i32 %qw3, 8
%q13.raw = and i32 %q13.byte.shift, 255
%q14.byte.shift = lshr i32 %qw3, 16
%q14.raw = and i32 %q14.byte.shift, 255
%q15.byte.shift = lshr i32 %qw3, 24
%q15.raw = and i32 %q15.byte.shift, 255
%acc0.0 = call float @recipe.state.from.u1(i1 false)
%xsum0.0 = call float @recipe.state.from.u1(i1 false)
%acc1.0 = call float @recipe.state.from.u1(i1 false)
%xsum1.0 = call float @recipe.state.from.u1(i1 false)
%acc2.0 = call float @recipe.state.from.u1(i1 false)
%xsum2.0 = call float @recipe.state.from.u1(i1 false)
%acc3.0 = call float @recipe.state.from.u1(i1 false)
%xsum3.0 = call float @recipe.state.from.u1(i1 false)
%q0.shifted = lshr i32 %q0.raw, %q4.shift
%code0 = and i32 %q0.shifted, 15
%code0.state = call float @recipe.state.from.s32(i32 %code0)
%acc0.1 = call float @recipe.state.madd(float %acc0.0, float %code0.state, float %x0)
%xsum0.1 = call float @recipe.state.add(float %xsum0.0, float %x0)
%q1.shifted = lshr i32 %q1.raw, %q4.shift
%code1 = and i32 %q1.shifted, 15
%code1.state = call float @recipe.state.from.s32(i32 %code1)
%acc1.1 = call float @recipe.state.madd(float %acc1.0, float %code1.state, float %x1)
%xsum1.1 = call float @recipe.state.add(float %xsum1.0, float %x1)
%q2.shifted = lshr i32 %q2.raw, %q4.shift
%code2 = and i32 %q2.shifted, 15
%code2.state = call float @recipe.state.from.s32(i32 %code2)
%acc2.1 = call float @recipe.state.madd(float %acc2.0, float %code2.state, float %x2)
%xsum2.1 = call float @recipe.state.add(float %xsum2.0, float %x2)
%q3.shifted = lshr i32 %q3.raw, %q4.shift
%code3 = and i32 %q3.shifted, 15
%code3.state = call float @recipe.state.from.s32(i32 %code3)
%acc3.1 = call float @recipe.state.madd(float %acc3.0, float %code3.state, float %x3)
%xsum3.1 = call float @recipe.state.add(float %xsum3.0, float %x3)
%q4.shifted = lshr i32 %q4.raw, %q4.shift
%code4 = and i32 %q4.shifted, 15
%code4.state = call float @recipe.state.from.s32(i32 %code4)
%acc0.2 = call float @recipe.state.madd(float %acc0.1, float %code4.state, float %x4)
%xsum0.2 = call float @recipe.state.add(float %xsum0.1, float %x4)
%q5.shifted = lshr i32 %q5.raw, %q4.shift
%code5 = and i32 %q5.shifted, 15
%code5.state = call float @recipe.state.from.s32(i32 %code5)
%acc1.2 = call float @recipe.state.madd(float %acc1.1, float %code5.state, float %x5)
%xsum1.2 = call float @recipe.state.add(float %xsum1.1, float %x5)
%q6.shifted = lshr i32 %q6.raw, %q4.shift
%code6 = and i32 %q6.shifted, 15
%code6.state = call float @recipe.state.from.s32(i32 %code6)
%acc2.2 = call float @recipe.state.madd(float %acc2.1, float %code6.state, float %x6)
%xsum2.2 = call float @recipe.state.add(float %xsum2.1, float %x6)
%q7.shifted = lshr i32 %q7.raw, %q4.shift
%code7 = and i32 %q7.shifted, 15
%code7.state = call float @recipe.state.from.s32(i32 %code7)
%acc3.2 = call float @recipe.state.madd(float %acc3.1, float %code7.state, float %x7)
%xsum3.2 = call float @recipe.state.add(float %xsum3.1, float %x7)
%q8.shifted = lshr i32 %q8.raw, %q4.shift
%code8 = and i32 %q8.shifted, 15
%code8.state = call float @recipe.state.from.s32(i32 %code8)
%acc0.3 = call float @recipe.state.madd(float %acc0.2, float %code8.state, float %x8)
%xsum0.3 = call float @recipe.state.add(float %xsum0.2, float %x8)
%q9.shifted = lshr i32 %q9.raw, %q4.shift
%code9 = and i32 %q9.shifted, 15
%code9.state = call float @recipe.state.from.s32(i32 %code9)
%acc1.3 = call float @recipe.state.madd(float %acc1.2, float %code9.state, float %x9)
%xsum1.3 = call float @recipe.state.add(float %xsum1.2, float %x9)
%q10.shifted = lshr i32 %q10.raw, %q4.shift
%code10 = and i32 %q10.shifted, 15
%code10.state = call float @recipe.state.from.s32(i32 %code10)
%acc2.3 = call float @recipe.state.madd(float %acc2.2, float %code10.state, float %x10)
%xsum2.3 = call float @recipe.state.add(float %xsum2.2, float %x10)
%q11.shifted = lshr i32 %q11.raw, %q4.shift
%code11 = and i32 %q11.shifted, 15
%code11.state = call float @recipe.state.from.s32(i32 %code11)
%acc3.3 = call float @recipe.state.madd(float %acc3.2, float %code11.state, float %x11)
%xsum3.3 = call float @recipe.state.add(float %xsum3.2, float %x11)
%q12.shifted = lshr i32 %q12.raw, %q4.shift
%code12 = and i32 %q12.shifted, 15
%code12.state = call float @recipe.state.from.s32(i32 %code12)
%acc0.4 = call float @recipe.state.madd(float %acc0.3, float %code12.state, float %x12)
%xsum0.4 = call float @recipe.state.add(float %xsum0.3, float %x12)
%q13.shifted = lshr i32 %q13.raw, %q4.shift
%code13 = and i32 %q13.shifted, 15
%code13.state = call float @recipe.state.from.s32(i32 %code13)
%acc1.4 = call float @recipe.state.madd(float %acc1.3, float %code13.state, float %x13)
%xsum1.4 = call float @recipe.state.add(float %xsum1.3, float %x13)
%q14.shifted = lshr i32 %q14.raw, %q4.shift
%code14 = and i32 %q14.shifted, 15
%code14.state = call float @recipe.state.from.s32(i32 %code14)
%acc2.4 = call float @recipe.state.madd(float %acc2.3, float %code14.state, float %x14)
%xsum2.4 = call float @recipe.state.add(float %xsum2.3, float %x14)
%q15.shifted = lshr i32 %q15.raw, %q4.shift
%code15 = and i32 %q15.shifted, 15
%code15.state = call float @recipe.state.from.s32(i32 %code15)
%acc3.4 = call float @recipe.state.madd(float %acc3.3, float %code15.state, float %x15)
%xsum3.4 = call float @recipe.state.add(float %xsum3.3, float %x15)
%acc01 = call float @recipe.state.add(float %acc0.4, float %acc1.4)
%acc23 = call float @recipe.state.add(float %acc2.4, float %acc3.4)
%acc16 = call float @recipe.state.add(float %acc01, float %acc23)
%xsum01 = call float @recipe.state.add(float %xsum0.4, float %xsum1.4)
%xsum23 = call float @recipe.state.add(float %xsum2.4, float %xsum3.4)
%xsum16 = call float @recipe.state.add(float %xsum01, float %xsum23)
%dot.scaled = call float @recipe.state.mul(float %group.d, float %acc16)
%minimum.scaled = call float @recipe.state.mul(float %group.dmin, float %xsum16)
%result = call float @recipe.state.sub(float %dot.scaled, float %minimum.scaled)
ret float %result
}
define internal float @recipe.q6k.exact(ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %tile, i32 %column, i32 %pitch, i32 %slice) #1 {
entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.ptr = getelementptr i8, ptr addrspace(1) %block, i64 208
%d.bits = load half, ptr addrspace(1) %d.ptr, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%chunk = udiv i32 %slice, 8
%group = udiv i32 %slice, 2
%local = urem i32 %group, 4
%half = and i32 %slice, 1
%chunk.wide = zext i32 %chunk to i64
%half.wide = zext i32 %half to i64
%low.group = and i32 %local, 1
%low.group.wide = zext i32 %low.group to i64
%ql.extra = mul i64 %low.group.wide, 32
%ql.base.part = mul i64 %chunk.wide, 64
%ql.base = add i64 %ql.base.part, %ql.extra
%qh.base.part = mul i64 %chunk.wide, 32
%qh.base = add i64 %qh.base.part, 128
%ql.shift.group = udiv i32 %local, 2
%ql.shift = mul i32 %ql.shift.group, 4
%qh.shift = mul i32 %local, 2
%scale.offset = add i32 %slice, 192
%scale.offset.wide = zext i32 %scale.offset to i64
%scale.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %scale.offset.wide
%scale.byte = load i8, ptr addrspace(1) %scale.ptr, align 1
%scale = sext i8 %scale.byte to i32
%scale.state = call float @recipe.state.from.s32(i32 %scale)
%half.offset = mul i64 %half.wide, 16
%half.ql.base = add i64 %ql.base, %half.offset
%half.qh.base = add i64 %qh.base, %half.offset
%column.quad = mul i32 %column, 4
%xq0.row = mul i32 %pitch, 0
%xq0.slot = add i32 %xq0.row, %column.quad
%xq0.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq0.slot
%xq0 = load <4 x float>, ptr addrspace(3) %xq0.ptr, align 4
%x0.model = extractelement <4 x float> %xq0, i32 0
%x0 = call float @recipe.decode(float %x0.model)
%x1.model = extractelement <4 x float> %xq0, i32 1
%x1 = call float @recipe.decode(float %x1.model)
%x2.model = extractelement <4 x float> %xq0, i32 2
%x2 = call float @recipe.decode(float %x2.model)
%x3.model = extractelement <4 x float> %xq0, i32 3
%x3 = call float @recipe.decode(float %x3.model)
%xq1.row = mul i32 %pitch, 1
%xq1.slot = add i32 %xq1.row, %column.quad
%xq1.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq1.slot
%xq1 = load <4 x float>, ptr addrspace(3) %xq1.ptr, align 4
%x4.model = extractelement <4 x float> %xq1, i32 0
%x4 = call float @recipe.decode(float %x4.model)
%x5.model = extractelement <4 x float> %xq1, i32 1
%x5 = call float @recipe.decode(float %x5.model)
%x6.model = extractelement <4 x float> %xq1, i32 2
%x6 = call float @recipe.decode(float %x6.model)
%x7.model = extractelement <4 x float> %xq1, i32 3
%x7 = call float @recipe.decode(float %x7.model)
%xq2.row = mul i32 %pitch, 2
%xq2.slot = add i32 %xq2.row, %column.quad
%xq2.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq2.slot
%xq2 = load <4 x float>, ptr addrspace(3) %xq2.ptr, align 4
%x8.model = extractelement <4 x float> %xq2, i32 0
%x8 = call float @recipe.decode(float %x8.model)
%x9.model = extractelement <4 x float> %xq2, i32 1
%x9 = call float @recipe.decode(float %x9.model)
%x10.model = extractelement <4 x float> %xq2, i32 2
%x10 = call float @recipe.decode(float %x10.model)
%x11.model = extractelement <4 x float> %xq2, i32 3
%x11 = call float @recipe.decode(float %x11.model)
%xq3.row = mul i32 %pitch, 3
%xq3.slot = add i32 %xq3.row, %column.quad
%xq3.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq3.slot
%xq3 = load <4 x float>, ptr addrspace(3) %xq3.ptr, align 4
%x12.model = extractelement <4 x float> %xq3, i32 0
%x12 = call float @recipe.decode(float %x12.model)
%x13.model = extractelement <4 x float> %xq3, i32 1
%x13 = call float @recipe.decode(float %x13.model)
%x14.model = extractelement <4 x float> %xq3, i32 2
%x14 = call float @recipe.decode(float %x14.model)
%x15.model = extractelement <4 x float> %xq3, i32 3
%x15 = call float @recipe.decode(float %x15.model)
%qlw.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %half.ql.base
%qlw.addr = ptrtoint ptr addrspace(1) %qlw.ptr to i64
%qlw.low = and i64 %qlw.addr, 15
%qlw.line.addr = sub i64 %qlw.addr, %qlw.low
%qlw.line = inttoptr i64 %qlw.line.addr to ptr addrspace(1)
%qlw.lo = load <4 x i32>, ptr addrspace(1) %qlw.line, align 16
%qlw.next = getelementptr i8, ptr addrspace(1) %qlw.line, i64 16
%qlw.hi = load <4 x i32>, ptr addrspace(1) %qlw.next, align 16
%qlw.q = lshr i64 %qlw.low, 2
%qlw.q32 = trunc i64 %qlw.q to i32
%qlw.r64 = and i64 %qlw.low, 3
%qlw.r32 = trunc i64 %qlw.r64 to i32
%qlw.r = shl i32 %qlw.r32, 3
%qlin0 = extractelement <4 x i32> %qlw.lo, i32 0
%qlin1 = extractelement <4 x i32> %qlw.lo, i32 1
%qlin2 = extractelement <4 x i32> %qlw.lo, i32 2
%qlin3 = extractelement <4 x i32> %qlw.lo, i32 3
%qlin4 = extractelement <4 x i32> %qlw.hi, i32 0
%qlin5 = extractelement <4 x i32> %qlw.hi, i32 1
%qlin6 = extractelement <4 x i32> %qlw.hi, i32 2
%qlin7 = extractelement <4 x i32> %qlw.hi, i32 3
%qlw.is0 = icmp eq i32 %qlw.q32, 0
%qlw.is1 = icmp eq i32 %qlw.q32, 1
%qlw.is2 = icmp eq i32 %qlw.q32, 2
%qlw.is3 = icmp eq i32 %qlw.q32, 3
%qlw0.a.23 = select i1 %qlw.is2, i32 %qlin2, i32 %qlin3
%qlw0.a.123 = select i1 %qlw.is1, i32 %qlin1, i32 %qlw0.a.23
%qlw0.a = select i1 %qlw.is0, i32 %qlin0, i32 %qlw0.a.123
%qlw0.b.23 = select i1 %qlw.is2, i32 %qlin3, i32 %qlin4
%qlw0.b.123 = select i1 %qlw.is1, i32 %qlin2, i32 %qlw0.b.23
%qlw0.b = select i1 %qlw.is0, i32 %qlin1, i32 %qlw0.b.123
%qlw0 = call i32 @llvm.fshr.i32(i32 %qlw0.b, i32 %qlw0.a, i32 %qlw.r)
%qlw1.a.23 = select i1 %qlw.is2, i32 %qlin3, i32 %qlin4
%qlw1.a.123 = select i1 %qlw.is1, i32 %qlin2, i32 %qlw1.a.23
%qlw1.a = select i1 %qlw.is0, i32 %qlin1, i32 %qlw1.a.123
%qlw1.b.23 = select i1 %qlw.is2, i32 %qlin4, i32 %qlin5
%qlw1.b.123 = select i1 %qlw.is1, i32 %qlin3, i32 %qlw1.b.23
%qlw1.b = select i1 %qlw.is0, i32 %qlin2, i32 %qlw1.b.123
%qlw1 = call i32 @llvm.fshr.i32(i32 %qlw1.b, i32 %qlw1.a, i32 %qlw.r)
%qlw2.a.23 = select i1 %qlw.is2, i32 %qlin4, i32 %qlin5
%qlw2.a.123 = select i1 %qlw.is1, i32 %qlin3, i32 %qlw2.a.23
%qlw2.a = select i1 %qlw.is0, i32 %qlin2, i32 %qlw2.a.123
%qlw2.b.23 = select i1 %qlw.is2, i32 %qlin5, i32 %qlin6
%qlw2.b.123 = select i1 %qlw.is1, i32 %qlin4, i32 %qlw2.b.23
%qlw2.b = select i1 %qlw.is0, i32 %qlin3, i32 %qlw2.b.123
%qlw2 = call i32 @llvm.fshr.i32(i32 %qlw2.b, i32 %qlw2.a, i32 %qlw.r)
%qlw3.a.23 = select i1 %qlw.is2, i32 %qlin5, i32 %qlin6
%qlw3.a.123 = select i1 %qlw.is1, i32 %qlin4, i32 %qlw3.a.23
%qlw3.a = select i1 %qlw.is0, i32 %qlin3, i32 %qlw3.a.123
%qlw3.b.23 = select i1 %qlw.is2, i32 %qlin6, i32 %qlin7
%qlw3.b.123 = select i1 %qlw.is1, i32 %qlin5, i32 %qlw3.b.23
%qlw3.b = select i1 %qlw.is0, i32 %qlin4, i32 %qlw3.b.123
%qlw3 = call i32 @llvm.fshr.i32(i32 %qlw3.b, i32 %qlw3.a, i32 %qlw.r)
%ql0.byte.shift = lshr i32 %qlw0, 0
%ql0.raw = and i32 %ql0.byte.shift, 255
%ql1.byte.shift = lshr i32 %qlw0, 8
%ql1.raw = and i32 %ql1.byte.shift, 255
%ql2.byte.shift = lshr i32 %qlw0, 16
%ql2.raw = and i32 %ql2.byte.shift, 255
%ql3.byte.shift = lshr i32 %qlw0, 24
%ql3.raw = and i32 %ql3.byte.shift, 255
%ql4.byte.shift = lshr i32 %qlw1, 0
%ql4.raw = and i32 %ql4.byte.shift, 255
%ql5.byte.shift = lshr i32 %qlw1, 8
%ql5.raw = and i32 %ql5.byte.shift, 255
%ql6.byte.shift = lshr i32 %qlw1, 16
%ql6.raw = and i32 %ql6.byte.shift, 255
%ql7.byte.shift = lshr i32 %qlw1, 24
%ql7.raw = and i32 %ql7.byte.shift, 255
%ql8.byte.shift = lshr i32 %qlw2, 0
%ql8.raw = and i32 %ql8.byte.shift, 255
%ql9.byte.shift = lshr i32 %qlw2, 8
%ql9.raw = and i32 %ql9.byte.shift, 255
%ql10.byte.shift = lshr i32 %qlw2, 16
%ql10.raw = and i32 %ql10.byte.shift, 255
%ql11.byte.shift = lshr i32 %qlw2, 24
%ql11.raw = and i32 %ql11.byte.shift, 255
%ql12.byte.shift = lshr i32 %qlw3, 0
%ql12.raw = and i32 %ql12.byte.shift, 255
%ql13.byte.shift = lshr i32 %qlw3, 8
%ql13.raw = and i32 %ql13.byte.shift, 255
%ql14.byte.shift = lshr i32 %qlw3, 16
%ql14.raw = and i32 %ql14.byte.shift, 255
%ql15.byte.shift = lshr i32 %qlw3, 24
%ql15.raw = and i32 %ql15.byte.shift, 255
%qhw.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %half.qh.base
%qhw.addr = ptrtoint ptr addrspace(1) %qhw.ptr to i64
%qhw.low = and i64 %qhw.addr, 15
%qhw.line.addr = sub i64 %qhw.addr, %qhw.low
%qhw.line = inttoptr i64 %qhw.line.addr to ptr addrspace(1)
%qhw.lo = load <4 x i32>, ptr addrspace(1) %qhw.line, align 16
%qhw.next = getelementptr i8, ptr addrspace(1) %qhw.line, i64 16
%qhw.hi = load <4 x i32>, ptr addrspace(1) %qhw.next, align 16
%qhw.q = lshr i64 %qhw.low, 2
%qhw.q32 = trunc i64 %qhw.q to i32
%qhw.r64 = and i64 %qhw.low, 3
%qhw.r32 = trunc i64 %qhw.r64 to i32
%qhw.r = shl i32 %qhw.r32, 3
%qhin0 = extractelement <4 x i32> %qhw.lo, i32 0
%qhin1 = extractelement <4 x i32> %qhw.lo, i32 1
%qhin2 = extractelement <4 x i32> %qhw.lo, i32 2
%qhin3 = extractelement <4 x i32> %qhw.lo, i32 3
%qhin4 = extractelement <4 x i32> %qhw.hi, i32 0
%qhin5 = extractelement <4 x i32> %qhw.hi, i32 1
%qhin6 = extractelement <4 x i32> %qhw.hi, i32 2
%qhin7 = extractelement <4 x i32> %qhw.hi, i32 3
%qhw.is0 = icmp eq i32 %qhw.q32, 0
%qhw.is1 = icmp eq i32 %qhw.q32, 1
%qhw.is2 = icmp eq i32 %qhw.q32, 2
%qhw.is3 = icmp eq i32 %qhw.q32, 3
%qhw0.a.23 = select i1 %qhw.is2, i32 %qhin2, i32 %qhin3
%qhw0.a.123 = select i1 %qhw.is1, i32 %qhin1, i32 %qhw0.a.23
%qhw0.a = select i1 %qhw.is0, i32 %qhin0, i32 %qhw0.a.123
%qhw0.b.23 = select i1 %qhw.is2, i32 %qhin3, i32 %qhin4
%qhw0.b.123 = select i1 %qhw.is1, i32 %qhin2, i32 %qhw0.b.23
%qhw0.b = select i1 %qhw.is0, i32 %qhin1, i32 %qhw0.b.123
%qhw0 = call i32 @llvm.fshr.i32(i32 %qhw0.b, i32 %qhw0.a, i32 %qhw.r)
%qhw1.a.23 = select i1 %qhw.is2, i32 %qhin3, i32 %qhin4
%qhw1.a.123 = select i1 %qhw.is1, i32 %qhin2, i32 %qhw1.a.23
%qhw1.a = select i1 %qhw.is0, i32 %qhin1, i32 %qhw1.a.123
%qhw1.b.23 = select i1 %qhw.is2, i32 %qhin4, i32 %qhin5
%qhw1.b.123 = select i1 %qhw.is1, i32 %qhin3, i32 %qhw1.b.23
%qhw1.b = select i1 %qhw.is0, i32 %qhin2, i32 %qhw1.b.123
%qhw1 = call i32 @llvm.fshr.i32(i32 %qhw1.b, i32 %qhw1.a, i32 %qhw.r)
%qhw2.a.23 = select i1 %qhw.is2, i32 %qhin4, i32 %qhin5
%qhw2.a.123 = select i1 %qhw.is1, i32 %qhin3, i32 %qhw2.a.23
%qhw2.a = select i1 %qhw.is0, i32 %qhin2, i32 %qhw2.a.123
%qhw2.b.23 = select i1 %qhw.is2, i32 %qhin5, i32 %qhin6
%qhw2.b.123 = select i1 %qhw.is1, i32 %qhin4, i32 %qhw2.b.23
%qhw2.b = select i1 %qhw.is0, i32 %qhin3, i32 %qhw2.b.123
%qhw2 = call i32 @llvm.fshr.i32(i32 %qhw2.b, i32 %qhw2.a, i32 %qhw.r)
%qhw3.a.23 = select i1 %qhw.is2, i32 %qhin5, i32 %qhin6
%qhw3.a.123 = select i1 %qhw.is1, i32 %qhin4, i32 %qhw3.a.23
%qhw3.a = select i1 %qhw.is0, i32 %qhin3, i32 %qhw3.a.123
%qhw3.b.23 = select i1 %qhw.is2, i32 %qhin6, i32 %qhin7
%qhw3.b.123 = select i1 %qhw.is1, i32 %qhin5, i32 %qhw3.b.23
%qhw3.b = select i1 %qhw.is0, i32 %qhin4, i32 %qhw3.b.123
%qhw3 = call i32 @llvm.fshr.i32(i32 %qhw3.b, i32 %qhw3.a, i32 %qhw.r)
%qh0.byte.shift = lshr i32 %qhw0, 0
%qh0.raw = and i32 %qh0.byte.shift, 255
%qh1.byte.shift = lshr i32 %qhw0, 8
%qh1.raw = and i32 %qh1.byte.shift, 255
%qh2.byte.shift = lshr i32 %qhw0, 16
%qh2.raw = and i32 %qh2.byte.shift, 255
%qh3.byte.shift = lshr i32 %qhw0, 24
%qh3.raw = and i32 %qh3.byte.shift, 255
%qh4.byte.shift = lshr i32 %qhw1, 0
%qh4.raw = and i32 %qh4.byte.shift, 255
%qh5.byte.shift = lshr i32 %qhw1, 8
%qh5.raw = and i32 %qh5.byte.shift, 255
%qh6.byte.shift = lshr i32 %qhw1, 16
%qh6.raw = and i32 %qh6.byte.shift, 255
%qh7.byte.shift = lshr i32 %qhw1, 24
%qh7.raw = and i32 %qh7.byte.shift, 255
%qh8.byte.shift = lshr i32 %qhw2, 0
%qh8.raw = and i32 %qh8.byte.shift, 255
%qh9.byte.shift = lshr i32 %qhw2, 8
%qh9.raw = and i32 %qh9.byte.shift, 255
%qh10.byte.shift = lshr i32 %qhw2, 16
%qh10.raw = and i32 %qh10.byte.shift, 255
%qh11.byte.shift = lshr i32 %qhw2, 24
%qh11.raw = and i32 %qh11.byte.shift, 255
%qh12.byte.shift = lshr i32 %qhw3, 0
%qh12.raw = and i32 %qh12.byte.shift, 255
%qh13.byte.shift = lshr i32 %qhw3, 8
%qh13.raw = and i32 %qh13.byte.shift, 255
%qh14.byte.shift = lshr i32 %qhw3, 16
%qh14.raw = and i32 %qh14.byte.shift, 255
%qh15.byte.shift = lshr i32 %qhw3, 24
%qh15.raw = and i32 %qh15.byte.shift, 255
%acc0.0 = call float @recipe.state.from.u1(i1 false)
%xsum0.0 = call float @recipe.state.from.u1(i1 false)
%acc1.0 = call float @recipe.state.from.u1(i1 false)
%xsum1.0 = call float @recipe.state.from.u1(i1 false)
%acc2.0 = call float @recipe.state.from.u1(i1 false)
%xsum2.0 = call float @recipe.state.from.u1(i1 false)
%acc3.0 = call float @recipe.state.from.u1(i1 false)
%xsum3.0 = call float @recipe.state.from.u1(i1 false)
%ql0.shifted = lshr i32 %ql0.raw, %ql.shift
%ql0.code = and i32 %ql0.shifted, 15
%qh0.shifted = lshr i32 %qh0.raw, %qh.shift
%qh0.code = and i32 %qh0.shifted, 3
%qh0.bits = shl i32 %qh0.code, 4
%q0.joined = or i32 %ql0.code, %qh0.bits
%code0 = sub i32 %q0.joined, 32
%code0.state = call float @recipe.state.from.s32(i32 %code0)
%acc0.1 = call float @recipe.state.madd(float %acc0.0, float %code0.state, float %x0)
%xsum0.1 = call float @recipe.state.add(float %xsum0.0, float %x0)
%ql1.shifted = lshr i32 %ql1.raw, %ql.shift
%ql1.code = and i32 %ql1.shifted, 15
%qh1.shifted = lshr i32 %qh1.raw, %qh.shift
%qh1.code = and i32 %qh1.shifted, 3
%qh1.bits = shl i32 %qh1.code, 4
%q1.joined = or i32 %ql1.code, %qh1.bits
%code1 = sub i32 %q1.joined, 32
%code1.state = call float @recipe.state.from.s32(i32 %code1)
%acc1.1 = call float @recipe.state.madd(float %acc1.0, float %code1.state, float %x1)
%xsum1.1 = call float @recipe.state.add(float %xsum1.0, float %x1)
%ql2.shifted = lshr i32 %ql2.raw, %ql.shift
%ql2.code = and i32 %ql2.shifted, 15
%qh2.shifted = lshr i32 %qh2.raw, %qh.shift
%qh2.code = and i32 %qh2.shifted, 3
%qh2.bits = shl i32 %qh2.code, 4
%q2.joined = or i32 %ql2.code, %qh2.bits
%code2 = sub i32 %q2.joined, 32
%code2.state = call float @recipe.state.from.s32(i32 %code2)
%acc2.1 = call float @recipe.state.madd(float %acc2.0, float %code2.state, float %x2)
%xsum2.1 = call float @recipe.state.add(float %xsum2.0, float %x2)
%ql3.shifted = lshr i32 %ql3.raw, %ql.shift
%ql3.code = and i32 %ql3.shifted, 15
%qh3.shifted = lshr i32 %qh3.raw, %qh.shift
%qh3.code = and i32 %qh3.shifted, 3
%qh3.bits = shl i32 %qh3.code, 4
%q3.joined = or i32 %ql3.code, %qh3.bits
%code3 = sub i32 %q3.joined, 32
%code3.state = call float @recipe.state.from.s32(i32 %code3)
%acc3.1 = call float @recipe.state.madd(float %acc3.0, float %code3.state, float %x3)
%xsum3.1 = call float @recipe.state.add(float %xsum3.0, float %x3)
%ql4.shifted = lshr i32 %ql4.raw, %ql.shift
%ql4.code = and i32 %ql4.shifted, 15
%qh4.shifted = lshr i32 %qh4.raw, %qh.shift
%qh4.code = and i32 %qh4.shifted, 3
%qh4.bits = shl i32 %qh4.code, 4
%q4.joined = or i32 %ql4.code, %qh4.bits
%code4 = sub i32 %q4.joined, 32
%code4.state = call float @recipe.state.from.s32(i32 %code4)
%acc0.2 = call float @recipe.state.madd(float %acc0.1, float %code4.state, float %x4)
%xsum0.2 = call float @recipe.state.add(float %xsum0.1, float %x4)
%ql5.shifted = lshr i32 %ql5.raw, %ql.shift
%ql5.code = and i32 %ql5.shifted, 15
%qh5.shifted = lshr i32 %qh5.raw, %qh.shift
%qh5.code = and i32 %qh5.shifted, 3
%qh5.bits = shl i32 %qh5.code, 4
%q5.joined = or i32 %ql5.code, %qh5.bits
%code5 = sub i32 %q5.joined, 32
%code5.state = call float @recipe.state.from.s32(i32 %code5)
%acc1.2 = call float @recipe.state.madd(float %acc1.1, float %code5.state, float %x5)
%xsum1.2 = call float @recipe.state.add(float %xsum1.1, float %x5)
%ql6.shifted = lshr i32 %ql6.raw, %ql.shift
%ql6.code = and i32 %ql6.shifted, 15
%qh6.shifted = lshr i32 %qh6.raw, %qh.shift
%qh6.code = and i32 %qh6.shifted, 3
%qh6.bits = shl i32 %qh6.code, 4
%q6.joined = or i32 %ql6.code, %qh6.bits
%code6 = sub i32 %q6.joined, 32
%code6.state = call float @recipe.state.from.s32(i32 %code6)
%acc2.2 = call float @recipe.state.madd(float %acc2.1, float %code6.state, float %x6)
%xsum2.2 = call float @recipe.state.add(float %xsum2.1, float %x6)
%ql7.shifted = lshr i32 %ql7.raw, %ql.shift
%ql7.code = and i32 %ql7.shifted, 15
%qh7.shifted = lshr i32 %qh7.raw, %qh.shift
%qh7.code = and i32 %qh7.shifted, 3
%qh7.bits = shl i32 %qh7.code, 4
%q7.joined = or i32 %ql7.code, %qh7.bits
%code7 = sub i32 %q7.joined, 32
%code7.state = call float @recipe.state.from.s32(i32 %code7)
%acc3.2 = call float @recipe.state.madd(float %acc3.1, float %code7.state, float %x7)
%xsum3.2 = call float @recipe.state.add(float %xsum3.1, float %x7)
%ql8.shifted = lshr i32 %ql8.raw, %ql.shift
%ql8.code = and i32 %ql8.shifted, 15
%qh8.shifted = lshr i32 %qh8.raw, %qh.shift
%qh8.code = and i32 %qh8.shifted, 3
%qh8.bits = shl i32 %qh8.code, 4
%q8.joined = or i32 %ql8.code, %qh8.bits
%code8 = sub i32 %q8.joined, 32
%code8.state = call float @recipe.state.from.s32(i32 %code8)
%acc0.3 = call float @recipe.state.madd(float %acc0.2, float %code8.state, float %x8)
%xsum0.3 = call float @recipe.state.add(float %xsum0.2, float %x8)
%ql9.shifted = lshr i32 %ql9.raw, %ql.shift
%ql9.code = and i32 %ql9.shifted, 15
%qh9.shifted = lshr i32 %qh9.raw, %qh.shift
%qh9.code = and i32 %qh9.shifted, 3
%qh9.bits = shl i32 %qh9.code, 4
%q9.joined = or i32 %ql9.code, %qh9.bits
%code9 = sub i32 %q9.joined, 32
%code9.state = call float @recipe.state.from.s32(i32 %code9)
%acc1.3 = call float @recipe.state.madd(float %acc1.2, float %code9.state, float %x9)
%xsum1.3 = call float @recipe.state.add(float %xsum1.2, float %x9)
%ql10.shifted = lshr i32 %ql10.raw, %ql.shift
%ql10.code = and i32 %ql10.shifted, 15
%qh10.shifted = lshr i32 %qh10.raw, %qh.shift
%qh10.code = and i32 %qh10.shifted, 3
%qh10.bits = shl i32 %qh10.code, 4
%q10.joined = or i32 %ql10.code, %qh10.bits
%code10 = sub i32 %q10.joined, 32
%code10.state = call float @recipe.state.from.s32(i32 %code10)
%acc2.3 = call float @recipe.state.madd(float %acc2.2, float %code10.state, float %x10)
%xsum2.3 = call float @recipe.state.add(float %xsum2.2, float %x10)
%ql11.shifted = lshr i32 %ql11.raw, %ql.shift
%ql11.code = and i32 %ql11.shifted, 15
%qh11.shifted = lshr i32 %qh11.raw, %qh.shift
%qh11.code = and i32 %qh11.shifted, 3
%qh11.bits = shl i32 %qh11.code, 4
%q11.joined = or i32 %ql11.code, %qh11.bits
%code11 = sub i32 %q11.joined, 32
%code11.state = call float @recipe.state.from.s32(i32 %code11)
%acc3.3 = call float @recipe.state.madd(float %acc3.2, float %code11.state, float %x11)
%xsum3.3 = call float @recipe.state.add(float %xsum3.2, float %x11)
%ql12.shifted = lshr i32 %ql12.raw, %ql.shift
%ql12.code = and i32 %ql12.shifted, 15
%qh12.shifted = lshr i32 %qh12.raw, %qh.shift
%qh12.code = and i32 %qh12.shifted, 3
%qh12.bits = shl i32 %qh12.code, 4
%q12.joined = or i32 %ql12.code, %qh12.bits
%code12 = sub i32 %q12.joined, 32
%code12.state = call float @recipe.state.from.s32(i32 %code12)
%acc0.4 = call float @recipe.state.madd(float %acc0.3, float %code12.state, float %x12)
%xsum0.4 = call float @recipe.state.add(float %xsum0.3, float %x12)
%ql13.shifted = lshr i32 %ql13.raw, %ql.shift
%ql13.code = and i32 %ql13.shifted, 15
%qh13.shifted = lshr i32 %qh13.raw, %qh.shift
%qh13.code = and i32 %qh13.shifted, 3
%qh13.bits = shl i32 %qh13.code, 4
%q13.joined = or i32 %ql13.code, %qh13.bits
%code13 = sub i32 %q13.joined, 32
%code13.state = call float @recipe.state.from.s32(i32 %code13)
%acc1.4 = call float @recipe.state.madd(float %acc1.3, float %code13.state, float %x13)
%xsum1.4 = call float @recipe.state.add(float %xsum1.3, float %x13)
%ql14.shifted = lshr i32 %ql14.raw, %ql.shift
%ql14.code = and i32 %ql14.shifted, 15
%qh14.shifted = lshr i32 %qh14.raw, %qh.shift
%qh14.code = and i32 %qh14.shifted, 3
%qh14.bits = shl i32 %qh14.code, 4
%q14.joined = or i32 %ql14.code, %qh14.bits
%code14 = sub i32 %q14.joined, 32
%code14.state = call float @recipe.state.from.s32(i32 %code14)
%acc2.4 = call float @recipe.state.madd(float %acc2.3, float %code14.state, float %x14)
%xsum2.4 = call float @recipe.state.add(float %xsum2.3, float %x14)
%ql15.shifted = lshr i32 %ql15.raw, %ql.shift
%ql15.code = and i32 %ql15.shifted, 15
%qh15.shifted = lshr i32 %qh15.raw, %qh.shift
%qh15.code = and i32 %qh15.shifted, 3
%qh15.bits = shl i32 %qh15.code, 4
%q15.joined = or i32 %ql15.code, %qh15.bits
%code15 = sub i32 %q15.joined, 32
%code15.state = call float @recipe.state.from.s32(i32 %code15)
%acc3.4 = call float @recipe.state.madd(float %acc3.3, float %code15.state, float %x15)
%xsum3.4 = call float @recipe.state.add(float %xsum3.3, float %x15)
%acc01 = call float @recipe.state.add(float %acc0.4, float %acc1.4)
%acc23 = call float @recipe.state.add(float %acc2.4, float %acc3.4)
%acc16 = call float @recipe.state.add(float %acc01, float %acc23)
%xsum01 = call float @recipe.state.add(float %xsum0.4, float %xsum1.4)
%xsum23 = call float @recipe.state.add(float %xsum2.4, float %xsum3.4)
%xsum16 = call float @recipe.state.add(float %xsum01, float %xsum23)
%scaled = call float @recipe.state.mul(float %scale.state, float %acc16)
%result = call float @recipe.state.mul(float %d, float %scaled)
ret float %result
}
define internal float @recipe.block32.exact(i32 %kind, ptr addrspace(1) %weights, i64 %offset, ptr addrspace(3) %tile, i32 %column, i32 %pitch, i32 %slice) #1 {
entry:
%block = getelementptr i8, ptr addrspace(1) %weights, i64 %offset
%d.bits = load half, ptr addrspace(1) %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%is.iq4 = icmp eq i32 %kind, 1
%is.q40 = icmp eq i32 %kind, 2
%is.q41 = icmp eq i32 %kind, 3
%is.q80 = icmp eq i32 %kind, 4
%nibble.shift = mul i32 %slice, 4
%half.wide = zext i32 %slice to i64
%byte.half = mul i64 %half.wide, 16
%data.q41 = select i1 %is.q41, i64 4, i64 2
%data.base = select i1 %is.q80, i64 %byte.half, i64 0
%data = add i64 %data.q41, %data.base
%m.ptr = getelementptr i8, ptr addrspace(1) %block, i64 2
%m.bits = load half, ptr addrspace(1) %m.ptr, align 2
%m.loaded = call float @recipe.state.from.f16(half %m.bits)
%zero = call float @recipe.state.from.u1(i1 false)
%m = select i1 %is.q41, float %m.loaded, float %zero
%column.quad = mul i32 %column, 4
%xq0.row = mul i32 %pitch, 0
%xq0.slot = add i32 %xq0.row, %column.quad
%xq0.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq0.slot
%xq0 = load <4 x float>, ptr addrspace(3) %xq0.ptr, align 4
%x0.model = extractelement <4 x float> %xq0, i32 0
%x0 = call float @recipe.decode(float %x0.model)
%x1.model = extractelement <4 x float> %xq0, i32 1
%x1 = call float @recipe.decode(float %x1.model)
%x2.model = extractelement <4 x float> %xq0, i32 2
%x2 = call float @recipe.decode(float %x2.model)
%x3.model = extractelement <4 x float> %xq0, i32 3
%x3 = call float @recipe.decode(float %x3.model)
%xq1.row = mul i32 %pitch, 1
%xq1.slot = add i32 %xq1.row, %column.quad
%xq1.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq1.slot
%xq1 = load <4 x float>, ptr addrspace(3) %xq1.ptr, align 4
%x4.model = extractelement <4 x float> %xq1, i32 0
%x4 = call float @recipe.decode(float %x4.model)
%x5.model = extractelement <4 x float> %xq1, i32 1
%x5 = call float @recipe.decode(float %x5.model)
%x6.model = extractelement <4 x float> %xq1, i32 2
%x6 = call float @recipe.decode(float %x6.model)
%x7.model = extractelement <4 x float> %xq1, i32 3
%x7 = call float @recipe.decode(float %x7.model)
%xq2.row = mul i32 %pitch, 2
%xq2.slot = add i32 %xq2.row, %column.quad
%xq2.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq2.slot
%xq2 = load <4 x float>, ptr addrspace(3) %xq2.ptr, align 4
%x8.model = extractelement <4 x float> %xq2, i32 0
%x8 = call float @recipe.decode(float %x8.model)
%x9.model = extractelement <4 x float> %xq2, i32 1
%x9 = call float @recipe.decode(float %x9.model)
%x10.model = extractelement <4 x float> %xq2, i32 2
%x10 = call float @recipe.decode(float %x10.model)
%x11.model = extractelement <4 x float> %xq2, i32 3
%x11 = call float @recipe.decode(float %x11.model)
%xq3.row = mul i32 %pitch, 3
%xq3.slot = add i32 %xq3.row, %column.quad
%xq3.ptr = getelementptr inbounds float, ptr addrspace(3) %tile, i32 %xq3.slot
%xq3 = load <4 x float>, ptr addrspace(3) %xq3.ptr, align 4
%x12.model = extractelement <4 x float> %xq3, i32 0
%x12 = call float @recipe.decode(float %x12.model)
%x13.model = extractelement <4 x float> %xq3, i32 1
%x13 = call float @recipe.decode(float %x13.model)
%x14.model = extractelement <4 x float> %xq3, i32 2
%x14 = call float @recipe.decode(float %x14.model)
%x15.model = extractelement <4 x float> %xq3, i32 3
%x15 = call float @recipe.decode(float %x15.model)
%bw.ptr = getelementptr i8, ptr addrspace(1) %block, i64 %data
%bw.addr = ptrtoint ptr addrspace(1) %bw.ptr to i64
%bw.low = and i64 %bw.addr, 15
%bw.line.addr = sub i64 %bw.addr, %bw.low
%bw.line = inttoptr i64 %bw.line.addr to ptr addrspace(1)
%bw.lo = load <4 x i32>, ptr addrspace(1) %bw.line, align 16
%bw.next = getelementptr i8, ptr addrspace(1) %bw.line, i64 16
%bw.hi = load <4 x i32>, ptr addrspace(1) %bw.next, align 16
%bw.q = lshr i64 %bw.low, 2
%bw.q32 = trunc i64 %bw.q to i32
%bw.r64 = and i64 %bw.low, 3
%bw.r32 = trunc i64 %bw.r64 to i32
%bw.r = shl i32 %bw.r32, 3
%bin0 = extractelement <4 x i32> %bw.lo, i32 0
%bin1 = extractelement <4 x i32> %bw.lo, i32 1
%bin2 = extractelement <4 x i32> %bw.lo, i32 2
%bin3 = extractelement <4 x i32> %bw.lo, i32 3
%bin4 = extractelement <4 x i32> %bw.hi, i32 0
%bin5 = extractelement <4 x i32> %bw.hi, i32 1
%bin6 = extractelement <4 x i32> %bw.hi, i32 2
%bin7 = extractelement <4 x i32> %bw.hi, i32 3
%bw.is0 = icmp eq i32 %bw.q32, 0
%bw.is1 = icmp eq i32 %bw.q32, 1
%bw.is2 = icmp eq i32 %bw.q32, 2
%bw.is3 = icmp eq i32 %bw.q32, 3
%bw0.a.23 = select i1 %bw.is2, i32 %bin2, i32 %bin3
%bw0.a.123 = select i1 %bw.is1, i32 %bin1, i32 %bw0.a.23
%bw0.a = select i1 %bw.is0, i32 %bin0, i32 %bw0.a.123
%bw0.b.23 = select i1 %bw.is2, i32 %bin3, i32 %bin4
%bw0.b.123 = select i1 %bw.is1, i32 %bin2, i32 %bw0.b.23
%bw0.b = select i1 %bw.is0, i32 %bin1, i32 %bw0.b.123
%bw0 = call i32 @llvm.fshr.i32(i32 %bw0.b, i32 %bw0.a, i32 %bw.r)
%bw1.a.23 = select i1 %bw.is2, i32 %bin3, i32 %bin4
%bw1.a.123 = select i1 %bw.is1, i32 %bin2, i32 %bw1.a.23
%bw1.a = select i1 %bw.is0, i32 %bin1, i32 %bw1.a.123
%bw1.b.23 = select i1 %bw.is2, i32 %bin4, i32 %bin5
%bw1.b.123 = select i1 %bw.is1, i32 %bin3, i32 %bw1.b.23
%bw1.b = select i1 %bw.is0, i32 %bin2, i32 %bw1.b.123
%bw1 = call i32 @llvm.fshr.i32(i32 %bw1.b, i32 %bw1.a, i32 %bw.r)
%bw2.a.23 = select i1 %bw.is2, i32 %bin4, i32 %bin5
%bw2.a.123 = select i1 %bw.is1, i32 %bin3, i32 %bw2.a.23
%bw2.a = select i1 %bw.is0, i32 %bin2, i32 %bw2.a.123
%bw2.b.23 = select i1 %bw.is2, i32 %bin5, i32 %bin6
%bw2.b.123 = select i1 %bw.is1, i32 %bin4, i32 %bw2.b.23
%bw2.b = select i1 %bw.is0, i32 %bin3, i32 %bw2.b.123
%bw2 = call i32 @llvm.fshr.i32(i32 %bw2.b, i32 %bw2.a, i32 %bw.r)
%bw3.a.23 = select i1 %bw.is2, i32 %bin5, i32 %bin6
%bw3.a.123 = select i1 %bw.is1, i32 %bin4, i32 %bw3.a.23
%bw3.a = select i1 %bw.is0, i32 %bin3, i32 %bw3.a.123
%bw3.b.23 = select i1 %bw.is2, i32 %bin6, i32 %bin7
%bw3.b.123 = select i1 %bw.is1, i32 %bin5, i32 %bw3.b.23
%bw3.b = select i1 %bw.is0, i32 %bin4, i32 %bw3.b.123
%bw3 = call i32 @llvm.fshr.i32(i32 %bw3.b, i32 %bw3.a, i32 %bw.r)
%b0.byte.shift = lshr i32 %bw0, 0
%b0.raw = and i32 %b0.byte.shift, 255
%b1.byte.shift = lshr i32 %bw0, 8
%b1.raw = and i32 %b1.byte.shift, 255
%b2.byte.shift = lshr i32 %bw0, 16
%b2.raw = and i32 %b2.byte.shift, 255
%b3.byte.shift = lshr i32 %bw0, 24
%b3.raw = and i32 %b3.byte.shift, 255
%b4.byte.shift = lshr i32 %bw1, 0
%b4.raw = and i32 %b4.byte.shift, 255
%b5.byte.shift = lshr i32 %bw1, 8
%b5.raw = and i32 %b5.byte.shift, 255
%b6.byte.shift = lshr i32 %bw1, 16
%b6.raw = and i32 %b6.byte.shift, 255
%b7.byte.shift = lshr i32 %bw1, 24
%b7.raw = and i32 %b7.byte.shift, 255
%b8.byte.shift = lshr i32 %bw2, 0
%b8.raw = and i32 %b8.byte.shift, 255
%b9.byte.shift = lshr i32 %bw2, 8
%b9.raw = and i32 %b9.byte.shift, 255
%b10.byte.shift = lshr i32 %bw2, 16
%b10.raw = and i32 %b10.byte.shift, 255
%b11.byte.shift = lshr i32 %bw2, 24
%b11.raw = and i32 %b11.byte.shift, 255
%b12.byte.shift = lshr i32 %bw3, 0
%b12.raw = and i32 %b12.byte.shift, 255
%b13.byte.shift = lshr i32 %bw3, 8
%b13.raw = and i32 %b13.byte.shift, 255
%b14.byte.shift = lshr i32 %bw3, 16
%b14.raw = and i32 %b14.byte.shift, 255
%b15.byte.shift = lshr i32 %bw3, 24
%b15.raw = and i32 %b15.byte.shift, 255
%acc0.0 = call float @recipe.state.from.u1(i1 false)
%xsum0.0 = call float @recipe.state.from.u1(i1 false)
%acc1.0 = call float @recipe.state.from.u1(i1 false)
%xsum1.0 = call float @recipe.state.from.u1(i1 false)
%acc2.0 = call float @recipe.state.from.u1(i1 false)
%xsum2.0 = call float @recipe.state.from.u1(i1 false)
%acc3.0 = call float @recipe.state.from.u1(i1 false)
%xsum3.0 = call float @recipe.state.from.u1(i1 false)
%b0.shifted = lshr i32 %b0.raw, %nibble.shift
%b0.nibble = and i32 %b0.shifted, 15
%b0.nibble.wide = zext i32 %b0.nibble to i64
%b0.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b0.nibble.wide
%b0.level.byte = load i8, ptr %b0.level.ptr, align 1
%b0.level = sext i8 %b0.level.byte to i32
%b0.byte = trunc i32 %b0.raw to i8
%b0.signed = sext i8 %b0.byte to i32
%b0.q40 = sub i32 %b0.nibble, 8
%b0.four = select i1 %is.q40, i32 %b0.q40, i32 %b0.nibble
%b0.nibble.or.level = select i1 %is.iq4, i32 %b0.level, i32 %b0.four
%code0 = select i1 %is.q80, i32 %b0.signed, i32 %b0.nibble.or.level
%code0.state = call float @recipe.state.from.s32(i32 %code0)
%acc0.1 = call float @recipe.state.madd(float %acc0.0, float %code0.state, float %x0)
%xsum0.1 = call float @recipe.state.add(float %xsum0.0, float %x0)
%b1.shifted = lshr i32 %b1.raw, %nibble.shift
%b1.nibble = and i32 %b1.shifted, 15
%b1.nibble.wide = zext i32 %b1.nibble to i64
%b1.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b1.nibble.wide
%b1.level.byte = load i8, ptr %b1.level.ptr, align 1
%b1.level = sext i8 %b1.level.byte to i32
%b1.byte = trunc i32 %b1.raw to i8
%b1.signed = sext i8 %b1.byte to i32
%b1.q40 = sub i32 %b1.nibble, 8
%b1.four = select i1 %is.q40, i32 %b1.q40, i32 %b1.nibble
%b1.nibble.or.level = select i1 %is.iq4, i32 %b1.level, i32 %b1.four
%code1 = select i1 %is.q80, i32 %b1.signed, i32 %b1.nibble.or.level
%code1.state = call float @recipe.state.from.s32(i32 %code1)
%acc1.1 = call float @recipe.state.madd(float %acc1.0, float %code1.state, float %x1)
%xsum1.1 = call float @recipe.state.add(float %xsum1.0, float %x1)
%b2.shifted = lshr i32 %b2.raw, %nibble.shift
%b2.nibble = and i32 %b2.shifted, 15
%b2.nibble.wide = zext i32 %b2.nibble to i64
%b2.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b2.nibble.wide
%b2.level.byte = load i8, ptr %b2.level.ptr, align 1
%b2.level = sext i8 %b2.level.byte to i32
%b2.byte = trunc i32 %b2.raw to i8
%b2.signed = sext i8 %b2.byte to i32
%b2.q40 = sub i32 %b2.nibble, 8
%b2.four = select i1 %is.q40, i32 %b2.q40, i32 %b2.nibble
%b2.nibble.or.level = select i1 %is.iq4, i32 %b2.level, i32 %b2.four
%code2 = select i1 %is.q80, i32 %b2.signed, i32 %b2.nibble.or.level
%code2.state = call float @recipe.state.from.s32(i32 %code2)
%acc2.1 = call float @recipe.state.madd(float %acc2.0, float %code2.state, float %x2)
%xsum2.1 = call float @recipe.state.add(float %xsum2.0, float %x2)
%b3.shifted = lshr i32 %b3.raw, %nibble.shift
%b3.nibble = and i32 %b3.shifted, 15
%b3.nibble.wide = zext i32 %b3.nibble to i64
%b3.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b3.nibble.wide
%b3.level.byte = load i8, ptr %b3.level.ptr, align 1
%b3.level = sext i8 %b3.level.byte to i32
%b3.byte = trunc i32 %b3.raw to i8
%b3.signed = sext i8 %b3.byte to i32
%b3.q40 = sub i32 %b3.nibble, 8
%b3.four = select i1 %is.q40, i32 %b3.q40, i32 %b3.nibble
%b3.nibble.or.level = select i1 %is.iq4, i32 %b3.level, i32 %b3.four
%code3 = select i1 %is.q80, i32 %b3.signed, i32 %b3.nibble.or.level
%code3.state = call float @recipe.state.from.s32(i32 %code3)
%acc3.1 = call float @recipe.state.madd(float %acc3.0, float %code3.state, float %x3)
%xsum3.1 = call float @recipe.state.add(float %xsum3.0, float %x3)
%b4.shifted = lshr i32 %b4.raw, %nibble.shift
%b4.nibble = and i32 %b4.shifted, 15
%b4.nibble.wide = zext i32 %b4.nibble to i64
%b4.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b4.nibble.wide
%b4.level.byte = load i8, ptr %b4.level.ptr, align 1
%b4.level = sext i8 %b4.level.byte to i32
%b4.byte = trunc i32 %b4.raw to i8
%b4.signed = sext i8 %b4.byte to i32
%b4.q40 = sub i32 %b4.nibble, 8
%b4.four = select i1 %is.q40, i32 %b4.q40, i32 %b4.nibble
%b4.nibble.or.level = select i1 %is.iq4, i32 %b4.level, i32 %b4.four
%code4 = select i1 %is.q80, i32 %b4.signed, i32 %b4.nibble.or.level
%code4.state = call float @recipe.state.from.s32(i32 %code4)
%acc0.2 = call float @recipe.state.madd(float %acc0.1, float %code4.state, float %x4)
%xsum0.2 = call float @recipe.state.add(float %xsum0.1, float %x4)
%b5.shifted = lshr i32 %b5.raw, %nibble.shift
%b5.nibble = and i32 %b5.shifted, 15
%b5.nibble.wide = zext i32 %b5.nibble to i64
%b5.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b5.nibble.wide
%b5.level.byte = load i8, ptr %b5.level.ptr, align 1
%b5.level = sext i8 %b5.level.byte to i32
%b5.byte = trunc i32 %b5.raw to i8
%b5.signed = sext i8 %b5.byte to i32
%b5.q40 = sub i32 %b5.nibble, 8
%b5.four = select i1 %is.q40, i32 %b5.q40, i32 %b5.nibble
%b5.nibble.or.level = select i1 %is.iq4, i32 %b5.level, i32 %b5.four
%code5 = select i1 %is.q80, i32 %b5.signed, i32 %b5.nibble.or.level
%code5.state = call float @recipe.state.from.s32(i32 %code5)
%acc1.2 = call float @recipe.state.madd(float %acc1.1, float %code5.state, float %x5)
%xsum1.2 = call float @recipe.state.add(float %xsum1.1, float %x5)
%b6.shifted = lshr i32 %b6.raw, %nibble.shift
%b6.nibble = and i32 %b6.shifted, 15
%b6.nibble.wide = zext i32 %b6.nibble to i64
%b6.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b6.nibble.wide
%b6.level.byte = load i8, ptr %b6.level.ptr, align 1
%b6.level = sext i8 %b6.level.byte to i32
%b6.byte = trunc i32 %b6.raw to i8
%b6.signed = sext i8 %b6.byte to i32
%b6.q40 = sub i32 %b6.nibble, 8
%b6.four = select i1 %is.q40, i32 %b6.q40, i32 %b6.nibble
%b6.nibble.or.level = select i1 %is.iq4, i32 %b6.level, i32 %b6.four
%code6 = select i1 %is.q80, i32 %b6.signed, i32 %b6.nibble.or.level
%code6.state = call float @recipe.state.from.s32(i32 %code6)
%acc2.2 = call float @recipe.state.madd(float %acc2.1, float %code6.state, float %x6)
%xsum2.2 = call float @recipe.state.add(float %xsum2.1, float %x6)
%b7.shifted = lshr i32 %b7.raw, %nibble.shift
%b7.nibble = and i32 %b7.shifted, 15
%b7.nibble.wide = zext i32 %b7.nibble to i64
%b7.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b7.nibble.wide
%b7.level.byte = load i8, ptr %b7.level.ptr, align 1
%b7.level = sext i8 %b7.level.byte to i32
%b7.byte = trunc i32 %b7.raw to i8
%b7.signed = sext i8 %b7.byte to i32
%b7.q40 = sub i32 %b7.nibble, 8
%b7.four = select i1 %is.q40, i32 %b7.q40, i32 %b7.nibble
%b7.nibble.or.level = select i1 %is.iq4, i32 %b7.level, i32 %b7.four
%code7 = select i1 %is.q80, i32 %b7.signed, i32 %b7.nibble.or.level
%code7.state = call float @recipe.state.from.s32(i32 %code7)
%acc3.2 = call float @recipe.state.madd(float %acc3.1, float %code7.state, float %x7)
%xsum3.2 = call float @recipe.state.add(float %xsum3.1, float %x7)
%b8.shifted = lshr i32 %b8.raw, %nibble.shift
%b8.nibble = and i32 %b8.shifted, 15
%b8.nibble.wide = zext i32 %b8.nibble to i64
%b8.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b8.nibble.wide
%b8.level.byte = load i8, ptr %b8.level.ptr, align 1
%b8.level = sext i8 %b8.level.byte to i32
%b8.byte = trunc i32 %b8.raw to i8
%b8.signed = sext i8 %b8.byte to i32
%b8.q40 = sub i32 %b8.nibble, 8
%b8.four = select i1 %is.q40, i32 %b8.q40, i32 %b8.nibble
%b8.nibble.or.level = select i1 %is.iq4, i32 %b8.level, i32 %b8.four
%code8 = select i1 %is.q80, i32 %b8.signed, i32 %b8.nibble.or.level
%code8.state = call float @recipe.state.from.s32(i32 %code8)
%acc0.3 = call float @recipe.state.madd(float %acc0.2, float %code8.state, float %x8)
%xsum0.3 = call float @recipe.state.add(float %xsum0.2, float %x8)
%b9.shifted = lshr i32 %b9.raw, %nibble.shift
%b9.nibble = and i32 %b9.shifted, 15
%b9.nibble.wide = zext i32 %b9.nibble to i64
%b9.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b9.nibble.wide
%b9.level.byte = load i8, ptr %b9.level.ptr, align 1
%b9.level = sext i8 %b9.level.byte to i32
%b9.byte = trunc i32 %b9.raw to i8
%b9.signed = sext i8 %b9.byte to i32
%b9.q40 = sub i32 %b9.nibble, 8
%b9.four = select i1 %is.q40, i32 %b9.q40, i32 %b9.nibble
%b9.nibble.or.level = select i1 %is.iq4, i32 %b9.level, i32 %b9.four
%code9 = select i1 %is.q80, i32 %b9.signed, i32 %b9.nibble.or.level
%code9.state = call float @recipe.state.from.s32(i32 %code9)
%acc1.3 = call float @recipe.state.madd(float %acc1.2, float %code9.state, float %x9)
%xsum1.3 = call float @recipe.state.add(float %xsum1.2, float %x9)
%b10.shifted = lshr i32 %b10.raw, %nibble.shift
%b10.nibble = and i32 %b10.shifted, 15
%b10.nibble.wide = zext i32 %b10.nibble to i64
%b10.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b10.nibble.wide
%b10.level.byte = load i8, ptr %b10.level.ptr, align 1
%b10.level = sext i8 %b10.level.byte to i32
%b10.byte = trunc i32 %b10.raw to i8
%b10.signed = sext i8 %b10.byte to i32
%b10.q40 = sub i32 %b10.nibble, 8
%b10.four = select i1 %is.q40, i32 %b10.q40, i32 %b10.nibble
%b10.nibble.or.level = select i1 %is.iq4, i32 %b10.level, i32 %b10.four
%code10 = select i1 %is.q80, i32 %b10.signed, i32 %b10.nibble.or.level
%code10.state = call float @recipe.state.from.s32(i32 %code10)
%acc2.3 = call float @recipe.state.madd(float %acc2.2, float %code10.state, float %x10)
%xsum2.3 = call float @recipe.state.add(float %xsum2.2, float %x10)
%b11.shifted = lshr i32 %b11.raw, %nibble.shift
%b11.nibble = and i32 %b11.shifted, 15
%b11.nibble.wide = zext i32 %b11.nibble to i64
%b11.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b11.nibble.wide
%b11.level.byte = load i8, ptr %b11.level.ptr, align 1
%b11.level = sext i8 %b11.level.byte to i32
%b11.byte = trunc i32 %b11.raw to i8
%b11.signed = sext i8 %b11.byte to i32
%b11.q40 = sub i32 %b11.nibble, 8
%b11.four = select i1 %is.q40, i32 %b11.q40, i32 %b11.nibble
%b11.nibble.or.level = select i1 %is.iq4, i32 %b11.level, i32 %b11.four
%code11 = select i1 %is.q80, i32 %b11.signed, i32 %b11.nibble.or.level
%code11.state = call float @recipe.state.from.s32(i32 %code11)
%acc3.3 = call float @recipe.state.madd(float %acc3.2, float %code11.state, float %x11)
%xsum3.3 = call float @recipe.state.add(float %xsum3.2, float %x11)
%b12.shifted = lshr i32 %b12.raw, %nibble.shift
%b12.nibble = and i32 %b12.shifted, 15
%b12.nibble.wide = zext i32 %b12.nibble to i64
%b12.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b12.nibble.wide
%b12.level.byte = load i8, ptr %b12.level.ptr, align 1
%b12.level = sext i8 %b12.level.byte to i32
%b12.byte = trunc i32 %b12.raw to i8
%b12.signed = sext i8 %b12.byte to i32
%b12.q40 = sub i32 %b12.nibble, 8
%b12.four = select i1 %is.q40, i32 %b12.q40, i32 %b12.nibble
%b12.nibble.or.level = select i1 %is.iq4, i32 %b12.level, i32 %b12.four
%code12 = select i1 %is.q80, i32 %b12.signed, i32 %b12.nibble.or.level
%code12.state = call float @recipe.state.from.s32(i32 %code12)
%acc0.4 = call float @recipe.state.madd(float %acc0.3, float %code12.state, float %x12)
%xsum0.4 = call float @recipe.state.add(float %xsum0.3, float %x12)
%b13.shifted = lshr i32 %b13.raw, %nibble.shift
%b13.nibble = and i32 %b13.shifted, 15
%b13.nibble.wide = zext i32 %b13.nibble to i64
%b13.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b13.nibble.wide
%b13.level.byte = load i8, ptr %b13.level.ptr, align 1
%b13.level = sext i8 %b13.level.byte to i32
%b13.byte = trunc i32 %b13.raw to i8
%b13.signed = sext i8 %b13.byte to i32
%b13.q40 = sub i32 %b13.nibble, 8
%b13.four = select i1 %is.q40, i32 %b13.q40, i32 %b13.nibble
%b13.nibble.or.level = select i1 %is.iq4, i32 %b13.level, i32 %b13.four
%code13 = select i1 %is.q80, i32 %b13.signed, i32 %b13.nibble.or.level
%code13.state = call float @recipe.state.from.s32(i32 %code13)
%acc1.4 = call float @recipe.state.madd(float %acc1.3, float %code13.state, float %x13)
%xsum1.4 = call float @recipe.state.add(float %xsum1.3, float %x13)
%b14.shifted = lshr i32 %b14.raw, %nibble.shift
%b14.nibble = and i32 %b14.shifted, 15
%b14.nibble.wide = zext i32 %b14.nibble to i64
%b14.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b14.nibble.wide
%b14.level.byte = load i8, ptr %b14.level.ptr, align 1
%b14.level = sext i8 %b14.level.byte to i32
%b14.byte = trunc i32 %b14.raw to i8
%b14.signed = sext i8 %b14.byte to i32
%b14.q40 = sub i32 %b14.nibble, 8
%b14.four = select i1 %is.q40, i32 %b14.q40, i32 %b14.nibble
%b14.nibble.or.level = select i1 %is.iq4, i32 %b14.level, i32 %b14.four
%code14 = select i1 %is.q80, i32 %b14.signed, i32 %b14.nibble.or.level
%code14.state = call float @recipe.state.from.s32(i32 %code14)
%acc2.4 = call float @recipe.state.madd(float %acc2.3, float %code14.state, float %x14)
%xsum2.4 = call float @recipe.state.add(float %xsum2.3, float %x14)
%b15.shifted = lshr i32 %b15.raw, %nibble.shift
%b15.nibble = and i32 %b15.shifted, 15
%b15.nibble.wide = zext i32 %b15.nibble to i64
%b15.level.ptr = getelementptr inbounds [16 x i8], ptr @recipe_block32_iq4_levels, i64 0, i64 %b15.nibble.wide
%b15.level.byte = load i8, ptr %b15.level.ptr, align 1
%b15.level = sext i8 %b15.level.byte to i32
%b15.byte = trunc i32 %b15.raw to i8
%b15.signed = sext i8 %b15.byte to i32
%b15.q40 = sub i32 %b15.nibble, 8
%b15.four = select i1 %is.q40, i32 %b15.q40, i32 %b15.nibble
%b15.nibble.or.level = select i1 %is.iq4, i32 %b15.level, i32 %b15.four
%code15 = select i1 %is.q80, i32 %b15.signed, i32 %b15.nibble.or.level
%code15.state = call float @recipe.state.from.s32(i32 %code15)
%acc3.4 = call float @recipe.state.madd(float %acc3.3, float %code15.state, float %x15)
%xsum3.4 = call float @recipe.state.add(float %xsum3.3, float %x15)
%acc01 = call float @recipe.state.add(float %acc0.4, float %acc1.4)
%acc23 = call float @recipe.state.add(float %acc2.4, float %acc3.4)
%acc16 = call float @recipe.state.add(float %acc01, float %acc23)
%xsum01 = call float @recipe.state.add(float %xsum0.4, float %xsum1.4)
%xsum23 = call float @recipe.state.add(float %xsum2.4, float %xsum3.4)
%xsum16 = call float @recipe.state.add(float %xsum01, float %xsum23)
%dot.scaled = call float @recipe.state.mul(float %d, float %acc16)
%minimum.scaled = call float @recipe.state.mul(float %m, float %xsum16)
%result = call float @recipe.state.add(float %dot.scaled, float %minimum.scaled)
ret float %result
}

declare void @llvm.trap() @contraction_tile_f32 = external addrspace(3) global [0 x float], align 16
define internal float @contraction_input(
ptr addrspace(1) %input, i64 %row.base, i32 %position, i32 %term, i32 %span, i32 %length, i1 %conv ) #1 { entry:
%channel = udiv i32 %term, %span %window = urem i32 %term, %span
%offset = select i1 %conv, i32 %window, i32 0 %channel.wide = zext i32 %channel to i64 %length.wide = zext i32 %length to i64 %position.wide = zext i32 %position to i64 %offset.wide = zext i32 %offset to i64
%channel.base = mul i64 %channel.wide, %length.wide
%local.0 = add i64 %channel.base, %position.wide %local = add i64 %local.0, %offset.wide
%index = add i64 %row.base, %local %ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %index
%value = load float, ptr addrspace(1) %ptr, align 4 ret float %value }

; The backward passes read the delta in the arithmetic type: nothing on the adjoint
; side is ever rounded to the model type. The relu gate still reads the model output.



; The staged B tile is addressed as k-major rows of %tile.n terms. One layout is
; the whole contract: every producer and consumer of the tile routes through this
; function so a vector-loaded K fragment can never assume contiguous slots.
define internal i32 @contraction_vector_a_index(i32 %k, i32 %m, i32 %tile.m, i32 %tile.k) #1 {
entry:
%row = mul i32 %k, %tile.m
%index = add i32 %row, %m
ret i32 %index
}

define internal i32 @contraction_vector_b_index(i32 %k, i32 %n, i32 %tile.n, i32 %tile.k) #1 {
entry:
%row = mul i32 %k, %tile.n
%index = add i32 %row, %n
ret i32 %index
}


define internal void @contraction_zero_edges(i32 %m.count, i32 %n.count, i32 %k.count, i32 %lid, i32 %block, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%a.missing = sub i32 %tile.m, %m.count
%b.missing = sub i32 %tile.n, %n.count
%k.missing = sub i32 %tile.k, %k.count
%a.count = mul i32 %a.missing, %k.count
%b.count = mul i32 %b.missing, %k.count
%output.count = add i32 %a.count, %b.count
%a.k.count = mul i32 %k.missing, %m.count
%a.k.limit = add i32 %output.count, %a.k.count
%b.k.count = mul i32 %k.missing, %n.count
%count = add i32 %a.k.limit, %b.k.count
br label %loop
loop:
%p = phi i32 [ %lid, %entry ], [ %next, %store ]
%more = icmp ult i32 %p, %count
br i1 %more, label %classify, label %exit
classify:
%a = icmp ult i32 %p, %a.count
br i1 %a, label %a.step, label %classify.b
classify.b:
%b = icmp ult i32 %p, %output.count
br i1 %b, label %b.step, label %classify.a.k
classify.a.k:
%is.a.k = icmp ult i32 %p, %a.k.limit
br i1 %is.a.k, label %a.k.step, label %b.k.step
a.step:
%a.k = udiv i32 %p, %a.missing
%a.local = urem i32 %p, %a.missing
%a.m = add i32 %m.count, %a.local
%a.index = call i32 @contraction_vector_a_index(i32 %a.k, i32 %a.m, i32 %tile.m, i32 %tile.k)
br label %store
b.step:
%b.p = sub i32 %p, %a.count
%b.k = udiv i32 %b.p, %b.missing
%b.local = urem i32 %b.p, %b.missing
%b.n = add i32 %n.count, %b.local
%b.base = mul i32 %tile.m, %tile.k
%b.local.index = call i32 @contraction_vector_b_index(i32 %b.k, i32 %b.n, i32 %tile.n, i32 %tile.k)
%b.index = add i32 %b.base, %b.local.index
br label %store
a.k.step:
%a.k.p = sub i32 %p, %output.count
%a.k.local = udiv i32 %a.k.p, %m.count
%a.k.value = add i32 %k.count, %a.k.local
%a.k.m = urem i32 %a.k.p, %m.count
%a.k.index = call i32 @contraction_vector_a_index(i32 %a.k.value, i32 %a.k.m, i32 %tile.m, i32 %tile.k)
br label %store
b.k.step:
%b.k.p = sub i32 %p, %a.k.limit
%b.k.local = udiv i32 %b.k.p, %n.count
%b.k.value = add i32 %k.count, %b.k.local
%b.k.n = urem i32 %b.k.p, %n.count
%b.k.base = mul i32 %tile.m, %tile.k
%b.k.local.index = call i32 @contraction_vector_b_index(i32 %b.k.value, i32 %b.k.n, i32 %tile.n, i32 %tile.k)
%b.k.index = add i32 %b.k.base, %b.k.local.index
br label %store
store:
%index = phi i32 [ %a.index, %a.step ], [ %b.index, %b.step ], [ %a.k.index, %a.k.step ], [ %b.k.index, %b.k.step ]
%ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %index
store float 0.0, ptr addrspace(3) %ptr, align 4
%next = add i32 %p, %block
br label %loop
exit:
ret void
}


define internal <2 x float> @contraction_a_fragment(i32 %k, i32 %output.m.base, i32 %tile.m, i32 %tile.k) #1 {
entry:
%index = call i32 @contraction_vector_a_index(i32 %k, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %index
%fragment = load <2 x float>, ptr addrspace(3) %ptr, align 4
ret <2 x float> %fragment
}
define internal <2 x float> @contraction_b_fragment(i32 %k, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%base = mul i32 %tile.m, %tile.k
%local = call i32 @contraction_vector_b_index(i32 %k, i32 %output.n.base, i32 %tile.n, i32 %tile.k)
%index = add i32 %base, %local
%ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %index
%fragment = load <2 x float>, ptr addrspace(3) %ptr, align 4
ret <2 x float> %fragment
}
define internal void @contraction_stage_a_fragment(<16 x float> %fragment, i32 %k, i32 %m, i32 %tile.m, i32 %tile.k) #1 {
entry:
br label %loop
loop:
%element = phi i32 [ 0, %entry ], [ %next, %step ]
%more = icmp ult i32 %element, 16
br i1 %more, label %step, label %exit
step:
%local.k = add i32 %k, %element
%index = call i32 @contraction_vector_a_index(i32 %local.k, i32 %m, i32 %tile.m, i32 %tile.k)
%value = extractelement <16 x float> %fragment, i32 %element
%target = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %index
store float %value, ptr addrspace(3) %target, align 4
%next = add i32 %element, 1
br label %loop
exit:
ret void
}

; Stage a fragment of consecutive K for one channel. The B tile is k-major, so
; consecutive K lands one %tile.n row apart and the elements are placed through
; @contraction_b_index rather than stored as one contiguous vector.
define internal void @contraction_stage_b_terms(<16 x float> %fragment, i32 %k, i32 %n, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%base = mul i32 %tile.m, %tile.k
br label %loop
loop:
%element = phi i32 [ 0, %entry ], [ %next, %step ]
%more = icmp ult i32 %element, 16
br i1 %more, label %step, label %exit
step:
%local.k = add i32 %k, %element
%local = call i32 @contraction_vector_b_index(i32 %local.k, i32 %n, i32 %tile.n, i32 %tile.k)
%index = add i32 %base, %local
%value = extractelement <16 x float> %fragment, i32 %element
%target = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %index
store float %value, ptr addrspace(3) %target, align 4
%next = add i32 %element, 1
br label %loop
exit:
ret void
}



; Backward tiles hold the adjoint operand in float. The gradient pass keeps
; A (the input) in the model type at its usual index and puts B (the delta) in a
; state region that starts after the model A region; the previous pass puts A (the
; delta) in a state region at the tile's start and B (the weights) in the model
; type after it. Each base is whole elements of its region's own type, and the
; backward passes always take the vector layout.









define internal i32 @contraction_output_lanes(i32 %m.lanes, i32 %n.lanes, i32 %block) #1 {
entry:
%lanes = mul i32 %m.lanes, %n.lanes
ret i32 %lanes
}
define internal i32 @contraction_vector_output_m(i32 %lid, i32 %register, i32 %m.lanes) #1 {
entry:
%lane = urem i32 %lid, %m.lanes
%base = mul i32 %lane, 2
%local = urem i32 %register, 2
%m = add i32 %base, %local
ret i32 %m
}
define internal i32 @contraction_vector_output_n(i32 %lid, i32 %register, i32 %m.lanes) #1 {
entry:
%lane = udiv i32 %lid, %m.lanes
%base = mul i32 %lane, 2
%local = udiv i32 %register, 2
%n = add i32 %base, %local
ret i32 %n
}


define internal i1 @contraction_vector_store_lane(i1 %store, i32 %lid) #1 {
entry:
ret i1 %store
}

define internal i1 @contraction_output_register_valid(i32 %register) #1 {
entry:
ret i1 true
}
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
define internal void @contraction_vector_accumulate(
ptr %sums, i1 %lane.active, i1 %lane.store, i32 %lid,
i32 %lane.k, i32 %k.lanes, i32 %output.lane, i32 %output.lanes,
i32 %output.m.base, i32 %output.n.base, i32 %m.count, i32 %n.count,
i32 %k.count, i32 %tile.m, i32 %tile.n, i32 %tile.k ) #1 {
entry:
%chunk.sums = alloca [4 x float], align 4
%state.zero = call float @recipe.state.from.u1(i1 false)
%chunks.adjusted = add i32 %k.count, 64
%chunks.numerator = sub i32 %chunks.adjusted, 1
%chunks = udiv i32 %chunks.numerator, 64
%single.sum.slot = icmp eq i32 4, 4
%publish.lane.width = mul i32 %output.lanes, 4
%chunk.first = select i1 %lane.active, i32 %lane.k, i32 %chunks
%local.lane = icmp eq i32 %k.lanes, 1
%few.chunks = icmp ule i32 %chunks, 3
%local = or i1 %local.lane, %few.chunks
%local.owner = icmp eq i32 %lane.k, 0
%local.owner.active = and i1 %lane.active, %local.owner
br i1 %local, label %local.owner.check, label %shared.chunk.loop
local.owner.check:
br i1 %local.owner.active, label %local.k.begin, label %exit
local.k.begin:
%local.sums.initial = load <4 x float>, ptr %sums, align 4
%local.a.initial = call <2 x float> @contraction_a_fragment(i32 0, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%local.b.initial = call <2 x float> @contraction_b_fragment(i32 0, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %local.k.loop
local.k.loop:
%local.k = phi i32 [ 0, %local.k.begin ], [ %local.k.next, %local.product.done ]
%local.sums = phi <4 x float> [ %local.sums.initial, %local.k.begin ], [ %local.sums.current, %local.product.done ]
%local.a.fragment = phi <2 x float> [ %local.a.initial, %local.k.begin ], [ %local.a.next, %local.product.done ]
%local.b.fragment = phi <2 x float> [ %local.b.initial, %local.k.begin ], [ %local.b.next, %local.product.done ]
%local.k.next = add i32 %local.k, 1
%local.k.more = icmp ult i32 %local.k.next, %k.count
%local.k.prefetch = select i1 %local.k.more, i32 %local.k.next, i32 %local.k
%local.a.next = call <2 x float> @contraction_a_fragment(i32 %local.k.prefetch, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%local.b.next = call <2 x float> @contraction_b_fragment(i32 %local.k.prefetch, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
%local.a.wide = call <2 x float> @contraction_widen_m(<2 x float> %local.a.fragment)
br label %local.product.loop
local.product.loop:
%local.product = phi i32 [ 0, %local.k.loop ], [ %local.product.next, %local.product.step ]
%local.sums.current = phi <4 x float> [ %local.sums, %local.k.loop ], [ %local.candidate, %local.product.step ]
%local.product.more = icmp ult i32 %local.product, 4
br i1 %local.product.more, label %local.product.step, label %local.product.done
local.product.step:
%local.a.index = urem i32 %local.product, 2
%local.b.index = udiv i32 %local.product, 2
%local.a = extractelement <2 x float> %local.a.wide, i32 %local.a.index
%local.b = extractelement <2 x float> %local.b.fragment, i32 %local.b.index
%local.b.wide = call float @recipe.decode(float %local.b)
%local.sum = extractelement <4 x float> %local.sums.current, i32 %local.product
%local.value = call float @recipe.state.madd(float %local.sum, float %local.a, float %local.b.wide)
%local.candidate = insertelement <4 x float> %local.sums.current, float %local.value, i32 %local.product
%local.product.next = add i32 %local.product, 1
br label %local.product.loop, !llvm.loop !0
local.product.done:
br i1 %local.k.more, label %local.k.loop, label %local.store
local.store:
store <4 x float> %local.sums.current, ptr %sums, align 4
br label %exit
shared.chunk.loop:
%chunk = phi i32 [ %chunk.first, %entry ], [ %chunk.next, %chunk.finish ]
%slot = phi i32 [ 0, %entry ], [ %slot.next, %chunk.finish ]
%sum.slot = select i1 %single.sum.slot, i32 0, i32 %slot
%chunk.more = icmp ult i32 %chunk, %chunks
br i1 %chunk.more, label %chunk.zero.loop, label %chunk.done
chunk.zero.loop:
%zero.r = phi i32 [ 0, %shared.chunk.loop ], [ %zero.next, %chunk.zero.step ]
%zero.more = icmp ult i32 %zero.r, 4
br i1 %zero.more, label %chunk.zero.step, label %k.begin
chunk.zero.step:
%zero.base = mul i32 %sum.slot, 4
%zero.index = add i32 %zero.base, %zero.r
%zero.ptr = getelementptr float, ptr %chunk.sums, i32 %zero.index
store float %state.zero, ptr %zero.ptr, align 4
%zero.next = add i32 %zero.r, 1
br label %chunk.zero.loop
k.begin:
%k.first = mul i32 %chunk, 64
%k.limit.raw = add i32 %k.first, 64
%k.over = icmp ugt i32 %k.limit.raw, %k.count
%k.limit = select i1 %k.over, i32 %k.count, i32 %k.limit.raw
%slot.sum.base = mul i32 %sum.slot, 4
%a.initial = call <2 x float> @contraction_a_fragment(i32 %k.first, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%b.initial = call <2 x float> @contraction_b_fragment(i32 %k.first, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %k.loop
k.loop:
%k = phi i32 [ %k.first, %k.begin ], [ %k.next, %register.done ]
%a.fragment = phi <2 x float> [ %a.initial, %k.begin ], [ %a.next, %register.done ]
%b.fragment = phi <2 x float> [ %b.initial, %k.begin ], [ %b.next, %register.done ]
%k.next = add i32 %k, 1
%k.more = icmp ult i32 %k.next, %k.limit
%k.prefetch = select i1 %k.more, i32 %k.next, i32 %k
%a.next = call <2 x float> @contraction_a_fragment(i32 %k.prefetch, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%b.next = call <2 x float> @contraction_b_fragment(i32 %k.prefetch, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
%a.wide = call <2 x float> @contraction_widen_m(<2 x float> %a.fragment)
br label %register.loop
register.loop:
%register.n = phi i32 [ 0, %k.loop ], [ %register.n.next, %register.next ]
%register.more = icmp ult i32 %register.n, 2
br i1 %register.more, label %register.step, label %register.done
register.step:
%output.n.raw = add i32 %output.n.base, %register.n
%output.n.valid = icmp ult i32 %output.n.raw, %n.count
%b = extractelement <2 x float> %b.fragment, i32 %register.n
%b.wide = call float @recipe.decode(float %b)
%b.seed = insertelement <2 x float> poison, float %b.wide, i32 0
%b.vector = shufflevector <2 x float> %b.seed, <2 x float> poison, <2 x i32> zeroinitializer
%register.base = mul i32 %register.n, 2
%sum.index = add i32 %slot.sum.base, %register.base
%sum.ptr = getelementptr float, ptr %chunk.sums, i32 %sum.index
%sum = load <2 x float>, ptr %sum.ptr, align 4
%candidate = call <2 x float> @recipe.state.madd.vector(<2 x float> %sum, <2 x float> %a.wide, <2 x float> %b.vector)
store <2 x float> %candidate, ptr %sum.ptr, align 4
br label %register.next
register.next:
%register.n.next = add i32 %register.n, 1
br label %register.loop
register.done:
br i1 %k.more, label %k.loop, label %chunk.finish
chunk.finish:
%chunk.next = add i32 %chunk, %k.lanes
%slot.next = add i32 %slot, 1
br label %shared.chunk.loop
chunk.done:
call void @llvm.nvvm.barrier0()
br label %publish.loop
publish.loop:
%publish.chunk = phi i32 [ %chunk.first, %chunk.done ], [ %publish.chunk.next, %publish.finish ]
%publish.slot = phi i32 [ 0, %chunk.done ], [ %publish.slot.next, %publish.finish ]
%publish.sum.slot = select i1 %single.sum.slot, i32 0, i32 %publish.slot
%publish.more = icmp ult i32 %publish.chunk, %chunks
br i1 %publish.more, label %publish.sum.loop, label %publish.done
publish.sum.loop:
%publish.r = phi i32 [ 0, %publish.loop ], [ %publish.r.next, %publish.sum.step ]
%publish.r.more = icmp ult i32 %publish.r, 4
br i1 %publish.r.more, label %publish.sum.step, label %publish.finish
publish.sum.step:
%publish.source.base = mul i32 %publish.sum.slot, 4
%publish.source.index = add i32 %publish.source.base, %publish.r
%publish.source = getelementptr float, ptr %chunk.sums, i32 %publish.source.index
%publish.value = load float, ptr %publish.source, align 4
%publish.row = mul i32 %publish.chunk, %output.lanes
%publish.column = add i32 %publish.row, %output.lane
%publish.target.base = mul i32 %publish.column, 4
%publish.target.index = add i32 %publish.target.base, %publish.r
%publish.target = getelementptr float, ptr addrspace(3) @contraction_tile_f32, i32 %publish.target.index
store float %publish.value, ptr addrspace(3) %publish.target, align 4
%publish.r.next = add i32 %publish.r, 1
br label %publish.sum.loop
publish.finish:
%publish.chunk.next = add i32 %publish.chunk, %k.lanes
%publish.slot.next = add i32 %publish.slot, 1
br label %publish.loop
publish.done:
call void @llvm.nvvm.barrier0()
%owner = icmp eq i32 %lane.k, 0
%fold.active = and i1 %lane.active, %owner
br i1 %fold.active, label %fold.loop, label %exit
fold.loop:
%fold.chunk = phi i32 [ 0, %publish.done ], [ %fold.chunk.next, %fold.finish ]
%fold.more = icmp ult i32 %fold.chunk, %chunks
br i1 %fold.more, label %fold.sum.loop, label %exit
fold.sum.loop:
%fold.r = phi i32 [ 0, %fold.loop ], [ %fold.r.next, %fold.sum.step ]
%fold.r.more = icmp ult i32 %fold.r, 4
br i1 %fold.r.more, label %fold.sum.step, label %fold.finish
fold.sum.step:
%fold.row = mul i32 %fold.chunk, %output.lanes
%fold.column = add i32 %fold.row, %output.lane
%fold.source.base = mul i32 %fold.column, 4
%fold.source.index = add i32 %fold.source.base, %fold.r
%fold.source = getelementptr float, ptr addrspace(3) @contraction_tile_f32, i32 %fold.source.index
%fold.value = load float, ptr addrspace(3) %fold.source, align 4
%fold.target = getelementptr float, ptr %sums, i32 %fold.r
%fold.current = load float, ptr %fold.target, align 4
%fold.next = call float @recipe.state.add(float %fold.current, float %fold.value)
store float %fold.next, ptr %fold.target, align 4
%fold.r.next = add i32 %fold.r, 1
br label %fold.sum.loop
fold.finish:
%fold.chunk.next = add i32 %fold.chunk, 1
br label %fold.loop
exit:
ret void
}


; Bias gradients consume the same staged delta tile as the weight product.
; Each lane carries one sum for every output channel in its workgroup stride.


; Widen a staged A fragment to the arithmetic type once per K step, so the inner
; register loop never converts.
define internal <2 x float> @contraction_widen_m(<2 x float> %source) #1 {
entry:
br label %loop
loop:
%p = phi i32 [ 0, %entry ], [ %p.next, %step ]
%result = phi <2 x float> [ poison, %entry ], [ %next, %step ]
%more = icmp ult i32 %p, 2
br i1 %more, label %step, label %done
step:
%value = extractelement <2 x float> %source, i32 %p
%wide = call float @recipe.decode(float %value)
%next = insertelement <2 x float> %result, float %wide, i32 %p
%p.next = add i32 %p, 1
br label %loop
done:
ret <2 x float> %result
}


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
define internal void @contraction_forward_gemv_body(
ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel,
i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode ) #1 { entry:
%lid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
%group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
%block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
%groups = udiv i32 %threads, %block
%state.zero = call float @recipe.state.from.u1(i1 false)
%terms = add i32 %in.channels, 0
%terms.wide = zext i32 %terms to i64
%weight.base.wide = add i64 %weight.base, 0
%position = zext i32 %out.begin to i64
%tiles.adjusted = add i32 %out.channels, %block
%tiles.numerator = sub i32 %tiles.adjusted, 1
%tiles = udiv i32 %tiles.numerator, %block
br label %job.loop
job.loop:
%job = phi i32 [ %group, %entry ], [ %job.next, %job.done ]
%job.more = icmp ult i32 %job, %tiles
br i1 %job.more, label %job.step, label %exit
job.step:
%n.base = mul i32 %job, %block
%n.remaining = sub i32 %out.channels, %n.base
%n.partial = icmp ult i32 %n.remaining, %block
%n.count = select i1 %n.partial, i32 %n.remaining, i32 %block
%lane.active = icmp ult i32 %lid, %n.count
%channel = add i32 %n.base, %lid
%channel.wide = zext i32 %channel to i64
br i1 %lane.active, label %sum.loop, label %job.done
sum.loop:
%k = phi i32 [ 0, %job.step ], [ %k.next, %weight.ready ]
%sum = phi float [ %state.zero, %job.step ], [ %sum.next, %weight.ready ]
%k.more = icmp ult i32 %k, %terms
br i1 %k.more, label %sum.step, label %sum.done
sum.step:
%k.wide = zext i32 %k to i64
%weight.local = mul i64 %channel.wide, %terms.wide
%weight.local.index = add i64 %weight.local, %k.wide
%weight.decode.index = add i64 %weight.base.wide, %weight.local.index
%weight.packed = icmp ne i32 %decode, 0
br i1 %weight.packed, label %weight.packed.load, label %weight.dense.load
weight.dense.load:
%weight.ptr = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %weight.local.index
%weight.dense.model = load float, ptr addrspace(1) %weight.ptr, align 4
br label %weight.ready
weight.packed.load:
%weight.packed.model = call float @recipe.model.decode(ptr addrspace(1) %weights, i64 %weight.decode.index, i32 %decode)
br label %weight.ready
weight.ready:
%weight.model = phi float [ %weight.dense.model, %weight.dense.load ], [ %weight.packed.model, %weight.packed.load ]
%input.channel = zext i32 %k to i64
%input.length.wide = zext i32 %in.length to i64
%input.offset = mul i64 %input.channel, %input.length.wide
%input.index = add i64 %input.offset, %position
%input.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %input.index
%input.model = load float, ptr addrspace(1) %input.ptr, align 4
%weight.wide = call float @recipe.decode(float %weight.model)
%input.wide = call float @recipe.decode(float %input.model)
%product = call float @recipe.state.mul(float %weight.wide, float %input.wide)
%sum.next = call float @recipe.state.add(float %sum, float %product)
%k.next = add i32 %k, 1
br label %sum.loop
sum.done:
%bias.base = mul i32 %out.channels, %terms
%bias.index = add i32 %bias.base, %channel
%bias.wide.index = zext i32 %bias.index to i64
br i1 %has.bias, label %bias.load, label %bias.zero
bias.load:
%bias.decode.index = add i64 %weight.base.wide, %bias.wide.index
%bias.packed = icmp ne i32 %decode, 0
br i1 %bias.packed, label %bias.packed.load, label %bias.dense.load
bias.dense.load:
%bias.ptr = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %bias.wide.index
%bias.dense.model = load float, ptr addrspace(1) %bias.ptr, align 4
br label %bias.ready
bias.packed.load:
%bias.packed.model = call float @recipe.model.decode(ptr addrspace(1) %weights, i64 %bias.decode.index, i32 %decode)
br label %bias.ready
bias.zero:
%bias.zero.model = call float @recipe.encode(float %state.zero)
br label %bias.ready
bias.ready:
%bias.model = phi float [ %bias.dense.model, %bias.dense.load ], [ %bias.packed.model, %bias.packed.load ], [ %bias.zero.model, %bias.zero ]
%bias.wide = call float @recipe.decode(float %bias.model)
%sum.bias = call float @recipe.state.add(float %sum, float %bias.wide)
%sum.value = select i1 %has.bias, float %sum.bias, float %sum
%result.model = call float @recipe.encode(float %sum.value)
%result.positive = call i1 @recipe.ogt(float %result.model, float 0.0)
%result.activated = select i1 %result.positive, float %result.model, float 0.0
%result = select i1 %relu, float %result.activated, float %result.model
%output.channel = zext i32 %channel to i64
%out.length.wide = zext i32 %out.length to i64
%output.channel.base = mul i64 %output.channel, %out.length.wide
%output.index = add i64 %output.channel.base, %position
%output.ptr = getelementptr inbounds float, ptr addrspace(1) %output, i64 %output.index
store float %result, ptr addrspace(1) %output.ptr, align 4
br label %job.done
job.done:
%job.next = add i32 %job, %groups
br label %job.loop
exit:
ret void
}
; One output row per wave. The two waves in the normal gfx11 workgroup each
; walk adjacent K elements, then use the wave fadd reduction without LDS.
define internal void @contraction_forward_gemv_wave_body(
ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel,
i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode ) #1 { entry:
%lid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
%group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
%block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
%groups = udiv i32 %threads, %block
%width = call i32 @recipe.wavefront.width()
%waves = udiv i32 %block, %width
%wave = udiv i32 %lid, %width
%lane = urem i32 %lid, %width
%state.zero = call float @recipe.state.from.u1(i1 false)
%terms = add i32 %in.channels, 0
%terms.wide = zext i32 %terms to i64
%in.length.wide = zext i32 %in.length to i64
%out.end = add i32 %out.begin, %out.span
%weight.base.wide = add i64 %weight.base, 0
%jobs.adjusted = add i32 %out.channels, %waves
%jobs.numerator = sub i32 %jobs.adjusted, 1
%jobs = udiv i32 %jobs.numerator, %waves
; A stored weight of one or two planes of 256-value blocks, rows of the
; second after the first: a row's format and byte base follow its plane.
%plane.rows = call i32 @recipe.model.plane.rows(i32 %decode)
%plane.base = call i64 @recipe.model.plane.base(i32 %decode)
%plane.kind.0 = call i32 @recipe.model.plane.kind(i32 %decode, i32 0)
%plane.kind.1 = call i32 @recipe.model.plane.kind(i32 %decode, i32 1)
%plane.0.q4 = icmp eq i32 %plane.kind.0, 1
%plane.1.q4 = icmp eq i32 %plane.kind.1, 1
%plane.0.q6 = icmp eq i32 %plane.kind.0, 2
%plane.1.q6 = icmp eq i32 %plane.kind.1, 2
%q4.selector = or i1 %plane.0.q4, %plane.1.q4
%int8.backend = call i1 @recipe.int8.dots()
%int8.declared = call i1 @recipe.model.int.activations(i32 %decode)
%int.width = call i32 @recipe.model.int.width(i32 %decode)
%int16 = icmp eq i32 %int.width, 16
%int32 = icmp eq i32 %int.width, 32
%int.available = or i1 %int8.backend, %int16
%int8.dots = and i1 %int.available, %int8.declared
%q4.remainder = urem i32 %terms, 256
%q4.aligned = icmp eq i32 %q4.remainder, 0
%q4.available = and i1 %q4.selector, %q4.aligned
%q6.selector = or i1 %plane.0.q6, %plane.1.q6
%q6.available = and i1 %q6.selector, %q4.aligned
%b32.kind = call i32 @recipe.model.block32(i32 %decode)
%b32.stride = call i64 @recipe.model.block32.stride(i32 %decode)
%b32.selector = icmp ne i32 %b32.kind, 0
%b32.remainder = urem i32 %terms, 32
%b32.aligned = icmp eq i32 %b32.remainder, 0
%b32.available = and i1 %b32.selector, %b32.aligned
%q8.k = or i1 %q4.available, %q6.available
%block.available = or i1 %q8.k, %b32.available
; An int(n) sum on a backend with int8 dots rounds its activations to int8
; codes for the dot4 helpers, as the block declared; every other sum stages
; its activation column as it is and dots the stored codes exactly.
%exact = xor i1 %int8.dots, true
%q8.available = and i1 %block.available, %int8.dots
%stage.available = and i1 %block.available, %exact
; The column is staged in chunks the tile can hold, whole 256-value blocks at
; a time; a row's partial sums meet in its output between chunks.
%tile.bytes = call i32 @recipe.tile.bytes()
%tile.capacity = udiv i32 %tile.bytes, 4
%tile.blocks = udiv i32 %tile.capacity, 256
%tile.chunk = mul i32 %tile.blocks, 256
%chunk.span = select i1 %stage.available, i32 %tile.chunk, i32 %terms
%stage.tile = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 0
%q8.shared = getelementptr i8, ptr addrspace(3) @contraction_tile_f32, i64 0
%q8.blocks = udiv i32 %terms, 32
; One int8 activation record per 32 inputs: the step's scale in the state,
; then the 32 codes.
%int.code.bytes = select i1 %int16, i64 2, i64 1
%int.block.bytes = mul i64 32, %int.code.bytes
%q8.record = add i64 %int.block.bytes, 4
%q8.block.record = mul i64 %q8.record, 8
; The inputs that share one step, in 32-value records: the block's int(n)
; step, 32 as the weight blocks or what it declared (256 is llama.cpp's Q8_K).
%q8.step = call i32 @recipe.model.int.step(i32 %decode)
%q8.span = udiv i32 %q8.step, 32
%q8.groups.adjusted = add i32 %q8.blocks, %q8.span
%q8.groups.numerator = sub i32 %q8.groups.adjusted, 1
%q8.groups = udiv i32 %q8.groups.numerator, %q8.span
%q8.width.half = udiv i32 %width, 2
%q8.zero = call float @recipe.state.from.u1(i1 false)
%q8.one = call float @recipe.state.from.u1(i1 true)
%int.levels = select i1 %int16, i32 32767, i32 127
%int.minimum = select i1 %int16, i32 -32768, i32 -128
%q8.levels = call float @recipe.state.from.u32(i32 %int.levels)
br label %position.loop
position.loop:
%position.index = phi i32 [ %out.begin, %entry ], [ %position.next, %position.done ]
%position.more = icmp ult i32 %position.index, %out.end
br i1 %position.more, label %position.step, label %exit
position.step:
%position = zext i32 %position.index to i64
br label %chunk.loop
chunk.loop:
%chunk.base = phi i32 [ 0, %position.step ], [ %chunk.next, %chunk.done ]
%chunk.remaining = sub i32 %terms, %chunk.base
%chunk.over = icmp ugt i32 %chunk.remaining, %chunk.span
%chunk.terms = select i1 %chunk.over, i32 %chunk.span, i32 %chunk.remaining
%chunk.end = add i32 %chunk.base, %chunk.terms
%chunk.first = icmp eq i32 %chunk.base, 0
%chunk.last = icmp eq i32 %chunk.end, %terms
%chunk.pitch = udiv i32 %chunk.terms, 4
%chunk.base.wide = zext i32 %chunk.base to i64
%chunk.k.blocks = udiv i32 %chunk.base, 256
%chunk.b32.blocks = udiv i32 %chunk.base, 32
br i1 %q8.available, label %q8.entry, label %stage.check
stage.check:
br i1 %stage.available, label %stage.entry, label %job.loop
; The activation column of this position, staged once per workgroup in the
; model type, quad-interleaved so a lane reads each quad of its slice as one
; vector and adjacent lanes read adjacent vectors.
stage.entry:
br label %stage.loop
stage.loop:
%stage.c = phi i32 [ %lid, %stage.entry ], [ %stage.c.next, %stage.step ]
%stage.more = icmp ult i32 %stage.c, %chunk.terms
br i1 %stage.more, label %stage.step, label %stage.done
stage.step:
%stage.c.local = zext i32 %stage.c to i64
%stage.c.wide = add i64 %stage.c.local, %chunk.base.wide
%stage.index = mul i64 %stage.c.wide, %in.length.wide
%stage.at = add i64 %stage.index, %position
%stage.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %stage.at
%stage.value = load float, ptr addrspace(1) %stage.ptr, align 4
%stage.within = and i32 %stage.c, 15
%stage.quad = lshr i32 %stage.within, 2
%stage.lane = and i32 %stage.c, 3
%stage.column = lshr i32 %stage.c, 4
%stage.column.quad = mul i32 %stage.column, 4
%stage.row.base = mul i32 %stage.quad, %chunk.pitch
%stage.at.column = add i32 %stage.row.base, %stage.column.quad
%stage.at.slot = add i32 %stage.at.column, %stage.lane
%stage.slot = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %stage.at.slot
store float %stage.value, ptr addrspace(3) %stage.slot, align 4
%stage.c.next = add i32 %stage.c, %block
br label %stage.loop
stage.done:
call void @llvm.nvvm.barrier0()
br label %job.loop
; Quantize each 32-value activation block with one stored step.
q8.entry:
br label %q8.group.loop
q8.group.loop:
%q8.group = phi i32 [ %wave, %q8.entry ], [ %q8.group.next, %q8.group.done ]
%q8.group.more = icmp ult i32 %q8.group, %q8.groups
br i1 %q8.group.more, label %q8.group.step, label %q8.done
q8.group.step:
%q8.group.first = mul i32 %q8.group, %q8.span
%q8.group.stop.raw = add i32 %q8.group.first, %q8.span
%q8.group.over = icmp ult i32 %q8.blocks, %q8.group.stop.raw
%q8.group.stop = select i1 %q8.group.over, i32 %q8.blocks, i32 %q8.group.stop.raw
br label %q8.extreme.loop
q8.extreme.loop:
%q8.extreme.block = phi i32 [ %q8.group.first, %q8.group.step ], [ %q8.extreme.block.next, %q8.extreme.lane.done ]
%q8.extreme = phi float [ %q8.zero, %q8.group.step ], [ %q8.extreme.acc, %q8.extreme.lane.done ]
%q8.extreme.more = icmp ult i32 %q8.extreme.block, %q8.group.stop
br i1 %q8.extreme.more, label %q8.extreme.step, label %q8.extreme.done
; Each lane walks the block's values at the wave width: one value per lane
; in a wave of 32, every value on a width of one.
q8.extreme.step:
%q8.extreme.term.base = mul i32 %q8.extreme.block, 32
br label %q8.extreme.lane.loop
q8.extreme.lane.loop:
%q8.extreme.v = phi i32 [ %lane, %q8.extreme.step ], [ %q8.extreme.v.next, %q8.extreme.lane.step ]
%q8.extreme.acc = phi float [ %q8.extreme, %q8.extreme.step ], [ %q8.extreme.next, %q8.extreme.lane.step ]
%q8.extreme.lane.more = icmp ult i32 %q8.extreme.v, 32
br i1 %q8.extreme.lane.more, label %q8.extreme.lane.step, label %q8.extreme.lane.done
q8.extreme.lane.step:
%q8.extreme.term = add i32 %q8.extreme.term.base, %q8.extreme.v
%q8.extreme.term.wide = zext i32 %q8.extreme.term to i64
%q8.extreme.offset = mul i64 %q8.extreme.term.wide, %in.length.wide
%q8.extreme.index = add i64 %q8.extreme.offset, %position
%q8.extreme.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %q8.extreme.index
%q8.extreme.model = load float, ptr addrspace(1) %q8.extreme.ptr, align 4
%q8.extreme.value = call float @recipe.decode(float %q8.extreme.model)
%q8.extreme.abs = call float @recipe.state.abs(float %q8.extreme.value)
%q8.extreme.have = call float @recipe.state.abs(float %q8.extreme.acc)
%q8.extreme.larger = call i1 @recipe.state.ogt(float %q8.extreme.abs, float %q8.extreme.have)
%q8.extreme.next = select i1 %q8.extreme.larger, float %q8.extreme.value, float %q8.extreme.acc
%q8.extreme.v.next = add i32 %q8.extreme.v, %width
br label %q8.extreme.lane.loop
q8.extreme.lane.done:
%q8.extreme.block.next = add i32 %q8.extreme.block, 1
br label %q8.extreme.loop
q8.extreme.done:
br label %q8.max.loop
q8.max.loop:
%q8.max.offset = phi i32 [ %q8.width.half, %q8.extreme.done ], [ %q8.max.offset.next, %q8.max.step ]
%q8.max.value = phi float [ %q8.extreme, %q8.extreme.done ], [ %q8.max.next, %q8.max.step ]
%q8.max.more = icmp ugt i32 %q8.max.offset, 0
br i1 %q8.max.more, label %q8.max.step, label %q8.max.done
q8.max.step:
%q8.max.partner.lane = xor i32 %lane, %q8.max.offset
%q8.max.partner.index = mul i32 %q8.max.partner.lane, 4
%q8.max.partner = call float @recipe.wave.partner(float %q8.max.value, i32 %q8.max.partner.index)
%q8.max.partner.abs = call float @recipe.state.abs(float %q8.max.partner)
%q8.max.value.abs = call float @recipe.state.abs(float %q8.max.value)
%q8.max.greater = call i1 @recipe.state.ogt(float %q8.max.partner.abs, float %q8.max.value.abs)
%q8.max.equal = fcmp oeq float %q8.max.partner.abs, %q8.max.value.abs
%q8.max.signed = call i1 @recipe.state.ogt(float %q8.max.partner, float %q8.max.value)
%q8.max.tie = and i1 %q8.max.equal, %q8.max.signed
%q8.max.choose = or i1 %q8.max.greater, %q8.max.tie
%q8.max.next = select i1 %q8.max.choose, float %q8.max.partner, float %q8.max.value
%q8.max.offset.next = udiv i32 %q8.max.offset, 2
br label %q8.max.loop
q8.max.done:
%q8.max.abs = call float @recipe.state.abs(float %q8.max.value)
%q8.nonzero = call i1 @recipe.state.ogt(float %q8.max.abs, float %q8.zero)
%q8.max.safe = select i1 %q8.nonzero, float %q8.max.value, float %q8.one
; Match signed scale and reciprocal before rounding codes.
%q8.levels.negative = call float @recipe.state.neg(float %q8.levels)
%q8.inverse.raw = call float @recipe.state.div(float %q8.levels.negative, float %q8.max.safe)
%q8.d.raw = call float @recipe.state.div(float %q8.one, float %q8.inverse.raw)
%q8.inverse = select i1 %q8.nonzero, float %q8.inverse.raw, float %q8.zero
%q8.d = select i1 %q8.nonzero, float %q8.d.raw, float %q8.zero
br label %q8.code.loop
q8.code.loop:
%q8.code.block = phi i32 [ %q8.group.first, %q8.max.done ], [ %q8.code.block.next, %q8.code.lane.done ]
%q8.code.more = icmp ult i32 %q8.code.block, %q8.group.stop
br i1 %q8.code.more, label %q8.code.step, label %q8.group.done
q8.code.step:
%q8.code.term.base = mul i32 %q8.code.block, 32
%q8.code.block.wide = zext i32 %q8.code.block to i64
%q8.code.block.offset = mul i64 %q8.code.block.wide, %q8.record
%q8.code.block.ptr = getelementptr i8, ptr addrspace(3) %q8.shared, i64 %q8.code.block.offset
%q8.code.owner = icmp eq i32 %lane, 0
br i1 %q8.code.owner, label %q8.code.meta, label %q8.code.lane.loop
q8.code.meta:
store float %q8.d, ptr addrspace(3) %q8.code.block.ptr, align 4
br label %q8.code.lane.loop
q8.code.lane.loop:
%q8.code.v = phi i32 [ %lane, %q8.code.step ], [ %lane, %q8.code.meta ], [ %q8.code.v.next, %q8.code.stored ]
%q8.code.lane.more = icmp ult i32 %q8.code.v, 32
br i1 %q8.code.lane.more, label %q8.code.lane.step, label %q8.code.lane.done
q8.code.lane.step:
%q8.code.term = add i32 %q8.code.term.base, %q8.code.v
%q8.code.term.wide = zext i32 %q8.code.term to i64
%q8.code.offset = mul i64 %q8.code.term.wide, %in.length.wide
%q8.code.index = add i64 %q8.code.offset, %position
%q8.code.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %q8.code.index
%q8.code.model = load float, ptr addrspace(1) %q8.code.ptr, align 4
%q8.code.value = call float @recipe.decode(float %q8.code.model)
%q8.code.scaled = call float @recipe.state.mul(float %q8.code.value, float %q8.inverse)
%q8.code.even = call float @recipe.state.roundeven(float %q8.code.scaled)
%q8.code.int.raw = call i32 @recipe.state.to.s32(float %q8.code.even)
%q8.code.low = icmp slt i32 %q8.code.int.raw, %int.minimum
%q8.code.low.clamped = select i1 %q8.code.low, i32 %int.minimum, i32 %q8.code.int.raw
%q8.code.high = icmp sgt i32 %q8.code.low.clamped, %int.levels
%q8.code.int = select i1 %q8.code.high, i32 %int.levels, i32 %q8.code.low.clamped
br label %q8.code.store
q8.code.store:
%q8.code.v.wide = zext i32 %q8.code.v to i64
%q8.code.ptr.base = getelementptr i8, ptr addrspace(3) %q8.code.block.ptr, i64 4
%q8.code.byte.offset = mul i64 %q8.code.v.wide, %int.code.bytes
%q8.code.byte.ptr = getelementptr i8, ptr addrspace(3) %q8.code.ptr.base, i64 %q8.code.byte.offset
br i1 %int16, label %q8.code.store16, label %q8.code.store8
q8.code.store16:
%q8.code.half = trunc i32 %q8.code.int to i16
store i16 %q8.code.half, ptr addrspace(3) %q8.code.byte.ptr, align 2
br label %q8.code.stored
q8.code.store8:
%q8.code.byte = trunc i32 %q8.code.int to i8
store i8 %q8.code.byte, ptr addrspace(3) %q8.code.byte.ptr, align 1
br label %q8.code.stored
q8.code.stored:
%q8.code.v.next = add i32 %q8.code.v, %width
br label %q8.code.lane.loop
q8.code.lane.done:
%q8.code.block.next = add i32 %q8.code.block, 1
br label %q8.code.loop
q8.group.done:
%q8.group.next = add i32 %q8.group, %waves
br label %q8.group.loop
q8.done:
call void @llvm.nvvm.barrier0()
br label %job.loop
job.loop:
%job = phi i32 [ %group, %stage.check ], [ %group, %stage.done ], [ %group, %q8.done ], [ %job.next, %job.done ]
%job.more = icmp ult i32 %job, %jobs
br i1 %job.more, label %job.step, label %chunk.done
job.step:
%channel.base = mul i32 %job, %waves
%channel = add i32 %channel.base, %wave
%channel.active = icmp ult i32 %channel, %out.channels
%channel.safe = select i1 %channel.active, i32 %channel, i32 0
%channel.wide = zext i32 %channel.safe to i64
%channel.offset = mul i64 %channel.wide, %terms.wide
%row.second = icmp uge i32 %channel.safe, %plane.rows
%row.kind = select i1 %row.second, i32 %plane.kind.1, i32 %plane.kind.0
%row.local.raw = sub i32 %channel.safe, %plane.rows
%row.local = select i1 %row.second, i32 %row.local.raw, i32 %channel.safe
%row.local.wide = zext i32 %row.local to i64
%row.q4 = icmp eq i32 %row.kind, 1
%row.q6 = icmp eq i32 %row.kind, 2
%row.stride = select i1 %row.q4, i64 144, i64 210
%row.blocks = udiv i32 %terms, 256
%row.blocks.wide = zext i32 %row.blocks to i64
%row.bytes = mul i64 %row.blocks.wide, %row.stride
%row.offset = mul i64 %row.local.wide, %row.bytes
%row.plane.base = select i1 %row.second, i64 %plane.base, i64 0
%row.base = add i64 %row.plane.base, %row.offset
%row.q4.on = and i1 %q4.available, %row.q4
%row.q6.on = and i1 %q6.available, %row.q6
; A Q4_K row under a 256-value step sums each block as llama.cpp's Q4_K
; kernels do: the block's codes times scales exactly in i32, then one fma
; per block in block order, the minimums on their own chain, subtracted last.
%q8.is256 = icmp eq i32 %q8.span, 8
%row.q4.block = and i1 %row.q4.on, %q8.is256
br i1 %exact, label %exact.q4.check, label %q4.check
q4.check:
br i1 %row.q4.block, label %q4b.loop, label %q4.check.slices
q4.check.slices:
br i1 %row.q4.on, label %q4.sum.loop, label %q6.check
q4b.loop:
%q4b.block = phi i32 [ 0, %q4.check ], [ %q4b.block.next, %q4b.done ]
%q4b.acc = phi float [ %state.zero, %q4.check ], [ %q4b.acc.next, %q4b.done ]
%q4b.accmin = phi float [ %state.zero, %q4.check ], [ %q4b.accmin.next, %q4b.done ]
%q4b.blocks = udiv i32 %terms, 256
%q4b.more = icmp ult i32 %q4b.block, %q4b.blocks
br i1 %q4b.more, label %q4b.step, label %q4b.exit
q4b.step:
%q4b.block.wide = zext i32 %q4b.block to i64
%q4b.block.bytes = mul i64 %q4b.block.wide, 144
%q4b.byte = add i64 %row.base, %q4b.block.bytes
%q4b.q8.offset = mul i64 %q4b.block.wide, %q8.block.record
%q4b.q8 = getelementptr i8, ptr addrspace(3) %q8.shared, i64 %q4b.q8.offset
br label %q4b.slice.loop
q4b.slice.loop:
; Sixteen slices of sixteen values; llama.cpp folds each quarter of the block
; (two sub-blocks, 64 values) into one exact int and one fma, so the slices
; keep four int sums, one per quarter, and the quarters meet the accumulator
; in order. A quarter's int stays under 2^24, so its float is exact.
%q4b.s = phi i32 [ %lane, %q4b.step ], [ %q4b.s.next, %q4b.slice.step ]
%q4b.dot0 = phi i32 [ 0, %q4b.step ], [ %q4b.dot0.next, %q4b.slice.step ]
%q4b.dot1 = phi i32 [ 0, %q4b.step ], [ %q4b.dot1.next, %q4b.slice.step ]
%q4b.dot2 = phi i32 [ 0, %q4b.step ], [ %q4b.dot2.next, %q4b.slice.step ]
%q4b.dot3 = phi i32 [ 0, %q4b.step ], [ %q4b.dot3.next, %q4b.slice.step ]
%q4b.min0 = phi i32 [ 0, %q4b.step ], [ %q4b.min0.next, %q4b.slice.step ]
%q4b.min1 = phi i32 [ 0, %q4b.step ], [ %q4b.min1.next, %q4b.slice.step ]
%q4b.min2 = phi i32 [ 0, %q4b.step ], [ %q4b.min2.next, %q4b.slice.step ]
%q4b.min3 = phi i32 [ 0, %q4b.step ], [ %q4b.min3.next, %q4b.slice.step ]
%q4b.s.more = icmp ult i32 %q4b.s, 16
br i1 %q4b.s.more, label %q4b.slice.step, label %q4b.slice.done
q4b.slice.step:
%q4b.ints = call i64 @recipe.q4k.ints(ptr addrspace(1) %weights, i64 %q4b.byte, ptr addrspace(3) %q4b.q8, i32 %q4b.s)
%q4b.ints.dot.wide = ashr i64 %q4b.ints, 32
%q4b.ints.dot = trunc i64 %q4b.ints.dot.wide to i32
%q4b.ints.min = trunc i64 %q4b.ints to i32
%q4b.quarter = lshr i32 %q4b.s, 2
%q4b.in0 = icmp eq i32 %q4b.quarter, 0
%q4b.in1 = icmp eq i32 %q4b.quarter, 1
%q4b.in2 = icmp eq i32 %q4b.quarter, 2
%q4b.in3 = icmp eq i32 %q4b.quarter, 3
%q4b.dot0.add = select i1 %q4b.in0, i32 %q4b.ints.dot, i32 0
%q4b.dot1.add = select i1 %q4b.in1, i32 %q4b.ints.dot, i32 0
%q4b.dot2.add = select i1 %q4b.in2, i32 %q4b.ints.dot, i32 0
%q4b.dot3.add = select i1 %q4b.in3, i32 %q4b.ints.dot, i32 0
%q4b.min0.add = select i1 %q4b.in0, i32 %q4b.ints.min, i32 0
%q4b.min1.add = select i1 %q4b.in1, i32 %q4b.ints.min, i32 0
%q4b.min2.add = select i1 %q4b.in2, i32 %q4b.ints.min, i32 0
%q4b.min3.add = select i1 %q4b.in3, i32 %q4b.ints.min, i32 0
%q4b.dot0.next = add i32 %q4b.dot0, %q4b.dot0.add
%q4b.dot1.next = add i32 %q4b.dot1, %q4b.dot1.add
%q4b.dot2.next = add i32 %q4b.dot2, %q4b.dot2.add
%q4b.dot3.next = add i32 %q4b.dot3, %q4b.dot3.add
%q4b.min0.next = add i32 %q4b.min0, %q4b.min0.add
%q4b.min1.next = add i32 %q4b.min1, %q4b.min1.add
%q4b.min2.next = add i32 %q4b.min2, %q4b.min2.add
%q4b.min3.next = add i32 %q4b.min3, %q4b.min3.add
%q4b.s.next = add i32 %q4b.s, %width
br label %q4b.slice.loop
q4b.slice.done:
; The lanes that hold slices meet: an int sum per quarter, exact in any
; order; lanes past the sixteenth hold zero, and every lane ends with all four.
%q4b.red.width.raw = icmp ult i32 %width, 16
%q4b.red.width = select i1 %q4b.red.width.raw, i32 %width, i32 16
%q4b.red.initial = lshr i32 %q4b.red.width, 1
br label %q4b.red.loop
q4b.red.loop:
%q4b.red.offset = phi i32 [ %q4b.red.initial, %q4b.slice.done ], [ %q4b.red.offset.next, %q4b.red.step ]
%q4b.red.dot0 = phi i32 [ %q4b.dot0, %q4b.slice.done ], [ %q4b.red.dot0.next, %q4b.red.step ]
%q4b.red.dot1 = phi i32 [ %q4b.dot1, %q4b.slice.done ], [ %q4b.red.dot1.next, %q4b.red.step ]
%q4b.red.dot2 = phi i32 [ %q4b.dot2, %q4b.slice.done ], [ %q4b.red.dot2.next, %q4b.red.step ]
%q4b.red.dot3 = phi i32 [ %q4b.dot3, %q4b.slice.done ], [ %q4b.red.dot3.next, %q4b.red.step ]
%q4b.red.min0 = phi i32 [ %q4b.min0, %q4b.slice.done ], [ %q4b.red.min0.next, %q4b.red.step ]
%q4b.red.min1 = phi i32 [ %q4b.min1, %q4b.slice.done ], [ %q4b.red.min1.next, %q4b.red.step ]
%q4b.red.min2 = phi i32 [ %q4b.min2, %q4b.slice.done ], [ %q4b.red.min2.next, %q4b.red.step ]
%q4b.red.min3 = phi i32 [ %q4b.min3, %q4b.slice.done ], [ %q4b.red.min3.next, %q4b.red.step ]
%q4b.red.more = icmp ugt i32 %q4b.red.offset, 0
br i1 %q4b.red.more, label %q4b.red.step, label %q4b.red.done
q4b.red.step:
%q4b.red.partner.lane = xor i32 %lane, %q4b.red.offset
%q4b.red.partner.index = mul i32 %q4b.red.partner.lane, 4
%q4b.red.dot0.bits = bitcast i32 %q4b.red.dot0 to float
%q4b.red.dot0.partner.bits = call float @recipe.wave.partner.f32(float %q4b.red.dot0.bits, i32 %q4b.red.partner.index)
%q4b.red.dot0.partner = bitcast float %q4b.red.dot0.partner.bits to i32
%q4b.red.dot0.next = add i32 %q4b.red.dot0, %q4b.red.dot0.partner
%q4b.red.min0.bits = bitcast i32 %q4b.red.min0 to float
%q4b.red.min0.partner.bits = call float @recipe.wave.partner.f32(float %q4b.red.min0.bits, i32 %q4b.red.partner.index)
%q4b.red.min0.partner = bitcast float %q4b.red.min0.partner.bits to i32
%q4b.red.min0.next = add i32 %q4b.red.min0, %q4b.red.min0.partner
%q4b.red.dot1.bits = bitcast i32 %q4b.red.dot1 to float
%q4b.red.dot1.partner.bits = call float @recipe.wave.partner.f32(float %q4b.red.dot1.bits, i32 %q4b.red.partner.index)
%q4b.red.dot1.partner = bitcast float %q4b.red.dot1.partner.bits to i32
%q4b.red.dot1.next = add i32 %q4b.red.dot1, %q4b.red.dot1.partner
%q4b.red.min1.bits = bitcast i32 %q4b.red.min1 to float
%q4b.red.min1.partner.bits = call float @recipe.wave.partner.f32(float %q4b.red.min1.bits, i32 %q4b.red.partner.index)
%q4b.red.min1.partner = bitcast float %q4b.red.min1.partner.bits to i32
%q4b.red.min1.next = add i32 %q4b.red.min1, %q4b.red.min1.partner
%q4b.red.dot2.bits = bitcast i32 %q4b.red.dot2 to float
%q4b.red.dot2.partner.bits = call float @recipe.wave.partner.f32(float %q4b.red.dot2.bits, i32 %q4b.red.partner.index)
%q4b.red.dot2.partner = bitcast float %q4b.red.dot2.partner.bits to i32
%q4b.red.dot2.next = add i32 %q4b.red.dot2, %q4b.red.dot2.partner
%q4b.red.min2.bits = bitcast i32 %q4b.red.min2 to float
%q4b.red.min2.partner.bits = call float @recipe.wave.partner.f32(float %q4b.red.min2.bits, i32 %q4b.red.partner.index)
%q4b.red.min2.partner = bitcast float %q4b.red.min2.partner.bits to i32
%q4b.red.min2.next = add i32 %q4b.red.min2, %q4b.red.min2.partner
%q4b.red.dot3.bits = bitcast i32 %q4b.red.dot3 to float
%q4b.red.dot3.partner.bits = call float @recipe.wave.partner.f32(float %q4b.red.dot3.bits, i32 %q4b.red.partner.index)
%q4b.red.dot3.partner = bitcast float %q4b.red.dot3.partner.bits to i32
%q4b.red.dot3.next = add i32 %q4b.red.dot3, %q4b.red.dot3.partner
%q4b.red.min3.bits = bitcast i32 %q4b.red.min3 to float
%q4b.red.min3.partner.bits = call float @recipe.wave.partner.f32(float %q4b.red.min3.bits, i32 %q4b.red.partner.index)
%q4b.red.min3.partner = bitcast float %q4b.red.min3.partner.bits to i32
%q4b.red.min3.next = add i32 %q4b.red.min3, %q4b.red.min3.partner
%q4b.red.offset.next = lshr i32 %q4b.red.offset, 1
br label %q4b.red.loop
q4b.red.done:
%q4b.d.ptr = getelementptr i8, ptr addrspace(1) %weights, i64 %q4b.byte
%q4b.d.bits = load half, ptr addrspace(1) %q4b.d.ptr, align 2
%q4b.d = call float @recipe.state.from.f16(half %q4b.d.bits)
%q4b.dmin.ptr = getelementptr i8, ptr addrspace(1) %q4b.d.ptr, i64 2
%q4b.dmin.bits = load half, ptr addrspace(1) %q4b.dmin.ptr, align 2
%q4b.dmin = call float @recipe.state.from.f16(half %q4b.dmin.bits)
%q4b.d8 = load float, ptr addrspace(3) %q4b.q8, align 4
%q4b.scale = call float @recipe.state.mul(float %q4b.d, float %q4b.d8)
%q4b.dscale = call float @recipe.state.mul(float %q4b.dmin, float %q4b.d8)
%q4b.dot0.value = call float @recipe.state.from.s32(i32 %q4b.red.dot0)
%q4b.min0.value = call float @recipe.state.from.s32(i32 %q4b.red.min0)
%q4b.acc.q0 = call float @recipe.state.madd(float %q4b.acc, float %q4b.dot0.value, float %q4b.scale)
%q4b.accmin.q0 = call float @recipe.state.madd(float %q4b.accmin, float %q4b.min0.value, float %q4b.dscale)
%q4b.dot1.value = call float @recipe.state.from.s32(i32 %q4b.red.dot1)
%q4b.min1.value = call float @recipe.state.from.s32(i32 %q4b.red.min1)
%q4b.acc.q1 = call float @recipe.state.madd(float %q4b.acc.q0, float %q4b.dot1.value, float %q4b.scale)
%q4b.accmin.q1 = call float @recipe.state.madd(float %q4b.accmin.q0, float %q4b.min1.value, float %q4b.dscale)
%q4b.dot2.value = call float @recipe.state.from.s32(i32 %q4b.red.dot2)
%q4b.min2.value = call float @recipe.state.from.s32(i32 %q4b.red.min2)
%q4b.acc.q2 = call float @recipe.state.madd(float %q4b.acc.q1, float %q4b.dot2.value, float %q4b.scale)
%q4b.accmin.q2 = call float @recipe.state.madd(float %q4b.accmin.q1, float %q4b.min2.value, float %q4b.dscale)
%q4b.dot3.value = call float @recipe.state.from.s32(i32 %q4b.red.dot3)
%q4b.min3.value = call float @recipe.state.from.s32(i32 %q4b.red.min3)
%q4b.acc.q3 = call float @recipe.state.madd(float %q4b.acc.q2, float %q4b.dot3.value, float %q4b.scale)
%q4b.accmin.q3 = call float @recipe.state.madd(float %q4b.accmin.q2, float %q4b.min3.value, float %q4b.dscale)
; llama.cpp feeds a batch's first 4*(N/4) rows through its gemm, four fmas
; per block as above, and the rows past them (and every single-token step)
; through its gemv, the whole block's int in one fma; a row follows the
; kernel its position would meet there. After the last attention llama.cpp
; keeps only the batch's last row, which its gemv folds whole.
%q4b.dot01 = add i32 %q4b.red.dot0, %q4b.red.dot1
%q4b.dot23 = add i32 %q4b.red.dot2, %q4b.red.dot3
%q4b.dot.all = add i32 %q4b.dot01, %q4b.dot23
%q4b.min01 = add i32 %q4b.red.min0, %q4b.red.min1
%q4b.min23 = add i32 %q4b.red.min2, %q4b.red.min3
%q4b.min.all = add i32 %q4b.min01, %q4b.min23
%q4b.dot.all.value = call float @recipe.state.from.s32(i32 %q4b.dot.all)
%q4b.min.all.value = call float @recipe.state.from.s32(i32 %q4b.min.all)
%q4b.acc.whole = call float @recipe.state.madd(float %q4b.acc, float %q4b.dot.all.value, float %q4b.scale)
%q4b.accmin.whole = call float @recipe.state.madd(float %q4b.accmin, float %q4b.min.all.value, float %q4b.dscale)
%q4b.batch.local = sub i32 %position.index, %out.begin
%q4b.batch.rem = and i32 %out.span, 3
%q4b.gemm.end = sub i32 %out.span, %q4b.batch.rem
%q4b.whole.rows = icmp uge i32 %q4b.batch.local, %q4b.gemm.end
%q4b.tail = call i1 @recipe.model.tail(i32 %decode)
%q4b.batch.last = sub i32 %out.span, 1
%q4b.is.last = icmp eq i32 %q4b.batch.local, %q4b.batch.last
%q4b.tail.last = and i1 %q4b.tail, %q4b.is.last
%q4b.whole = or i1 %q4b.whole.rows, %q4b.tail.last
%q4b.acc.next = select i1 %q4b.whole, float %q4b.acc.whole, float %q4b.acc.q3
%q4b.accmin.next = select i1 %q4b.whole, float %q4b.accmin.whole, float %q4b.accmin.q3
br label %q4b.done
q4b.done:
%q4b.block.next = add i32 %q4b.block, 1
br label %q4b.loop
q4b.exit:
%q4b.difference = call float @recipe.state.sub(float %q4b.acc, float %q4b.accmin)
%q4b.owner = icmp eq i32 %lane, 0
%q4b.owned = select i1 %q4b.owner, float %q4b.difference, float %state.zero
%q4b.result = select i1 %channel.active, float %q4b.owned, float %state.zero
br label %sum.done
exact.q4.check:
br i1 %row.q4.on, label %exact.q4.loop, label %exact.q6.check
exact.q4.loop:
%exact.q4.slice = phi i32 [ %lane, %exact.q4.check ], [ %exact.q4.slice.next, %exact.q4.step ]
%exact.q4.sum = phi float [ %state.zero, %exact.q4.check ], [ %exact.q4.sum.next, %exact.q4.step ]
%exact.q4.slices = udiv i32 %chunk.terms, 16
%exact.q4.more = icmp ult i32 %exact.q4.slice, %exact.q4.slices
br i1 %exact.q4.more, label %exact.q4.step, label %exact.q4.done
exact.q4.step:
%exact.q4.block.local = udiv i32 %exact.q4.slice, 16
%exact.q4.block = add i32 %exact.q4.block.local, %chunk.k.blocks
%exact.q4.slice.local = urem i32 %exact.q4.slice, 16
%exact.q4.block.wide = zext i32 %exact.q4.block to i64
%exact.q4.block.bytes = mul i64 %exact.q4.block.wide, 144
%exact.q4.byte.offset = add i64 %row.base, %exact.q4.block.bytes
%exact.q4.loaded = call float @recipe.q4k.exact(ptr addrspace(1) %weights, i64 %exact.q4.byte.offset, ptr addrspace(3) %stage.tile, i32 %exact.q4.slice, i32 %chunk.pitch, i32 %exact.q4.slice.local)
%exact.q4.value = select i1 %channel.active, float %exact.q4.loaded, float %state.zero
%exact.q4.sum.next = call float @recipe.state.add(float %exact.q4.sum, float %exact.q4.value)
%exact.q4.slice.next = add i32 %exact.q4.slice, %width
br label %exact.q4.loop
exact.q4.done:
br label %sum.done
exact.q6.check:
br i1 %row.q6.on, label %exact.q6.loop, label %exact.b32.check
exact.q6.loop:
%exact.q6.slice = phi i32 [ %lane, %exact.q6.check ], [ %exact.q6.slice.next, %exact.q6.step ]
%exact.q6.sum = phi float [ %state.zero, %exact.q6.check ], [ %exact.q6.sum.next, %exact.q6.step ]
%exact.q6.slices = udiv i32 %chunk.terms, 16
%exact.q6.more = icmp ult i32 %exact.q6.slice, %exact.q6.slices
br i1 %exact.q6.more, label %exact.q6.step, label %exact.q6.done
exact.q6.step:
%exact.q6.block.local = udiv i32 %exact.q6.slice, 16
%exact.q6.block = add i32 %exact.q6.block.local, %chunk.k.blocks
%exact.q6.slice.local = urem i32 %exact.q6.slice, 16
%exact.q6.block.wide = zext i32 %exact.q6.block to i64
%exact.q6.block.bytes = mul i64 %exact.q6.block.wide, 210
%exact.q6.byte.offset = add i64 %row.base, %exact.q6.block.bytes
%exact.q6.loaded = call float @recipe.q6k.exact(ptr addrspace(1) %weights, i64 %exact.q6.byte.offset, ptr addrspace(3) %stage.tile, i32 %exact.q6.slice, i32 %chunk.pitch, i32 %exact.q6.slice.local)
%exact.q6.value = select i1 %channel.active, float %exact.q6.loaded, float %state.zero
%exact.q6.sum.next = call float @recipe.state.add(float %exact.q6.sum, float %exact.q6.value)
%exact.q6.slice.next = add i32 %exact.q6.slice, %width
br label %exact.q6.loop
exact.q6.done:
br label %sum.done
exact.b32.check:
br i1 %b32.available, label %exact.b32.loop, label %sum.loop
exact.b32.loop:
%exact.b32.slice = phi i32 [ %lane, %exact.b32.check ], [ %exact.b32.slice.next, %exact.b32.loaded.done ]
%exact.b32.sum = phi float [ %state.zero, %exact.b32.check ], [ %exact.b32.sum.next, %exact.b32.loaded.done ]
%exact.b32.slice.width = select i1 %int32, i32 32, i32 16
%exact.b32.slices = udiv i32 %chunk.terms, %exact.b32.slice.width
%exact.b32.more = icmp ult i32 %exact.b32.slice, %exact.b32.slices
br i1 %exact.b32.more, label %exact.b32.step, label %exact.b32.done
exact.b32.step:
%exact.b32.row.blocks = udiv i32 %terms, 32
%exact.b32.row.blocks.wide = zext i32 %exact.b32.row.blocks to i64
%exact.b32.channel.row = mul i64 %channel.wide, %exact.b32.row.blocks.wide
%exact.b32.block.half = udiv i32 %exact.b32.slice, 2
%exact.b32.block.local = select i1 %int32, i32 %exact.b32.slice, i32 %exact.b32.block.half
%exact.b32.block = add i32 %exact.b32.block.local, %chunk.b32.blocks
%exact.b32.slice.local = urem i32 %exact.b32.slice, 2
%exact.b32.block.wide = zext i32 %exact.b32.block to i64
%exact.b32.block.index = add i64 %exact.b32.channel.row, %exact.b32.block.wide
%exact.b32.byte.offset = mul i64 %exact.b32.block.index, %b32.stride
br i1 %int32, label %exact.b32.load32, label %exact.b32.load16
exact.b32.load32:
%exact.b32.value32 = call float @recipe.block32.fp32(i32 %b32.kind, ptr addrspace(1) %weights, i64 %exact.b32.byte.offset, ptr addrspace(3) %stage.tile, i32 %exact.b32.slice, i32 %chunk.pitch)
br label %exact.b32.loaded.done
exact.b32.load16:
%exact.b32.value16 = call float @recipe.block32.exact(i32 %b32.kind, ptr addrspace(1) %weights, i64 %exact.b32.byte.offset, ptr addrspace(3) %stage.tile, i32 %exact.b32.slice, i32 %chunk.pitch, i32 %exact.b32.slice.local)
br label %exact.b32.loaded.done
exact.b32.loaded.done:
%exact.b32.loaded = phi float [ %exact.b32.value32, %exact.b32.load32 ], [ %exact.b32.value16, %exact.b32.load16 ]
%exact.b32.value = select i1 %channel.active, float %exact.b32.loaded, float %state.zero
%exact.b32.sum.next = call float @recipe.state.add(float %exact.b32.sum, float %exact.b32.value)
%exact.b32.slice.next = add i32 %exact.b32.slice, %width
br label %exact.b32.loop
exact.b32.done:
br label %sum.done
q4.sum.loop:
%q4.slice = phi i32 [ %lane, %q4.check.slices ], [ %q4.slice.next, %q4.slice.ready ]
%q4.sum = phi float [ %state.zero, %q4.check.slices ], [ %q4.sum.next, %q4.slice.ready ]
%q4.slices = udiv i32 %terms, 16
%q4.slice.more = icmp ult i32 %q4.slice, %q4.slices
br i1 %q4.slice.more, label %q4.sum.step, label %q4.sum.done
q4.sum.step:
%q4.block = udiv i32 %q4.slice, 16
%q4.slice.local = urem i32 %q4.slice, 16
%q4.block.wide = zext i32 %q4.block to i64
%q4.block.bytes = mul i64 %q4.block.wide, 144
%q4.byte.offset = add i64 %row.base, %q4.block.bytes
%q4.q8.offset = mul i64 %q4.block.wide, %q8.block.record
%q4.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.shared, i64 %q4.q8.offset
%q4.loaded = call float @recipe.q4k.slice(ptr addrspace(1) %weights, i64 %q4.byte.offset, ptr addrspace(3) %q4.q8.ptr, i32 %q4.slice.local)
%q4.value.active = select i1 %channel.active, float %q4.loaded, float %state.zero
%q4.sum.next = call float @recipe.state.add(float %q4.sum, float %q4.value.active)
%q4.slice.next = add i32 %q4.slice, %width
br label %q4.slice.ready
q4.slice.ready:
br label %q4.sum.loop
q4.sum.done:
br label %sum.done
q6.check:
; A Q6_K row under a 256-value step sums as llama.cpp's Q6_K kernel does:
; eight int lanes per block, lane l holding the four-value words at 4l of
; every 32-value group less 32 times group l's scaled Q8 sums, each lane
; meeting its own float accumulator once per block, the eight accumulators
; adding in a fixed tree at the end.
%row.q6.block = and i1 %row.q6.on, %q8.is256
br i1 %row.q6.block, label %q6b.loop, label %q6.check.slices
q6.check.slices:
br i1 %row.q6.on, label %q6.sum.loop, label %b32.check
q6b.loop:
%q6b.block = phi i32 [ 0, %q6.check ], [ %q6b.block.next, %q6b.done ]
%q6b.f0 = phi float [ %state.zero, %q6.check ], [ %q6b.f0.next, %q6b.done ]
%q6b.f1 = phi float [ %state.zero, %q6.check ], [ %q6b.f1.next, %q6b.done ]
%q6b.f2 = phi float [ %state.zero, %q6.check ], [ %q6b.f2.next, %q6b.done ]
%q6b.f3 = phi float [ %state.zero, %q6.check ], [ %q6b.f3.next, %q6b.done ]
%q6b.f4 = phi float [ %state.zero, %q6.check ], [ %q6b.f4.next, %q6b.done ]
%q6b.f5 = phi float [ %state.zero, %q6.check ], [ %q6b.f5.next, %q6b.done ]
%q6b.f6 = phi float [ %state.zero, %q6.check ], [ %q6b.f6.next, %q6b.done ]
%q6b.f7 = phi float [ %state.zero, %q6.check ], [ %q6b.f7.next, %q6b.done ]
%q6b.blocks = udiv i32 %terms, 256
%q6b.more = icmp ult i32 %q6b.block, %q6b.blocks
br i1 %q6b.more, label %q6b.step, label %q6b.exit
q6b.step:
%q6b.block.wide = zext i32 %q6b.block to i64
%q6b.block.bytes = mul i64 %q6b.block.wide, 210
%q6b.byte = add i64 %row.base, %q6b.block.bytes
%q6b.q8.offset = mul i64 %q6b.block.wide, %q8.block.record
%q6b.q8 = getelementptr i8, ptr addrspace(3) %q8.shared, i64 %q6b.q8.offset
br label %q6b.role.loop
q6b.role.loop:
; Sixteen roles across the lanes: role l under 8 gathers lane l's words,
; role l over 8 gathers group l's scaled Q8 sums.
%q6b.p = phi i32 [ %lane, %q6b.step ], [ %q6b.p.next, %q6b.call.done ]
%q6b.i0 = phi i32 [ 0, %q6b.step ], [ %q6b.i0.next, %q6b.call.done ]
%q6b.i1 = phi i32 [ 0, %q6b.step ], [ %q6b.i1.next, %q6b.call.done ]
%q6b.i2 = phi i32 [ 0, %q6b.step ], [ %q6b.i2.next, %q6b.call.done ]
%q6b.i3 = phi i32 [ 0, %q6b.step ], [ %q6b.i3.next, %q6b.call.done ]
%q6b.i4 = phi i32 [ 0, %q6b.step ], [ %q6b.i4.next, %q6b.call.done ]
%q6b.i5 = phi i32 [ 0, %q6b.step ], [ %q6b.i5.next, %q6b.call.done ]
%q6b.i6 = phi i32 [ 0, %q6b.step ], [ %q6b.i6.next, %q6b.call.done ]
%q6b.i7 = phi i32 [ 0, %q6b.step ], [ %q6b.i7.next, %q6b.call.done ]
%q6b.p.more = icmp ult i32 %q6b.p, 16
br i1 %q6b.p.more, label %q6b.role.step, label %q6b.role.done
q6b.role.step:
%q6b.l = and i32 %q6b.p, 7
%q6b.role = lshr i32 %q6b.p, 3
%q6b.is.sub = icmp eq i32 %q6b.role, 1
%q6b.l.high = lshr i32 %q6b.l, 2
%q6b.l.word = and i32 %q6b.l, 3
%q6b.l.twice = shl i32 %q6b.l, 1
br label %q6b.call.loop
q6b.call.loop:
%q6b.k = phi i32 [ 0, %q6b.role.step ], [ %q6b.k.next, %q6b.call.step ]
%q6b.gathered = phi i32 [ 0, %q6b.role.step ], [ %q6b.gathered.next, %q6b.call.step ]
%q6b.k.more = icmp ult i32 %q6b.k, 8
br i1 %q6b.k.more, label %q6b.call.step, label %q6b.call.done
q6b.call.step:
%q6b.k.twice = shl i32 %q6b.k, 1
%q6b.slice.words = add i32 %q6b.k.twice, %q6b.l.high
%q6b.k.high = lshr i32 %q6b.k, 2
%q6b.k.word = and i32 %q6b.k, 3
%q6b.slice.sums = add i32 %q6b.l.twice, %q6b.k.high
%q6b.slice = select i1 %q6b.is.sub, i32 %q6b.slice.sums, i32 %q6b.slice.words
%q6b.word = select i1 %q6b.is.sub, i32 %q6b.k.word, i32 %q6b.l.word
%q6b.part = call i64 @recipe.q6k.part(ptr addrspace(1) %weights, i64 %q6b.byte, ptr addrspace(3) %q6b.q8, i32 %q6b.slice, i32 %q6b.word)
%q6b.part.dot.wide = ashr i64 %q6b.part, 32
%q6b.part.dot = trunc i64 %q6b.part.dot.wide to i32
%q6b.part.sum = trunc i64 %q6b.part to i32
%q6b.part.sub = mul i32 %q6b.part.sum, -32
%q6b.term = select i1 %q6b.is.sub, i32 %q6b.part.sub, i32 %q6b.part.dot
%q6b.gathered.next = add i32 %q6b.gathered, %q6b.term
%q6b.k.next = add i32 %q6b.k, 1
br label %q6b.call.loop
q6b.call.done:
%q6b.own0 = icmp eq i32 %q6b.l, 0
%q6b.i0.add = select i1 %q6b.own0, i32 %q6b.gathered, i32 0
%q6b.i0.next = add i32 %q6b.i0, %q6b.i0.add
%q6b.own1 = icmp eq i32 %q6b.l, 1
%q6b.i1.add = select i1 %q6b.own1, i32 %q6b.gathered, i32 0
%q6b.i1.next = add i32 %q6b.i1, %q6b.i1.add
%q6b.own2 = icmp eq i32 %q6b.l, 2
%q6b.i2.add = select i1 %q6b.own2, i32 %q6b.gathered, i32 0
%q6b.i2.next = add i32 %q6b.i2, %q6b.i2.add
%q6b.own3 = icmp eq i32 %q6b.l, 3
%q6b.i3.add = select i1 %q6b.own3, i32 %q6b.gathered, i32 0
%q6b.i3.next = add i32 %q6b.i3, %q6b.i3.add
%q6b.own4 = icmp eq i32 %q6b.l, 4
%q6b.i4.add = select i1 %q6b.own4, i32 %q6b.gathered, i32 0
%q6b.i4.next = add i32 %q6b.i4, %q6b.i4.add
%q6b.own5 = icmp eq i32 %q6b.l, 5
%q6b.i5.add = select i1 %q6b.own5, i32 %q6b.gathered, i32 0
%q6b.i5.next = add i32 %q6b.i5, %q6b.i5.add
%q6b.own6 = icmp eq i32 %q6b.l, 6
%q6b.i6.add = select i1 %q6b.own6, i32 %q6b.gathered, i32 0
%q6b.i6.next = add i32 %q6b.i6, %q6b.i6.add
%q6b.own7 = icmp eq i32 %q6b.l, 7
%q6b.i7.add = select i1 %q6b.own7, i32 %q6b.gathered, i32 0
%q6b.i7.next = add i32 %q6b.i7, %q6b.i7.add
%q6b.p.next = add i32 %q6b.p, %width
br label %q6b.role.loop
q6b.role.done:
; The lanes that took roles meet: an int sum per lane, exact in any order;
; lanes past the sixteenth hold zero, and every lane ends with all eight.
%q6b.red.width.raw = icmp ult i32 %width, 16
%q6b.red.width = select i1 %q6b.red.width.raw, i32 %width, i32 16
%q6b.red.initial = lshr i32 %q6b.red.width, 1
br label %q6b.red.loop
q6b.red.loop:
%q6b.red.offset = phi i32 [ %q6b.red.initial, %q6b.role.done ], [ %q6b.red.offset.next, %q6b.red.step ]
%q6b.red.i0 = phi i32 [ %q6b.i0, %q6b.role.done ], [ %q6b.red.i0.next, %q6b.red.step ]
%q6b.red.i1 = phi i32 [ %q6b.i1, %q6b.role.done ], [ %q6b.red.i1.next, %q6b.red.step ]
%q6b.red.i2 = phi i32 [ %q6b.i2, %q6b.role.done ], [ %q6b.red.i2.next, %q6b.red.step ]
%q6b.red.i3 = phi i32 [ %q6b.i3, %q6b.role.done ], [ %q6b.red.i3.next, %q6b.red.step ]
%q6b.red.i4 = phi i32 [ %q6b.i4, %q6b.role.done ], [ %q6b.red.i4.next, %q6b.red.step ]
%q6b.red.i5 = phi i32 [ %q6b.i5, %q6b.role.done ], [ %q6b.red.i5.next, %q6b.red.step ]
%q6b.red.i6 = phi i32 [ %q6b.i6, %q6b.role.done ], [ %q6b.red.i6.next, %q6b.red.step ]
%q6b.red.i7 = phi i32 [ %q6b.i7, %q6b.role.done ], [ %q6b.red.i7.next, %q6b.red.step ]
%q6b.red.more = icmp ugt i32 %q6b.red.offset, 0
br i1 %q6b.red.more, label %q6b.red.step, label %q6b.red.done
q6b.red.step:
%q6b.red.partner.lane = xor i32 %lane, %q6b.red.offset
%q6b.red.partner.index = mul i32 %q6b.red.partner.lane, 4
%q6b.red.i0.bits = bitcast i32 %q6b.red.i0 to float
%q6b.red.i0.partner.bits = call float @recipe.wave.partner.f32(float %q6b.red.i0.bits, i32 %q6b.red.partner.index)
%q6b.red.i0.partner = bitcast float %q6b.red.i0.partner.bits to i32
%q6b.red.i0.next = add i32 %q6b.red.i0, %q6b.red.i0.partner
%q6b.red.i1.bits = bitcast i32 %q6b.red.i1 to float
%q6b.red.i1.partner.bits = call float @recipe.wave.partner.f32(float %q6b.red.i1.bits, i32 %q6b.red.partner.index)
%q6b.red.i1.partner = bitcast float %q6b.red.i1.partner.bits to i32
%q6b.red.i1.next = add i32 %q6b.red.i1, %q6b.red.i1.partner
%q6b.red.i2.bits = bitcast i32 %q6b.red.i2 to float
%q6b.red.i2.partner.bits = call float @recipe.wave.partner.f32(float %q6b.red.i2.bits, i32 %q6b.red.partner.index)
%q6b.red.i2.partner = bitcast float %q6b.red.i2.partner.bits to i32
%q6b.red.i2.next = add i32 %q6b.red.i2, %q6b.red.i2.partner
%q6b.red.i3.bits = bitcast i32 %q6b.red.i3 to float
%q6b.red.i3.partner.bits = call float @recipe.wave.partner.f32(float %q6b.red.i3.bits, i32 %q6b.red.partner.index)
%q6b.red.i3.partner = bitcast float %q6b.red.i3.partner.bits to i32
%q6b.red.i3.next = add i32 %q6b.red.i3, %q6b.red.i3.partner
%q6b.red.i4.bits = bitcast i32 %q6b.red.i4 to float
%q6b.red.i4.partner.bits = call float @recipe.wave.partner.f32(float %q6b.red.i4.bits, i32 %q6b.red.partner.index)
%q6b.red.i4.partner = bitcast float %q6b.red.i4.partner.bits to i32
%q6b.red.i4.next = add i32 %q6b.red.i4, %q6b.red.i4.partner
%q6b.red.i5.bits = bitcast i32 %q6b.red.i5 to float
%q6b.red.i5.partner.bits = call float @recipe.wave.partner.f32(float %q6b.red.i5.bits, i32 %q6b.red.partner.index)
%q6b.red.i5.partner = bitcast float %q6b.red.i5.partner.bits to i32
%q6b.red.i5.next = add i32 %q6b.red.i5, %q6b.red.i5.partner
%q6b.red.i6.bits = bitcast i32 %q6b.red.i6 to float
%q6b.red.i6.partner.bits = call float @recipe.wave.partner.f32(float %q6b.red.i6.bits, i32 %q6b.red.partner.index)
%q6b.red.i6.partner = bitcast float %q6b.red.i6.partner.bits to i32
%q6b.red.i6.next = add i32 %q6b.red.i6, %q6b.red.i6.partner
%q6b.red.i7.bits = bitcast i32 %q6b.red.i7 to float
%q6b.red.i7.partner.bits = call float @recipe.wave.partner.f32(float %q6b.red.i7.bits, i32 %q6b.red.partner.index)
%q6b.red.i7.partner = bitcast float %q6b.red.i7.partner.bits to i32
%q6b.red.i7.next = add i32 %q6b.red.i7, %q6b.red.i7.partner
%q6b.red.offset.next = lshr i32 %q6b.red.offset, 1
br label %q6b.red.loop
q6b.red.done:
%q6b.d.ptr = getelementptr i8, ptr addrspace(1) %weights, i64 %q6b.byte
%q6b.d.offset = getelementptr i8, ptr addrspace(1) %q6b.d.ptr, i64 208
%q6b.d.bits = load half, ptr addrspace(1) %q6b.d.offset, align 2
%q6b.d = call float @recipe.state.from.f16(half %q6b.d.bits)
%q6b.d8 = load float, ptr addrspace(3) %q6b.q8, align 4
%q6b.scale = call float @recipe.state.mul(float %q6b.d8, float %q6b.d)
%q6b.i0.value = call float @recipe.state.from.s32(i32 %q6b.red.i0)
%q6b.f0.next = call float @recipe.state.madd(float %q6b.f0, float %q6b.scale, float %q6b.i0.value)
%q6b.i1.value = call float @recipe.state.from.s32(i32 %q6b.red.i1)
%q6b.f1.next = call float @recipe.state.madd(float %q6b.f1, float %q6b.scale, float %q6b.i1.value)
%q6b.i2.value = call float @recipe.state.from.s32(i32 %q6b.red.i2)
%q6b.f2.next = call float @recipe.state.madd(float %q6b.f2, float %q6b.scale, float %q6b.i2.value)
%q6b.i3.value = call float @recipe.state.from.s32(i32 %q6b.red.i3)
%q6b.f3.next = call float @recipe.state.madd(float %q6b.f3, float %q6b.scale, float %q6b.i3.value)
%q6b.i4.value = call float @recipe.state.from.s32(i32 %q6b.red.i4)
%q6b.f4.next = call float @recipe.state.madd(float %q6b.f4, float %q6b.scale, float %q6b.i4.value)
%q6b.i5.value = call float @recipe.state.from.s32(i32 %q6b.red.i5)
%q6b.f5.next = call float @recipe.state.madd(float %q6b.f5, float %q6b.scale, float %q6b.i5.value)
%q6b.i6.value = call float @recipe.state.from.s32(i32 %q6b.red.i6)
%q6b.f6.next = call float @recipe.state.madd(float %q6b.f6, float %q6b.scale, float %q6b.i6.value)
%q6b.i7.value = call float @recipe.state.from.s32(i32 %q6b.red.i7)
%q6b.f7.next = call float @recipe.state.madd(float %q6b.f7, float %q6b.scale, float %q6b.i7.value)
br label %q6b.done
q6b.done:
%q6b.block.next = add i32 %q6b.block, 1
br label %q6b.loop
q6b.exit:
%q6b.t0 = call float @recipe.state.add(float %q6b.f0, float %q6b.f4)
%q6b.t1 = call float @recipe.state.add(float %q6b.f1, float %q6b.f5)
%q6b.t2 = call float @recipe.state.add(float %q6b.f2, float %q6b.f6)
%q6b.t3 = call float @recipe.state.add(float %q6b.f3, float %q6b.f7)
%q6b.u0 = call float @recipe.state.add(float %q6b.t0, float %q6b.t2)
%q6b.u1 = call float @recipe.state.add(float %q6b.t1, float %q6b.t3)
%q6b.total = call float @recipe.state.add(float %q6b.u0, float %q6b.u1)
%q6b.owner = icmp eq i32 %lane, 0
%q6b.owned = select i1 %q6b.owner, float %q6b.total, float %state.zero
%q6b.result = select i1 %channel.active, float %q6b.owned, float %state.zero
br label %sum.done
q6.sum.loop:
%q6.slice = phi i32 [ %lane, %q6.check.slices ], [ %q6.slice.next, %q6.slice.ready ]
%q6.sum = phi float [ %state.zero, %q6.check.slices ], [ %q6.sum.next, %q6.slice.ready ]
%q6.slices = udiv i32 %terms, 16
%q6.slice.more = icmp ult i32 %q6.slice, %q6.slices
br i1 %q6.slice.more, label %q6.sum.step, label %q6.sum.done
q6.sum.step:
%q6.block = udiv i32 %q6.slice, 16
%q6.slice.local = urem i32 %q6.slice, 16
%q6.block.wide = zext i32 %q6.block to i64
%q6.block.bytes = mul i64 %q6.block.wide, 210
%q6.byte.offset = add i64 %row.base, %q6.block.bytes
%q6.q8.offset = mul i64 %q6.block.wide, %q8.block.record
%q6.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.shared, i64 %q6.q8.offset
%q6.loaded = call float @recipe.q6k.slice(ptr addrspace(1) %weights, i64 %q6.byte.offset, ptr addrspace(3) %q6.q8.ptr, i32 %q6.slice.local)
%q6.value.active = select i1 %channel.active, float %q6.loaded, float %state.zero
%q6.sum.next = call float @recipe.state.add(float %q6.sum, float %q6.value.active)
%q6.slice.next = add i32 %q6.slice, %width
br label %q6.slice.ready
q6.slice.ready:
br label %q6.sum.loop
q6.sum.done:
br label %sum.done
b32.check:
br i1 %b32.available, label %b32.sum.loop, label %sum.loop
b32.sum.loop:
%b32.slice = phi i32 [ %lane, %b32.check ], [ %b32.slice.next, %b32.slice.ready ]
%b32.sum = phi float [ %state.zero, %b32.check ], [ %b32.sum.next, %b32.slice.ready ]
%b32.slice.width = select i1 %int16, i32 32, i32 16
%b32.slices = udiv i32 %terms, %b32.slice.width
%b32.slice.more = icmp ult i32 %b32.slice, %b32.slices
br i1 %b32.slice.more, label %b32.sum.step, label %b32.sum.done
b32.sum.step:
%b32.row.blocks = udiv i32 %terms, 32
%b32.row.blocks.wide = zext i32 %b32.row.blocks to i64
%b32.channel.row = mul i64 %channel.wide, %b32.row.blocks.wide
%b32.block.half = udiv i32 %b32.slice, 2
%b32.block = select i1 %int16, i32 %b32.slice, i32 %b32.block.half
%b32.slice.local = urem i32 %b32.slice, 2
%b32.block.wide = zext i32 %b32.block to i64
%b32.block.index = add i64 %b32.channel.row, %b32.block.wide
%b32.byte.offset = mul i64 %b32.block.index, %b32.stride
%b32.q8.offset = mul i64 %b32.block.wide, %q8.record
%b32.q8.ptr = getelementptr i8, ptr addrspace(3) %q8.shared, i64 %b32.q8.offset
br i1 %int16, label %b32.load16, label %b32.load8
b32.load16:
%b32.value16 = call float @recipe.block32.i16(i32 %b32.kind, ptr addrspace(1) %weights, i64 %b32.byte.offset, ptr addrspace(3) %b32.q8.ptr, i32 %b32.slice.local)
br label %b32.loaded.done
b32.load8:
%b32.value8 = call float @recipe.block32.slice(i32 %b32.kind, ptr addrspace(1) %weights, i64 %b32.byte.offset, ptr addrspace(3) %b32.q8.ptr, i32 %b32.slice.local)
br label %b32.loaded.done
b32.loaded.done:
%b32.loaded = phi float [ %b32.value16, %b32.load16 ], [ %b32.value8, %b32.load8 ]
%b32.value.active = select i1 %channel.active, float %b32.loaded, float %state.zero
%b32.sum.next = call float @recipe.state.add(float %b32.sum, float %b32.value.active)
%b32.slice.next = add i32 %b32.slice, %width
br label %b32.slice.ready
b32.slice.ready:
br label %b32.sum.loop
b32.sum.done:
br label %sum.done
sum.loop:
%k = phi i32 [ %lane, %b32.check ], [ %lane, %exact.b32.check ], [ %k.next, %weight.ready ]
%sum = phi float [ %state.zero, %b32.check ], [ %state.zero, %exact.b32.check ], [ %sum.next, %weight.ready ]
%k.more = icmp ult i32 %k, %terms
br i1 %k.more, label %sum.step, label %sum.done
sum.step:
%k.wide = zext i32 %k to i64
%weight.local.index = add i64 %channel.offset, %k.wide
%weight.decode.index = add i64 %weight.base.wide, %weight.local.index
%weight.packed = icmp ne i32 %decode, 0
br i1 %weight.packed, label %weight.packed.load, label %weight.dense.load
weight.dense.load:
%weight.ptr = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %weight.local.index
%weight.dense.model = load float, ptr addrspace(1) %weight.ptr, align 4
br label %weight.ready
weight.packed.load:
%weight.packed.model = call float @recipe.model.decode(ptr addrspace(1) %weights, i64 %weight.decode.index, i32 %decode)
br label %weight.ready
weight.ready:
%weight.model = phi float [ %weight.dense.model, %weight.dense.load ], [ %weight.packed.model, %weight.packed.load ]
%input.channel = zext i32 %k to i64
%input.offset = mul i64 %input.channel, %in.length.wide
%input.index = add i64 %input.offset, %position
%input.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %input.index
%input.model = load float, ptr addrspace(1) %input.ptr, align 4
%weight.wide = call float @recipe.decode(float %weight.model)
%input.wide = call float @recipe.decode(float %input.model)
%product.raw = call float @recipe.state.mul(float %weight.wide, float %input.wide)
%product = select i1 %channel.active, float %product.raw, float %state.zero
%sum.next = call float @recipe.state.add(float %sum, float %product)
%k.next = add i32 %k, %width
br label %sum.loop
sum.done:
%sum.final = phi float [ %sum, %sum.loop ], [ %q4b.result, %q4b.exit ], [ %q4.sum, %q4.sum.done ], [ %q6.sum, %q6.sum.done ], [ %q6b.result, %q6b.exit ], [ %b32.sum, %b32.sum.done ], [ %exact.q4.sum, %exact.q4.done ], [ %exact.q6.sum, %exact.q6.done ], [ %exact.b32.sum, %exact.b32.done ]
%reduce.offset.initial = udiv i32 %width, 2
br label %reduce.loop
reduce.loop:
%reduce.offset = phi i32 [ %reduce.offset.initial, %sum.done ], [ %reduce.offset.next, %reduce.step ]
%reduced = phi float [ %sum.final, %sum.done ], [ %reduced.next, %reduce.step ]
%reduce.more = icmp ugt i32 %reduce.offset, 0
br i1 %reduce.more, label %reduce.step, label %reduce.done
reduce.step:
%partner.lane = xor i32 %lane, %reduce.offset
%partner.index = mul i32 %partner.lane, 4
%partner = call float @recipe.wave.partner(float %reduced, i32 %partner.index)
%reduced.next = call float @recipe.state.add(float %reduced, float %partner)
%reduce.offset.next = udiv i32 %reduce.offset, 2
br label %reduce.loop
reduce.done:
%owner = icmp eq i32 %lane, 0
%store = and i1 %owner, %channel.active
br i1 %store, label %bias.select, label %job.done
bias.select:
%bias.base = mul i32 %out.channels, %terms
%bias.index = add i32 %bias.base, %channel
%bias.wide.index = zext i32 %bias.index to i64
br i1 %has.bias, label %bias.load, label %bias.zero
bias.load:
%bias.decode.index = add i64 %weight.base.wide, %bias.wide.index
%bias.packed = icmp ne i32 %decode, 0
br i1 %bias.packed, label %bias.packed.load, label %bias.dense.load
bias.dense.load:
%bias.ptr = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %bias.wide.index
%bias.dense.model = load float, ptr addrspace(1) %bias.ptr, align 4
br label %bias.ready
bias.packed.load:
%bias.packed.model = call float @recipe.model.decode(ptr addrspace(1) %weights, i64 %bias.decode.index, i32 %decode)
br label %bias.ready
bias.zero:
%bias.zero.model = call float @recipe.encode(float %state.zero)
br label %bias.ready
bias.ready:
%bias.model = phi float [ %bias.dense.model, %bias.dense.load ], [ %bias.packed.model, %bias.packed.load ], [ %bias.zero.model, %bias.zero ]
%bias.wide = call float @recipe.decode(float %bias.model)
%sum.bias = call float @recipe.state.add(float %reduced, float %bias.wide)
%bias.now = and i1 %has.bias, %chunk.first
%sum.value = select i1 %bias.now, float %sum.bias, float %reduced
%output.channel = zext i32 %channel to i64
%out.length.wide = zext i32 %out.length to i64
%output.channel.base = mul i64 %output.channel, %out.length.wide
%output.index = add i64 %output.channel.base, %position
%output.ptr = getelementptr inbounds float, ptr addrspace(1) %output, i64 %output.index
; A later chunk adds the partial the earlier chunks left in the output; the
; first chunk reads nothing there.
br i1 %chunk.first, label %prior.none, label %prior.load
prior.load:
%prior.model = load float, ptr addrspace(1) %output.ptr, align 4
%prior.wide = call float @recipe.decode(float %prior.model)
%sum.carried = call float @recipe.state.add(float %sum.value, float %prior.wide)
br label %prior.none
prior.none:
%sum.total = phi float [ %sum.value, %bias.ready ], [ %sum.carried, %prior.load ]
%result.model = call float @recipe.encode(float %sum.total)
%result.positive = call i1 @recipe.ogt(float %result.model, float 0.0)
%result.activated = select i1 %result.positive, float %result.model, float 0.0
%relu.now = and i1 %relu, %chunk.last
%result = select i1 %relu.now, float %result.activated, float %result.model
store float %result, ptr addrspace(1) %output.ptr, align 4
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
define internal void @contraction_forward_body(
ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel,
i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode ) #3 { entry:
%one = icmp eq i32 %out.span, 1
%kernel.zero = icmp eq i32 %kernel, 0
%rows.one = icmp eq i32 %rows, 1
%reverse.off = xor i1 %reverse, true
%accumulate.off = xor i1 %accumulate, true
%relu.off = xor i1 %relu, true
%transpose.off = xor i1 %transpose, true
%fast.a = and i1 %one, %kernel.zero
%fast.b = and i1 %fast.a, %rows.one
%fast.c = and i1 %fast.b, %reverse.off
%fast.d = and i1 %fast.c, %accumulate.off
%fast.e = and i1 %fast.d, %relu.off
%fast.f = and i1 %fast.e, %transpose.off
%block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
%width = call i32 @recipe.wavefront.width()
%waves = udiv i32 %block, %width
%waves.ok = icmp ugt i32 %waves, 0
%width.ok = icmp ugt i32 %width, 1
%wave.available = and i1 %waves.ok, %width.ok
; An int sum is an int dot at every position, not only the single-position
; decode: block weights whose dot the wave body has send the whole span there.
%blocked.q4 = call i1 @recipe.model.q4k(i32 %decode)
%blocked.q6 = call i1 @recipe.model.q6k(i32 %decode)
%blocked.kind = call i32 @recipe.model.block32(i32 %decode)
%blocked.b32 = icmp ne i32 %blocked.kind, 0
%blocked.k = or i1 %blocked.q4, %blocked.q6
%blocked.rem256 = urem i32 %in.channels, 256
%blocked.a256 = icmp eq i32 %blocked.rem256, 0
%blocked.rem32 = urem i32 %in.channels, 32
%blocked.a32 = icmp eq i32 %blocked.rem32, 0
%blocked.ok.k = and i1 %blocked.k, %blocked.a256
%blocked.ok.b32 = and i1 %blocked.b32, %blocked.a32
%blocked = or i1 %blocked.ok.k, %blocked.ok.b32
%span.ok = or i1 %one, %blocked
%wave.a = and i1 %span.ok, %kernel.zero
%wave.b = and i1 %wave.a, %rows.one
%wave.c = and i1 %wave.b, %reverse.off
%wave.d = and i1 %wave.c, %accumulate.off
%wave.e = and i1 %wave.d, %relu.off
%wave.f = and i1 %wave.e, %transpose.off
%wave.or.blocked = or i1 %wave.available, %blocked
%wave.fast = and i1 %wave.f, %wave.or.blocked
br i1 %wave.fast, label %wave, label %scalar.check
wave:
call void @contraction_forward_gemv_wave_body(ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel, i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode)
ret void
scalar.check:
br i1 %fast.f, label %scalar, label %gemm
scalar:
call void @contraction_forward_gemv_body(ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel, i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode)
ret void
gemm:
call void @contraction_forward_gemm_body(ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel, i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode)
ret void
}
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


define internal void @contraction_forward_gemm_body(
ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, ptr addrspace(1) %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel,
i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode ) #1 { entry:
; A packed node passes a nonzero decoder selector and keeps its weights in the stored
; representation, so every weight read decodes one element instead of loading one.
%weight.packed = icmp ne i32 %decode, 0 %weight.dense = xor i1 %weight.packed, true
; The running sums live in the arithmetic type for the whole K extent and are
; rounded to the model type once, at the store. Staging the operands in tiles
; therefore cannot move a rounding point.
%sums = alloca [4 x float], align 4 %state.zero = call float @recipe.state.from.u1(i1 false) %lid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x() %group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x() %block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x() %groups = udiv i32 %threads, %block
%in.channels.wide = zext i32 %in.channels to i64 %in.length.wide = zext i32 %in.length to i64 %out.channels.wide = zext i32 %out.channels to i64 %out.length.wide = zext i32 %out.length to i64 %rows.wide = zext i32 %rows to i64 %out.begin.wide = zext i32 %out.begin to i64 %out.span.wide = zext i32 %out.span to i64 %weight.base.wide = add i64 %weight.base, 0
%in.elements = mul i32 %in.channels, %in.length %in.elements.wide = mul i64 %in.channels.wide, %in.length.wide %out.elements.wide = mul i64 %out.channels.wide, %out.length.wide %is.conv = icmp ne i32 %kernel, 0 %span = select i1 %is.conv, i32 %kernel, i32 1 %terms = mul i32 %in.channels, %span %terms.wide = zext i32 %terms to i64 %m.total = mul i32 %rows, %out.span
%m.short = icmp ult i32 %tile.m, %m.total %m.tile.clamped = select i1 %m.short, i32 %tile.m, i32 %m.total %m.tile.empty = icmp eq i32 %m.tile.clamped, 0 %m.tile = select i1 %m.tile.empty, i32 1, i32 %m.tile.clamped %n.short = icmp ult i32 %tile.n, %out.channels %n.tile = select i1 %n.short, i32 %tile.n, i32 %out.channels %k.short = icmp ult i32 %tile.k, %terms %k.tile = select i1 %k.short, i32 %tile.k, i32 %terms
%m.adjusted = add i32 %m.total, %m.tile %m.numerator = sub i32 %m.adjusted, 1 %m.tiles = udiv i32 %m.numerator, %m.tile %n.adjusted = add i32 %out.channels, %n.tile %n.numerator = sub i32 %n.adjusted, 1 %n.tiles = udiv i32 %n.numerator, %n.tile %jobs = mul i32 %m.tiles, %n.tiles br label %job.loop job.loop:
%job = phi i32 [ %group, %entry ], [ %job.next, %job.done ] %job.more = icmp ult i32 %job, %jobs br i1 %job.more, label %job.step, label %exit job.step:
%m.group.short = icmp ult i32 %m.tiles, 4 %m.group.limit = select i1 %m.group.short, i32 %m.tiles, i32 4 %group.width = mul i32 %m.group.limit, %n.tiles %group.index = udiv i32 %job, %group.width %m.group.base = mul i32 %group.index, %m.group.limit %m.group.remaining = sub i32 %m.tiles, %m.group.base %m.group.tail = icmp ult i32 %m.group.remaining, %m.group.limit %m.group.count = select i1 %m.group.tail, i32 %m.group.remaining, i32 %m.group.limit %group.local = urem i32 %job, %group.width %m.group.local = urem i32 %group.local, %m.group.count %m.tile.index = add i32 %m.group.base, %m.group.local %n.tile.index = udiv i32 %group.local, %m.group.count %m.base = mul i32 %m.tile.index, %m.tile %n.base = mul i32 %n.tile.index, %n.tile
%m.remaining = sub i32 %m.total, %m.base %m.partial = icmp ult i32 %m.remaining, %m.tile %m.count = select i1 %m.partial, i32 %m.remaining, i32 %m.tile %n.remaining = sub i32 %out.channels, %n.base %n.partial = icmp ult i32 %n.remaining, %n.tile %n.count = select i1 %n.partial, i32 %n.remaining, i32 %n.tile %m.base.wide = zext i32 %m.base to i64 %n.base.wide = zext i32 %n.base to i64
%m.lanes.adjusted = add i32 %m.count, 2 %m.lanes.numerator = sub i32 %m.lanes.adjusted, 1 %m.lanes = udiv i32 %m.lanes.numerator, 2 %n.lanes.adjusted = add i32 %n.count, 2 %n.lanes.numerator = sub i32 %n.lanes.adjusted, 1 %n.lanes = udiv i32 %n.lanes.numerator, 2
; A lane owns one output position; the lanes left over at the same output
; position each own a share of the K chunks, so a skinny output tile still
; drives the whole workgroup.
%lanes = call i32 @contraction_output_lanes(i32 %m.lanes, i32 %n.lanes, i32 %block)
%k.lanes.raw = udiv i32 %block, %lanes
%k.lanes.some = icmp ugt i32 %k.lanes.raw, 0
%k.lanes = select i1 %k.lanes.some, i32 %k.lanes.raw, i32 1
%active.lanes = mul i32 %lanes, %k.lanes
%lane.active = icmp ult i32 %lid, %active.lanes
%output.lane.raw = urem i32 %lid, %lanes
%output.lane = select i1 %lane.active, i32 %output.lane.raw, i32 0
%lane.k.raw = udiv i32 %lid, %lanes
%lane.k = select i1 %lane.active, i32 %lane.k.raw, i32 0
%lane.owner = icmp eq i32 %lane.k, 0
%lane.store = and i1 %lane.active, %lane.owner
%method.store = call i1 @contraction_vector_store_lane(i1 %lane.store, i32 %lid)
%lane.n = udiv i32 %output.lane, %m.lanes %lane.m = urem i32 %output.lane, %m.lanes
%output.m.base = mul i32 %lane.m, 2 %output.n.base = mul i32 %lane.n, 2 br label %sum.init.loop sum.init.loop:
%sum.init = phi i32 [ 0, %job.step ], [ %sum.init.next, %sum.init.step ] %sum.init.more = icmp ult i32 %sum.init, 4 br i1 %sum.init.more, label %sum.init.step, label %sum.init.done
sum.init.step: %sum.init.ptr = getelementptr [4 x float], ptr %sums, i32 0, i32 %sum.init store float %state.zero, ptr %sum.init.ptr, align 4 %sum.init.next = add i32 %sum.init, 1 br label %sum.init.loop
sum.init.done:
br label %tile.loop
tile.loop:
%term.base = phi i32 [ 0, %sum.init.done ], [ %term.next, %tile.done ] %term.base.wide = zext i32 %term.base to i64 %k.remaining = sub i32 %terms, %term.base %k.partial = icmp ult i32 %k.remaining, %k.tile %k.count = select i1 %k.partial, i32 %k.remaining, i32 %k.tile
%a.project = icmp eq i32 %span, 1
%a.unit = icmp eq i32 %in.length, 1
%a.contiguous = and i1 %a.project, %a.unit
%a.fragment.remainder = urem i32 %k.count, 16
%a.fragment.full = icmp eq i32 %a.fragment.remainder, 0
%a.gate = and i1 %reverse, %relu %a.ungated = xor i1 %a.gate, true %a.vector.shape = and i1 %a.contiguous, %a.fragment.full %a.vector = and i1 %a.vector.shape, %a.ungated
%a.width = select i1 %a.vector, i32 16, i32 1
%a.columns = udiv i32 %k.count, %a.width
%b.fragment.remainder = urem i32 %k.count, 16
%b.fragment.full = icmp eq i32 %b.fragment.remainder, 0 %b.direct = xor i1 %transpose, true %b.contiguous = and i1 %b.fragment.full, %b.direct %b.vector = and i1 %b.contiguous, %weight.dense
%b.width = select i1 %b.vector, i32 16, i32 1
%b.rows = udiv i32 %k.count, %b.width
%a.count = mul i32 %m.count, %a.columns %b.count = mul i32 %n.count, %b.rows %load.count = add i32 %a.count, %b.count br label %load.loop load.loop:
%load = phi i32 [ %lid, %tile.loop ], [ %load.next, %load.advance ] %load.more = icmp ult i32 %load, %load.count br i1 %load.more, label %load.classify, label %load.done load.classify: %load.a = icmp ult i32 %load, %a.count br i1 %load.a, label %load.a.step, label %load.b.step
load.a.step: %a.m = udiv i32 %load, %a.columns %a.column = urem i32 %load, %a.columns %a.k = mul i32 %a.column, %a.width %a.global = add i32 %m.base, %a.m %a.row = udiv i32 %a.global, %out.span %a.position.local = urem i32 %a.global, %out.span %a.position = add i32 %a.position.local, %out.begin %a.row.wide = zext i32 %a.row to i64 %a.position.wide = zext i32 %a.position to i64 %a.row.base = mul i64 %a.row.wide, %in.elements.wide %a.term = add i32 %term.base, %a.k %a.term.wide = zext i32 %a.term to i64
%a.tile.index = call i32 @contraction_vector_a_index(i32 %a.k, i32 %a.m, i32 %tile.m, i32 %tile.k)
br i1 %a.vector, label %load.a.vector, label %load.a.scalar
load.a.vector:
%a.vector.index = add i64 %a.row.base, %a.term.wide
%a.vector.source = getelementptr inbounds float, ptr addrspace(1) %input, i64 %a.vector.index
%a.vector.value = load <16 x float>, ptr addrspace(1) %a.vector.source, align 4
call void @contraction_stage_a_fragment(<16 x float> %a.vector.value, i32 %a.k, i32 %a.m, i32 %tile.m, i32 %tile.k)
br label %load.advance
load.a.scalar:
%a.loaded = call float @contraction_input( ptr addrspace(1) %input, i64 %a.row.base, i32 %a.position, i32 %a.term, i32 %span, i32 %in.length, i1 %is.conv )
br i1 %a.gate, label %load.a.activation, label %load.a.ready
load.a.activation:
%a.activation.channel = mul i64 %a.term.wide, %in.length.wide %a.activation.local = add i64 %a.activation.channel, %a.position.wide %a.activation.index = add i64 %a.row.base, %a.activation.local %a.activation.ptr = getelementptr inbounds float, ptr addrspace(1) %activation, i64 %a.activation.index %a.activation.value = load float, ptr addrspace(1) %a.activation.ptr, align 2 %a.activation.positive = call i1 @recipe.ogt(float %a.activation.value, float 0.0) %a.gated = select i1 %a.activation.positive, float %a.loaded, float 0.0
br label %load.a.ready
load.a.ready:
%a.value = phi float [ %a.loaded, %load.a.scalar ], [ %a.gated, %load.a.activation ]
br label %load.store
load.b.step: %b.local = sub i32 %load, %a.count %b.n = udiv i32 %b.local, %b.rows %b.row = urem i32 %b.local, %b.rows %b.k = mul i32 %b.row, %b.width %b.n.wide = zext i32 %b.n to i64 %b.k.wide = zext i32 %b.k to i64 %b.channel = add i64 %n.base.wide, %b.n.wide %b.channel.base = mul i64 %b.channel, %terms.wide %b.term = add i64 %term.base.wide, %b.k.wide
%b.direct.index = add i64 %b.channel.base, %b.term %b.out.channels.wide = zext i32 %out.channels to i64 %b.transpose.base = mul i64 %b.term, %b.out.channels.wide %b.transpose.index = add i64 %b.transpose.base, %b.channel %b.index = select i1 %transpose, i64 %b.transpose.index, i64 %b.direct.index %b.tile.base = mul i32 %tile.m, %tile.k %b.tile.local = call i32 @contraction_vector_b_index(i32 %b.k, i32 %b.n, i32 %tile.n, i32 %tile.k) %b.tile.index = add i32 %b.tile.base, %b.tile.local
br i1 %b.vector, label %load.b.vector, label %load.b.scalar
load.b.vector:
%b.vector.source = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %b.index
%b.vector.value = load <16 x float>, ptr addrspace(1) %b.vector.source, align 4
call void @contraction_stage_b_terms(<16 x float> %b.vector.value, i32 %b.k, i32 %b.n, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %load.advance
load.b.scalar:
br i1 %weight.packed, label %load.b.packed, label %load.b.direct
load.b.direct:
%b.ptr = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %b.index
%b.loaded = load float, ptr addrspace(1) %b.ptr, align 4
br label %load.b.ready
load.b.packed:
%b.decode.index = add i64 %weight.base.wide, %b.index
%b.decoded = call float @recipe.model.decode(ptr addrspace(1) %weights, i64 %b.decode.index, i32 %decode)
br label %load.b.ready
load.b.ready:
%b.value = phi float [ %b.loaded, %load.b.direct ], [ %b.decoded, %load.b.packed ]
br label %load.store
load.store: %load.value = phi float [ %a.value, %load.a.ready ], [ %b.value, %load.b.ready ] %load.tile.index = phi i32 [ %a.tile.index, %load.a.ready ], [ %b.tile.index, %load.b.ready ] %load.tile.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %load.tile.index store float %load.value, ptr addrspace(3) %load.tile.ptr, align 4
br label %load.advance
load.advance:
%load.next = add i32 %load, %block br label %load.loop load.done:
%load.logical.output.edge = or i1 %m.partial, %n.partial
%load.logical.edge = or i1 %load.logical.output.edge, %k.partial
%load.m.edge = icmp ult i32 %m.count, %tile.m
%load.n.edge = icmp ult i32 %n.count, %tile.n
%load.k.edge = icmp ult i32 %k.count, %tile.k
%load.schedule.output.edge = or i1 %load.m.edge, %load.n.edge
%load.schedule.edge = or i1 %load.schedule.output.edge, %load.k.edge
; Zero whenever the staged tile is not completely filled. The logical counts are
; clamped to the shape, so they miss the case where the tile is wider than the
; whole operand and the unwritten lanes would read uninitialised local memory.
%load.vector.edge = or i1 %load.schedule.edge, %load.logical.edge
br i1 %load.vector.edge, label %load.zero, label %load.ready
load.zero:
call void @contraction_zero_edges(i32 %m.count, i32 %n.count, i32 %k.count, i32 %lid, i32 %block, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %load.ready
load.ready:
call void @llvm.nvvm.barrier0()
call void @contraction_vector_accumulate(ptr %sums, i1 %lane.active, i1 %method.store, i32 %lid, i32 %lane.k, i32 %k.lanes, i32 %output.lane, i32 %lanes, i32 %output.m.base, i32 %output.n.base, i32 %m.count, i32 %n.count, i32 %k.count, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %accumulate.done
accumulate.done:
call void @llvm.nvvm.barrier0()
%term.next = add i32 %term.base, %k.count %term.more = icmp ult i32 %term.next, %terms br i1 %term.more, label %tile.done, label %store.loop tile.done: br label %tile.loop store.loop:
%store.register = phi i32 [ 0, %accumulate.done ], [ %store.register.next, %store.next ] %store.more = icmp ult i32 %store.register, 4 br i1 %store.more, label %store.check, label %job.done
store.check: %store.output.m.raw = call i32 @contraction_vector_output_m(i32 %lid, i32 %store.register, i32 %m.lanes) %store.output.n.raw = call i32 @contraction_vector_output_n(i32 %lid, i32 %store.register, i32 %m.lanes) %store.register.valid = call i1 @contraction_output_register_valid(i32 %store.register)
%store.output.m.valid = icmp ult i32 %store.output.m.raw, %m.count %store.output.n.valid = icmp ult i32 %store.output.n.raw, %n.count %store.output.valid = and i1 %store.output.m.valid, %store.output.n.valid %store.lane.active = and i1 %method.store, %store.output.valid %store.active = and i1 %store.lane.active, %store.register.valid br i1 %store.active, label %store, label %store.next
store: %store.channel = add i32 %n.base, %store.output.n.raw %store.m.global = add i32 %m.base, %store.output.m.raw %store.m.global.wide = zext i32 %store.m.global to i64 %store.span.wide = zext i32 %out.span to i64 %store.row.wide = udiv i64 %store.m.global.wide, %store.span.wide %store.position.local.wide = urem i64 %store.m.global.wide, %store.span.wide %store.begin.wide = zext i32 %out.begin to i64 %store.position.wide = add i64 %store.position.local.wide, %store.begin.wide %store.output.row.base = mul i64 %store.row.wide, %out.elements.wide
%store.channel.wide = zext i32 %store.channel to i64 %store.output.channel.base = mul i64 %store.channel.wide, %out.length.wide %store.output.local = add i64 %store.output.channel.base, %store.position.wide %store.output.index = add i64 %store.output.row.base, %store.output.local %store.output.ptr = getelementptr inbounds float, ptr addrspace(1) %output, i64 %store.output.index
%store.bias.base = mul i64 %out.channels.wide, %terms.wide %store.channel.offset = zext i32 %store.channel to i64 %store.bias.index = add i64 %store.bias.base, %store.channel.offset
br i1 %weight.packed, label %store.bias.packed, label %store.bias.direct
store.bias.direct:
%store.bias.ptr = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %store.bias.index
%store.bias.loaded = load float, ptr addrspace(1) %store.bias.ptr, align 4
br label %store.bias.ready
store.bias.packed:
%store.bias.decode.index = add i64 %weight.base.wide, %store.bias.index
%store.bias.decoded = call float @recipe.model.decode(ptr addrspace(1) %weights, i64 %store.bias.decode.index, i32 %decode)
br label %store.bias.ready
store.bias.ready:
%store.bias = phi float [ %store.bias.loaded, %store.bias.direct ], [ %store.bias.decoded, %store.bias.packed ]
%store.sum.ptr = getelementptr [4 x float], ptr %sums, i32 0, i32 %store.register %store.sum.wide = load float, ptr %store.sum.ptr, align 4 %store.sum = call float @recipe.encode(float %store.sum.wide)
%store.biased = call float @recipe.add(float %store.sum, float %store.bias) %store.raw = select i1 %has.bias, float %store.biased, float %store.sum %store.forward = xor i1 %reverse, true %store.activate = and i1 %relu, %store.forward %store.positive = call i1 @recipe.ogt(float %store.raw, float 0.0) %store.activated = select i1 %store.positive, float %store.raw, float 0.0 %store.result = select i1 %store.activate, float %store.activated, float %store.raw %store.prior = load float, ptr addrspace(1) %store.output.ptr, align 2 %store.accumulated = call float @recipe.add(float %store.prior, float %store.result) %store.value = select i1 %accumulate, float %store.accumulated, float %store.result store float %store.value, ptr addrspace(1) %store.output.ptr, align 4 br label %store.next
store.next: %store.register.next = add i32 %store.register, 1 br label %store.loop job.done: %job.next = add i32 %job, %groups br label %job.loop exit: ret void }

; Rotary embedding over the first %rotated channels of a fused QKV row: inside
; each head the channel pairs (i, i + dims/2) below %dims rotate by
; position * base^(-2i/dims). With %reverse the transpose rotation is added
; into %output, which makes the same body the adjoint pass.
define internal void @rope_body( ptr addrspace(1) %input, ptr addrspace(1) %weights, ptr addrspace(1) %output, i64 %p, i32 %channels, i32 %length,
	i32 %head.width, i32 %dims, i32 %rotated, float %base, float %yarn.mscale, float %yarn.factor,
	float %angle.chain, float %yarn.low, float %yarn.high, i1 %has.factors, i1 %reverse, i1 %pairs, i32 %position.origin ) #1 {
entry: %channels.wide = zext i32 %channels to i64 %length.wide = zext i32 %length to i64
%head.width.wide = zext i32 %head.width to i64 %dims.wide = zext i32 %dims to i64
%rotated.wide = zext i32 %rotated to i64 %per.row = mul i64 %channels.wide, %length.wide
%within = urem i64 %p, %per.row %channel = udiv i64 %within, %length.wide %position = urem i64 %within, %length.wide
%local = urem i64 %channel, %head.width.wide %half = udiv i64 %dims.wide, 2
%input.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %p
%value.model = load float, ptr addrspace(1) %input.ptr, align 4
%value = call float @recipe.decode(float %value.model)
%rotates = icmp ult i64 %channel, %rotated.wide %inside = icmp ult i64 %local, %dims.wide %active = and i1 %rotates, %inside
%zero = call float @recipe.state.from.u1(i1 false) %one = call float @recipe.state.from.u1(i1 true)
%base.wide = call float @recipe.decode(float %base) %mscale.wide = call float @recipe.decode(float %yarn.mscale) %factor.wide = call float @recipe.decode(float %yarn.factor) %low.wide = call float @recipe.decode(float %yarn.low) %high.wide = call float @recipe.decode(float %yarn.high)
%unrotated.model = call float @recipe.encode(float %value)
br i1 %active, label %rotate, label %finish rotate: %upper.halves = icmp uge i64 %local, %half
%local.pair.bit = urem i64 %local, 2 %upper.pairs = icmp eq i64 1, %local.pair.bit
%upper = select i1 %pairs, i1 %upper.pairs, i1 %upper.halves
%local.upper = sub i64 %local, %half %index.halves = select i1 %upper.halves, i64 %local.upper, i64 %local
%index.pairs = udiv i64 %local, 2 %index = select i1 %pairs, i64 %index.pairs, i64 %index.halves
%half.stride = mul i64 %half, %length.wide %stride = select i1 %pairs, i64 %length.wide, i64 %half.stride
%partner.up = add i64 %p, %stride %partner.down = sub i64 %p, %stride
%partner = select i1 %upper, i64 %partner.down, i64 %partner.up
%partner.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %partner
%other.model = load float, ptr addrspace(1) %partner.ptr, align 4
%other = call float @recipe.decode(float %other.model)
%two.index = mul i64 %index, 2 %two.index.i32 = trunc i64 %two.index to i32 %index.i32 = trunc i64 %index to i32 %two.index.value = call float @recipe.state.from.u32(i32 %two.index.i32) %index.value = call float @recipe.state.from.u32(i32 %index.i32)
br i1 %has.factors, label %factor.load, label %factor.one
factor.load:
%factor.ptr = getelementptr inbounds float, ptr addrspace(1) %weights, i64 %index
%factor.model = load float, ptr addrspace(1) %factor.ptr, align 4
%factor.loaded = call float @recipe.decode(float %factor.model)
br label %factor.ready
factor.one:
br label %factor.ready
factor.ready:
%frequency.factor = phi float [ %factor.loaded, %factor.load ], [ %one, %factor.one ]
%dims.value = call float @recipe.state.from.u32(i32 %dims) %ratio = call float @recipe.state.div(float %two.index.value, float %dims.value)
%log.base = call float @recipe.state.log(float %base.wide) %exponent.positive = call float @recipe.state.mul(float %ratio, float %log.base)
%exponent = call float @recipe.state.neg(float %exponent.positive) %frequency.raw = call float @recipe.state.exp(float %exponent)
%frequency.extrap = call float @recipe.state.div(float %frequency.raw, float %frequency.factor)
%yarn.on = call i1 @recipe.state.ogt(float %factor.wide, float %one)
%ramp.span = call float @recipe.state.sub(float %high.wide, float %low.wide)
%ramp.offset = call float @recipe.state.sub(float %index.value, float %low.wide)
%ramp.raw = call float @recipe.state.div(float %ramp.offset, float %ramp.span)
%ramp.low = call i1 @recipe.state.ogt(float %zero, float %ramp.raw)
%ramp.clamped.low = select i1 %ramp.low, float %zero, float %ramp.raw
%ramp.high = call i1 @recipe.state.ogt(float %ramp.clamped.low, float %one)
%ramp = select i1 %ramp.high, float %one, float %ramp.clamped.low
%interpolated = call float @recipe.state.div(float %frequency.extrap, float %factor.wide)
%ramp.inverse = call float @recipe.state.sub(float %one, float %ramp)
%extrapolated.part = call float @recipe.state.mul(float %ramp.inverse, float %frequency.extrap)
%interpolated.part = call float @recipe.state.mul(float %ramp, float %interpolated)
%blended = call float @recipe.state.add(float %extrapolated.part, float %interpolated.part)
%frequency = select i1 %yarn.on, float %blended, float %frequency.extrap
%position.local = trunc i64 %position to i32 %position.i32 = add i32 %position.local, %position.origin %position.value = call float @recipe.state.from.u32(i32 %position.i32) %angle = call float @recipe.state.mul(float %position.value, float %frequency)
%cos = call float @recipe.state.cos(float %angle) %sin = call float @recipe.state.sin(float %angle) %sin.negative = call float @recipe.state.neg(float %sin)
%sin.signed = select i1 %reverse, float %sin.negative, float %sin %sin.signed.negative = call float @recipe.state.neg(float %sin.signed)
%sin.term = select i1 %upper, float %sin.signed, float %sin.signed.negative
%cos.part = call float @recipe.state.mul(float %value, float %cos) %sin.part = call float @recipe.state.mul(float %other, float %sin.term)
%rotated.raw = call float @recipe.state.add(float %cos.part, float %sin.part)
%rotated.direct = call float @recipe.state.mul(float %rotated.raw, float %mscale.wide)
; The chain angle, llama.cpp's rope: the pair's angle is the position times
; base^(-2/dims) taken one product at a time in the state, the yarn blend
; falls on the angle, the cosine and sine each carry the magnitude scale, and
; the rotation is two fused multiply-adds against the libm trig of the CPU.
; Under the chain the base argument already holds base^(-2/dims), taken on
; the host with the CPU's powf so every backend chains the same bits.
%chain.zero = call float @recipe.from.u32(i32 0)
%chain.on = call i1 @recipe.ogt(float %angle.chain, float %chain.zero)
br i1 %chain.on, label %chain, label %finish.direct
chain:
%chain.scale = call float @recipe.state.add(float %base.wide, float %zero)
br label %chain.loop
chain.loop:
%chain.i = phi i64 [ 0, %chain ], [ %chain.i.next, %chain.step ]
%chain.theta = phi float [ %position.value, %chain ], [ %chain.theta.next, %chain.step ]
%chain.more = icmp ult i64 %chain.i, %index
br i1 %chain.more, label %chain.step, label %chain.done
chain.step:
%chain.theta.next = call float @recipe.state.mul(float %chain.theta, float %chain.scale)
%chain.i.next = add i64 %chain.i, 1
br label %chain.loop
chain.done:
%chain.theta.extrap = call float @recipe.state.div(float %chain.theta, float %frequency.factor)
%chain.freq.scale = call float @recipe.state.div(float %one, float %factor.wide)
%chain.interp = call float @recipe.state.mul(float %chain.freq.scale, float %chain.theta.extrap)
%chain.mix = call float @recipe.state.sub(float %one, float %ramp)
%chain.mix.inverse = call float @recipe.state.sub(float %one, float %chain.mix)
%chain.extrap.part = call float @recipe.state.mul(float %chain.theta.extrap, float %chain.mix)
%chain.angle.yarn = call float @recipe.state.madd(float %chain.extrap.part, float %chain.interp, float %chain.mix.inverse)
%chain.angle = select i1 %yarn.on, float %chain.angle.yarn, float %chain.theta.extrap
%chain.cos.raw = call float @recipe.libm.cos(float %chain.angle)
%chain.sin.raw = call float @recipe.libm.sin(float %chain.angle)
%chain.cos = call float @recipe.state.mul(float %chain.cos.raw, float %mscale.wide)
%chain.sin = call float @recipe.state.mul(float %chain.sin.raw, float %mscale.wide)
%chain.sin.negative = call float @recipe.state.neg(float %chain.sin)
%chain.sin.signed = select i1 %reverse, float %chain.sin.negative, float %chain.sin
%chain.sin.signed.negative = call float @recipe.state.neg(float %chain.sin.signed)
%chain.sin.term = select i1 %upper, float %chain.sin.signed, float %chain.sin.signed.negative
%chain.other.part = call float @recipe.state.mul(float %other, float %chain.sin.term)
%chain.lower = call float @recipe.state.madd(float %chain.other.part, float %value, float %chain.cos)
%chain.upper.cos = call float @recipe.state.mul(float %value, float %chain.cos)
%chain.upper = call float @recipe.state.madd(float %chain.upper.cos, float %other, float %chain.sin.signed)
%rotated.chain = select i1 %upper, float %chain.upper, float %chain.lower
br label %finish.direct
finish.direct:
%rotated.value = phi float [ %rotated.direct, %factor.ready ], [ %rotated.chain, %chain.done ]
%rotated.model = call float @recipe.encode(float %rotated.value) br label %finish finish:
%result = phi float [ %unrotated.model, %entry ], [ %rotated.model, %finish.direct ]
%output.ptr = getelementptr inbounds float, ptr addrspace(1) %output, i64 %p
br i1 %reverse, label %accumulate, label %assign accumulate: %prior.model = load float, ptr addrspace(1) %output.ptr, align 4
%prior = call float @recipe.decode(float %prior.model) %result.wide = call float @recipe.decode(float %result) %sum = call float @recipe.state.add(float %prior, float %result.wide) %sum.model = call float @recipe.encode(float %sum) store float %sum.model, ptr addrspace(1) %output.ptr, align 4 ret void
assign: store float %result, ptr addrspace(1) %output.ptr, align 4 ret void }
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


define internal float @attention_tile_dot(i32 %left, i32 %right, i32 %width, i32 %left.base, i32 %right.base) #1 { entry:
%zero = call float @recipe.state.from.u1(i1 false)
br label %channel.loop
channel.loop:
%channel = phi i32 [ 0, %entry ], [ %channel.next, %channel.step ]
%sum = phi float [ %zero, %entry ], [ %sum.next, %channel.step ]
%more = icmp ult i32 %channel, %width
br i1 %more, label %channel.step, label %done
channel.step:
%left.row = mul i32 %left, %width
%left.local = add i32 %left.row, %channel
%left.index = add i32 %left.base, %left.local
%left.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %left.index
%left.value = load float, ptr addrspace(3) %left.ptr, align 4
%right.row = mul i32 %right, %width
%right.local = add i32 %right.row, %channel
%right.index = add i32 %right.base, %right.local
%right.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %right.index
%right.value = load float, ptr addrspace(3) %right.ptr, align 4
%left.wide = call float @recipe.decode(float %left.value)
%right.wide = call float @recipe.decode(float %right.value)
%product = call float @recipe.state.mul(float %left.wide, float %right.wide)
%sum.next = call float @recipe.state.add(float %sum, float %product)
%channel.next = add i32 %channel, 1
br label %channel.loop
done:
ret float %sum
}

define internal float @attention_tile_score(i32 %query, i32 %key, i32 %width, i32 %key.base, float %scale) #1 { entry:
%sum = call float @attention_tile_dot(i32 %query, i32 %key, i32 %width, i32 0, i32 %key.base)
%scale.wide = call float @recipe.decode(float %scale)
%score = call float @recipe.state.div(float %sum, float %scale.wide)
%result = call float @recipe.encode(float %score)
ret float %result
}
define internal void @attention_step_score_store(ptr addrspace(1) %context, i64 %index, float %value) #1 { entry:
%ptr = getelementptr float, ptr addrspace(1) %context, i64 %index
store float %value, ptr addrspace(1) %ptr, align 4
ret void
}
define internal float @attention_step_score_load(ptr addrspace(1) %context, i64 %index) #1 { entry:
%ptr = getelementptr float, ptr addrspace(1) %context, i64 %index
%value = load float, ptr addrspace(1) %ptr, align 4
ret float %value
}
; Whole-grid inference attention for one query. The ordinary context's two
; statistics planes temporarily hold one packed state float per score; the
; dedicated K/V context keeps the settled history in the cache type.
define internal float @attention_step_key_dot(ptr addrspace(3) %query, ptr addrspace(1) %kv.context, i32 %key, i32 %kv.head, i32 %width, i32 %length) #1 {
entry:
%kv.channel.base = mul i32 %kv.head, %width
br label %loop
loop:
%channel = phi i32 [ 0, %entry ], [ %channel.next, %step ]
%sum.0 = phi float [ 0x0000000000000000, %entry ], [ %sum.0.next, %step ]
%sum.1 = phi float [ 0x0000000000000000, %entry ], [ %sum.1.next, %step ]
%sum.2 = phi float [ 0x0000000000000000, %entry ], [ %sum.2.next, %step ]
%sum.3 = phi float [ 0x0000000000000000, %entry ], [ %sum.3.next, %step ]
%sum.4 = phi float [ 0x0000000000000000, %entry ], [ %sum.4.next, %step ]
%sum.5 = phi float [ 0x0000000000000000, %entry ], [ %sum.5.next, %step ]
%sum.6 = phi float [ 0x0000000000000000, %entry ], [ %sum.6.next, %step ]
%sum.7 = phi float [ 0x0000000000000000, %entry ], [ %sum.7.next, %step ]
%sum.8 = phi float [ 0x0000000000000000, %entry ], [ %sum.8.next, %step ]
%sum.9 = phi float [ 0x0000000000000000, %entry ], [ %sum.9.next, %step ]
%sum.10 = phi float [ 0x0000000000000000, %entry ], [ %sum.10.next, %step ]
%sum.11 = phi float [ 0x0000000000000000, %entry ], [ %sum.11.next, %step ]
%sum.12 = phi float [ 0x0000000000000000, %entry ], [ %sum.12.next, %step ]
%sum.13 = phi float [ 0x0000000000000000, %entry ], [ %sum.13.next, %step ]
%sum.14 = phi float [ 0x0000000000000000, %entry ], [ %sum.14.next, %step ]
%sum.15 = phi float [ 0x0000000000000000, %entry ], [ %sum.15.next, %step ]
%more = icmp ult i32 %channel, %width
br i1 %more, label %step, label %done
step:
%channel.0 = add i32 %channel, 0
%channel.1 = add i32 %channel, 1
%channel.2 = add i32 %channel, 2
%channel.3 = add i32 %channel, 3
%channel.4 = add i32 %channel, 4
%channel.5 = add i32 %channel, 5
%channel.6 = add i32 %channel, 6
%channel.7 = add i32 %channel, 7
%channel.8 = add i32 %channel, 8
%channel.9 = add i32 %channel, 9
%channel.10 = add i32 %channel, 10
%channel.11 = add i32 %channel, 11
%channel.12 = add i32 %channel, 12
%channel.13 = add i32 %channel, 13
%channel.14 = add i32 %channel, 14
%channel.15 = add i32 %channel, 15
%active.0 = icmp ult i32 %channel.0, %width
%active.1 = icmp ult i32 %channel.1, %width
%active.2 = icmp ult i32 %channel.2, %width
%active.3 = icmp ult i32 %channel.3, %width
%active.4 = icmp ult i32 %channel.4, %width
%active.5 = icmp ult i32 %channel.5, %width
%active.6 = icmp ult i32 %channel.6, %width
%active.7 = icmp ult i32 %channel.7, %width
%active.8 = icmp ult i32 %channel.8, %width
%active.9 = icmp ult i32 %channel.9, %width
%active.10 = icmp ult i32 %channel.10, %width
%active.11 = icmp ult i32 %channel.11, %width
%active.12 = icmp ult i32 %channel.12, %width
%active.13 = icmp ult i32 %channel.13, %width
%active.14 = icmp ult i32 %channel.14, %width
%active.15 = icmp ult i32 %channel.15, %width
%safe.0 = select i1 %active.0, i32 %channel.0, i32 0
%safe.1 = select i1 %active.1, i32 %channel.1, i32 0
%safe.2 = select i1 %active.2, i32 %channel.2, i32 0
%safe.3 = select i1 %active.3, i32 %channel.3, i32 0
%safe.4 = select i1 %active.4, i32 %channel.4, i32 0
%safe.5 = select i1 %active.5, i32 %channel.5, i32 0
%safe.6 = select i1 %active.6, i32 %channel.6, i32 0
%safe.7 = select i1 %active.7, i32 %channel.7, i32 0
%safe.8 = select i1 %active.8, i32 %channel.8, i32 0
%safe.9 = select i1 %active.9, i32 %channel.9, i32 0
%safe.10 = select i1 %active.10, i32 %channel.10, i32 0
%safe.11 = select i1 %active.11, i32 %channel.11, i32 0
%safe.12 = select i1 %active.12, i32 %channel.12, i32 0
%safe.13 = select i1 %active.13, i32 %channel.13, i32 0
%safe.14 = select i1 %active.14, i32 %channel.14, i32 0
%safe.15 = select i1 %active.15, i32 %channel.15, i32 0
%q.0.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.0
%q.1.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.1
%q.2.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.2
%q.3.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.3
%q.4.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.4
%q.5.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.5
%q.6.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.6
%q.7.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.7
%q.8.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.8
%q.9.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.9
%q.10.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.10
%q.11.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.11
%q.12.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.12
%q.13.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.13
%q.14.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.14
%q.15.ptr = getelementptr float, ptr addrspace(3) %query, i32 %safe.15
%q.0.raw = load float, ptr addrspace(3) %q.0.ptr, align 4
%q.1.raw = load float, ptr addrspace(3) %q.1.ptr, align 4
%q.2.raw = load float, ptr addrspace(3) %q.2.ptr, align 4
%q.3.raw = load float, ptr addrspace(3) %q.3.ptr, align 4
%q.4.raw = load float, ptr addrspace(3) %q.4.ptr, align 4
%q.5.raw = load float, ptr addrspace(3) %q.5.ptr, align 4
%q.6.raw = load float, ptr addrspace(3) %q.6.ptr, align 4
%q.7.raw = load float, ptr addrspace(3) %q.7.ptr, align 4
%q.8.raw = load float, ptr addrspace(3) %q.8.ptr, align 4
%q.9.raw = load float, ptr addrspace(3) %q.9.ptr, align 4
%q.10.raw = load float, ptr addrspace(3) %q.10.ptr, align 4
%q.11.raw = load float, ptr addrspace(3) %q.11.ptr, align 4
%q.12.raw = load float, ptr addrspace(3) %q.12.ptr, align 4
%q.13.raw = load float, ptr addrspace(3) %q.13.ptr, align 4
%q.14.raw = load float, ptr addrspace(3) %q.14.ptr, align 4
%q.15.raw = load float, ptr addrspace(3) %q.15.ptr, align 4
%q.0 = select i1 %active.0, float %q.0.raw, float 0x0000000000000000
%q.1 = select i1 %active.1, float %q.1.raw, float 0x0000000000000000
%q.2 = select i1 %active.2, float %q.2.raw, float 0x0000000000000000
%q.3 = select i1 %active.3, float %q.3.raw, float 0x0000000000000000
%q.4 = select i1 %active.4, float %q.4.raw, float 0x0000000000000000
%q.5 = select i1 %active.5, float %q.5.raw, float 0x0000000000000000
%q.6 = select i1 %active.6, float %q.6.raw, float 0x0000000000000000
%q.7 = select i1 %active.7, float %q.7.raw, float 0x0000000000000000
%q.8 = select i1 %active.8, float %q.8.raw, float 0x0000000000000000
%q.9 = select i1 %active.9, float %q.9.raw, float 0x0000000000000000
%q.10 = select i1 %active.10, float %q.10.raw, float 0x0000000000000000
%q.11 = select i1 %active.11, float %q.11.raw, float 0x0000000000000000
%q.12 = select i1 %active.12, float %q.12.raw, float 0x0000000000000000
%q.13 = select i1 %active.13, float %q.13.raw, float 0x0000000000000000
%q.14 = select i1 %active.14, float %q.14.raw, float 0x0000000000000000
%q.15 = select i1 %active.15, float %q.15.raw, float 0x0000000000000000
%key.0.channel = add i32 %kv.channel.base, %safe.0
%key.1.channel = add i32 %kv.channel.base, %safe.1
%key.2.channel = add i32 %kv.channel.base, %safe.2
%key.3.channel = add i32 %kv.channel.base, %safe.3
%key.4.channel = add i32 %kv.channel.base, %safe.4
%key.5.channel = add i32 %kv.channel.base, %safe.5
%key.6.channel = add i32 %kv.channel.base, %safe.6
%key.7.channel = add i32 %kv.channel.base, %safe.7
%key.8.channel = add i32 %kv.channel.base, %safe.8
%key.9.channel = add i32 %kv.channel.base, %safe.9
%key.10.channel = add i32 %kv.channel.base, %safe.10
%key.11.channel = add i32 %kv.channel.base, %safe.11
%key.12.channel = add i32 %kv.channel.base, %safe.12
%key.13.channel = add i32 %kv.channel.base, %safe.13
%key.14.channel = add i32 %kv.channel.base, %safe.14
%key.15.channel = add i32 %kv.channel.base, %safe.15
%key.0.base = mul i32 %key.0.channel, %length
%key.1.base = mul i32 %key.1.channel, %length
%key.2.base = mul i32 %key.2.channel, %length
%key.3.base = mul i32 %key.3.channel, %length
%key.4.base = mul i32 %key.4.channel, %length
%key.5.base = mul i32 %key.5.channel, %length
%key.6.base = mul i32 %key.6.channel, %length
%key.7.base = mul i32 %key.7.channel, %length
%key.8.base = mul i32 %key.8.channel, %length
%key.9.base = mul i32 %key.9.channel, %length
%key.10.base = mul i32 %key.10.channel, %length
%key.11.base = mul i32 %key.11.channel, %length
%key.12.base = mul i32 %key.12.channel, %length
%key.13.base = mul i32 %key.13.channel, %length
%key.14.base = mul i32 %key.14.channel, %length
%key.15.base = mul i32 %key.15.channel, %length
%key.0.index = add i32 %key.0.base, %key
%key.1.index = add i32 %key.1.base, %key
%key.2.index = add i32 %key.2.base, %key
%key.3.index = add i32 %key.3.base, %key
%key.4.index = add i32 %key.4.base, %key
%key.5.index = add i32 %key.5.base, %key
%key.6.index = add i32 %key.6.base, %key
%key.7.index = add i32 %key.7.base, %key
%key.8.index = add i32 %key.8.base, %key
%key.9.index = add i32 %key.9.base, %key
%key.10.index = add i32 %key.10.base, %key
%key.11.index = add i32 %key.11.base, %key
%key.12.index = add i32 %key.12.base, %key
%key.13.index = add i32 %key.13.base, %key
%key.14.index = add i32 %key.14.base, %key
%key.15.index = add i32 %key.15.base, %key
%key.0.wide = zext i32 %key.0.index to i64
%key.1.wide = zext i32 %key.1.index to i64
%key.2.wide = zext i32 %key.2.index to i64
%key.3.wide = zext i32 %key.3.index to i64
%key.4.wide = zext i32 %key.4.index to i64
%key.5.wide = zext i32 %key.5.index to i64
%key.6.wide = zext i32 %key.6.index to i64
%key.7.wide = zext i32 %key.7.index to i64
%key.8.wide = zext i32 %key.8.index to i64
%key.9.wide = zext i32 %key.9.index to i64
%key.10.wide = zext i32 %key.10.index to i64
%key.11.wide = zext i32 %key.11.index to i64
%key.12.wide = zext i32 %key.12.index to i64
%key.13.wide = zext i32 %key.13.index to i64
%key.14.wide = zext i32 %key.14.index to i64
%key.15.wide = zext i32 %key.15.index to i64
%key.0.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.0.wide
%key.1.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.1.wide
%key.2.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.2.wide
%key.3.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.3.wide
%key.4.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.4.wide
%key.5.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.5.wide
%key.6.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.6.wide
%key.7.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.7.wide
%key.8.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.8.wide
%key.9.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.9.wide
%key.10.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.10.wide
%key.11.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.11.wide
%key.12.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.12.wide
%key.13.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.13.wide
%key.14.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.14.wide
%key.15.ptr = getelementptr float, ptr addrspace(1) %kv.context, i64 %key.15.wide
%key.0.load = load float, ptr addrspace(1) %key.0.ptr, align 4
%key.1.load = load float, ptr addrspace(1) %key.1.ptr, align 4
%key.2.load = load float, ptr addrspace(1) %key.2.ptr, align 4
%key.3.load = load float, ptr addrspace(1) %key.3.ptr, align 4
%key.4.load = load float, ptr addrspace(1) %key.4.ptr, align 4
%key.5.load = load float, ptr addrspace(1) %key.5.ptr, align 4
%key.6.load = load float, ptr addrspace(1) %key.6.ptr, align 4
%key.7.load = load float, ptr addrspace(1) %key.7.ptr, align 4
%key.8.load = load float, ptr addrspace(1) %key.8.ptr, align 4
%key.9.load = load float, ptr addrspace(1) %key.9.ptr, align 4
%key.10.load = load float, ptr addrspace(1) %key.10.ptr, align 4
%key.11.load = load float, ptr addrspace(1) %key.11.ptr, align 4
%key.12.load = load float, ptr addrspace(1) %key.12.ptr, align 4
%key.13.load = load float, ptr addrspace(1) %key.13.ptr, align 4
%key.14.load = load float, ptr addrspace(1) %key.14.ptr, align 4
%key.15.load = load float, ptr addrspace(1) %key.15.ptr, align 4
%key.0.raw = call float @recipe.kv.to.state(float %key.0.load)
%key.1.raw = call float @recipe.kv.to.state(float %key.1.load)
%key.2.raw = call float @recipe.kv.to.state(float %key.2.load)
%key.3.raw = call float @recipe.kv.to.state(float %key.3.load)
%key.4.raw = call float @recipe.kv.to.state(float %key.4.load)
%key.5.raw = call float @recipe.kv.to.state(float %key.5.load)
%key.6.raw = call float @recipe.kv.to.state(float %key.6.load)
%key.7.raw = call float @recipe.kv.to.state(float %key.7.load)
%key.8.raw = call float @recipe.kv.to.state(float %key.8.load)
%key.9.raw = call float @recipe.kv.to.state(float %key.9.load)
%key.10.raw = call float @recipe.kv.to.state(float %key.10.load)
%key.11.raw = call float @recipe.kv.to.state(float %key.11.load)
%key.12.raw = call float @recipe.kv.to.state(float %key.12.load)
%key.13.raw = call float @recipe.kv.to.state(float %key.13.load)
%key.14.raw = call float @recipe.kv.to.state(float %key.14.load)
%key.15.raw = call float @recipe.kv.to.state(float %key.15.load)
%key.0 = select i1 %active.0, float %key.0.raw, float 0x0000000000000000
%key.1 = select i1 %active.1, float %key.1.raw, float 0x0000000000000000
%key.2 = select i1 %active.2, float %key.2.raw, float 0x0000000000000000
%key.3 = select i1 %active.3, float %key.3.raw, float 0x0000000000000000
%key.4 = select i1 %active.4, float %key.4.raw, float 0x0000000000000000
%key.5 = select i1 %active.5, float %key.5.raw, float 0x0000000000000000
%key.6 = select i1 %active.6, float %key.6.raw, float 0x0000000000000000
%key.7 = select i1 %active.7, float %key.7.raw, float 0x0000000000000000
%key.8 = select i1 %active.8, float %key.8.raw, float 0x0000000000000000
%key.9 = select i1 %active.9, float %key.9.raw, float 0x0000000000000000
%key.10 = select i1 %active.10, float %key.10.raw, float 0x0000000000000000
%key.11 = select i1 %active.11, float %key.11.raw, float 0x0000000000000000
%key.12 = select i1 %active.12, float %key.12.raw, float 0x0000000000000000
%key.13 = select i1 %active.13, float %key.13.raw, float 0x0000000000000000
%key.14 = select i1 %active.14, float %key.14.raw, float 0x0000000000000000
%key.15 = select i1 %active.15, float %key.15.raw, float 0x0000000000000000
%sum.0.next = call float @recipe.state.madd(float %sum.0, float %q.0, float %key.0)
%sum.1.next = call float @recipe.state.madd(float %sum.1, float %q.1, float %key.1)
%sum.2.next = call float @recipe.state.madd(float %sum.2, float %q.2, float %key.2)
%sum.3.next = call float @recipe.state.madd(float %sum.3, float %q.3, float %key.3)
%sum.4.next = call float @recipe.state.madd(float %sum.4, float %q.4, float %key.4)
%sum.5.next = call float @recipe.state.madd(float %sum.5, float %q.5, float %key.5)
%sum.6.next = call float @recipe.state.madd(float %sum.6, float %q.6, float %key.6)
%sum.7.next = call float @recipe.state.madd(float %sum.7, float %q.7, float %key.7)
%sum.8.next = call float @recipe.state.madd(float %sum.8, float %q.8, float %key.8)
%sum.9.next = call float @recipe.state.madd(float %sum.9, float %q.9, float %key.9)
%sum.10.next = call float @recipe.state.madd(float %sum.10, float %q.10, float %key.10)
%sum.11.next = call float @recipe.state.madd(float %sum.11, float %q.11, float %key.11)
%sum.12.next = call float @recipe.state.madd(float %sum.12, float %q.12, float %key.12)
%sum.13.next = call float @recipe.state.madd(float %sum.13, float %q.13, float %key.13)
%sum.14.next = call float @recipe.state.madd(float %sum.14, float %q.14, float %key.14)
%sum.15.next = call float @recipe.state.madd(float %sum.15, float %q.15, float %key.15)
%channel.next = add i32 %channel, 16
br label %loop
done:
%sum.89 = call float @recipe.state.add(float %sum.8, float %sum.9)
%sum.1011 = call float @recipe.state.add(float %sum.10, float %sum.11)
%sum.1213 = call float @recipe.state.add(float %sum.12, float %sum.13)
%sum.1415 = call float @recipe.state.add(float %sum.14, float %sum.15)
%sum.89.1011 = call float @recipe.state.add(float %sum.89, float %sum.1011)
%sum.1213.1415 = call float @recipe.state.add(float %sum.1213, float %sum.1415)
%sum.8to15 = call float @recipe.state.add(float %sum.89.1011, float %sum.1213.1415)
%sum.01 = call float @recipe.state.add(float %sum.0, float %sum.1)
%sum.23 = call float @recipe.state.add(float %sum.2, float %sum.3)
%sum.45 = call float @recipe.state.add(float %sum.4, float %sum.5)
%sum.67 = call float @recipe.state.add(float %sum.6, float %sum.7)
%sum.0123 = call float @recipe.state.add(float %sum.01, float %sum.23)
%sum.4567 = call float @recipe.state.add(float %sum.45, float %sum.67)
%sum.0to7 = call float @recipe.state.add(float %sum.0123, float %sum.4567)
%sum = call float @recipe.state.add(float %sum.0to7, float %sum.8to15)
ret float %sum
}
define internal i64 @recipe.window.index(i64 %index, i32 %length, i32 %pitch, i32 %origin) #1 {
entry:
	%length.wide = zext i32 %length to i64
	%pitch.wide = zext i32 %pitch to i64
	%origin.wide = zext i32 %origin to i64
	%channel = udiv i64 %index, %length.wide
	%position = urem i64 %index, %length.wide
	%channel.scaled = mul i64 %channel, %pitch.wide
	%position.shifted = sub i64 %position, %origin.wide
	%result = add i64 %channel.scaled, %position.shifted
	ret i64 %result
}
define internal void @attention_forward_step_body(
ptr addrspace(1) nocapture readonly %input, ptr addrspace(1) nocapture writeonly %output,
ptr addrspace(1) %context, ptr addrspace(1) %kv.context,
i32 %from, i32 %heads, i32 %channels, i32 %position, i32 %kv.heads, i32 %threads, i32 %buffer.length, i32 %buffer.origin, i32 %select.block, i32 %index.width) #3 {
entry:
%lid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
%group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
%block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
%global = mul i32 %group, %block
%global.id = add i32 %global, %lid
%length = udiv i32 %from, %channels
%width = udiv i32 %channels, %heads
%kv.group = udiv i32 %heads, %kv.heads
%kv.channels = mul i32 %kv.heads, %width
%kv.plane = mul i32 %kv.channels, %length
%reached = add i32 %position, 1
; With a selection block, the indexer's flags keep some blocks of keys for
; this query; they sit past the statistics and the block representatives.
%select.on = icmp ne i32 %select.block, 0
%select.divisor = select i1 %select.on, i32 %select.block, i32 1
%select.blocks.over = add i32 %length, %select.divisor
%select.blocks.less = sub i32 %select.blocks.over, 1
%select.blocks = udiv i32 %select.blocks.less, %select.divisor
%select.statistics = mul i32 %heads, %length
%select.representatives = mul i32 %select.statistics, 2
%select.representative.total = mul i32 %select.blocks, %index.width
%select.base = add i32 %select.representatives, %select.representative.total
%select.base.wide = zext i32 %select.base to i64
%wave.width = call i32 @recipe.wavefront.width()
%wave = udiv i32 %lid, %wave.width
%lane = urem i32 %lid, %wave.width
%waves = udiv i32 %block, %wave.width
%global.wave = udiv i32 %global.id, %wave.width
%global.waves = udiv i32 %threads, %wave.width
%width.float = call float @recipe.state.from.u32(i32 %width)
%scale = call float @recipe.state.sqrt(float %width.float)
; The running maximum starts below every score: minus infinity from the
; state's own division, so no literal names a type.
%floor.one = call float @recipe.state.from.u1(i1 true)
%floor.zero = call float @recipe.state.from.u1(i1 false)
%floor.minus = call float @recipe.state.neg(float %floor.one)
%score.floor = call float @recipe.state.div(float %floor.minus, float %floor.zero)
%wave.half.start = lshr i32 %wave.width, 1
%maximum.global.index = add i32 %waves, 0
%denominator.global.index = add i32 %waves, 1
%tile.base = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 0
%tile.float = bitcast ptr addrspace(3) %tile.base to ptr addrspace(3)
%maximum.global.ptr = getelementptr float, ptr addrspace(3) %tile.float, i32 %maximum.global.index
%denominator.global.ptr = getelementptr float, ptr addrspace(3) %tile.float, i32 %denominator.global.index
br label %cache.loop
cache.loop:
%cache.channel = phi i32 [ %global.id, %entry ], [ %cache.channel.next, %cache.step ]
%cache.more = icmp ult i32 %cache.channel, %kv.channels
br i1 %cache.more, label %cache.step, label %cache.done
cache.step:
%cache.channel.base = mul i32 %cache.channel, %length
%cache.position.index = add i32 %cache.channel.base, %position
%cache.position.wide = zext i32 %cache.position.index to i64
%cache.key.source.index = add i32 %from, %cache.position.index
%cache.key.source.wide = zext i32 %cache.key.source.index to i64
%cache.key.source.phys = call i64 @recipe.window.index(i64 %cache.key.source.wide, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%cache.key.source.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %cache.key.source.phys
%cache.key.value = load float, ptr addrspace(1) %cache.key.source.ptr, align 4
%cache.value.base = add i32 %from, %kv.plane
%cache.value.source.index = add i32 %cache.value.base, %cache.position.index
%cache.value.source.wide = zext i32 %cache.value.source.index to i64
%cache.value.source.phys = call i64 @recipe.window.index(i64 %cache.value.source.wide, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%cache.value.source.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %cache.value.source.phys
%cache.value.value = load float, ptr addrspace(1) %cache.value.source.ptr, align 4
%cache.key.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %cache.position.wide
%cache.key.kv = call float @recipe.kv.encode(float %cache.key.value)
store float %cache.key.kv, ptr addrspace(1) %cache.key.ptr, align 4
%cache.value.index = add i32 %kv.plane, %cache.position.index
%cache.value.wide = zext i32 %cache.value.index to i64
%cache.value.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %cache.value.wide
%cache.value.kv = call float @recipe.kv.encode(float %cache.value.value)
store float %cache.value.kv, ptr addrspace(1) %cache.value.ptr, align 4
%cache.channel.next = add i32 %cache.channel, %threads
br label %cache.loop
cache.done:
call void @grid_barrier(i32 %threads)
; Each workgroup scores one head per round; every workgroup runs the same
; number of rounds, so a grid with fewer workgroups than heads reaches every
; head and the grid barriers between phases stay uniform.
%groups = udiv i32 %threads, %block
%rounds.span = add i32 %heads, %groups
%rounds.full = sub i32 %rounds.span, 1
%rounds = udiv i32 %rounds.full, %groups
br label %head.loop
head.loop:
%round = phi i32 [ 0, %cache.done ], [ %round.next, %probability.done ]
%head.more = icmp ult i32 %round, %rounds
br i1 %head.more, label %head.start, label %head.done
head.start:
%round.offset = mul i32 %round, %groups
%head = add i32 %group, %round.offset
br label %score.tile.loop
score.tile.loop:
%score.tile.base = phi i32 [ 0, %head.start ], [ %score.tile.next, %score.tile.advance ]
%score.group.active = icmp ult i32 %head, %heads
%score.tile.limit = icmp ult i32 %score.tile.base, %reached
%score.tile.more = and i1 %score.group.active, %score.tile.limit
br i1 %score.tile.more, label %score.query.copy.loop, label %score.done
score.query.copy.loop:
%score.query.channel = phi i32 [ %lid, %score.tile.loop ], [ %score.query.channel.next, %score.query.copy.step ]
%score.query.channel.more = icmp ult i32 %score.query.channel, %width
br i1 %score.query.channel.more, label %score.query.copy.step, label %score.query.copy.done
score.query.copy.step:
%score.head.channel = mul i32 %head, %width
%score.query.global.channel = add i32 %score.head.channel, %score.query.channel
%score.query.channel.base = mul i32 %score.query.global.channel, %length
%score.query.index = add i32 %score.query.channel.base, %position
%score.query.wide = zext i32 %score.query.index to i64
%score.query.phys = call i64 @recipe.window.index(i64 %score.query.wide, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%score.query.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %score.query.phys
%score.query.value = load float, ptr addrspace(1) %score.query.ptr, align 4
%score.query.float = call float @recipe.state.from.model(float %score.query.value)
%score.query.shared.ptr = getelementptr float, ptr addrspace(3) %tile.float, i32 %score.query.channel
store float %score.query.float, ptr addrspace(3) %score.query.shared.ptr, align 4
%score.query.channel.next = add i32 %score.query.channel, %block
br label %score.query.copy.loop
score.query.copy.done:
call void @llvm.nvvm.barrier0()
%score.key = add i32 %score.tile.base, %lid
%score.key.more = icmp ult i32 %score.key, %reached
br i1 %score.key.more, label %score.key.compute, label %score.key.done
score.key.compute:
%score.kv.head = udiv i32 %head, %kv.group
%score.scaled.raw = call float @attention_step_key_dot(ptr addrspace(3) %tile.float, ptr addrspace(1) %kv.context, i32 %score.key, i32 %score.kv.head, i32 %width, i32 %length)
%score.scaled = call float @recipe.state.div(float %score.scaled.raw, float %scale)
br i1 %select.on, label %score.select, label %score.selected
score.select:
%score.kept.flag = call i1 @attention_selected(ptr addrspace(1) %context, i64 %select.base.wide, i32 %select.blocks, i32 %select.divisor, i32 %position, i32 %score.key)
br label %score.selected
score.selected:
%score.kept = phi i1 [ true, %score.key.compute ], [ %score.kept.flag, %score.select ]
%score.masked = select i1 %score.kept, float %score.scaled, float %score.floor
%score.row = mul i32 %head, %length
%score.slot = add i32 %score.row, %score.key
%score.slot.wide = zext i32 %score.slot to i64
call void @attention_step_score_store(ptr addrspace(1) %context, i64 %score.slot.wide, float %score.masked)
br label %score.key.done
score.key.done:
call void @llvm.nvvm.barrier0()
br label %score.tile.advance
score.tile.advance:
%score.tile.next = add i32 %score.tile.base, %block
br label %score.tile.loop
score.done:
call void @grid_barrier(i32 %threads)
%active = icmp ult i32 %head, %heads
%active.limit = select i1 %active, i32 %reached, i32 0
br label %maximum.loop
maximum.loop:
%maximum.key = phi i32 [ %lid, %score.done ], [ %maximum.key.next, %maximum.step ]
%maximum.value = phi float [ %score.floor, %score.done ], [ %maximum.next, %maximum.step ]
%maximum.more = icmp ult i32 %maximum.key, %active.limit
br i1 %maximum.more, label %maximum.step, label %maximum.wave.loop
maximum.step:
%maximum.row = mul i32 %head, %length
%maximum.slot = add i32 %maximum.row, %maximum.key
%maximum.slot.wide = zext i32 %maximum.slot to i64
%maximum.score = call float @attention_step_score_load(ptr addrspace(1) %context, i64 %maximum.slot.wide)
%maximum.larger = call i1 @recipe.state.ogt(float %maximum.score, float %maximum.value)
%maximum.next = select i1 %maximum.larger, float %maximum.score, float %maximum.value
%maximum.key.next = add i32 %maximum.key, %block
br label %maximum.loop
maximum.wave.loop:
%maximum.offset = phi i32 [ %wave.half.start, %maximum.loop ], [ %maximum.offset.next, %maximum.wave.step ]
%maximum.wave.value = phi float [ %maximum.value, %maximum.loop ], [ %maximum.wave.value.next, %maximum.wave.step ]
%maximum.wave.more = icmp ne i32 %maximum.offset, 0
br i1 %maximum.wave.more, label %maximum.wave.step, label %maximum.wave.done
maximum.wave.step:
%maximum.partner.lane = xor i32 %lane, %maximum.offset
%maximum.partner.index = mul i32 %maximum.partner.lane, 4
%maximum.partner = call float @recipe.wave.partner(float %maximum.wave.value, i32 %maximum.partner.index)
%maximum.partner.larger = call i1 @recipe.state.ogt(float %maximum.partner, float %maximum.wave.value)
%maximum.wave.value.next = select i1 %maximum.partner.larger, float %maximum.partner, float %maximum.wave.value
%maximum.offset.next = lshr i32 %maximum.offset, 1
br label %maximum.wave.loop
maximum.wave.done:
%maximum.owner = icmp eq i32 %lane, 0
br i1 %maximum.owner, label %maximum.wave.store, label %maximum.wave.skip
maximum.wave.store:
%maximum.wave.ptr = getelementptr float, ptr addrspace(3) %tile.float, i32 %wave
store float %maximum.wave.value, ptr addrspace(3) %maximum.wave.ptr, align 4
br label %maximum.wave.skip
maximum.wave.skip:
call void @llvm.nvvm.barrier0()
%maximum.group.owner = icmp eq i32 %lid, 0
br i1 %maximum.group.owner, label %maximum.group.loop, label %maximum.group.skip
maximum.group.loop:
%maximum.wave.index = phi i32 [ 0, %maximum.wave.skip ], [ %maximum.wave.index.next, %maximum.group.step ]
%maximum.group.value = phi float [ %score.floor, %maximum.wave.skip ], [ %maximum.group.next, %maximum.group.step ]
%maximum.group.more = icmp ult i32 %maximum.wave.index, %waves
br i1 %maximum.group.more, label %maximum.group.step, label %maximum.group.done
maximum.group.step:
%maximum.group.ptr = getelementptr float, ptr addrspace(3) %tile.float, i32 %maximum.wave.index
%maximum.group.wave = load float, ptr addrspace(3) %maximum.group.ptr, align 4
%maximum.group.larger = call i1 @recipe.state.ogt(float %maximum.group.wave, float %maximum.group.value)
%maximum.group.next = select i1 %maximum.group.larger, float %maximum.group.wave, float %maximum.group.value
%maximum.wave.index.next = add i32 %maximum.wave.index, 1
br label %maximum.group.loop
maximum.group.done:
store float %maximum.group.value, ptr addrspace(3) %maximum.global.ptr, align 4
br label %maximum.group.skip
maximum.group.skip:
call void @llvm.nvvm.barrier0()
%maximum.global = load float, ptr addrspace(3) %maximum.global.ptr, align 4
br label %denominator.loop
denominator.loop:
%denominator.key = phi i32 [ %lid, %maximum.group.skip ], [ %denominator.key.next, %denominator.step ]
%denominator.value = phi float [ 0x0000000000000000, %maximum.group.skip ], [ %denominator.next, %denominator.step ]
%denominator.more = icmp ult i32 %denominator.key, %active.limit
br i1 %denominator.more, label %denominator.step, label %denominator.wave.loop
denominator.step:
%denominator.row = mul i32 %head, %length
%denominator.slot = add i32 %denominator.row, %denominator.key
%denominator.slot.wide = zext i32 %denominator.slot to i64
%denominator.score = call float @attention_step_score_load(ptr addrspace(1) %context, i64 %denominator.slot.wide)
%denominator.centered = call float @recipe.state.sub(float %denominator.score, float %maximum.global)
%denominator.exp = call float @recipe.state.exp(float %denominator.centered)
%denominator.next = call float @recipe.state.add(float %denominator.value, float %denominator.exp)
%denominator.key.next = add i32 %denominator.key, %block
br label %denominator.loop
denominator.wave.loop:
%denominator.offset = phi i32 [ %wave.half.start, %denominator.loop ], [ %denominator.offset.next, %denominator.wave.step ]
%denominator.wave.value = phi float [ %denominator.value, %denominator.loop ], [ %denominator.wave.value.next, %denominator.wave.step ]
%denominator.wave.more = icmp ne i32 %denominator.offset, 0
br i1 %denominator.wave.more, label %denominator.wave.step, label %denominator.wave.done
denominator.wave.step:
%denominator.partner.lane = xor i32 %lane, %denominator.offset
%denominator.partner.index = mul i32 %denominator.partner.lane, 4
%denominator.partner = call float @recipe.wave.partner(float %denominator.wave.value, i32 %denominator.partner.index)
%denominator.wave.value.next = call float @recipe.state.add(float %denominator.wave.value, float %denominator.partner)
%denominator.offset.next = lshr i32 %denominator.offset, 1
br label %denominator.wave.loop
denominator.wave.done:
%denominator.owner = icmp eq i32 %lane, 0
br i1 %denominator.owner, label %denominator.wave.store, label %denominator.wave.skip
denominator.wave.store:
%denominator.wave.ptr = getelementptr float, ptr addrspace(3) %tile.float, i32 %wave
store float %denominator.wave.value, ptr addrspace(3) %denominator.wave.ptr, align 4
br label %denominator.wave.skip
denominator.wave.skip:
call void @llvm.nvvm.barrier0()
%denominator.group.owner = icmp eq i32 %lid, 0
br i1 %denominator.group.owner, label %denominator.group.loop, label %denominator.group.skip
denominator.group.loop:
%denominator.wave.index = phi i32 [ 0, %denominator.wave.skip ], [ %denominator.wave.index.next, %denominator.group.step ]
%denominator.group.value = phi float [ 0x0000000000000000, %denominator.wave.skip ], [ %denominator.group.next, %denominator.group.step ]
%denominator.group.more = icmp ult i32 %denominator.wave.index, %waves
br i1 %denominator.group.more, label %denominator.group.step, label %denominator.group.done
denominator.group.step:
%denominator.group.ptr = getelementptr float, ptr addrspace(3) %tile.float, i32 %denominator.wave.index
%denominator.group.wave = load float, ptr addrspace(3) %denominator.group.ptr, align 4
%denominator.group.next = call float @recipe.state.add(float %denominator.group.value, float %denominator.group.wave)
%denominator.wave.index.next = add i32 %denominator.wave.index, 1
br label %denominator.group.loop
denominator.group.done:
store float %denominator.group.value, ptr addrspace(3) %denominator.global.ptr, align 4
br label %denominator.group.skip
denominator.group.skip:
call void @llvm.nvvm.barrier0()
%denominator.global = load float, ptr addrspace(3) %denominator.global.ptr, align 4
br label %probability.loop
probability.loop:
%probability.key = phi i32 [ %lid, %denominator.group.skip ], [ %probability.key.next, %probability.step ]
%probability.more = icmp ult i32 %probability.key, %active.limit
br i1 %probability.more, label %probability.step, label %probability.done
probability.step:
%probability.row = mul i32 %head, %length
%probability.slot = add i32 %probability.row, %probability.key
%probability.slot.wide = zext i32 %probability.slot to i64
%probability.score = call float @attention_step_score_load(ptr addrspace(1) %context, i64 %probability.slot.wide)
%probability.centered = call float @recipe.state.sub(float %probability.score, float %maximum.global)
%probability.exp = call float @recipe.state.exp(float %probability.centered)
%probability.value = call float @recipe.state.div(float %probability.exp, float %denominator.global)
call void @attention_step_score_store(ptr addrspace(1) %context, i64 %probability.slot.wide, float %probability.value)
%probability.key.next = add i32 %probability.key, %block
br label %probability.loop
probability.done:
call void @grid_barrier(i32 %threads)
%round.next = add i32 %round, 1
br label %head.loop
head.done:
br label %output.channel.loop
output.channel.loop:
%output.channel = phi i32 [ %global.wave, %head.done ], [ %output.channel.next, %output.channel.done ]
%output.channel.more = icmp ult i32 %output.channel, %channels
br i1 %output.channel.more, label %output.key.loop, label %output.stats.owner
output.key.loop:
%output.key = phi i32 [ %lane, %output.channel.loop ], [ %output.key.next, %output.key.step ]
%output.sum.0 = phi float [ 0x0000000000000000, %output.channel.loop ], [ %output.sum.0.next, %output.key.step ]
%output.sum.1 = phi float [ 0x0000000000000000, %output.channel.loop ], [ %output.sum.1.next, %output.key.step ]
%output.sum.2 = phi float [ 0x0000000000000000, %output.channel.loop ], [ %output.sum.2.next, %output.key.step ]
%output.sum.3 = phi float [ 0x0000000000000000, %output.channel.loop ], [ %output.sum.3.next, %output.key.step ]
%output.key.more = icmp ult i32 %output.key, %reached
br i1 %output.key.more, label %output.key.step, label %output.wave.prepare
output.key.step:
%output.head = udiv i32 %output.channel, %width
%output.row = mul i32 %output.head, %length
%output.kv.head = udiv i32 %output.head, %kv.group
%output.kv.channel.base = mul i32 %output.kv.head, %width
%output.local.channel = urem i32 %output.channel, %width
%output.kv.channel = add i32 %output.kv.channel.base, %output.local.channel
%output.kv.channel.offset = mul i32 %output.kv.channel, %length
%output.key.0 = add i32 %output.key, 0
%output.key.1 = add i32 %output.key, %wave.width
%output.key.2 = add i32 %output.key.1, %wave.width
%output.key.3 = add i32 %output.key.2, %wave.width
%output.active.0 = icmp ult i32 %output.key.0, %reached
%output.active.1 = icmp ult i32 %output.key.1, %reached
%output.active.2 = icmp ult i32 %output.key.2, %reached
%output.active.3 = icmp ult i32 %output.key.3, %reached
%output.safe.0 = select i1 %output.active.0, i32 %output.key.0, i32 0
%output.safe.1 = select i1 %output.active.1, i32 %output.key.1, i32 0
%output.safe.2 = select i1 %output.active.2, i32 %output.key.2, i32 0
%output.safe.3 = select i1 %output.active.3, i32 %output.key.3, i32 0
%output.slot.0 = add i32 %output.row, %output.safe.0
%output.slot.1 = add i32 %output.row, %output.safe.1
%output.slot.2 = add i32 %output.row, %output.safe.2
%output.slot.3 = add i32 %output.row, %output.safe.3
%output.slot.0.wide = zext i32 %output.slot.0 to i64
%output.slot.1.wide = zext i32 %output.slot.1 to i64
%output.slot.2.wide = zext i32 %output.slot.2 to i64
%output.slot.3.wide = zext i32 %output.slot.3 to i64
%output.probability.0.raw = call float @attention_step_score_load(ptr addrspace(1) %context, i64 %output.slot.0.wide)
%output.probability.1.raw = call float @attention_step_score_load(ptr addrspace(1) %context, i64 %output.slot.1.wide)
%output.probability.2.raw = call float @attention_step_score_load(ptr addrspace(1) %context, i64 %output.slot.2.wide)
%output.probability.3.raw = call float @attention_step_score_load(ptr addrspace(1) %context, i64 %output.slot.3.wide)
%output.probability.0 = select i1 %output.active.0, float %output.probability.0.raw, float 0x0000000000000000
%output.probability.1 = select i1 %output.active.1, float %output.probability.1.raw, float 0x0000000000000000
%output.probability.2 = select i1 %output.active.2, float %output.probability.2.raw, float 0x0000000000000000
%output.probability.3 = select i1 %output.active.3, float %output.probability.3.raw, float 0x0000000000000000
%output.index.0.local = add i32 %output.kv.channel.offset, %output.safe.0
%output.index.1.local = add i32 %output.kv.channel.offset, %output.safe.1
%output.index.2.local = add i32 %output.kv.channel.offset, %output.safe.2
%output.index.3.local = add i32 %output.kv.channel.offset, %output.safe.3
%output.index.0 = add i32 %kv.plane, %output.index.0.local
%output.index.1 = add i32 %kv.plane, %output.index.1.local
%output.index.2 = add i32 %kv.plane, %output.index.2.local
%output.index.3 = add i32 %kv.plane, %output.index.3.local
%output.index.0.wide = zext i32 %output.index.0 to i64
%output.index.1.wide = zext i32 %output.index.1 to i64
%output.index.2.wide = zext i32 %output.index.2 to i64
%output.index.3.wide = zext i32 %output.index.3 to i64
%output.ptr.0 = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %output.index.0.wide
%output.ptr.1 = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %output.index.1.wide
%output.ptr.2 = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %output.index.2.wide
%output.ptr.3 = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %output.index.3.wide
%output.value.0.raw = load float, ptr addrspace(1) %output.ptr.0, align 4
%output.value.1.raw = load float, ptr addrspace(1) %output.ptr.1, align 4
%output.value.2.raw = load float, ptr addrspace(1) %output.ptr.2, align 4
%output.value.3.raw = load float, ptr addrspace(1) %output.ptr.3, align 4
%output.value.0.float = call float @recipe.kv.to.state(float %output.value.0.raw)
%output.value.1.float = call float @recipe.kv.to.state(float %output.value.1.raw)
%output.value.2.float = call float @recipe.kv.to.state(float %output.value.2.raw)
%output.value.3.float = call float @recipe.kv.to.state(float %output.value.3.raw)
%output.value.0 = select i1 %output.active.0, float %output.value.0.float, float 0x0000000000000000
%output.value.1 = select i1 %output.active.1, float %output.value.1.float, float 0x0000000000000000
%output.value.2 = select i1 %output.active.2, float %output.value.2.float, float 0x0000000000000000
%output.value.3 = select i1 %output.active.3, float %output.value.3.float, float 0x0000000000000000
%output.sum.0.next = call float @recipe.state.madd(float %output.sum.0, float %output.probability.0, float %output.value.0)
%output.sum.1.next = call float @recipe.state.madd(float %output.sum.1, float %output.probability.1, float %output.value.1)
%output.sum.2.next = call float @recipe.state.madd(float %output.sum.2, float %output.probability.2, float %output.value.2)
%output.sum.3.next = call float @recipe.state.madd(float %output.sum.3, float %output.probability.3, float %output.value.3)
%output.key.stride = mul i32 %wave.width, 4
%output.key.next = add i32 %output.key, %output.key.stride
br label %output.key.loop
output.wave.prepare:
%output.sum.01 = call float @recipe.state.add(float %output.sum.0, float %output.sum.1)
%output.sum.23 = call float @recipe.state.add(float %output.sum.2, float %output.sum.3)
%output.sum = call float @recipe.state.add(float %output.sum.01, float %output.sum.23)
br label %output.wave.loop
output.wave.loop:
%output.offset = phi i32 [ %wave.half.start, %output.wave.prepare ], [ %output.offset.next, %output.wave.step ]
%output.wave.sum = phi float [ %output.sum, %output.wave.prepare ], [ %output.wave.sum.next, %output.wave.step ]
%output.wave.more = icmp ne i32 %output.offset, 0
br i1 %output.wave.more, label %output.wave.step, label %output.wave.done
output.wave.step:
%output.partner.lane = xor i32 %lane, %output.offset
%output.partner.index = mul i32 %output.partner.lane, 4
%output.partner = call float @recipe.wave.partner(float %output.wave.sum, i32 %output.partner.index)
%output.wave.sum.next = call float @recipe.state.add(float %output.wave.sum, float %output.partner)
%output.offset.next = lshr i32 %output.offset, 1
br label %output.wave.loop
output.wave.done:
%output.owner = icmp eq i32 %lane, 0
br i1 %output.owner, label %output.store, label %output.channel.done
output.store:
%output.position.base = mul i32 %output.channel, %length
%output.position.index = add i32 %output.position.base, %position
%output.position.wide = zext i32 %output.position.index to i64
%output.position.phys = call i64 @recipe.window.index(i64 %output.position.wide, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%output.ptr = getelementptr inbounds float, ptr addrspace(1) %output, i64 %output.position.phys
%output.half.value = call float @recipe.model.from.state(float %output.wave.sum)
store float %output.half.value, ptr addrspace(1) %output.ptr, align 4
br label %output.channel.done
output.channel.done:
%output.channel.next = add i32 %output.channel, %global.waves
br label %output.channel.loop
output.stats.owner:
br label %exit
exit:
ret void
}
; True when the query keeps the block that holds this key. Each query owns one
; row of block scores followed by one admission flag per block.
define internal i1 @attention_selected(ptr addrspace(1) nocapture readonly %context, i64 %score.row, i32 %blocks, i32 %select.block, i32 %query, i32 %key) #1 { entry:
%blocks.wide = zext i32 %blocks to i64 %stride.wide = mul i64 %blocks.wide, 2
%query.wide = zext i32 %query to i64
%row = mul i64 %query.wide, %stride.wide
%start = add i64 %score.row, %row
%block.index = udiv i32 %key, %select.block
%flag.local = add i32 %blocks, %block.index
%flag.local.wide = zext i32 %flag.local to i64
%flag.index = add i64 %start, %flag.local.wide
%flag.ptr = getelementptr inbounds float, ptr addrspace(1) %context, i64 %flag.index
%flag = load float, ptr addrspace(1) %flag.ptr, align 4
%result = call i1 @recipe.ogt(float %flag, float 0.5)
ret i1 %result
}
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
define internal void @attention_online_query(ptr addrspace(1) %input, ptr addrspace(1) %output, ptr addrspace(1) %kv.context,
i64 %row.stride, i64 %row.cache, i64 %output.row, i32 %head, i32 %position, i32 %heads, i32 %kv.heads, i32 %value.heads,
i32 %width, i32 %length, i1 %unscaled, i32 %buffer.length, i32 %buffer.origin) #1 {
entry:
%q16 = alloca [256 x float], align 4
%v16 = alloca [256 x float], align 4
%lanes = alloca [64 x float], align 4
%state.zero = call float @recipe.state.from.u1(i1 false)
%one = call float @recipe.state.from.u1(i1 true)
%kv.group = udiv i32 %heads, %kv.heads
%value.group = udiv i32 %heads, %value.heads
%kv.head = udiv i32 %head, %kv.group
%value.head = udiv i32 %head, %value.group
%kv.channels = mul i32 %kv.heads, %width
%kv.plane = mul i32 %kv.channels, %length
%kv.plane.wide = zext i32 %kv.plane to i64
%length.wide = zext i32 %length to i64
%position.wide = zext i32 %position to i64
%width.state = call float @recipe.state.from.u32(i32 %width)
%root = call float @recipe.state.sqrt(float %width.state)
%q.scale.default = call float @recipe.state.div(float %one, float %root)
%q.scale = select i1 %unscaled, float %one, float %q.scale.default
%head.channel = mul i32 %head, %width
%kv.channel = mul i32 %kv.head, %width
%value.channel = mul i32 %value.head, %width
%head.channel.wide = zext i32 %head.channel to i64
%kv.channel.wide = zext i32 %kv.channel to i64
%value.channel.wide = zext i32 %value.channel to i64
%q.base = mul i64 %head.channel.wide, %length.wide
%q.row = add i64 %row.stride, %q.base
%k.base = mul i64 %kv.channel.wide, %length.wide
%k.row = add i64 %row.cache, %k.base
%v.base = mul i64 %value.channel.wide, %length.wide
%v.plane = add i64 %row.cache, %kv.plane.wide
%v.row = add i64 %v.plane, %v.base
%zero.kv = call float @recipe.kv.from.state(float %state.zero)
br label %q.loop
q.loop:
%q.d = phi i32 [ 0, %entry ], [ %q.d.next, %q.step ]
%q.more = icmp ult i32 %q.d, %width
br i1 %q.more, label %q.step, label %q.done
q.step:
%q.d.wide = zext i32 %q.d to i64
%q.channel.offset = mul i64 %q.d.wide, %length.wide
%q.index.base = add i64 %q.row, %q.channel.offset
%q.index = add i64 %q.index.base, %position.wide
%q.index.phys = call i64 @recipe.window.index(i64 %q.index, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%q.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %q.index.phys
%q.model = load float, ptr addrspace(1) %q.ptr, align 4
%q.value = call float @recipe.state.from.model(float %q.model)
%q.scaled = call float @recipe.state.mul(float %q.value, float %q.scale)
%q.kv = call float @recipe.kv.from.state(float %q.scaled)
%q16.ptr = getelementptr float, ptr %q16, i32 %q.d
store float %q.kv, ptr %q16.ptr, align 4
%v16.init.ptr = getelementptr float, ptr %v16, i32 %q.d
store float %zero.kv, ptr %v16.init.ptr, align 4
%q.d.next = add i32 %q.d, 1
br label %q.loop
q.done:
%chunks = lshr i32 %width, 6
%np = shl i32 %chunks, 6
; Minus infinity as the state computes it: -1 / 0, so no literal names a type.
%minus.one = call float @recipe.state.neg(float %one)
%negative.infinity = call float @recipe.state.div(float %minus.one, float %state.zero)
br label %key.loop
key.loop:
%key = phi i32 [ 0, %q.done ], [ %key.next, %key.finish ]
%m = phi float [ %negative.infinity, %q.done ], [ %m.next, %key.finish ]
%s.sum = phi float [ %state.zero, %q.done ], [ %s.sum.next, %key.finish ]
%key.more = icmp ule i32 %key, %position
br i1 %key.more, label %lane.zero.loop, label %key.done
lane.zero.loop:
%lz = phi i32 [ 0, %key.loop ], [ %lz.next, %lane.zero.step ]
%lz.more = icmp ult i32 %lz, 64
br i1 %lz.more, label %lane.zero.step, label %chunk.loop
lane.zero.step:
%lz.ptr = getelementptr float, ptr %lanes, i32 %lz
store float %state.zero, ptr %lz.ptr, align 4
%lz.next = add i32 %lz, 1
br label %lane.zero.loop
chunk.loop:
%chunk = phi i32 [ 0, %lane.zero.loop ], [ %chunk.next, %chunk.advance ]
%chunk.more = icmp ult i32 %chunk, %np
br i1 %chunk.more, label %lane.loop, label %fold.loop
lane.loop:
%lane = phi i32 [ 0, %chunk.loop ], [ %lane.next, %lane.step ]
%lane.more = icmp ult i32 %lane, 64
br i1 %lane.more, label %lane.step, label %chunk.advance
lane.step:
%e = add i32 %chunk, %lane
%e.wide = zext i32 %e to i64
%e.offset = mul i64 %e.wide, %length.wide
%k.index.base = add i64 %k.row, %e.offset
%key.wide = zext i32 %key to i64
%k.index = add i64 %k.index.base, %key.wide
%k.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %k.index
%k.kv = load float, ptr addrspace(1) %k.ptr, align 4
%k.value = call float @recipe.kv.to.state(float %k.kv)
%q16.lane.ptr = getelementptr float, ptr %q16, i32 %e
%q.lane.kv = load float, ptr %q16.lane.ptr, align 4
%q.lane.value = call float @recipe.kv.to.state(float %q.lane.kv)
%lane.ptr = getelementptr float, ptr %lanes, i32 %lane
%lane.value = load float, ptr %lane.ptr, align 4
%lane.value.next = call float @recipe.state.madd(float %lane.value, float %k.value, float %q.lane.value)
store float %lane.value.next, ptr %lane.ptr, align 4
%lane.next = add i32 %lane, 1
br label %lane.loop
chunk.advance:
%chunk.next = add i32 %chunk, 64
br label %chunk.loop
; The four accumulators fold to one: x0 += x2, x1 += x3, x0 += x1, then the
; sixteen lanes add by halves, 8, 4, 2, 1.
fold.loop:
%fold = phi i32 [ 0, %chunk.loop ], [ %fold.next, %fold.step ]
%fold.more = icmp ult i32 %fold, 16
br i1 %fold.more, label %fold.step, label %half.loop
fold.step:
%fold.x0.ptr = getelementptr float, ptr %lanes, i32 %fold
%fold.x1.index = add i32 %fold, 16
%fold.x1.ptr = getelementptr float, ptr %lanes, i32 %fold.x1.index
%fold.x2.index = add i32 %fold, 32
%fold.x2.ptr = getelementptr float, ptr %lanes, i32 %fold.x2.index
%fold.x3.index = add i32 %fold, 48
%fold.x3.ptr = getelementptr float, ptr %lanes, i32 %fold.x3.index
%fold.x0 = load float, ptr %fold.x0.ptr, align 4
%fold.x1 = load float, ptr %fold.x1.ptr, align 4
%fold.x2 = load float, ptr %fold.x2.ptr, align 4
%fold.x3 = load float, ptr %fold.x3.ptr, align 4
%fold.x02 = call float @recipe.state.add(float %fold.x0, float %fold.x2)
%fold.x13 = call float @recipe.state.add(float %fold.x1, float %fold.x3)
%fold.x = call float @recipe.state.add(float %fold.x02, float %fold.x13)
store float %fold.x, ptr %fold.x0.ptr, align 4
%fold.next = add i32 %fold, 1
br label %fold.loop
half.loop:
%half = phi i32 [ 8, %fold.loop ], [ %half.next, %half.done ]
%half.more = icmp ugt i32 %half, 0
br i1 %half.more, label %half.lane.loop, label %score.ready
half.lane.loop:
%half.lane = phi i32 [ 0, %half.loop ], [ %half.lane.next, %half.lane.step ]
%half.lane.more = icmp ult i32 %half.lane, %half
br i1 %half.lane.more, label %half.lane.step, label %half.done
half.lane.step:
%half.low.ptr = getelementptr float, ptr %lanes, i32 %half.lane
%half.high.index = add i32 %half.lane, %half
%half.high.ptr = getelementptr float, ptr %lanes, i32 %half.high.index
%half.low = load float, ptr %half.low.ptr, align 4
%half.high = load float, ptr %half.high.ptr, align 4
%half.sum = call float @recipe.state.add(float %half.low, float %half.high)
store float %half.sum, ptr %half.low.ptr, align 4
%half.lane.next = add i32 %half.lane, 1
br label %half.lane.loop
half.done:
%half.next = lshr i32 %half, 1
br label %half.loop
score.ready:
; The values past the last chunk of 64 add one product at a time.
%rest.ptr = getelementptr float, ptr %lanes, i32 0
%rest.start = load float, ptr %rest.ptr, align 4
br label %rest.loop
rest.loop:
%rest.e = phi i32 [ %np, %score.ready ], [ %rest.e.next, %rest.step ]
%rest.sum = phi float [ %rest.start, %score.ready ], [ %rest.sum.next, %rest.step ]
%rest.more = icmp ult i32 %rest.e, %width
br i1 %rest.more, label %rest.step, label %softmax
rest.step:
%rest.e.wide = zext i32 %rest.e to i64
%rest.offset = mul i64 %rest.e.wide, %length.wide
%rest.k.base = add i64 %k.row, %rest.offset
%rest.key.wide = zext i32 %key to i64
%rest.k.index = add i64 %rest.k.base, %rest.key.wide
%rest.k.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %rest.k.index
%rest.k.kv = load float, ptr addrspace(1) %rest.k.ptr, align 4
%rest.k = call float @recipe.kv.to.state(float %rest.k.kv)
%rest.q.ptr = getelementptr float, ptr %q16, i32 %rest.e
%rest.q.kv = load float, ptr %rest.q.ptr, align 4
%rest.q = call float @recipe.kv.to.state(float %rest.q.kv)
%rest.product = call float @recipe.state.mul(float %rest.k, float %rest.q)
%rest.sum.next = call float @recipe.state.add(float %rest.sum, float %rest.product)
%rest.e.next = add i32 %rest.e, 1
br label %rest.loop
softmax:
%greater = call i1 @recipe.state.ogt(float %rest.sum, float %m)
%m.next = select i1 %greater, float %rest.sum, float %m
%m.drop = call float @recipe.state.sub(float %m, float %m.next)
%ms.raw = call float @recipe.libm.exp(float %m.drop)
%ms = select i1 %greater, float %ms.raw, float %one
%s.drop = call float @recipe.state.sub(float %rest.sum, float %m.next)
%vs.raw = call float @recipe.libm.exp(float %s.drop)
%vs = select i1 %greater, float %one, float %vs.raw
br label %value.loop
value.loop:
%vd = phi i32 [ 0, %softmax ], [ %vd.next, %value.step ]
%vd.more = icmp ult i32 %vd, %width
br i1 %vd.more, label %value.step, label %key.finish
value.step:
%v16.ptr = getelementptr float, ptr %v16, i32 %vd
%acc.kv = load float, ptr %v16.ptr, align 4
%acc = call float @recipe.kv.to.state(float %acc.kv)
%acc.scaled.raw = call float @recipe.state.mul(float %acc, float %ms)
%acc.scaled.kv = call float @recipe.kv.from.state(float %acc.scaled.raw)
%acc.scaled = call float @recipe.kv.to.state(float %acc.scaled.kv)
%acc.base = select i1 %greater, float %acc.scaled, float %acc
%vd.wide = zext i32 %vd to i64
%vd.offset = mul i64 %vd.wide, %length.wide
%v.index.base = add i64 %v.row, %vd.offset
%v.key.wide = zext i32 %key to i64
%v.index = add i64 %v.index.base, %v.key.wide
%v.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %v.index
%v.kv = load float, ptr addrspace(1) %v.ptr, align 4
%v.value = call float @recipe.kv.to.state(float %v.kv)
%acc.next.raw = call float @recipe.state.madd(float %acc.base, float %v.value, float %vs)
%acc.next.kv = call float @recipe.kv.from.state(float %acc.next.raw)
store float %acc.next.kv, ptr %v16.ptr, align 4
%vd.next = add i32 %vd, 1
br label %value.loop
key.finish:
%s.sum.next = call float @recipe.state.madd(float %vs, float %s.sum, float %ms)
%key.next = add i32 %key, 1
br label %key.loop
key.done:
%inverse = call float @recipe.state.div(float %one, float %s.sum)
br label %out.loop
out.loop:
%od = phi i32 [ 0, %key.done ], [ %od.next, %out.store ]
%od.more = icmp ult i32 %od, %width
br i1 %od.more, label %out.step, label %done
out.step:
%out.acc.ptr = getelementptr float, ptr %v16, i32 %od
%out.acc.kv = load float, ptr %out.acc.ptr, align 4
%out.acc = call float @recipe.kv.to.state(float %out.acc.kv)
%out.value = call float @recipe.state.mul(float %out.acc, float %inverse)
%od.wide = zext i32 %od to i64
%out.offset = mul i64 %od.wide, %length.wide
%out.local.base = add i64 %q.base, %out.offset
%out.local = add i64 %out.local.base, %position.wide
%out.index = add i64 %output.row, %out.local
%out.model = call float @recipe.model.from.state(float %out.value)
br label %out.store
out.store:
%out.index.phys = call i64 @recipe.window.index(i64 %out.index, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%out.ptr = getelementptr inbounds float, ptr addrspace(1) %output, i64 %out.index.phys
store float %out.model, ptr addrspace(1) %out.ptr, align 4
%od.next = add i32 %od, 1
br label %out.loop
done:
ret void
}
define internal void @attention_forward_body(
ptr addrspace(1) nocapture readonly %input, ptr addrspace(1) nocapture readonly %weights,
ptr addrspace(1) nocapture writeonly %output, ptr addrspace(1) %context, ptr addrspace(1) %kv.context, i1 %carry,
i32 %rows, i32 %from, i32 %heads, i32 %channels, i32 %query.begin, i32 %query.span, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads,
i32 %kv.heads, i32 %value.heads, i32 %index.heads, i32 %index.width, i32 %select.block, float %epsilon,
i32 %index.mode, i32 %index.dims, i1 %index.pooled, float %index.base, i1 %online, i32 %buffer.length, i32 %buffer.origin ) #3 { entry:
%lid = call i32 @llvm.nvvm.read.ptx.sreg.tid.x()
%group = call i32 @llvm.nvvm.read.ptx.sreg.ctaid.x()
%block = call i32 @llvm.nvvm.read.ptx.sreg.ntid.x()
%groups = udiv i32 %threads, %block
%length = udiv i32 %from, %channels
%head.width = udiv i32 %channels, %heads
%head.width.double = call float @recipe.from.u32(i32 %head.width)
%scale.default = call float @recipe.sqrt(float %head.width.double)
%attention.zero = call float @recipe.from.u32(i32 0)
%attention.one = call float @recipe.from.u32(i32 1)
%unscaled = call i1 @recipe.ogt(float %attention.zero, float %epsilon)
%scale = select i1 %unscaled, float %attention.one, float %scale.default
%kv.group = udiv i32 %heads, %kv.heads
%value.group = udiv i32 %heads, %value.heads
%kv.channels = mul i32 %kv.heads, %head.width
%kv.plane = mul i32 %kv.channels, %length
%value.channels = mul i32 %value.heads, %head.width
%value.plane = mul i32 %value.channels, %length
%kv.planes = add i32 %kv.plane, %value.plane
%value.plane.base = add i32 %from, %kv.plane
%index.query.channels = mul i32 %index.heads, %index.width
%index.channels = add i32 %index.query.channels, %index.width
%index.plane = mul i32 %index.channels, %length
%row.stride = add i32 %from, %kv.planes
%select = icmp ne i32 %select.block, 0
%block.divisor = select i1 %select, i32 %select.block, i32 1
%blocks.numerator = add i32 %length, %block.divisor
%blocks.less = sub i32 %blocks.numerator, 1
%blocks.full = udiv i32 %blocks.less, %block.divisor
%blocks = select i1 %select, i32 %blocks.full, i32 0
%score.stride = mul i32 %blocks, 2
%tile.m.less.one = sub i32 %tile.m, 1
%query.tiles.rounded = add i32 %query.span, %tile.m.less.one
%query.tiles = udiv i32 %query.tiles.rounded, %tile.m
%head.jobs = mul i32 %rows, %heads
%statistics.plane = mul i32 %head.jobs, %length
%representative.base = mul i32 %statistics.plane, 2
%representative.stride = mul i32 %blocks, %index.width
%representative.total = mul i32 %representative.stride, %rows
%score.base = add i32 %representative.base, %representative.total
%rows.global = zext i32 %rows to i64 %from.global = zext i32 %from to i64 %channels.global = zext i32 %channels to i64 %heads.global = zext i32 %heads to i64 %length.global = zext i32 %length to i64 %head.width.global = zext i32 %head.width to i64 %blocks.global = zext i32 %blocks to i64 %index.width.global = zext i32 %index.width to i64 %block.divisor.global = zext i32 %block.divisor to i64 %kv.heads.global = zext i32 %kv.heads to i64 %index.heads.global = zext i32 %index.heads to i64
%kv.channels.global = mul i64 %kv.heads.global, %head.width.global %kv.plane.global = mul i64 %kv.channels.global, %length.global %value.heads.global = zext i32 %value.heads to i64 %value.channels.global = mul i64 %value.heads.global, %head.width.global %value.plane.global = mul i64 %value.channels.global, %length.global %kv.planes.global = add i64 %kv.plane.global, %value.plane.global %value.plane.base.global = add i64 %from.global, %kv.plane.global
%index.query.channels.global = mul i64 %index.heads.global, %index.width.global %index.channels.global = add i64 %index.query.channels.global, %index.width.global %index.plane.global = mul i64 %index.channels.global, %length.global
%row.stride.global = add i64 %from.global, %kv.planes.global
%blocks.numerator.global = add i64 %length.global, %block.divisor.global %blocks.less.global = sub i64 %blocks.numerator.global, 1 %blocks.full.global = udiv i64 %blocks.less.global, %block.divisor.global %blocks.selected.global = select i1 %select, i64 %blocks.full.global, i64 0
%score.stride.global = mul i64 %blocks.selected.global, 2 %head.jobs.global = mul i64 %rows.global, %heads.global %statistics.plane.global = mul i64 %head.jobs.global, %length.global %representative.base.global = mul i64 %statistics.plane.global, 2 %representative.stride.global = mul i64 %blocks.selected.global, %index.width.global %representative.total.global = mul i64 %representative.stride.global, %rows.global %score.base.global = add i64 %representative.base.global, %representative.total.global
%score.base.wide = add i64 %score.base.global, 0
%length.wide = add i64 %length.global, 0
%score.stride.wide = add i64 %score.stride.global, 0
%score.row.stride = mul i64 %length.wide, %score.stride.wide
%jobs = mul i32 %head.jobs, %query.tiles
%query.values = mul i32 %tile.m, %head.width
%key.values = mul i32 %tile.n, %head.width
%key.base.shared = add i32 0, %query.values
%value.base.shared = add i32 %key.base.shared, %key.values
%score.base.shared = add i32 %value.base.shared, %key.values
%score.values = mul i32 %tile.m, %tile.n
%probability.base.shared = add i32 %score.base.shared, %score.values
%accumulator.base.shared = add i32 %probability.base.shared, %score.values
%maximum.base.shared = add i32 %accumulator.base.shared, %query.values
%denominator.base.shared = add i32 %maximum.base.shared, %tile.m
%rescale.base.shared = add i32 %denominator.base.shared, %tile.m
%online.global = mul i32 %group, %block
%online.id = add i32 %online.global, %lid
%online.cache.channels = add i32 %kv.channels, %value.channels
%online.cache.per.row = mul i32 %online.cache.channels, %query.span
%online.cache.total = mul i32 %online.cache.per.row, %rows
br i1 %online, label %online.cache.loop, label %job.loop
; The online order: the window's keys and values enter the cache in the cache
; type first, then one thread per row, head and query walks its keys.
online.cache.loop:
%oc = phi i32 [ %online.id, %entry ], [ %oc.next, %online.cache.step ]
%oc.more = icmp ult i32 %oc, %online.cache.total
br i1 %oc.more, label %online.cache.step, label %online.cache.done
online.cache.step:
%oc.local = urem i32 %oc, %query.span
%oc.rest = udiv i32 %oc, %query.span
%oc.channel = urem i32 %oc.rest, %online.cache.channels
%oc.row = udiv i32 %oc.rest, %online.cache.channels
%oc.position = add i32 %query.begin, %oc.local
%oc.is.value = icmp uge i32 %oc.channel, %kv.channels
%oc.value.channel = sub i32 %oc.channel, %kv.channels
%oc.plane.channel = select i1 %oc.is.value, i32 %oc.value.channel, i32 %oc.channel
%oc.source.plane = select i1 %oc.is.value, i32 %value.plane.base, i32 %from
%oc.cache.plane = select i1 %oc.is.value, i32 %kv.plane, i32 0
%oc.row.wide = zext i32 %oc.row to i64
%oc.source.row = mul i64 %oc.row.wide, %row.stride.global
%oc.cache.row = mul i64 %oc.row.wide, %kv.planes.global
%oc.plane.channel.wide = zext i32 %oc.plane.channel to i64
%oc.channel.base = mul i64 %oc.plane.channel.wide, %length.global
%oc.position.wide = zext i32 %oc.position to i64
%oc.local.index = add i64 %oc.channel.base, %oc.position.wide
%oc.source.plane.wide = zext i32 %oc.source.plane to i64
%oc.source.base = add i64 %oc.source.row, %oc.source.plane.wide
%oc.source.index = add i64 %oc.source.base, %oc.local.index
%oc.source.index.phys = call i64 @recipe.window.index(i64 %oc.source.index, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%oc.source.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %oc.source.index.phys
%oc.value = load float, ptr addrspace(1) %oc.source.ptr, align 4
%oc.cache.plane.wide = zext i32 %oc.cache.plane to i64
%oc.cache.base = add i64 %oc.cache.row, %oc.cache.plane.wide
%oc.cache.index = add i64 %oc.cache.base, %oc.local.index
%oc.cache.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %oc.cache.index
%oc.kv = call float @recipe.kv.encode(float %oc.value)
store float %oc.kv, ptr addrspace(1) %oc.cache.ptr, align 4
%oc.next = add i32 %oc, %threads
br label %online.cache.loop
online.cache.done:
call void @grid_barrier(i32 %threads)
%online.queries.per.row = mul i32 %heads, %query.span
%online.queries = mul i32 %online.queries.per.row, %rows
br label %online.query.loop
online.query.loop:
%oq = phi i32 [ %online.id, %online.cache.done ], [ %oq.next, %online.query.step ]
%oq.more = icmp ult i32 %oq, %online.queries
br i1 %oq.more, label %online.query.step, label %exit
online.query.step:
%oq.local = urem i32 %oq, %query.span
%oq.rest = udiv i32 %oq, %query.span
%oq.head = urem i32 %oq.rest, %heads
%oq.row = udiv i32 %oq.rest, %heads
%oq.position = add i32 %query.begin, %oq.local
%oq.row.wide = zext i32 %oq.row to i64
%oq.row.stride = mul i64 %oq.row.wide, %row.stride.global
%oq.row.cache = mul i64 %oq.row.wide, %kv.planes.global
%oq.output.row = mul i64 %oq.row.wide, %from.global
call void @attention_online_query(ptr addrspace(1) %input, ptr addrspace(1) %output, ptr addrspace(1) %kv.context,
i64 %oq.row.stride, i64 %oq.row.cache, i64 %oq.output.row, i32 %oq.head, i32 %oq.position, i32 %heads, i32 %kv.heads, i32 %value.heads,
i32 %head.width, i32 %length, i1 %unscaled, i32 %buffer.length, i32 %buffer.origin)
%oq.next = add i32 %oq, %threads
br label %online.query.loop
job.loop:
%job = phi i32 [ %group, %entry ], [ %job.next, %job.finish ]
%job.more = icmp ult i32 %job, %jobs
br i1 %job.more, label %job.prepare, label %exit
job.prepare:
%query.tile = urem i32 %job, %query.tiles
%head.job = udiv i32 %job, %query.tiles
%head = urem i32 %head.job, %heads
%row = udiv i32 %head.job, %heads
%query.local.base = mul i32 %query.tile, %tile.m
%query.base = add i32 %query.local.base, %query.begin
%query.remaining = sub i32 %query.span, %query.local.base
%query.full = icmp ult i32 %query.remaining, %tile.m
%query.count = select i1 %query.full, i32 %query.remaining, i32 %tile.m
%query.last = add i32 %query.base, %query.count
%row.base = mul i32 %row, %row.stride
%head.start = mul i32 %head, %head.width
%kv.head = udiv i32 %head, %kv.group
%kv.head.start = mul i32 %kv.head, %head.width
%value.head = udiv i32 %head, %value.group
%value.head.start = mul i32 %value.head, %head.width
%row.wide = zext i32 %row to i64
%row.base.wide = mul i64 %row.wide, %row.stride.global
%head.start.wide = zext i32 %head.start to i64
%score.row = mul i64 %row.wide, %score.row.stride
%score.row.base = add i64 %score.base.wide, %score.row
%active.query.values = mul i32 %query.count, %head.width
br label %query.stage.loop
query.stage.loop:
%query.p = phi i32 [ %lid, %job.prepare ], [ %query.p.next, %query.stage.step ]
%query.p.more = icmp ult i32 %query.p, %active.query.values
br i1 %query.p.more, label %query.stage.step, label %statistics.init.loop
query.stage.step:
%query.local = udiv i32 %query.p, %head.width
%query.channel.local = urem i32 %query.p, %head.width
%query.position = add i32 %query.base, %query.local
%query.channel = add i32 %head.start, %query.channel.local
%query.channel.wide = zext i32 %query.channel to i64 %query.channel.base = mul i64 %query.channel.wide, %length.global
%query.local.wide = zext i32 %query.local to i64 %query.position.wide = zext i32 %query.position to i64 %query.input.local = add i64 %query.channel.base, %query.position.wide
%query.input.index = add i64 %row.base.wide, %query.input.local
%query.input.index.phys = call i64 @recipe.window.index(i64 %query.input.index, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%query.input.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %query.input.index.phys
%query.value = load float, ptr addrspace(1) %query.input.ptr, align 4
%query.shared.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %query.p
store float %query.value, ptr addrspace(3) %query.shared.ptr, align 4
%accumulator.index = add i32 %accumulator.base.shared, %query.p
%accumulator.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %accumulator.index
store float 0.0, ptr addrspace(3) %accumulator.ptr, align 4
%query.p.next = add i32 %query.p, %block
br label %query.stage.loop
statistics.init.loop:
%statistics.q = phi i32 [ %lid, %query.stage.loop ], [ %statistics.q.next, %statistics.init.step ]
%statistics.q.more = icmp ult i32 %statistics.q, %query.count
br i1 %statistics.q.more, label %statistics.init.step, label %query.stage.done
statistics.init.step:
%maximum.index.init = add i32 %maximum.base.shared, %statistics.q
%maximum.ptr.init = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %maximum.index.init
store float 0xFFF0000000000000, ptr addrspace(3) %maximum.ptr.init, align 4
%denominator.index.init = add i32 %denominator.base.shared, %statistics.q
%denominator.ptr.init = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %denominator.index.init
store float 0.0, ptr addrspace(3) %denominator.ptr.init, align 4
%statistics.q.next = add i32 %statistics.q, %block
br label %statistics.init.loop
query.stage.done:
call void @llvm.nvvm.barrier0()
br label %query.norm.done
query.norm.done:
br label %key.tile.loop
key.tile.loop:
%key.tile.base = phi i32 [ 0, %query.norm.done ], [ %key.tile.next, %key.tile.advance ]
%key.tile.more = icmp ult i32 %key.tile.base, %query.last
br i1 %key.tile.more, label %key.tile.prepare, label %output.loop
key.tile.prepare:
%key.remaining = sub i32 %query.last, %key.tile.base
%key.full = icmp ult i32 %key.remaining, %tile.n
%key.count = select i1 %key.full, i32 %key.remaining, i32 %tile.n
%active.key.values = mul i32 %key.count, %head.width
br i1 %select, label %tile.scan.prepare, label %key.stage.loop
tile.scan.prepare:
%tile.first.block = udiv i32 %key.tile.base, %select.block
%tile.stop = add i32 %key.tile.base, %key.count
%tile.stop.less = sub i32 %tile.stop, 1
%tile.last.block = udiv i32 %tile.stop.less, %select.block
br label %tile.scan.loop
tile.scan.loop:
%tile.scan.q = phi i32 [ 0, %tile.scan.prepare ], [ %tile.scan.q.next, %tile.scan.block.done ]
%tile.scan.more = icmp ult i32 %tile.scan.q, %query.count
br i1 %tile.scan.more, label %tile.scan.query, label %key.tile.advance
tile.scan.query:
%tile.scan.query.index = add i32 %query.base, %tile.scan.q
br label %tile.scan.block.loop
tile.scan.block.loop:
%tile.scan.b = phi i32 [ %tile.first.block, %tile.scan.query ], [ %tile.scan.b.next, %tile.scan.block.advance ]
%tile.scan.block.more = icmp ule i32 %tile.scan.b, %tile.last.block
br i1 %tile.scan.block.more, label %tile.scan.block.step, label %tile.scan.block.done
tile.scan.block.step:
%tile.scan.block.start = mul i32 %tile.scan.b, %select.block
%tile.scan.before = icmp ult i32 %tile.scan.block.start, %key.tile.base
%tile.scan.key = select i1 %tile.scan.before, i32 %key.tile.base, i32 %tile.scan.block.start
%tile.scan.causal = icmp ule i32 %tile.scan.key, %tile.scan.query.index
%tile.scan.kept = call i1 @attention_selected(ptr addrspace(1) %context, i64 %score.row.base, i32 %blocks, i32 %select.block, i32 %tile.scan.query.index, i32 %tile.scan.key)
%tile.scan.hit = and i1 %tile.scan.causal, %tile.scan.kept
br i1 %tile.scan.hit, label %key.stage.loop, label %tile.scan.block.advance
tile.scan.block.advance:
%tile.scan.b.next = add i32 %tile.scan.b, 1
br label %tile.scan.block.loop
tile.scan.block.done:
%tile.scan.q.next = add i32 %tile.scan.q, 1
br label %tile.scan.loop
key.stage.loop:
%key.p = phi i32 [ %lid, %key.tile.prepare ], [ %lid, %tile.scan.block.step ], [ %key.p.next, %key.loaded ]
%key.p.more = icmp ult i32 %key.p, %active.key.values
br i1 %key.p.more, label %key.stage.step, label %key.stage.done
key.stage.step:
%key.local = udiv i32 %key.p, %head.width
%key.channel.local = urem i32 %key.p, %head.width
%key.position = add i32 %key.tile.base, %key.local
%key.channel = add i32 %kv.head.start, %key.channel.local
%key.channel.wide = zext i32 %key.channel to i64 %key.channel.base = mul i64 %key.channel.wide, %length.global
%key.local.wide = zext i32 %key.local to i64 %key.position.wide = zext i32 %key.position to i64 %key.input.local = add i64 %key.channel.base, %key.position.wide
%value.channel = add i32 %value.head.start, %key.channel.local
%value.channel.wide = zext i32 %value.channel to i64 %value.channel.base = mul i64 %value.channel.wide, %length.global %value.input.local = add i64 %value.channel.base, %key.position.wide
%key.plane = add i64 %row.base.wide, %from.global
%key.input.index = add i64 %key.plane, %key.input.local
%key.past = icmp ult i32 %key.position, %query.begin
%key.use.cache = and i1 %carry, %key.past
br i1 %key.use.cache, label %key.cache.load, label %key.source.load
key.cache.load:
%key.cache.row = mul i64 %row.wide, %kv.planes.global
%key.cache.index = add i64 %key.cache.row, %key.input.local
%key.cache.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %key.cache.index
%key.cache.kv = load float, ptr addrspace(1) %key.cache.ptr, align 4
%key.cache.value = call float @recipe.kv.decode(float %key.cache.kv)
%value.cache.index = add i64 %key.cache.row, %kv.plane.global
%value.cache.index.final = add i64 %value.cache.index, %value.input.local
%value.cache.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %value.cache.index.final
%value.cache.kv = load float, ptr addrspace(1) %value.cache.ptr, align 4
%value.cache.value = call float @recipe.kv.decode(float %value.cache.kv)
br label %key.loaded
key.source.load:
%key.input.index.phys = call i64 @recipe.window.index(i64 %key.input.index, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%key.input.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %key.input.index.phys
%key.source.value = load float, ptr addrspace(1) %key.input.ptr, align 4
%value.row = add i64 %row.base.wide, %value.plane.base.global
%value.input.index = add i64 %value.row, %value.input.local
%value.input.index.phys = call i64 @recipe.window.index(i64 %value.input.index, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%value.input.ptr = getelementptr inbounds float, ptr addrspace(1) %input, i64 %value.input.index.phys
%value.source.value = load float, ptr addrspace(1) %value.input.ptr, align 4
br i1 %carry, label %key.cache.store, label %key.loaded.source
key.cache.store:
%key.store.row = mul i64 %row.wide, %kv.planes.global
%key.store.index = add i64 %key.store.row, %key.input.local
%key.store.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %key.store.index
%key.store.kv = call float @recipe.kv.encode(float %key.source.value)
store float %key.store.kv, ptr addrspace(1) %key.store.ptr, align 4
%value.store.index = add i64 %key.store.row, %kv.plane.global
%value.store.index.final = add i64 %value.store.index, %value.input.local
%value.store.ptr = getelementptr inbounds float, ptr addrspace(1) %kv.context, i64 %value.store.index.final
%value.store.kv = call float @recipe.kv.encode(float %value.source.value)
store float %value.store.kv, ptr addrspace(1) %value.store.ptr, align 4
; A carried key is read back the way the cache holds it, so the window's
; own keys meet the same rounding as the past ones and a prefill gives
; the same bits however it is windowed.
%key.store.value = call float @recipe.kv.decode(float %key.store.kv)
%value.store.value = call float @recipe.kv.decode(float %value.store.kv)
br label %key.loaded
key.loaded.source:
br label %key.loaded
key.loaded:
%key.value = phi float [ %key.cache.value, %key.cache.load ], [ %key.source.value, %key.loaded.source ], [ %key.store.value, %key.cache.store ]
%value.value = phi float [ %value.cache.value, %key.cache.load ], [ %value.source.value, %key.loaded.source ], [ %value.store.value, %key.cache.store ]
%key.shared.index = add i32 %key.base.shared, %key.p
%key.shared.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %key.shared.index
store float %key.value, ptr addrspace(3) %key.shared.ptr, align 4
%value.shared.index = add i32 %value.base.shared, %key.p
%value.shared.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %value.shared.index
store float %value.value, ptr addrspace(3) %value.shared.ptr, align 4
%key.p.next = add i32 %key.p, %block
br label %key.stage.loop
key.stage.done:
call void @llvm.nvvm.barrier0()
br label %key.norm.done
key.norm.done:
%score.count = mul i32 %query.count, %key.count
br label %score.loop
score.loop:
%score.p = phi i32 [ %lid, %key.norm.done ], [ %score.p.next, %score.store ]
%score.p.more = icmp ult i32 %score.p, %score.count
br i1 %score.p.more, label %score.prepare, label %score.done
score.prepare:
%score.query.local = udiv i32 %score.p, %key.count
%score.key.local = urem i32 %score.p, %key.count
%score.query = add i32 %query.base, %score.query.local
%score.key = add i32 %key.tile.base, %score.key.local
%score.causal = icmp ule i32 %score.key, %score.query
br i1 %score.causal, label %score.selection, label %score.invalid
score.selection:
br i1 %select, label %score.selection.chosen, label %score.complete
score.selection.chosen:
%score.kept = call i1 @attention_selected(ptr addrspace(1) %context, i64 %score.row.base, i32 %blocks, i32 %select.block, i32 %score.query, i32 %score.key)
br i1 %score.kept, label %score.complete, label %score.invalid
score.complete:
%score.scaled = call float @attention_tile_score(i32 %score.query.local, i32 %score.key.local, i32 %head.width, i32 %key.base.shared, float %scale)
br label %score.store
score.invalid:
br label %score.store
score.store:
%score.value = phi float [ %score.scaled, %score.complete ], [ 0xFFF0000000000000, %score.invalid ]
%score.shared.row = mul i32 %score.query.local, %tile.n
%score.shared.local = add i32 %score.shared.row, %score.key.local
%score.shared.index = add i32 %score.base.shared, %score.shared.local
%score.shared.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %score.shared.index
store float %score.value, ptr addrspace(3) %score.shared.ptr, align 4
%score.p.next = add i32 %score.p, %block
br label %score.loop
score.done:
call void @llvm.nvvm.barrier0()
br label %softmax.loop
softmax.loop:
%softmax.query = phi i32 [ %lid, %score.done ], [ %softmax.query.next, %softmax.store ]
%softmax.more = icmp ult i32 %softmax.query, %query.count
br i1 %softmax.more, label %maximum.load, label %softmax.done
maximum.load:
%maximum.index = add i32 %maximum.base.shared, %softmax.query
%maximum.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %maximum.index
%maximum.old = load float, ptr addrspace(3) %maximum.ptr, align 4
br label %maximum.loop
maximum.loop:
%maximum.key = phi i32 [ 0, %maximum.load ], [ %maximum.key.next, %maximum.step ]
%maximum.value = phi float [ %maximum.old, %maximum.load ], [ %maximum.next, %maximum.step ]
%maximum.more = icmp ult i32 %maximum.key, %key.count
br i1 %maximum.more, label %maximum.step, label %probability.prepare
maximum.step:
%maximum.score.row = mul i32 %softmax.query, %tile.n
%maximum.score.local = add i32 %maximum.score.row, %maximum.key
%maximum.score.index = add i32 %score.base.shared, %maximum.score.local
%maximum.score.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %maximum.score.index
%maximum.score = load float, ptr addrspace(3) %maximum.score.ptr, align 4
%maximum.larger = call i1 @recipe.ogt(float %maximum.score, float %maximum.value)
%maximum.next = select i1 %maximum.larger, float %maximum.score, float %maximum.value
%maximum.key.next = add i32 %maximum.key, 1
br label %maximum.loop
probability.prepare:
%denominator.index = add i32 %denominator.base.shared, %softmax.query
%denominator.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %denominator.index
%denominator.old = load float, ptr addrspace(3) %denominator.ptr, align 4
; A query whose admitted keys all lie in later tiles has no score yet, so its
; maximum is still the initial negative infinity. Centering on zero instead
; keeps its rescale and probabilities at zero rather than exp(-inf - -inf).
%maximum.scored = call i1 @recipe.ogt(float %maximum.value, float 0xFFF0000000000000)
%maximum.safe = select i1 %maximum.scored, float %maximum.value, float 0.0
%maximum.old.centered = call float @recipe.sub(float %maximum.old, float %maximum.safe)
%old.rescale = call float @recipe.exp(float %maximum.old.centered)
%denominator.old.wide = call float @recipe.decode(float %denominator.old)
%old.rescale.wide = call float @recipe.decode(float %old.rescale)
%denominator.rescaled = call float @recipe.state.mul(float %denominator.old.wide, float %old.rescale.wide)
br label %probability.loop
probability.loop:
%probability.key = phi i32 [ 0, %probability.prepare ], [ %probability.key.next, %probability.step ]
%denominator.value = phi float [ %denominator.rescaled, %probability.prepare ], [ %denominator.next, %probability.step ]
%probability.more = icmp ult i32 %probability.key, %key.count
br i1 %probability.more, label %probability.step, label %softmax.store
probability.step:
%probability.row = mul i32 %softmax.query, %tile.n
%probability.local = add i32 %probability.row, %probability.key
%probability.score.index = add i32 %score.base.shared, %probability.local
%probability.score.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %probability.score.index
%probability.score = load float, ptr addrspace(3) %probability.score.ptr, align 4
%probability.centered = call float @recipe.sub(float %probability.score, float %maximum.safe)
%probability.value = call float @recipe.exp(float %probability.centered)
%probability.index = add i32 %probability.base.shared, %probability.local
%probability.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %probability.index
store float %probability.value, ptr addrspace(3) %probability.ptr, align 4
%probability.wide = call float @recipe.decode(float %probability.value)
%denominator.next = call float @recipe.state.add(float %denominator.value, float %probability.wide)
%probability.key.next = add i32 %probability.key, 1
br label %probability.loop
softmax.store:
%denominator.model = call float @recipe.encode(float %denominator.value)
store float %maximum.value, ptr addrspace(3) %maximum.ptr, align 4
store float %denominator.model, ptr addrspace(3) %denominator.ptr, align 4
%rescale.index = add i32 %rescale.base.shared, %softmax.query
%rescale.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %rescale.index
store float %old.rescale, ptr addrspace(3) %rescale.ptr, align 4
%softmax.query.next = add i32 %softmax.query, %block
br label %softmax.loop
softmax.done:
call void @llvm.nvvm.barrier0()
br label %accumulate.loop
accumulate.loop:
%accumulate.p = phi i32 [ %lid, %softmax.done ], [ %accumulate.p.next, %accumulate.store ]
%accumulate.more = icmp ult i32 %accumulate.p, %active.query.values
br i1 %accumulate.more, label %accumulate.prepare, label %accumulate.done
accumulate.prepare:
%accumulate.query = udiv i32 %accumulate.p, %head.width
%accumulate.channel = urem i32 %accumulate.p, %head.width
%accumulate.index = add i32 %accumulator.base.shared, %accumulate.p
%accumulate.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %accumulate.index
%accumulate.old = load float, ptr addrspace(3) %accumulate.ptr, align 4
%accumulate.rescale.index = add i32 %rescale.base.shared, %accumulate.query
%accumulate.rescale.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %accumulate.rescale.index
%accumulate.rescale = load float, ptr addrspace(3) %accumulate.rescale.ptr, align 4
%accumulate.initial = call float @recipe.mul(float %accumulate.old, float %accumulate.rescale)
br label %accumulate.key.loop
accumulate.key.loop:
%accumulate.key = phi i32 [ 0, %accumulate.prepare ], [ %accumulate.key.next, %accumulate.key.step ]
%accumulate.value = phi float [ %accumulate.initial, %accumulate.prepare ], [ %accumulate.next, %accumulate.key.step ]
%accumulate.key.more = icmp ult i32 %accumulate.key, %key.count
br i1 %accumulate.key.more, label %accumulate.key.step, label %accumulate.store
accumulate.key.step:
%accumulate.probability.row = mul i32 %accumulate.query, %tile.n
%accumulate.probability.local = add i32 %accumulate.probability.row, %accumulate.key
%accumulate.probability.index = add i32 %probability.base.shared, %accumulate.probability.local
%accumulate.probability.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %accumulate.probability.index
%accumulate.probability = load float, ptr addrspace(3) %accumulate.probability.ptr, align 4
%accumulate.value.row = mul i32 %accumulate.key, %head.width
%accumulate.value.local = add i32 %accumulate.value.row, %accumulate.channel
%accumulate.value.index = add i32 %value.base.shared, %accumulate.value.local
%accumulate.value.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %accumulate.value.index
%accumulate.v = load float, ptr addrspace(3) %accumulate.value.ptr, align 4
%accumulate.weighted = call float @recipe.mul(float %accumulate.probability, float %accumulate.v)
%accumulate.next = call float @recipe.add(float %accumulate.value, float %accumulate.weighted)
%accumulate.key.next = add i32 %accumulate.key, 1
br label %accumulate.key.loop
accumulate.store:
store float %accumulate.value, ptr addrspace(3) %accumulate.ptr, align 4
%accumulate.p.next = add i32 %accumulate.p, %block
br label %accumulate.loop
accumulate.done:
call void @llvm.nvvm.barrier0()
br label %key.tile.advance
key.tile.advance:
%key.tile.next = add i32 %key.tile.base, %tile.n
br label %key.tile.loop
output.loop:
%output.p = phi i32 [ %lid, %key.tile.loop ], [ %output.p.next, %output.value.store ]
%output.more = icmp ult i32 %output.p, %active.query.values
br i1 %output.more, label %output.store, label %output.done
output.store:
%output.query.local = udiv i32 %output.p, %head.width
%output.channel.local = urem i32 %output.p, %head.width
%output.accumulator.index = add i32 %accumulator.base.shared, %output.p
%output.accumulator.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %output.accumulator.index
%output.accumulator = load float, ptr addrspace(3) %output.accumulator.ptr, align 4
%output.denominator.index = add i32 %denominator.base.shared, %output.query.local
%output.denominator.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %output.denominator.index
%output.denominator = load float, ptr addrspace(3) %output.denominator.ptr, align 4
%attention = call float @recipe.div(float %output.accumulator, float %output.denominator)
%output.query = add i32 %query.base, %output.query.local
%output.statistics.owner = icmp eq i32 %output.channel.local, 0
br i1 %output.statistics.owner, label %output.statistics.store, label %output.value.store
output.statistics.store:
%output.maximum.index = add i32 %maximum.base.shared, %output.query.local
%output.maximum.ptr = getelementptr [0 x float], ptr addrspace(3) @contraction_tile_f32, i32 0, i32 %output.maximum.index
%output.maximum = load float, ptr addrspace(3) %output.maximum.ptr, align 4
%output.statistics.head.job.wide = zext i32 %head.job to i64 %output.statistics.query.wide = zext i32 %output.query to i64 %output.statistics.head.base = mul i64 %output.statistics.head.job.wide, %length.global
%output.statistics.index = add i64 %output.statistics.head.base, %output.statistics.query.wide
%output.statistics.maximum.ptr = getelementptr inbounds float, ptr addrspace(1) %context, i64 %output.statistics.index
store float %output.maximum, ptr addrspace(1) %output.statistics.maximum.ptr, align 4
%output.statistics.denominator.index = add i64 %statistics.plane.global, %output.statistics.index
%output.statistics.denominator.ptr = getelementptr inbounds float, ptr addrspace(1) %context, i64 %output.statistics.denominator.index
store float %output.denominator, ptr addrspace(1) %output.statistics.denominator.ptr, align 4
br label %output.value.store
output.value.store:
%output.channel = add i32 %head.start, %output.channel.local
%output.channel.wide = zext i32 %output.channel to i64 %output.channel.base = mul i64 %output.channel.wide, %length.global
%output.query.wide = zext i32 %output.query to i64 %output.local = add i64 %output.channel.base, %output.query.wide
%output.row.base = mul i64 %row.wide, %from.global
%output.index = add i64 %output.row.base, %output.local
%output.index.phys = call i64 @recipe.window.index(i64 %output.index, i32 %length, i32 %buffer.length, i32 %buffer.origin)
%output.ptr = getelementptr inbounds float, ptr addrspace(1) %output, i64 %output.index.phys
store float %attention, ptr addrspace(1) %output.ptr, align 4
%output.p.next = add i32 %output.p, %block
br label %output.loop
output.done:
call void @llvm.nvvm.barrier0()
br label %job.finish
job.finish:
%job.next = add i32 %job, %groups
br label %job.loop
exit:
ret void
}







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
define internal float @recipe.kv.encode(float %value) #1 {
entry:
ret float %value
}
define internal float @recipe.kv.decode(float %value) #1 {
entry:
ret float %value
}


define internal float @recipe.kv.to.state(float %value) #1 {
entry:
%result = call float @recipe.decode(float %value)
ret float %result
}
define internal float @recipe.kv.from.state(float %value) #1 {
entry:
%result = call float @recipe.encode(float %value)
ret float %result
}

declare float @llvm.copysign.f32(float, float)
define internal i32 @recipe.dot4.su(i32 %a, i32 %b) #1 { entry:
%a0.s = lshr i32 %a, 0
%a0 = and i32 %a0.s, 255
%b0.s = shl i32 %b, 24
%b0 = ashr i32 %b0.s, 24
%a0.f = sitofp i32 %a0 to float
%b0.f = sitofp i32 %b0 to float
%p0 = fmul float %a0.f, %b0.f
%a1.s = lshr i32 %a, 8
%a1 = and i32 %a1.s, 255
%b1.s = shl i32 %b, 16
%b1 = ashr i32 %b1.s, 24
%a1.f = sitofp i32 %a1 to float
%b1.f = sitofp i32 %b1 to float
%p1 = fmul float %a1.f, %b1.f
%s1 = fadd float %p0, %p1
%a2.s = lshr i32 %a, 16
%a2 = and i32 %a2.s, 255
%b2.s = shl i32 %b, 8
%b2 = ashr i32 %b2.s, 24
%a2.f = sitofp i32 %a2 to float
%b2.f = sitofp i32 %b2 to float
%p2 = fmul float %a2.f, %b2.f
%s2 = fadd float %s1, %p2
%a3.s = lshr i32 %a, 24
%a3 = and i32 %a3.s, 255
%b3.s = shl i32 %b, 0
%b3 = ashr i32 %b3.s, 24
%a3.f = sitofp i32 %a3 to float
%b3.f = sitofp i32 %b3 to float
%p3 = fmul float %a3.f, %b3.f
%s3 = fadd float %s2, %p3
%result = fptosi float %s3 to i32
ret i32 %result
}
define internal i32 @recipe.dot4.ss(i32 %a, i32 %b) #1 { entry:
%a0.s = shl i32 %a, 24
%a0 = ashr i32 %a0.s, 24
%b0.s = shl i32 %b, 24
%b0 = ashr i32 %b0.s, 24
%a0.f = sitofp i32 %a0 to float
%b0.f = sitofp i32 %b0 to float
%p0 = fmul float %a0.f, %b0.f
%a1.s = shl i32 %a, 16
%a1 = ashr i32 %a1.s, 24
%b1.s = shl i32 %b, 16
%b1 = ashr i32 %b1.s, 24
%a1.f = sitofp i32 %a1 to float
%b1.f = sitofp i32 %b1 to float
%p1 = fmul float %a1.f, %b1.f
%s1 = fadd float %p0, %p1
%a2.s = shl i32 %a, 8
%a2 = ashr i32 %a2.s, 24
%b2.s = shl i32 %b, 8
%b2 = ashr i32 %b2.s, 24
%a2.f = sitofp i32 %a2 to float
%b2.f = sitofp i32 %b2 to float
%p2 = fmul float %a2.f, %b2.f
%s2 = fadd float %s1, %p2
%a3.s = shl i32 %a, 0
%a3 = ashr i32 %a3.s, 24
%b3.s = shl i32 %b, 0
%b3 = ashr i32 %b3.s, 24
%a3.f = sitofp i32 %a3 to float
%b3.f = sitofp i32 %b3 to float
%p3 = fmul float %a3.f, %b3.f
%s3 = fadd float %s2, %p3
%result = fptosi float %s3 to i32
ret i32 %result
}
define internal float @recipe.model.decode(ptr addrspace(1) %matrix, i64 %index, i32 %node) #1 {
entry:
switch i32 %node, label %decode.absent [
]
decode.absent:
unreachable
}



@recipe_knobs = addrspace(1) externally_initialized global i64 0, align 8






define internal i1 @recipe.model.q4k(i32 %node) #1 {
entry:
switch i32 %node, label %q4k.no [
]
q4k.yes:
ret i1 true
q4k.no:
ret i1 false
}
define internal i32 @recipe.model.int.width(i32 %node) #1 {
entry:
switch i32 %node, label %width.default [
]
width.default:
ret i32 0
}
define internal i1 @recipe.model.int.activations(i32 %node) #1 {
entry:
switch i32 %node, label %int.no [
]
int.yes:
ret i1 true
int.no:
ret i1 false
}
define internal i32 @recipe.model.int.step(i32 %node) #1 {
entry:
switch i32 %node, label %step.default [
]
step.default:
ret i32 32
}
define internal i1 @recipe.model.tail(i32 %node) #1 {
entry:
switch i32 %node, label %tail.no [
]
tail.yes:
ret i1 true
tail.no:
ret i1 false
}
define internal i32 @recipe.tile.bytes() #1 {
entry:
ret i32 7680
}
define internal i32 @recipe.model.plane.kind(i32 %node, i32 %plane) #1 {
entry:
switch i32 %node, label %kind.none [
]
kind.none:
ret i32 0
}
define internal i32 @recipe.model.plane.rows(i32 %node) #1 {
entry:
switch i32 %node, label %rows.none [
]
rows.none:
ret i32 -1
}
define internal i64 @recipe.model.plane.base(i32 %node) #1 {
entry:
switch i32 %node, label %base.none [
]
base.none:
ret i64 0
}
define internal i1 @recipe.model.q6k(i32 %node) #1 {
entry:
switch i32 %node, label %q6k.no [
]
q6k.yes:
ret i1 true
q6k.no:
ret i1 false
}
define internal i32 @recipe.model.block32(i32 %node) #1 {
entry:
switch i32 %node, label %kind.0 [
]
kind.1:
ret i32 1
kind.2:
ret i32 2
kind.3:
ret i32 3
kind.4:
ret i32 4
kind.0:
ret i32 0
}
define internal i64 @recipe.model.block32.stride(i32 %node) #1 {
entry:
switch i32 %node, label %stride.0 [
]
stride.18:
ret i64 18
stride.20:
ret i64 20
stride.34:
ret i64 34
stride.0:
ret i64 0
}
declare void @llvm.assume(i1)
attributes #4 = { nounwind "nvvm.maxnreg"="128" }
define internal void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.begin, i32 %n0.span, i32 %n1.begin, i32 %n1.span, i32 %n2.span, i32 %n2.begin) #3 {
entry:
%n0.value = getelementptr i8, ptr addrspace(1) %values, i64 0
%n0.context = getelementptr i8, ptr addrspace(1) %values, i64 1280
%n0.weights = getelementptr i8, ptr addrspace(1) %weights, i64 0
%clk.n0.zero = icmp eq i32 %tid, 0
%clk.n0.value = call i64 @recipe.clock()
%clk.n0.slot = select i1 %clk.n0.zero, i64 760, i64 784
%clk.n0.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n0.slot
store i64 %clk.n0.value, ptr addrspace(1) %clk.n0.ptr, align 8
call void @contraction_forward_body( ptr addrspace(1) %samples, ptr addrspace(1) %n0.weights, ptr addrspace(1) %n0.value, ptr addrspace(1) %samples, i32 %rows, i32 40, i32 8, i32 40, i32 8, i32 %n0.begin, i32 %n0.span, i32 0, i1 false, i1 false, i1 false, i1 false, i1 false, i32 8, i32 40, i32 40, i32 %threads, i64 0, i32 0 )
call void @grid_barrier(i32 %threads)
%n1.source = getelementptr i8, ptr addrspace(1) %values, i64 0
%n1.value = getelementptr i8, ptr addrspace(1) %values, i64 1288
%n1.context = getelementptr i8, ptr addrspace(1) %values, i64 2568
%n1.weights = getelementptr i8, ptr addrspace(1) %weights, i64 6400
%clk.n1.zero = icmp eq i32 %tid, 0
%clk.n1.value = call i64 @recipe.clock()
%clk.n1.slot = select i1 %clk.n1.zero, i64 768, i64 784
%clk.n1.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n1.slot
store i64 %clk.n1.value, ptr addrspace(1) %clk.n1.ptr, align 8
%n1.rope.at.channels = zext i32 40 to i64
%n1.rope.at.length = zext i32 8 to i64
%n1.rope.at.begin = zext i32 %n1.begin to i64
%n1.rope.at.span = zext i32 %n1.span to i64
%n1.rope.at.threads = zext i32 %threads to i64
%n1.rope.at.tid = zext i32 %tid to i64
%n1.rope.at.plane = mul i64 %n1.rope.at.channels, %n1.rope.at.span
%n1.rope.at.rows = zext i32 %rows to i64
%n1.rope.at.count = mul i64 %n1.rope.at.rows, %n1.rope.at.plane
br label %n1.rope.entry
n1.rope.entry:
br label %n1.rope.loop
n1.rope.loop:
%n1.rope.at.q = phi i64 [ %n1.rope.at.tid, %n1.rope.entry ], [ %n1.rope.at.next, %n1.rope.step ]
%n1.rope.at.more = icmp ult i64 %n1.rope.at.q, %n1.rope.at.count
br i1 %n1.rope.at.more, label %n1.rope.body, label %n1.rope.done
n1.rope.body:
%n1.rope.at.row = udiv i64 %n1.rope.at.q, %n1.rope.at.plane
%n1.rope.at.within = urem i64 %n1.rope.at.q, %n1.rope.at.plane
%n1.rope.at.channel = udiv i64 %n1.rope.at.within, %n1.rope.at.span
%n1.rope.at.offset = urem i64 %n1.rope.at.within, %n1.rope.at.span
%n1.rope.at.position = add i64 %n1.rope.at.offset, %n1.rope.at.begin
%n1.rope.at.row.base = mul i64 %n1.rope.at.row, 320
%n1.rope.at.channel.base = mul i64 %n1.rope.at.channel, %n1.rope.at.length
%n1.rope.at.local = add i64 %n1.rope.at.channel.base, %n1.rope.at.position
%n1.rope.at.p = add i64 %n1.rope.at.row.base, %n1.rope.at.local
%n1.rope.at.p.i32 = trunc i64 %n1.rope.at.p to i32
call void @rope_body( ptr addrspace(1) %n1.source, ptr addrspace(1) %n1.weights, ptr addrspace(1) %n1.value, i64 %n1.rope.at.p, i32 40, i32 8, i32 8, i32 8, i32 32, float 0x3FB99999A0000000, float 0x3FF0000000000000, float 0x3FF0000000000000, float 0x3FF0000000000000, float 0x0000000000000000, float 0x3FF0000000000000, i1 false, i1 false, i1 false, i32 0 )
br label %n1.rope.step
n1.rope.step:
%n1.rope.at.next = add i64 %n1.rope.at.q, %n1.rope.at.threads
br label %n1.rope.loop
n1.rope.done:
call void @grid_barrier(i32 %threads)
%n2.source = getelementptr i8, ptr addrspace(1) %values, i64 1288
%n2.attention.keys = getelementptr i8, ptr addrspace(1) %contexts, i64 192
%n2.value = getelementptr i8, ptr addrspace(1) %values, i64 2576
%n2.context = getelementptr i8, ptr addrspace(1) %contexts, i64 0
%n2.weights = getelementptr i8, ptr addrspace(1) %weights, i64 6400
%clk.n2.zero = icmp eq i32 %tid, 0
%clk.n2.value = call i64 @recipe.clock()
%clk.n2.slot = select i1 %clk.n2.zero, i64 776, i64 784
%clk.n2.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n2.slot
store i64 %clk.n2.value, ptr addrspace(1) %clk.n2.ptr, align 8
%n2.attention.single = icmp eq i32 %n2.span, 1
%n2.attention.fast = and i1 %n2.attention.single, true
%n2.attention.step.block = add i32 0, 0
%n2.attention.step.one = icmp eq i32 %n2.span, 1
%n2.attention.step.m = select i1 %n2.attention.step.one, i32 1, i32 8
%n2.attention.step.n = select i1 %n2.attention.step.one, i32 8, i32 8
%n2.attention.step.few = icmp ule i32 %n2.span, 4
%n2.attention.step.end = add i32 %n2.begin, %n2.span
br i1 %n2.attention.step.few, label %n2.attention.step.fast, label %n2.attention.step.generic
n2.attention.step.fast:
br label %n2.attention.step.loop
n2.attention.step.loop:
%n2.attention.step.position = phi i32 [ %n2.begin, %n2.attention.step.fast ], [ %n2.attention.step.next, %n2.attention.step.each ]
%n2.attention.step.more = icmp ult i32 %n2.attention.step.position, %n2.attention.step.end
br i1 %n2.attention.step.more, label %n2.attention.step.each, label %n2.attention.step.done
n2.attention.step.each:
call void @attention_forward_step_body( ptr addrspace(1) %n2.source, ptr addrspace(1) %n2.value, ptr addrspace(1) %n2.context, ptr addrspace(1) %n2.attention.keys, i32 192, i32 3, i32 24, i32 %n2.attention.step.position, i32 1, i32 %threads, i32 8, i32 0, i32 %n2.attention.step.block, i32 0 )
call void @grid_barrier(i32 %threads)
%n2.attention.step.next = add i32 %n2.attention.step.position, 1
br label %n2.attention.step.loop
n2.attention.step.generic:
call void @attention_forward_body( ptr addrspace(1) %n2.source, ptr addrspace(1) %n2.weights, ptr addrspace(1) %n2.value, ptr addrspace(1) %n2.context, ptr addrspace(1) %n2.attention.keys, i1 1, i32 %rows, i32 192, i32 3, i32 24, i32 %n2.begin, i32 %n2.span, i32 %n2.attention.step.m, i32 %n2.attention.step.n, i32 8, i32 %threads, i32 1, i32 1, i32 0, i32 0, i32 0, float 0x3EB0C6F7A0000000, i32 4, i32 0, i1 false, float 0x3FF0000000000000, i1 false, i32 8, i32 0 )
br label %n2.attention.step.done
n2.attention.step.done:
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
%timing.inference.start.base = getelementptr i8, ptr addrspace(1) %contexts, i64 744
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
call void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.begin, i32 %n0.span, i32 %n1.begin, i32 %n1.span, i32 %n2.span, i32 %n2.begin)
%lc.values = getelementptr i8, ptr addrspace(1) %values, i64 2576
%lc.column = getelementptr i8, ptr addrspace(1) %contexts, i64 816
%lc.position = sub i32 %n2.end, 1
%lc.position.wide = zext i32 %lc.position to i64
br label %lc.entry
lc.entry:
br label %lc.loop
lc.loop:
%lc.c = phi i32 [ %tid, %lc.entry ], [ %lc.c.next, %lc.step ]
%lc.more = icmp ult i32 %lc.c, 24
br i1 %lc.more, label %lc.step, label %lc.done
lc.step:
%lc.c.wide = zext i32 %lc.c to i64
%lc.row = mul i64 %lc.c.wide, 8
%lc.index = add i64 %lc.row, %lc.position.wide
%lc.from = getelementptr inbounds float, ptr addrspace(1) %lc.values, i64 %lc.index
%lc.value = load float, ptr addrspace(1) %lc.from
%lc.to = getelementptr inbounds float, ptr addrspace(1) %lc.column, i64 %lc.c.wide
store float %lc.value, ptr addrspace(1) %lc.to
%lc.c.next = add i32 %lc.c, %threads
br label %lc.loop
lc.done:
%timing.inference.end.clock = call i64 @recipe.clock()
%timing.inference.end.base = getelementptr i8, ptr addrspace(1) %contexts, i64 752
%timing.inference.end.prior = atomicrmw umax ptr addrspace(1) %timing.inference.end.base, i64 %timing.inference.end.clock monotonic
ret void
}
define protected ptx_kernel void @recipe_model_step(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %training) #4 {
entry:
%step.valid = icmp ult i32 %begin, 8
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




