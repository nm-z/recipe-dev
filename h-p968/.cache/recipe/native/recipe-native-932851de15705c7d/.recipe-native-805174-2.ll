target triple = "x86_64-unknown-linux-gnu"
; NUMERIC BEGIN
declare float @llvm.sqrt.f32(float) declare float @llvm.fabs.f32(float) declare float @llvm.floor.f32(float) declare float @llvm.roundeven.f32(float)
define internal float @recipe.decode(float %value) #1 { entry: ret float %value  }
define internal float @recipe.encode(float %value) #1 { entry: ret float %value  }


declare float @llvm.fma.f32(float, float, float)
declare double @llvm.floor.f64(double) declare double @llvm.fabs.f64(double) declare double @llvm.fma.f64(double, double, double)

















define internal float @recipe.add(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %wide = fadd float %left.wide, %right.wide %result = call float @recipe.encode(float %wide) ret float %result }




declare <8 x float> @llvm.fma.v8f32(<8 x float>, <8 x float>, <8 x float>)




define internal i1 @recipe.ogt(float %left, float %right) #1 { entry: %left.wide = call float @recipe.decode(float %left) %right.wide = call float @recipe.decode(float %right) %result = fcmp ogt float %left.wide, %right.wide ret i1 %result }
























define internal float @recipe.state.add(float %left, float %right) #1 { entry: %result = fadd float %left, %right ret float %result }
define internal float @recipe.state.sub(float %left, float %right) #1 { entry: %result = fsub float %left, %right ret float %result }
define internal float @recipe.state.mul(float %left, float %right) #1 { entry: %result = fmul float %left, %right ret float %result }
define internal float @recipe.state.div(float %left, float %right) #1 { entry: %result = fdiv float %left, %right ret float %result }
define internal float @recipe.state.madd(float %sum, float %left, float %right) #1 { entry: %result = call float @llvm.fma.f32(float %left, float %right, float %sum) ret float %result }
define internal <8 x float> @recipe.state.madd.vector(<8 x float> %sum, <8 x float> %left, <8 x float> %right) #1 {
entry:
%result = call <8 x float> @llvm.fma.v8f32(<8 x float> %left, <8 x float> %right, <8 x float> %sum)
ret <8 x float> %result
}
define internal float @recipe.state.neg(float %value) #1 { entry: %result = fneg float %value ret float %result }
define internal i1 @recipe.state.oeq(float %left, float %right) #1 { entry: %result = fcmp oeq float %left, %right ret i1 %result }

define internal i1 @recipe.state.ogt(float %left, float %right) #1 { entry: %result = fcmp ogt float %left, %right ret i1 %result }

define internal i1 @recipe.state.olt(float %left, float %right) #1 { entry: %result = fcmp olt float %left, %right ret i1 %result }


define internal float @recipe.state.from.u1(i1 %value) #1 { entry: %result = uitofp i1 %value to float ret float %result }
define internal float @recipe.state.from.u32(i32 %value) #1 { entry: %result = uitofp i32 %value to float ret float %result }
define internal float @recipe.state.from.s32(i32 %value) #1 { entry: %result = sitofp i32 %value to float ret float %result }

define internal i32 @recipe.state.to.s32(float %value) #1 { entry: %result = fptosi float %value to i32 ret i32 %result }

define internal float @recipe.state.from.f16(half %value) #1 { entry: %wide = fpext half %value to float ret float %wide }
define internal half @recipe.state.to.f16(float %value) #1 { entry: %wide = fadd float %value, 0.0 %result = fptrunc float %wide to half ret half %result }

define internal float @recipe.state.abs(float %value) #1 { entry: %result = call float @llvm.fabs.f32(float %value) ret float %result }

define internal float @recipe.state.roundeven(float %value) #1 { entry: %result = call float @llvm.roundeven.f32(float %value) ret float %result }
define internal float @recipe.state.sqrt(float %value) #1 { entry: %result = call float @llvm.sqrt.f32(float %value) ret float %result }






define internal float @recipe.state.from.model(float %value) #1 { entry: %result = call float @recipe.decode(float %value) ret float %result }
define internal float @recipe.model.from.state(float %value) #1 { entry: %result = call float @recipe.encode(float %value) ret float %result }
; NUMERIC END

 
define internal i32 @recipe.wavefront.width() #1 { entry: ret i32 1 }
define internal i64 @recipe.clock() #1 { entry: %now = call i64 @recipe.cpu.clock() ret i64 %now }
define internal float @recipe.wave.partner(float %value, i32 %index) #1 { entry: ret float %value }
define internal float @recipe.wave.partner.f32(float %value, i32 %index) #1 { entry: ret float %value }
define internal float @recipe.block32.fp32(i32 %kind, ptr %weights, i64 %offset, ptr %tile, i32 %column, i32 %pitch) #1 {
check:
%valid = icmp eq i32 %kind, 4
br i1 %valid, label %entry, label %invalid
invalid:
call void @llvm.trap()
unreachable
entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.bits = load half, ptr %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%weight.codes = getelementptr i8, ptr %block, i64 2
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
%ap = getelementptr float, ptr %tile, i32 %slot
%a = load float, ptr %ap, align 4
%value = call float @recipe.decode(float %a)
%wp = getelementptr i8, ptr %weight.codes, i32 %i
%w = load i8, ptr %wp, align 1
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
define internal float @recipe.block32.i16(i32 %kind, ptr %weights, i64 %offset, ptr %activation, i32 %slice) #1 {
check:
%valid = icmp eq i32 %kind, 4
br i1 %valid, label %entry, label %invalid
invalid:
call void @llvm.trap()
unreachable
entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.bits = load half, ptr %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%s = load float, ptr %activation, align 4
%codes = getelementptr i8, ptr %activation, i64 4
%weight.codes = getelementptr i8, ptr %block, i64 2
br label %loop
loop:
%i = phi i32 [ 0, %entry ], [ %next, %step ]
%sum = phi i32 [ 0, %entry ], [ %added, %step ]
%more = icmp ult i32 %i, 32
br i1 %more, label %step, label %done
step:
%wp = getelementptr i8, ptr %weight.codes, i32 %i
%w = load i8, ptr %wp, align 1
%ap = getelementptr i16, ptr %codes, i32 %i
%a = load i16, ptr %ap, align 2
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
define internal float @recipe.q4k.exact(ptr %weights, i64 %offset, ptr %tile, i32 %column, i32 %pitch, i32 %slice) #1 {
entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.bits = load half, ptr %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%dmin.ptr = getelementptr i8, ptr %block, i64 2
%dmin.bits = load half, ptr %dmin.ptr, align 2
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
%scale.ptr = getelementptr i8, ptr %block, i64 %scale.offset
%scale.byte = load i8, ptr %scale.ptr, align 1
%other.ptr = getelementptr i8, ptr %block, i64 %other.offset
%other.byte = load i8, ptr %other.ptr, align 1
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
%minimum.high.ptr = getelementptr i8, ptr %block, i64 %minimum.high.offset
%minimum.high.byte = load i8, ptr %minimum.high.ptr, align 1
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
%xq0.ptr = getelementptr inbounds float, ptr %tile, i32 %xq0.slot
%xq0 = load <4 x float>, ptr %xq0.ptr, align 4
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
%xq1.ptr = getelementptr inbounds float, ptr %tile, i32 %xq1.slot
%xq1 = load <4 x float>, ptr %xq1.ptr, align 4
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
%xq2.ptr = getelementptr inbounds float, ptr %tile, i32 %xq2.slot
%xq2 = load <4 x float>, ptr %xq2.ptr, align 4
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
%xq3.ptr = getelementptr inbounds float, ptr %tile, i32 %xq3.slot
%xq3 = load <4 x float>, ptr %xq3.ptr, align 4
%x12.model = extractelement <4 x float> %xq3, i32 0
%x12 = call float @recipe.decode(float %x12.model)
%x13.model = extractelement <4 x float> %xq3, i32 1
%x13 = call float @recipe.decode(float %x13.model)
%x14.model = extractelement <4 x float> %xq3, i32 2
%x14 = call float @recipe.decode(float %x14.model)
%x15.model = extractelement <4 x float> %xq3, i32 3
%x15 = call float @recipe.decode(float %x15.model)
%qw.ptr = getelementptr i8, ptr %block, i64 %q4.base.half
%qw = load <4 x i32>, ptr %qw.ptr, align 16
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
define internal float @recipe.q6k.exact(ptr %weights, i64 %offset, ptr %tile, i32 %column, i32 %pitch, i32 %slice) #1 {
entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.ptr = getelementptr i8, ptr %block, i64 208
%d.bits = load half, ptr %d.ptr, align 2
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
%scale.ptr = getelementptr i8, ptr %block, i64 %scale.offset.wide
%scale.byte = load i8, ptr %scale.ptr, align 1
%scale = sext i8 %scale.byte to i32
%scale.state = call float @recipe.state.from.s32(i32 %scale)
%half.offset = mul i64 %half.wide, 16
%half.ql.base = add i64 %ql.base, %half.offset
%half.qh.base = add i64 %qh.base, %half.offset
%column.quad = mul i32 %column, 4
%xq0.row = mul i32 %pitch, 0
%xq0.slot = add i32 %xq0.row, %column.quad
%xq0.ptr = getelementptr inbounds float, ptr %tile, i32 %xq0.slot
%xq0 = load <4 x float>, ptr %xq0.ptr, align 4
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
%xq1.ptr = getelementptr inbounds float, ptr %tile, i32 %xq1.slot
%xq1 = load <4 x float>, ptr %xq1.ptr, align 4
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
%xq2.ptr = getelementptr inbounds float, ptr %tile, i32 %xq2.slot
%xq2 = load <4 x float>, ptr %xq2.ptr, align 4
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
%xq3.ptr = getelementptr inbounds float, ptr %tile, i32 %xq3.slot
%xq3 = load <4 x float>, ptr %xq3.ptr, align 4
%x12.model = extractelement <4 x float> %xq3, i32 0
%x12 = call float @recipe.decode(float %x12.model)
%x13.model = extractelement <4 x float> %xq3, i32 1
%x13 = call float @recipe.decode(float %x13.model)
%x14.model = extractelement <4 x float> %xq3, i32 2
%x14 = call float @recipe.decode(float %x14.model)
%x15.model = extractelement <4 x float> %xq3, i32 3
%x15 = call float @recipe.decode(float %x15.model)
%qlw.ptr = getelementptr i8, ptr %block, i64 %half.ql.base
%qlw.addr = ptrtoint ptr %qlw.ptr to i64
%qlw.low = and i64 %qlw.addr, 15
%qlw.line.addr = sub i64 %qlw.addr, %qlw.low
%qlw.line = inttoptr i64 %qlw.line.addr to ptr
%qlw.lo = load <4 x i32>, ptr %qlw.line, align 16
%qlw.next = getelementptr i8, ptr %qlw.line, i64 16
%qlw.hi = load <4 x i32>, ptr %qlw.next, align 16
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
%qhw.ptr = getelementptr i8, ptr %block, i64 %half.qh.base
%qhw.addr = ptrtoint ptr %qhw.ptr to i64
%qhw.low = and i64 %qhw.addr, 15
%qhw.line.addr = sub i64 %qhw.addr, %qhw.low
%qhw.line = inttoptr i64 %qhw.line.addr to ptr
%qhw.lo = load <4 x i32>, ptr %qhw.line, align 16
%qhw.next = getelementptr i8, ptr %qhw.line, i64 16
%qhw.hi = load <4 x i32>, ptr %qhw.next, align 16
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
define internal float @recipe.block32.exact(i32 %kind, ptr %weights, i64 %offset, ptr %tile, i32 %column, i32 %pitch, i32 %slice) #1 {
entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.bits = load half, ptr %block, align 2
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
%m.ptr = getelementptr i8, ptr %block, i64 2
%m.bits = load half, ptr %m.ptr, align 2
%m.loaded = call float @recipe.state.from.f16(half %m.bits)
%zero = call float @recipe.state.from.u1(i1 false)
%m = select i1 %is.q41, float %m.loaded, float %zero
%column.quad = mul i32 %column, 4
%xq0.row = mul i32 %pitch, 0
%xq0.slot = add i32 %xq0.row, %column.quad
%xq0.ptr = getelementptr inbounds float, ptr %tile, i32 %xq0.slot
%xq0 = load <4 x float>, ptr %xq0.ptr, align 4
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
%xq1.ptr = getelementptr inbounds float, ptr %tile, i32 %xq1.slot
%xq1 = load <4 x float>, ptr %xq1.ptr, align 4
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
%xq2.ptr = getelementptr inbounds float, ptr %tile, i32 %xq2.slot
%xq2 = load <4 x float>, ptr %xq2.ptr, align 4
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
%xq3.ptr = getelementptr inbounds float, ptr %tile, i32 %xq3.slot
%xq3 = load <4 x float>, ptr %xq3.ptr, align 4
%x12.model = extractelement <4 x float> %xq3, i32 0
%x12 = call float @recipe.decode(float %x12.model)
%x13.model = extractelement <4 x float> %xq3, i32 1
%x13 = call float @recipe.decode(float %x13.model)
%x14.model = extractelement <4 x float> %xq3, i32 2
%x14 = call float @recipe.decode(float %x14.model)
%x15.model = extractelement <4 x float> %xq3, i32 3
%x15 = call float @recipe.decode(float %x15.model)
%bw.ptr = getelementptr i8, ptr %block, i64 %data
%bw.addr = ptrtoint ptr %bw.ptr to i64
%bw.low = and i64 %bw.addr, 15
%bw.line.addr = sub i64 %bw.addr, %bw.low
%bw.line = inttoptr i64 %bw.line.addr to ptr
%bw.lo = load <4 x i32>, ptr %bw.line, align 16
%bw.next = getelementptr i8, ptr %bw.line, i64 16
%bw.hi = load <4 x i32>, ptr %bw.next, align 16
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

declare void @llvm.trap() @contraction_tile_f32 = internal thread_local global [65536 x float] zeroinitializer, align 16
define internal float @contraction_input(
ptr %input, i64 %row.base, i32 %position, i32 %term, i32 %span, i32 %length, i1 %conv ) #1 { entry:
%channel = udiv i32 %term, %span %window = urem i32 %term, %span
%offset = select i1 %conv, i32 %window, i32 0 %channel.wide = zext i32 %channel to i64 %length.wide = zext i32 %length to i64 %position.wide = zext i32 %position to i64 %offset.wide = zext i32 %offset to i64
%channel.base = mul i64 %channel.wide, %length.wide
%local.0 = add i64 %channel.base, %position.wide %local = add i64 %local.0, %offset.wide
%index = add i64 %row.base, %local %ptr = getelementptr inbounds float, ptr %input, i64 %index
%value = load float, ptr %ptr, align 4 ret float %value }

