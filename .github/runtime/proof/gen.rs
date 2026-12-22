// Writes one module for each path of each target from the path code of recipe.rs and build.rs, and the table proof.c walks.
use std::fmt::Write as _;
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Backend { Cpu, Amd, Nvidia }
#[allow(dead_code)]
enum BackendTarget { Cpu { target: String }, Amd { architecture: String }, Nvidia { architecture: String } }
impl BackendTarget {
	fn backend(&self) -> Backend {
		match self { Self::Cpu { .. } => Backend::Cpu, Self::Amd { .. } => Backend::Amd, Self::Nvidia { .. } => Backend::Nvidia }
	}
}
fn cpu_identity(target: &str) -> Result<(&str, &str, &str, &str), ()> { Ok(("", "", "", target)) }
include!("paths.inc");

const NUMBERS: &str = "define internal float @recipe.state.from.u32(i32 %v) #1 { entry: %r = uitofp i32 %v to float ret float %r }\ndefine internal float @recipe.state.from.s32(i32 %v) #1 { entry: %r = sitofp i32 %v to float ret float %r }\n";
fn module(backend: Backend, path: usize) -> String {
	let plain = path_helpers("float");
	let plain = if backend == Backend::Cpu { plain.replace(" addrspace(3)", "") } else { plain };
	install_path(format!("{NUMBERS}{plain}"), backend, "", Some(path))
}
/// The kernels whose instructions are counted: sixteen codes, and sixteen codes as floats. Every lane has its own
/// weights and its own slice of the staged codes, as in the row bodies.
fn counted(backend: Backend, path: usize) -> String {
	let (triple, kernel, lane) = match backend {
		Backend::Nvidia => ("nvptx64-nvidia-cuda", "ptx_kernel", "llvm.nvvm.read.ptx.sreg.tid.x"),
		Backend::Amd => ("amdgcn-amd-amdhsa", "amdgpu_kernel", "llvm.amdgcn.workitem.id.x"),
		Backend::Cpu => ("", "", ""),
	};
	let mut ir = format!("target triple = \"{triple}\"\ndeclare i32 @{lane}()\n{}", module(backend, path));
	let lanes = format!("%lane = call i32 @{lane}()\n%weight.at = mul i32 %lane, 16\n%weight.ptr = getelementptr i8, ptr addrspace(1) %weights, i32 %weight.at\n%out.at = mul i32 %lane, 4\n%out.ptr = getelementptr i8, ptr addrspace(1) %out, i32 %out.at\n%w = load <4 x i32>, ptr addrspace(1) %weight.ptr, align 16\n");
	for name in ["su", "ss"] {
		let mask = if name == "su" { "%a = and <4 x i32> %w, <i32 252645135, i32 252645135, i32 252645135, i32 252645135>" } else { "%a = or <4 x i32> %w, zeroinitializer" };
		let _ = write!(ir, "define protected {kernel} void @{name}16(ptr addrspace(1) %weights, ptr addrspace(3) %staged, ptr addrspace(1) %out) #0 {{ entry:\n{lanes}{mask}\n%staged.at = mul i32 %lane, 32\n%staged.ptr = getelementptr i8, ptr addrspace(3) %staged, i32 %staged.at\n%r = call i32 @recipe.path.dot16.{name}(<4 x i32> %a, ptr addrspace(3) %staged.ptr)\nstore i32 %r, ptr addrspace(1) %out.ptr, align 4\nret void\n}}\n");
	}
	let _ = write!(ir, "define protected {kernel} void @number(ptr addrspace(1) %weights, ptr addrspace(3) %staged, ptr addrspace(1) %out) #0 {{ entry:\n{lanes}");
	let mut sum = "0.0".to_owned();
	for code in 0..16 {
		let _ = write!(ir, "%c{code}.w = extractelement <4 x i32> %w, i32 {}\n%c{code}.s = lshr i32 %c{code}.w, {}\n%c{code} = and i32 %c{code}.s, 15\n%f{code} = call float @recipe.path.number.u(i32 %c{code})\n%s{code} = call float @llvm.fma.f32(float %f{code}, float %f{code}, float {sum})\n", code / 4, code % 4 * 8);
		sum = format!("%s{code}");
	}
	let _ = write!(ir, "store float {sum}, ptr addrspace(1) %out.ptr, align 4\nret void\n}}\n");
	if !ir.contains("declare float @llvm.fma.f32") { ir.push_str("declare float @llvm.fma.f32(float, float, float)\n"); }
	ir + "attributes #0 = { nounwind }\nattributes #1 = { alwaysinline nounwind }\n"
}
/// The same definitions for the processor. A GPU instruction becomes its documented arithmetic.
fn executed(backend: Backend, path: usize, id: &str, listed: bool) -> String {
	let mut ir = module(backend, path).replace(" addrspace(3)", "").replace(" addrspace(1)", "");
	ir = ir.replace("call i32 asm \"mad.wide.s16 $0, $1, $2, $3;\", \"=r,h,h,r\"(", "call i32 @wide(");
	while let Some(start) = ir.find("call i32 asm \"{") {
		let end = ir[start..].find("\"=r,r,r,r\"(").expect("the halves asm has its constraints") + start + "\"=r,r,r,r\"(".len();
		ir.replace_range(start..end, "call i32 @halves(");
	}
	assert!(!ir.contains(" asm "), "an asm form of {id} has no arithmetic here");
	ir = ir.lines().filter(|line| !line.starts_with("declare i32 @llvm.nvvm.idp4a") && !line.starts_with("declare i32 @llvm.amdgcn.sudot4")).collect::<Vec<_>>().join("\n");
	ir = ir.replace("@llvm.nvvm.idp4a.u.s(", "@bytes(i1 false, ").replace("@llvm.nvvm.idp4a.s.s(", "@bytes(i1 true, ");
	ir = ir.replace("@llvm.amdgcn.sudot4(", "@signed_bytes(");
	if !listed && ir.contains("@llvm.x86.avx512.vpdpbusd.128(") {
		ir = ir.lines().filter(|line| !line.starts_with("declare <4 x i32> @llvm.x86.avx512.vpdpbusd")).collect::<Vec<_>>().join("\n").replace("@llvm.x86.avx512.vpdpbusd.128(", "@quads(");
		ir.push_str("\ndefine internal <4 x i32> @quads(<4 x i32> %c, <4 x i32> %a, <4 x i32> %b) #1 { entry:\n%ab = bitcast <4 x i32> %a to <16 x i8>\n%bb = bitcast <4 x i32> %b to <16 x i8>\n%aw = zext <16 x i8> %ab to <16 x i32>\n%bw = sext <16 x i8> %bb to <16 x i32>\n%p = mul <16 x i32> %aw, %bw\n");
		let mut sum = "%c".to_owned();
		for part in 0..4 {
			let _ = write!(ir, "%p{part} = shufflevector <16 x i32> %p, <16 x i32> poison, <4 x i32> <i32 {}, i32 {}, i32 {}, i32 {}>\n%q{part} = add <4 x i32> {sum}, %p{part}\n", part, part + 4, part + 8, part + 12);
			sum = format!("%q{part}");
		}
		let _ = write!(ir, "ret <4 x i32> {sum}\n}}\n");
	}
	ir.push_str("\ndefine internal i32 @wide(i16 %a, i16 %b, i32 %c) #1 { entry: %x = sext i16 %a to i32 %y = sext i16 %b to i32 %p = mul i32 %x, %y %r = add i32 %c, %p ret i32 %r }\ndefine internal i32 @halves(i32 %a, i32 %b, i32 %c) #1 { entry: %al = trunc i32 %a to i16 %bl = trunc i32 %b to i16 %au = lshr i32 %a, 16 %bu = lshr i32 %b, 16 %ah = trunc i32 %au to i16 %bh = trunc i32 %bu to i16 %s = call i32 @wide(i16 %al, i16 %bl, i32 %c) %r = call i32 @wide(i16 %ah, i16 %bh, i32 %s) ret i32 %r }\n");
	ir.push_str("define internal i32 @bytes(i1 %sign, i32 %a, i32 %b, i32 %c) #1 { entry:\n");
	let mut sum = "%c".to_owned();
	for byte in 0..4 {
		let _ = write!(ir, "%a{byte}.u = shl i32 %a, {up}\n%a{byte}.s = ashr i32 %a{byte}.u, 24\n%a{byte}.z = lshr i32 %a{byte}.u, 24\n%a{byte} = select i1 %sign, i32 %a{byte}.s, i32 %a{byte}.z\n%b{byte}.u = shl i32 %b, {up}\n%b{byte} = ashr i32 %b{byte}.u, 24\n%p{byte} = mul i32 %a{byte}, %b{byte}\n%s{byte} = add i32 {sum}, %p{byte}\n", up = 24 - 8 * byte);
		sum = format!("%s{byte}");
	}
	let _ = write!(ir, "ret i32 {sum}\n}}\ndefine internal i32 @signed_bytes(i1 %sa, i32 %a, i1 %sb, i32 %b, i32 %c, i1 %clamp) #1 {{ entry: %r = call i32 @bytes(i1 %sa, i32 %a, i32 %b, i32 %c) ret i32 %r }}\n");
	for name in ["su", "ss"] {
		let _ = write!(ir, "define i32 @{id}_{name}16(ptr %w, ptr %staged) {{ entry:\n%a = load <4 x i32>, ptr %w, align 4\n%r = call i32 @recipe.path.dot16.{name}(<4 x i32> %a, ptr %staged)\nret i32 %r\n}}\ndefine i32 @{id}_{name}4(i32 %a, ptr %staged, i32 %word) {{ entry:\n%r = call i32 @recipe.path.dot4.{name}(i32 %a, ptr %staged, i32 %word)\nret i32 %r\n}}\n");
	}
	let _ = write!(ir, "define i32 @{id}_halves() {{ entry:\n%h = call i1 @recipe.path.halves()\n%r = zext i1 %h to i32\nret i32 %r\n}}\ndefine i64 @{id}_slot(i64 %code) {{ entry:\n%r = call i64 @recipe.path.slot(i64 %code)\nret i64 %r\n}}\ndefine float @{id}_u(i32 %code) {{ entry:\n%r = call float @recipe.path.number.u(i32 %code)\nret float %r\n}}\ndefine float @{id}_s(i32 %code) {{ entry:\n%r = call float @recipe.path.number.s(i32 %code)\nret float %r\n}}\n");
	ir + "attributes #1 = { alwaysinline nounwind }\n"
}
fn main() {
	let out = std::env::args().nth(1).expect("output folder");
	let nvidia = |name: &str| BackendTarget::Nvidia { architecture: name.to_owned() };
	let amd = |name: &str| BackendTarget::Amd { architecture: name.to_owned() };
	let targets = [("cpu", BackendTarget::Cpu { target: "+avx2,+avxvnni,+ssse3".to_owned() }), ("sm_37", nvidia("sm_37")), ("sm_52", nvidia("sm_52")), ("sm_61", nvidia("sm_61")), ("gfx900", amd("gfx900")), ("gfx1101", amd("gfx1101"))];
	let (mut externs, mut table) = (String::new(), String::new());
	for (name, target) in &targets {
		for (index, path) in PACKED_PATHS.iter().enumerate().filter(|(_, path)| (path.on)(target)) {
			let id = format!("{name}_{}", path.name.replace('-', "_"));
			if target.backend() != Backend::Cpu { std::fs::write(format!("{out}/count-{name}-{}.ll", path.name), counted(target.backend(), index)).unwrap(); }
			std::fs::write(format!("{out}/run-{id}.ll"), executed(target.backend(), index, &id, false)).unwrap();
			if target.backend() == Backend::Cpu { std::fs::write(format!("{out}/list-{id}.ll"), executed(target.backend(), index, &id, true)).unwrap(); }
			let _ = writeln!(externs, "int {id}_su16(const void *, const void *), {id}_ss16(const void *, const void *), {id}_su4(int, const void *, int), {id}_ss4(int, const void *, int), {id}_halves(void); long {id}_slot(long); float {id}_u(int), {id}_s(int);");
			let _ = writeln!(table, "\t{{\"{name} {}\", {}, {id}_su16, {id}_ss16, {id}_su4, {id}_ss4, {id}_halves, {id}_slot, {id}_u, {id}_s}},", path.name, i32::from(path.integer));
		}
	}
	std::fs::write(format!("{out}/table.h"), format!("{externs}static const struct path paths[] = {{\n{table}}};\n")).unwrap();
	std::fs::write(format!("{out}/old-gfx900.ll"), "target triple = \"amdgcn-amd-amdhsa\"\ndeclare i32 @llvm.amdgcn.sudot4(i1, i32, i1, i32, i32, i1)\ndefine protected amdgpu_kernel void @old(i32 %a, i32 %b, ptr addrspace(1) %out) { entry:\n%r = call i32 @llvm.amdgcn.sudot4(i1 false, i32 %a, i1 true, i32 %b, i32 0, i1 false)\nstore i32 %r, ptr addrspace(1) %out, align 4\nret void\n}\n").unwrap();
}
