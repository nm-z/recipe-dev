import fs from "fs";const t=fs.readFileSync("clk-lowqos.trace","utf8").split("\n");
const lists=[];let cur=null;for(const l of t){const m=l.match(/^precision node (\d+) block (\d+) (\S+), node \d+ (\S+),/);if(!m)continue;if(+m[1]===0){cur=[];lists.push(cur);}if(cur&&cur.length===+m[1])cur.push(m[4]);}
const nodes=lists[lists.length-1];
for(const w of ["41..42","42..43"]){const ls=t.filter(l=>l.startsWith("clocks window "+w));ls.forEach((l,d)=>{const ticks=[...l.matchAll(/n(\d+):(\d+)/g)].map(m=>[+m[1],+m[2]]);let ex=0,big=0,con=0,tot=0;for(const[i,v] of ticks){tot+=v;if(nodes[i]==="Exchange"){ex+=v;if(v>500000)big++;}if(nodes[i]==="Contraction")con+=v;}console.log(w,"line",d,"total",(tot/1e6).toFixed(1),"exchange",(ex/1e6).toFixed(1),"big",big,"contraction",(con/1e6).toFixed(1));});}