; The backward passes read the delta in the arithmetic type: nothing on the adjoint
; side is ever rounded to the model type. The relu gate still reads the model output.
define internal float @contraction_delta_state(ptr %delta, ptr %output, i64 %index, i1 %relu) #1 {
entry:
%delta.ptr = getelementptr inbounds float, ptr %delta, i64 %index
%delta.value = load float, ptr %delta.ptr, align 4
%zero = call float @recipe.state.from.u1(i1 false)
br i1 %relu, label %activation, label %done
activation:
%output.ptr = getelementptr inbounds float, ptr %output, i64 %index
%output.value = load float, ptr %output.ptr, align 4
%positive = call i1 @recipe.ogt(float %output.value, float 0.0)
%activated = select i1 %positive, float %delta.value, float %zero
br label %done
done:
%value = phi float [ %delta.value, %entry ], [ %activated, %activation ]
ret float %value
}
define internal <16 x float> @contraction_delta_vector16_state(ptr %delta, ptr %output, i64 %index, i1 %relu) #1 {
entry:
%delta.ptr = getelementptr inbounds float, ptr %delta, i64 %index
%delta.value = load <16 x float>, ptr %delta.ptr, align 4
%zero = call float @recipe.state.from.u1(i1 false)
br i1 %relu, label %activation, label %done
activation:
%output.ptr = getelementptr inbounds float, ptr %output, i64 %index
%output.value = load <16 x float>, ptr %output.ptr, align 4
br label %activation.loop
activation.loop:
%activation.index = phi i32 [ 0, %activation ], [ %activation.next, %activation.step ]
%activation.values = phi <16 x float> [ zeroinitializer, %activation ], [ %activation.values.next, %activation.step ]
%activation.more = icmp ult i32 %activation.index, 16
br i1 %activation.more, label %activation.step, label %done
activation.step:
%activation.output = extractelement <16 x float> %output.value, i32 %activation.index
%activation.delta = extractelement <16 x float> %delta.value, i32 %activation.index
%activation.positive = call i1 @recipe.ogt(float %activation.output, float 0.0)
%activation.value = select i1 %activation.positive, float %activation.delta, float %zero
%activation.values.next = insertelement <16 x float> %activation.values, float %activation.value, i32 %activation.index
%activation.next = add i32 %activation.index, 1
br label %activation.loop
done:
%value = phi <16 x float> [ %delta.value, %entry ], [ %activation.values, %activation.loop ]
ret <16 x float> %value
}
define internal void @reduce_rows_state(ptr %source, ptr %target, i32 %rows, i32 %columns, i32 %stride, i32 %source.offset, i32 %target.offset, i32 %threads) #1 {
entry:
%reduce.lid = add i32 0, 0
%reduce.group = call i32 @recipe.cpu.thread.id()
%reduce.block = add i32 1, 0
%reduce.group.base = mul i32 %reduce.group, %reduce.block
%tid = add i32 %reduce.group.base, %reduce.lid
br label %parameter.loop
parameter.loop:
%parameter = phi i32 [ %tid, %entry ], [ %parameter.next, %store ]
%parameter.more = icmp ult i32 %parameter, %columns
br i1 %parameter.more, label %seed.load, label %exit
seed.load:
%target.index = add i32 %target.offset, %parameter
%target.ptr = getelementptr inbounds float, ptr %target, i32 %target.index
%source.first.index = add i32 %source.offset, %parameter
%source.first.ptr = getelementptr inbounds float, ptr %source, i32 %source.first.index
%source.first = load float, ptr %source.first.ptr, align 4
br label %row.loop
row.loop:
%row = phi i32 [ 1, %seed.load ], [ %row.next, %row.step ]
%sum = phi float [ %source.first, %seed.load ], [ %sum.next, %row.step ]
%row.more = icmp ult i32 %row, %rows
br i1 %row.more, label %row.step, label %store
row.step:
%row.base = mul i32 %row, %stride
%source.local = add i32 %row.base, %parameter
%source.index = add i32 %source.offset, %source.local
%source.ptr = getelementptr inbounds float, ptr %source, i32 %source.index
%source.value = load float, ptr %source.ptr, align 4
%sum.next = call float @recipe.state.add(float %sum, float %source.value)
%row.next = add i32 %row, 1
br label %row.loop
store:
store float %sum, ptr %target.ptr, align 4
%parameter.next = add i32 %parameter, %threads
br label %parameter.loop
exit:
ret void
}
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
%ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
store float 0.0, ptr %ptr, align 4
%next = add i32 %p, %block
br label %loop
exit:
ret void
}
define internal void @contraction_zero_edges_bs(i32 %m.count, i32 %n.count, i32 %k.count, i32 %lid, i32 %block, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%state.zero = call float @recipe.state.from.u1(i1 false)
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
br label %store.a
b.step:
%b.p = sub i32 %p, %a.count
%b.k = udiv i32 %b.p, %b.missing
%b.local = urem i32 %b.p, %b.missing
%b.n = add i32 %n.count, %b.local
%b.elements = mul i32 %tile.m, %tile.k
%b.base = call i32 @contraction_state_after_model(i32 %b.elements)
%b.local.index = call i32 @contraction_vector_b_index(i32 %b.k, i32 %b.n, i32 %tile.n, i32 %tile.k)
%b.index = add i32 %b.base, %b.local.index
br label %store.b
a.k.step:
%a.k.p = sub i32 %p, %output.count
%a.k.local = udiv i32 %a.k.p, %m.count
%a.k.value = add i32 %k.count, %a.k.local
%a.k.m = urem i32 %a.k.p, %m.count
%a.k.index = call i32 @contraction_vector_a_index(i32 %a.k.value, i32 %a.k.m, i32 %tile.m, i32 %tile.k)
br label %store.a
b.k.step:
%b.k.p = sub i32 %p, %a.k.limit
%b.k.local = udiv i32 %b.k.p, %n.count
%b.k.value = add i32 %k.count, %b.k.local
%b.k.n = urem i32 %b.k.p, %n.count
%b.k.elements = mul i32 %tile.m, %tile.k
%b.k.base = call i32 @contraction_state_after_model(i32 %b.k.elements)
%b.k.local.index = call i32 @contraction_vector_b_index(i32 %b.k.value, i32 %b.k.n, i32 %tile.n, i32 %tile.k)
%b.k.index = add i32 %b.k.base, %b.k.local.index
br label %store.b
store.a:
%a.any = phi i32 [ %a.index, %a.step ], [ %a.k.index, %a.k.step ]
%a.ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %a.any
store float 0.0, ptr %a.ptr, align 4
br label %store
store.b:
%b.any = phi i32 [ %b.index, %b.step ], [ %b.k.index, %b.k.step ]
%b.ptr = getelementptr float, ptr @contraction_tile_f32, i32 %b.any
store float %state.zero, ptr %b.ptr, align 4
br label %store
store:
%next = add i32 %p, %block
br label %loop
exit:
ret void
}
define internal void @contraction_zero_edges_as(i32 %m.count, i32 %n.count, i32 %k.count, i32 %lid, i32 %block, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%state.zero = call float @recipe.state.from.u1(i1 false)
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
br label %store.a
b.step:
%b.p = sub i32 %p, %a.count
%b.k = udiv i32 %b.p, %b.missing
%b.local = urem i32 %b.p, %b.missing
%b.n = add i32 %n.count, %b.local
%b.elements = mul i32 %tile.m, %tile.k
%b.base = call i32 @contraction_model_after_state(i32 %b.elements)
%b.local.index = call i32 @contraction_vector_b_index(i32 %b.k, i32 %b.n, i32 %tile.n, i32 %tile.k)
%b.index = add i32 %b.base, %b.local.index
br label %store.b
a.k.step:
%a.k.p = sub i32 %p, %output.count
%a.k.local = udiv i32 %a.k.p, %m.count
%a.k.value = add i32 %k.count, %a.k.local
%a.k.m = urem i32 %a.k.p, %m.count
%a.k.index = call i32 @contraction_vector_a_index(i32 %a.k.value, i32 %a.k.m, i32 %tile.m, i32 %tile.k)
br label %store.a
b.k.step:
%b.k.p = sub i32 %p, %a.k.limit
%b.k.local = udiv i32 %b.k.p, %n.count
%b.k.value = add i32 %k.count, %b.k.local
%b.k.n = urem i32 %b.k.p, %n.count
%b.k.elements = mul i32 %tile.m, %tile.k
%b.k.base = call i32 @contraction_model_after_state(i32 %b.k.elements)
%b.k.local.index = call i32 @contraction_vector_b_index(i32 %b.k.value, i32 %b.k.n, i32 %tile.n, i32 %tile.k)
%b.k.index = add i32 %b.k.base, %b.k.local.index
br label %store.b
store.a:
%a.any = phi i32 [ %a.index, %a.step ], [ %a.k.index, %a.k.step ]
%a.ptr = getelementptr float, ptr @contraction_tile_f32, i32 %a.any
store float %state.zero, ptr %a.ptr, align 4
br label %store
store.b:
%b.any = phi i32 [ %b.index, %b.step ], [ %b.k.index, %b.k.step ]
%b.ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %b.any
store float 0.0, ptr %b.ptr, align 4
br label %store
store:
%next = add i32 %p, %block
br label %loop
exit:
ret void
}
define internal <8 x float> @contraction_a_fragment(i32 %k, i32 %output.m.base, i32 %tile.m, i32 %tile.k) #1 {
entry:
%index = call i32 @contraction_vector_a_index(i32 %k, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
%fragment = load <8 x float>, ptr %ptr, align 4
ret <8 x float> %fragment
}
define internal <8 x float> @contraction_b_fragment(i32 %k, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%base = mul i32 %tile.m, %tile.k
%local = call i32 @contraction_vector_b_index(i32 %k, i32 %output.n.base, i32 %tile.n, i32 %tile.k)
%index = add i32 %base, %local
%ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
%fragment = load <8 x float>, ptr %ptr, align 4
ret <8 x float> %fragment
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
%target = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
store float %value, ptr %target, align 4
%next = add i32 %element, 1
br label %loop
exit:
ret void
}
define internal void @contraction_stage_a_columns(<16 x float> %fragment, i32 %k, i32 %m, i32 %tile.m, i32 %tile.k) #1 {
entry:
br label %loop
loop:
%element = phi i32 [ 0, %entry ], [ %next, %step ]
%more = icmp ult i32 %element, 16
br i1 %more, label %step, label %exit
step:
%local.m = add i32 %m, %element
%index = call i32 @contraction_vector_a_index(i32 %k, i32 %local.m, i32 %tile.m, i32 %tile.k)
%value = extractelement <16 x float> %fragment, i32 %element
%target = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
store float %value, ptr %target, align 4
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
%target = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
store float %value, ptr %target, align 4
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
define internal i32 @contraction_state_after_model(i32 %elements) #1 {
entry:
%bytes = mul i32 %elements, 4
%pad = sub i32 4, 1
%rounded = add i32 %bytes, %pad
%base = udiv i32 %rounded, 4
ret i32 %base
}
define internal i32 @contraction_model_after_state(i32 %elements) #1 {
entry:
%bytes = mul i32 %elements, 4
%pad = sub i32 4, 1
%rounded = add i32 %bytes, %pad
%base = udiv i32 %rounded, 4
ret i32 %base
}
define internal <8 x float> @contraction_a_fragment_vector(i32 %k, i32 %output.m.base, i32 %tile.m, i32 %tile.k) #1 {
entry:
%index = call i32 @contraction_vector_a_index(i32 %k, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
%fragment = load <8 x float>, ptr %ptr, align 4
ret <8 x float> %fragment
}
define internal <8 x float> @contraction_a_fragment_state(i32 %k, i32 %output.m.base, i32 %tile.m, i32 %tile.k) #1 {
entry:
%index = call i32 @contraction_vector_a_index(i32 %k, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%ptr = getelementptr float, ptr @contraction_tile_f32, i32 %index
%fragment = load <8 x float>, ptr %ptr, align 4
ret <8 x float> %fragment
}
define internal <8 x float> @contraction_b_fragment_state(i32 %k, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%a.elements = mul i32 %tile.m, %tile.k
%base = call i32 @contraction_state_after_model(i32 %a.elements)
%local = call i32 @contraction_vector_b_index(i32 %k, i32 %output.n.base, i32 %tile.n, i32 %tile.k)
%index = add i32 %base, %local
%ptr = getelementptr float, ptr @contraction_tile_f32, i32 %index
%fragment = load <8 x float>, ptr %ptr, align 4
ret <8 x float> %fragment
}
define internal <8 x float> @contraction_b_fragment_after_state(i32 %k, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%a.elements = mul i32 %tile.m, %tile.k
%base = call i32 @contraction_model_after_state(i32 %a.elements)
%local = call i32 @contraction_vector_b_index(i32 %k, i32 %output.n.base, i32 %tile.n, i32 %tile.k)
%index = add i32 %base, %local
%ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
%fragment = load <8 x float>, ptr %ptr, align 4
ret <8 x float> %fragment
}
define internal void @contraction_stage_b_fragment_state(<16 x float> %fragment, i32 %k, i32 %n, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%a.elements = mul i32 %tile.m, %tile.k
%base = call i32 @contraction_state_after_model(i32 %a.elements)
br label %loop
loop:
%element = phi i32 [ 0, %entry ], [ %next, %step ]
%more = icmp ult i32 %element, 16
br i1 %more, label %step, label %exit
step:
%local.n = add i32 %n, %element
%local = call i32 @contraction_vector_b_index(i32 %k, i32 %local.n, i32 %tile.n, i32 %tile.k)
%index = add i32 %base, %local
%value = extractelement <16 x float> %fragment, i32 %element
%target = getelementptr float, ptr @contraction_tile_f32, i32 %index
store float %value, ptr %target, align 4
%next = add i32 %element, 1
br label %loop
exit:
ret void
}
define internal void @contraction_stage_b_fragment_after_state(<16 x float> %fragment, i32 %k, i32 %n, i32 %tile.m, i32 %tile.n, i32 %tile.k) #1 {
entry:
%a.elements = mul i32 %tile.m, %tile.k
%base = call i32 @contraction_model_after_state(i32 %a.elements)
br label %loop
loop:
%element = phi i32 [ 0, %entry ], [ %next, %step ]
%more = icmp ult i32 %element, 16
br i1 %more, label %step, label %exit
step:
%local.n = add i32 %n, %element
%local = call i32 @contraction_vector_b_index(i32 %k, i32 %local.n, i32 %tile.n, i32 %tile.k)
%index = add i32 %base, %local
%value = extractelement <16 x float> %fragment, i32 %element
%target = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %index
store float %value, ptr %target, align 4
%next = add i32 %element, 1
br label %loop
exit:
ret void
}
define internal void @contraction_stage_delta_a_fragment_state(<16 x float> %delta, <16 x float> %output, i1 %relu, i32 %k, i32 %m, i32 %tile.m, i32 %tile.k) #1 {
entry:
%zero = call float @recipe.state.from.u1(i1 false)
br label %loop
loop:
%element = phi i32 [ 0, %entry ], [ %next, %step ]
%more = icmp ult i32 %element, 16
br i1 %more, label %step, label %exit
step:
%delta.value = extractelement <16 x float> %delta, i32 %element
%output.value = extractelement <16 x float> %output, i32 %element
%positive = call i1 @recipe.ogt(float %output.value, float 0.0)
%active = select i1 %positive, float %delta.value, float %zero
%value = select i1 %relu, float %active, float %delta.value
%local.k = add i32 %k, %element
%index = call i32 @contraction_vector_a_index(i32 %local.k, i32 %m, i32 %tile.m, i32 %tile.k)
%target = getelementptr float, ptr @contraction_tile_f32, i32 %index
store float %value, ptr %target, align 4
%next = add i32 %element, 1
br label %loop
exit:
ret void
}
define internal i32 @contraction_output_lanes(i32 %m.lanes, i32 %n.lanes, i32 %block) #1 {
entry:
%lanes = mul i32 %m.lanes, %n.lanes
ret i32 %lanes
}
define internal i32 @contraction_vector_output_m(i32 %lid, i32 %register, i32 %m.lanes) #1 {
entry:
%lane = urem i32 %lid, %m.lanes
%base = mul i32 %lane, 8
%local = urem i32 %register, 8
%m = add i32 %base, %local
ret i32 %m
}
define internal i32 @contraction_vector_output_n(i32 %lid, i32 %register, i32 %m.lanes) #1 {
entry:
%lane = udiv i32 %lid, %m.lanes
%base = mul i32 %lane, 8
%local = udiv i32 %register, 8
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
%chunk.sums = alloca [64 x float], align 4
%state.zero = call float @recipe.state.from.u1(i1 false)
%chunks.adjusted = add i32 %k.count, 64
%chunks.numerator = sub i32 %chunks.adjusted, 1
%chunks = udiv i32 %chunks.numerator, 64
%single.sum.slot = icmp eq i32 64, 64
%publish.lane.width = mul i32 %output.lanes, 64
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
%local.sums.initial = load <64 x float>, ptr %sums, align 4
%local.a.initial = call <8 x float> @contraction_a_fragment(i32 0, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%local.b.initial = call <8 x float> @contraction_b_fragment(i32 0, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %local.k.loop
local.k.loop:
%local.k = phi i32 [ 0, %local.k.begin ], [ %local.k.next, %local.product.done ]
%local.sums = phi <64 x float> [ %local.sums.initial, %local.k.begin ], [ %local.sums.current, %local.product.done ]
%local.a.fragment = phi <8 x float> [ %local.a.initial, %local.k.begin ], [ %local.a.next, %local.product.done ]
%local.b.fragment = phi <8 x float> [ %local.b.initial, %local.k.begin ], [ %local.b.next, %local.product.done ]
%local.k.next = add i32 %local.k, 1
%local.k.more = icmp ult i32 %local.k.next, %k.count
%local.k.prefetch = select i1 %local.k.more, i32 %local.k.next, i32 %local.k
%local.a.next = call <8 x float> @contraction_a_fragment(i32 %local.k.prefetch, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%local.b.next = call <8 x float> @contraction_b_fragment(i32 %local.k.prefetch, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
%local.a.wide = call <8 x float> @contraction_widen_m(<8 x float> %local.a.fragment)
br label %local.product.loop
local.product.loop:
%local.product = phi i32 [ 0, %local.k.loop ], [ %local.product.next, %local.product.step ]
%local.sums.current = phi <64 x float> [ %local.sums, %local.k.loop ], [ %local.candidate, %local.product.step ]
%local.product.more = icmp ult i32 %local.product, 64
br i1 %local.product.more, label %local.product.step, label %local.product.done
local.product.step:
%local.a.index = urem i32 %local.product, 8
%local.b.index = udiv i32 %local.product, 8
%local.a = extractelement <8 x float> %local.a.wide, i32 %local.a.index
%local.b = extractelement <8 x float> %local.b.fragment, i32 %local.b.index
%local.b.wide = call float @recipe.decode(float %local.b)
%local.sum = extractelement <64 x float> %local.sums.current, i32 %local.product
%local.value = call float @recipe.state.madd(float %local.sum, float %local.a, float %local.b.wide)
%local.candidate = insertelement <64 x float> %local.sums.current, float %local.value, i32 %local.product
%local.product.next = add i32 %local.product, 1
br label %local.product.loop, !llvm.loop !0
local.product.done:
br i1 %local.k.more, label %local.k.loop, label %local.store
local.store:
store <64 x float> %local.sums.current, ptr %sums, align 4
br label %exit
shared.chunk.loop:
%chunk = phi i32 [ %chunk.first, %entry ], [ %chunk.next, %chunk.finish ]
%slot = phi i32 [ 0, %entry ], [ %slot.next, %chunk.finish ]
%sum.slot = select i1 %single.sum.slot, i32 0, i32 %slot
%chunk.more = icmp ult i32 %chunk, %chunks
br i1 %chunk.more, label %chunk.zero.loop, label %chunk.done
chunk.zero.loop:
%zero.r = phi i32 [ 0, %shared.chunk.loop ], [ %zero.next, %chunk.zero.step ]
%zero.more = icmp ult i32 %zero.r, 64
br i1 %zero.more, label %chunk.zero.step, label %k.begin
chunk.zero.step:
%zero.base = mul i32 %sum.slot, 64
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
%slot.sum.base = mul i32 %sum.slot, 64
%a.initial = call <8 x float> @contraction_a_fragment(i32 %k.first, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%b.initial = call <8 x float> @contraction_b_fragment(i32 %k.first, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %k.loop
k.loop:
%k = phi i32 [ %k.first, %k.begin ], [ %k.next, %register.done ]
%a.fragment = phi <8 x float> [ %a.initial, %k.begin ], [ %a.next, %register.done ]
%b.fragment = phi <8 x float> [ %b.initial, %k.begin ], [ %b.next, %register.done ]
%k.next = add i32 %k, 1
%k.more = icmp ult i32 %k.next, %k.limit
%k.prefetch = select i1 %k.more, i32 %k.next, i32 %k
%a.next = call <8 x float> @contraction_a_fragment(i32 %k.prefetch, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%b.next = call <8 x float> @contraction_b_fragment(i32 %k.prefetch, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
%a.wide = call <8 x float> @contraction_widen_m(<8 x float> %a.fragment)
br label %register.loop
register.loop:
%register.n = phi i32 [ 0, %k.loop ], [ %register.n.next, %register.next ]
%register.more = icmp ult i32 %register.n, 8
br i1 %register.more, label %register.step, label %register.done
register.step:
%output.n.raw = add i32 %output.n.base, %register.n
%output.n.valid = icmp ult i32 %output.n.raw, %n.count
%b = extractelement <8 x float> %b.fragment, i32 %register.n
%b.wide = call float @recipe.decode(float %b)
%b.seed = insertelement <8 x float> poison, float %b.wide, i32 0
%b.vector = shufflevector <8 x float> %b.seed, <8 x float> poison, <8 x i32> zeroinitializer
%register.base = mul i32 %register.n, 8
%sum.index = add i32 %slot.sum.base, %register.base
%sum.ptr = getelementptr float, ptr %chunk.sums, i32 %sum.index
%sum = load <8 x float>, ptr %sum.ptr, align 4
%candidate = call <8 x float> @recipe.state.madd.vector(<8 x float> %sum, <8 x float> %a.wide, <8 x float> %b.vector)
store <8 x float> %candidate, ptr %sum.ptr, align 4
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

br label %publish.loop
publish.loop:
%publish.chunk = phi i32 [ %chunk.first, %chunk.done ], [ %publish.chunk.next, %publish.finish ]
%publish.slot = phi i32 [ 0, %chunk.done ], [ %publish.slot.next, %publish.finish ]
%publish.sum.slot = select i1 %single.sum.slot, i32 0, i32 %publish.slot
%publish.more = icmp ult i32 %publish.chunk, %chunks
br i1 %publish.more, label %publish.sum.loop, label %publish.done
publish.sum.loop:
%publish.r = phi i32 [ 0, %publish.loop ], [ %publish.r.next, %publish.sum.step ]
%publish.r.more = icmp ult i32 %publish.r, 64
br i1 %publish.r.more, label %publish.sum.step, label %publish.finish
publish.sum.step:
%publish.source.base = mul i32 %publish.sum.slot, 64
%publish.source.index = add i32 %publish.source.base, %publish.r
%publish.source = getelementptr float, ptr %chunk.sums, i32 %publish.source.index
%publish.value = load float, ptr %publish.source, align 4
%publish.row = mul i32 %publish.chunk, %output.lanes
%publish.column = add i32 %publish.row, %output.lane
%publish.target.base = mul i32 %publish.column, 64
%publish.target.index = add i32 %publish.target.base, %publish.r
%publish.target = getelementptr float, ptr @contraction_tile_f32, i32 %publish.target.index
store float %publish.value, ptr %publish.target, align 4
%publish.r.next = add i32 %publish.r, 1
br label %publish.sum.loop
publish.finish:
%publish.chunk.next = add i32 %publish.chunk, %k.lanes
%publish.slot.next = add i32 %publish.slot, 1
br label %publish.loop
publish.done:

%owner = icmp eq i32 %lane.k, 0
%fold.active = and i1 %lane.active, %owner
br i1 %fold.active, label %fold.loop, label %exit
fold.loop:
%fold.chunk = phi i32 [ 0, %publish.done ], [ %fold.chunk.next, %fold.finish ]
%fold.more = icmp ult i32 %fold.chunk, %chunks
br i1 %fold.more, label %fold.sum.loop, label %exit
fold.sum.loop:
%fold.r = phi i32 [ 0, %fold.loop ], [ %fold.r.next, %fold.sum.step ]
%fold.r.more = icmp ult i32 %fold.r, 64
br i1 %fold.r.more, label %fold.sum.step, label %fold.finish
fold.sum.step:
%fold.row = mul i32 %fold.chunk, %output.lanes
%fold.column = add i32 %fold.row, %output.lane
%fold.source.base = mul i32 %fold.column, 64
%fold.source.index = add i32 %fold.source.base, %fold.r
%fold.source = getelementptr float, ptr @contraction_tile_f32, i32 %fold.source.index
%fold.value = load float, ptr %fold.source, align 4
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
define internal void @contraction_vector_accumulate_bs(
ptr %sums, i1 %lane.active, i1 %lane.store, i32 %lid,
i32 %lane.k, i32 %k.lanes, i32 %output.lane, i32 %output.lanes,
i32 %output.m.base, i32 %output.n.base, i32 %m.count, i32 %n.count,
i32 %k.count, i32 %tile.m, i32 %tile.n, i32 %tile.k ) #1 {
entry:
%chunk.sums = alloca [64 x float], align 4
%state.zero = call float @recipe.state.from.u1(i1 false)
%chunks.adjusted = add i32 %k.count, 64
%chunks.numerator = sub i32 %chunks.adjusted, 1
%chunks = udiv i32 %chunks.numerator, 64
%single.sum.slot = icmp eq i32 64, 64
%publish.lane.width = mul i32 %output.lanes, 64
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
%local.sums.initial = load <64 x float>, ptr %sums, align 4
%local.a.initial = call <8 x float> @contraction_a_fragment_vector(i32 0, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%local.b.initial = call <8 x float> @contraction_b_fragment_state(i32 0, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %local.k.loop
local.k.loop:
%local.k = phi i32 [ 0, %local.k.begin ], [ %local.k.next, %local.product.done ]
%local.sums = phi <64 x float> [ %local.sums.initial, %local.k.begin ], [ %local.sums.current, %local.product.done ]
%local.a.fragment = phi <8 x float> [ %local.a.initial, %local.k.begin ], [ %local.a.next, %local.product.done ]
%local.b.fragment = phi <8 x float> [ %local.b.initial, %local.k.begin ], [ %local.b.next, %local.product.done ]
%local.k.next = add i32 %local.k, 1
%local.k.more = icmp ult i32 %local.k.next, %k.count
%local.k.prefetch = select i1 %local.k.more, i32 %local.k.next, i32 %local.k
%local.a.next = call <8 x float> @contraction_a_fragment_vector(i32 %local.k.prefetch, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%local.b.next = call <8 x float> @contraction_b_fragment_state(i32 %local.k.prefetch, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
%local.a.wide = call <8 x float> @contraction_widen_m(<8 x float> %local.a.fragment)
br label %local.product.loop
local.product.loop:
%local.product = phi i32 [ 0, %local.k.loop ], [ %local.product.next, %local.product.step ]
%local.sums.current = phi <64 x float> [ %local.sums, %local.k.loop ], [ %local.candidate, %local.product.step ]
%local.product.more = icmp ult i32 %local.product, 64
br i1 %local.product.more, label %local.product.step, label %local.product.done
local.product.step:
%local.a.index = urem i32 %local.product, 8
%local.b.index = udiv i32 %local.product, 8
%local.a = extractelement <8 x float> %local.a.wide, i32 %local.a.index
%local.b.wide = extractelement <8 x float> %local.b.fragment, i32 %local.b.index
%local.sum = extractelement <64 x float> %local.sums.current, i32 %local.product
%local.value = call float @recipe.state.madd(float %local.sum, float %local.a, float %local.b.wide)
%local.candidate = insertelement <64 x float> %local.sums.current, float %local.value, i32 %local.product
%local.product.next = add i32 %local.product, 1
br label %local.product.loop, !llvm.loop !0
local.product.done:
br i1 %local.k.more, label %local.k.loop, label %local.store
local.store:
store <64 x float> %local.sums.current, ptr %sums, align 4
br label %exit
shared.chunk.loop:
%chunk = phi i32 [ %chunk.first, %entry ], [ %chunk.next, %chunk.finish ]
%slot = phi i32 [ 0, %entry ], [ %slot.next, %chunk.finish ]
%sum.slot = select i1 %single.sum.slot, i32 0, i32 %slot
%chunk.more = icmp ult i32 %chunk, %chunks
br i1 %chunk.more, label %chunk.zero.loop, label %chunk.done
chunk.zero.loop:
%zero.r = phi i32 [ 0, %shared.chunk.loop ], [ %zero.next, %chunk.zero.step ]
%zero.more = icmp ult i32 %zero.r, 64
br i1 %zero.more, label %chunk.zero.step, label %k.begin
chunk.zero.step:
%zero.base = mul i32 %sum.slot, 64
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
%slot.sum.base = mul i32 %sum.slot, 64
%a.initial = call <8 x float> @contraction_a_fragment_vector(i32 %k.first, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%b.initial = call <8 x float> @contraction_b_fragment_state(i32 %k.first, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %k.loop
k.loop:
%k = phi i32 [ %k.first, %k.begin ], [ %k.next, %register.done ]
%a.fragment = phi <8 x float> [ %a.initial, %k.begin ], [ %a.next, %register.done ]
%b.fragment = phi <8 x float> [ %b.initial, %k.begin ], [ %b.next, %register.done ]
%k.next = add i32 %k, 1
%k.more = icmp ult i32 %k.next, %k.limit
%k.prefetch = select i1 %k.more, i32 %k.next, i32 %k
%a.next = call <8 x float> @contraction_a_fragment_vector(i32 %k.prefetch, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%b.next = call <8 x float> @contraction_b_fragment_state(i32 %k.prefetch, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
%a.wide = call <8 x float> @contraction_widen_m(<8 x float> %a.fragment)
br label %register.loop
register.loop:
%register.n = phi i32 [ 0, %k.loop ], [ %register.n.next, %register.next ]
%register.more = icmp ult i32 %register.n, 8
br i1 %register.more, label %register.step, label %register.done
register.step:
%output.n.raw = add i32 %output.n.base, %register.n
%output.n.valid = icmp ult i32 %output.n.raw, %n.count
%b.wide = extractelement <8 x float> %b.fragment, i32 %register.n
%b.seed = insertelement <8 x float> poison, float %b.wide, i32 0
%b.vector = shufflevector <8 x float> %b.seed, <8 x float> poison, <8 x i32> zeroinitializer
%register.base = mul i32 %register.n, 8
%sum.index = add i32 %slot.sum.base, %register.base
%sum.ptr = getelementptr float, ptr %chunk.sums, i32 %sum.index
%sum = load <8 x float>, ptr %sum.ptr, align 4
%candidate = call <8 x float> @recipe.state.madd.vector(<8 x float> %sum, <8 x float> %a.wide, <8 x float> %b.vector)
store <8 x float> %candidate, ptr %sum.ptr, align 4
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

br label %publish.loop
publish.loop:
%publish.chunk = phi i32 [ %chunk.first, %chunk.done ], [ %publish.chunk.next, %publish.finish ]
%publish.slot = phi i32 [ 0, %chunk.done ], [ %publish.slot.next, %publish.finish ]
%publish.sum.slot = select i1 %single.sum.slot, i32 0, i32 %publish.slot
%publish.more = icmp ult i32 %publish.chunk, %chunks
br i1 %publish.more, label %publish.sum.loop, label %publish.done
publish.sum.loop:
%publish.r = phi i32 [ 0, %publish.loop ], [ %publish.r.next, %publish.sum.step ]
%publish.r.more = icmp ult i32 %publish.r, 64
br i1 %publish.r.more, label %publish.sum.step, label %publish.finish
publish.sum.step:
%publish.source.base = mul i32 %publish.sum.slot, 64
%publish.source.index = add i32 %publish.source.base, %publish.r
%publish.source = getelementptr float, ptr %chunk.sums, i32 %publish.source.index
%publish.value = load float, ptr %publish.source, align 4
%publish.row = mul i32 %publish.chunk, %output.lanes
%publish.column = add i32 %publish.row, %output.lane
%publish.target.base = mul i32 %publish.column, 64
%publish.target.index = add i32 %publish.target.base, %publish.r
%publish.target = getelementptr float, ptr @contraction_tile_f32, i32 %publish.target.index
store float %publish.value, ptr %publish.target, align 4
%publish.r.next = add i32 %publish.r, 1
br label %publish.sum.loop
publish.finish:
%publish.chunk.next = add i32 %publish.chunk, %k.lanes
%publish.slot.next = add i32 %publish.slot, 1
br label %publish.loop
publish.done:

%owner = icmp eq i32 %lane.k, 0
%fold.active = and i1 %lane.active, %owner
br i1 %fold.active, label %fold.loop, label %exit
fold.loop:
%fold.chunk = phi i32 [ 0, %publish.done ], [ %fold.chunk.next, %fold.finish ]
%fold.more = icmp ult i32 %fold.chunk, %chunks
br i1 %fold.more, label %fold.sum.loop, label %exit
fold.sum.loop:
%fold.r = phi i32 [ 0, %fold.loop ], [ %fold.r.next, %fold.sum.step ]
%fold.r.more = icmp ult i32 %fold.r, 64
br i1 %fold.r.more, label %fold.sum.step, label %fold.finish
fold.sum.step:
%fold.row = mul i32 %fold.chunk, %output.lanes
%fold.column = add i32 %fold.row, %output.lane
%fold.source.base = mul i32 %fold.column, 64
%fold.source.index = add i32 %fold.source.base, %fold.r
%fold.source = getelementptr float, ptr @contraction_tile_f32, i32 %fold.source.index
%fold.value = load float, ptr %fold.source, align 4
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
define internal void @contraction_vector_accumulate_as(
ptr %sums, i1 %lane.active, i1 %lane.store, i32 %lid,
i32 %lane.k, i32 %k.lanes, i32 %output.lane, i32 %output.lanes,
i32 %output.m.base, i32 %output.n.base, i32 %m.count, i32 %n.count,
i32 %k.count, i32 %tile.m, i32 %tile.n, i32 %tile.k ) #1 {
entry:
%chunk.sums = alloca [64 x float], align 4
%state.zero = call float @recipe.state.from.u1(i1 false)
%chunks.adjusted = add i32 %k.count, 64
%chunks.numerator = sub i32 %chunks.adjusted, 1
%chunks = udiv i32 %chunks.numerator, 64
%single.sum.slot = icmp eq i32 64, 64
%publish.lane.width = mul i32 %output.lanes, 64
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
%local.sums.initial = load <64 x float>, ptr %sums, align 4
%local.a.initial = call <8 x float> @contraction_a_fragment_state(i32 0, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%local.b.initial = call <8 x float> @contraction_b_fragment_after_state(i32 0, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %local.k.loop
local.k.loop:
%local.k = phi i32 [ 0, %local.k.begin ], [ %local.k.next, %local.product.done ]
%local.sums = phi <64 x float> [ %local.sums.initial, %local.k.begin ], [ %local.sums.current, %local.product.done ]
%local.a.fragment = phi <8 x float> [ %local.a.initial, %local.k.begin ], [ %local.a.next, %local.product.done ]
%local.b.fragment = phi <8 x float> [ %local.b.initial, %local.k.begin ], [ %local.b.next, %local.product.done ]
%local.k.next = add i32 %local.k, 1
%local.k.more = icmp ult i32 %local.k.next, %k.count
%local.k.prefetch = select i1 %local.k.more, i32 %local.k.next, i32 %local.k
%local.a.next = call <8 x float> @contraction_a_fragment_state(i32 %local.k.prefetch, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%local.b.next = call <8 x float> @contraction_b_fragment_after_state(i32 %local.k.prefetch, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
%local.a.wide = select i1 true, <8 x float> %local.a.fragment, <8 x float> %local.a.fragment
br label %local.product.loop
local.product.loop:
%local.product = phi i32 [ 0, %local.k.loop ], [ %local.product.next, %local.product.step ]
%local.sums.current = phi <64 x float> [ %local.sums, %local.k.loop ], [ %local.candidate, %local.product.step ]
%local.product.more = icmp ult i32 %local.product, 64
br i1 %local.product.more, label %local.product.step, label %local.product.done
local.product.step:
%local.a.index = urem i32 %local.product, 8
%local.b.index = udiv i32 %local.product, 8
%local.a = extractelement <8 x float> %local.a.wide, i32 %local.a.index
%local.b = extractelement <8 x float> %local.b.fragment, i32 %local.b.index
%local.b.wide = call float @recipe.decode(float %local.b)
%local.sum = extractelement <64 x float> %local.sums.current, i32 %local.product
%local.value = call float @recipe.state.madd(float %local.sum, float %local.a, float %local.b.wide)
%local.candidate = insertelement <64 x float> %local.sums.current, float %local.value, i32 %local.product
%local.product.next = add i32 %local.product, 1
br label %local.product.loop, !llvm.loop !0
local.product.done:
br i1 %local.k.more, label %local.k.loop, label %local.store
local.store:
store <64 x float> %local.sums.current, ptr %sums, align 4
br label %exit
shared.chunk.loop:
%chunk = phi i32 [ %chunk.first, %entry ], [ %chunk.next, %chunk.finish ]
%slot = phi i32 [ 0, %entry ], [ %slot.next, %chunk.finish ]
%sum.slot = select i1 %single.sum.slot, i32 0, i32 %slot
%chunk.more = icmp ult i32 %chunk, %chunks
br i1 %chunk.more, label %chunk.zero.loop, label %chunk.done
chunk.zero.loop:
%zero.r = phi i32 [ 0, %shared.chunk.loop ], [ %zero.next, %chunk.zero.step ]
%zero.more = icmp ult i32 %zero.r, 64
br i1 %zero.more, label %chunk.zero.step, label %k.begin
chunk.zero.step:
%zero.base = mul i32 %sum.slot, 64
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
%slot.sum.base = mul i32 %sum.slot, 64
%a.initial = call <8 x float> @contraction_a_fragment_state(i32 %k.first, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%b.initial = call <8 x float> @contraction_b_fragment_after_state(i32 %k.first, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %k.loop
k.loop:
%k = phi i32 [ %k.first, %k.begin ], [ %k.next, %register.done ]
%a.fragment = phi <8 x float> [ %a.initial, %k.begin ], [ %a.next, %register.done ]
%b.fragment = phi <8 x float> [ %b.initial, %k.begin ], [ %b.next, %register.done ]
%k.next = add i32 %k, 1
%k.more = icmp ult i32 %k.next, %k.limit
%k.prefetch = select i1 %k.more, i32 %k.next, i32 %k
%a.next = call <8 x float> @contraction_a_fragment_state(i32 %k.prefetch, i32 %output.m.base, i32 %tile.m, i32 %tile.k)
%b.next = call <8 x float> @contraction_b_fragment_after_state(i32 %k.prefetch, i32 %output.n.base, i32 %tile.m, i32 %tile.n, i32 %tile.k)
%a.wide = select i1 true, <8 x float> %a.fragment, <8 x float> %a.fragment
br label %register.loop
register.loop:
%register.n = phi i32 [ 0, %k.loop ], [ %register.n.next, %register.next ]
%register.more = icmp ult i32 %register.n, 8
br i1 %register.more, label %register.step, label %register.done
register.step:
%output.n.raw = add i32 %output.n.base, %register.n
%output.n.valid = icmp ult i32 %output.n.raw, %n.count
%b = extractelement <8 x float> %b.fragment, i32 %register.n
%b.wide = call float @recipe.decode(float %b)
%b.seed = insertelement <8 x float> poison, float %b.wide, i32 0
%b.vector = shufflevector <8 x float> %b.seed, <8 x float> poison, <8 x i32> zeroinitializer
%register.base = mul i32 %register.n, 8
%sum.index = add i32 %slot.sum.base, %register.base
%sum.ptr = getelementptr float, ptr %chunk.sums, i32 %sum.index
%sum = load <8 x float>, ptr %sum.ptr, align 4
%candidate = call <8 x float> @recipe.state.madd.vector(<8 x float> %sum, <8 x float> %a.wide, <8 x float> %b.vector)
store <8 x float> %candidate, ptr %sum.ptr, align 4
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

br label %publish.loop
publish.loop:
%publish.chunk = phi i32 [ %chunk.first, %chunk.done ], [ %publish.chunk.next, %publish.finish ]
%publish.slot = phi i32 [ 0, %chunk.done ], [ %publish.slot.next, %publish.finish ]
%publish.sum.slot = select i1 %single.sum.slot, i32 0, i32 %publish.slot
%publish.more = icmp ult i32 %publish.chunk, %chunks
br i1 %publish.more, label %publish.sum.loop, label %publish.done
publish.sum.loop:
%publish.r = phi i32 [ 0, %publish.loop ], [ %publish.r.next, %publish.sum.step ]
%publish.r.more = icmp ult i32 %publish.r, 64
br i1 %publish.r.more, label %publish.sum.step, label %publish.finish
publish.sum.step:
%publish.source.base = mul i32 %publish.sum.slot, 64
%publish.source.index = add i32 %publish.source.base, %publish.r
%publish.source = getelementptr float, ptr %chunk.sums, i32 %publish.source.index
%publish.value = load float, ptr %publish.source, align 4
%publish.row = mul i32 %publish.chunk, %output.lanes
%publish.column = add i32 %publish.row, %output.lane
%publish.target.base = mul i32 %publish.column, 64
%publish.target.index = add i32 %publish.target.base, %publish.r
%publish.target = getelementptr float, ptr @contraction_tile_f32, i32 %publish.target.index
store float %publish.value, ptr %publish.target, align 4
%publish.r.next = add i32 %publish.r, 1
br label %publish.sum.loop
publish.finish:
%publish.chunk.next = add i32 %publish.chunk, %k.lanes
%publish.slot.next = add i32 %publish.slot, 1
br label %publish.loop
publish.done:

%owner = icmp eq i32 %lane.k, 0
%fold.active = and i1 %lane.active, %owner
br i1 %fold.active, label %fold.loop, label %exit
fold.loop:
%fold.chunk = phi i32 [ 0, %publish.done ], [ %fold.chunk.next, %fold.finish ]
%fold.more = icmp ult i32 %fold.chunk, %chunks
br i1 %fold.more, label %fold.sum.loop, label %exit
fold.sum.loop:
%fold.r = phi i32 [ 0, %fold.loop ], [ %fold.r.next, %fold.sum.step ]
%fold.r.more = icmp ult i32 %fold.r, 64
br i1 %fold.r.more, label %fold.sum.step, label %fold.finish
fold.sum.step:
%fold.row = mul i32 %fold.chunk, %output.lanes
%fold.column = add i32 %fold.row, %output.lane
%fold.source.base = mul i32 %fold.column, 64
%fold.source.index = add i32 %fold.source.base, %fold.r
%fold.source = getelementptr float, ptr @contraction_tile_f32, i32 %fold.source.index
%fold.value = load float, ptr %fold.source, align 4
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

define internal void @contraction_bias_accumulate_state(
ptr %sums, ptr %destination,
i1 %enable, i1 %first, i1 %last, i32 %lid, i32 %block,
i32 %n.base, i32 %n.count, i32 %r.count, i32 %out.channels, i32 %window,
i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %store.offset ) #1 { entry:
%zero = call float @recipe.state.from.u1(i1 false) br i1 %enable, label %channel.loop, label %exit
channel.loop:
%channel = phi i32 [ %lid, %entry ], [ %channel.next, %channel.done ] %slot = phi i32 [ 0, %entry ], [ %slot.next, %channel.done ]
%channel.more = icmp ult i32 %channel, %n.count br i1 %channel.more, label %channel.begin, label %exit
channel.begin:
%sum.ptr = getelementptr [8 x float], ptr %sums, i32 0, i32 %slot
%previous = load float, ptr %sum.ptr, align 4 %initial = select i1 %first, float %zero, float %previous br label %r.loop
r.loop:
%r = phi i32 [ 0, %channel.begin ], [ %r.next, %r.step ] %sum = phi float [ %initial, %channel.begin ], [ %sum.next, %r.step ]
%r.more = icmp ult i32 %r, %r.count br i1 %r.more, label %r.step, label %sum.store
r.step:
%a.elements = mul i32 %tile.m, %tile.k %base = call i32 @contraction_state_after_model(i32 %a.elements) %local = call i32 @contraction_vector_b_index(i32 %r, i32 %channel, i32 %tile.n, i32 %tile.k) %index = add i32 %base, %local
%ptr = getelementptr float, ptr @contraction_tile_f32, i32 %index
%value = load float, ptr %ptr, align 4 %sum.next = call float @recipe.state.add(float %sum, float %value)
%r.next = add i32 %r, 1 br label %r.loop
sum.store:
store float %sum, ptr %sum.ptr, align 4 br i1 %last, label %destination.store, label %channel.done
destination.store:
%filter = add i32 %n.base, %channel %bias.base = mul i32 %out.channels, %window %bias.local = add i32 %bias.base, %filter %bias.index = add i32 %store.offset, %bias.local
%bias.ptr = getelementptr inbounds float, ptr %destination, i32 %bias.index
store float %sum, ptr %bias.ptr, align 4 br label %channel.done
channel.done:
%channel.next = add i32 %channel, %block %slot.next = add i32 %slot, 1 br label %channel.loop
exit: ret void
}
; Widen a staged A fragment to the arithmetic type once per K step, so the inner
; register loop never converts.
define internal <8 x float> @contraction_widen_m(<8 x float> %source) #1 {
entry:
br label %loop
loop:
%p = phi i32 [ 0, %entry ], [ %p.next, %step ]
%result = phi <8 x float> [ poison, %entry ], [ %next, %step ]
%more = icmp ult i32 %p, 8
br i1 %more, label %step, label %done
step:
%value = extractelement <8 x float> %source, i32 %p
%wide = call float @recipe.decode(float %value)
%next = insertelement <8 x float> %result, float %wide, i32 %p
%p.next = add i32 %p, 1
br label %loop
done:
ret <8 x float> %result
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
ptr %input, ptr %weights, ptr %output, ptr %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel,
i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode ) #1 { entry:
%lid = add i32 0, 0
%group = call i32 @recipe.cpu.thread.id()
%block = add i32 1, 0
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
%weight.ptr = getelementptr inbounds float, ptr %weights, i64 %weight.local.index
%weight.dense.model = load float, ptr %weight.ptr, align 4
br label %weight.ready
weight.packed.load:
%weight.packed.model = call float @recipe.model.decode(ptr %weights, i64 %weight.decode.index, i32 %decode)
br label %weight.ready
weight.ready:
%weight.model = phi float [ %weight.dense.model, %weight.dense.load ], [ %weight.packed.model, %weight.packed.load ]
%input.channel = zext i32 %k to i64
%input.length.wide = zext i32 %in.length to i64
%input.offset = mul i64 %input.channel, %input.length.wide
%input.index = add i64 %input.offset, %position
%input.ptr = getelementptr inbounds float, ptr %input, i64 %input.index
%input.model = load float, ptr %input.ptr, align 4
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
%bias.ptr = getelementptr inbounds float, ptr %weights, i64 %bias.wide.index
%bias.dense.model = load float, ptr %bias.ptr, align 4
br label %bias.ready
bias.packed.load:
%bias.packed.model = call float @recipe.model.decode(ptr %weights, i64 %bias.decode.index, i32 %decode)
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
%output.ptr = getelementptr inbounds float, ptr %output, i64 %output.index
store float %result, ptr %output.ptr, align 4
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
ptr %input, ptr %weights, ptr %output, ptr %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel,
i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode ) #1 { entry:
%lid = add i32 0, 0
%group = call i32 @recipe.cpu.thread.id()
%block = add i32 1, 0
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
%stage.tile = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 0
%q8.shared = getelementptr i8, ptr @contraction_tile_f32, i64 0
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
%stage.ptr = getelementptr inbounds float, ptr %input, i64 %stage.at
%stage.value = load float, ptr %stage.ptr, align 4
%stage.within = and i32 %stage.c, 15
%stage.quad = lshr i32 %stage.within, 2
%stage.lane = and i32 %stage.c, 3
%stage.column = lshr i32 %stage.c, 4
%stage.column.quad = mul i32 %stage.column, 4
%stage.row.base = mul i32 %stage.quad, %chunk.pitch
%stage.at.column = add i32 %stage.row.base, %stage.column.quad
%stage.at.slot = add i32 %stage.at.column, %stage.lane
%stage.slot = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %stage.at.slot
store float %stage.value, ptr %stage.slot, align 4
%stage.c.next = add i32 %stage.c, %block
br label %stage.loop
stage.done:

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
%q8.extreme.ptr = getelementptr inbounds float, ptr %input, i64 %q8.extreme.index
%q8.extreme.model = load float, ptr %q8.extreme.ptr, align 4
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
%q8.code.block.ptr = getelementptr i8, ptr %q8.shared, i64 %q8.code.block.offset
%q8.code.owner = icmp eq i32 %lane, 0
br i1 %q8.code.owner, label %q8.code.meta, label %q8.code.lane.loop
q8.code.meta:
store float %q8.d, ptr %q8.code.block.ptr, align 4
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
%q8.code.ptr = getelementptr inbounds float, ptr %input, i64 %q8.code.index
%q8.code.model = load float, ptr %q8.code.ptr, align 4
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
%q8.code.ptr.base = getelementptr i8, ptr %q8.code.block.ptr, i64 4
%q8.code.byte.offset = mul i64 %q8.code.v.wide, %int.code.bytes
%q8.code.byte.ptr = getelementptr i8, ptr %q8.code.ptr.base, i64 %q8.code.byte.offset
br i1 %int16, label %q8.code.store16, label %q8.code.store8
q8.code.store16:
%q8.code.half = trunc i32 %q8.code.int to i16
store i16 %q8.code.half, ptr %q8.code.byte.ptr, align 2
br label %q8.code.stored
q8.code.store8:
%q8.code.byte = trunc i32 %q8.code.int to i8
store i8 %q8.code.byte, ptr %q8.code.byte.ptr, align 1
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
%q4b.q8 = getelementptr i8, ptr %q8.shared, i64 %q4b.q8.offset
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
%q4b.ints = call i64 @recipe.q4k.ints(ptr %weights, i64 %q4b.byte, ptr %q4b.q8, i32 %q4b.s)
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
%q4b.d.ptr = getelementptr i8, ptr %weights, i64 %q4b.byte
%q4b.d.bits = load half, ptr %q4b.d.ptr, align 2
%q4b.d = call float @recipe.state.from.f16(half %q4b.d.bits)
%q4b.dmin.ptr = getelementptr i8, ptr %q4b.d.ptr, i64 2
%q4b.dmin.bits = load half, ptr %q4b.dmin.ptr, align 2
%q4b.dmin = call float @recipe.state.from.f16(half %q4b.dmin.bits)
%q4b.d8 = load float, ptr %q4b.q8, align 4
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
%exact.q4.loaded = call float @recipe.q4k.exact(ptr %weights, i64 %exact.q4.byte.offset, ptr %stage.tile, i32 %exact.q4.slice, i32 %chunk.pitch, i32 %exact.q4.slice.local)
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
%exact.q6.loaded = call float @recipe.q6k.exact(ptr %weights, i64 %exact.q6.byte.offset, ptr %stage.tile, i32 %exact.q6.slice, i32 %chunk.pitch, i32 %exact.q6.slice.local)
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
%exact.b32.value32 = call float @recipe.block32.fp32(i32 %b32.kind, ptr %weights, i64 %exact.b32.byte.offset, ptr %stage.tile, i32 %exact.b32.slice, i32 %chunk.pitch)
br label %exact.b32.loaded.done
exact.b32.load16:
%exact.b32.value16 = call float @recipe.block32.exact(i32 %b32.kind, ptr %weights, i64 %exact.b32.byte.offset, ptr %stage.tile, i32 %exact.b32.slice, i32 %chunk.pitch, i32 %exact.b32.slice.local)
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
%q4.q8.ptr = getelementptr i8, ptr %q8.shared, i64 %q4.q8.offset
%q4.loaded = call float @recipe.q4k.slice(ptr %weights, i64 %q4.byte.offset, ptr %q4.q8.ptr, i32 %q4.slice.local)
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
%q6b.q8 = getelementptr i8, ptr %q8.shared, i64 %q6b.q8.offset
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
%q6b.part = call i64 @recipe.q6k.part(ptr %weights, i64 %q6b.byte, ptr %q6b.q8, i32 %q6b.slice, i32 %q6b.word)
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
%q6b.d.ptr = getelementptr i8, ptr %weights, i64 %q6b.byte
%q6b.d.offset = getelementptr i8, ptr %q6b.d.ptr, i64 208
%q6b.d.bits = load half, ptr %q6b.d.offset, align 2
%q6b.d = call float @recipe.state.from.f16(half %q6b.d.bits)
%q6b.d8 = load float, ptr %q6b.q8, align 4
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
%q6.q8.ptr = getelementptr i8, ptr %q8.shared, i64 %q6.q8.offset
%q6.loaded = call float @recipe.q6k.slice(ptr %weights, i64 %q6.byte.offset, ptr %q6.q8.ptr, i32 %q6.slice.local)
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
%b32.q8.ptr = getelementptr i8, ptr %q8.shared, i64 %b32.q8.offset
br i1 %int16, label %b32.load16, label %b32.load8
b32.load16:
%b32.value16 = call float @recipe.block32.i16(i32 %b32.kind, ptr %weights, i64 %b32.byte.offset, ptr %b32.q8.ptr, i32 %b32.slice.local)
br label %b32.loaded.done
b32.load8:
%b32.value8 = call float @recipe.block32.slice(i32 %b32.kind, ptr %weights, i64 %b32.byte.offset, ptr %b32.q8.ptr, i32 %b32.slice.local)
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
%weight.ptr = getelementptr inbounds float, ptr %weights, i64 %weight.local.index
%weight.dense.model = load float, ptr %weight.ptr, align 4
br label %weight.ready
weight.packed.load:
%weight.packed.model = call float @recipe.model.decode(ptr %weights, i64 %weight.decode.index, i32 %decode)
br label %weight.ready
weight.ready:
%weight.model = phi float [ %weight.dense.model, %weight.dense.load ], [ %weight.packed.model, %weight.packed.load ]
%input.channel = zext i32 %k to i64
%input.offset = mul i64 %input.channel, %in.length.wide
%input.index = add i64 %input.offset, %position
%input.ptr = getelementptr inbounds float, ptr %input, i64 %input.index
%input.model = load float, ptr %input.ptr, align 4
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
%bias.ptr = getelementptr inbounds float, ptr %weights, i64 %bias.wide.index
%bias.dense.model = load float, ptr %bias.ptr, align 4
br label %bias.ready
bias.packed.load:
%bias.packed.model = call float @recipe.model.decode(ptr %weights, i64 %bias.decode.index, i32 %decode)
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
%output.ptr = getelementptr inbounds float, ptr %output, i64 %output.index
; A later chunk adds the partial the earlier chunks left in the output; the
; first chunk reads nothing there.
br i1 %chunk.first, label %prior.none, label %prior.load
prior.load:
%prior.model = load float, ptr %output.ptr, align 4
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
store float %result, ptr %output.ptr, align 4
br label %job.done
job.done:
%job.next = add i32 %job, %groups
br label %job.loop
chunk.done:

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
ptr %input, ptr %weights, ptr %output, ptr %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel,
i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode ) #1 { entry:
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
%block = add i32 1, 0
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
call void @contraction_forward_gemv_wave_body(ptr %input, ptr %weights, ptr %output, ptr %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel, i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode)
ret void
scalar.check:
br i1 %fast.f, label %scalar, label %gemm
scalar:
call void @contraction_forward_gemv_body(ptr %input, ptr %weights, ptr %output, ptr %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel, i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode)
ret void
gemm:
call void @contraction_forward_gemm_body(ptr %input, ptr %weights, ptr %output, ptr %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel, i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode)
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
ptr %input, ptr %weights, ptr %output, ptr %activation, i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %out.begin, i32 %out.span, i32 %kernel,
i1 %has.bias, i1 %relu, i1 %transpose, i1 %reverse, i1 %accumulate, i32 %tile.m, i32 %tile.n, i32 %tile.k, i32 %threads, i64 %weight.base, i32 %decode ) #1 { entry:
; A packed node passes a nonzero decoder selector and keeps its weights in the stored
; representation, so every weight read decodes one element instead of loading one.
%weight.packed = icmp ne i32 %decode, 0 %weight.dense = xor i1 %weight.packed, true
; The running sums live in the arithmetic type for the whole K extent and are
; rounded to the model type once, at the store. Staging the operands in tiles
; therefore cannot move a rounding point.
%sums = alloca [64 x float], align 4 %state.zero = call float @recipe.state.from.u1(i1 false) %lid = add i32 0, 0 %group = call i32 @recipe.cpu.thread.id() %block = add i32 1, 0 %groups = udiv i32 %threads, %block
%in.channels.wide = zext i32 %in.channels to i64 %in.length.wide = zext i32 %in.length to i64 %out.channels.wide = zext i32 %out.channels to i64 %out.length.wide = zext i32 %out.length to i64 %rows.wide = zext i32 %rows to i64 %out.begin.wide = zext i32 %out.begin to i64 %out.span.wide = zext i32 %out.span to i64 %weight.base.wide = add i64 %weight.base, 0
%in.elements = mul i32 %in.channels, %in.length %in.elements.wide = mul i64 %in.channels.wide, %in.length.wide %out.elements.wide = mul i64 %out.channels.wide, %out.length.wide %is.conv = icmp ne i32 %kernel, 0 %span = select i1 %is.conv, i32 %kernel, i32 1 %terms = mul i32 %in.channels, %span %terms.wide = zext i32 %terms to i64 %m.total = mul i32 %rows, %out.span
%m.short = icmp ult i32 %tile.m, %m.total %m.tile.clamped = select i1 %m.short, i32 %tile.m, i32 %m.total %m.tile.empty = icmp eq i32 %m.tile.clamped, 0 %m.tile = select i1 %m.tile.empty, i32 1, i32 %m.tile.clamped %n.short = icmp ult i32 %tile.n, %out.channels %n.tile = select i1 %n.short, i32 %tile.n, i32 %out.channels %k.short = icmp ult i32 %tile.k, %terms %k.tile = select i1 %k.short, i32 %tile.k, i32 %terms
%m.adjusted = add i32 %m.total, %m.tile %m.numerator = sub i32 %m.adjusted, 1 %m.tiles = udiv i32 %m.numerator, %m.tile %n.adjusted = add i32 %out.channels, %n.tile %n.numerator = sub i32 %n.adjusted, 1 %n.tiles = udiv i32 %n.numerator, %n.tile %jobs = mul i32 %m.tiles, %n.tiles br label %job.loop job.loop:
%job = phi i32 [ %group, %entry ], [ %job.next, %job.done ] %job.more = icmp ult i32 %job, %jobs br i1 %job.more, label %job.step, label %exit job.step:
%m.group.short = icmp ult i32 %m.tiles, 4 %m.group.limit = select i1 %m.group.short, i32 %m.tiles, i32 4 %group.width = mul i32 %m.group.limit, %n.tiles %group.index = udiv i32 %job, %group.width %m.group.base = mul i32 %group.index, %m.group.limit %m.group.remaining = sub i32 %m.tiles, %m.group.base %m.group.tail = icmp ult i32 %m.group.remaining, %m.group.limit %m.group.count = select i1 %m.group.tail, i32 %m.group.remaining, i32 %m.group.limit %group.local = urem i32 %job, %group.width %m.group.local = urem i32 %group.local, %m.group.count %m.tile.index = add i32 %m.group.base, %m.group.local %n.tile.index = udiv i32 %group.local, %m.group.count %m.base = mul i32 %m.tile.index, %m.tile %n.base = mul i32 %n.tile.index, %n.tile
%m.remaining = sub i32 %m.total, %m.base %m.partial = icmp ult i32 %m.remaining, %m.tile %m.count = select i1 %m.partial, i32 %m.remaining, i32 %m.tile %n.remaining = sub i32 %out.channels, %n.base %n.partial = icmp ult i32 %n.remaining, %n.tile %n.count = select i1 %n.partial, i32 %n.remaining, i32 %n.tile %m.base.wide = zext i32 %m.base to i64 %n.base.wide = zext i32 %n.base to i64
%m.lanes.adjusted = add i32 %m.count, 8 %m.lanes.numerator = sub i32 %m.lanes.adjusted, 1 %m.lanes = udiv i32 %m.lanes.numerator, 8 %n.lanes.adjusted = add i32 %n.count, 8 %n.lanes.numerator = sub i32 %n.lanes.adjusted, 1 %n.lanes = udiv i32 %n.lanes.numerator, 8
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
%output.m.base = mul i32 %lane.m, 8 %output.n.base = mul i32 %lane.n, 8 br label %sum.init.loop sum.init.loop:
%sum.init = phi i32 [ 0, %job.step ], [ %sum.init.next, %sum.init.step ] %sum.init.more = icmp ult i32 %sum.init, 64 br i1 %sum.init.more, label %sum.init.step, label %sum.init.done
sum.init.step: %sum.init.ptr = getelementptr [64 x float], ptr %sums, i32 0, i32 %sum.init store float %state.zero, ptr %sum.init.ptr, align 4 %sum.init.next = add i32 %sum.init, 1 br label %sum.init.loop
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
%a.vector.source = getelementptr inbounds float, ptr %input, i64 %a.vector.index
%a.vector.value = load <16 x float>, ptr %a.vector.source, align 4
call void @contraction_stage_a_fragment(<16 x float> %a.vector.value, i32 %a.k, i32 %a.m, i32 %tile.m, i32 %tile.k)
br label %load.advance
load.a.scalar:
%a.loaded = call float @contraction_input( ptr %input, i64 %a.row.base, i32 %a.position, i32 %a.term, i32 %span, i32 %in.length, i1 %is.conv )
br i1 %a.gate, label %load.a.activation, label %load.a.ready
load.a.activation:
%a.activation.channel = mul i64 %a.term.wide, %in.length.wide %a.activation.local = add i64 %a.activation.channel, %a.position.wide %a.activation.index = add i64 %a.row.base, %a.activation.local %a.activation.ptr = getelementptr inbounds float, ptr %activation, i64 %a.activation.index %a.activation.value = load float, ptr %a.activation.ptr, align 2 %a.activation.positive = call i1 @recipe.ogt(float %a.activation.value, float 0.0) %a.gated = select i1 %a.activation.positive, float %a.loaded, float 0.0
br label %load.a.ready
load.a.ready:
%a.value = phi float [ %a.loaded, %load.a.scalar ], [ %a.gated, %load.a.activation ]
br label %load.store
load.b.step: %b.local = sub i32 %load, %a.count %b.n = udiv i32 %b.local, %b.rows %b.row = urem i32 %b.local, %b.rows %b.k = mul i32 %b.row, %b.width %b.n.wide = zext i32 %b.n to i64 %b.k.wide = zext i32 %b.k to i64 %b.channel = add i64 %n.base.wide, %b.n.wide %b.channel.base = mul i64 %b.channel, %terms.wide %b.term = add i64 %term.base.wide, %b.k.wide
%b.direct.index = add i64 %b.channel.base, %b.term %b.out.channels.wide = zext i32 %out.channels to i64 %b.transpose.base = mul i64 %b.term, %b.out.channels.wide %b.transpose.index = add i64 %b.transpose.base, %b.channel %b.index = select i1 %transpose, i64 %b.transpose.index, i64 %b.direct.index %b.tile.base = mul i32 %tile.m, %tile.k %b.tile.local = call i32 @contraction_vector_b_index(i32 %b.k, i32 %b.n, i32 %tile.n, i32 %tile.k) %b.tile.index = add i32 %b.tile.base, %b.tile.local
br i1 %b.vector, label %load.b.vector, label %load.b.scalar
load.b.vector:
%b.vector.source = getelementptr inbounds float, ptr %weights, i64 %b.index
%b.vector.value = load <16 x float>, ptr %b.vector.source, align 4
call void @contraction_stage_b_terms(<16 x float> %b.vector.value, i32 %b.k, i32 %b.n, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %load.advance
load.b.scalar:
br i1 %weight.packed, label %load.b.packed, label %load.b.direct
load.b.direct:
%b.ptr = getelementptr inbounds float, ptr %weights, i64 %b.index
%b.loaded = load float, ptr %b.ptr, align 4
br label %load.b.ready
load.b.packed:
%b.decode.index = add i64 %weight.base.wide, %b.index
%b.decoded = call float @recipe.model.decode(ptr %weights, i64 %b.decode.index, i32 %decode)
br label %load.b.ready
load.b.ready:
%b.value = phi float [ %b.loaded, %load.b.direct ], [ %b.decoded, %load.b.packed ]
br label %load.store
load.store: %load.value = phi float [ %a.value, %load.a.ready ], [ %b.value, %load.b.ready ] %load.tile.index = phi i32 [ %a.tile.index, %load.a.ready ], [ %b.tile.index, %load.b.ready ] %load.tile.ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %load.tile.index store float %load.value, ptr %load.tile.ptr, align 4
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

call void @contraction_vector_accumulate(ptr %sums, i1 %lane.active, i1 %method.store, i32 %lid, i32 %lane.k, i32 %k.lanes, i32 %output.lane, i32 %lanes, i32 %output.m.base, i32 %output.n.base, i32 %m.count, i32 %n.count, i32 %k.count, i32 %tile.m, i32 %tile.n, i32 %tile.k)
br label %accumulate.done
accumulate.done:

%term.next = add i32 %term.base, %k.count %term.more = icmp ult i32 %term.next, %terms br i1 %term.more, label %tile.done, label %store.loop tile.done: br label %tile.loop store.loop:
%store.register = phi i32 [ 0, %accumulate.done ], [ %store.register.next, %store.next ] %store.more = icmp ult i32 %store.register, 64 br i1 %store.more, label %store.check, label %job.done
store.check: %store.output.m.raw = call i32 @contraction_vector_output_m(i32 %lid, i32 %store.register, i32 %m.lanes) %store.output.n.raw = call i32 @contraction_vector_output_n(i32 %lid, i32 %store.register, i32 %m.lanes) %store.register.valid = call i1 @contraction_output_register_valid(i32 %store.register)
%store.output.m.valid = icmp ult i32 %store.output.m.raw, %m.count %store.output.n.valid = icmp ult i32 %store.output.n.raw, %n.count %store.output.valid = and i1 %store.output.m.valid, %store.output.n.valid %store.lane.active = and i1 %method.store, %store.output.valid %store.active = and i1 %store.lane.active, %store.register.valid br i1 %store.active, label %store, label %store.next
store: %store.channel = add i32 %n.base, %store.output.n.raw %store.m.global = add i32 %m.base, %store.output.m.raw %store.m.global.wide = zext i32 %store.m.global to i64 %store.span.wide = zext i32 %out.span to i64 %store.row.wide = udiv i64 %store.m.global.wide, %store.span.wide %store.position.local.wide = urem i64 %store.m.global.wide, %store.span.wide %store.begin.wide = zext i32 %out.begin to i64 %store.position.wide = add i64 %store.position.local.wide, %store.begin.wide %store.output.row.base = mul i64 %store.row.wide, %out.elements.wide
%store.channel.wide = zext i32 %store.channel to i64 %store.output.channel.base = mul i64 %store.channel.wide, %out.length.wide %store.output.local = add i64 %store.output.channel.base, %store.position.wide %store.output.index = add i64 %store.output.row.base, %store.output.local %store.output.ptr = getelementptr inbounds float, ptr %output, i64 %store.output.index
%store.bias.base = mul i64 %out.channels.wide, %terms.wide %store.channel.offset = zext i32 %store.channel to i64 %store.bias.index = add i64 %store.bias.base, %store.channel.offset
br i1 %weight.packed, label %store.bias.packed, label %store.bias.direct
store.bias.direct:
%store.bias.ptr = getelementptr inbounds float, ptr %weights, i64 %store.bias.index
%store.bias.loaded = load float, ptr %store.bias.ptr, align 4
br label %store.bias.ready
store.bias.packed:
%store.bias.decode.index = add i64 %weight.base.wide, %store.bias.index
%store.bias.decoded = call float @recipe.model.decode(ptr %weights, i64 %store.bias.decode.index, i32 %decode)
br label %store.bias.ready
store.bias.ready:
%store.bias = phi float [ %store.bias.loaded, %store.bias.direct ], [ %store.bias.decoded, %store.bias.packed ]
%store.sum.ptr = getelementptr [64 x float], ptr %sums, i32 0, i32 %store.register %store.sum.wide = load float, ptr %store.sum.ptr, align 4 %store.sum = call float @recipe.encode(float %store.sum.wide)
%store.biased = call float @recipe.add(float %store.sum, float %store.bias) %store.raw = select i1 %has.bias, float %store.biased, float %store.sum %store.forward = xor i1 %reverse, true %store.activate = and i1 %relu, %store.forward %store.positive = call i1 @recipe.ogt(float %store.raw, float 0.0) %store.activated = select i1 %store.positive, float %store.raw, float 0.0 %store.result = select i1 %store.activate, float %store.activated, float %store.raw %store.prior = load float, ptr %store.output.ptr, align 2 %store.accumulated = call float @recipe.add(float %store.prior, float %store.result) %store.value = select i1 %accumulate, float %store.accumulated, float %store.result store float %store.value, ptr %store.output.ptr, align 4 br label %store.next
store.next: %store.register.next = add i32 %store.register, 1 br label %store.loop job.done: %job.next = add i32 %job, %groups br label %job.loop exit: ret void }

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








define internal void @contraction_reverse_body(
ptr %input, ptr %weights, ptr %output, ptr %delta, ptr %previous, ptr %gradient, i1 %write.input, i1 %has.bias, i1 %relu, i1 %matrix.gradient,
i32 %rows, i32 %in.channels, i32 %in.length, i32 %out.channels, i32 %out.length, i32 %kernel, i32 %offset,
i32 %gradient.tile.m, i32 %gradient.tile.n, i32 %gradient.tile.k, i32 %previous.tile.m, i32 %previous.tile.n, i32 %previous.tile.k, i32 %threads ) #1 { entry:
%sums = alloca [64 x float], align 4
%bias.sums = alloca [8 x float], align 4
%state.zero = call float @recipe.state.from.u1(i1 false) %lid = add i32 0, 0 %group = call i32 @recipe.cpu.thread.id() %block = add i32 1, 0 %groups = udiv i32 %threads, %block
%in.channels.wide = zext i32 %in.channels to i64 %in.length.wide = zext i32 %in.length to i64 %out.channels.wide = zext i32 %out.channels to i64 %out.length.wide = zext i32 %out.length to i64 %rows.wide = zext i32 %rows to i64 %offset.wide = zext i32 %offset to i64
%in.elements = mul i32 %in.channels, %in.length %in.elements.wide = mul i64 %in.channels.wide, %in.length.wide %out.elements = mul i32 %out.channels, %out.length %out.elements.wide = mul i64 %out.channels.wide, %out.length.wide %is.conv = icmp ne i32 %kernel, 0
%span = select i1 %is.conv, i32 %kernel, i32 1 %window = mul i32 %in.channels, %span %window.wide = zext i32 %window to i64
%gradient.r.total = mul i32 %rows, %out.length
%gradient.matrix.values = mul i32 %out.channels, %window
%gradient.bias.values = select i1 %has.bias, i32 %out.channels, i32 0
%gradient.values = add i32 %gradient.matrix.values, %gradient.bias.values
; Split-K scratch rows are written by different workgroups. Pad each row so no
; two rows share a machine word and a partial store cannot lose a neighbour. The
; base is aligned by the host, so row zero starts on the same boundary.
%gradient.stride.raw = add i32 %gradient.values, 3
%gradient.stride = and i32 %gradient.stride.raw, -4
%gradient.scratch = getelementptr inbounds float, ptr %gradient, i32 104
%gradient.m.short = icmp ult i32 %gradient.tile.m, %window %gradient.m.tile = select i1 %gradient.m.short, i32 %gradient.tile.m, i32 %window %gradient.n.short = icmp ult i32 %gradient.tile.n, %out.channels %gradient.n.tile = select i1 %gradient.n.short, i32 %gradient.tile.n, i32 %out.channels
%gradient.k.short = icmp ult i32 %gradient.tile.k, %gradient.r.total %gradient.k.tile = select i1 %gradient.k.short, i32 %gradient.tile.k, i32 %gradient.r.total
%gradient.m.adjusted = add i32 %window, %gradient.m.tile %gradient.m.numerator = sub i32 %gradient.m.adjusted, 1 %gradient.m.tiles = udiv i32 %gradient.m.numerator, %gradient.m.tile %gradient.n.adjusted = add i32 %out.channels, %gradient.n.tile %gradient.n.numerator = sub i32 %gradient.n.adjusted, 1 %gradient.n.tiles = udiv i32 %gradient.n.numerator, %gradient.n.tile
%gradient.jobs = mul i32 %gradient.m.tiles, %gradient.n.tiles
; The K extent is cut into one contiguous partition per 128
; elements, capped at 32. The count and the
; boundaries are a function of the extent and two program constants. Neither the
; staged tile, the workgroup width, nor the number of compute units appears in
; the formula, so every backend sums the same partials and combines them in the
; same order, while a long K still spreads across enough workgroups to cover the
; device when the output produces few jobs.
%gradient.split.span = select i1 %matrix.gradient, i32 64, i32 128
%gradient.splits.adjusted = add i32 %gradient.r.total, %gradient.split.span
%gradient.splits.numerator = sub i32 %gradient.splits.adjusted, 1
%gradient.splits.raw = udiv i32 %gradient.splits.numerator, %gradient.split.span
%gradient.splits.large = icmp ugt i32 %gradient.splits.raw, 32
%gradient.splits = select i1 %gradient.splits.large, i32 32, i32 %gradient.splits.raw
%gradient.partition = udiv i32 %gradient.r.total, %gradient.splits
%gradient.partition.extra = urem i32 %gradient.r.total, %gradient.splits
%gradient.direct = icmp eq i32 %gradient.splits, 1
%gradient.destination.base = select i1 %gradient.direct, i32 %offset, i32 0
%gradient.destination = select i1 %gradient.direct, ptr %gradient, ptr %gradient.scratch
%gradient.tasks = mul i32 %gradient.jobs, %gradient.splits
br label %gradient.job.loop
gradient.job.loop:
%gradient.task = phi i32 [ %group, %entry ], [ %gradient.task.next, %gradient.job.done ]
%gradient.task.more = icmp ult i32 %gradient.task, %gradient.tasks
br i1 %gradient.task.more, label %gradient.job.step, label %gradient.finish
gradient.job.step:
%gradient.job = udiv i32 %gradient.task, %gradient.splits
%gradient.split = urem i32 %gradient.task, %gradient.splits
%gradient.store.row = mul i32 %gradient.split, %gradient.stride
%gradient.store.offset = add i32 %gradient.destination.base, %gradient.store.row %gradient.store.offset.wide = zext i32 %gradient.store.offset to i64
; Partition p spans [p * q + min(p, r), (p + 1) * q + min(p + 1, r)) for the
; quotient q and remainder r of the extent over the partition count. The products
; never exceed the extent, so the boundaries cannot overflow.
%gradient.split.next = add i32 %gradient.split, 1
%gradient.first.short = icmp ult i32 %gradient.split, %gradient.partition.extra
%gradient.first.extra = select i1 %gradient.first.short, i32 %gradient.split, i32 %gradient.partition.extra
%gradient.first.whole = mul i32 %gradient.split, %gradient.partition
%gradient.r.first = add i32 %gradient.first.whole, %gradient.first.extra
%gradient.limit.short = icmp ult i32 %gradient.split.next, %gradient.partition.extra
%gradient.limit.extra = select i1 %gradient.limit.short, i32 %gradient.split.next, i32 %gradient.partition.extra
%gradient.limit.whole = mul i32 %gradient.split.next, %gradient.partition
%gradient.r.limit = add i32 %gradient.limit.whole, %gradient.limit.extra
%gradient.m.group.short = icmp ult i32 %gradient.m.tiles, 4 %gradient.m.group.limit = select i1 %gradient.m.group.short, i32 %gradient.m.tiles, i32 4 %gradient.group.width = mul i32 %gradient.m.group.limit, %gradient.n.tiles %gradient.group.index = udiv i32 %gradient.job, %gradient.group.width %gradient.m.group.base = mul i32 %gradient.group.index, %gradient.m.group.limit %gradient.m.group.remaining = sub i32 %gradient.m.tiles, %gradient.m.group.base %gradient.m.group.tail = icmp ult i32 %gradient.m.group.remaining, %gradient.m.group.limit %gradient.m.group.count = select i1 %gradient.m.group.tail, i32 %gradient.m.group.remaining, i32 %gradient.m.group.limit %gradient.group.local = urem i32 %gradient.job, %gradient.group.width %gradient.m.group.local = urem i32 %gradient.group.local, %gradient.m.group.count %gradient.m.index = add i32 %gradient.m.group.base, %gradient.m.group.local %gradient.n.index = udiv i32 %gradient.group.local, %gradient.m.group.count %gradient.m.base = mul i32 %gradient.m.index, %gradient.m.tile %gradient.n.base = mul i32 %gradient.n.index, %gradient.n.tile
%gradient.m.remaining = sub i32 %window, %gradient.m.base %gradient.m.partial = icmp ult i32 %gradient.m.remaining, %gradient.m.tile %gradient.m.count = select i1 %gradient.m.partial, i32 %gradient.m.remaining, i32 %gradient.m.tile
%gradient.n.remaining = sub i32 %out.channels, %gradient.n.base %gradient.n.partial = icmp ult i32 %gradient.n.remaining, %gradient.n.tile %gradient.n.count = select i1 %gradient.n.partial, i32 %gradient.n.remaining, i32 %gradient.n.tile
%gradient.m.lanes.adjusted = add i32 %gradient.m.count, 8 %gradient.m.lanes.numerator = sub i32 %gradient.m.lanes.adjusted, 1 %gradient.m.lanes = udiv i32 %gradient.m.lanes.numerator, 8 %gradient.n.lanes.adjusted = add i32 %gradient.n.count, 8 %gradient.n.lanes.numerator = sub i32 %gradient.n.lanes.adjusted, 1 %gradient.n.lanes = udiv i32 %gradient.n.lanes.numerator, 8
; A lane owns one output position; the lanes left over at the same output
; position each own a share of the K chunks inside the accumulator, so a skinny
; output tile still drives the whole workgroup.
%gradient.output.lanes = call i32 @contraction_output_lanes(i32 %gradient.m.lanes, i32 %gradient.n.lanes, i32 %block)
%gradient.k.lanes.raw = udiv i32 %block, %gradient.output.lanes
%gradient.k.lanes.some = icmp ugt i32 %gradient.k.lanes.raw, 0
%gradient.k.lanes = select i1 %gradient.k.lanes.some, i32 %gradient.k.lanes.raw, i32 1
%gradient.active.lanes = mul i32 %gradient.output.lanes, %gradient.k.lanes
%gradient.lane.active = icmp ult i32 %lid, %gradient.active.lanes
%gradient.output.lane.raw = urem i32 %lid, %gradient.output.lanes
%gradient.output.lane = select i1 %gradient.lane.active, i32 %gradient.output.lane.raw, i32 0
%gradient.lane.k.raw = udiv i32 %lid, %gradient.output.lanes
%gradient.lane.k = select i1 %gradient.lane.active, i32 %gradient.lane.k.raw, i32 0
%gradient.lane.owner = icmp eq i32 %gradient.lane.k, 0
%gradient.lane.store = and i1 %gradient.lane.active, %gradient.lane.owner
%gradient.method.store = call i1 @contraction_vector_store_lane(i1 %gradient.lane.store, i32 %lid)
%gradient.lane.n = udiv i32 %gradient.output.lane, %gradient.m.lanes
%gradient.lane.m = urem i32 %gradient.output.lane, %gradient.m.lanes
%gradient.output.m.base = mul i32 %gradient.lane.m, 8 %gradient.output.n.base = mul i32 %gradient.lane.n, 8
%gradient.bias.first = icmp eq i32 %gradient.m.base, 0
%gradient.bias.channel = icmp ult i32 %lid, %gradient.n.count
%gradient.bias.owner = and i1 %gradient.bias.first, %gradient.bias.channel
%gradient.bias.enable = and i1 %has.bias, %gradient.bias.owner
br label %gradient.sum.init.loop gradient.sum.init.loop:
%gradient.sum.init = phi i32 [ 0, %gradient.job.step ], [ %gradient.sum.init.next, %gradient.sum.init.step ] %gradient.sum.init.more = icmp ult i32 %gradient.sum.init, 64 br i1 %gradient.sum.init.more, label %gradient.sum.init.step, label %gradient.tile.loop
gradient.sum.init.step: %gradient.sum.init.ptr = getelementptr [64 x float], ptr %sums, i32 0, i32 %gradient.sum.init store float %state.zero, ptr %gradient.sum.init.ptr, align 4 %gradient.sum.init.next = add i32 %gradient.sum.init, 1 br label %gradient.sum.init.loop gradient.tile.loop:
%gradient.r.base = phi i32 [ %gradient.r.first, %gradient.sum.init.loop ], [ %gradient.r.next, %gradient.tile.done ]
%gradient.r.remaining = sub i32 %gradient.r.limit, %gradient.r.base %gradient.r.partial = icmp ult i32 %gradient.r.remaining, %gradient.k.tile %gradient.r.count = select i1 %gradient.r.partial, i32 %gradient.r.remaining, i32 %gradient.k.tile
%gradient.r.next = add i32 %gradient.r.base, %gradient.r.count
%gradient.r.more = icmp ult i32 %gradient.r.next, %gradient.r.limit
%gradient.r.first.tile = icmp eq i32 %gradient.r.base, %gradient.r.first
%gradient.r.last.tile = xor i1 %gradient.r.more, true
br label %gradient.load.generic.entry
gradient.load.generic.entry:
%gradient.a.project = icmp eq i32 %span, 1
%gradient.a.unit = icmp eq i32 %in.length, 1
%gradient.a.contiguous = and i1 %gradient.a.project, %gradient.a.unit
%gradient.a.fragment.remainder = urem i32 %gradient.m.count, 16
%gradient.a.fragment.full = icmp eq i32 %gradient.a.fragment.remainder, 0
%gradient.a.vector = and i1 %gradient.a.contiguous, %gradient.a.fragment.full
%gradient.a.width = select i1 %gradient.a.vector, i32 16, i32 1
%gradient.a.columns = udiv i32 %gradient.m.count, %gradient.a.width
%gradient.b.unit = icmp eq i32 %out.length, 1
%gradient.b.fragment.remainder = urem i32 %gradient.n.count, 16
%gradient.b.fragment.full = icmp eq i32 %gradient.b.fragment.remainder, 0
%gradient.b.vector = and i1 %gradient.b.unit, %gradient.b.fragment.full
%gradient.b.width = select i1 %gradient.b.vector, i32 16, i32 1
%gradient.b.columns = udiv i32 %gradient.n.count, %gradient.b.width
%gradient.a.count = mul i32 %gradient.a.columns, %gradient.r.count %gradient.b.count = mul i32 %gradient.b.columns, %gradient.r.count %gradient.load.count = add i32 %gradient.a.count, %gradient.b.count br label %gradient.load.loop gradient.load.loop:
%gradient.load = phi i32 [ %lid, %gradient.load.generic.entry ], [ %gradient.load.next, %gradient.load.advance ] %gradient.load.more = icmp ult i32 %gradient.load, %gradient.load.count br i1 %gradient.load.more, label %gradient.load.classify, label %gradient.load.done
gradient.load.classify: %gradient.load.a = icmp ult i32 %gradient.load, %gradient.a.count br i1 %gradient.load.a, label %gradient.load.a.step, label %gradient.load.b.step
gradient.load.a.step: %gradient.a.r = udiv i32 %gradient.load, %gradient.a.columns %gradient.a.column = urem i32 %gradient.load, %gradient.a.columns %gradient.a.m = mul i32 %gradient.a.column, %gradient.a.width %gradient.a.global = add i32 %gradient.r.base, %gradient.a.r
%gradient.a.row = udiv i32 %gradient.a.global, %out.length %gradient.a.position = urem i32 %gradient.a.global, %out.length %gradient.a.row.wide = zext i32 %gradient.a.row to i64 %gradient.a.position.wide = zext i32 %gradient.a.position to i64 %gradient.a.row.base = mul i64 %gradient.a.row.wide, %in.elements.wide %gradient.a.term = add i32 %gradient.m.base, %gradient.a.m %gradient.a.term.wide = zext i32 %gradient.a.term to i64
%gradient.a.tile.index = call i32 @contraction_vector_a_index(i32 %gradient.a.r, i32 %gradient.a.m, i32 %gradient.tile.m, i32 %gradient.tile.k)
br i1 %gradient.a.vector, label %gradient.load.a.vector, label %gradient.load.a.scalar
gradient.load.a.vector:
%gradient.a.vector.index = add i64 %gradient.a.row.base, %gradient.a.term.wide
%gradient.a.vector.source = getelementptr inbounds float, ptr %input, i64 %gradient.a.vector.index
%gradient.a.vector.value = load <16 x float>, ptr %gradient.a.vector.source, align 4
call void @contraction_stage_a_columns(<16 x float> %gradient.a.vector.value, i32 %gradient.a.r, i32 %gradient.a.m, i32 %gradient.tile.m, i32 %gradient.tile.k)
br label %gradient.load.advance
gradient.load.a.scalar:
%gradient.a.value = call float @contraction_input( ptr %input, i64 %gradient.a.row.base, i32 %gradient.a.position, i32 %gradient.a.term, i32 %span, i32 %in.length, i1 %is.conv )
br label %gradient.load.store
gradient.load.b.step: %gradient.b.local = sub i32 %gradient.load, %gradient.a.count %gradient.b.r = udiv i32 %gradient.b.local, %gradient.b.columns %gradient.b.column = urem i32 %gradient.b.local, %gradient.b.columns %gradient.b.n = mul i32 %gradient.b.column, %gradient.b.width %gradient.b.global = add i32 %gradient.r.base, %gradient.b.r
%gradient.b.row = udiv i32 %gradient.b.global, %out.length %gradient.b.position = urem i32 %gradient.b.global, %out.length %gradient.b.filter = add i32 %gradient.n.base, %gradient.b.n
%gradient.b.row.wide = zext i32 %gradient.b.row to i64 %gradient.b.position.wide = zext i32 %gradient.b.position to i64 %gradient.b.filter.wide = zext i32 %gradient.b.filter to i64 %gradient.b.row.base = mul i64 %gradient.b.row.wide, %out.elements.wide %gradient.b.filter.base = mul i64 %gradient.b.filter.wide, %out.length.wide %gradient.b.local.index = add i64 %gradient.b.filter.base, %gradient.b.position.wide %gradient.b.index = add i64 %gradient.b.row.base, %gradient.b.local.index
%gradient.b.model.elements = mul i32 %gradient.tile.m, %gradient.tile.k
%gradient.b.tile.base = call i32 @contraction_state_after_model(i32 %gradient.b.model.elements)
%gradient.b.tile.local = call i32 @contraction_vector_b_index(i32 %gradient.b.r, i32 %gradient.b.n, i32 %gradient.tile.n, i32 %gradient.tile.k) %gradient.b.tile.index = add i32 %gradient.b.tile.base, %gradient.b.tile.local
br i1 %gradient.b.vector, label %gradient.load.b.vector, label %gradient.load.b.scalar
gradient.load.b.vector:
%gradient.b.vector.value = call <16 x float> @contraction_delta_vector16_state(ptr %delta, ptr %output, i64 %gradient.b.index, i1 %relu)
call void @contraction_stage_b_fragment_state(<16 x float> %gradient.b.vector.value, i32 %gradient.b.r, i32 %gradient.b.n, i32 %gradient.tile.m, i32 %gradient.tile.n, i32 %gradient.tile.k)
br label %gradient.load.advance
gradient.load.b.scalar:
%gradient.b.value = call float @contraction_delta_state(ptr %delta, ptr %output, i64 %gradient.b.index, i1 %relu)
%gradient.load.b.ptr = getelementptr float, ptr @contraction_tile_f32, i32 %gradient.b.tile.index store float %gradient.b.value, ptr %gradient.load.b.ptr, align 4
br label %gradient.load.advance
gradient.load.store:
%gradient.load.ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %gradient.a.tile.index store float %gradient.a.value, ptr %gradient.load.ptr, align 4
br label %gradient.load.advance
gradient.load.advance:
%gradient.load.next = add i32 %gradient.load, %block br label %gradient.load.loop gradient.load.done:
%gradient.load.logical.output.edge = or i1 %gradient.m.partial, %gradient.n.partial
%gradient.load.logical.edge = or i1 %gradient.load.logical.output.edge, %gradient.r.partial
%gradient.load.m.edge = icmp ult i32 %gradient.m.count, %gradient.tile.m
%gradient.load.n.edge = icmp ult i32 %gradient.n.count, %gradient.tile.n
%gradient.load.k.edge = icmp ult i32 %gradient.r.count, %gradient.tile.k
%gradient.load.schedule.output.edge = or i1 %gradient.load.m.edge, %gradient.load.n.edge
%gradient.load.schedule.edge = or i1 %gradient.load.schedule.output.edge, %gradient.load.k.edge
%gradient.load.vector.edge = or i1 %gradient.load.schedule.edge, %gradient.load.logical.edge
br i1 %gradient.load.vector.edge, label %gradient.load.zero, label %gradient.load.ready
gradient.load.zero:
call void @contraction_zero_edges_bs(i32 %gradient.m.count, i32 %gradient.n.count, i32 %gradient.r.count, i32 %lid, i32 %block, i32 %gradient.tile.m, i32 %gradient.tile.n, i32 %gradient.tile.k)
br label %gradient.load.ready
gradient.load.ready:

br label %gradient.scalar.ready
gradient.scalar.ready:
call void @contraction_bias_accumulate_state(ptr %bias.sums, ptr %gradient.destination, i1 %gradient.bias.enable, i1 %gradient.r.first.tile, i1 %gradient.r.last.tile, i32 %lid, i32 %block, i32 %gradient.n.base, i32 %gradient.n.count, i32 %gradient.r.count, i32 %out.channels, i32 %window, i32 %gradient.tile.m, i32 %gradient.tile.n, i32 %gradient.tile.k, i32 %gradient.store.offset)
call void @contraction_vector_accumulate_bs(ptr %sums, i1 %gradient.lane.active, i1 %gradient.method.store, i32 %lid, i32 %gradient.lane.k, i32 %gradient.k.lanes, i32 %gradient.output.lane, i32 %gradient.output.lanes, i32 %gradient.output.m.base, i32 %gradient.output.n.base, i32 %gradient.m.count, i32 %gradient.n.count, i32 %gradient.r.count, i32 %gradient.tile.m, i32 %gradient.tile.n, i32 %gradient.tile.k)
br label %gradient.product.done
gradient.product.done:

br i1 %gradient.r.more, label %gradient.tile.done, label %gradient.store.loop gradient.tile.done: br label %gradient.tile.loop
gradient.store.loop:
%gradient.store.register = phi i32 [ 0, %gradient.product.done ], [ %gradient.store.register.next, %gradient.store.next ] %gradient.store.more = icmp ult i32 %gradient.store.register, 64 br i1 %gradient.store.more, label %gradient.store.check, label %gradient.bias.store.check
gradient.store.check: %gradient.store.register.m = urem i32 %gradient.store.register, 8 %gradient.store.register.n = udiv i32 %gradient.store.register, 8 %gradient.store.output.m.raw = call i32 @contraction_vector_output_m(i32 %lid, i32 %gradient.store.register, i32 %gradient.m.lanes) %gradient.store.output.n.raw = call i32 @contraction_vector_output_n(i32 %lid, i32 %gradient.store.register, i32 %gradient.m.lanes) %gradient.store.register.valid = call i1 @contraction_output_register_valid(i32 %gradient.store.register)
%gradient.store.output.m.valid = icmp ult i32 %gradient.store.output.m.raw, %gradient.m.count %gradient.store.output.n.valid = icmp ult i32 %gradient.store.output.n.raw, %gradient.n.count %gradient.store.output.valid = and i1 %gradient.store.output.m.valid, %gradient.store.output.n.valid %gradient.store.lane.active = and i1 %gradient.method.store, %gradient.store.output.valid %gradient.store.active = and i1 %gradient.store.lane.active, %gradient.store.register.valid br i1 %gradient.store.active, label %gradient.store, label %gradient.store.next
gradient.store: %gradient.store.filter = add i32 %gradient.n.base, %gradient.store.output.n.raw %gradient.store.term = add i32 %gradient.m.base, %gradient.store.output.m.raw %gradient.store.filter.wide = zext i32 %gradient.store.filter to i64 %gradient.store.term.wide = zext i32 %gradient.store.term to i64 %gradient.store.filter.base = mul i64 %gradient.store.filter.wide, %window.wide %gradient.store.local = add i64 %gradient.store.filter.base, %gradient.store.term.wide %gradient.store.index = add i64 %gradient.store.offset.wide, %gradient.store.local
%gradient.store.ptr = getelementptr inbounds float, ptr %gradient.destination, i64 %gradient.store.index %gradient.store.sum.ptr = getelementptr [64 x float], ptr %sums, i32 0, i32 %gradient.store.register %gradient.store.sum.wide = load float, ptr %gradient.store.sum.ptr, align 4 store float %gradient.store.sum.wide, ptr %gradient.store.ptr, align 4
br label %gradient.store.next
gradient.store.next: %gradient.store.register.next = add i32 %gradient.store.register, 1 br label %gradient.store.loop gradient.bias.store.check:
br label %gradient.job.done
gradient.job.done: %gradient.task.next = add i32 %gradient.task, %groups br label %gradient.job.loop
gradient.finish:
br i1 %gradient.direct, label %previous.check, label %gradient.reduce.entry
gradient.reduce.entry:
call void @recipe.cpu.barrier()
call void @reduce_rows_state(ptr %gradient.scratch, ptr %gradient, i32 %gradient.splits, i32 %gradient.values, i32 %gradient.stride, i32 0, i32 %offset, i32 %threads)
br label %previous.check
previous.check: br i1 %write.input, label %previous.entry, label %exit previous.entry:
%previous.span.wide = zext i32 %span to i64
%previous.m.total = mul i32 %rows, %in.length %previous.r.total = mul i32 %out.channels, %span
%previous.m.short = icmp ult i32 %previous.tile.m, %previous.m.total %previous.m.tile = select i1 %previous.m.short, i32 %previous.tile.m, i32 %previous.m.total %previous.n.short = icmp ult i32 %previous.tile.n, %in.channels %previous.n.tile = select i1 %previous.n.short, i32 %previous.tile.n, i32 %in.channels
%previous.k.short = icmp ult i32 %previous.tile.k, %previous.r.total %previous.k.tile = select i1 %previous.k.short, i32 %previous.tile.k, i32 %previous.r.total
%previous.m.adjusted = add i32 %previous.m.total, %previous.m.tile %previous.m.numerator = sub i32 %previous.m.adjusted, 1 %previous.m.tiles = udiv i32 %previous.m.numerator, %previous.m.tile %previous.n.adjusted = add i32 %in.channels, %previous.n.tile %previous.n.numerator = sub i32 %previous.n.adjusted, 1 %previous.n.tiles = udiv i32 %previous.n.numerator, %previous.n.tile
%previous.jobs = mul i32 %previous.m.tiles, %previous.n.tiles br label %previous.job.loop previous.job.loop:
%previous.job = phi i32 [ %group, %previous.entry ], [ %previous.job.next, %previous.job.done ] %previous.job.more = icmp ult i32 %previous.job, %previous.jobs br i1 %previous.job.more, label %previous.job.step, label %exit
previous.job.step: %previous.m.group.short = icmp ult i32 %previous.m.tiles, 4 %previous.m.group.limit = select i1 %previous.m.group.short, i32 %previous.m.tiles, i32 4 %previous.group.width = mul i32 %previous.m.group.limit, %previous.n.tiles %previous.group.index = udiv i32 %previous.job, %previous.group.width %previous.m.group.base = mul i32 %previous.group.index, %previous.m.group.limit %previous.m.group.remaining = sub i32 %previous.m.tiles, %previous.m.group.base %previous.m.group.tail = icmp ult i32 %previous.m.group.remaining, %previous.m.group.limit %previous.m.group.count = select i1 %previous.m.group.tail, i32 %previous.m.group.remaining, i32 %previous.m.group.limit %previous.group.local = urem i32 %previous.job, %previous.group.width %previous.m.group.local = urem i32 %previous.group.local, %previous.m.group.count %previous.m.index = add i32 %previous.m.group.base, %previous.m.group.local %previous.n.index = udiv i32 %previous.group.local, %previous.m.group.count %previous.m.base = mul i32 %previous.m.index, %previous.m.tile %previous.n.base = mul i32 %previous.n.index, %previous.n.tile
%previous.m.remaining = sub i32 %previous.m.total, %previous.m.base %previous.m.partial = icmp ult i32 %previous.m.remaining, %previous.m.tile %previous.m.count = select i1 %previous.m.partial, i32 %previous.m.remaining, i32 %previous.m.tile
%previous.n.remaining = sub i32 %in.channels, %previous.n.base %previous.n.partial = icmp ult i32 %previous.n.remaining, %previous.n.tile %previous.n.count = select i1 %previous.n.partial, i32 %previous.n.remaining, i32 %previous.n.tile
%previous.m.lanes.adjusted = add i32 %previous.m.count, 8 %previous.m.lanes.numerator = sub i32 %previous.m.lanes.adjusted, 1 %previous.m.lanes = udiv i32 %previous.m.lanes.numerator, 8 %previous.n.lanes.adjusted = add i32 %previous.n.count, 8 %previous.n.lanes.numerator = sub i32 %previous.n.lanes.adjusted, 1 %previous.n.lanes = udiv i32 %previous.n.lanes.numerator, 8
%previous.lanes = call i32 @contraction_output_lanes(i32 %previous.m.lanes, i32 %previous.n.lanes, i32 %block)
%previous.k.lanes.raw = udiv i32 %block, %previous.lanes
%previous.k.lanes.some = icmp ugt i32 %previous.k.lanes.raw, 0
%previous.k.lanes = select i1 %previous.k.lanes.some, i32 %previous.k.lanes.raw, i32 1
%previous.active.lanes = mul i32 %previous.lanes, %previous.k.lanes
%previous.lane.active = icmp ult i32 %lid, %previous.active.lanes
%previous.output.lane.raw = urem i32 %lid, %previous.lanes
%previous.output.lane = select i1 %previous.lane.active, i32 %previous.output.lane.raw, i32 0
%previous.lane.k.raw = udiv i32 %lid, %previous.lanes
%previous.lane.k = select i1 %previous.lane.active, i32 %previous.lane.k.raw, i32 0
%previous.lane.owner = icmp eq i32 %previous.lane.k, 0
%previous.lane.store = and i1 %previous.lane.active, %previous.lane.owner
%previous.method.store = call i1 @contraction_vector_store_lane(i1 %previous.lane.store, i32 %lid)
%previous.lane.n = udiv i32 %previous.output.lane, %previous.m.lanes %previous.lane.m = urem i32 %previous.output.lane, %previous.m.lanes
%previous.output.m.base = mul i32 %previous.lane.m, 8 %previous.output.n.base = mul i32 %previous.lane.n, 8 br label %previous.sum.init.loop previous.sum.init.loop:
%previous.sum.init = phi i32 [ 0, %previous.job.step ], [ %previous.sum.init.next, %previous.sum.init.step ] %previous.sum.init.more = icmp ult i32 %previous.sum.init, 64 br i1 %previous.sum.init.more, label %previous.sum.init.step, label %previous.tile.loop
previous.sum.init.step: %previous.sum.init.ptr = getelementptr [64 x float], ptr %sums, i32 0, i32 %previous.sum.init store float %state.zero, ptr %previous.sum.init.ptr, align 4 %previous.sum.init.next = add i32 %previous.sum.init, 1 br label %previous.sum.init.loop previous.tile.loop:
%previous.r.base = phi i32 [ 0, %previous.sum.init.loop ], [ %previous.r.next, %previous.tile.done ]
%previous.r.remaining = sub i32 %previous.r.total, %previous.r.base %previous.r.partial = icmp ult i32 %previous.r.remaining, %previous.k.tile %previous.r.count = select i1 %previous.r.partial, i32 %previous.r.remaining, i32 %previous.k.tile
%previous.a.project = icmp eq i32 %span, 1 %previous.a.unit = icmp eq i32 %out.length, 1 %previous.a.contiguous = and i1 %previous.a.project, %previous.a.unit
%previous.a.fragment.remainder = urem i32 %previous.r.count, 16 %previous.a.fragment.full = icmp eq i32 %previous.a.fragment.remainder, 0 %previous.a.vector = and i1 %previous.a.contiguous, %previous.a.fragment.full
%previous.a.width = select i1 %previous.a.vector, i32 16, i32 1 %previous.a.columns = udiv i32 %previous.r.count, %previous.a.width
%previous.b.fragment.remainder = urem i32 %previous.n.count, 16 %previous.b.fragment.full = icmp eq i32 %previous.b.fragment.remainder, 0 %previous.b.vector = and i1 %previous.a.project, %previous.b.fragment.full
%previous.b.width = select i1 %previous.b.vector, i32 16, i32 1 %previous.b.columns = udiv i32 %previous.n.count, %previous.b.width
%previous.a.count = mul i32 %previous.m.count, %previous.a.columns %previous.b.count = mul i32 %previous.r.count, %previous.b.columns %previous.load.count = add i32 %previous.a.count, %previous.b.count br label %previous.load.loop previous.load.loop:
%previous.load = phi i32 [ %lid, %previous.tile.loop ], [ %previous.load.next, %previous.load.advance ] %previous.load.more = icmp ult i32 %previous.load, %previous.load.count br i1 %previous.load.more, label %previous.load.classify, label %previous.load.done
previous.load.classify: %previous.load.a = icmp ult i32 %previous.load, %previous.a.count br i1 %previous.load.a, label %previous.load.a.step, label %previous.load.b.step
previous.load.a.step: %previous.a.m = udiv i32 %previous.load, %previous.a.columns %previous.a.column = urem i32 %previous.load, %previous.a.columns %previous.a.r = mul i32 %previous.a.column, %previous.a.width %previous.a.term = add i32 %previous.r.base, %previous.a.r %previous.a.term.wide = zext i32 %previous.a.term to i64
%previous.a.filter = udiv i32 %previous.a.term, %span %previous.a.kernel = urem i32 %previous.a.term, %span %previous.a.global = add i32 %previous.m.base, %previous.a.m %previous.a.row = udiv i32 %previous.a.global, %in.length %previous.a.position = urem i32 %previous.a.global, %in.length
%previous.a.low = icmp uge i32 %previous.a.position, %previous.a.kernel %previous.a.position.raw = sub i32 %previous.a.position, %previous.a.kernel %previous.a.high = icmp ult i32 %previous.a.position.raw, %out.length %previous.a.valid = and i1 %previous.a.low, %previous.a.high
%previous.a.position.safe = select i1 %previous.a.valid, i32 %previous.a.position.raw, i32 0 %previous.a.row.wide = zext i32 %previous.a.row to i64 %previous.a.filter.wide = zext i32 %previous.a.filter to i64 %previous.a.position.safe.wide = zext i32 %previous.a.position.safe to i64 %previous.a.row.base = mul i64 %previous.a.row.wide, %out.elements.wide %previous.a.filter.base = mul i64 %previous.a.filter.wide, %out.length.wide
%previous.a.local = add i64 %previous.a.filter.base, %previous.a.position.safe.wide %previous.a.index = add i64 %previous.a.row.base, %previous.a.local %previous.a.tile.index = call i32 @contraction_vector_a_index(i32 %previous.a.r, i32 %previous.a.m, i32 %previous.tile.m, i32 %previous.tile.k)
br i1 %previous.a.vector, label %previous.load.a.vector, label %previous.load.a.scalar
previous.load.a.vector:
%previous.a.vector.delta = getelementptr inbounds float, ptr %delta, i64 %previous.a.index
%previous.a.vector.output = getelementptr inbounds float, ptr %output, i64 %previous.a.index
%previous.a.vector.delta.value = load <16 x float>, ptr %previous.a.vector.delta, align 4
%previous.a.vector.output.value = load <16 x float>, ptr %previous.a.vector.output, align 4
call void @contraction_stage_delta_a_fragment_state(<16 x float> %previous.a.vector.delta.value, <16 x float> %previous.a.vector.output.value, i1 %relu, i32 %previous.a.r, i32 %previous.a.m, i32 %previous.tile.m, i32 %previous.tile.k)
br label %previous.load.advance
previous.load.a.scalar:
%previous.a.raw = call float @contraction_delta_state(ptr %delta, ptr %output, i64 %previous.a.index, i1 %relu)
%previous.a.zero = call float @recipe.state.from.u1(i1 false)
%previous.a.value = select i1 %previous.a.valid, float %previous.a.raw, float %previous.a.zero
%previous.load.a.ptr = getelementptr float, ptr @contraction_tile_f32, i32 %previous.a.tile.index store float %previous.a.value, ptr %previous.load.a.ptr, align 4
br label %previous.load.advance
previous.load.b.step: %previous.b.local = sub i32 %previous.load, %previous.a.count %previous.b.r = udiv i32 %previous.b.local, %previous.b.columns %previous.b.column = urem i32 %previous.b.local, %previous.b.columns %previous.b.n = mul i32 %previous.b.column, %previous.b.width %previous.b.term = add i32 %previous.r.base, %previous.b.r
%previous.b.filter = udiv i32 %previous.b.term, %span %previous.b.kernel = urem i32 %previous.b.term, %span %previous.b.channel = add i32 %previous.n.base, %previous.b.n %previous.b.filter.wide = zext i32 %previous.b.filter to i64 %previous.b.channel.wide = zext i32 %previous.b.channel to i64 %previous.b.kernel.wide = zext i32 %previous.b.kernel to i64 %previous.b.filter.base = mul i64 %previous.b.filter.wide, %window.wide
%previous.b.channel.base = mul i64 %previous.b.channel.wide, %previous.span.wide %previous.b.channel.local = add i64 %previous.b.channel.base, %previous.b.kernel.wide %previous.b.index = add i64 %previous.b.filter.base, %previous.b.channel.local
%previous.a.state.elements = mul i32 %previous.tile.m, %previous.tile.k
%previous.b.tile.base = call i32 @contraction_model_after_state(i32 %previous.a.state.elements)
%previous.b.tile.local = call i32 @contraction_vector_b_index(i32 %previous.b.r, i32 %previous.b.n, i32 %previous.tile.n, i32 %previous.tile.k) %previous.b.tile.index = add i32 %previous.b.tile.base, %previous.b.tile.local
br i1 %previous.b.vector, label %previous.load.b.vector, label %previous.load.b.scalar
previous.load.b.vector:
%previous.b.vector.source = getelementptr inbounds float, ptr %weights, i64 %previous.b.index
%previous.b.vector.value = load <16 x float>, ptr %previous.b.vector.source, align 4
call void @contraction_stage_b_fragment_after_state(<16 x float> %previous.b.vector.value, i32 %previous.b.r, i32 %previous.b.n, i32 %previous.tile.m, i32 %previous.tile.n, i32 %previous.tile.k)
br label %previous.load.advance
previous.load.b.scalar:
%previous.b.ptr = getelementptr inbounds float, ptr %weights, i64 %previous.b.index
%previous.b.value = load float, ptr %previous.b.ptr, align 4
br label %previous.load.store
previous.load.store:
%previous.load.ptr = getelementptr [0 x float], ptr @contraction_tile_f32, i32 0, i32 %previous.b.tile.index store float %previous.b.value, ptr %previous.load.ptr, align 4
br label %previous.load.advance
previous.load.advance:
%previous.load.next = add i32 %previous.load, %block br label %previous.load.loop previous.load.done:
%previous.load.logical.output.edge = or i1 %previous.m.partial, %previous.n.partial
%previous.load.logical.edge = or i1 %previous.load.logical.output.edge, %previous.r.partial
%previous.load.m.edge = icmp ult i32 %previous.m.count, %previous.tile.m
%previous.load.n.edge = icmp ult i32 %previous.n.count, %previous.tile.n
%previous.load.k.edge = icmp ult i32 %previous.r.count, %previous.tile.k
%previous.load.schedule.output.edge = or i1 %previous.load.m.edge, %previous.load.n.edge
%previous.load.schedule.edge = or i1 %previous.load.schedule.output.edge, %previous.load.k.edge
%previous.load.vector.edge = or i1 %previous.load.schedule.edge, %previous.load.logical.edge
br i1 %previous.load.vector.edge, label %previous.load.zero, label %previous.load.ready
previous.load.zero:
call void @contraction_zero_edges_as(i32 %previous.m.count, i32 %previous.n.count, i32 %previous.r.count, i32 %lid, i32 %block, i32 %previous.tile.m, i32 %previous.tile.n, i32 %previous.tile.k)
br label %previous.load.ready
previous.load.ready:

call void @contraction_vector_accumulate_as(ptr %sums, i1 %previous.lane.active, i1 %previous.method.store, i32 %lid, i32 %previous.lane.k, i32 %previous.k.lanes, i32 %previous.output.lane, i32 %previous.lanes, i32 %previous.output.m.base, i32 %previous.output.n.base, i32 %previous.m.count, i32 %previous.n.count, i32 %previous.r.count, i32 %previous.tile.m, i32 %previous.tile.n, i32 %previous.tile.k) 
%previous.r.next = add i32 %previous.r.base, %previous.r.count %previous.r.more = icmp ult i32 %previous.r.next, %previous.r.total br i1 %previous.r.more, label %previous.tile.done, label %previous.store.loop previous.tile.done: br label %previous.tile.loop previous.store.loop:
%previous.store.register = phi i32 [ 0, %previous.load.ready ], [ %previous.store.register.next, %previous.store.next ] %previous.store.more = icmp ult i32 %previous.store.register, 64 br i1 %previous.store.more, label %previous.store.check, label %previous.job.done
previous.store.check: %previous.store.output.m.raw = call i32 @contraction_vector_output_m(i32 %lid, i32 %previous.store.register, i32 %previous.m.lanes) %previous.store.output.n.raw = call i32 @contraction_vector_output_n(i32 %lid, i32 %previous.store.register, i32 %previous.m.lanes) %previous.store.register.valid = call i1 @contraction_output_register_valid(i32 %previous.store.register)
%previous.store.output.m.valid = icmp ult i32 %previous.store.output.m.raw, %previous.m.count %previous.store.output.n.valid = icmp ult i32 %previous.store.output.n.raw, %previous.n.count %previous.store.output.valid = and i1 %previous.store.output.m.valid, %previous.store.output.n.valid %previous.lane.output.active = and i1 %previous.method.store, %previous.store.output.valid %previous.store.active = and i1 %previous.lane.output.active, %previous.store.register.valid br i1 %previous.store.active, label %previous.store, label %previous.store.next
previous.store: %previous.store.m.global = add i32 %previous.m.base, %previous.store.output.m.raw %previous.store.channel = add i32 %previous.n.base, %previous.store.output.n.raw %previous.store.m.global.wide = zext i32 %previous.store.m.global to i64 %previous.store.channel.wide = zext i32 %previous.store.channel to i64 %previous.store.row.wide = udiv i64 %previous.store.m.global.wide, %in.length.wide %previous.store.position.wide = urem i64 %previous.store.m.global.wide, %in.length.wide
%previous.store.row.base = mul i64 %previous.store.row.wide, %in.elements.wide %previous.store.channel.base = mul i64 %previous.store.channel.wide, %in.length.wide %previous.store.local = add i64 %previous.store.channel.base, %previous.store.position.wide %previous.store.index = add i64 %previous.store.row.base, %previous.store.local %previous.store.ptr = getelementptr inbounds float, ptr %previous, i64 %previous.store.index
%previous.store.old = load float, ptr %previous.store.ptr, align 4 %previous.store.sum.ptr = getelementptr [64 x float], ptr %sums, i32 0, i32 %previous.store.register %previous.store.sum.wide = load float, ptr %previous.store.sum.ptr, align 4 %previous.store.value = call float @recipe.state.add(float %previous.store.old, float %previous.store.sum.wide) store float %previous.store.value, ptr %previous.store.ptr, align 4 br label %previous.store.next
previous.store.next: %previous.store.register.next = add i32 %previous.store.register, 1 br label %previous.store.loop previous.job.done: %previous.job.next = add i32 %previous.job, %groups br label %previous.job.loop exit: ret void }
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
!5 = distinct !{!5, !1}@recipe.cpu.thread = internal thread_local global i32 0, align 4
@recipe.cpu.barrier.context = internal thread_local global ptr null, align 4
@recipe.cpu.barrier.wait = internal thread_local global ptr null, align 4
@recipe.cpu.clock.read = internal thread_local global ptr null, align 4
define  void @recipe_model_thread(i32 %thread, ptr %context, ptr %wait, ptr %clock) #0 { entry: store i32 %thread, ptr @recipe.cpu.thread, align 4 store ptr %context, ptr @recipe.cpu.barrier.context, align 4 store ptr %wait, ptr @recipe.cpu.barrier.wait, align 4 store ptr %clock, ptr @recipe.cpu.clock.read, align 4 ret void }
define internal i32 @recipe.cpu.thread.id() #1 { entry: %thread = load i32, ptr @recipe.cpu.thread, align 4 ret i32 %thread }
define internal void @recipe.cpu.barrier() #1 { entry: %context = load ptr, ptr @recipe.cpu.barrier.context, align 4 %wait = load ptr, ptr @recipe.cpu.barrier.wait, align 4 call void %wait(ptr %context) ret void }
define internal i64 @recipe.cpu.clock() #1 { entry: %read = load ptr, ptr @recipe.cpu.clock.read, align 4 %now = call i64 %read() ret i64 %now }







define internal i1 @recipe.int8.dots() #1 { entry: ret i1 true }
define internal i32 @recipe.dot4.su(i32 %a, i32 %b) #1 { entry:
%a0.s = lshr i32 %a, 0
%a0 = and i32 %a0.s, 255
%b0.s = shl i32 %b, 24
%b0 = ashr i32 %b0.s, 24
%p0 = mul i32 %a0, %b0
%s0 = add i32 0, %p0
%a1.s = lshr i32 %a, 8
%a1 = and i32 %a1.s, 255
%b1.s = shl i32 %b, 16
%b1 = ashr i32 %b1.s, 24
%p1 = mul i32 %a1, %b1
%s1 = add i32 %s0, %p1
%a2.s = lshr i32 %a, 16
%a2 = and i32 %a2.s, 255
%b2.s = shl i32 %b, 8
%b2 = ashr i32 %b2.s, 24
%p2 = mul i32 %a2, %b2
%s2 = add i32 %s1, %p2
%a3.s = lshr i32 %a, 24
%a3 = and i32 %a3.s, 255
%b3.s = shl i32 %b, 0
%b3 = ashr i32 %b3.s, 24
%p3 = mul i32 %a3, %b3
%s3 = add i32 %s2, %p3
ret i32 %s3
}
define internal i32 @recipe.dot4.ss(i32 %a, i32 %b) #1 { entry:
%a0.s = shl i32 %a, 24
%a0 = ashr i32 %a0.s, 24
%b0.s = shl i32 %b, 24
%b0 = ashr i32 %b0.s, 24
%p0 = mul i32 %a0, %b0
%s0 = add i32 0, %p0
%a1.s = shl i32 %a, 16
%a1 = ashr i32 %a1.s, 24
%b1.s = shl i32 %b, 16
%b1 = ashr i32 %b1.s, 24
%p1 = mul i32 %a1, %b1
%s1 = add i32 %s0, %p1
%a2.s = shl i32 %a, 8
%a2 = ashr i32 %a2.s, 24
%b2.s = shl i32 %b, 8
%b2 = ashr i32 %b2.s, 24
%p2 = mul i32 %a2, %b2
%s2 = add i32 %s1, %p2
%a3.s = shl i32 %a, 0
%a3 = ashr i32 %a3.s, 24
%b3.s = shl i32 %b, 0
%b3 = ashr i32 %b3.s, 24
%p3 = mul i32 %a3, %b3
%s3 = add i32 %s2, %p3
ret i32 %s3
}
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
define internal float @recipe.q4k.slice(ptr %weights, i64 %offset, ptr %q8, i32 %slice) #1 { entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.ptr = getelementptr i8, ptr %block, i64 0
%d.bits = load half, ptr %d.ptr, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%dmin.ptr = getelementptr i8, ptr %block, i64 2
%dmin.bits = load half, ptr %dmin.ptr, align 2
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
%scale.ptr = getelementptr i8, ptr %block, i64 %scale.offset
%scale.byte = load i8, ptr %scale.ptr, align 1
%other.ptr = getelementptr i8, ptr %block, i64 %other.offset
%other.byte = load i8, ptr %other.ptr, align 1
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
%minimum.high.ptr = getelementptr i8, ptr %block, i64 %minimum.high.offset
%minimum.high.byte = load i8, ptr %minimum.high.ptr, align 1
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
%q8.block = getelementptr i8, ptr %q8, i64 %q8.offset
%q8.d.state = load float, ptr %q8.block, align 4
%dot.zero = add i32 0, 0
%q8.zero = add i32 0, 0
%w0.q4.offset = add i64 %q4.base.half, 0
%w0.q4.ptr = getelementptr i8, ptr %block, i64 %w0.q4.offset
%w0.q4.word = load i32, ptr %w0.q4.ptr, align 2
%w0.q4.shifted = lshr i32 %w0.q4.word, %q4.shift
%w0.q4.codes = and i32 %w0.q4.shifted, 252645135
%w0.q8.offset = add i64 %q8.half.offset, 4
%w0.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w0.q8.offset
%w0.q8.word = load i32, ptr %w0.q8.ptr, align 4
%w0.dot = call i32 @recipe.dot4.su(i32 %w0.q4.codes, i32 %w0.q8.word)
%w0.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w0.q8.word)
%w0.dot.sum = add i32 %dot.zero, %w0.dot
%w0.q8.sum = add i32 %q8.zero, %w0.sum
%w1.q4.offset = add i64 %q4.base.half, 4
%w1.q4.ptr = getelementptr i8, ptr %block, i64 %w1.q4.offset
%w1.q4.word = load i32, ptr %w1.q4.ptr, align 2
%w1.q4.shifted = lshr i32 %w1.q4.word, %q4.shift
%w1.q4.codes = and i32 %w1.q4.shifted, 252645135
%w1.q8.offset = add i64 %q8.half.offset, 8
%w1.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w1.q8.offset
%w1.q8.word = load i32, ptr %w1.q8.ptr, align 4
%w1.dot = call i32 @recipe.dot4.su(i32 %w1.q4.codes, i32 %w1.q8.word)
%w1.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w1.q8.word)
%w1.dot.sum = add i32 %w0.dot.sum, %w1.dot
%w1.q8.sum = add i32 %w0.q8.sum, %w1.sum
%w2.q4.offset = add i64 %q4.base.half, 8
%w2.q4.ptr = getelementptr i8, ptr %block, i64 %w2.q4.offset
%w2.q4.word = load i32, ptr %w2.q4.ptr, align 2
%w2.q4.shifted = lshr i32 %w2.q4.word, %q4.shift
%w2.q4.codes = and i32 %w2.q4.shifted, 252645135
%w2.q8.offset = add i64 %q8.half.offset, 12
%w2.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w2.q8.offset
%w2.q8.word = load i32, ptr %w2.q8.ptr, align 4
%w2.dot = call i32 @recipe.dot4.su(i32 %w2.q4.codes, i32 %w2.q8.word)
%w2.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w2.q8.word)
%w2.dot.sum = add i32 %w1.dot.sum, %w2.dot
%w2.q8.sum = add i32 %w1.q8.sum, %w2.sum
%w3.q4.offset = add i64 %q4.base.half, 12
%w3.q4.ptr = getelementptr i8, ptr %block, i64 %w3.q4.offset
%w3.q4.word = load i32, ptr %w3.q4.ptr, align 2
%w3.q4.shifted = lshr i32 %w3.q4.word, %q4.shift
%w3.q4.codes = and i32 %w3.q4.shifted, 252645135
%w3.q8.offset = add i64 %q8.half.offset, 16
%w3.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w3.q8.offset
%w3.q8.word = load i32, ptr %w3.q8.ptr, align 4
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
define internal float @recipe.q6k.slice(ptr %weights, i64 %offset, ptr %q8, i32 %slice) #1 { entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.ptr = getelementptr i8, ptr %block, i64 208
%d.bits = load half, ptr %d.ptr, align 2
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
%q8.block = getelementptr i8, ptr %q8, i64 %q8.offset
%q8.d.state = load float, ptr %q8.block, align 4
%scale.offset = add i32 %slice, 192
%scale.offset.wide = zext i32 %scale.offset to i64
%scale.ptr = getelementptr i8, ptr %block, i64 %scale.offset.wide
%scale.byte = load i8, ptr %scale.ptr, align 1
%scale = sext i8 %scale.byte to i32
%scale.state = call float @recipe.state.from.s32(i32 %scale)
%half.offset = mul i64 %half.wide, 16
%half.ql.base = add i64 %ql.base, %half.offset
%half.qh.base = add i64 %qh.base, %half.offset
%q8.half.offset = mul i64 %half.wide, 16
%dot.zero = add i32 0, 0
%q8.zero = add i32 0, 0
%w0.ql.offset = add i64 %half.ql.base, 0
%w0.ql.ptr = getelementptr i8, ptr %block, i64 %w0.ql.offset
%w0.ql = load i32, ptr %w0.ql.ptr, align 2
%w0.ql.shifted = lshr i32 %w0.ql, %ql.shift
%w0.ql.codes = and i32 %w0.ql.shifted, 252645135
%w0.qh.offset = add i64 %half.qh.base, 0
%w0.qh.ptr = getelementptr i8, ptr %block, i64 %w0.qh.offset
%w0.qh = load i32, ptr %w0.qh.ptr, align 2
%w0.qh.shifted = lshr i32 %w0.qh, %qh.shift
%w0.qh.codes = and i32 %w0.qh.shifted, 50529027
%w0.qh.bits = shl i32 %w0.qh.codes, 4
%w0.codes = or i32 %w0.ql.codes, %w0.qh.bits
%w0.q8.offset = add i64 %q8.half.offset, 4
%w0.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w0.q8.offset
%w0.q8 = load i32, ptr %w0.q8.ptr, align 4
%w0.dot.raw = call i32 @recipe.dot4.su(i32 %w0.codes, i32 %w0.q8)
%w0.sum.raw = call i32 @recipe.dot4.su(i32 16843009, i32 %w0.q8)
%w0.dot.sum = add i32 %dot.zero, %w0.dot.raw
%w0.q8.sum = add i32 %q8.zero, %w0.sum.raw
%w1.ql.offset = add i64 %half.ql.base, 4
%w1.ql.ptr = getelementptr i8, ptr %block, i64 %w1.ql.offset
%w1.ql = load i32, ptr %w1.ql.ptr, align 2
%w1.ql.shifted = lshr i32 %w1.ql, %ql.shift
%w1.ql.codes = and i32 %w1.ql.shifted, 252645135
%w1.qh.offset = add i64 %half.qh.base, 4
%w1.qh.ptr = getelementptr i8, ptr %block, i64 %w1.qh.offset
%w1.qh = load i32, ptr %w1.qh.ptr, align 2
%w1.qh.shifted = lshr i32 %w1.qh, %qh.shift
%w1.qh.codes = and i32 %w1.qh.shifted, 50529027
%w1.qh.bits = shl i32 %w1.qh.codes, 4
%w1.codes = or i32 %w1.ql.codes, %w1.qh.bits
%w1.q8.offset = add i64 %q8.half.offset, 8
%w1.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w1.q8.offset
%w1.q8 = load i32, ptr %w1.q8.ptr, align 4
%w1.dot.raw = call i32 @recipe.dot4.su(i32 %w1.codes, i32 %w1.q8)
%w1.sum.raw = call i32 @recipe.dot4.su(i32 16843009, i32 %w1.q8)
%w1.dot.sum = add i32 %w0.dot.sum, %w1.dot.raw
%w1.q8.sum = add i32 %w0.q8.sum, %w1.sum.raw
%w2.ql.offset = add i64 %half.ql.base, 8
%w2.ql.ptr = getelementptr i8, ptr %block, i64 %w2.ql.offset
%w2.ql = load i32, ptr %w2.ql.ptr, align 2
%w2.ql.shifted = lshr i32 %w2.ql, %ql.shift
%w2.ql.codes = and i32 %w2.ql.shifted, 252645135
%w2.qh.offset = add i64 %half.qh.base, 8
%w2.qh.ptr = getelementptr i8, ptr %block, i64 %w2.qh.offset
%w2.qh = load i32, ptr %w2.qh.ptr, align 2
%w2.qh.shifted = lshr i32 %w2.qh, %qh.shift
%w2.qh.codes = and i32 %w2.qh.shifted, 50529027
%w2.qh.bits = shl i32 %w2.qh.codes, 4
%w2.codes = or i32 %w2.ql.codes, %w2.qh.bits
%w2.q8.offset = add i64 %q8.half.offset, 12
%w2.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w2.q8.offset
%w2.q8 = load i32, ptr %w2.q8.ptr, align 4
%w2.dot.raw = call i32 @recipe.dot4.su(i32 %w2.codes, i32 %w2.q8)
%w2.sum.raw = call i32 @recipe.dot4.su(i32 16843009, i32 %w2.q8)
%w2.dot.sum = add i32 %w1.dot.sum, %w2.dot.raw
%w2.q8.sum = add i32 %w1.q8.sum, %w2.sum.raw
%w3.ql.offset = add i64 %half.ql.base, 12
%w3.ql.ptr = getelementptr i8, ptr %block, i64 %w3.ql.offset
%w3.ql = load i32, ptr %w3.ql.ptr, align 2
%w3.ql.shifted = lshr i32 %w3.ql, %ql.shift
%w3.ql.codes = and i32 %w3.ql.shifted, 252645135
%w3.qh.offset = add i64 %half.qh.base, 12
%w3.qh.ptr = getelementptr i8, ptr %block, i64 %w3.qh.offset
%w3.qh = load i32, ptr %w3.qh.ptr, align 2
%w3.qh.shifted = lshr i32 %w3.qh, %qh.shift
%w3.qh.codes = and i32 %w3.qh.shifted, 50529027
%w3.qh.bits = shl i32 %w3.qh.codes, 4
%w3.codes = or i32 %w3.ql.codes, %w3.qh.bits
%w3.q8.offset = add i64 %q8.half.offset, 16
%w3.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w3.q8.offset
%w3.q8 = load i32, ptr %w3.q8.ptr, align 4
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
define internal float @recipe.block32.slice(i32 %kind, ptr %weights, i64 %offset, ptr %q8, i32 %slice) #1 { entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.bits = load half, ptr %block, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%half.wide = zext i32 %slice to i64
%q8.half.offset = mul i64 %half.wide, 16
%q8.d.state = load float, ptr %q8, align 4
%nibble.shift = mul i32 %slice, 4
%byte.half = mul i64 %half.wide, 16
%is.iq4 = icmp eq i32 %kind, 1
%is.q41 = icmp eq i32 %kind, 3
%is.q80 = icmp eq i32 %kind, 4
%data.q41 = select i1 %is.q41, i64 4, i64 2
%data.base = select i1 %is.q80, i64 %byte.half, i64 0
%data = add i64 %data.q41, %data.base
%m.ptr = getelementptr i8, ptr %block, i64 2
%m.bits = load half, ptr %m.ptr, align 2
%m.loaded = call float @recipe.state.from.f16(half %m.bits)
%zero = call float @recipe.state.from.u1(i1 false)
%m = select i1 %is.q41, float %m.loaded, float %zero
%dot.zero = add i32 0, 0
%q8.zero = add i32 0, 0
%w0.offset = add i64 %data, 0
%w0.ptr = getelementptr i8, ptr %block, i64 %w0.offset
%w0.word = load i32, ptr %w0.ptr, align 2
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
%w0.q8.ptr = getelementptr i8, ptr %q8, i64 %w0.q8.offset
%w0.q8 = load i32, ptr %w0.q8.ptr, align 4
%w0.dot.iq4 = call i32 @recipe.dot4.ss(i32 %w0.levels, i32 %w0.q8)
%w0.dot.q80 = call i32 @recipe.dot4.ss(i32 %w0.word, i32 %w0.q8)
%w0.dot.q4 = call i32 @recipe.dot4.su(i32 %w0.codes, i32 %w0.q8)
%w0.dot.signed = select i1 %is.q80, i32 %w0.dot.q80, i32 %w0.dot.q4
%w0.dot = select i1 %is.iq4, i32 %w0.dot.iq4, i32 %w0.dot.signed
%w0.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w0.q8)
%w0.dot.acc = add i32 %dot.zero, %w0.dot
%w0.q8.acc = add i32 %q8.zero, %w0.sum
%w1.offset = add i64 %data, 4
%w1.ptr = getelementptr i8, ptr %block, i64 %w1.offset
%w1.word = load i32, ptr %w1.ptr, align 2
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
%w1.q8.ptr = getelementptr i8, ptr %q8, i64 %w1.q8.offset
%w1.q8 = load i32, ptr %w1.q8.ptr, align 4
%w1.dot.iq4 = call i32 @recipe.dot4.ss(i32 %w1.levels, i32 %w1.q8)
%w1.dot.q80 = call i32 @recipe.dot4.ss(i32 %w1.word, i32 %w1.q8)
%w1.dot.q4 = call i32 @recipe.dot4.su(i32 %w1.codes, i32 %w1.q8)
%w1.dot.signed = select i1 %is.q80, i32 %w1.dot.q80, i32 %w1.dot.q4
%w1.dot = select i1 %is.iq4, i32 %w1.dot.iq4, i32 %w1.dot.signed
%w1.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w1.q8)
%w1.dot.acc = add i32 %w0.dot.acc, %w1.dot
%w1.q8.acc = add i32 %w0.q8.acc, %w1.sum
%w2.offset = add i64 %data, 8
%w2.ptr = getelementptr i8, ptr %block, i64 %w2.offset
%w2.word = load i32, ptr %w2.ptr, align 2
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
%w2.q8.ptr = getelementptr i8, ptr %q8, i64 %w2.q8.offset
%w2.q8 = load i32, ptr %w2.q8.ptr, align 4
%w2.dot.iq4 = call i32 @recipe.dot4.ss(i32 %w2.levels, i32 %w2.q8)
%w2.dot.q80 = call i32 @recipe.dot4.ss(i32 %w2.word, i32 %w2.q8)
%w2.dot.q4 = call i32 @recipe.dot4.su(i32 %w2.codes, i32 %w2.q8)
%w2.dot.signed = select i1 %is.q80, i32 %w2.dot.q80, i32 %w2.dot.q4
%w2.dot = select i1 %is.iq4, i32 %w2.dot.iq4, i32 %w2.dot.signed
%w2.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w2.q8)
%w2.dot.acc = add i32 %w1.dot.acc, %w2.dot
%w2.q8.acc = add i32 %w1.q8.acc, %w2.sum
%w3.offset = add i64 %data, 12
%w3.ptr = getelementptr i8, ptr %block, i64 %w3.offset
%w3.word = load i32, ptr %w3.ptr, align 2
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
%w3.q8.ptr = getelementptr i8, ptr %q8, i64 %w3.q8.offset
%w3.q8 = load i32, ptr %w3.q8.ptr, align 4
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
define internal i64 @recipe.q4k.ints(ptr %weights, i64 %offset, ptr %q8, i32 %slice) #1 { entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.ptr = getelementptr i8, ptr %block, i64 0
%d.bits = load half, ptr %d.ptr, align 2
%d = call float @recipe.state.from.f16(half %d.bits)
%dmin.ptr = getelementptr i8, ptr %block, i64 2
%dmin.bits = load half, ptr %dmin.ptr, align 2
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
%scale.ptr = getelementptr i8, ptr %block, i64 %scale.offset
%scale.byte = load i8, ptr %scale.ptr, align 1
%other.ptr = getelementptr i8, ptr %block, i64 %other.offset
%other.byte = load i8, ptr %other.ptr, align 1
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
%minimum.high.ptr = getelementptr i8, ptr %block, i64 %minimum.high.offset
%minimum.high.byte = load i8, ptr %minimum.high.ptr, align 1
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
%q8.block = getelementptr i8, ptr %q8, i64 %q8.offset
%q8.d.state = load float, ptr %q8.block, align 4
%dot.zero = add i32 0, 0
%q8.zero = add i32 0, 0
%w0.q4.offset = add i64 %q4.base.half, 0
%w0.q4.ptr = getelementptr i8, ptr %block, i64 %w0.q4.offset
%w0.q4.word = load i32, ptr %w0.q4.ptr, align 2
%w0.q4.shifted = lshr i32 %w0.q4.word, %q4.shift
%w0.q4.codes = and i32 %w0.q4.shifted, 252645135
%w0.q8.offset = add i64 %q8.half.offset, 4
%w0.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w0.q8.offset
%w0.q8.word = load i32, ptr %w0.q8.ptr, align 4
%w0.dot = call i32 @recipe.dot4.su(i32 %w0.q4.codes, i32 %w0.q8.word)
%w0.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w0.q8.word)
%w0.dot.sum = add i32 %dot.zero, %w0.dot
%w0.q8.sum = add i32 %q8.zero, %w0.sum
%w1.q4.offset = add i64 %q4.base.half, 4
%w1.q4.ptr = getelementptr i8, ptr %block, i64 %w1.q4.offset
%w1.q4.word = load i32, ptr %w1.q4.ptr, align 2
%w1.q4.shifted = lshr i32 %w1.q4.word, %q4.shift
%w1.q4.codes = and i32 %w1.q4.shifted, 252645135
%w1.q8.offset = add i64 %q8.half.offset, 8
%w1.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w1.q8.offset
%w1.q8.word = load i32, ptr %w1.q8.ptr, align 4
%w1.dot = call i32 @recipe.dot4.su(i32 %w1.q4.codes, i32 %w1.q8.word)
%w1.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w1.q8.word)
%w1.dot.sum = add i32 %w0.dot.sum, %w1.dot
%w1.q8.sum = add i32 %w0.q8.sum, %w1.sum
%w2.q4.offset = add i64 %q4.base.half, 8
%w2.q4.ptr = getelementptr i8, ptr %block, i64 %w2.q4.offset
%w2.q4.word = load i32, ptr %w2.q4.ptr, align 2
%w2.q4.shifted = lshr i32 %w2.q4.word, %q4.shift
%w2.q4.codes = and i32 %w2.q4.shifted, 252645135
%w2.q8.offset = add i64 %q8.half.offset, 12
%w2.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w2.q8.offset
%w2.q8.word = load i32, ptr %w2.q8.ptr, align 4
%w2.dot = call i32 @recipe.dot4.su(i32 %w2.q4.codes, i32 %w2.q8.word)
%w2.sum = call i32 @recipe.dot4.su(i32 16843009, i32 %w2.q8.word)
%w2.dot.sum = add i32 %w1.dot.sum, %w2.dot
%w2.q8.sum = add i32 %w1.q8.sum, %w2.sum
%w3.q4.offset = add i64 %q4.base.half, 12
%w3.q4.ptr = getelementptr i8, ptr %block, i64 %w3.q4.offset
%w3.q4.word = load i32, ptr %w3.q4.ptr, align 2
%w3.q4.shifted = lshr i32 %w3.q4.word, %q4.shift
%w3.q4.codes = and i32 %w3.q4.shifted, 252645135
%w3.q8.offset = add i64 %q8.half.offset, 16
%w3.q8.ptr = getelementptr i8, ptr %q8.block, i64 %w3.q8.offset
%w3.q8.word = load i32, ptr %w3.q8.ptr, align 4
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
define internal i64 @recipe.q6k.part(ptr %weights, i64 %offset, ptr %q8, i32 %slice, i32 %word) #1 { entry:
%block = getelementptr i8, ptr %weights, i64 %offset
%d.ptr = getelementptr i8, ptr %block, i64 208
%d.bits = load half, ptr %d.ptr, align 2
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
%q8.block = getelementptr i8, ptr %q8, i64 %q8.offset
%q8.d.state = load float, ptr %q8.block, align 4
%scale.offset = add i32 %slice, 192
%scale.offset.wide = zext i32 %scale.offset to i64
%scale.ptr = getelementptr i8, ptr %block, i64 %scale.offset.wide
%scale.byte = load i8, ptr %scale.ptr, align 1
%scale = sext i8 %scale.byte to i32
%scale.state = call float @recipe.state.from.s32(i32 %scale)
%half.offset = mul i64 %half.wide, 16
%half.ql.base = add i64 %ql.base, %half.offset
%half.qh.base = add i64 %qh.base, %half.offset
%q8.half.offset = mul i64 %half.wide, 16
%word.wide = zext i32 %word to i64
%word.offset = mul i64 %word.wide, 4
%p.ql.offset = add i64 %half.ql.base, %word.offset
%p.ql.ptr = getelementptr i8, ptr %block, i64 %p.ql.offset
%p.ql = load i32, ptr %p.ql.ptr, align 2
%p.ql.shifted = lshr i32 %p.ql, %ql.shift
%p.ql.codes = and i32 %p.ql.shifted, 252645135
%p.qh.offset = add i64 %half.qh.base, %word.offset
%p.qh.ptr = getelementptr i8, ptr %block, i64 %p.qh.offset
%p.qh = load i32, ptr %p.qh.ptr, align 2
%p.qh.shifted = lshr i32 %p.qh, %qh.shift
%p.qh.codes = and i32 %p.qh.shifted, 50529027
%p.qh.bits = shl i32 %p.qh.codes, 4
%p.codes = or i32 %p.ql.codes, %p.qh.bits
%p.q8.offset.base = add i64 %q8.half.offset, 4
%p.q8.offset = add i64 %p.q8.offset.base, %word.offset
%p.q8.ptr = getelementptr i8, ptr %q8.block, i64 %p.q8.offset
%p.q8 = load i32, ptr %p.q8.ptr, align 4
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
declare float @llvm.log.f32(float)
declare float @llvm.pow.f32(float, float)



declare float @llvm.copysign.f32(float, float)
define internal float @recipe.model.decode(ptr %matrix, i64 %index, i32 %node) #1 {
entry:
switch i32 %node, label %decode.absent [
]
decode.absent:
unreachable
}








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
ret i32 262144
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
define internal void @recipe_model_block0(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.begin, i32 %n0.span, i32 %n1.begin, i32 %n1.span) #3 {
entry:
%n0.value = getelementptr i8, ptr %values, i64 0
%n0.context = getelementptr i8, ptr %contexts, i64 0
%n0.weights = getelementptr i8, ptr %weights, i64 0
%clk.n0.zero = icmp eq i32 %tid, 0
%clk.n0.value = call i64 @recipe.clock()
%clk.n0.slot = select i1 %clk.n0.zero, i64 120, i64 144
%clk.n0.ptr = getelementptr i8, ptr %contexts, i64 %clk.n0.slot
store i64 %clk.n0.value, ptr %clk.n0.ptr, align 8
%n0.schedule.base = getelementptr i8, ptr %contexts, i64 24
%n0.schedule.0.ptr = getelementptr i32, ptr %n0.schedule.base, i32 0
%n0.schedule.0 = load i32, ptr %n0.schedule.0.ptr, align 4
%n0.schedule.1.ptr = getelementptr i32, ptr %n0.schedule.base, i32 1
%n0.schedule.1 = load i32, ptr %n0.schedule.1.ptr, align 4
%n0.schedule.2.ptr = getelementptr i32, ptr %n0.schedule.base, i32 2
%n0.schedule.2 = load i32, ptr %n0.schedule.2.ptr, align 4
call void @contraction_forward_body( ptr %samples, ptr %n0.weights, ptr %n0.value, ptr %samples, i32 %rows, i32 1, i32 1, i32 32, i32 1, i32 %n0.begin, i32 %n0.span, i32 0, i1 true, i1 false, i1 false, i1 false, i1 false, i32 %n0.schedule.0, i32 %n0.schedule.1, i32 %n0.schedule.2, i32 %threads, i64 0, i32 0 )
call void @recipe.cpu.barrier()
%n1.source = getelementptr i8, ptr %values, i64 0
%n1.value = getelementptr i8, ptr %values, i64 1638400
%n1.context = getelementptr i8, ptr %contexts, i64 8
%n1.weights = getelementptr i8, ptr %weights, i64 256
%clk.n1.zero = icmp eq i32 %tid, 0
%clk.n1.value = call i64 @recipe.clock()
%clk.n1.slot = select i1 %clk.n1.zero, i64 128, i64 144
%clk.n1.ptr = getelementptr i8, ptr %contexts, i64 %clk.n1.slot
store i64 %clk.n1.value, ptr %clk.n1.ptr, align 8
%n1.scalar.at.channels = zext i32 32 to i64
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
%n1.scalar.at.row.base = mul i64 %n1.scalar.at.row, 32
%n1.scalar.at.channel.base = mul i64 %n1.scalar.at.channel, %n1.scalar.at.length
%n1.scalar.at.local = add i64 %n1.scalar.at.channel.base, %n1.scalar.at.position
%n1.scalar.at.p = add i64 %n1.scalar.at.row.base, %n1.scalar.at.local
%n1.scalar.at.p.i32 = trunc i64 %n1.scalar.at.p to i32
%n1.scalar.first.ptr = getelementptr inbounds float, ptr %n1.source, i64 %n1.scalar.at.p
%n1.scalar.first = load float, ptr %n1.scalar.first.ptr, align 4
%n1.scalar.first.state = call float @recipe.state.from.model(float %n1.scalar.first)
%n1.scalar.second.state = call float @recipe.state.add(float %n1.scalar.first.state, float 0x0000000000000000)
%n1.scalar.scalar.2.condition = call i1 @recipe.state.ogt(float %n1.scalar.first.state, float 0x0000000000000000)
%n1.scalar.scalar.2 = call float @recipe.state.from.u1(i1 %n1.scalar.scalar.2.condition)
%n1.scalar.scalar.5.half = call half @recipe.state.to.f16(float %n1.scalar.first.state)
%n1.scalar.scalar.5 = call float @recipe.state.from.f16(half %n1.scalar.scalar.5.half)
%n1.scalar.scalar.7 = call float @recipe.state.mul(float 0x3FA6E4E260000000, float %n1.scalar.scalar.5)
%n1.scalar.scalar.8 = call float @recipe.state.mul(float %n1.scalar.scalar.7, float %n1.scalar.scalar.5)
%n1.scalar.scalar.9 = call float @recipe.state.madd(float 0x3FF0000000000000, float %n1.scalar.scalar.7, float %n1.scalar.scalar.5)
%n1.scalar.scalar.11 = call float @recipe.state.mul(float 0x3FE9884540000000, float %n1.scalar.scalar.5)
%n1.scalar.scalar.12 = call float @recipe.state.mul(float %n1.scalar.scalar.11, float %n1.scalar.scalar.9)
%n1.scalar.scalar.13 = call float @recipe.libm.tanh(float %n1.scalar.scalar.12)
%n1.scalar.scalar.14 = call float @recipe.state.add(float 0x3FF0000000000000, float %n1.scalar.scalar.13)
%n1.scalar.scalar.16 = call float @recipe.state.mul(float 0x3FE0000000000000, float %n1.scalar.scalar.5)
%n1.scalar.scalar.17 = call float @recipe.state.mul(float %n1.scalar.scalar.16, float %n1.scalar.scalar.14)
%n1.scalar.scalar.18.half = call half @recipe.state.to.f16(float %n1.scalar.scalar.17)
%n1.scalar.scalar.18 = call float @recipe.state.from.f16(half %n1.scalar.scalar.18.half)
%n1.scalar.scalar.19.condition = call i1 @recipe.state.ogt(float %n1.scalar.first.state, float 0x4024000000000000)
%n1.scalar.scalar.19 = call float @recipe.state.from.u1(i1 %n1.scalar.scalar.19.condition)
%n1.scalar.scalar.20.condition = call i1 @recipe.state.ogt(float 0xC024000000000000, float %n1.scalar.first.state)
%n1.scalar.scalar.20 = call float @recipe.state.from.u1(i1 %n1.scalar.scalar.20.condition)
%n1.scalar.scalar.21 = call float @recipe.state.add(float %n1.scalar.scalar.19, float %n1.scalar.scalar.20)
%n1.scalar.scalar.22 = call float @recipe.state.sub(float 0x3FF0000000000000, float %n1.scalar.scalar.21)
%n1.scalar.scalar.23.condition = call i1 @recipe.state.ogt(float %n1.scalar.scalar.19, float 0x0000000000000000)
%n1.scalar.scalar.23 = select i1 %n1.scalar.scalar.23.condition, float %n1.scalar.first.state, float 0x0000000000000000
%n1.scalar.scalar.24.condition = call i1 @recipe.state.ogt(float %n1.scalar.scalar.22, float 0x0000000000000000)
%n1.scalar.scalar.24 = select i1 %n1.scalar.scalar.24.condition, float %n1.scalar.scalar.18, float 0x0000000000000000
%n1.scalar.scalar.25 = call float @recipe.state.add(float %n1.scalar.scalar.23, float %n1.scalar.scalar.24)
%n1.scalar.scalar.result = call float @recipe.model.from.state(float %n1.scalar.scalar.25)
%n1.scalar.output.ptr = getelementptr inbounds float, ptr %n1.value, i64 %n1.scalar.at.p
store float %n1.scalar.scalar.result, ptr %n1.scalar.output.ptr, align 4
br label %n1.scalar.step
n1.scalar.step:
%n1.scalar.at.next = add i64 %n1.scalar.at.q, %n1.scalar.at.threads
br label %n1.scalar.loop
n1.scalar.done:
call void @recipe.cpu.barrier()
ret void
}
define internal void @recipe_model_block1(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n2.begin, i32 %n2.span) #3 {
entry:
%n2.source = getelementptr i8, ptr %values, i64 1638400
%n2.value = getelementptr i8, ptr %values, i64 3276800
%n2.context = getelementptr i8, ptr %contexts, i64 16
%n2.weights = getelementptr i8, ptr %weights, i64 256
%clk.n2.zero = icmp eq i32 %tid, 0
%clk.n2.value = call i64 @recipe.clock()
%clk.n2.slot = select i1 %clk.n2.zero, i64 136, i64 144
%clk.n2.ptr = getelementptr i8, ptr %contexts, i64 %clk.n2.slot
store i64 %clk.n2.value, ptr %clk.n2.ptr, align 8
%n2.schedule.base = getelementptr i8, ptr %contexts, i64 64
%n2.schedule.0.ptr = getelementptr i32, ptr %n2.schedule.base, i32 0
%n2.schedule.0 = load i32, ptr %n2.schedule.0.ptr, align 4
%n2.schedule.1.ptr = getelementptr i32, ptr %n2.schedule.base, i32 1
%n2.schedule.1 = load i32, ptr %n2.schedule.1.ptr, align 4
%n2.schedule.2.ptr = getelementptr i32, ptr %n2.schedule.base, i32 2
%n2.schedule.2 = load i32, ptr %n2.schedule.2.ptr, align 4
call void @contraction_forward_body( ptr %n2.source, ptr %n2.weights, ptr %n2.value, ptr %n2.source, i32 %rows, i32 32, i32 1, i32 1, i32 1, i32 %n2.begin, i32 %n2.span, i32 0, i1 true, i1 false, i1 false, i1 false, i1 false, i32 %n2.schedule.0, i32 %n2.schedule.1, i32 %n2.schedule.2, i32 %threads, i64 0, i32 0 )
call void @recipe.cpu.barrier()
ret void
}
define internal void @recipe_model_inference_forward_body(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end) #1 {
entry:
%tid = call i32 @recipe.cpu.thread.id()
%timing.inference.start.leader = icmp eq i32 %tid, 0
br i1 %timing.inference.start.leader, label %timing.inference.start.write, label %timing.inference.start.done
timing.inference.start.write:
%timing.inference.start.clock = call i64 @recipe.clock()
%timing.inference.start.base = getelementptr i8, ptr %contexts, i64 104
store i64 %timing.inference.start.clock, ptr %timing.inference.start.base, align 8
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
call void @recipe_model_block0(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n0.begin, i32 %n0.span, i32 %n1.begin, i32 %n1.span)
call void @recipe_model_block1(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %tid, i32 %n2.begin, i32 %n2.span)
%timing.inference.end.clock = call i64 @recipe.clock()
%timing.inference.end.base = getelementptr i8, ptr %contexts, i64 112
%timing.inference.end.prior = atomicrmw umax ptr %timing.inference.end.base, i64 %timing.inference.end.clock monotonic
ret void
}
define internal void @recipe_model_training_forward_body(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end) #3 {
entry:
%tid = call i32 @recipe.cpu.thread.id()
%timing.training.start.leader = icmp eq i32 %tid, 0
br i1 %timing.training.start.leader, label %timing.training.start.write, label %timing.training.start.done
timing.training.start.write:
%timing.training.start.clock = call i64 @recipe.clock()
%timing.training.start.base = getelementptr i8, ptr %contexts, i64 104
store i64 %timing.training.start.clock, ptr %timing.training.start.base, align 8
br label %timing.training.start.done
timing.training.start.done:
%n0.value = getelementptr i8, ptr %values, i64 0
%n0.context = getelementptr i8, ptr %contexts, i64 0
%n0.weights = getelementptr i8, ptr %weights, i64 0
%clk.n0.zero = icmp eq i32 %tid, 0
%clk.n0.value = call i64 @recipe.clock()
%clk.n0.slot = select i1 %clk.n0.zero, i64 120, i64 144
%clk.n0.ptr = getelementptr i8, ptr %contexts, i64 %clk.n0.slot
store i64 %clk.n0.value, ptr %clk.n0.ptr, align 8
%n0.begin = add i32 %begin, 0
%n0.end = add i32 %end, 0
%n0.span = sub i32 %n0.end, %n0.begin
%n0.schedule.base = getelementptr i8, ptr %contexts, i64 24
%n0.schedule.0.ptr = getelementptr i32, ptr %n0.schedule.base, i32 0
%n0.schedule.0 = load i32, ptr %n0.schedule.0.ptr, align 4
%n0.schedule.1.ptr = getelementptr i32, ptr %n0.schedule.base, i32 1
%n0.schedule.1 = load i32, ptr %n0.schedule.1.ptr, align 4
%n0.schedule.2.ptr = getelementptr i32, ptr %n0.schedule.base, i32 2
%n0.schedule.2 = load i32, ptr %n0.schedule.2.ptr, align 4
call void @contraction_forward_body( ptr %samples, ptr %n0.weights, ptr %n0.value, ptr %samples, i32 %rows, i32 1, i32 1, i32 32, i32 1, i32 %n0.begin, i32 %n0.span, i32 0, i1 true, i1 false, i1 false, i1 false, i1 false, i32 %n0.schedule.0, i32 %n0.schedule.1, i32 %n0.schedule.2, i32 %threads, i64 0, i32 0 )
call void @recipe.cpu.barrier()
%n1.source = getelementptr i8, ptr %values, i64 0
%n1.value = getelementptr i8, ptr %values, i64 1638400
%n1.context = getelementptr i8, ptr %contexts, i64 8
%n1.weights = getelementptr i8, ptr %weights, i64 256
%clk.n1.zero = icmp eq i32 %tid, 0
%clk.n1.value = call i64 @recipe.clock()
%clk.n1.slot = select i1 %clk.n1.zero, i64 128, i64 144
%clk.n1.ptr = getelementptr i8, ptr %contexts, i64 %clk.n1.slot
store i64 %clk.n1.value, ptr %clk.n1.ptr, align 8
%n1.begin = add i32 %n0.begin, 0
%n1.end = add i32 %n0.end, 0
%n1.span = sub i32 %n1.end, %n1.begin
%n1.scalar.at.channels = zext i32 32 to i64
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
%n1.scalar.at.row.base = mul i64 %n1.scalar.at.row, 32
%n1.scalar.at.channel.base = mul i64 %n1.scalar.at.channel, %n1.scalar.at.length
%n1.scalar.at.local = add i64 %n1.scalar.at.channel.base, %n1.scalar.at.position
%n1.scalar.at.p = add i64 %n1.scalar.at.row.base, %n1.scalar.at.local
%n1.scalar.at.p.i32 = trunc i64 %n1.scalar.at.p to i32
%n1.scalar.first.ptr = getelementptr inbounds float, ptr %n1.source, i64 %n1.scalar.at.p
%n1.scalar.first = load float, ptr %n1.scalar.first.ptr, align 4
%n1.scalar.first.state = call float @recipe.state.from.model(float %n1.scalar.first)
%n1.scalar.second.state = call float @recipe.state.add(float %n1.scalar.first.state, float 0x0000000000000000)
%n1.scalar.scalar.2.condition = call i1 @recipe.state.ogt(float %n1.scalar.first.state, float 0x0000000000000000)
%n1.scalar.scalar.2 = call float @recipe.state.from.u1(i1 %n1.scalar.scalar.2.condition)
%n1.scalar.scalar.5.half = call half @recipe.state.to.f16(float %n1.scalar.first.state)
%n1.scalar.scalar.5 = call float @recipe.state.from.f16(half %n1.scalar.scalar.5.half)
%n1.scalar.scalar.7 = call float @recipe.state.mul(float 0x3FA6E4E260000000, float %n1.scalar.scalar.5)
%n1.scalar.scalar.8 = call float @recipe.state.mul(float %n1.scalar.scalar.7, float %n1.scalar.scalar.5)
%n1.scalar.scalar.9 = call float @recipe.state.madd(float 0x3FF0000000000000, float %n1.scalar.scalar.7, float %n1.scalar.scalar.5)
%n1.scalar.scalar.11 = call float @recipe.state.mul(float 0x3FE9884540000000, float %n1.scalar.scalar.5)
%n1.scalar.scalar.12 = call float @recipe.state.mul(float %n1.scalar.scalar.11, float %n1.scalar.scalar.9)
%n1.scalar.scalar.13 = call float @recipe.libm.tanh(float %n1.scalar.scalar.12)
%n1.scalar.scalar.14 = call float @recipe.state.add(float 0x3FF0000000000000, float %n1.scalar.scalar.13)
%n1.scalar.scalar.16 = call float @recipe.state.mul(float 0x3FE0000000000000, float %n1.scalar.scalar.5)
%n1.scalar.scalar.17 = call float @recipe.state.mul(float %n1.scalar.scalar.16, float %n1.scalar.scalar.14)
%n1.scalar.scalar.18.half = call half @recipe.state.to.f16(float %n1.scalar.scalar.17)
%n1.scalar.scalar.18 = call float @recipe.state.from.f16(half %n1.scalar.scalar.18.half)
%n1.scalar.scalar.19.condition = call i1 @recipe.state.ogt(float %n1.scalar.first.state, float 0x4024000000000000)
%n1.scalar.scalar.19 = call float @recipe.state.from.u1(i1 %n1.scalar.scalar.19.condition)
%n1.scalar.scalar.20.condition = call i1 @recipe.state.ogt(float 0xC024000000000000, float %n1.scalar.first.state)
%n1.scalar.scalar.20 = call float @recipe.state.from.u1(i1 %n1.scalar.scalar.20.condition)
%n1.scalar.scalar.21 = call float @recipe.state.add(float %n1.scalar.scalar.19, float %n1.scalar.scalar.20)
%n1.scalar.scalar.22 = call float @recipe.state.sub(float 0x3FF0000000000000, float %n1.scalar.scalar.21)
%n1.scalar.scalar.23.condition = call i1 @recipe.state.ogt(float %n1.scalar.scalar.19, float 0x0000000000000000)
%n1.scalar.scalar.23 = select i1 %n1.scalar.scalar.23.condition, float %n1.scalar.first.state, float 0x0000000000000000
%n1.scalar.scalar.24.condition = call i1 @recipe.state.ogt(float %n1.scalar.scalar.22, float 0x0000000000000000)
%n1.scalar.scalar.24 = select i1 %n1.scalar.scalar.24.condition, float %n1.scalar.scalar.18, float 0x0000000000000000
%n1.scalar.scalar.25 = call float @recipe.state.add(float %n1.scalar.scalar.23, float %n1.scalar.scalar.24)
%n1.scalar.scalar.result = call float @recipe.model.from.state(float %n1.scalar.scalar.25)
%n1.scalar.output.ptr = getelementptr inbounds float, ptr %n1.value, i64 %n1.scalar.at.p
store float %n1.scalar.scalar.result, ptr %n1.scalar.output.ptr, align 4
br label %n1.scalar.step
n1.scalar.step:
%n1.scalar.at.next = add i64 %n1.scalar.at.q, %n1.scalar.at.threads
br label %n1.scalar.loop
n1.scalar.done:
call void @recipe.cpu.barrier()
%n2.source = getelementptr i8, ptr %values, i64 1638400
%n2.value = getelementptr i8, ptr %values, i64 3276800
%n2.context = getelementptr i8, ptr %contexts, i64 16
%n2.weights = getelementptr i8, ptr %weights, i64 256
%clk.n2.zero = icmp eq i32 %tid, 0
%clk.n2.value = call i64 @recipe.clock()
%clk.n2.slot = select i1 %clk.n2.zero, i64 136, i64 144
%clk.n2.ptr = getelementptr i8, ptr %contexts, i64 %clk.n2.slot
store i64 %clk.n2.value, ptr %clk.n2.ptr, align 8
%n2.begin = add i32 %n1.begin, 0
%n2.end = add i32 %n1.end, 0
%n2.span = sub i32 %n2.end, %n2.begin
%n2.schedule.base = getelementptr i8, ptr %contexts, i64 64
%n2.schedule.0.ptr = getelementptr i32, ptr %n2.schedule.base, i32 0
%n2.schedule.0 = load i32, ptr %n2.schedule.0.ptr, align 4
%n2.schedule.1.ptr = getelementptr i32, ptr %n2.schedule.base, i32 1
%n2.schedule.1 = load i32, ptr %n2.schedule.1.ptr, align 4
%n2.schedule.2.ptr = getelementptr i32, ptr %n2.schedule.base, i32 2
%n2.schedule.2 = load i32, ptr %n2.schedule.2.ptr, align 4
call void @contraction_forward_body( ptr %n2.source, ptr %n2.weights, ptr %n2.value, ptr %n2.source, i32 %rows, i32 32, i32 1, i32 1, i32 1, i32 %n2.begin, i32 %n2.span, i32 0, i1 true, i1 false, i1 false, i1 false, i1 false, i32 %n2.schedule.0, i32 %n2.schedule.1, i32 %n2.schedule.2, i32 %threads, i64 0, i32 0 )
call void @recipe.cpu.barrier()
%timing.training.end.clock = call i64 @recipe.clock()
%timing.training.end.base = getelementptr i8, ptr %contexts, i64 112
%timing.training.end.prior = atomicrmw umax ptr %timing.training.end.base, i64 %timing.training.end.clock monotonic
ret void
}
define  void @recipe_model_forward(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end, i32 %training) #0 {
entry:
%forward.training = icmp ne i32 %training, 0
br i1 %forward.training, label %forward.training.entry, label %forward.inference.entry
forward.inference.entry:
call void @recipe_model_inference_forward_body(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end)
br label %forward.done
forward.training.entry:
call void @recipe_model_training_forward_body(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 %begin, i32 %end)
br label %forward.done
forward.done:
ret void
}
define  void @recipe_model_epoch(ptr %samples, ptr %targets, ptr %weights, ptr %frozen, ptr %moments, ptr %variances, ptr %gradient, ptr %metrics, ptr %input_adjoint, ptr %values, ptr %contexts, ptr %adjoints, i32 %rows, i32 %threads, float %rate, float %beta1, float %beta2, float %beta1.power, float %beta2.power, float %epsilon, float %decay, i32 %run.gradient, i32 %run.optimizer) #0 {
entry:
%tid = call i32 @recipe.cpu.thread.id()
%timing.epoch.start.leader = icmp eq i32 %tid, 0
br i1 %timing.epoch.start.leader, label %timing.epoch.start.write, label %timing.epoch.start.done
timing.epoch.start.write:
%timing.epoch.start.clock = call i64 @recipe.clock()
%timing.epoch.start.base = getelementptr i8, ptr %contexts, i64 104
store i64 %timing.epoch.start.clock, ptr %timing.epoch.start.base, align 8
br label %timing.epoch.start.done
timing.epoch.start.done:
%epoch.gradient = icmp ne i32 %run.gradient, 0
%epoch.optimizer = icmp ne i32 %run.optimizer, 0
br i1 %epoch.gradient, label %gradient.entry, label %gradient.skip
gradient.skip:
br i1 %epoch.optimizer, label %optimizer.entry, label %metrics.forward.entry
gradient.entry:
%clear.gradient.start = zext i32 %tid to i64
%clear.gradient.stride = zext i32 %threads to i64
br label %clear.gradient.loop
clear.gradient.loop:
%clear.gradient.p = phi i64 [ %clear.gradient.start, %gradient.entry ], [ %clear.gradient.next, %clear.gradient.step ]
%clear.gradient.more = icmp ult i64 %clear.gradient.p, 388
br i1 %clear.gradient.more, label %clear.gradient.step, label %clear.gradient.done
clear.gradient.step:
%clear.gradient.ptr = getelementptr i8, ptr %gradient, i64 %clear.gradient.p
store i8 0, ptr %clear.gradient.ptr, align 1
%clear.gradient.next = add i64 %clear.gradient.p, %clear.gradient.stride
br label %clear.gradient.loop
clear.gradient.done:
%clear.adjoints.start = zext i32 %tid to i64
%clear.adjoints.stride = zext i32 %threads to i64
br label %clear.adjoints.loop
clear.adjoints.loop:
%clear.adjoints.p = phi i64 [ %clear.adjoints.start, %clear.gradient.done ], [ %clear.adjoints.next, %clear.adjoints.step ]
%clear.adjoints.more = icmp ult i64 %clear.adjoints.p, 3328000
br i1 %clear.adjoints.more, label %clear.adjoints.step, label %clear.adjoints.done
clear.adjoints.step:
%clear.adjoints.ptr = getelementptr i8, ptr %adjoints, i64 %clear.adjoints.p
store i8 0, ptr %clear.adjoints.ptr, align 1
%clear.adjoints.next = add i64 %clear.adjoints.p, %clear.adjoints.stride
br label %clear.adjoints.loop
clear.adjoints.done:
%clear.input.start = zext i32 %tid to i64
%clear.input.stride = zext i32 %threads to i64
br label %clear.input.loop
clear.input.loop:
%clear.input.p = phi i64 [ %clear.input.start, %clear.adjoints.done ], [ %clear.input.next, %clear.input.step ]
%clear.input.more = icmp ult i64 %clear.input.p, 51200
br i1 %clear.input.more, label %clear.input.step, label %clear.input.done
clear.input.step:
%clear.input.ptr = getelementptr i8, ptr %input_adjoint, i64 %clear.input.p
store i8 0, ptr %clear.input.ptr, align 1
%clear.input.next = add i64 %clear.input.p, %clear.input.stride
br label %clear.input.loop
clear.input.done:
call void @recipe.cpu.barrier()

