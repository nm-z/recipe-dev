fn floats(path:&str)->Vec<f32>{std::fs::read(path).unwrap().chunks_exact(4).map(|b|f32::from_le_bytes(b.try_into().unwrap())).collect()}
fn main(){
 let root=std::env::args().nth(1).unwrap();let x=floats(&format!("{root}/input.bin"));let w=floats(&format!("{root}/weights.bin"));let expected=floats(&format!("{root}/recipe-output.bin"));let assembly=floats(&format!("{root}/assembly-output.bin"));
 let rows=expected.len();let cols=x.len();assert_eq!(w.len(),rows*cols);
 let f64_matches=(0..rows).filter(|&r|w[r*cols..(r+1)*cols].iter().zip(&x).map(|(a,b)|*a as f64 * *b as f64).sum::<f64>() as f32==expected[r]).count();
 println!("f64_accumulator_matches={f64_matches}/{rows}");
 for lanes in [1usize,2,4,8,16,32,64,128,256] {for fused in [false,true] {for contiguous in [false,true] {for reduction in ["linear","down","up"] {
  let mut matches=0;let mut asm_matches=0;let mut out=Vec::new();
  for r in 0..rows {
   let mut sums=vec![0f32;lanes];
   for lane in 0..lanes { for step in 0..cols.div_ceil(lanes) {
    let k=if contiguous {lane*cols.div_ceil(lanes)+step}else{lane+step*lanes};if k>=cols{continue;}
    let a=w[r*cols+k];let b=x[k];sums[lane]=if fused {a.mul_add(b,sums[lane])}else{sums[lane]+a*b};
   }}
   let sum=match reduction {
    "linear"=>sums.into_iter().sum::<f32>(),
    "down"=>{let mut offset=lanes/2;while offset>0{for i in 0..offset{sums[i]+=sums[i+offset];}offset/=2;}sums[0]},
    _=>{let mut offset=1;while offset<lanes{for i in (0..lanes).step_by(offset*2){sums[i]+=sums[i+offset];}offset*=2;}sums[0]},
   };
   matches+=usize::from(sum.to_bits()==expected[r].to_bits());asm_matches+=usize::from(sum.to_bits()==assembly[r].to_bits());out.push(format!("{:08x}",sum.to_bits()));
  }
  if matches==rows || asm_matches==rows {println!("lanes={lanes} fused={fused} contiguous={contiguous} reduction={reduction} reference_matches={matches}/{rows} assembly_matches={asm_matches}/{rows} bits={}",out.join(","));}
 }}}}
}
