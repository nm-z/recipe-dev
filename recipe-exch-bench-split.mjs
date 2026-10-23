import fs from 'node:fs';
const f='/home/nate/codex/flashnext/bench-ids.rs';let s=fs.readFileSync(f,'utf8');
const a='\tlet placed = file.model().place(prompt.len() + budget + 8, &[]);';
if(s.split(a).length!==2) throw Error('benchmark placement anchor');
s=s.replace(a,'\tlet split = std::env::var("SPLIT").map_or_else(|_| Vec::new(), |value| value.split(\',\').map(|count| count.parse::<usize>().unwrap()).collect());\n\tlet placed = file.model().place(prompt.len() + budget + 8, &split);');
fs.writeFileSync(f,s);