call void @recipe_model_training_forward_body(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 0, i32 1)
br label %metrics.entry
metrics.forward.entry:
call void @recipe_model_inference_forward_body(ptr %samples, ptr %weights, ptr %values, ptr %contexts, i32 %rows, i32 %threads, i32 0, i32 1)
br label %metrics.entry
metrics.entry:
%prediction.base = getelementptr i8, ptr %values, i64 3276800
%prediction = bitcast ptr %prediction.base to ptr
%metric.ptr = getelementptr float, ptr %metrics, i32 0
%loss.count = mul i32 %rows, 1
%loss.leader = icmp eq i32 %tid, 0
br i1 %loss.leader, label %loss.entry, label %loss.wait
loss.entry:
%loss.items = call float @recipe.state.from.u32(i32 %loss.count)
br label %loss.step
loss.step:
%loss.p = phi i32 [ 0, %loss.entry ], [ %loss.next, %loss.item ]
%loss.mean = phi float [ 0x0000000000000000, %loss.entry ], [ %loss.mean.next, %loss.item ]
%prediction.sum = phi float [ 0x0000000000000000, %loss.entry ], [ %prediction.sum.next, %loss.item ]
%r2.target.mean = phi float [ 0x0000000000000000, %loss.entry ], [ %r2.target.mean.next, %loss.item ]
%r2.target.m2 = phi float [ 0x0000000000000000, %loss.entry ], [ %r2.target.m2.next, %loss.item ]
%r2.residual.square = phi float [ 0x0000000000000000, %loss.entry ], [ %r2.residual.square.next, %loss.item ]
%loss.more = icmp ult i32 %loss.p, %loss.count
br i1 %loss.more, label %loss.item, label %loss.store
loss.item:
%loss.prediction.ptr = getelementptr float, ptr %prediction, i32 %loss.p
%loss.prediction.model = load float, ptr %loss.prediction.ptr, align 4
%loss.prediction = call float @recipe.state.from.model(float %loss.prediction.model)
%loss.target.ptr = getelementptr float, ptr %targets, i32 %loss.p
%loss.target.model = load float, ptr %loss.target.ptr, align 4
%loss.target = call float @recipe.state.from.model(float %loss.target.model)
%loss.difference = call float @recipe.state.sub(float %loss.prediction, float %loss.target)
%loss.mae = call float @recipe.state.abs(float %loss.difference)
%loss.contribution = call float @recipe.state.div(float %loss.mae, float %loss.items)
%loss.mean.next = call float @recipe.state.add(float %loss.mean, float %loss.contribution)
%prediction.sum.next = call float @recipe.state.add(float %prediction.sum, float %loss.prediction)
%r2.count = add i32 %loss.p, 1
%r2.count.state = call float @recipe.state.from.u32(i32 %r2.count)
%r2.delta = call float @recipe.state.sub(float %loss.target, float %r2.target.mean)
%r2.mean.step = call float @recipe.state.div(float %r2.delta, float %r2.count.state)
%r2.target.mean.next = call float @recipe.state.add(float %r2.target.mean, float %r2.mean.step)
%r2.delta.after = call float @recipe.state.sub(float %loss.target, float %r2.target.mean.next)
%r2.m2.term = call float @recipe.state.mul(float %r2.delta, float %r2.delta.after)
%r2.target.m2.next = call float @recipe.state.add(float %r2.target.m2, float %r2.m2.term)
%r2.residual = call float @recipe.state.sub(float %loss.prediction, float %loss.target)
%r2.residual.item.square = call float @recipe.state.mul(float %r2.residual, float %r2.residual)
%r2.residual.square.next = call float @recipe.state.add(float %r2.residual.square, float %r2.residual.item.square)
%loss.next = add i32 %loss.p, 1
br label %loss.step
loss.store:
%loss.value = call float @recipe.state.add(float %loss.mean, float 0x0000000000000000)
%r2.ratio = call float @recipe.state.div(float %r2.residual.square, float %r2.target.m2)
%r2.value.raw = call float @recipe.state.sub(float 0x3FF0000000000000, float %r2.ratio)
%r2.total.zero = call i1 @recipe.state.oeq(float %r2.target.m2, float 0x0000000000000000)
%r2.value = select i1 %r2.total.zero, float 0x0000000000000000, float %r2.value.raw
%metric.target.mean.ptr = getelementptr float, ptr %metrics, i32 1
%metric.target.m2.ptr = getelementptr float, ptr %metrics, i32 2
%metric.residual.square.ptr = getelementptr float, ptr %metrics, i32 3
%metric.r2.ptr = getelementptr float, ptr %metrics, i32 4
%metric.prediction.sum.ptr = getelementptr float, ptr %metrics, i32 5
store float %prediction.sum, ptr %metric.prediction.sum.ptr, align 4
store float %loss.value, ptr %metric.ptr, align 4
store float %r2.target.mean, ptr %metric.target.mean.ptr, align 4
store float %r2.target.m2, ptr %metric.target.m2.ptr, align 4
store float %r2.residual.square, ptr %metric.residual.square.ptr, align 4
store float %r2.value, ptr %metric.r2.ptr, align 4
br label %loss.wait
loss.wait:
br i1 %epoch.gradient, label %seed.prepare, label %metrics.done
seed.prepare:
%adjoint.base = getelementptr i8, ptr %adjoints, i64 3276800
%adjoint = bitcast ptr %adjoint.base to ptr
br label %seed.loop
seed.loop:
%seed.p = phi i32 [ %tid, %seed.prepare ], [ %seed.next, %seed.step ]
%seed.more = icmp ult i32 %seed.p, %loss.count
br i1 %seed.more, label %seed.step, label %seed.done
seed.step:
%seed.pred.ptr = getelementptr float, ptr %prediction, i32 %seed.p
%seed.pred.model = load float, ptr %seed.pred.ptr, align 4
%seed.pred = call float @recipe.state.from.model(float %seed.pred.model)
%seed.target.ptr = getelementptr float, ptr %targets, i32 %seed.p
%seed.target.model = load float, ptr %seed.target.ptr, align 4
%seed.target = call float @recipe.state.from.model(float %seed.target.model)
%seed.difference = call float @recipe.state.sub(float %seed.pred, float %seed.target)
%seed.rows = call float @recipe.state.from.u32(i32 %loss.count)
%seed.mae.negative = call i1 @recipe.state.olt(float %seed.difference, float 0x0000000000000000)
%seed.mae.positive = call i1 @recipe.state.ogt(float %seed.difference, float 0x0000000000000000)
%seed.mae.upper = select i1 %seed.mae.positive, float 0x3FF0000000000000, float 0x0000000000000000
%seed.mae.sign = select i1 %seed.mae.negative, float 0xBFF0000000000000, float %seed.mae.upper
%seed.mae = call float @recipe.state.div(float %seed.mae.sign, float %seed.rows)
%seed.ptr = getelementptr float, ptr %adjoint, i32 %seed.p
store float %seed.mae, ptr %seed.ptr, align 4
%seed.next = add i32 %seed.p, %threads
br label %seed.loop
seed.done:
br label %metrics.done
metrics.done:
br i1 %epoch.gradient, label %reverse.entry, label %gradient.done
reverse.entry:
call void @recipe.cpu.barrier()
%n2.source = getelementptr i8, ptr %values, i64 1638400
%n2.value = getelementptr i8, ptr %values, i64 3276800
%n2.context = getelementptr i8, ptr %contexts, i64 16
%n2.delta = getelementptr i8, ptr %adjoints, i64 3276800
%n2.weights = getelementptr i8, ptr %weights, i64 256
%n2.source.adjoint = getelementptr i8, ptr %adjoints, i64 1638400
%n2.reverse.schedule.base = getelementptr i8, ptr %contexts, i64 64
%n2.reverse.schedule.3.ptr = getelementptr i32, ptr %n2.reverse.schedule.base, i32 3
%n2.reverse.schedule.3 = load i32, ptr %n2.reverse.schedule.3.ptr, align 4
%n2.reverse.schedule.4.ptr = getelementptr i32, ptr %n2.reverse.schedule.base, i32 4
%n2.reverse.schedule.4 = load i32, ptr %n2.reverse.schedule.4.ptr, align 4
%n2.reverse.schedule.5.ptr = getelementptr i32, ptr %n2.reverse.schedule.base, i32 5
%n2.reverse.schedule.5 = load i32, ptr %n2.reverse.schedule.5.ptr, align 4
%n2.reverse.schedule.6.ptr = getelementptr i32, ptr %n2.reverse.schedule.base, i32 6
%n2.reverse.schedule.6 = load i32, ptr %n2.reverse.schedule.6.ptr, align 4
%n2.reverse.schedule.7.ptr = getelementptr i32, ptr %n2.reverse.schedule.base, i32 7
%n2.reverse.schedule.7 = load i32, ptr %n2.reverse.schedule.7.ptr, align 4
%n2.reverse.schedule.8.ptr = getelementptr i32, ptr %n2.reverse.schedule.base, i32 8
%n2.reverse.schedule.8 = load i32, ptr %n2.reverse.schedule.8.ptr, align 4
call void @contraction_reverse_body( ptr %n2.source, ptr %n2.weights, ptr %n2.value, ptr %n2.delta, ptr %n2.source.adjoint, ptr %gradient, i1 true, i1 true, i1 false, i1 false, i32 %rows, i32 32, i32 1, i32 1, i32 1, i32 0, i32 64, i32 %n2.reverse.schedule.3, i32 %n2.reverse.schedule.4, i32 %n2.reverse.schedule.5, i32 %n2.reverse.schedule.6, i32 %n2.reverse.schedule.7, i32 %n2.reverse.schedule.8, i32 %threads )
call void @recipe.cpu.barrier()
%n1.source = getelementptr i8, ptr %values, i64 0
%n1.value = getelementptr i8, ptr %values, i64 1638400
%n1.context = getelementptr i8, ptr %contexts, i64 8
%n1.delta = getelementptr i8, ptr %adjoints, i64 1638400
%n1.weights = getelementptr i8, ptr %weights, i64 256
%n1.source.adjoint = getelementptr i8, ptr %adjoints, i64 0
%n1.scalar.reverse.at.channels = zext i32 32 to i64
%n1.scalar.reverse.at.length = zext i32 1 to i64
%n1.scalar.reverse.at.begin = zext i32 0 to i64
%n1.scalar.reverse.at.span = zext i32 1 to i64
%n1.scalar.reverse.at.rows = zext i32 12800 to i64
%n1.scalar.reverse.at.threads = zext i32 %threads to i64
%n1.scalar.reverse.at.tid = zext i32 %tid to i64
%n1.scalar.reverse.at.plane = mul i64 %n1.scalar.reverse.at.channels, %n1.scalar.reverse.at.span
%n1.scalar.reverse.at.count = mul i64 %n1.scalar.reverse.at.rows, %n1.scalar.reverse.at.plane
br label %n1.scalar.reverse.entry
n1.scalar.reverse.entry:
br label %n1.scalar.reverse.loop
n1.scalar.reverse.loop:
%n1.scalar.reverse.at.q = phi i64 [ %n1.scalar.reverse.at.tid, %n1.scalar.reverse.entry ], [ %n1.scalar.reverse.at.next, %n1.scalar.reverse.step ]
%n1.scalar.reverse.at.more = icmp ult i64 %n1.scalar.reverse.at.q, %n1.scalar.reverse.at.count
br i1 %n1.scalar.reverse.at.more, label %n1.scalar.reverse.body, label %n1.scalar.reverse.done
n1.scalar.reverse.body:
%n1.scalar.reverse.at.row = udiv i64 %n1.scalar.reverse.at.q, %n1.scalar.reverse.at.plane
%n1.scalar.reverse.at.within = urem i64 %n1.scalar.reverse.at.q, %n1.scalar.reverse.at.plane
%n1.scalar.reverse.at.channel = udiv i64 %n1.scalar.reverse.at.within, %n1.scalar.reverse.at.span
%n1.scalar.reverse.at.offset = urem i64 %n1.scalar.reverse.at.within, %n1.scalar.reverse.at.span
%n1.scalar.reverse.at.position = add i64 %n1.scalar.reverse.at.offset, %n1.scalar.reverse.at.begin
%n1.scalar.reverse.at.row.base = mul i64 %n1.scalar.reverse.at.row, 32
%n1.scalar.reverse.at.channel.base = mul i64 %n1.scalar.reverse.at.channel, %n1.scalar.reverse.at.length
%n1.scalar.reverse.at.local = add i64 %n1.scalar.reverse.at.channel.base, %n1.scalar.reverse.at.position
%n1.scalar.reverse.at.p = add i64 %n1.scalar.reverse.at.row.base, %n1.scalar.reverse.at.local
%n1.scalar.reverse.at.p.i32 = trunc i64 %n1.scalar.reverse.at.p to i32
%n1.scalar.reverse.first.ptr = getelementptr inbounds float, ptr %n1.source, i64 %n1.scalar.reverse.at.p
%n1.scalar.reverse.first = load float, ptr %n1.scalar.reverse.first.ptr, align 4
%n1.scalar.reverse.incoming.ptr = getelementptr inbounds float, ptr %n1.delta, i64 %n1.scalar.reverse.at.p
%n1.scalar.reverse.incoming = load float, ptr %n1.scalar.reverse.incoming.ptr, align 4
%n1.scalar.reverse.first.state = call float @recipe.state.from.model(float %n1.scalar.reverse.first)
%n1.scalar.reverse.second.state = call float @recipe.state.add(float %n1.scalar.reverse.first.state, float 0x0000000000000000)
%n1.scalar.reverse.scalar.2.condition = call i1 @recipe.state.ogt(float %n1.scalar.reverse.first.state, float 0x0000000000000000)
%n1.scalar.reverse.scalar.2 = call float @recipe.state.from.u1(i1 %n1.scalar.reverse.scalar.2.condition)
%n1.scalar.reverse.scalar.5.half = call half @recipe.state.to.f16(float %n1.scalar.reverse.first.state)
%n1.scalar.reverse.scalar.5 = call float @recipe.state.from.f16(half %n1.scalar.reverse.scalar.5.half)
%n1.scalar.reverse.scalar.7 = call float @recipe.state.mul(float 0x3FA6E4E260000000, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.scalar.8 = call float @recipe.state.mul(float %n1.scalar.reverse.scalar.7, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.scalar.9 = call float @recipe.state.madd(float 0x3FF0000000000000, float %n1.scalar.reverse.scalar.7, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.scalar.11 = call float @recipe.state.mul(float 0x3FE9884540000000, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.scalar.12 = call float @recipe.state.mul(float %n1.scalar.reverse.scalar.11, float %n1.scalar.reverse.scalar.9)
%n1.scalar.reverse.scalar.13 = call float @recipe.libm.tanh(float %n1.scalar.reverse.scalar.12)
%n1.scalar.reverse.scalar.14 = call float @recipe.state.add(float 0x3FF0000000000000, float %n1.scalar.reverse.scalar.13)
%n1.scalar.reverse.scalar.16 = call float @recipe.state.mul(float 0x3FE0000000000000, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.scalar.17 = call float @recipe.state.mul(float %n1.scalar.reverse.scalar.16, float %n1.scalar.reverse.scalar.14)
%n1.scalar.reverse.scalar.18.half = call half @recipe.state.to.f16(float %n1.scalar.reverse.scalar.17)
%n1.scalar.reverse.scalar.18 = call float @recipe.state.from.f16(half %n1.scalar.reverse.scalar.18.half)
%n1.scalar.reverse.scalar.19.condition = call i1 @recipe.state.ogt(float %n1.scalar.reverse.first.state, float 0x4024000000000000)
%n1.scalar.reverse.scalar.19 = call float @recipe.state.from.u1(i1 %n1.scalar.reverse.scalar.19.condition)
%n1.scalar.reverse.scalar.20.condition = call i1 @recipe.state.ogt(float 0xC024000000000000, float %n1.scalar.reverse.first.state)
%n1.scalar.reverse.scalar.20 = call float @recipe.state.from.u1(i1 %n1.scalar.reverse.scalar.20.condition)
%n1.scalar.reverse.scalar.21 = call float @recipe.state.add(float %n1.scalar.reverse.scalar.19, float %n1.scalar.reverse.scalar.20)
%n1.scalar.reverse.scalar.22 = call float @recipe.state.sub(float 0x3FF0000000000000, float %n1.scalar.reverse.scalar.21)
%n1.scalar.reverse.scalar.23.condition = call i1 @recipe.state.ogt(float %n1.scalar.reverse.scalar.19, float 0x0000000000000000)
%n1.scalar.reverse.scalar.23 = select i1 %n1.scalar.reverse.scalar.23.condition, float %n1.scalar.reverse.first.state, float 0x0000000000000000
%n1.scalar.reverse.scalar.24.condition = call i1 @recipe.state.ogt(float %n1.scalar.reverse.scalar.22, float 0x0000000000000000)
%n1.scalar.reverse.scalar.24 = select i1 %n1.scalar.reverse.scalar.24.condition, float %n1.scalar.reverse.scalar.18, float 0x0000000000000000
%n1.scalar.reverse.scalar.25 = call float @recipe.state.add(float %n1.scalar.reverse.scalar.23, float %n1.scalar.reverse.scalar.24)
%n1.scalar.reverse.scalar.result = call float @recipe.model.from.state(float %n1.scalar.reverse.scalar.25)
%n1.scalar.reverse.adjoint.0 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.incoming)
%n1.scalar.reverse.adjoint.1 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.incoming)
%n1.scalar.reverse.select.condition.2 = call i1 @recipe.state.ogt(float %n1.scalar.reverse.scalar.22, float 0x0000000000000000)
%n1.scalar.reverse.select.contribution.3 = select i1 %n1.scalar.reverse.select.condition.2, float %n1.scalar.reverse.adjoint.1, float 0x0000000000000000
%n1.scalar.reverse.adjoint.4 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.select.contribution.3)
%n1.scalar.reverse.select.condition.5 = call i1 @recipe.state.ogt(float %n1.scalar.reverse.scalar.19, float 0x0000000000000000)
%n1.scalar.reverse.select.contribution.6 = select i1 %n1.scalar.reverse.select.condition.5, float %n1.scalar.reverse.adjoint.0, float 0x0000000000000000
%n1.scalar.reverse.adjoint.7 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.select.contribution.6)
%n1.scalar.reverse.adjoint.8 = call float @recipe.state.add(float 0x0000000000000000, float 0x0000000000000000)
%n1.scalar.reverse.neg.9 = call float @recipe.state.neg(float 0x0000000000000000)
%n1.scalar.reverse.adjoint.10 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.neg.9)
%n1.scalar.reverse.adjoint.11 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.adjoint.10)
%n1.scalar.reverse.adjoint.12 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.adjoint.10)
%n1.scalar.reverse.adjoint.13 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.adjoint.4)
%n1.scalar.reverse.mul.left.14 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.13, float %n1.scalar.reverse.scalar.14)
%n1.scalar.reverse.mul.right.15 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.13, float %n1.scalar.reverse.scalar.16)
%n1.scalar.reverse.adjoint.16 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.mul.left.14)
%n1.scalar.reverse.adjoint.17 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.mul.right.15)
%n1.scalar.reverse.mul.left.18 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.16, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.mul.right.19 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.16, float 0x3FE0000000000000)
%n1.scalar.reverse.adjoint.20 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.mul.left.18)
%n1.scalar.reverse.adjoint.21 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.mul.right.19)
%n1.scalar.reverse.adjoint.22 = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.8, float %n1.scalar.reverse.adjoint.17)
%n1.scalar.reverse.adjoint.23 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.adjoint.17)
%n1.scalar.reverse.tanh.square.24 = call float @recipe.state.mul(float %n1.scalar.reverse.scalar.13, float %n1.scalar.reverse.scalar.13)
%n1.scalar.reverse.tanh.base.25 = call float @recipe.state.sub(float 0x3FF0000000000000, float %n1.scalar.reverse.tanh.square.24)
%n1.scalar.reverse.tanh.26 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.23, float %n1.scalar.reverse.tanh.base.25)
%n1.scalar.reverse.adjoint.27 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.tanh.26)
%n1.scalar.reverse.mul.left.28 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.27, float %n1.scalar.reverse.scalar.9)
%n1.scalar.reverse.mul.right.29 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.27, float %n1.scalar.reverse.scalar.11)
%n1.scalar.reverse.adjoint.30 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.mul.left.28)
%n1.scalar.reverse.adjoint.31 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.mul.right.29)
%n1.scalar.reverse.mul.left.32 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.30, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.mul.right.33 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.30, float 0x3FE9884540000000)
%n1.scalar.reverse.adjoint.34 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.mul.left.32)
%n1.scalar.reverse.adjoint.35 = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.21, float %n1.scalar.reverse.mul.right.33)
%n1.scalar.reverse.fused.left.36 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.31, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.fused.right.37 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.31, float %n1.scalar.reverse.scalar.7)
%n1.scalar.reverse.adjoint.38 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.fused.left.36)
%n1.scalar.reverse.adjoint.39 = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.35, float %n1.scalar.reverse.fused.right.37)
%n1.scalar.reverse.adjoint.40 = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.22, float %n1.scalar.reverse.adjoint.31)
%n1.scalar.reverse.mul.left.41 = call float @recipe.state.mul(float 0x0000000000000000, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.mul.right.42 = call float @recipe.state.mul(float 0x0000000000000000, float %n1.scalar.reverse.scalar.7)
%n1.scalar.reverse.adjoint.43 = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.38, float %n1.scalar.reverse.mul.left.41)
%n1.scalar.reverse.adjoint.44 = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.39, float %n1.scalar.reverse.mul.right.42)
%n1.scalar.reverse.mul.left.45 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.43, float %n1.scalar.reverse.scalar.5)
%n1.scalar.reverse.mul.right.46 = call float @recipe.state.mul(float %n1.scalar.reverse.adjoint.43, float 0x3FA6E4E260000000)
%n1.scalar.reverse.adjoint.47 = call float @recipe.state.add(float 0x0000000000000000, float %n1.scalar.reverse.mul.left.45)
%n1.scalar.reverse.adjoint.48 = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.44, float %n1.scalar.reverse.mul.right.46)
%n1.scalar.reverse.adjoint.49 = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.7, float %n1.scalar.reverse.adjoint.48)
%n1.scalar.reverse.first.adjoint.ptr = getelementptr inbounds float, ptr %n1.source.adjoint, i64 %n1.scalar.reverse.at.p
%n1.scalar.reverse.combined = call float @recipe.state.add(float %n1.scalar.reverse.adjoint.49, float 0x0000000000000000)
%n1.scalar.reverse.combined.owned.prior = load float, ptr %n1.scalar.reverse.first.adjoint.ptr, align 4
%n1.scalar.reverse.combined.owned.sum = call float @recipe.state.add(float %n1.scalar.reverse.combined.owned.prior, float %n1.scalar.reverse.combined)
store float %n1.scalar.reverse.combined.owned.sum, ptr %n1.scalar.reverse.first.adjoint.ptr, align 4
br label %n1.scalar.reverse.step
n1.scalar.reverse.step:
%n1.scalar.reverse.at.next = add i64 %n1.scalar.reverse.at.q, %n1.scalar.reverse.at.threads
br label %n1.scalar.reverse.loop
n1.scalar.reverse.done:
call void @recipe.cpu.barrier()
%n0.value = getelementptr i8, ptr %values, i64 0
%n0.context = getelementptr i8, ptr %contexts, i64 0
%n0.delta = getelementptr i8, ptr %adjoints, i64 0
%n0.weights = getelementptr i8, ptr %weights, i64 0
%n0.reverse.schedule.base = getelementptr i8, ptr %contexts, i64 24
%n0.reverse.schedule.3.ptr = getelementptr i32, ptr %n0.reverse.schedule.base, i32 3
%n0.reverse.schedule.3 = load i32, ptr %n0.reverse.schedule.3.ptr, align 4
%n0.reverse.schedule.4.ptr = getelementptr i32, ptr %n0.reverse.schedule.base, i32 4
%n0.reverse.schedule.4 = load i32, ptr %n0.reverse.schedule.4.ptr, align 4
%n0.reverse.schedule.5.ptr = getelementptr i32, ptr %n0.reverse.schedule.base, i32 5
%n0.reverse.schedule.5 = load i32, ptr %n0.reverse.schedule.5.ptr, align 4
%n0.reverse.schedule.6.ptr = getelementptr i32, ptr %n0.reverse.schedule.base, i32 6
%n0.reverse.schedule.6 = load i32, ptr %n0.reverse.schedule.6.ptr, align 4
%n0.reverse.schedule.7.ptr = getelementptr i32, ptr %n0.reverse.schedule.base, i32 7
%n0.reverse.schedule.7 = load i32, ptr %n0.reverse.schedule.7.ptr, align 4
%n0.reverse.schedule.8.ptr = getelementptr i32, ptr %n0.reverse.schedule.base, i32 8
%n0.reverse.schedule.8 = load i32, ptr %n0.reverse.schedule.8.ptr, align 4
call void @contraction_reverse_body( ptr %samples, ptr %n0.weights, ptr %n0.value, ptr %n0.delta, ptr %input_adjoint, ptr %gradient, i1 true, i1 true, i1 false, i1 false, i32 %rows, i32 1, i32 1, i32 32, i32 1, i32 0, i32 0, i32 %n0.reverse.schedule.3, i32 %n0.reverse.schedule.4, i32 %n0.reverse.schedule.5, i32 %n0.reverse.schedule.6, i32 %n0.reverse.schedule.7, i32 %n0.reverse.schedule.8, i32 %threads )
call void @recipe.cpu.barrier()
br label %gradient.done
gradient.done:
br i1 %epoch.optimizer, label %optimizer.entry, label %epoch.done
optimizer.entry:
br label %optimizer.n0.loop
optimizer.n0.loop:
%optimizer.n0.p = phi i32 [ %tid, %optimizer.entry ], [ %optimizer.n0.next, %optimizer.n0.advance ]
%optimizer.n0.more = icmp ult i32 %optimizer.n0.p, 64
br i1 %optimizer.n0.more, label %optimizer.n0.step, label %optimizer.n0.done
optimizer.n0.step:
%optimizer.n0.q = add i32 %optimizer.n0.p, 0
%optimizer.n0.e = add i32 %optimizer.n0.p, 0
%optimizer.n0.frozen.ptr = getelementptr i8, ptr %frozen, i32 %optimizer.n0.q
%optimizer.n0.gradient.ptr = getelementptr float, ptr %gradient, i32 %optimizer.n0.e
%optimizer.n0.moment.ptr = getelementptr float, ptr %moments, i32 %optimizer.n0.q
%optimizer.n0.variance.ptr = getelementptr float, ptr %variances, i32 %optimizer.n0.q
%optimizer.n0.weight.index = add i32 %optimizer.n0.p, 0
%optimizer.n0.weight.ptr = getelementptr float, ptr %weights, i32 %optimizer.n0.weight.index
%optimizer.n0.frozen.value = load i8, ptr %optimizer.n0.frozen.ptr, align 1
%optimizer.n0.is.frozen = icmp ne i8 %optimizer.n0.frozen.value, 0
br i1 %optimizer.n0.is.frozen, label %optimizer.n0.advance, label %optimizer.n0.update
optimizer.n0.update:
%optimizer.n0.gradient.value = load float, ptr %optimizer.n0.gradient.ptr, align 4
%optimizer.n0.moment.run = load float, ptr %optimizer.n0.moment.ptr, align 4
%optimizer.n0.variance.run = load float, ptr %optimizer.n0.variance.ptr, align 4
%optimizer.n0.weight.model = load float, ptr %optimizer.n0.weight.ptr, align 4
%optimizer.n0.weight.value = call float @recipe.state.from.model(float %optimizer.n0.weight.model)
%optimizer.n0.one.beta1 = call float @recipe.state.sub(float 0x3FF0000000000000, float %beta1)
%optimizer.n0.one.beta2 = call float @recipe.state.sub(float 0x3FF0000000000000, float %beta2)
%optimizer.n0.moment.part = call float @recipe.state.mul(float %beta1, float %optimizer.n0.moment.run)
%optimizer.n0.gradient.part = call float @recipe.state.mul(float %optimizer.n0.one.beta1, float %optimizer.n0.gradient.value)
%optimizer.n0.moment.new = call float @recipe.state.add(float %optimizer.n0.moment.part, float %optimizer.n0.gradient.part)
%optimizer.n0.gradient.square = call float @recipe.state.mul(float %optimizer.n0.gradient.value, float %optimizer.n0.gradient.value)
%optimizer.n0.variance.part = call float @recipe.state.mul(float %beta2, float %optimizer.n0.variance.run)
%optimizer.n0.gradient.variance = call float @recipe.state.mul(float %optimizer.n0.one.beta2, float %optimizer.n0.gradient.square)
%optimizer.n0.variance.new = call float @recipe.state.add(float %optimizer.n0.variance.part, float %optimizer.n0.gradient.variance)
store float %optimizer.n0.moment.new, ptr %optimizer.n0.moment.ptr, align 4
store float %optimizer.n0.variance.new, ptr %optimizer.n0.variance.ptr, align 4
%optimizer.n0.m.correct = call float @recipe.state.sub(float 0x3FF0000000000000, float %beta1.power)
%optimizer.n0.v.correct = call float @recipe.state.sub(float 0x3FF0000000000000, float %beta2.power)
%optimizer.n0.m.hat = call float @recipe.state.div(float %optimizer.n0.moment.new, float %optimizer.n0.m.correct)
%optimizer.n0.v.hat = call float @recipe.state.div(float %optimizer.n0.variance.new, float %optimizer.n0.v.correct)
%optimizer.n0.root = call float @recipe.state.sqrt(float %optimizer.n0.v.hat)
%optimizer.n0.denominator = call float @recipe.state.add(float %optimizer.n0.root, float %epsilon)
%optimizer.n0.direction = call float @recipe.state.div(float %optimizer.n0.m.hat, float %optimizer.n0.denominator)
%optimizer.n0.decay = call float @recipe.state.mul(float %decay, float %optimizer.n0.weight.value)
%optimizer.n0.total = call float @recipe.state.add(float %optimizer.n0.direction, float %optimizer.n0.decay)
%optimizer.n0.change = call float @recipe.state.mul(float %rate, float %optimizer.n0.total)
%optimizer.n0.next.state = call float @recipe.state.sub(float %optimizer.n0.weight.value, float %optimizer.n0.change)
%optimizer.n0.next.weight = call float @recipe.model.from.state(float %optimizer.n0.next.state)
store float %optimizer.n0.next.weight, ptr %optimizer.n0.weight.ptr, align 4
br label %optimizer.n0.advance
optimizer.n0.advance:
%optimizer.n0.next = add i32 %optimizer.n0.p, %threads
br label %optimizer.n0.loop
optimizer.n0.done:
br label %optimizer.n2.loop
optimizer.n2.loop:
%optimizer.n2.p = phi i32 [ %tid, %optimizer.n0.done ], [ %optimizer.n2.next, %optimizer.n2.advance ]
%optimizer.n2.more = icmp ult i32 %optimizer.n2.p, 33
br i1 %optimizer.n2.more, label %optimizer.n2.step, label %optimizer.n2.done
optimizer.n2.step:
%optimizer.n2.q = add i32 %optimizer.n2.p, 64
%optimizer.n2.e = add i32 %optimizer.n2.p, 64
%optimizer.n2.frozen.ptr = getelementptr i8, ptr %frozen, i32 %optimizer.n2.q
%optimizer.n2.gradient.ptr = getelementptr float, ptr %gradient, i32 %optimizer.n2.e
%optimizer.n2.moment.ptr = getelementptr float, ptr %moments, i32 %optimizer.n2.q
%optimizer.n2.variance.ptr = getelementptr float, ptr %variances, i32 %optimizer.n2.q
%optimizer.n2.weight.index = add i32 %optimizer.n2.p, 64
%optimizer.n2.weight.ptr = getelementptr float, ptr %weights, i32 %optimizer.n2.weight.index
%optimizer.n2.frozen.value = load i8, ptr %optimizer.n2.frozen.ptr, align 1
%optimizer.n2.is.frozen = icmp ne i8 %optimizer.n2.frozen.value, 0
br i1 %optimizer.n2.is.frozen, label %optimizer.n2.advance, label %optimizer.n2.update
optimizer.n2.update:
%optimizer.n2.gradient.value = load float, ptr %optimizer.n2.gradient.ptr, align 4
%optimizer.n2.moment.run = load float, ptr %optimizer.n2.moment.ptr, align 4
%optimizer.n2.variance.run = load float, ptr %optimizer.n2.variance.ptr, align 4
%optimizer.n2.weight.model = load float, ptr %optimizer.n2.weight.ptr, align 4
%optimizer.n2.weight.value = call float @recipe.state.from.model(float %optimizer.n2.weight.model)
%optimizer.n2.one.beta1 = call float @recipe.state.sub(float 0x3FF0000000000000, float %beta1)
%optimizer.n2.one.beta2 = call float @recipe.state.sub(float 0x3FF0000000000000, float %beta2)
%optimizer.n2.moment.part = call float @recipe.state.mul(float %beta1, float %optimizer.n2.moment.run)
%optimizer.n2.gradient.part = call float @recipe.state.mul(float %optimizer.n2.one.beta1, float %optimizer.n2.gradient.value)
%optimizer.n2.moment.new = call float @recipe.state.add(float %optimizer.n2.moment.part, float %optimizer.n2.gradient.part)
%optimizer.n2.gradient.square = call float @recipe.state.mul(float %optimizer.n2.gradient.value, float %optimizer.n2.gradient.value)
%optimizer.n2.variance.part = call float @recipe.state.mul(float %beta2, float %optimizer.n2.variance.run)
%optimizer.n2.gradient.variance = call float @recipe.state.mul(float %optimizer.n2.one.beta2, float %optimizer.n2.gradient.square)
%optimizer.n2.variance.new = call float @recipe.state.add(float %optimizer.n2.variance.part, float %optimizer.n2.gradient.variance)
store float %optimizer.n2.moment.new, ptr %optimizer.n2.moment.ptr, align 4
store float %optimizer.n2.variance.new, ptr %optimizer.n2.variance.ptr, align 4
%optimizer.n2.m.correct = call float @recipe.state.sub(float 0x3FF0000000000000, float %beta1.power)
%optimizer.n2.v.correct = call float @recipe.state.sub(float 0x3FF0000000000000, float %beta2.power)
%optimizer.n2.m.hat = call float @recipe.state.div(float %optimizer.n2.moment.new, float %optimizer.n2.m.correct)
%optimizer.n2.v.hat = call float @recipe.state.div(float %optimizer.n2.variance.new, float %optimizer.n2.v.correct)
%optimizer.n2.root = call float @recipe.state.sqrt(float %optimizer.n2.v.hat)
%optimizer.n2.denominator = call float @recipe.state.add(float %optimizer.n2.root, float %epsilon)
%optimizer.n2.direction = call float @recipe.state.div(float %optimizer.n2.m.hat, float %optimizer.n2.denominator)
%optimizer.n2.decay = call float @recipe.state.mul(float %decay, float %optimizer.n2.weight.value)
%optimizer.n2.total = call float @recipe.state.add(float %optimizer.n2.direction, float %optimizer.n2.decay)
%optimizer.n2.change = call float @recipe.state.mul(float %rate, float %optimizer.n2.total)
%optimizer.n2.next.state = call float @recipe.state.sub(float %optimizer.n2.weight.value, float %optimizer.n2.change)
%optimizer.n2.next.weight = call float @recipe.model.from.state(float %optimizer.n2.next.state)
store float %optimizer.n2.next.weight, ptr %optimizer.n2.weight.ptr, align 4
br label %optimizer.n2.advance
optimizer.n2.advance:
%optimizer.n2.next = add i32 %optimizer.n2.p, %threads
br label %optimizer.n2.loop
optimizer.n2.done:
br label %optimizer.done
optimizer.done:
br label %epoch.done
epoch.done:
%timing.epoch.end.clock = call i64 @recipe.clock()
%timing.epoch.end.base = getelementptr i8, ptr %contexts, i64 112
%timing.epoch.end.prior = atomicrmw umax ptr %timing.epoch.end.base, i64 %timing.epoch.end.clock monotonic
ret void
}




