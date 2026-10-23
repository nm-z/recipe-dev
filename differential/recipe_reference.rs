use recipe::*;
fn main(){let root=std::env::var("FIXTURE_ROOT").unwrap();std::fs::copy(std::env::current_exe().unwrap(),format!("{root}/recipe-reference.bin")).unwrap();let shape=std::fs::read_to_string(format!("{root}/shape.txt")).unwrap();let dims:Vec<usize>=shape.split_whitespace().map(|s|s.parse().unwrap()).collect();
	let bytes=std::fs::read(format!("{root}/input.bin")).unwrap();let input:Vec<f64>=bytes.chunks_exact(4).map(|b|f32::from_le_bytes(b.try_into().unwrap())as f64).collect();assert_eq!(input.len(),dims[1]);
	let data=recipe.data(format!("{root}/weights.gguf"));let output=data.gguf().contract("weights",&input,dims[0]);assert_eq!(output.len(),dims[0]);
	std::fs::write(format!("{root}/recipe-output.bin"),output.iter().flat_map(|v|(*v as f32).to_bits().to_le_bytes()).collect::<Vec<_>>()).unwrap();println!("reference=recipe_api operation=contract values={}",output.len());
}
