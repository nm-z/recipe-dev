use std::fmt::Write;
use std::fs;

fn numbers(text: &str) -> Vec<u64> {
	text.split(',').filter_map(|item| {
		let token = item.trim();
		if token.is_empty() { return None; }
		Some(if let Some(hex) = token.strip_prefix("0x") { u64::from_str_radix(hex,16).unwrap() } else { token.parse().unwrap() })
	}).collect()
}
fn ggml(text: &str, ty: &str, name: &str) -> Vec<u64> {
	let marker=format!("GGML_TABLE_BEGIN({ty}, {name},");
	let begin=text.find(&marker).unwrap();let rest=&text[begin..];let body=&rest[rest.find('\n').unwrap()+1..];
	numbers(&body[..body.find("GGML_TABLE_END()").unwrap()])
}
fn recipe(text: &str, name: &str) -> Vec<u64> {
	let begin=text.find(&format!("const {name}:")).unwrap();let rest=&text[begin..];let body=&rest[rest.find("= [").unwrap()+3..];
	numbers(&body[..body.find("];").unwrap()])
}
fn asm_table(name: &str, bytes: &[u8]) -> String {
	let mut out=format!("\t.ascii \".const .align 1 .b8 {name}[{}] = {{\\n\"\n",bytes.len());
	for (row,chunk) in bytes.chunks(32).enumerate() {
		out.push_str("\t.ascii \"");
		for (column,byte) in chunk.iter().enumerate() {
			write!(&mut out,"{byte}").unwrap();
			if row*32+column+1<bytes.len(){out.push(',');}
		}
		out.push_str("\\n\"\n");
	}
	out.push_str("\t.ascii \"};\\n\"\n");out
}
fn main() {
	let args:Vec<_>=std::env::args().collect();assert_eq!(args.len(),4);
	let header=fs::read_to_string(&args[1]).unwrap();let archived=fs::read_to_string(&args[2]).unwrap();let out=&args[3];
	let iq2:Vec<u8>=ggml(&header,"uint64_t","iq2xxs_grid").iter().flat_map(|v|v.to_le_bytes()).collect();
	let iq1:Vec<u8>=ggml(&header,"uint64_t","iq1s_grid").iter().flat_map(|v|v.to_le_bytes()).collect();
	let signs:Vec<u8>=ggml(&header,"uint8_t","ksigns_iq2xs").iter().map(|v|u8::try_from(*v).unwrap()).collect();
	let compressed2=recipe(&archived,"IQ2_XXS");let compressed1=recipe(&archived,"IQ1");let levels=recipe(&archived,"IQ2_LEVELS");
	assert_eq!(iq2.len(),2048);assert_eq!(iq1.len(),16384);assert_eq!(signs.len(),128);assert_eq!(compressed2.len(),256);assert_eq!(compressed1.len(),2048);
	for (index,key) in compressed2.iter().enumerate() {for lane in 0..8 {let code=(key>>(2*lane))&3;assert_eq!(iq2[index*8+lane],levels[code as usize] as u8,"IQ2 table index {index} lane {lane}");}}
	for (index,key) in compressed1.iter().enumerate() {for lane in 0..8 {let code=(key>>(2*lane))&3;assert_eq!(iq1[index*8+lane],(code as i8-1) as u8,"IQ1 table index {index} lane {lane}");}}
	for (index,mask) in signs.iter().enumerate() {let parity=(index.count_ones()%2) as u8;assert_eq!(*mask,index as u8 | (parity<<7));}
	fs::write(format!("{out}/iq2_tables.spart"),asm_table("iq2_grid",&iq2)+&asm_table("iq2_signs",&signs)).unwrap();
	fs::write(format!("{out}/iq1_tables.spart"),asm_table("iq1_grid",&iq1)).unwrap();
	fs::write(format!("{out}/iq2_grid.bin"),&iq2).unwrap();fs::write(format!("{out}/iq1_grid.bin"),&iq1).unwrap();fs::write(format!("{out}/iq2_signs.bin"),&signs).unwrap();
	println!("iq2 grid_entries=256 table_bytes=2048 recipe_differences=0");
	println!("iq1 grid_entries=2048 table_bytes=16384 recipe_differences=0");
	println!("iq2 signs=128 parity_differences=0");
}
