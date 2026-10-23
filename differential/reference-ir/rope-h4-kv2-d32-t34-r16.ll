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


define internal i1 @recipe.oeq(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %result = fcmp oeq float %left.wide, %right.wide ret i1 %result }

define internal i1 @recipe.ogt(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %result = fcmp ogt float %left.wide, %right.wide ret i1 %result }





define internal float @recipe.from.u32(i32 %value) #1 { entry: %wide = uitofp i32 %value to float %result = call float @recipe.encode(float %wide) ret float %result }










define internal float @recipe.sqrt(float %value) #1 { entry: %wide = call float @recipe.decode(float %value) %computed = call float @llvm.sqrt.f32(float %wide) %result = call float @recipe.encode(float %computed) ret float %result }
define internal float @recipe.exp(float %value) #1 { entry: %wide = call float @recipe.decode(float %value) %computed = call float @recipe.math.exp(float %wide) %result = call float @recipe.encode(float %computed) ret float %result }






define internal float @recipe.state.add(float %left, float %right) #1 { entry: %result = fadd float %left, %right ret float %result }
define internal float @recipe.state.sub(float %left, float %right) #1 { entry: %result = fsub float %left, %right ret float %result }
define internal float @recipe.state.mul(float %left, float %right) #1 { entry: %result = fmul float %left, %right ret float %result }
define internal float @recipe.state.div(float %left, float %right) #1 { entry: %result = fdiv float %left, %right ret float %result }
define internal float @recipe.state.madd(float %sum, float %left, float %right) #1 { entry: %result = call float @llvm.fma.f32(float %left, float %right, float %sum) ret float %result }

define internal float @recipe.state.neg(float %value) #1 { entry: %result = fneg float %value ret float %result }


define internal i1 @recipe.state.ogt(float %left, float %right) #1 { entry: %result = fcmp ogt float %left, %right ret i1 %result }




define internal float @recipe.state.from.u1(i1 %value) #1 { entry: %result = uitofp i1 %value to float ret float %result }
define internal float @recipe.state.from.u32(i32 %value) #1 { entry: %result = uitofp i32 %value to float ret float %result }



define internal float @recipe.state.from.f32(float %value) #1 { entry: %wide = fadd float %value, 0.0 ret float %wide }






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

define internal i64 @recipe.clock() #1 { entry: %now = call i64 @llvm.nvvm.read.ptx.sreg.globaltimer() ret i64 %now }
define internal float @recipe.wave.partner(float %value, i32 %index) #1 { entry: %lane = lshr i32 %index, 2 %bits = bitcast float %value to i32 %partner.bits = call i32 @llvm.nvvm.shfl.sync.idx.i32(i32 -1, i32 %bits, i32 %lane, i32 31) %partner = bitcast i32 %partner.bits to float ret float %partner }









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


