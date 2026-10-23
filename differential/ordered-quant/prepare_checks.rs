use std::{fs, path::Path};
fn main() {
	let root = Path::new("/home/nate/codex/asm-port/recipe-exch");
	let out = root.join("differential/ordered-quant");
	for (kind, source) in [("q6", "q6-wide/check_q6.rs"), ("iq2", "iq-wide/iq2/check_iq2.rs")] {
		let mut text = fs::read_to_string(root.join(source)).unwrap().replace("rows.div_ceil(8).max(1)", "rows.div_ceil(256).max(1)");
		let begin = text.find("let replacement = match mode.as_str()").unwrap();
		let end = text[begin..].find("if let Some((a,b))").unwrap() + begin;
		let mut modes = text[begin..end].replace(", ", ",");
		modes = modes.replace("%r22, [%a8+192]", "%r22,[%a8+192]");
		if kind == "iq2" {
			modes = modes.replace("%r20, [%a8]", "%r20,[%a8]");
		}
		text.replace_range(begin..end, &modes);
		fs::write(out.join(format!("check_{kind}.rs")), text).unwrap();
	}
	let source = fs::read_to_string(root.join("differential/make_suite.rs")).unwrap();
	let source = source.replace("let rows=7usize;let cols=256usize;", "let args:Vec<_>=std::env::args().collect();let rows:usize=args[2].parse().unwrap();let cols:usize=args[3].parse().unwrap();");
	let start = source.find("[(\"f32\",0,1,4)").unwrap();
	let end = source[start..].find("] {").unwrap() + start + 1;
	let mut source = source;
	source.replace_range(start..end, "[(\"q6\",14,256,210),(\"iq2\",16,256,66)]");
	fs::write(out.join("make_more.rs"), source).unwrap();
}