define internal float @recipe.model.decode(ptr addrspace(1) %matrix, i64 %index, i32 %node) #1 {
entry:
switch i32 %node, label %decode.absent [
]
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
define internal float @recipe_model_run_f32(ptr addrspace(1) %matrix, i64 %row, i64 %k, ptr addrspace(3) %x, i32 %stride, i64 %length) #1 {
entry:
%run.row.start = mul i64 %row, %length
%index = add i64 %run.row.start, %k
%run.block = udiv i64 %index, 1
%run.offset = mul i64 %run.block, 4
%run.base = getelementptr inbounds i8, ptr addrspace(1) %matrix, i64 %run.offset
%quant.0 = call float @recipe.state.from.u1(i1 false)
%quant.1 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 0
%quant.2 = load i32, ptr addrspace(1) %quant.1, align 4, !invariant.load !{}
%quant.3 = zext i32 %quant.2 to i64
%quant.4 = lshr i64 %quant.3, 0
%quant.5 = and i64 %quant.4, 255
%quant.6 = shl i64 %quant.5, 0
%quant.7 = or i64 0, %quant.6
%quant.8 = lshr i64 %quant.3, 8
%quant.9 = and i64 %quant.8, 255
%quant.10 = shl i64 %quant.9, 8
%quant.11 = or i64 %quant.7, %quant.10
%quant.12 = lshr i64 %quant.3, 16
%quant.13 = and i64 %quant.12, 255
%quant.14 = shl i64 %quant.13, 16
%quant.15 = or i64 %quant.11, %quant.14
%quant.16 = lshr i64 %quant.3, 24
%quant.17 = and i64 %quant.16, 255
%quant.18 = shl i64 %quant.17, 24
%quant.19 = or i64 %quant.15, %quant.18
%quant.20 = trunc i64 %quant.19 to i32
%quant.21 = bitcast i32 %quant.20 to float
%quant.22 = call float @recipe.state.from.f32(float %quant.21)
%quant.23 = call float @recipe.model.from.state(float %quant.22)
%quant.24 = call float @recipe.decode(float %quant.23)
%quant.25 = mul i32 %stride, 0
%quant.26 = getelementptr float, ptr addrspace(3) %x, i32 %quant.25
%quant.27 = load float, ptr addrspace(3) %quant.26
%quant.28 = call float @recipe.decode(float %quant.27)
%quant.29 = call float @recipe.state.madd(float %quant.0, float %quant.24, float %quant.28)
%quant.30 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 4
%quant.31 = getelementptr inbounds i8, ptr addrspace(1) %quant.30, i64 0
%quant.32 = load i32, ptr addrspace(1) %quant.31, align 4, !invariant.load !{}
%quant.33 = zext i32 %quant.32 to i64
%quant.34 = lshr i64 %quant.33, 0
%quant.35 = and i64 %quant.34, 255
%quant.36 = shl i64 %quant.35, 0
%quant.37 = or i64 0, %quant.36
%quant.38 = lshr i64 %quant.33, 8
%quant.39 = and i64 %quant.38, 255
%quant.40 = shl i64 %quant.39, 8
%quant.41 = or i64 %quant.37, %quant.40
%quant.42 = lshr i64 %quant.33, 16
%quant.43 = and i64 %quant.42, 255
%quant.44 = shl i64 %quant.43, 16
%quant.45 = or i64 %quant.41, %quant.44
%quant.46 = lshr i64 %quant.33, 24
%quant.47 = and i64 %quant.46, 255
%quant.48 = shl i64 %quant.47, 24
%quant.49 = or i64 %quant.45, %quant.48
%quant.50 = trunc i64 %quant.49 to i32
%quant.51 = bitcast i32 %quant.50 to float
%quant.52 = call float @recipe.state.from.f32(float %quant.51)
%quant.53 = call float @recipe.model.from.state(float %quant.52)
%quant.54 = call float @recipe.decode(float %quant.53)
%quant.55 = mul i32 %stride, 1
%quant.56 = getelementptr float, ptr addrspace(3) %x, i32 %quant.55
%quant.57 = load float, ptr addrspace(3) %quant.56
%quant.58 = call float @recipe.decode(float %quant.57)
%quant.59 = call float @recipe.state.madd(float %quant.29, float %quant.54, float %quant.58)
%quant.60 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 8
%quant.61 = getelementptr inbounds i8, ptr addrspace(1) %quant.60, i64 0
%quant.62 = load i32, ptr addrspace(1) %quant.61, align 4, !invariant.load !{}
%quant.63 = zext i32 %quant.62 to i64
%quant.64 = lshr i64 %quant.63, 0
%quant.65 = and i64 %quant.64, 255
%quant.66 = shl i64 %quant.65, 0
%quant.67 = or i64 0, %quant.66
%quant.68 = lshr i64 %quant.63, 8
%quant.69 = and i64 %quant.68, 255
%quant.70 = shl i64 %quant.69, 8
%quant.71 = or i64 %quant.67, %quant.70
%quant.72 = lshr i64 %quant.63, 16
%quant.73 = and i64 %quant.72, 255
%quant.74 = shl i64 %quant.73, 16
%quant.75 = or i64 %quant.71, %quant.74
%quant.76 = lshr i64 %quant.63, 24
%quant.77 = and i64 %quant.76, 255
%quant.78 = shl i64 %quant.77, 24
%quant.79 = or i64 %quant.75, %quant.78
%quant.80 = trunc i64 %quant.79 to i32
%quant.81 = bitcast i32 %quant.80 to float
%quant.82 = call float @recipe.state.from.f32(float %quant.81)
%quant.83 = call float @recipe.model.from.state(float %quant.82)
%quant.84 = call float @recipe.decode(float %quant.83)
%quant.85 = mul i32 %stride, 2
%quant.86 = getelementptr float, ptr addrspace(3) %x, i32 %quant.85
%quant.87 = load float, ptr addrspace(3) %quant.86
%quant.88 = call float @recipe.decode(float %quant.87)
%quant.89 = call float @recipe.state.madd(float %quant.59, float %quant.84, float %quant.88)
%quant.90 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 12
%quant.91 = getelementptr inbounds i8, ptr addrspace(1) %quant.90, i64 0
%quant.92 = load i32, ptr addrspace(1) %quant.91, align 4, !invariant.load !{}
%quant.93 = zext i32 %quant.92 to i64
%quant.94 = lshr i64 %quant.93, 0
%quant.95 = and i64 %quant.94, 255
%quant.96 = shl i64 %quant.95, 0
%quant.97 = or i64 0, %quant.96
%quant.98 = lshr i64 %quant.93, 8
%quant.99 = and i64 %quant.98, 255
%quant.100 = shl i64 %quant.99, 8
%quant.101 = or i64 %quant.97, %quant.100
%quant.102 = lshr i64 %quant.93, 16
%quant.103 = and i64 %quant.102, 255
%quant.104 = shl i64 %quant.103, 16
%quant.105 = or i64 %quant.101, %quant.104
%quant.106 = lshr i64 %quant.93, 24
%quant.107 = and i64 %quant.106, 255
%quant.108 = shl i64 %quant.107, 24
%quant.109 = or i64 %quant.105, %quant.108
%quant.110 = trunc i64 %quant.109 to i32
%quant.111 = bitcast i32 %quant.110 to float
%quant.112 = call float @recipe.state.from.f32(float %quant.111)
%quant.113 = call float @recipe.model.from.state(float %quant.112)
%quant.114 = call float @recipe.decode(float %quant.113)
%quant.115 = mul i32 %stride, 3
%quant.116 = getelementptr float, ptr addrspace(3) %x, i32 %quant.115
%quant.117 = load float, ptr addrspace(3) %quant.116
%quant.118 = call float @recipe.decode(float %quant.117)
%quant.119 = call float @recipe.state.madd(float %quant.89, float %quant.114, float %quant.118)
%quant.120 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 16
%quant.121 = getelementptr inbounds i8, ptr addrspace(1) %quant.120, i64 0
%quant.122 = load i32, ptr addrspace(1) %quant.121, align 4, !invariant.load !{}
%quant.123 = zext i32 %quant.122 to i64
%quant.124 = lshr i64 %quant.123, 0
%quant.125 = and i64 %quant.124, 255
%quant.126 = shl i64 %quant.125, 0
%quant.127 = or i64 0, %quant.126
%quant.128 = lshr i64 %quant.123, 8
%quant.129 = and i64 %quant.128, 255
%quant.130 = shl i64 %quant.129, 8
%quant.131 = or i64 %quant.127, %quant.130
%quant.132 = lshr i64 %quant.123, 16
%quant.133 = and i64 %quant.132, 255
%quant.134 = shl i64 %quant.133, 16
%quant.135 = or i64 %quant.131, %quant.134
%quant.136 = lshr i64 %quant.123, 24
%quant.137 = and i64 %quant.136, 255
%quant.138 = shl i64 %quant.137, 24
%quant.139 = or i64 %quant.135, %quant.138
%quant.140 = trunc i64 %quant.139 to i32
%quant.141 = bitcast i32 %quant.140 to float
%quant.142 = call float @recipe.state.from.f32(float %quant.141)
%quant.143 = call float @recipe.model.from.state(float %quant.142)
%quant.144 = call float @recipe.decode(float %quant.143)
%quant.145 = mul i32 %stride, 4
%quant.146 = getelementptr float, ptr addrspace(3) %x, i32 %quant.145
%quant.147 = load float, ptr addrspace(3) %quant.146
%quant.148 = call float @recipe.decode(float %quant.147)
%quant.149 = call float @recipe.state.madd(float %quant.119, float %quant.144, float %quant.148)
%quant.150 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 20
%quant.151 = getelementptr inbounds i8, ptr addrspace(1) %quant.150, i64 0
%quant.152 = load i32, ptr addrspace(1) %quant.151, align 4, !invariant.load !{}
%quant.153 = zext i32 %quant.152 to i64
%quant.154 = lshr i64 %quant.153, 0
%quant.155 = and i64 %quant.154, 255
%quant.156 = shl i64 %quant.155, 0
%quant.157 = or i64 0, %quant.156
%quant.158 = lshr i64 %quant.153, 8
%quant.159 = and i64 %quant.158, 255
%quant.160 = shl i64 %quant.159, 8
%quant.161 = or i64 %quant.157, %quant.160
%quant.162 = lshr i64 %quant.153, 16
%quant.163 = and i64 %quant.162, 255
%quant.164 = shl i64 %quant.163, 16
%quant.165 = or i64 %quant.161, %quant.164
%quant.166 = lshr i64 %quant.153, 24
%quant.167 = and i64 %quant.166, 255
%quant.168 = shl i64 %quant.167, 24
%quant.169 = or i64 %quant.165, %quant.168
%quant.170 = trunc i64 %quant.169 to i32
%quant.171 = bitcast i32 %quant.170 to float
%quant.172 = call float @recipe.state.from.f32(float %quant.171)
%quant.173 = call float @recipe.model.from.state(float %quant.172)
%quant.174 = call float @recipe.decode(float %quant.173)
%quant.175 = mul i32 %stride, 5
%quant.176 = getelementptr float, ptr addrspace(3) %x, i32 %quant.175
%quant.177 = load float, ptr addrspace(3) %quant.176
%quant.178 = call float @recipe.decode(float %quant.177)
%quant.179 = call float @recipe.state.madd(float %quant.149, float %quant.174, float %quant.178)
%quant.180 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 24
%quant.181 = getelementptr inbounds i8, ptr addrspace(1) %quant.180, i64 0
%quant.182 = load i32, ptr addrspace(1) %quant.181, align 4, !invariant.load !{}
%quant.183 = zext i32 %quant.182 to i64
%quant.184 = lshr i64 %quant.183, 0
%quant.185 = and i64 %quant.184, 255
%quant.186 = shl i64 %quant.185, 0
%quant.187 = or i64 0, %quant.186
%quant.188 = lshr i64 %quant.183, 8
%quant.189 = and i64 %quant.188, 255
%quant.190 = shl i64 %quant.189, 8
%quant.191 = or i64 %quant.187, %quant.190
%quant.192 = lshr i64 %quant.183, 16
%quant.193 = and i64 %quant.192, 255
%quant.194 = shl i64 %quant.193, 16
%quant.195 = or i64 %quant.191, %quant.194
%quant.196 = lshr i64 %quant.183, 24
%quant.197 = and i64 %quant.196, 255
%quant.198 = shl i64 %quant.197, 24
%quant.199 = or i64 %quant.195, %quant.198
%quant.200 = trunc i64 %quant.199 to i32
%quant.201 = bitcast i32 %quant.200 to float
%quant.202 = call float @recipe.state.from.f32(float %quant.201)
%quant.203 = call float @recipe.model.from.state(float %quant.202)
%quant.204 = call float @recipe.decode(float %quant.203)
%quant.205 = mul i32 %stride, 6
%quant.206 = getelementptr float, ptr addrspace(3) %x, i32 %quant.205
%quant.207 = load float, ptr addrspace(3) %quant.206
%quant.208 = call float @recipe.decode(float %quant.207)
%quant.209 = call float @recipe.state.madd(float %quant.179, float %quant.204, float %quant.208)
%quant.210 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 28
%quant.211 = getelementptr inbounds i8, ptr addrspace(1) %quant.210, i64 0
%quant.212 = load i32, ptr addrspace(1) %quant.211, align 4, !invariant.load !{}
%quant.213 = zext i32 %quant.212 to i64
%quant.214 = lshr i64 %quant.213, 0
%quant.215 = and i64 %quant.214, 255
%quant.216 = shl i64 %quant.215, 0
%quant.217 = or i64 0, %quant.216
%quant.218 = lshr i64 %quant.213, 8
%quant.219 = and i64 %quant.218, 255
%quant.220 = shl i64 %quant.219, 8
%quant.221 = or i64 %quant.217, %quant.220
%quant.222 = lshr i64 %quant.213, 16
%quant.223 = and i64 %quant.222, 255
%quant.224 = shl i64 %quant.223, 16
%quant.225 = or i64 %quant.221, %quant.224
%quant.226 = lshr i64 %quant.213, 24
%quant.227 = and i64 %quant.226, 255
%quant.228 = shl i64 %quant.227, 24
%quant.229 = or i64 %quant.225, %quant.228
%quant.230 = trunc i64 %quant.229 to i32
%quant.231 = bitcast i32 %quant.230 to float
%quant.232 = call float @recipe.state.from.f32(float %quant.231)
%quant.233 = call float @recipe.model.from.state(float %quant.232)
%quant.234 = call float @recipe.decode(float %quant.233)
%quant.235 = mul i32 %stride, 7
%quant.236 = getelementptr float, ptr addrspace(3) %x, i32 %quant.235
%quant.237 = load float, ptr addrspace(3) %quant.236
%quant.238 = call float @recipe.decode(float %quant.237)
%quant.239 = call float @recipe.state.madd(float %quant.209, float %quant.234, float %quant.238)
%quant.240 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 32
%quant.241 = getelementptr inbounds i8, ptr addrspace(1) %quant.240, i64 0
%quant.242 = load i32, ptr addrspace(1) %quant.241, align 4, !invariant.load !{}
%quant.243 = zext i32 %quant.242 to i64
%quant.244 = lshr i64 %quant.243, 0
%quant.245 = and i64 %quant.244, 255
%quant.246 = shl i64 %quant.245, 0
%quant.247 = or i64 0, %quant.246
%quant.248 = lshr i64 %quant.243, 8
%quant.249 = and i64 %quant.248, 255
%quant.250 = shl i64 %quant.249, 8
%quant.251 = or i64 %quant.247, %quant.250
%quant.252 = lshr i64 %quant.243, 16
%quant.253 = and i64 %quant.252, 255
%quant.254 = shl i64 %quant.253, 16
%quant.255 = or i64 %quant.251, %quant.254
%quant.256 = lshr i64 %quant.243, 24
%quant.257 = and i64 %quant.256, 255
%quant.258 = shl i64 %quant.257, 24
%quant.259 = or i64 %quant.255, %quant.258
%quant.260 = trunc i64 %quant.259 to i32
%quant.261 = bitcast i32 %quant.260 to float
%quant.262 = call float @recipe.state.from.f32(float %quant.261)
%quant.263 = call float @recipe.model.from.state(float %quant.262)
%quant.264 = call float @recipe.decode(float %quant.263)
%quant.265 = mul i32 %stride, 8
%quant.266 = getelementptr float, ptr addrspace(3) %x, i32 %quant.265
%quant.267 = load float, ptr addrspace(3) %quant.266
%quant.268 = call float @recipe.decode(float %quant.267)
%quant.269 = call float @recipe.state.madd(float %quant.239, float %quant.264, float %quant.268)
%quant.270 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 36
%quant.271 = getelementptr inbounds i8, ptr addrspace(1) %quant.270, i64 0
%quant.272 = load i32, ptr addrspace(1) %quant.271, align 4, !invariant.load !{}
%quant.273 = zext i32 %quant.272 to i64
%quant.274 = lshr i64 %quant.273, 0
%quant.275 = and i64 %quant.274, 255
%quant.276 = shl i64 %quant.275, 0
%quant.277 = or i64 0, %quant.276
%quant.278 = lshr i64 %quant.273, 8
%quant.279 = and i64 %quant.278, 255
%quant.280 = shl i64 %quant.279, 8
%quant.281 = or i64 %quant.277, %quant.280
%quant.282 = lshr i64 %quant.273, 16
%quant.283 = and i64 %quant.282, 255
%quant.284 = shl i64 %quant.283, 16
%quant.285 = or i64 %quant.281, %quant.284
%quant.286 = lshr i64 %quant.273, 24
%quant.287 = and i64 %quant.286, 255
%quant.288 = shl i64 %quant.287, 24
%quant.289 = or i64 %quant.285, %quant.288
%quant.290 = trunc i64 %quant.289 to i32
%quant.291 = bitcast i32 %quant.290 to float
%quant.292 = call float @recipe.state.from.f32(float %quant.291)
%quant.293 = call float @recipe.model.from.state(float %quant.292)
%quant.294 = call float @recipe.decode(float %quant.293)
%quant.295 = mul i32 %stride, 9
%quant.296 = getelementptr float, ptr addrspace(3) %x, i32 %quant.295
%quant.297 = load float, ptr addrspace(3) %quant.296
%quant.298 = call float @recipe.decode(float %quant.297)
%quant.299 = call float @recipe.state.madd(float %quant.269, float %quant.294, float %quant.298)
%quant.300 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 40
%quant.301 = getelementptr inbounds i8, ptr addrspace(1) %quant.300, i64 0
%quant.302 = load i32, ptr addrspace(1) %quant.301, align 4, !invariant.load !{}
%quant.303 = zext i32 %quant.302 to i64
%quant.304 = lshr i64 %quant.303, 0
%quant.305 = and i64 %quant.304, 255
%quant.306 = shl i64 %quant.305, 0
%quant.307 = or i64 0, %quant.306
%quant.308 = lshr i64 %quant.303, 8
%quant.309 = and i64 %quant.308, 255
%quant.310 = shl i64 %quant.309, 8
%quant.311 = or i64 %quant.307, %quant.310
%quant.312 = lshr i64 %quant.303, 16
%quant.313 = and i64 %quant.312, 255
%quant.314 = shl i64 %quant.313, 16
%quant.315 = or i64 %quant.311, %quant.314
%quant.316 = lshr i64 %quant.303, 24
%quant.317 = and i64 %quant.316, 255
%quant.318 = shl i64 %quant.317, 24
%quant.319 = or i64 %quant.315, %quant.318
%quant.320 = trunc i64 %quant.319 to i32
%quant.321 = bitcast i32 %quant.320 to float
%quant.322 = call float @recipe.state.from.f32(float %quant.321)
%quant.323 = call float @recipe.model.from.state(float %quant.322)
%quant.324 = call float @recipe.decode(float %quant.323)
%quant.325 = mul i32 %stride, 10
%quant.326 = getelementptr float, ptr addrspace(3) %x, i32 %quant.325
%quant.327 = load float, ptr addrspace(3) %quant.326
%quant.328 = call float @recipe.decode(float %quant.327)
%quant.329 = call float @recipe.state.madd(float %quant.299, float %quant.324, float %quant.328)
%quant.330 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 44
%quant.331 = getelementptr inbounds i8, ptr addrspace(1) %quant.330, i64 0
%quant.332 = load i32, ptr addrspace(1) %quant.331, align 4, !invariant.load !{}
%quant.333 = zext i32 %quant.332 to i64
%quant.334 = lshr i64 %quant.333, 0
%quant.335 = and i64 %quant.334, 255
%quant.336 = shl i64 %quant.335, 0
%quant.337 = or i64 0, %quant.336
%quant.338 = lshr i64 %quant.333, 8
%quant.339 = and i64 %quant.338, 255
%quant.340 = shl i64 %quant.339, 8
%quant.341 = or i64 %quant.337, %quant.340
%quant.342 = lshr i64 %quant.333, 16
%quant.343 = and i64 %quant.342, 255
%quant.344 = shl i64 %quant.343, 16
%quant.345 = or i64 %quant.341, %quant.344
%quant.346 = lshr i64 %quant.333, 24
%quant.347 = and i64 %quant.346, 255
%quant.348 = shl i64 %quant.347, 24
%quant.349 = or i64 %quant.345, %quant.348
%quant.350 = trunc i64 %quant.349 to i32
%quant.351 = bitcast i32 %quant.350 to float
%quant.352 = call float @recipe.state.from.f32(float %quant.351)
%quant.353 = call float @recipe.model.from.state(float %quant.352)
%quant.354 = call float @recipe.decode(float %quant.353)
%quant.355 = mul i32 %stride, 11
%quant.356 = getelementptr float, ptr addrspace(3) %x, i32 %quant.355
%quant.357 = load float, ptr addrspace(3) %quant.356
%quant.358 = call float @recipe.decode(float %quant.357)
%quant.359 = call float @recipe.state.madd(float %quant.329, float %quant.354, float %quant.358)
%quant.360 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 48
%quant.361 = getelementptr inbounds i8, ptr addrspace(1) %quant.360, i64 0
%quant.362 = load i32, ptr addrspace(1) %quant.361, align 4, !invariant.load !{}
%quant.363 = zext i32 %quant.362 to i64
%quant.364 = lshr i64 %quant.363, 0
%quant.365 = and i64 %quant.364, 255
%quant.366 = shl i64 %quant.365, 0
%quant.367 = or i64 0, %quant.366
%quant.368 = lshr i64 %quant.363, 8
%quant.369 = and i64 %quant.368, 255
%quant.370 = shl i64 %quant.369, 8
%quant.371 = or i64 %quant.367, %quant.370
%quant.372 = lshr i64 %quant.363, 16
%quant.373 = and i64 %quant.372, 255
%quant.374 = shl i64 %quant.373, 16
%quant.375 = or i64 %quant.371, %quant.374
%quant.376 = lshr i64 %quant.363, 24
%quant.377 = and i64 %quant.376, 255
%quant.378 = shl i64 %quant.377, 24
%quant.379 = or i64 %quant.375, %quant.378
%quant.380 = trunc i64 %quant.379 to i32
%quant.381 = bitcast i32 %quant.380 to float
%quant.382 = call float @recipe.state.from.f32(float %quant.381)
%quant.383 = call float @recipe.model.from.state(float %quant.382)
%quant.384 = call float @recipe.decode(float %quant.383)
%quant.385 = mul i32 %stride, 12
%quant.386 = getelementptr float, ptr addrspace(3) %x, i32 %quant.385
%quant.387 = load float, ptr addrspace(3) %quant.386
%quant.388 = call float @recipe.decode(float %quant.387)
%quant.389 = call float @recipe.state.madd(float %quant.359, float %quant.384, float %quant.388)
%quant.390 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 52
%quant.391 = getelementptr inbounds i8, ptr addrspace(1) %quant.390, i64 0
%quant.392 = load i32, ptr addrspace(1) %quant.391, align 4, !invariant.load !{}
%quant.393 = zext i32 %quant.392 to i64
%quant.394 = lshr i64 %quant.393, 0
%quant.395 = and i64 %quant.394, 255
%quant.396 = shl i64 %quant.395, 0
%quant.397 = or i64 0, %quant.396
%quant.398 = lshr i64 %quant.393, 8
%quant.399 = and i64 %quant.398, 255
%quant.400 = shl i64 %quant.399, 8
%quant.401 = or i64 %quant.397, %quant.400
%quant.402 = lshr i64 %quant.393, 16
%quant.403 = and i64 %quant.402, 255
%quant.404 = shl i64 %quant.403, 16
%quant.405 = or i64 %quant.401, %quant.404
%quant.406 = lshr i64 %quant.393, 24
%quant.407 = and i64 %quant.406, 255
%quant.408 = shl i64 %quant.407, 24
%quant.409 = or i64 %quant.405, %quant.408
%quant.410 = trunc i64 %quant.409 to i32
%quant.411 = bitcast i32 %quant.410 to float
%quant.412 = call float @recipe.state.from.f32(float %quant.411)
%quant.413 = call float @recipe.model.from.state(float %quant.412)
%quant.414 = call float @recipe.decode(float %quant.413)
%quant.415 = mul i32 %stride, 13
%quant.416 = getelementptr float, ptr addrspace(3) %x, i32 %quant.415
%quant.417 = load float, ptr addrspace(3) %quant.416
%quant.418 = call float @recipe.decode(float %quant.417)
%quant.419 = call float @recipe.state.madd(float %quant.389, float %quant.414, float %quant.418)
%quant.420 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 56
%quant.421 = getelementptr inbounds i8, ptr addrspace(1) %quant.420, i64 0
%quant.422 = load i32, ptr addrspace(1) %quant.421, align 4, !invariant.load !{}
%quant.423 = zext i32 %quant.422 to i64
%quant.424 = lshr i64 %quant.423, 0
%quant.425 = and i64 %quant.424, 255
%quant.426 = shl i64 %quant.425, 0
%quant.427 = or i64 0, %quant.426
%quant.428 = lshr i64 %quant.423, 8
%quant.429 = and i64 %quant.428, 255
%quant.430 = shl i64 %quant.429, 8
%quant.431 = or i64 %quant.427, %quant.430
%quant.432 = lshr i64 %quant.423, 16
%quant.433 = and i64 %quant.432, 255
%quant.434 = shl i64 %quant.433, 16
%quant.435 = or i64 %quant.431, %quant.434
%quant.436 = lshr i64 %quant.423, 24
%quant.437 = and i64 %quant.436, 255
%quant.438 = shl i64 %quant.437, 24
%quant.439 = or i64 %quant.435, %quant.438
%quant.440 = trunc i64 %quant.439 to i32
%quant.441 = bitcast i32 %quant.440 to float
%quant.442 = call float @recipe.state.from.f32(float %quant.441)
%quant.443 = call float @recipe.model.from.state(float %quant.442)
%quant.444 = call float @recipe.decode(float %quant.443)
%quant.445 = mul i32 %stride, 14
%quant.446 = getelementptr float, ptr addrspace(3) %x, i32 %quant.445
%quant.447 = load float, ptr addrspace(3) %quant.446
%quant.448 = call float @recipe.decode(float %quant.447)
%quant.449 = call float @recipe.state.madd(float %quant.419, float %quant.444, float %quant.448)
%quant.450 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 60
%quant.451 = getelementptr inbounds i8, ptr addrspace(1) %quant.450, i64 0
%quant.452 = load i32, ptr addrspace(1) %quant.451, align 4, !invariant.load !{}
%quant.453 = zext i32 %quant.452 to i64
%quant.454 = lshr i64 %quant.453, 0
%quant.455 = and i64 %quant.454, 255
%quant.456 = shl i64 %quant.455, 0
%quant.457 = or i64 0, %quant.456
%quant.458 = lshr i64 %quant.453, 8
%quant.459 = and i64 %quant.458, 255
%quant.460 = shl i64 %quant.459, 8
%quant.461 = or i64 %quant.457, %quant.460
%quant.462 = lshr i64 %quant.453, 16
%quant.463 = and i64 %quant.462, 255
%quant.464 = shl i64 %quant.463, 16
%quant.465 = or i64 %quant.461, %quant.464
%quant.466 = lshr i64 %quant.453, 24
%quant.467 = and i64 %quant.466, 255
%quant.468 = shl i64 %quant.467, 24
%quant.469 = or i64 %quant.465, %quant.468
%quant.470 = trunc i64 %quant.469 to i32
%quant.471 = bitcast i32 %quant.470 to float
%quant.472 = call float @recipe.state.from.f32(float %quant.471)
%quant.473 = call float @recipe.model.from.state(float %quant.472)
%quant.474 = call float @recipe.decode(float %quant.473)
%quant.475 = mul i32 %stride, 15
%quant.476 = getelementptr float, ptr addrspace(3) %x, i32 %quant.475
%quant.477 = load float, ptr addrspace(3) %quant.476
%quant.478 = call float @recipe.decode(float %quant.477)
%quant.479 = call float @recipe.state.madd(float %quant.449, float %quant.474, float %quant.478)
%quant.480 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 64
%quant.481 = getelementptr inbounds i8, ptr addrspace(1) %quant.480, i64 0
%quant.482 = load i32, ptr addrspace(1) %quant.481, align 4, !invariant.load !{}
%quant.483 = zext i32 %quant.482 to i64
%quant.484 = lshr i64 %quant.483, 0
%quant.485 = and i64 %quant.484, 255
%quant.486 = shl i64 %quant.485, 0
%quant.487 = or i64 0, %quant.486
%quant.488 = lshr i64 %quant.483, 8
%quant.489 = and i64 %quant.488, 255
%quant.490 = shl i64 %quant.489, 8
%quant.491 = or i64 %quant.487, %quant.490
%quant.492 = lshr i64 %quant.483, 16
%quant.493 = and i64 %quant.492, 255
%quant.494 = shl i64 %quant.493, 16
%quant.495 = or i64 %quant.491, %quant.494
%quant.496 = lshr i64 %quant.483, 24
%quant.497 = and i64 %quant.496, 255
%quant.498 = shl i64 %quant.497, 24
%quant.499 = or i64 %quant.495, %quant.498
%quant.500 = trunc i64 %quant.499 to i32
%quant.501 = bitcast i32 %quant.500 to float
%quant.502 = call float @recipe.state.from.f32(float %quant.501)
%quant.503 = call float @recipe.model.from.state(float %quant.502)
%quant.504 = call float @recipe.decode(float %quant.503)
%quant.505 = mul i32 %stride, 16
%quant.506 = getelementptr float, ptr addrspace(3) %x, i32 %quant.505
%quant.507 = load float, ptr addrspace(3) %quant.506
%quant.508 = call float @recipe.decode(float %quant.507)
%quant.509 = call float @recipe.state.madd(float %quant.479, float %quant.504, float %quant.508)
%quant.510 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 68
%quant.511 = getelementptr inbounds i8, ptr addrspace(1) %quant.510, i64 0
%quant.512 = load i32, ptr addrspace(1) %quant.511, align 4, !invariant.load !{}
%quant.513 = zext i32 %quant.512 to i64
%quant.514 = lshr i64 %quant.513, 0
%quant.515 = and i64 %quant.514, 255
%quant.516 = shl i64 %quant.515, 0
%quant.517 = or i64 0, %quant.516
%quant.518 = lshr i64 %quant.513, 8
%quant.519 = and i64 %quant.518, 255
%quant.520 = shl i64 %quant.519, 8
%quant.521 = or i64 %quant.517, %quant.520
%quant.522 = lshr i64 %quant.513, 16
%quant.523 = and i64 %quant.522, 255
%quant.524 = shl i64 %quant.523, 16
%quant.525 = or i64 %quant.521, %quant.524
%quant.526 = lshr i64 %quant.513, 24
%quant.527 = and i64 %quant.526, 255
%quant.528 = shl i64 %quant.527, 24
%quant.529 = or i64 %quant.525, %quant.528
%quant.530 = trunc i64 %quant.529 to i32
%quant.531 = bitcast i32 %quant.530 to float
%quant.532 = call float @recipe.state.from.f32(float %quant.531)
%quant.533 = call float @recipe.model.from.state(float %quant.532)
%quant.534 = call float @recipe.decode(float %quant.533)
%quant.535 = mul i32 %stride, 17
%quant.536 = getelementptr float, ptr addrspace(3) %x, i32 %quant.535
%quant.537 = load float, ptr addrspace(3) %quant.536
%quant.538 = call float @recipe.decode(float %quant.537)
%quant.539 = call float @recipe.state.madd(float %quant.509, float %quant.534, float %quant.538)
%quant.540 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 72
%quant.541 = getelementptr inbounds i8, ptr addrspace(1) %quant.540, i64 0
%quant.542 = load i32, ptr addrspace(1) %quant.541, align 4, !invariant.load !{}
%quant.543 = zext i32 %quant.542 to i64
%quant.544 = lshr i64 %quant.543, 0
%quant.545 = and i64 %quant.544, 255
%quant.546 = shl i64 %quant.545, 0
%quant.547 = or i64 0, %quant.546
%quant.548 = lshr i64 %quant.543, 8
%quant.549 = and i64 %quant.548, 255
%quant.550 = shl i64 %quant.549, 8
%quant.551 = or i64 %quant.547, %quant.550
%quant.552 = lshr i64 %quant.543, 16
%quant.553 = and i64 %quant.552, 255
%quant.554 = shl i64 %quant.553, 16
%quant.555 = or i64 %quant.551, %quant.554
%quant.556 = lshr i64 %quant.543, 24
%quant.557 = and i64 %quant.556, 255
%quant.558 = shl i64 %quant.557, 24
%quant.559 = or i64 %quant.555, %quant.558
%quant.560 = trunc i64 %quant.559 to i32
%quant.561 = bitcast i32 %quant.560 to float
%quant.562 = call float @recipe.state.from.f32(float %quant.561)
%quant.563 = call float @recipe.model.from.state(float %quant.562)
%quant.564 = call float @recipe.decode(float %quant.563)
%quant.565 = mul i32 %stride, 18
%quant.566 = getelementptr float, ptr addrspace(3) %x, i32 %quant.565
%quant.567 = load float, ptr addrspace(3) %quant.566
%quant.568 = call float @recipe.decode(float %quant.567)
%quant.569 = call float @recipe.state.madd(float %quant.539, float %quant.564, float %quant.568)
%quant.570 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 76
%quant.571 = getelementptr inbounds i8, ptr addrspace(1) %quant.570, i64 0
%quant.572 = load i32, ptr addrspace(1) %quant.571, align 4, !invariant.load !{}
%quant.573 = zext i32 %quant.572 to i64
%quant.574 = lshr i64 %quant.573, 0
%quant.575 = and i64 %quant.574, 255
%quant.576 = shl i64 %quant.575, 0
%quant.577 = or i64 0, %quant.576
%quant.578 = lshr i64 %quant.573, 8
%quant.579 = and i64 %quant.578, 255
%quant.580 = shl i64 %quant.579, 8
%quant.581 = or i64 %quant.577, %quant.580
%quant.582 = lshr i64 %quant.573, 16
%quant.583 = and i64 %quant.582, 255
%quant.584 = shl i64 %quant.583, 16
%quant.585 = or i64 %quant.581, %quant.584
%quant.586 = lshr i64 %quant.573, 24
%quant.587 = and i64 %quant.586, 255
%quant.588 = shl i64 %quant.587, 24
%quant.589 = or i64 %quant.585, %quant.588
%quant.590 = trunc i64 %quant.589 to i32
%quant.591 = bitcast i32 %quant.590 to float
%quant.592 = call float @recipe.state.from.f32(float %quant.591)
%quant.593 = call float @recipe.model.from.state(float %quant.592)
%quant.594 = call float @recipe.decode(float %quant.593)
%quant.595 = mul i32 %stride, 19
%quant.596 = getelementptr float, ptr addrspace(3) %x, i32 %quant.595
%quant.597 = load float, ptr addrspace(3) %quant.596
%quant.598 = call float @recipe.decode(float %quant.597)
%quant.599 = call float @recipe.state.madd(float %quant.569, float %quant.594, float %quant.598)
%quant.600 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 80
%quant.601 = getelementptr inbounds i8, ptr addrspace(1) %quant.600, i64 0
%quant.602 = load i32, ptr addrspace(1) %quant.601, align 4, !invariant.load !{}
%quant.603 = zext i32 %quant.602 to i64
%quant.604 = lshr i64 %quant.603, 0
%quant.605 = and i64 %quant.604, 255
%quant.606 = shl i64 %quant.605, 0
%quant.607 = or i64 0, %quant.606
%quant.608 = lshr i64 %quant.603, 8
%quant.609 = and i64 %quant.608, 255
%quant.610 = shl i64 %quant.609, 8
%quant.611 = or i64 %quant.607, %quant.610
%quant.612 = lshr i64 %quant.603, 16
%quant.613 = and i64 %quant.612, 255
%quant.614 = shl i64 %quant.613, 16
%quant.615 = or i64 %quant.611, %quant.614
%quant.616 = lshr i64 %quant.603, 24
%quant.617 = and i64 %quant.616, 255
%quant.618 = shl i64 %quant.617, 24
%quant.619 = or i64 %quant.615, %quant.618
%quant.620 = trunc i64 %quant.619 to i32
%quant.621 = bitcast i32 %quant.620 to float
%quant.622 = call float @recipe.state.from.f32(float %quant.621)
%quant.623 = call float @recipe.model.from.state(float %quant.622)
%quant.624 = call float @recipe.decode(float %quant.623)
%quant.625 = mul i32 %stride, 20
%quant.626 = getelementptr float, ptr addrspace(3) %x, i32 %quant.625
%quant.627 = load float, ptr addrspace(3) %quant.626
%quant.628 = call float @recipe.decode(float %quant.627)
%quant.629 = call float @recipe.state.madd(float %quant.599, float %quant.624, float %quant.628)
%quant.630 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 84
%quant.631 = getelementptr inbounds i8, ptr addrspace(1) %quant.630, i64 0
%quant.632 = load i32, ptr addrspace(1) %quant.631, align 4, !invariant.load !{}
%quant.633 = zext i32 %quant.632 to i64
%quant.634 = lshr i64 %quant.633, 0
%quant.635 = and i64 %quant.634, 255
%quant.636 = shl i64 %quant.635, 0
%quant.637 = or i64 0, %quant.636
%quant.638 = lshr i64 %quant.633, 8
%quant.639 = and i64 %quant.638, 255
%quant.640 = shl i64 %quant.639, 8
%quant.641 = or i64 %quant.637, %quant.640
%quant.642 = lshr i64 %quant.633, 16
%quant.643 = and i64 %quant.642, 255
%quant.644 = shl i64 %quant.643, 16
%quant.645 = or i64 %quant.641, %quant.644
%quant.646 = lshr i64 %quant.633, 24
%quant.647 = and i64 %quant.646, 255
%quant.648 = shl i64 %quant.647, 24
%quant.649 = or i64 %quant.645, %quant.648
%quant.650 = trunc i64 %quant.649 to i32
%quant.651 = bitcast i32 %quant.650 to float
%quant.652 = call float @recipe.state.from.f32(float %quant.651)
%quant.653 = call float @recipe.model.from.state(float %quant.652)
%quant.654 = call float @recipe.decode(float %quant.653)
%quant.655 = mul i32 %stride, 21
%quant.656 = getelementptr float, ptr addrspace(3) %x, i32 %quant.655
%quant.657 = load float, ptr addrspace(3) %quant.656
%quant.658 = call float @recipe.decode(float %quant.657)
%quant.659 = call float @recipe.state.madd(float %quant.629, float %quant.654, float %quant.658)
%quant.660 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 88
%quant.661 = getelementptr inbounds i8, ptr addrspace(1) %quant.660, i64 0
%quant.662 = load i32, ptr addrspace(1) %quant.661, align 4, !invariant.load !{}
%quant.663 = zext i32 %quant.662 to i64
%quant.664 = lshr i64 %quant.663, 0
%quant.665 = and i64 %quant.664, 255
%quant.666 = shl i64 %quant.665, 0
%quant.667 = or i64 0, %quant.666
%quant.668 = lshr i64 %quant.663, 8
%quant.669 = and i64 %quant.668, 255
%quant.670 = shl i64 %quant.669, 8
%quant.671 = or i64 %quant.667, %quant.670
%quant.672 = lshr i64 %quant.663, 16
%quant.673 = and i64 %quant.672, 255
%quant.674 = shl i64 %quant.673, 16
%quant.675 = or i64 %quant.671, %quant.674
%quant.676 = lshr i64 %quant.663, 24
%quant.677 = and i64 %quant.676, 255
%quant.678 = shl i64 %quant.677, 24
%quant.679 = or i64 %quant.675, %quant.678
%quant.680 = trunc i64 %quant.679 to i32
%quant.681 = bitcast i32 %quant.680 to float
%quant.682 = call float @recipe.state.from.f32(float %quant.681)
%quant.683 = call float @recipe.model.from.state(float %quant.682)
%quant.684 = call float @recipe.decode(float %quant.683)
%quant.685 = mul i32 %stride, 22
%quant.686 = getelementptr float, ptr addrspace(3) %x, i32 %quant.685
%quant.687 = load float, ptr addrspace(3) %quant.686
%quant.688 = call float @recipe.decode(float %quant.687)
%quant.689 = call float @recipe.state.madd(float %quant.659, float %quant.684, float %quant.688)
%quant.690 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 92
%quant.691 = getelementptr inbounds i8, ptr addrspace(1) %quant.690, i64 0
%quant.692 = load i32, ptr addrspace(1) %quant.691, align 4, !invariant.load !{}
%quant.693 = zext i32 %quant.692 to i64
%quant.694 = lshr i64 %quant.693, 0
%quant.695 = and i64 %quant.694, 255
%quant.696 = shl i64 %quant.695, 0
%quant.697 = or i64 0, %quant.696
%quant.698 = lshr i64 %quant.693, 8
%quant.699 = and i64 %quant.698, 255
%quant.700 = shl i64 %quant.699, 8
%quant.701 = or i64 %quant.697, %quant.700
%quant.702 = lshr i64 %quant.693, 16
%quant.703 = and i64 %quant.702, 255
%quant.704 = shl i64 %quant.703, 16
%quant.705 = or i64 %quant.701, %quant.704
%quant.706 = lshr i64 %quant.693, 24
%quant.707 = and i64 %quant.706, 255
%quant.708 = shl i64 %quant.707, 24
%quant.709 = or i64 %quant.705, %quant.708
%quant.710 = trunc i64 %quant.709 to i32
%quant.711 = bitcast i32 %quant.710 to float
%quant.712 = call float @recipe.state.from.f32(float %quant.711)
%quant.713 = call float @recipe.model.from.state(float %quant.712)
%quant.714 = call float @recipe.decode(float %quant.713)
%quant.715 = mul i32 %stride, 23
%quant.716 = getelementptr float, ptr addrspace(3) %x, i32 %quant.715
%quant.717 = load float, ptr addrspace(3) %quant.716
%quant.718 = call float @recipe.decode(float %quant.717)
%quant.719 = call float @recipe.state.madd(float %quant.689, float %quant.714, float %quant.718)
%quant.720 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 96
%quant.721 = getelementptr inbounds i8, ptr addrspace(1) %quant.720, i64 0
%quant.722 = load i32, ptr addrspace(1) %quant.721, align 4, !invariant.load !{}
%quant.723 = zext i32 %quant.722 to i64
%quant.724 = lshr i64 %quant.723, 0
%quant.725 = and i64 %quant.724, 255
%quant.726 = shl i64 %quant.725, 0
%quant.727 = or i64 0, %quant.726
%quant.728 = lshr i64 %quant.723, 8
%quant.729 = and i64 %quant.728, 255
%quant.730 = shl i64 %quant.729, 8
%quant.731 = or i64 %quant.727, %quant.730
%quant.732 = lshr i64 %quant.723, 16
%quant.733 = and i64 %quant.732, 255
%quant.734 = shl i64 %quant.733, 16
%quant.735 = or i64 %quant.731, %quant.734
%quant.736 = lshr i64 %quant.723, 24
%quant.737 = and i64 %quant.736, 255
%quant.738 = shl i64 %quant.737, 24
%quant.739 = or i64 %quant.735, %quant.738
%quant.740 = trunc i64 %quant.739 to i32
%quant.741 = bitcast i32 %quant.740 to float
%quant.742 = call float @recipe.state.from.f32(float %quant.741)
%quant.743 = call float @recipe.model.from.state(float %quant.742)
%quant.744 = call float @recipe.decode(float %quant.743)
%quant.745 = mul i32 %stride, 24
%quant.746 = getelementptr float, ptr addrspace(3) %x, i32 %quant.745
%quant.747 = load float, ptr addrspace(3) %quant.746
%quant.748 = call float @recipe.decode(float %quant.747)
%quant.749 = call float @recipe.state.madd(float %quant.719, float %quant.744, float %quant.748)
%quant.750 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 100
%quant.751 = getelementptr inbounds i8, ptr addrspace(1) %quant.750, i64 0
%quant.752 = load i32, ptr addrspace(1) %quant.751, align 4, !invariant.load !{}
%quant.753 = zext i32 %quant.752 to i64
%quant.754 = lshr i64 %quant.753, 0
%quant.755 = and i64 %quant.754, 255
%quant.756 = shl i64 %quant.755, 0
%quant.757 = or i64 0, %quant.756
%quant.758 = lshr i64 %quant.753, 8
%quant.759 = and i64 %quant.758, 255
%quant.760 = shl i64 %quant.759, 8
%quant.761 = or i64 %quant.757, %quant.760
%quant.762 = lshr i64 %quant.753, 16
%quant.763 = and i64 %quant.762, 255
%quant.764 = shl i64 %quant.763, 16
%quant.765 = or i64 %quant.761, %quant.764
%quant.766 = lshr i64 %quant.753, 24
%quant.767 = and i64 %quant.766, 255
%quant.768 = shl i64 %quant.767, 24
%quant.769 = or i64 %quant.765, %quant.768
%quant.770 = trunc i64 %quant.769 to i32
%quant.771 = bitcast i32 %quant.770 to float
%quant.772 = call float @recipe.state.from.f32(float %quant.771)
%quant.773 = call float @recipe.model.from.state(float %quant.772)
%quant.774 = call float @recipe.decode(float %quant.773)
%quant.775 = mul i32 %stride, 25
%quant.776 = getelementptr float, ptr addrspace(3) %x, i32 %quant.775
%quant.777 = load float, ptr addrspace(3) %quant.776
%quant.778 = call float @recipe.decode(float %quant.777)
%quant.779 = call float @recipe.state.madd(float %quant.749, float %quant.774, float %quant.778)
%quant.780 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 104
%quant.781 = getelementptr inbounds i8, ptr addrspace(1) %quant.780, i64 0
%quant.782 = load i32, ptr addrspace(1) %quant.781, align 4, !invariant.load !{}
%quant.783 = zext i32 %quant.782 to i64
%quant.784 = lshr i64 %quant.783, 0
%quant.785 = and i64 %quant.784, 255
%quant.786 = shl i64 %quant.785, 0
%quant.787 = or i64 0, %quant.786
%quant.788 = lshr i64 %quant.783, 8
%quant.789 = and i64 %quant.788, 255
%quant.790 = shl i64 %quant.789, 8
%quant.791 = or i64 %quant.787, %quant.790
%quant.792 = lshr i64 %quant.783, 16
%quant.793 = and i64 %quant.792, 255
%quant.794 = shl i64 %quant.793, 16
%quant.795 = or i64 %quant.791, %quant.794
%quant.796 = lshr i64 %quant.783, 24
%quant.797 = and i64 %quant.796, 255
%quant.798 = shl i64 %quant.797, 24
%quant.799 = or i64 %quant.795, %quant.798
%quant.800 = trunc i64 %quant.799 to i32
%quant.801 = bitcast i32 %quant.800 to float
%quant.802 = call float @recipe.state.from.f32(float %quant.801)
%quant.803 = call float @recipe.model.from.state(float %quant.802)
%quant.804 = call float @recipe.decode(float %quant.803)
%quant.805 = mul i32 %stride, 26
%quant.806 = getelementptr float, ptr addrspace(3) %x, i32 %quant.805
%quant.807 = load float, ptr addrspace(3) %quant.806
%quant.808 = call float @recipe.decode(float %quant.807)
%quant.809 = call float @recipe.state.madd(float %quant.779, float %quant.804, float %quant.808)
%quant.810 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 108
%quant.811 = getelementptr inbounds i8, ptr addrspace(1) %quant.810, i64 0
%quant.812 = load i32, ptr addrspace(1) %quant.811, align 4, !invariant.load !{}
%quant.813 = zext i32 %quant.812 to i64
%quant.814 = lshr i64 %quant.813, 0
%quant.815 = and i64 %quant.814, 255
%quant.816 = shl i64 %quant.815, 0
%quant.817 = or i64 0, %quant.816
%quant.818 = lshr i64 %quant.813, 8
%quant.819 = and i64 %quant.818, 255
%quant.820 = shl i64 %quant.819, 8
%quant.821 = or i64 %quant.817, %quant.820
%quant.822 = lshr i64 %quant.813, 16
%quant.823 = and i64 %quant.822, 255
%quant.824 = shl i64 %quant.823, 16
%quant.825 = or i64 %quant.821, %quant.824
%quant.826 = lshr i64 %quant.813, 24
%quant.827 = and i64 %quant.826, 255
%quant.828 = shl i64 %quant.827, 24
%quant.829 = or i64 %quant.825, %quant.828
%quant.830 = trunc i64 %quant.829 to i32
%quant.831 = bitcast i32 %quant.830 to float
%quant.832 = call float @recipe.state.from.f32(float %quant.831)
%quant.833 = call float @recipe.model.from.state(float %quant.832)
%quant.834 = call float @recipe.decode(float %quant.833)
%quant.835 = mul i32 %stride, 27
%quant.836 = getelementptr float, ptr addrspace(3) %x, i32 %quant.835
%quant.837 = load float, ptr addrspace(3) %quant.836
%quant.838 = call float @recipe.decode(float %quant.837)
%quant.839 = call float @recipe.state.madd(float %quant.809, float %quant.834, float %quant.838)
%quant.840 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 112
%quant.841 = getelementptr inbounds i8, ptr addrspace(1) %quant.840, i64 0
%quant.842 = load i32, ptr addrspace(1) %quant.841, align 4, !invariant.load !{}
%quant.843 = zext i32 %quant.842 to i64
%quant.844 = lshr i64 %quant.843, 0
%quant.845 = and i64 %quant.844, 255
%quant.846 = shl i64 %quant.845, 0
%quant.847 = or i64 0, %quant.846
%quant.848 = lshr i64 %quant.843, 8
%quant.849 = and i64 %quant.848, 255
%quant.850 = shl i64 %quant.849, 8
%quant.851 = or i64 %quant.847, %quant.850
%quant.852 = lshr i64 %quant.843, 16
%quant.853 = and i64 %quant.852, 255
%quant.854 = shl i64 %quant.853, 16
%quant.855 = or i64 %quant.851, %quant.854
%quant.856 = lshr i64 %quant.843, 24
%quant.857 = and i64 %quant.856, 255
%quant.858 = shl i64 %quant.857, 24
%quant.859 = or i64 %quant.855, %quant.858
%quant.860 = trunc i64 %quant.859 to i32
%quant.861 = bitcast i32 %quant.860 to float
%quant.862 = call float @recipe.state.from.f32(float %quant.861)
%quant.863 = call float @recipe.model.from.state(float %quant.862)
%quant.864 = call float @recipe.decode(float %quant.863)
%quant.865 = mul i32 %stride, 28
%quant.866 = getelementptr float, ptr addrspace(3) %x, i32 %quant.865
%quant.867 = load float, ptr addrspace(3) %quant.866
%quant.868 = call float @recipe.decode(float %quant.867)
%quant.869 = call float @recipe.state.madd(float %quant.839, float %quant.864, float %quant.868)
%quant.870 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 116
%quant.871 = getelementptr inbounds i8, ptr addrspace(1) %quant.870, i64 0
%quant.872 = load i32, ptr addrspace(1) %quant.871, align 4, !invariant.load !{}
%quant.873 = zext i32 %quant.872 to i64
%quant.874 = lshr i64 %quant.873, 0
%quant.875 = and i64 %quant.874, 255
%quant.876 = shl i64 %quant.875, 0
%quant.877 = or i64 0, %quant.876
%quant.878 = lshr i64 %quant.873, 8
%quant.879 = and i64 %quant.878, 255
%quant.880 = shl i64 %quant.879, 8
%quant.881 = or i64 %quant.877, %quant.880
%quant.882 = lshr i64 %quant.873, 16
%quant.883 = and i64 %quant.882, 255
%quant.884 = shl i64 %quant.883, 16
%quant.885 = or i64 %quant.881, %quant.884
%quant.886 = lshr i64 %quant.873, 24
%quant.887 = and i64 %quant.886, 255
%quant.888 = shl i64 %quant.887, 24
%quant.889 = or i64 %quant.885, %quant.888
%quant.890 = trunc i64 %quant.889 to i32
%quant.891 = bitcast i32 %quant.890 to float
%quant.892 = call float @recipe.state.from.f32(float %quant.891)
%quant.893 = call float @recipe.model.from.state(float %quant.892)
%quant.894 = call float @recipe.decode(float %quant.893)
%quant.895 = mul i32 %stride, 29
%quant.896 = getelementptr float, ptr addrspace(3) %x, i32 %quant.895
%quant.897 = load float, ptr addrspace(3) %quant.896
%quant.898 = call float @recipe.decode(float %quant.897)
%quant.899 = call float @recipe.state.madd(float %quant.869, float %quant.894, float %quant.898)
%quant.900 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 120
%quant.901 = getelementptr inbounds i8, ptr addrspace(1) %quant.900, i64 0
%quant.902 = load i32, ptr addrspace(1) %quant.901, align 4, !invariant.load !{}
%quant.903 = zext i32 %quant.902 to i64
%quant.904 = lshr i64 %quant.903, 0
%quant.905 = and i64 %quant.904, 255
%quant.906 = shl i64 %quant.905, 0
%quant.907 = or i64 0, %quant.906
%quant.908 = lshr i64 %quant.903, 8
%quant.909 = and i64 %quant.908, 255
%quant.910 = shl i64 %quant.909, 8
%quant.911 = or i64 %quant.907, %quant.910
%quant.912 = lshr i64 %quant.903, 16
%quant.913 = and i64 %quant.912, 255
%quant.914 = shl i64 %quant.913, 16
%quant.915 = or i64 %quant.911, %quant.914
%quant.916 = lshr i64 %quant.903, 24
%quant.917 = and i64 %quant.916, 255
%quant.918 = shl i64 %quant.917, 24
%quant.919 = or i64 %quant.915, %quant.918
%quant.920 = trunc i64 %quant.919 to i32
%quant.921 = bitcast i32 %quant.920 to float
%quant.922 = call float @recipe.state.from.f32(float %quant.921)
%quant.923 = call float @recipe.model.from.state(float %quant.922)
%quant.924 = call float @recipe.decode(float %quant.923)
%quant.925 = mul i32 %stride, 30
%quant.926 = getelementptr float, ptr addrspace(3) %x, i32 %quant.925
%quant.927 = load float, ptr addrspace(3) %quant.926
%quant.928 = call float @recipe.decode(float %quant.927)
%quant.929 = call float @recipe.state.madd(float %quant.899, float %quant.924, float %quant.928)
%quant.930 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 124
%quant.931 = getelementptr inbounds i8, ptr addrspace(1) %quant.930, i64 0
%quant.932 = load i32, ptr addrspace(1) %quant.931, align 4, !invariant.load !{}
%quant.933 = zext i32 %quant.932 to i64
%quant.934 = lshr i64 %quant.933, 0
%quant.935 = and i64 %quant.934, 255
%quant.936 = shl i64 %quant.935, 0
%quant.937 = or i64 0, %quant.936
%quant.938 = lshr i64 %quant.933, 8
%quant.939 = and i64 %quant.938, 255
%quant.940 = shl i64 %quant.939, 8
%quant.941 = or i64 %quant.937, %quant.940
%quant.942 = lshr i64 %quant.933, 16
%quant.943 = and i64 %quant.942, 255
%quant.944 = shl i64 %quant.943, 16
%quant.945 = or i64 %quant.941, %quant.944
%quant.946 = lshr i64 %quant.933, 24
%quant.947 = and i64 %quant.946, 255
%quant.948 = shl i64 %quant.947, 24
%quant.949 = or i64 %quant.945, %quant.948
%quant.950 = trunc i64 %quant.949 to i32
%quant.951 = bitcast i32 %quant.950 to float
%quant.952 = call float @recipe.state.from.f32(float %quant.951)
%quant.953 = call float @recipe.model.from.state(float %quant.952)
%quant.954 = call float @recipe.decode(float %quant.953)
%quant.955 = mul i32 %stride, 31
%quant.956 = getelementptr float, ptr addrspace(3) %x, i32 %quant.955
%quant.957 = load float, ptr addrspace(3) %quant.956
%quant.958 = call float @recipe.decode(float %quant.957)
%quant.959 = call float @recipe.state.madd(float %quant.929, float %quant.954, float %quant.958)
ret float %quant.959
}
define internal <4 x float> @recipe_model_run4_f32(ptr addrspace(1) %matrix, i64 %row, i64 %k, ptr addrspace(3) %x, i32 %stride, i32 %pitch, i64 %length) #1 {
entry:
%run.row.start = mul i64 %row, %length
%index = add i64 %run.row.start, %k
%run.block = udiv i64 %index, 1
%run.offset = mul i64 %run.block, 4
%run.base = getelementptr inbounds i8, ptr addrspace(1) %matrix, i64 %run.offset
%quant.0 = call float @recipe.state.from.u1(i1 false)
%quant.1 = mul i32 %pitch, 1
%quant.2 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1
%quant.3 = mul i32 %pitch, 2
%quant.4 = getelementptr float, ptr addrspace(3) %x, i32 %quant.3
%quant.5 = mul i32 %pitch, 3
%quant.6 = getelementptr float, ptr addrspace(3) %x, i32 %quant.5
%quant.7 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 0
%quant.8 = load i32, ptr addrspace(1) %quant.7, align 4, !invariant.load !{}
%quant.9 = zext i32 %quant.8 to i64
%quant.10 = lshr i64 %quant.9, 0
%quant.11 = and i64 %quant.10, 255
%quant.12 = shl i64 %quant.11, 0
%quant.13 = or i64 0, %quant.12
%quant.14 = lshr i64 %quant.9, 8
%quant.15 = and i64 %quant.14, 255
%quant.16 = shl i64 %quant.15, 8
%quant.17 = or i64 %quant.13, %quant.16
%quant.18 = lshr i64 %quant.9, 16
%quant.19 = and i64 %quant.18, 255
%quant.20 = shl i64 %quant.19, 16
%quant.21 = or i64 %quant.17, %quant.20
%quant.22 = lshr i64 %quant.9, 24
%quant.23 = and i64 %quant.22, 255
%quant.24 = shl i64 %quant.23, 24
%quant.25 = or i64 %quant.21, %quant.24
%quant.26 = trunc i64 %quant.25 to i32
%quant.27 = bitcast i32 %quant.26 to float
%quant.28 = call float @recipe.state.from.f32(float %quant.27)
%quant.29 = call float @recipe.model.from.state(float %quant.28)
%quant.30 = call float @recipe.decode(float %quant.29)
%quant.31 = mul i32 %stride, 0
%quant.32 = getelementptr float, ptr addrspace(3) %x, i32 %quant.31
%quant.33 = load float, ptr addrspace(3) %quant.32
%quant.34 = call float @recipe.decode(float %quant.33)
%quant.35 = call float @recipe.state.madd(float %quant.0, float %quant.30, float %quant.34)
%quant.36 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.31
%quant.37 = load float, ptr addrspace(3) %quant.36
%quant.38 = call float @recipe.decode(float %quant.37)
%quant.39 = call float @recipe.state.madd(float %quant.0, float %quant.30, float %quant.38)
%quant.40 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.31
%quant.41 = load float, ptr addrspace(3) %quant.40
%quant.42 = call float @recipe.decode(float %quant.41)
%quant.43 = call float @recipe.state.madd(float %quant.0, float %quant.30, float %quant.42)
%quant.44 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.31
%quant.45 = load float, ptr addrspace(3) %quant.44
%quant.46 = call float @recipe.decode(float %quant.45)
%quant.47 = call float @recipe.state.madd(float %quant.0, float %quant.30, float %quant.46)
%quant.48 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 4
%quant.49 = getelementptr inbounds i8, ptr addrspace(1) %quant.48, i64 0
%quant.50 = load i32, ptr addrspace(1) %quant.49, align 4, !invariant.load !{}
%quant.51 = zext i32 %quant.50 to i64
%quant.52 = lshr i64 %quant.51, 0
%quant.53 = and i64 %quant.52, 255
%quant.54 = shl i64 %quant.53, 0
%quant.55 = or i64 0, %quant.54
%quant.56 = lshr i64 %quant.51, 8
%quant.57 = and i64 %quant.56, 255
%quant.58 = shl i64 %quant.57, 8
%quant.59 = or i64 %quant.55, %quant.58
%quant.60 = lshr i64 %quant.51, 16
%quant.61 = and i64 %quant.60, 255
%quant.62 = shl i64 %quant.61, 16
%quant.63 = or i64 %quant.59, %quant.62
%quant.64 = lshr i64 %quant.51, 24
%quant.65 = and i64 %quant.64, 255
%quant.66 = shl i64 %quant.65, 24
%quant.67 = or i64 %quant.63, %quant.66
%quant.68 = trunc i64 %quant.67 to i32
%quant.69 = bitcast i32 %quant.68 to float
%quant.70 = call float @recipe.state.from.f32(float %quant.69)
%quant.71 = call float @recipe.model.from.state(float %quant.70)
%quant.72 = call float @recipe.decode(float %quant.71)
%quant.73 = mul i32 %stride, 1
%quant.74 = getelementptr float, ptr addrspace(3) %x, i32 %quant.73
%quant.75 = load float, ptr addrspace(3) %quant.74
%quant.76 = call float @recipe.decode(float %quant.75)
%quant.77 = call float @recipe.state.madd(float %quant.35, float %quant.72, float %quant.76)
%quant.78 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.73
%quant.79 = load float, ptr addrspace(3) %quant.78
%quant.80 = call float @recipe.decode(float %quant.79)
%quant.81 = call float @recipe.state.madd(float %quant.39, float %quant.72, float %quant.80)
%quant.82 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.73
%quant.83 = load float, ptr addrspace(3) %quant.82
%quant.84 = call float @recipe.decode(float %quant.83)
%quant.85 = call float @recipe.state.madd(float %quant.43, float %quant.72, float %quant.84)
%quant.86 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.73
%quant.87 = load float, ptr addrspace(3) %quant.86
%quant.88 = call float @recipe.decode(float %quant.87)
%quant.89 = call float @recipe.state.madd(float %quant.47, float %quant.72, float %quant.88)
%quant.90 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 8
%quant.91 = getelementptr inbounds i8, ptr addrspace(1) %quant.90, i64 0
%quant.92 = load i32, ptr addrspace(1) %quant.91, align 4, !invariant.load !{}
%quant.93 = zext i32 %quant.92 to i64
%quant.94 = lshr i64 %quant.93, 0
%quant.95 = and i64 %quant.94, 255
%quant.96 = shl i64 %quant.95, 0
%quant.97 = or i64 0, %quant.96
%quant.98 = lshr i64 %quant.93, 8
%quant.99 = and i64 %quant.98, 255
%quant.100 = shl i64 %quant.99, 8
%quant.101 = or i64 %quant.97, %quant.100
%quant.102 = lshr i64 %quant.93, 16
%quant.103 = and i64 %quant.102, 255
%quant.104 = shl i64 %quant.103, 16
%quant.105 = or i64 %quant.101, %quant.104
%quant.106 = lshr i64 %quant.93, 24
%quant.107 = and i64 %quant.106, 255
%quant.108 = shl i64 %quant.107, 24
%quant.109 = or i64 %quant.105, %quant.108
%quant.110 = trunc i64 %quant.109 to i32
%quant.111 = bitcast i32 %quant.110 to float
%quant.112 = call float @recipe.state.from.f32(float %quant.111)
%quant.113 = call float @recipe.model.from.state(float %quant.112)
%quant.114 = call float @recipe.decode(float %quant.113)
%quant.115 = mul i32 %stride, 2
%quant.116 = getelementptr float, ptr addrspace(3) %x, i32 %quant.115
%quant.117 = load float, ptr addrspace(3) %quant.116
%quant.118 = call float @recipe.decode(float %quant.117)
%quant.119 = call float @recipe.state.madd(float %quant.77, float %quant.114, float %quant.118)
%quant.120 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.115
%quant.121 = load float, ptr addrspace(3) %quant.120
%quant.122 = call float @recipe.decode(float %quant.121)
%quant.123 = call float @recipe.state.madd(float %quant.81, float %quant.114, float %quant.122)
%quant.124 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.115
%quant.125 = load float, ptr addrspace(3) %quant.124
%quant.126 = call float @recipe.decode(float %quant.125)
%quant.127 = call float @recipe.state.madd(float %quant.85, float %quant.114, float %quant.126)
%quant.128 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.115
%quant.129 = load float, ptr addrspace(3) %quant.128
%quant.130 = call float @recipe.decode(float %quant.129)
%quant.131 = call float @recipe.state.madd(float %quant.89, float %quant.114, float %quant.130)
%quant.132 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 12
%quant.133 = getelementptr inbounds i8, ptr addrspace(1) %quant.132, i64 0
%quant.134 = load i32, ptr addrspace(1) %quant.133, align 4, !invariant.load !{}
%quant.135 = zext i32 %quant.134 to i64
%quant.136 = lshr i64 %quant.135, 0
%quant.137 = and i64 %quant.136, 255
%quant.138 = shl i64 %quant.137, 0
%quant.139 = or i64 0, %quant.138
%quant.140 = lshr i64 %quant.135, 8
%quant.141 = and i64 %quant.140, 255
%quant.142 = shl i64 %quant.141, 8
%quant.143 = or i64 %quant.139, %quant.142
%quant.144 = lshr i64 %quant.135, 16
%quant.145 = and i64 %quant.144, 255
%quant.146 = shl i64 %quant.145, 16
%quant.147 = or i64 %quant.143, %quant.146
%quant.148 = lshr i64 %quant.135, 24
%quant.149 = and i64 %quant.148, 255
%quant.150 = shl i64 %quant.149, 24
%quant.151 = or i64 %quant.147, %quant.150
%quant.152 = trunc i64 %quant.151 to i32
%quant.153 = bitcast i32 %quant.152 to float
%quant.154 = call float @recipe.state.from.f32(float %quant.153)
%quant.155 = call float @recipe.model.from.state(float %quant.154)
%quant.156 = call float @recipe.decode(float %quant.155)
%quant.157 = mul i32 %stride, 3
%quant.158 = getelementptr float, ptr addrspace(3) %x, i32 %quant.157
%quant.159 = load float, ptr addrspace(3) %quant.158
%quant.160 = call float @recipe.decode(float %quant.159)
%quant.161 = call float @recipe.state.madd(float %quant.119, float %quant.156, float %quant.160)
%quant.162 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.157
%quant.163 = load float, ptr addrspace(3) %quant.162
%quant.164 = call float @recipe.decode(float %quant.163)
%quant.165 = call float @recipe.state.madd(float %quant.123, float %quant.156, float %quant.164)
%quant.166 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.157
%quant.167 = load float, ptr addrspace(3) %quant.166
%quant.168 = call float @recipe.decode(float %quant.167)
%quant.169 = call float @recipe.state.madd(float %quant.127, float %quant.156, float %quant.168)
%quant.170 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.157
%quant.171 = load float, ptr addrspace(3) %quant.170
%quant.172 = call float @recipe.decode(float %quant.171)
%quant.173 = call float @recipe.state.madd(float %quant.131, float %quant.156, float %quant.172)
%quant.174 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 16
%quant.175 = getelementptr inbounds i8, ptr addrspace(1) %quant.174, i64 0
%quant.176 = load i32, ptr addrspace(1) %quant.175, align 4, !invariant.load !{}
%quant.177 = zext i32 %quant.176 to i64
%quant.178 = lshr i64 %quant.177, 0
%quant.179 = and i64 %quant.178, 255
%quant.180 = shl i64 %quant.179, 0
%quant.181 = or i64 0, %quant.180
%quant.182 = lshr i64 %quant.177, 8
%quant.183 = and i64 %quant.182, 255
%quant.184 = shl i64 %quant.183, 8
%quant.185 = or i64 %quant.181, %quant.184
%quant.186 = lshr i64 %quant.177, 16
%quant.187 = and i64 %quant.186, 255
%quant.188 = shl i64 %quant.187, 16
%quant.189 = or i64 %quant.185, %quant.188
%quant.190 = lshr i64 %quant.177, 24
%quant.191 = and i64 %quant.190, 255
%quant.192 = shl i64 %quant.191, 24
%quant.193 = or i64 %quant.189, %quant.192
%quant.194 = trunc i64 %quant.193 to i32
%quant.195 = bitcast i32 %quant.194 to float
%quant.196 = call float @recipe.state.from.f32(float %quant.195)
%quant.197 = call float @recipe.model.from.state(float %quant.196)
%quant.198 = call float @recipe.decode(float %quant.197)
%quant.199 = mul i32 %stride, 4
%quant.200 = getelementptr float, ptr addrspace(3) %x, i32 %quant.199
%quant.201 = load float, ptr addrspace(3) %quant.200
%quant.202 = call float @recipe.decode(float %quant.201)
%quant.203 = call float @recipe.state.madd(float %quant.161, float %quant.198, float %quant.202)
%quant.204 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.199
%quant.205 = load float, ptr addrspace(3) %quant.204
%quant.206 = call float @recipe.decode(float %quant.205)
%quant.207 = call float @recipe.state.madd(float %quant.165, float %quant.198, float %quant.206)
%quant.208 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.199
%quant.209 = load float, ptr addrspace(3) %quant.208
%quant.210 = call float @recipe.decode(float %quant.209)
%quant.211 = call float @recipe.state.madd(float %quant.169, float %quant.198, float %quant.210)
%quant.212 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.199
%quant.213 = load float, ptr addrspace(3) %quant.212
%quant.214 = call float @recipe.decode(float %quant.213)
%quant.215 = call float @recipe.state.madd(float %quant.173, float %quant.198, float %quant.214)
%quant.216 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 20
%quant.217 = getelementptr inbounds i8, ptr addrspace(1) %quant.216, i64 0
%quant.218 = load i32, ptr addrspace(1) %quant.217, align 4, !invariant.load !{}
%quant.219 = zext i32 %quant.218 to i64
%quant.220 = lshr i64 %quant.219, 0
%quant.221 = and i64 %quant.220, 255
%quant.222 = shl i64 %quant.221, 0
%quant.223 = or i64 0, %quant.222
%quant.224 = lshr i64 %quant.219, 8
%quant.225 = and i64 %quant.224, 255
%quant.226 = shl i64 %quant.225, 8
%quant.227 = or i64 %quant.223, %quant.226
%quant.228 = lshr i64 %quant.219, 16
%quant.229 = and i64 %quant.228, 255
%quant.230 = shl i64 %quant.229, 16
%quant.231 = or i64 %quant.227, %quant.230
%quant.232 = lshr i64 %quant.219, 24
%quant.233 = and i64 %quant.232, 255
%quant.234 = shl i64 %quant.233, 24
%quant.235 = or i64 %quant.231, %quant.234
%quant.236 = trunc i64 %quant.235 to i32
%quant.237 = bitcast i32 %quant.236 to float
%quant.238 = call float @recipe.state.from.f32(float %quant.237)
%quant.239 = call float @recipe.model.from.state(float %quant.238)
%quant.240 = call float @recipe.decode(float %quant.239)
%quant.241 = mul i32 %stride, 5
%quant.242 = getelementptr float, ptr addrspace(3) %x, i32 %quant.241
%quant.243 = load float, ptr addrspace(3) %quant.242
%quant.244 = call float @recipe.decode(float %quant.243)
%quant.245 = call float @recipe.state.madd(float %quant.203, float %quant.240, float %quant.244)
%quant.246 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.241
%quant.247 = load float, ptr addrspace(3) %quant.246
%quant.248 = call float @recipe.decode(float %quant.247)
%quant.249 = call float @recipe.state.madd(float %quant.207, float %quant.240, float %quant.248)
%quant.250 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.241
%quant.251 = load float, ptr addrspace(3) %quant.250
%quant.252 = call float @recipe.decode(float %quant.251)
%quant.253 = call float @recipe.state.madd(float %quant.211, float %quant.240, float %quant.252)
%quant.254 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.241
%quant.255 = load float, ptr addrspace(3) %quant.254
%quant.256 = call float @recipe.decode(float %quant.255)
%quant.257 = call float @recipe.state.madd(float %quant.215, float %quant.240, float %quant.256)
%quant.258 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 24
%quant.259 = getelementptr inbounds i8, ptr addrspace(1) %quant.258, i64 0
%quant.260 = load i32, ptr addrspace(1) %quant.259, align 4, !invariant.load !{}
%quant.261 = zext i32 %quant.260 to i64
%quant.262 = lshr i64 %quant.261, 0
%quant.263 = and i64 %quant.262, 255
%quant.264 = shl i64 %quant.263, 0
%quant.265 = or i64 0, %quant.264
%quant.266 = lshr i64 %quant.261, 8
%quant.267 = and i64 %quant.266, 255
%quant.268 = shl i64 %quant.267, 8
%quant.269 = or i64 %quant.265, %quant.268
%quant.270 = lshr i64 %quant.261, 16
%quant.271 = and i64 %quant.270, 255
%quant.272 = shl i64 %quant.271, 16
%quant.273 = or i64 %quant.269, %quant.272
%quant.274 = lshr i64 %quant.261, 24
%quant.275 = and i64 %quant.274, 255
%quant.276 = shl i64 %quant.275, 24
%quant.277 = or i64 %quant.273, %quant.276
%quant.278 = trunc i64 %quant.277 to i32
%quant.279 = bitcast i32 %quant.278 to float
%quant.280 = call float @recipe.state.from.f32(float %quant.279)
%quant.281 = call float @recipe.model.from.state(float %quant.280)
%quant.282 = call float @recipe.decode(float %quant.281)
%quant.283 = mul i32 %stride, 6
%quant.284 = getelementptr float, ptr addrspace(3) %x, i32 %quant.283
%quant.285 = load float, ptr addrspace(3) %quant.284
%quant.286 = call float @recipe.decode(float %quant.285)
%quant.287 = call float @recipe.state.madd(float %quant.245, float %quant.282, float %quant.286)
%quant.288 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.283
%quant.289 = load float, ptr addrspace(3) %quant.288
%quant.290 = call float @recipe.decode(float %quant.289)
%quant.291 = call float @recipe.state.madd(float %quant.249, float %quant.282, float %quant.290)
%quant.292 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.283
%quant.293 = load float, ptr addrspace(3) %quant.292
%quant.294 = call float @recipe.decode(float %quant.293)
%quant.295 = call float @recipe.state.madd(float %quant.253, float %quant.282, float %quant.294)
%quant.296 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.283
%quant.297 = load float, ptr addrspace(3) %quant.296
%quant.298 = call float @recipe.decode(float %quant.297)
%quant.299 = call float @recipe.state.madd(float %quant.257, float %quant.282, float %quant.298)
%quant.300 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 28
%quant.301 = getelementptr inbounds i8, ptr addrspace(1) %quant.300, i64 0
%quant.302 = load i32, ptr addrspace(1) %quant.301, align 4, !invariant.load !{}
%quant.303 = zext i32 %quant.302 to i64
%quant.304 = lshr i64 %quant.303, 0
%quant.305 = and i64 %quant.304, 255
%quant.306 = shl i64 %quant.305, 0
%quant.307 = or i64 0, %quant.306
%quant.308 = lshr i64 %quant.303, 8
%quant.309 = and i64 %quant.308, 255
%quant.310 = shl i64 %quant.309, 8
%quant.311 = or i64 %quant.307, %quant.310
%quant.312 = lshr i64 %quant.303, 16
%quant.313 = and i64 %quant.312, 255
%quant.314 = shl i64 %quant.313, 16
%quant.315 = or i64 %quant.311, %quant.314
%quant.316 = lshr i64 %quant.303, 24
%quant.317 = and i64 %quant.316, 255
%quant.318 = shl i64 %quant.317, 24
%quant.319 = or i64 %quant.315, %quant.318
%quant.320 = trunc i64 %quant.319 to i32
%quant.321 = bitcast i32 %quant.320 to float
%quant.322 = call float @recipe.state.from.f32(float %quant.321)
%quant.323 = call float @recipe.model.from.state(float %quant.322)
%quant.324 = call float @recipe.decode(float %quant.323)
%quant.325 = mul i32 %stride, 7
%quant.326 = getelementptr float, ptr addrspace(3) %x, i32 %quant.325
%quant.327 = load float, ptr addrspace(3) %quant.326
%quant.328 = call float @recipe.decode(float %quant.327)
%quant.329 = call float @recipe.state.madd(float %quant.287, float %quant.324, float %quant.328)
%quant.330 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.325
%quant.331 = load float, ptr addrspace(3) %quant.330
%quant.332 = call float @recipe.decode(float %quant.331)
%quant.333 = call float @recipe.state.madd(float %quant.291, float %quant.324, float %quant.332)
%quant.334 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.325
%quant.335 = load float, ptr addrspace(3) %quant.334
%quant.336 = call float @recipe.decode(float %quant.335)
%quant.337 = call float @recipe.state.madd(float %quant.295, float %quant.324, float %quant.336)
%quant.338 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.325
%quant.339 = load float, ptr addrspace(3) %quant.338
%quant.340 = call float @recipe.decode(float %quant.339)
%quant.341 = call float @recipe.state.madd(float %quant.299, float %quant.324, float %quant.340)
%quant.342 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 32
%quant.343 = getelementptr inbounds i8, ptr addrspace(1) %quant.342, i64 0
%quant.344 = load i32, ptr addrspace(1) %quant.343, align 4, !invariant.load !{}
%quant.345 = zext i32 %quant.344 to i64
%quant.346 = lshr i64 %quant.345, 0
%quant.347 = and i64 %quant.346, 255
%quant.348 = shl i64 %quant.347, 0
%quant.349 = or i64 0, %quant.348
%quant.350 = lshr i64 %quant.345, 8
%quant.351 = and i64 %quant.350, 255
%quant.352 = shl i64 %quant.351, 8
%quant.353 = or i64 %quant.349, %quant.352
%quant.354 = lshr i64 %quant.345, 16
%quant.355 = and i64 %quant.354, 255
%quant.356 = shl i64 %quant.355, 16
%quant.357 = or i64 %quant.353, %quant.356
%quant.358 = lshr i64 %quant.345, 24
%quant.359 = and i64 %quant.358, 255
%quant.360 = shl i64 %quant.359, 24
%quant.361 = or i64 %quant.357, %quant.360
%quant.362 = trunc i64 %quant.361 to i32
%quant.363 = bitcast i32 %quant.362 to float
%quant.364 = call float @recipe.state.from.f32(float %quant.363)
%quant.365 = call float @recipe.model.from.state(float %quant.364)
%quant.366 = call float @recipe.decode(float %quant.365)
%quant.367 = mul i32 %stride, 8
%quant.368 = getelementptr float, ptr addrspace(3) %x, i32 %quant.367
%quant.369 = load float, ptr addrspace(3) %quant.368
%quant.370 = call float @recipe.decode(float %quant.369)
%quant.371 = call float @recipe.state.madd(float %quant.329, float %quant.366, float %quant.370)
%quant.372 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.367
%quant.373 = load float, ptr addrspace(3) %quant.372
%quant.374 = call float @recipe.decode(float %quant.373)
%quant.375 = call float @recipe.state.madd(float %quant.333, float %quant.366, float %quant.374)
%quant.376 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.367
%quant.377 = load float, ptr addrspace(3) %quant.376
%quant.378 = call float @recipe.decode(float %quant.377)
%quant.379 = call float @recipe.state.madd(float %quant.337, float %quant.366, float %quant.378)
%quant.380 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.367
%quant.381 = load float, ptr addrspace(3) %quant.380
%quant.382 = call float @recipe.decode(float %quant.381)
%quant.383 = call float @recipe.state.madd(float %quant.341, float %quant.366, float %quant.382)
%quant.384 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 36
%quant.385 = getelementptr inbounds i8, ptr addrspace(1) %quant.384, i64 0
%quant.386 = load i32, ptr addrspace(1) %quant.385, align 4, !invariant.load !{}
%quant.387 = zext i32 %quant.386 to i64
%quant.388 = lshr i64 %quant.387, 0
%quant.389 = and i64 %quant.388, 255
%quant.390 = shl i64 %quant.389, 0
%quant.391 = or i64 0, %quant.390
%quant.392 = lshr i64 %quant.387, 8
%quant.393 = and i64 %quant.392, 255
%quant.394 = shl i64 %quant.393, 8
%quant.395 = or i64 %quant.391, %quant.394
%quant.396 = lshr i64 %quant.387, 16
%quant.397 = and i64 %quant.396, 255
%quant.398 = shl i64 %quant.397, 16
%quant.399 = or i64 %quant.395, %quant.398
%quant.400 = lshr i64 %quant.387, 24
%quant.401 = and i64 %quant.400, 255
%quant.402 = shl i64 %quant.401, 24
%quant.403 = or i64 %quant.399, %quant.402
%quant.404 = trunc i64 %quant.403 to i32
%quant.405 = bitcast i32 %quant.404 to float
%quant.406 = call float @recipe.state.from.f32(float %quant.405)
%quant.407 = call float @recipe.model.from.state(float %quant.406)
%quant.408 = call float @recipe.decode(float %quant.407)
%quant.409 = mul i32 %stride, 9
%quant.410 = getelementptr float, ptr addrspace(3) %x, i32 %quant.409
%quant.411 = load float, ptr addrspace(3) %quant.410
%quant.412 = call float @recipe.decode(float %quant.411)
%quant.413 = call float @recipe.state.madd(float %quant.371, float %quant.408, float %quant.412)
%quant.414 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.409
%quant.415 = load float, ptr addrspace(3) %quant.414
%quant.416 = call float @recipe.decode(float %quant.415)
%quant.417 = call float @recipe.state.madd(float %quant.375, float %quant.408, float %quant.416)
%quant.418 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.409
%quant.419 = load float, ptr addrspace(3) %quant.418
%quant.420 = call float @recipe.decode(float %quant.419)
%quant.421 = call float @recipe.state.madd(float %quant.379, float %quant.408, float %quant.420)
%quant.422 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.409
%quant.423 = load float, ptr addrspace(3) %quant.422
%quant.424 = call float @recipe.decode(float %quant.423)
%quant.425 = call float @recipe.state.madd(float %quant.383, float %quant.408, float %quant.424)
%quant.426 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 40
%quant.427 = getelementptr inbounds i8, ptr addrspace(1) %quant.426, i64 0
%quant.428 = load i32, ptr addrspace(1) %quant.427, align 4, !invariant.load !{}
%quant.429 = zext i32 %quant.428 to i64
%quant.430 = lshr i64 %quant.429, 0
%quant.431 = and i64 %quant.430, 255
%quant.432 = shl i64 %quant.431, 0
%quant.433 = or i64 0, %quant.432
%quant.434 = lshr i64 %quant.429, 8
%quant.435 = and i64 %quant.434, 255
%quant.436 = shl i64 %quant.435, 8
%quant.437 = or i64 %quant.433, %quant.436
%quant.438 = lshr i64 %quant.429, 16
%quant.439 = and i64 %quant.438, 255
%quant.440 = shl i64 %quant.439, 16
%quant.441 = or i64 %quant.437, %quant.440
%quant.442 = lshr i64 %quant.429, 24
%quant.443 = and i64 %quant.442, 255
%quant.444 = shl i64 %quant.443, 24
%quant.445 = or i64 %quant.441, %quant.444
%quant.446 = trunc i64 %quant.445 to i32
%quant.447 = bitcast i32 %quant.446 to float
%quant.448 = call float @recipe.state.from.f32(float %quant.447)
%quant.449 = call float @recipe.model.from.state(float %quant.448)
%quant.450 = call float @recipe.decode(float %quant.449)
%quant.451 = mul i32 %stride, 10
%quant.452 = getelementptr float, ptr addrspace(3) %x, i32 %quant.451
%quant.453 = load float, ptr addrspace(3) %quant.452
%quant.454 = call float @recipe.decode(float %quant.453)
%quant.455 = call float @recipe.state.madd(float %quant.413, float %quant.450, float %quant.454)
%quant.456 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.451
%quant.457 = load float, ptr addrspace(3) %quant.456
%quant.458 = call float @recipe.decode(float %quant.457)
%quant.459 = call float @recipe.state.madd(float %quant.417, float %quant.450, float %quant.458)
%quant.460 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.451
%quant.461 = load float, ptr addrspace(3) %quant.460
%quant.462 = call float @recipe.decode(float %quant.461)
%quant.463 = call float @recipe.state.madd(float %quant.421, float %quant.450, float %quant.462)
%quant.464 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.451
%quant.465 = load float, ptr addrspace(3) %quant.464
%quant.466 = call float @recipe.decode(float %quant.465)
%quant.467 = call float @recipe.state.madd(float %quant.425, float %quant.450, float %quant.466)
%quant.468 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 44
%quant.469 = getelementptr inbounds i8, ptr addrspace(1) %quant.468, i64 0
%quant.470 = load i32, ptr addrspace(1) %quant.469, align 4, !invariant.load !{}
%quant.471 = zext i32 %quant.470 to i64
%quant.472 = lshr i64 %quant.471, 0
%quant.473 = and i64 %quant.472, 255
%quant.474 = shl i64 %quant.473, 0
%quant.475 = or i64 0, %quant.474
%quant.476 = lshr i64 %quant.471, 8
%quant.477 = and i64 %quant.476, 255
%quant.478 = shl i64 %quant.477, 8
%quant.479 = or i64 %quant.475, %quant.478
%quant.480 = lshr i64 %quant.471, 16
%quant.481 = and i64 %quant.480, 255
%quant.482 = shl i64 %quant.481, 16
%quant.483 = or i64 %quant.479, %quant.482
%quant.484 = lshr i64 %quant.471, 24
%quant.485 = and i64 %quant.484, 255
%quant.486 = shl i64 %quant.485, 24
%quant.487 = or i64 %quant.483, %quant.486
%quant.488 = trunc i64 %quant.487 to i32
%quant.489 = bitcast i32 %quant.488 to float
%quant.490 = call float @recipe.state.from.f32(float %quant.489)
%quant.491 = call float @recipe.model.from.state(float %quant.490)
%quant.492 = call float @recipe.decode(float %quant.491)
%quant.493 = mul i32 %stride, 11
%quant.494 = getelementptr float, ptr addrspace(3) %x, i32 %quant.493
%quant.495 = load float, ptr addrspace(3) %quant.494
%quant.496 = call float @recipe.decode(float %quant.495)
%quant.497 = call float @recipe.state.madd(float %quant.455, float %quant.492, float %quant.496)
%quant.498 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.493
%quant.499 = load float, ptr addrspace(3) %quant.498
%quant.500 = call float @recipe.decode(float %quant.499)
%quant.501 = call float @recipe.state.madd(float %quant.459, float %quant.492, float %quant.500)
%quant.502 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.493
%quant.503 = load float, ptr addrspace(3) %quant.502
%quant.504 = call float @recipe.decode(float %quant.503)
%quant.505 = call float @recipe.state.madd(float %quant.463, float %quant.492, float %quant.504)
%quant.506 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.493
%quant.507 = load float, ptr addrspace(3) %quant.506
%quant.508 = call float @recipe.decode(float %quant.507)
%quant.509 = call float @recipe.state.madd(float %quant.467, float %quant.492, float %quant.508)
%quant.510 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 48
%quant.511 = getelementptr inbounds i8, ptr addrspace(1) %quant.510, i64 0
%quant.512 = load i32, ptr addrspace(1) %quant.511, align 4, !invariant.load !{}
%quant.513 = zext i32 %quant.512 to i64
%quant.514 = lshr i64 %quant.513, 0
%quant.515 = and i64 %quant.514, 255
%quant.516 = shl i64 %quant.515, 0
%quant.517 = or i64 0, %quant.516
%quant.518 = lshr i64 %quant.513, 8
%quant.519 = and i64 %quant.518, 255
%quant.520 = shl i64 %quant.519, 8
%quant.521 = or i64 %quant.517, %quant.520
%quant.522 = lshr i64 %quant.513, 16
%quant.523 = and i64 %quant.522, 255
%quant.524 = shl i64 %quant.523, 16
%quant.525 = or i64 %quant.521, %quant.524
%quant.526 = lshr i64 %quant.513, 24
%quant.527 = and i64 %quant.526, 255
%quant.528 = shl i64 %quant.527, 24
%quant.529 = or i64 %quant.525, %quant.528
%quant.530 = trunc i64 %quant.529 to i32
%quant.531 = bitcast i32 %quant.530 to float
%quant.532 = call float @recipe.state.from.f32(float %quant.531)
%quant.533 = call float @recipe.model.from.state(float %quant.532)
%quant.534 = call float @recipe.decode(float %quant.533)
%quant.535 = mul i32 %stride, 12
%quant.536 = getelementptr float, ptr addrspace(3) %x, i32 %quant.535
%quant.537 = load float, ptr addrspace(3) %quant.536
%quant.538 = call float @recipe.decode(float %quant.537)
%quant.539 = call float @recipe.state.madd(float %quant.497, float %quant.534, float %quant.538)
%quant.540 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.535
%quant.541 = load float, ptr addrspace(3) %quant.540
%quant.542 = call float @recipe.decode(float %quant.541)
%quant.543 = call float @recipe.state.madd(float %quant.501, float %quant.534, float %quant.542)
%quant.544 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.535
%quant.545 = load float, ptr addrspace(3) %quant.544
%quant.546 = call float @recipe.decode(float %quant.545)
%quant.547 = call float @recipe.state.madd(float %quant.505, float %quant.534, float %quant.546)
%quant.548 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.535
%quant.549 = load float, ptr addrspace(3) %quant.548
%quant.550 = call float @recipe.decode(float %quant.549)
%quant.551 = call float @recipe.state.madd(float %quant.509, float %quant.534, float %quant.550)
%quant.552 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 52
%quant.553 = getelementptr inbounds i8, ptr addrspace(1) %quant.552, i64 0
%quant.554 = load i32, ptr addrspace(1) %quant.553, align 4, !invariant.load !{}
%quant.555 = zext i32 %quant.554 to i64
%quant.556 = lshr i64 %quant.555, 0
%quant.557 = and i64 %quant.556, 255
%quant.558 = shl i64 %quant.557, 0
%quant.559 = or i64 0, %quant.558
%quant.560 = lshr i64 %quant.555, 8
%quant.561 = and i64 %quant.560, 255
%quant.562 = shl i64 %quant.561, 8
%quant.563 = or i64 %quant.559, %quant.562
%quant.564 = lshr i64 %quant.555, 16
%quant.565 = and i64 %quant.564, 255
%quant.566 = shl i64 %quant.565, 16
%quant.567 = or i64 %quant.563, %quant.566
%quant.568 = lshr i64 %quant.555, 24
%quant.569 = and i64 %quant.568, 255
%quant.570 = shl i64 %quant.569, 24
%quant.571 = or i64 %quant.567, %quant.570
%quant.572 = trunc i64 %quant.571 to i32
%quant.573 = bitcast i32 %quant.572 to float
%quant.574 = call float @recipe.state.from.f32(float %quant.573)
%quant.575 = call float @recipe.model.from.state(float %quant.574)
%quant.576 = call float @recipe.decode(float %quant.575)
%quant.577 = mul i32 %stride, 13
%quant.578 = getelementptr float, ptr addrspace(3) %x, i32 %quant.577
%quant.579 = load float, ptr addrspace(3) %quant.578
%quant.580 = call float @recipe.decode(float %quant.579)
%quant.581 = call float @recipe.state.madd(float %quant.539, float %quant.576, float %quant.580)
%quant.582 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.577
%quant.583 = load float, ptr addrspace(3) %quant.582
%quant.584 = call float @recipe.decode(float %quant.583)
%quant.585 = call float @recipe.state.madd(float %quant.543, float %quant.576, float %quant.584)
%quant.586 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.577
%quant.587 = load float, ptr addrspace(3) %quant.586
%quant.588 = call float @recipe.decode(float %quant.587)
%quant.589 = call float @recipe.state.madd(float %quant.547, float %quant.576, float %quant.588)
%quant.590 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.577
%quant.591 = load float, ptr addrspace(3) %quant.590
%quant.592 = call float @recipe.decode(float %quant.591)
%quant.593 = call float @recipe.state.madd(float %quant.551, float %quant.576, float %quant.592)
%quant.594 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 56
%quant.595 = getelementptr inbounds i8, ptr addrspace(1) %quant.594, i64 0
%quant.596 = load i32, ptr addrspace(1) %quant.595, align 4, !invariant.load !{}
%quant.597 = zext i32 %quant.596 to i64
%quant.598 = lshr i64 %quant.597, 0
%quant.599 = and i64 %quant.598, 255
%quant.600 = shl i64 %quant.599, 0
%quant.601 = or i64 0, %quant.600
%quant.602 = lshr i64 %quant.597, 8
%quant.603 = and i64 %quant.602, 255
%quant.604 = shl i64 %quant.603, 8
%quant.605 = or i64 %quant.601, %quant.604
%quant.606 = lshr i64 %quant.597, 16
%quant.607 = and i64 %quant.606, 255
%quant.608 = shl i64 %quant.607, 16
%quant.609 = or i64 %quant.605, %quant.608
%quant.610 = lshr i64 %quant.597, 24
%quant.611 = and i64 %quant.610, 255
%quant.612 = shl i64 %quant.611, 24
%quant.613 = or i64 %quant.609, %quant.612
%quant.614 = trunc i64 %quant.613 to i32
%quant.615 = bitcast i32 %quant.614 to float
%quant.616 = call float @recipe.state.from.f32(float %quant.615)
%quant.617 = call float @recipe.model.from.state(float %quant.616)
%quant.618 = call float @recipe.decode(float %quant.617)
%quant.619 = mul i32 %stride, 14
%quant.620 = getelementptr float, ptr addrspace(3) %x, i32 %quant.619
%quant.621 = load float, ptr addrspace(3) %quant.620
%quant.622 = call float @recipe.decode(float %quant.621)
%quant.623 = call float @recipe.state.madd(float %quant.581, float %quant.618, float %quant.622)
%quant.624 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.619
%quant.625 = load float, ptr addrspace(3) %quant.624
%quant.626 = call float @recipe.decode(float %quant.625)
%quant.627 = call float @recipe.state.madd(float %quant.585, float %quant.618, float %quant.626)
%quant.628 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.619
%quant.629 = load float, ptr addrspace(3) %quant.628
%quant.630 = call float @recipe.decode(float %quant.629)
%quant.631 = call float @recipe.state.madd(float %quant.589, float %quant.618, float %quant.630)
%quant.632 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.619
%quant.633 = load float, ptr addrspace(3) %quant.632
%quant.634 = call float @recipe.decode(float %quant.633)
%quant.635 = call float @recipe.state.madd(float %quant.593, float %quant.618, float %quant.634)
%quant.636 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 60
%quant.637 = getelementptr inbounds i8, ptr addrspace(1) %quant.636, i64 0
%quant.638 = load i32, ptr addrspace(1) %quant.637, align 4, !invariant.load !{}
%quant.639 = zext i32 %quant.638 to i64
%quant.640 = lshr i64 %quant.639, 0
%quant.641 = and i64 %quant.640, 255
%quant.642 = shl i64 %quant.641, 0
%quant.643 = or i64 0, %quant.642
%quant.644 = lshr i64 %quant.639, 8
%quant.645 = and i64 %quant.644, 255
%quant.646 = shl i64 %quant.645, 8
%quant.647 = or i64 %quant.643, %quant.646
%quant.648 = lshr i64 %quant.639, 16
%quant.649 = and i64 %quant.648, 255
%quant.650 = shl i64 %quant.649, 16
%quant.651 = or i64 %quant.647, %quant.650
%quant.652 = lshr i64 %quant.639, 24
%quant.653 = and i64 %quant.652, 255
%quant.654 = shl i64 %quant.653, 24
%quant.655 = or i64 %quant.651, %quant.654
%quant.656 = trunc i64 %quant.655 to i32
%quant.657 = bitcast i32 %quant.656 to float
%quant.658 = call float @recipe.state.from.f32(float %quant.657)
%quant.659 = call float @recipe.model.from.state(float %quant.658)
%quant.660 = call float @recipe.decode(float %quant.659)
%quant.661 = mul i32 %stride, 15
%quant.662 = getelementptr float, ptr addrspace(3) %x, i32 %quant.661
%quant.663 = load float, ptr addrspace(3) %quant.662
%quant.664 = call float @recipe.decode(float %quant.663)
%quant.665 = call float @recipe.state.madd(float %quant.623, float %quant.660, float %quant.664)
%quant.666 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.661
%quant.667 = load float, ptr addrspace(3) %quant.666
%quant.668 = call float @recipe.decode(float %quant.667)
%quant.669 = call float @recipe.state.madd(float %quant.627, float %quant.660, float %quant.668)
%quant.670 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.661
%quant.671 = load float, ptr addrspace(3) %quant.670
%quant.672 = call float @recipe.decode(float %quant.671)
%quant.673 = call float @recipe.state.madd(float %quant.631, float %quant.660, float %quant.672)
%quant.674 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.661
%quant.675 = load float, ptr addrspace(3) %quant.674
%quant.676 = call float @recipe.decode(float %quant.675)
%quant.677 = call float @recipe.state.madd(float %quant.635, float %quant.660, float %quant.676)
%quant.678 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 64
%quant.679 = getelementptr inbounds i8, ptr addrspace(1) %quant.678, i64 0
%quant.680 = load i32, ptr addrspace(1) %quant.679, align 4, !invariant.load !{}
%quant.681 = zext i32 %quant.680 to i64
%quant.682 = lshr i64 %quant.681, 0
%quant.683 = and i64 %quant.682, 255
%quant.684 = shl i64 %quant.683, 0
%quant.685 = or i64 0, %quant.684
%quant.686 = lshr i64 %quant.681, 8
%quant.687 = and i64 %quant.686, 255
%quant.688 = shl i64 %quant.687, 8
%quant.689 = or i64 %quant.685, %quant.688
%quant.690 = lshr i64 %quant.681, 16
%quant.691 = and i64 %quant.690, 255
%quant.692 = shl i64 %quant.691, 16
%quant.693 = or i64 %quant.689, %quant.692
%quant.694 = lshr i64 %quant.681, 24
%quant.695 = and i64 %quant.694, 255
%quant.696 = shl i64 %quant.695, 24
%quant.697 = or i64 %quant.693, %quant.696
%quant.698 = trunc i64 %quant.697 to i32
%quant.699 = bitcast i32 %quant.698 to float
%quant.700 = call float @recipe.state.from.f32(float %quant.699)
%quant.701 = call float @recipe.model.from.state(float %quant.700)
%quant.702 = call float @recipe.decode(float %quant.701)
%quant.703 = mul i32 %stride, 16
%quant.704 = getelementptr float, ptr addrspace(3) %x, i32 %quant.703
%quant.705 = load float, ptr addrspace(3) %quant.704
%quant.706 = call float @recipe.decode(float %quant.705)
%quant.707 = call float @recipe.state.madd(float %quant.665, float %quant.702, float %quant.706)
%quant.708 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.703
%quant.709 = load float, ptr addrspace(3) %quant.708
%quant.710 = call float @recipe.decode(float %quant.709)
%quant.711 = call float @recipe.state.madd(float %quant.669, float %quant.702, float %quant.710)
%quant.712 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.703
%quant.713 = load float, ptr addrspace(3) %quant.712
%quant.714 = call float @recipe.decode(float %quant.713)
%quant.715 = call float @recipe.state.madd(float %quant.673, float %quant.702, float %quant.714)
%quant.716 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.703
%quant.717 = load float, ptr addrspace(3) %quant.716
%quant.718 = call float @recipe.decode(float %quant.717)
%quant.719 = call float @recipe.state.madd(float %quant.677, float %quant.702, float %quant.718)
%quant.720 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 68
%quant.721 = getelementptr inbounds i8, ptr addrspace(1) %quant.720, i64 0
%quant.722 = load i32, ptr addrspace(1) %quant.721, align 4, !invariant.load !{}
%quant.723 = zext i32 %quant.722 to i64
%quant.724 = lshr i64 %quant.723, 0
%quant.725 = and i64 %quant.724, 255
%quant.726 = shl i64 %quant.725, 0
%quant.727 = or i64 0, %quant.726
%quant.728 = lshr i64 %quant.723, 8
%quant.729 = and i64 %quant.728, 255
%quant.730 = shl i64 %quant.729, 8
%quant.731 = or i64 %quant.727, %quant.730
%quant.732 = lshr i64 %quant.723, 16
%quant.733 = and i64 %quant.732, 255
%quant.734 = shl i64 %quant.733, 16
%quant.735 = or i64 %quant.731, %quant.734
%quant.736 = lshr i64 %quant.723, 24
%quant.737 = and i64 %quant.736, 255
%quant.738 = shl i64 %quant.737, 24
%quant.739 = or i64 %quant.735, %quant.738
%quant.740 = trunc i64 %quant.739 to i32
%quant.741 = bitcast i32 %quant.740 to float
%quant.742 = call float @recipe.state.from.f32(float %quant.741)
%quant.743 = call float @recipe.model.from.state(float %quant.742)
%quant.744 = call float @recipe.decode(float %quant.743)
%quant.745 = mul i32 %stride, 17
%quant.746 = getelementptr float, ptr addrspace(3) %x, i32 %quant.745
%quant.747 = load float, ptr addrspace(3) %quant.746
%quant.748 = call float @recipe.decode(float %quant.747)
%quant.749 = call float @recipe.state.madd(float %quant.707, float %quant.744, float %quant.748)
%quant.750 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.745
%quant.751 = load float, ptr addrspace(3) %quant.750
%quant.752 = call float @recipe.decode(float %quant.751)
%quant.753 = call float @recipe.state.madd(float %quant.711, float %quant.744, float %quant.752)
%quant.754 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.745
%quant.755 = load float, ptr addrspace(3) %quant.754
%quant.756 = call float @recipe.decode(float %quant.755)
%quant.757 = call float @recipe.state.madd(float %quant.715, float %quant.744, float %quant.756)
%quant.758 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.745
%quant.759 = load float, ptr addrspace(3) %quant.758
%quant.760 = call float @recipe.decode(float %quant.759)
%quant.761 = call float @recipe.state.madd(float %quant.719, float %quant.744, float %quant.760)
%quant.762 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 72
%quant.763 = getelementptr inbounds i8, ptr addrspace(1) %quant.762, i64 0
%quant.764 = load i32, ptr addrspace(1) %quant.763, align 4, !invariant.load !{}
%quant.765 = zext i32 %quant.764 to i64
%quant.766 = lshr i64 %quant.765, 0
%quant.767 = and i64 %quant.766, 255
%quant.768 = shl i64 %quant.767, 0
%quant.769 = or i64 0, %quant.768
%quant.770 = lshr i64 %quant.765, 8
%quant.771 = and i64 %quant.770, 255
%quant.772 = shl i64 %quant.771, 8
%quant.773 = or i64 %quant.769, %quant.772
%quant.774 = lshr i64 %quant.765, 16
%quant.775 = and i64 %quant.774, 255
%quant.776 = shl i64 %quant.775, 16
%quant.777 = or i64 %quant.773, %quant.776
%quant.778 = lshr i64 %quant.765, 24
%quant.779 = and i64 %quant.778, 255
%quant.780 = shl i64 %quant.779, 24
%quant.781 = or i64 %quant.777, %quant.780
%quant.782 = trunc i64 %quant.781 to i32
%quant.783 = bitcast i32 %quant.782 to float
%quant.784 = call float @recipe.state.from.f32(float %quant.783)
%quant.785 = call float @recipe.model.from.state(float %quant.784)
%quant.786 = call float @recipe.decode(float %quant.785)
%quant.787 = mul i32 %stride, 18
%quant.788 = getelementptr float, ptr addrspace(3) %x, i32 %quant.787
%quant.789 = load float, ptr addrspace(3) %quant.788
%quant.790 = call float @recipe.decode(float %quant.789)
%quant.791 = call float @recipe.state.madd(float %quant.749, float %quant.786, float %quant.790)
%quant.792 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.787
%quant.793 = load float, ptr addrspace(3) %quant.792
%quant.794 = call float @recipe.decode(float %quant.793)
%quant.795 = call float @recipe.state.madd(float %quant.753, float %quant.786, float %quant.794)
%quant.796 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.787
%quant.797 = load float, ptr addrspace(3) %quant.796
%quant.798 = call float @recipe.decode(float %quant.797)
%quant.799 = call float @recipe.state.madd(float %quant.757, float %quant.786, float %quant.798)
%quant.800 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.787
%quant.801 = load float, ptr addrspace(3) %quant.800
%quant.802 = call float @recipe.decode(float %quant.801)
%quant.803 = call float @recipe.state.madd(float %quant.761, float %quant.786, float %quant.802)
%quant.804 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 76
%quant.805 = getelementptr inbounds i8, ptr addrspace(1) %quant.804, i64 0
%quant.806 = load i32, ptr addrspace(1) %quant.805, align 4, !invariant.load !{}
%quant.807 = zext i32 %quant.806 to i64
%quant.808 = lshr i64 %quant.807, 0
%quant.809 = and i64 %quant.808, 255
%quant.810 = shl i64 %quant.809, 0
%quant.811 = or i64 0, %quant.810
%quant.812 = lshr i64 %quant.807, 8
%quant.813 = and i64 %quant.812, 255
%quant.814 = shl i64 %quant.813, 8
%quant.815 = or i64 %quant.811, %quant.814
%quant.816 = lshr i64 %quant.807, 16
%quant.817 = and i64 %quant.816, 255
%quant.818 = shl i64 %quant.817, 16
%quant.819 = or i64 %quant.815, %quant.818
%quant.820 = lshr i64 %quant.807, 24
%quant.821 = and i64 %quant.820, 255
%quant.822 = shl i64 %quant.821, 24
%quant.823 = or i64 %quant.819, %quant.822
%quant.824 = trunc i64 %quant.823 to i32
%quant.825 = bitcast i32 %quant.824 to float
%quant.826 = call float @recipe.state.from.f32(float %quant.825)
%quant.827 = call float @recipe.model.from.state(float %quant.826)
%quant.828 = call float @recipe.decode(float %quant.827)
%quant.829 = mul i32 %stride, 19
%quant.830 = getelementptr float, ptr addrspace(3) %x, i32 %quant.829
%quant.831 = load float, ptr addrspace(3) %quant.830
%quant.832 = call float @recipe.decode(float %quant.831)
%quant.833 = call float @recipe.state.madd(float %quant.791, float %quant.828, float %quant.832)
%quant.834 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.829
%quant.835 = load float, ptr addrspace(3) %quant.834
%quant.836 = call float @recipe.decode(float %quant.835)
%quant.837 = call float @recipe.state.madd(float %quant.795, float %quant.828, float %quant.836)
%quant.838 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.829
%quant.839 = load float, ptr addrspace(3) %quant.838
%quant.840 = call float @recipe.decode(float %quant.839)
%quant.841 = call float @recipe.state.madd(float %quant.799, float %quant.828, float %quant.840)
%quant.842 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.829
%quant.843 = load float, ptr addrspace(3) %quant.842
%quant.844 = call float @recipe.decode(float %quant.843)
%quant.845 = call float @recipe.state.madd(float %quant.803, float %quant.828, float %quant.844)
%quant.846 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 80
%quant.847 = getelementptr inbounds i8, ptr addrspace(1) %quant.846, i64 0
%quant.848 = load i32, ptr addrspace(1) %quant.847, align 4, !invariant.load !{}
%quant.849 = zext i32 %quant.848 to i64
%quant.850 = lshr i64 %quant.849, 0
%quant.851 = and i64 %quant.850, 255
%quant.852 = shl i64 %quant.851, 0
%quant.853 = or i64 0, %quant.852
%quant.854 = lshr i64 %quant.849, 8
%quant.855 = and i64 %quant.854, 255
%quant.856 = shl i64 %quant.855, 8
%quant.857 = or i64 %quant.853, %quant.856
%quant.858 = lshr i64 %quant.849, 16
%quant.859 = and i64 %quant.858, 255
%quant.860 = shl i64 %quant.859, 16
%quant.861 = or i64 %quant.857, %quant.860
%quant.862 = lshr i64 %quant.849, 24
%quant.863 = and i64 %quant.862, 255
%quant.864 = shl i64 %quant.863, 24
%quant.865 = or i64 %quant.861, %quant.864
%quant.866 = trunc i64 %quant.865 to i32
%quant.867 = bitcast i32 %quant.866 to float
%quant.868 = call float @recipe.state.from.f32(float %quant.867)
%quant.869 = call float @recipe.model.from.state(float %quant.868)
%quant.870 = call float @recipe.decode(float %quant.869)
%quant.871 = mul i32 %stride, 20
%quant.872 = getelementptr float, ptr addrspace(3) %x, i32 %quant.871
%quant.873 = load float, ptr addrspace(3) %quant.872
%quant.874 = call float @recipe.decode(float %quant.873)
%quant.875 = call float @recipe.state.madd(float %quant.833, float %quant.870, float %quant.874)
%quant.876 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.871
%quant.877 = load float, ptr addrspace(3) %quant.876
%quant.878 = call float @recipe.decode(float %quant.877)
%quant.879 = call float @recipe.state.madd(float %quant.837, float %quant.870, float %quant.878)
%quant.880 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.871
%quant.881 = load float, ptr addrspace(3) %quant.880
%quant.882 = call float @recipe.decode(float %quant.881)
%quant.883 = call float @recipe.state.madd(float %quant.841, float %quant.870, float %quant.882)
%quant.884 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.871
%quant.885 = load float, ptr addrspace(3) %quant.884
%quant.886 = call float @recipe.decode(float %quant.885)
%quant.887 = call float @recipe.state.madd(float %quant.845, float %quant.870, float %quant.886)
%quant.888 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 84
%quant.889 = getelementptr inbounds i8, ptr addrspace(1) %quant.888, i64 0
%quant.890 = load i32, ptr addrspace(1) %quant.889, align 4, !invariant.load !{}
%quant.891 = zext i32 %quant.890 to i64
%quant.892 = lshr i64 %quant.891, 0
%quant.893 = and i64 %quant.892, 255
%quant.894 = shl i64 %quant.893, 0
%quant.895 = or i64 0, %quant.894
%quant.896 = lshr i64 %quant.891, 8
%quant.897 = and i64 %quant.896, 255
%quant.898 = shl i64 %quant.897, 8
%quant.899 = or i64 %quant.895, %quant.898
%quant.900 = lshr i64 %quant.891, 16
%quant.901 = and i64 %quant.900, 255
%quant.902 = shl i64 %quant.901, 16
%quant.903 = or i64 %quant.899, %quant.902
%quant.904 = lshr i64 %quant.891, 24
%quant.905 = and i64 %quant.904, 255
%quant.906 = shl i64 %quant.905, 24
%quant.907 = or i64 %quant.903, %quant.906
%quant.908 = trunc i64 %quant.907 to i32
%quant.909 = bitcast i32 %quant.908 to float
%quant.910 = call float @recipe.state.from.f32(float %quant.909)
%quant.911 = call float @recipe.model.from.state(float %quant.910)
%quant.912 = call float @recipe.decode(float %quant.911)
%quant.913 = mul i32 %stride, 21
%quant.914 = getelementptr float, ptr addrspace(3) %x, i32 %quant.913
%quant.915 = load float, ptr addrspace(3) %quant.914
%quant.916 = call float @recipe.decode(float %quant.915)
%quant.917 = call float @recipe.state.madd(float %quant.875, float %quant.912, float %quant.916)
%quant.918 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.913
%quant.919 = load float, ptr addrspace(3) %quant.918
%quant.920 = call float @recipe.decode(float %quant.919)
%quant.921 = call float @recipe.state.madd(float %quant.879, float %quant.912, float %quant.920)
%quant.922 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.913
%quant.923 = load float, ptr addrspace(3) %quant.922
%quant.924 = call float @recipe.decode(float %quant.923)
%quant.925 = call float @recipe.state.madd(float %quant.883, float %quant.912, float %quant.924)
%quant.926 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.913
%quant.927 = load float, ptr addrspace(3) %quant.926
%quant.928 = call float @recipe.decode(float %quant.927)
%quant.929 = call float @recipe.state.madd(float %quant.887, float %quant.912, float %quant.928)
%quant.930 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 88
%quant.931 = getelementptr inbounds i8, ptr addrspace(1) %quant.930, i64 0
%quant.932 = load i32, ptr addrspace(1) %quant.931, align 4, !invariant.load !{}
%quant.933 = zext i32 %quant.932 to i64
%quant.934 = lshr i64 %quant.933, 0
%quant.935 = and i64 %quant.934, 255
%quant.936 = shl i64 %quant.935, 0
%quant.937 = or i64 0, %quant.936
%quant.938 = lshr i64 %quant.933, 8
%quant.939 = and i64 %quant.938, 255
%quant.940 = shl i64 %quant.939, 8
%quant.941 = or i64 %quant.937, %quant.940
%quant.942 = lshr i64 %quant.933, 16
%quant.943 = and i64 %quant.942, 255
%quant.944 = shl i64 %quant.943, 16
%quant.945 = or i64 %quant.941, %quant.944
%quant.946 = lshr i64 %quant.933, 24
%quant.947 = and i64 %quant.946, 255
%quant.948 = shl i64 %quant.947, 24
%quant.949 = or i64 %quant.945, %quant.948
%quant.950 = trunc i64 %quant.949 to i32
%quant.951 = bitcast i32 %quant.950 to float
%quant.952 = call float @recipe.state.from.f32(float %quant.951)
%quant.953 = call float @recipe.model.from.state(float %quant.952)
%quant.954 = call float @recipe.decode(float %quant.953)
%quant.955 = mul i32 %stride, 22
%quant.956 = getelementptr float, ptr addrspace(3) %x, i32 %quant.955
%quant.957 = load float, ptr addrspace(3) %quant.956
%quant.958 = call float @recipe.decode(float %quant.957)
%quant.959 = call float @recipe.state.madd(float %quant.917, float %quant.954, float %quant.958)
%quant.960 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.955
%quant.961 = load float, ptr addrspace(3) %quant.960
%quant.962 = call float @recipe.decode(float %quant.961)
%quant.963 = call float @recipe.state.madd(float %quant.921, float %quant.954, float %quant.962)
%quant.964 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.955
%quant.965 = load float, ptr addrspace(3) %quant.964
%quant.966 = call float @recipe.decode(float %quant.965)
%quant.967 = call float @recipe.state.madd(float %quant.925, float %quant.954, float %quant.966)
%quant.968 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.955
%quant.969 = load float, ptr addrspace(3) %quant.968
%quant.970 = call float @recipe.decode(float %quant.969)
%quant.971 = call float @recipe.state.madd(float %quant.929, float %quant.954, float %quant.970)
%quant.972 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 92
%quant.973 = getelementptr inbounds i8, ptr addrspace(1) %quant.972, i64 0
%quant.974 = load i32, ptr addrspace(1) %quant.973, align 4, !invariant.load !{}
%quant.975 = zext i32 %quant.974 to i64
%quant.976 = lshr i64 %quant.975, 0
%quant.977 = and i64 %quant.976, 255
%quant.978 = shl i64 %quant.977, 0
%quant.979 = or i64 0, %quant.978
%quant.980 = lshr i64 %quant.975, 8
%quant.981 = and i64 %quant.980, 255
%quant.982 = shl i64 %quant.981, 8
%quant.983 = or i64 %quant.979, %quant.982
%quant.984 = lshr i64 %quant.975, 16
%quant.985 = and i64 %quant.984, 255
%quant.986 = shl i64 %quant.985, 16
%quant.987 = or i64 %quant.983, %quant.986
%quant.988 = lshr i64 %quant.975, 24
%quant.989 = and i64 %quant.988, 255
%quant.990 = shl i64 %quant.989, 24
%quant.991 = or i64 %quant.987, %quant.990
%quant.992 = trunc i64 %quant.991 to i32
%quant.993 = bitcast i32 %quant.992 to float
%quant.994 = call float @recipe.state.from.f32(float %quant.993)
%quant.995 = call float @recipe.model.from.state(float %quant.994)
%quant.996 = call float @recipe.decode(float %quant.995)
%quant.997 = mul i32 %stride, 23
%quant.998 = getelementptr float, ptr addrspace(3) %x, i32 %quant.997
%quant.999 = load float, ptr addrspace(3) %quant.998
%quant.1000 = call float @recipe.decode(float %quant.999)
%quant.1001 = call float @recipe.state.madd(float %quant.959, float %quant.996, float %quant.1000)
%quant.1002 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.997
%quant.1003 = load float, ptr addrspace(3) %quant.1002
%quant.1004 = call float @recipe.decode(float %quant.1003)
%quant.1005 = call float @recipe.state.madd(float %quant.963, float %quant.996, float %quant.1004)
%quant.1006 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.997
%quant.1007 = load float, ptr addrspace(3) %quant.1006
%quant.1008 = call float @recipe.decode(float %quant.1007)
%quant.1009 = call float @recipe.state.madd(float %quant.967, float %quant.996, float %quant.1008)
%quant.1010 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.997
%quant.1011 = load float, ptr addrspace(3) %quant.1010
%quant.1012 = call float @recipe.decode(float %quant.1011)
%quant.1013 = call float @recipe.state.madd(float %quant.971, float %quant.996, float %quant.1012)
%quant.1014 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 96
%quant.1015 = getelementptr inbounds i8, ptr addrspace(1) %quant.1014, i64 0
%quant.1016 = load i32, ptr addrspace(1) %quant.1015, align 4, !invariant.load !{}
%quant.1017 = zext i32 %quant.1016 to i64
%quant.1018 = lshr i64 %quant.1017, 0
%quant.1019 = and i64 %quant.1018, 255
%quant.1020 = shl i64 %quant.1019, 0
%quant.1021 = or i64 0, %quant.1020
%quant.1022 = lshr i64 %quant.1017, 8
%quant.1023 = and i64 %quant.1022, 255
%quant.1024 = shl i64 %quant.1023, 8
%quant.1025 = or i64 %quant.1021, %quant.1024
%quant.1026 = lshr i64 %quant.1017, 16
%quant.1027 = and i64 %quant.1026, 255
%quant.1028 = shl i64 %quant.1027, 16
%quant.1029 = or i64 %quant.1025, %quant.1028
%quant.1030 = lshr i64 %quant.1017, 24
%quant.1031 = and i64 %quant.1030, 255
%quant.1032 = shl i64 %quant.1031, 24
%quant.1033 = or i64 %quant.1029, %quant.1032
%quant.1034 = trunc i64 %quant.1033 to i32
%quant.1035 = bitcast i32 %quant.1034 to float
%quant.1036 = call float @recipe.state.from.f32(float %quant.1035)
%quant.1037 = call float @recipe.model.from.state(float %quant.1036)
%quant.1038 = call float @recipe.decode(float %quant.1037)
%quant.1039 = mul i32 %stride, 24
%quant.1040 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1039
%quant.1041 = load float, ptr addrspace(3) %quant.1040
%quant.1042 = call float @recipe.decode(float %quant.1041)
%quant.1043 = call float @recipe.state.madd(float %quant.1001, float %quant.1038, float %quant.1042)
%quant.1044 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1039
%quant.1045 = load float, ptr addrspace(3) %quant.1044
%quant.1046 = call float @recipe.decode(float %quant.1045)
%quant.1047 = call float @recipe.state.madd(float %quant.1005, float %quant.1038, float %quant.1046)
%quant.1048 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1039
%quant.1049 = load float, ptr addrspace(3) %quant.1048
%quant.1050 = call float @recipe.decode(float %quant.1049)
%quant.1051 = call float @recipe.state.madd(float %quant.1009, float %quant.1038, float %quant.1050)
%quant.1052 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1039
%quant.1053 = load float, ptr addrspace(3) %quant.1052
%quant.1054 = call float @recipe.decode(float %quant.1053)
%quant.1055 = call float @recipe.state.madd(float %quant.1013, float %quant.1038, float %quant.1054)
%quant.1056 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 100
%quant.1057 = getelementptr inbounds i8, ptr addrspace(1) %quant.1056, i64 0
%quant.1058 = load i32, ptr addrspace(1) %quant.1057, align 4, !invariant.load !{}
%quant.1059 = zext i32 %quant.1058 to i64
%quant.1060 = lshr i64 %quant.1059, 0
%quant.1061 = and i64 %quant.1060, 255
%quant.1062 = shl i64 %quant.1061, 0
%quant.1063 = or i64 0, %quant.1062
%quant.1064 = lshr i64 %quant.1059, 8
%quant.1065 = and i64 %quant.1064, 255
%quant.1066 = shl i64 %quant.1065, 8
%quant.1067 = or i64 %quant.1063, %quant.1066
%quant.1068 = lshr i64 %quant.1059, 16
%quant.1069 = and i64 %quant.1068, 255
%quant.1070 = shl i64 %quant.1069, 16
%quant.1071 = or i64 %quant.1067, %quant.1070
%quant.1072 = lshr i64 %quant.1059, 24
%quant.1073 = and i64 %quant.1072, 255
%quant.1074 = shl i64 %quant.1073, 24
%quant.1075 = or i64 %quant.1071, %quant.1074
%quant.1076 = trunc i64 %quant.1075 to i32
%quant.1077 = bitcast i32 %quant.1076 to float
%quant.1078 = call float @recipe.state.from.f32(float %quant.1077)
%quant.1079 = call float @recipe.model.from.state(float %quant.1078)
%quant.1080 = call float @recipe.decode(float %quant.1079)
%quant.1081 = mul i32 %stride, 25
%quant.1082 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1081
%quant.1083 = load float, ptr addrspace(3) %quant.1082
%quant.1084 = call float @recipe.decode(float %quant.1083)
%quant.1085 = call float @recipe.state.madd(float %quant.1043, float %quant.1080, float %quant.1084)
%quant.1086 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1081
%quant.1087 = load float, ptr addrspace(3) %quant.1086
%quant.1088 = call float @recipe.decode(float %quant.1087)
%quant.1089 = call float @recipe.state.madd(float %quant.1047, float %quant.1080, float %quant.1088)
%quant.1090 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1081
%quant.1091 = load float, ptr addrspace(3) %quant.1090
%quant.1092 = call float @recipe.decode(float %quant.1091)
%quant.1093 = call float @recipe.state.madd(float %quant.1051, float %quant.1080, float %quant.1092)
%quant.1094 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1081
%quant.1095 = load float, ptr addrspace(3) %quant.1094
%quant.1096 = call float @recipe.decode(float %quant.1095)
%quant.1097 = call float @recipe.state.madd(float %quant.1055, float %quant.1080, float %quant.1096)
%quant.1098 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 104
%quant.1099 = getelementptr inbounds i8, ptr addrspace(1) %quant.1098, i64 0
%quant.1100 = load i32, ptr addrspace(1) %quant.1099, align 4, !invariant.load !{}
%quant.1101 = zext i32 %quant.1100 to i64
%quant.1102 = lshr i64 %quant.1101, 0
%quant.1103 = and i64 %quant.1102, 255
%quant.1104 = shl i64 %quant.1103, 0
%quant.1105 = or i64 0, %quant.1104
%quant.1106 = lshr i64 %quant.1101, 8
%quant.1107 = and i64 %quant.1106, 255
%quant.1108 = shl i64 %quant.1107, 8
%quant.1109 = or i64 %quant.1105, %quant.1108
%quant.1110 = lshr i64 %quant.1101, 16
%quant.1111 = and i64 %quant.1110, 255
%quant.1112 = shl i64 %quant.1111, 16
%quant.1113 = or i64 %quant.1109, %quant.1112
%quant.1114 = lshr i64 %quant.1101, 24
%quant.1115 = and i64 %quant.1114, 255
%quant.1116 = shl i64 %quant.1115, 24
%quant.1117 = or i64 %quant.1113, %quant.1116
%quant.1118 = trunc i64 %quant.1117 to i32
%quant.1119 = bitcast i32 %quant.1118 to float
%quant.1120 = call float @recipe.state.from.f32(float %quant.1119)
%quant.1121 = call float @recipe.model.from.state(float %quant.1120)
%quant.1122 = call float @recipe.decode(float %quant.1121)
%quant.1123 = mul i32 %stride, 26
%quant.1124 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1123
%quant.1125 = load float, ptr addrspace(3) %quant.1124
%quant.1126 = call float @recipe.decode(float %quant.1125)
%quant.1127 = call float @recipe.state.madd(float %quant.1085, float %quant.1122, float %quant.1126)
%quant.1128 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1123
%quant.1129 = load float, ptr addrspace(3) %quant.1128
%quant.1130 = call float @recipe.decode(float %quant.1129)
%quant.1131 = call float @recipe.state.madd(float %quant.1089, float %quant.1122, float %quant.1130)
%quant.1132 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1123
%quant.1133 = load float, ptr addrspace(3) %quant.1132
%quant.1134 = call float @recipe.decode(float %quant.1133)
%quant.1135 = call float @recipe.state.madd(float %quant.1093, float %quant.1122, float %quant.1134)
%quant.1136 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1123
%quant.1137 = load float, ptr addrspace(3) %quant.1136
%quant.1138 = call float @recipe.decode(float %quant.1137)
%quant.1139 = call float @recipe.state.madd(float %quant.1097, float %quant.1122, float %quant.1138)
%quant.1140 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 108
%quant.1141 = getelementptr inbounds i8, ptr addrspace(1) %quant.1140, i64 0
%quant.1142 = load i32, ptr addrspace(1) %quant.1141, align 4, !invariant.load !{}
%quant.1143 = zext i32 %quant.1142 to i64
%quant.1144 = lshr i64 %quant.1143, 0
%quant.1145 = and i64 %quant.1144, 255
%quant.1146 = shl i64 %quant.1145, 0
%quant.1147 = or i64 0, %quant.1146
%quant.1148 = lshr i64 %quant.1143, 8
%quant.1149 = and i64 %quant.1148, 255
%quant.1150 = shl i64 %quant.1149, 8
%quant.1151 = or i64 %quant.1147, %quant.1150
%quant.1152 = lshr i64 %quant.1143, 16
%quant.1153 = and i64 %quant.1152, 255
%quant.1154 = shl i64 %quant.1153, 16
%quant.1155 = or i64 %quant.1151, %quant.1154
%quant.1156 = lshr i64 %quant.1143, 24
%quant.1157 = and i64 %quant.1156, 255
%quant.1158 = shl i64 %quant.1157, 24
%quant.1159 = or i64 %quant.1155, %quant.1158
%quant.1160 = trunc i64 %quant.1159 to i32
%quant.1161 = bitcast i32 %quant.1160 to float
%quant.1162 = call float @recipe.state.from.f32(float %quant.1161)
%quant.1163 = call float @recipe.model.from.state(float %quant.1162)
%quant.1164 = call float @recipe.decode(float %quant.1163)
%quant.1165 = mul i32 %stride, 27
%quant.1166 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1165
%quant.1167 = load float, ptr addrspace(3) %quant.1166
%quant.1168 = call float @recipe.decode(float %quant.1167)
%quant.1169 = call float @recipe.state.madd(float %quant.1127, float %quant.1164, float %quant.1168)
%quant.1170 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1165
%quant.1171 = load float, ptr addrspace(3) %quant.1170
%quant.1172 = call float @recipe.decode(float %quant.1171)
%quant.1173 = call float @recipe.state.madd(float %quant.1131, float %quant.1164, float %quant.1172)
%quant.1174 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1165
%quant.1175 = load float, ptr addrspace(3) %quant.1174
%quant.1176 = call float @recipe.decode(float %quant.1175)
%quant.1177 = call float @recipe.state.madd(float %quant.1135, float %quant.1164, float %quant.1176)
%quant.1178 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1165
%quant.1179 = load float, ptr addrspace(3) %quant.1178
%quant.1180 = call float @recipe.decode(float %quant.1179)
%quant.1181 = call float @recipe.state.madd(float %quant.1139, float %quant.1164, float %quant.1180)
%quant.1182 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 112
%quant.1183 = getelementptr inbounds i8, ptr addrspace(1) %quant.1182, i64 0
%quant.1184 = load i32, ptr addrspace(1) %quant.1183, align 4, !invariant.load !{}
%quant.1185 = zext i32 %quant.1184 to i64
%quant.1186 = lshr i64 %quant.1185, 0
%quant.1187 = and i64 %quant.1186, 255
%quant.1188 = shl i64 %quant.1187, 0
%quant.1189 = or i64 0, %quant.1188
%quant.1190 = lshr i64 %quant.1185, 8
%quant.1191 = and i64 %quant.1190, 255
%quant.1192 = shl i64 %quant.1191, 8
%quant.1193 = or i64 %quant.1189, %quant.1192
%quant.1194 = lshr i64 %quant.1185, 16
%quant.1195 = and i64 %quant.1194, 255
%quant.1196 = shl i64 %quant.1195, 16
%quant.1197 = or i64 %quant.1193, %quant.1196
%quant.1198 = lshr i64 %quant.1185, 24
%quant.1199 = and i64 %quant.1198, 255
%quant.1200 = shl i64 %quant.1199, 24
%quant.1201 = or i64 %quant.1197, %quant.1200
%quant.1202 = trunc i64 %quant.1201 to i32
%quant.1203 = bitcast i32 %quant.1202 to float
%quant.1204 = call float @recipe.state.from.f32(float %quant.1203)
%quant.1205 = call float @recipe.model.from.state(float %quant.1204)
%quant.1206 = call float @recipe.decode(float %quant.1205)
%quant.1207 = mul i32 %stride, 28
%quant.1208 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1207
%quant.1209 = load float, ptr addrspace(3) %quant.1208
%quant.1210 = call float @recipe.decode(float %quant.1209)
%quant.1211 = call float @recipe.state.madd(float %quant.1169, float %quant.1206, float %quant.1210)
%quant.1212 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1207
%quant.1213 = load float, ptr addrspace(3) %quant.1212
%quant.1214 = call float @recipe.decode(float %quant.1213)
%quant.1215 = call float @recipe.state.madd(float %quant.1173, float %quant.1206, float %quant.1214)
%quant.1216 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1207
%quant.1217 = load float, ptr addrspace(3) %quant.1216
%quant.1218 = call float @recipe.decode(float %quant.1217)
%quant.1219 = call float @recipe.state.madd(float %quant.1177, float %quant.1206, float %quant.1218)
%quant.1220 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1207
%quant.1221 = load float, ptr addrspace(3) %quant.1220
%quant.1222 = call float @recipe.decode(float %quant.1221)
%quant.1223 = call float @recipe.state.madd(float %quant.1181, float %quant.1206, float %quant.1222)
%quant.1224 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 116
%quant.1225 = getelementptr inbounds i8, ptr addrspace(1) %quant.1224, i64 0
%quant.1226 = load i32, ptr addrspace(1) %quant.1225, align 4, !invariant.load !{}
%quant.1227 = zext i32 %quant.1226 to i64
%quant.1228 = lshr i64 %quant.1227, 0
%quant.1229 = and i64 %quant.1228, 255
%quant.1230 = shl i64 %quant.1229, 0
%quant.1231 = or i64 0, %quant.1230
%quant.1232 = lshr i64 %quant.1227, 8
%quant.1233 = and i64 %quant.1232, 255
%quant.1234 = shl i64 %quant.1233, 8
%quant.1235 = or i64 %quant.1231, %quant.1234
%quant.1236 = lshr i64 %quant.1227, 16
%quant.1237 = and i64 %quant.1236, 255
%quant.1238 = shl i64 %quant.1237, 16
%quant.1239 = or i64 %quant.1235, %quant.1238
%quant.1240 = lshr i64 %quant.1227, 24
%quant.1241 = and i64 %quant.1240, 255
%quant.1242 = shl i64 %quant.1241, 24
%quant.1243 = or i64 %quant.1239, %quant.1242
%quant.1244 = trunc i64 %quant.1243 to i32
%quant.1245 = bitcast i32 %quant.1244 to float
%quant.1246 = call float @recipe.state.from.f32(float %quant.1245)
%quant.1247 = call float @recipe.model.from.state(float %quant.1246)
%quant.1248 = call float @recipe.decode(float %quant.1247)
%quant.1249 = mul i32 %stride, 29
%quant.1250 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1249
%quant.1251 = load float, ptr addrspace(3) %quant.1250
%quant.1252 = call float @recipe.decode(float %quant.1251)
%quant.1253 = call float @recipe.state.madd(float %quant.1211, float %quant.1248, float %quant.1252)
%quant.1254 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1249
%quant.1255 = load float, ptr addrspace(3) %quant.1254
%quant.1256 = call float @recipe.decode(float %quant.1255)
%quant.1257 = call float @recipe.state.madd(float %quant.1215, float %quant.1248, float %quant.1256)
%quant.1258 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1249
%quant.1259 = load float, ptr addrspace(3) %quant.1258
%quant.1260 = call float @recipe.decode(float %quant.1259)
%quant.1261 = call float @recipe.state.madd(float %quant.1219, float %quant.1248, float %quant.1260)
%quant.1262 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1249
%quant.1263 = load float, ptr addrspace(3) %quant.1262
%quant.1264 = call float @recipe.decode(float %quant.1263)
%quant.1265 = call float @recipe.state.madd(float %quant.1223, float %quant.1248, float %quant.1264)
%quant.1266 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 120
%quant.1267 = getelementptr inbounds i8, ptr addrspace(1) %quant.1266, i64 0
%quant.1268 = load i32, ptr addrspace(1) %quant.1267, align 4, !invariant.load !{}
%quant.1269 = zext i32 %quant.1268 to i64
%quant.1270 = lshr i64 %quant.1269, 0
%quant.1271 = and i64 %quant.1270, 255
%quant.1272 = shl i64 %quant.1271, 0
%quant.1273 = or i64 0, %quant.1272
%quant.1274 = lshr i64 %quant.1269, 8
%quant.1275 = and i64 %quant.1274, 255
%quant.1276 = shl i64 %quant.1275, 8
%quant.1277 = or i64 %quant.1273, %quant.1276
%quant.1278 = lshr i64 %quant.1269, 16
%quant.1279 = and i64 %quant.1278, 255
%quant.1280 = shl i64 %quant.1279, 16
%quant.1281 = or i64 %quant.1277, %quant.1280
%quant.1282 = lshr i64 %quant.1269, 24
%quant.1283 = and i64 %quant.1282, 255
%quant.1284 = shl i64 %quant.1283, 24
%quant.1285 = or i64 %quant.1281, %quant.1284
%quant.1286 = trunc i64 %quant.1285 to i32
%quant.1287 = bitcast i32 %quant.1286 to float
%quant.1288 = call float @recipe.state.from.f32(float %quant.1287)
%quant.1289 = call float @recipe.model.from.state(float %quant.1288)
%quant.1290 = call float @recipe.decode(float %quant.1289)
%quant.1291 = mul i32 %stride, 30
%quant.1292 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1291
%quant.1293 = load float, ptr addrspace(3) %quant.1292
%quant.1294 = call float @recipe.decode(float %quant.1293)
%quant.1295 = call float @recipe.state.madd(float %quant.1253, float %quant.1290, float %quant.1294)
%quant.1296 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1291
%quant.1297 = load float, ptr addrspace(3) %quant.1296
%quant.1298 = call float @recipe.decode(float %quant.1297)
%quant.1299 = call float @recipe.state.madd(float %quant.1257, float %quant.1290, float %quant.1298)
%quant.1300 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1291
%quant.1301 = load float, ptr addrspace(3) %quant.1300
%quant.1302 = call float @recipe.decode(float %quant.1301)
%quant.1303 = call float @recipe.state.madd(float %quant.1261, float %quant.1290, float %quant.1302)
%quant.1304 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1291
%quant.1305 = load float, ptr addrspace(3) %quant.1304
%quant.1306 = call float @recipe.decode(float %quant.1305)
%quant.1307 = call float @recipe.state.madd(float %quant.1265, float %quant.1290, float %quant.1306)
%quant.1308 = getelementptr inbounds i8, ptr addrspace(1) %run.base, i64 124
%quant.1309 = getelementptr inbounds i8, ptr addrspace(1) %quant.1308, i64 0
%quant.1310 = load i32, ptr addrspace(1) %quant.1309, align 4, !invariant.load !{}
%quant.1311 = zext i32 %quant.1310 to i64
%quant.1312 = lshr i64 %quant.1311, 0
%quant.1313 = and i64 %quant.1312, 255
%quant.1314 = shl i64 %quant.1313, 0
%quant.1315 = or i64 0, %quant.1314
%quant.1316 = lshr i64 %quant.1311, 8
%quant.1317 = and i64 %quant.1316, 255
%quant.1318 = shl i64 %quant.1317, 8
%quant.1319 = or i64 %quant.1315, %quant.1318
%quant.1320 = lshr i64 %quant.1311, 16
%quant.1321 = and i64 %quant.1320, 255
%quant.1322 = shl i64 %quant.1321, 16
%quant.1323 = or i64 %quant.1319, %quant.1322
%quant.1324 = lshr i64 %quant.1311, 24
%quant.1325 = and i64 %quant.1324, 255
%quant.1326 = shl i64 %quant.1325, 24
%quant.1327 = or i64 %quant.1323, %quant.1326
%quant.1328 = trunc i64 %quant.1327 to i32
%quant.1329 = bitcast i32 %quant.1328 to float
%quant.1330 = call float @recipe.state.from.f32(float %quant.1329)
%quant.1331 = call float @recipe.model.from.state(float %quant.1330)
%quant.1332 = call float @recipe.decode(float %quant.1331)
%quant.1333 = mul i32 %stride, 31
%quant.1334 = getelementptr float, ptr addrspace(3) %x, i32 %quant.1333
%quant.1335 = load float, ptr addrspace(3) %quant.1334
%quant.1336 = call float @recipe.decode(float %quant.1335)
%quant.1337 = call float @recipe.state.madd(float %quant.1295, float %quant.1332, float %quant.1336)
%quant.1338 = getelementptr float, ptr addrspace(3) %quant.2, i32 %quant.1333
%quant.1339 = load float, ptr addrspace(3) %quant.1338
%quant.1340 = call float @recipe.decode(float %quant.1339)
%quant.1341 = call float @recipe.state.madd(float %quant.1299, float %quant.1332, float %quant.1340)
%quant.1342 = getelementptr float, ptr addrspace(3) %quant.4, i32 %quant.1333
%quant.1343 = load float, ptr addrspace(3) %quant.1342
%quant.1344 = call float @recipe.decode(float %quant.1343)
%quant.1345 = call float @recipe.state.madd(float %quant.1303, float %quant.1332, float %quant.1344)
%quant.1346 = getelementptr float, ptr addrspace(3) %quant.6, i32 %quant.1333
%quant.1347 = load float, ptr addrspace(3) %quant.1346
%quant.1348 = call float @recipe.decode(float %quant.1347)
%quant.1349 = call float @recipe.state.madd(float %quant.1307, float %quant.1332, float %quant.1348)
%quant.1350 = insertelement <4 x float> poison, float %quant.1337, i32 0
%quant.1351 = insertelement <4 x float> %quant.1350, float %quant.1341, i32 1
%quant.1352 = insertelement <4 x float> %quant.1351, float %quant.1345, i32 2
%quant.1353 = insertelement <4 x float> %quant.1352, float %quant.1349, i32 3
ret <4 x float> %quant.1353
}
define internal float @recipe.model.dot.run(ptr addrspace(1) %matrix, i64 %row, i64 %k, i32 %node, ptr addrspace(3) %x, i32 %stride, i64 %length) #1 {
entry:
switch i32 %node, label %absent [
i32 1, label %f32
]
f32:
%f32.sum = call float @recipe_model_run_f32(ptr addrspace(1) %matrix, i64 %row, i64 %k, ptr addrspace(3) %x, i32 %stride, i64 %length)
ret float %f32.sum
absent:
unreachable
}







define internal i32 @recipe.tile.bytes() #1 {
entry:
ret i32 21664
}






declare void @llvm.assume(i1)
attributes #4 = { nounwind "nvvm.maxnreg"="128" }
define internal void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.span, i32 %n0.begin, i32 %n1.begin, i32 %n1.span, i32 %n2.span, i32 %n2.begin) #3 {
entry:
%n0.value = getelementptr i8, ptr addrspace(1) %values, i64 0
%n0.context = getelementptr i8, ptr addrspace(1) %values, i64 34816
%n0.weights = getelementptr i8, ptr addrspace(1) %weights, i64 0
%clk.n0.zero = icmp eq i32 %tid, 0
%clk.n0.value = call i64 @recipe.clock()
%clk.n0.slot = select i1 %clk.n0.zero, i64 18552, i64 18576
%clk.n0.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n0.slot
store i64 %clk.n0.value, ptr addrspace(1) %clk.n0.ptr, align 8
%n0.split = getelementptr i8, ptr addrspace(1) %contexts, i64 19120
br label %n0.p0.pre
n0.p0.pre:
%n0.p0.tiling = icmp uge i32 %n0.span, 2
br i1 %n0.p0.tiling, label %n0.p0.tile, label %n0.p0.untiled
n0.p0.tile:
%n0.p0.tiled.count = call i32 @packed_lanes4_body.f32( ptr addrspace(1) %samples, ptr addrspace(1) %n0.weights, ptr addrspace(1) %n0.value, i32 256, i32 256, i32 34, i32 34, i32 %n0.begin, i32 %n0.span, i1 false, i1 false, i32 %threads, i64 0, i32 0, i32 1, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0 )
br label %n0.p0.untiled
n0.p0.untiled:
%n0.p0.tiled = phi i32 [ 0, %n0.p0.pre ], [ %n0.p0.tiled.count, %n0.p0.tile ]
%n0.p0.rest.begin = add i32 %n0.begin, %n0.p0.tiled
%n0.p0.rest.span = sub i32 %n0.span, %n0.p0.tiled
%n0.p0.laned = call i32 @packed_lanes_body.f32( ptr addrspace(1) %samples, ptr addrspace(1) %n0.weights, ptr addrspace(1) %n0.value, ptr addrspace(1) %samples, i32 256, i32 256, i32 34, i32 34, i32 %n0.p0.rest.begin, i32 %n0.p0.rest.span, i1 false, i1 false, i32 %threads, i64 0, i32 0, i32 1, i32 0, i32 0, i32 0, i32 0, ptr addrspace(1) %n0.split, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0 )
%n0.p0.last.begin = add i32 %n0.p0.rest.begin, %n0.p0.laned
%n0.p0.last.span = sub i32 %n0.p0.rest.span, %n0.p0.laned
%n0.p0.rows.some = icmp ne i32 %n0.p0.last.span, 0
br i1 %n0.p0.rows.some, label %n0.p0.rows, label %n0.p0.rows.done
n0.p0.rows:
call void @packed_rows_body( ptr addrspace(1) %samples, ptr addrspace(1) %n0.weights, ptr addrspace(1) %n0.value, ptr addrspace(1) %samples, i32 256, i32 256, i32 34, i32 34, i32 %n0.p0.last.begin, i32 %n0.p0.last.span, i1 false, i1 false, i32 %threads, i64 0, i32 0, i32 1, i32 0, i32 0, i32 0, i32 0, ptr addrspace(1) %n0.split, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0 )
br label %n0.p0.rows.done
n0.p0.rows.done:
call void @grid_barrier(i32 %threads)
%n1.source = getelementptr i8, ptr addrspace(1) %values, i64 0
%n1.value = getelementptr i8, ptr addrspace(1) %values, i64 34824
%n1.context = getelementptr i8, ptr addrspace(1) %values, i64 69640
%n1.weights = getelementptr i8, ptr addrspace(1) %weights, i64 262144
%clk.n1.zero = icmp eq i32 %tid, 0
%clk.n1.value = call i64 @recipe.clock()
%clk.n1.slot = select i1 %clk.n1.zero, i64 18560, i64 18576
%clk.n1.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n1.slot
store i64 %clk.n1.value, ptr addrspace(1) %clk.n1.ptr, align 8
%n1.rope.at.channels = zext i32 256 to i64
%n1.rope.at.length = zext i32 34 to i64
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
%n1.rope.at.row.base = mul i64 %n1.rope.at.row, 8704
%n1.rope.at.channel.base = mul i64 %n1.rope.at.channel, %n1.rope.at.length
%n1.rope.at.local = add i64 %n1.rope.at.channel.base, %n1.rope.at.position
%n1.rope.at.p = add i64 %n1.rope.at.row.base, %n1.rope.at.local
%n1.rope.at.p.i32 = trunc i64 %n1.rope.at.p to i32
call void @rope_body( ptr addrspace(1) %n1.source, ptr addrspace(1) %n1.weights, ptr addrspace(1) %n1.value, i64 %n1.rope.at.p, i32 256, i32 34, i32 32, i32 16, i32 192, float 0x3FC6C310E0000000, float 0x3FF0000000000000, float 0x3FF0000000000000, float 0x3FF0000000000000, float 0x0000000000000000, float 0x3FF0000000000000, i1 false, i1 false, i1 false, i32 0 )
br label %n1.rope.step
n1.rope.step:
%n1.rope.at.next = add i64 %n1.rope.at.q, %n1.rope.at.threads
br label %n1.rope.loop
n1.rope.done:
call void @grid_barrier(i32 %threads)
%n2.source = getelementptr i8, ptr addrspace(1) %values, i64 34824
%n2.attention.keys = getelementptr i8, ptr addrspace(1) %contexts, i64 1088
%n2.value = getelementptr i8, ptr addrspace(1) %values, i64 69648
%n2.context = getelementptr i8, ptr addrspace(1) %contexts, i64 0
%n2.weights = getelementptr i8, ptr addrspace(1) %weights, i64 262144
%clk.n2.zero = icmp eq i32 %tid, 0
%clk.n2.value = call i64 @recipe.clock()
%clk.n2.slot = select i1 %clk.n2.zero, i64 18568, i64 18576
%clk.n2.ptr = getelementptr i8, ptr addrspace(1) %contexts, i64 %clk.n2.slot
store i64 %clk.n2.value, ptr addrspace(1) %clk.n2.ptr, align 8
%n2.attention.single = icmp eq i32 %n2.span, 1
%n2.attention.fast = and i1 %n2.attention.single, true
%n2.attention.step.block = add i32 0, 0
%n2.attention.step.one = icmp eq i32 %n2.span, 1
%n2.attention.step.m = select i1 %n2.attention.step.one, i32 1, i32 24
%n2.attention.step.n = select i1 %n2.attention.step.one, i32 34, i32 34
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
call void @attention_forward_step_body( ptr addrspace(1) %n2.source, ptr addrspace(1) %n2.value, ptr addrspace(1) %n2.context, ptr addrspace(1) %n2.attention.keys, i32 4352, i32 4, i32 128, i32 %n2.attention.step.position, i32 2, i32 %threads, i32 34, i32 0, i32 %n2.attention.step.block, i32 0 )
call void @grid_barrier(i32 %threads)
%n2.attention.step.next = add i32 %n2.attention.step.position, 1
br label %n2.attention.step.loop
n2.attention.step.generic:
call void @attention_forward_body( ptr addrspace(1) %n2.source, ptr addrspace(1) %n2.weights, ptr addrspace(1) %n2.value, ptr addrspace(1) %n2.context, ptr addrspace(1) %n2.attention.keys, i1 1, i32 %rows, i32 4352, i32 4, i32 128, i32 %n2.begin, i32 %n2.span, i32 %n2.attention.step.m, i32 %n2.attention.step.n, i32 32, i32 %threads, i32 2, i32 2, i32 0, i32 0, i32 0, float 0x3EB0C6F7A0000000, i32 4, i32 0, i1 false, float 0x3FF0000000000000, i1 false, i32 34, i32 0 )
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
%timing.inference.start.base = getelementptr i8, ptr addrspace(1) %contexts, i64 18536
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
call void @recipe_model_block0(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.span, i32 %n0.begin, i32 %n1.begin, i32 %n1.span, i32 %n2.span, i32 %n2.begin)
%lc.values = getelementptr i8, ptr addrspace(1) %values, i64 69648
%lc.column = getelementptr i8, ptr addrspace(1) %contexts, i64 18608
%lc.position = sub i32 %n2.end, 1
%lc.position.wide = zext i32 %lc.position to i64
br label %lc.entry
lc.entry:
br label %lc.loop
lc.loop:
%lc.c = phi i32 [ %tid, %lc.entry ], [ %lc.c.next, %lc.step ]
%lc.more = icmp ult i32 %lc.c, 128
br i1 %lc.more, label %lc.step, label %lc.done
lc.step:
%lc.c.wide = zext i32 %lc.c to i64
%lc.row = mul i64 %lc.c.wide, 34
%lc.index = add i64 %lc.row, %lc.position.wide
%lc.from = getelementptr inbounds float, ptr addrspace(1) %lc.values, i64 %lc.index
%lc.value = load float, ptr addrspace(1) %lc.from
%lc.to = getelementptr inbounds float, ptr addrspace(1) %lc.column, i64 %lc.c.wide
store float %lc.value, ptr addrspace(1) %lc.to
%lc.c.next = add i32 %lc.c, %threads
br label %lc.loop
lc.done:
%timing.inference.end.clock = call i64 @recipe.clock()
%timing.inference.end.base = getelementptr i8, ptr addrspace(1) %contexts, i64 18544
%timing.inference.end.prior = atomicrmw umax ptr addrspace(1) %timing.inference.end.base, i64 %timing.inference.end.clock monotonic
ret void
}
define protected ptx_kernel void @recipe_model_step(ptr addrspace(1) %samples, ptr addrspace(1) %weights, ptr addrspace(1) %values, ptr addrspace(1) %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %training) #4 {
entry:
%step.valid = icmp ult i32 %begin, 34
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

define internal i32 @packed_lanes_body.f32(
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
%su.run = call float @recipe_model_run_f32(ptr addrspace(1) %weights, i64 %split.row.wide, i64 %su.k, ptr addrspace(3) %su.x, i32 1, i64 %terms.wide)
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
%run = call float @recipe_model_run_f32(ptr addrspace(1) %weights, i64 %run.row, i64 %run.k, ptr addrspace(3) %x, i32 1, i64 %run.length)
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

define internal i32 @packed_lanes4_body.f32(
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
%runs = call <4 x float> @recipe_model_run4_f32(ptr addrspace(1) %weights, i64 %row.wide, i64 %run.k, ptr addrspace(3) %x, i32 1, i32 %chunk.span, i64 %terms.wide)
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
