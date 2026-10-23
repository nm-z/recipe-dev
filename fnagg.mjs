import fs from "fs";const t=fs.readFileSync(process.argv[2],"utf8").split("\n");
const lists=[];let cur=null;for(const l of t){const m=l.match(/^precision node (\d+) block (\d+) (\S+), node (\d+) (\S+), input (\S+), output (\S+),.*format (\S+)/);if(!m)continue;if(+m[1]===0){cur=[];lists.push(cur);}if(cur&&cur.length===+m[1])cur.push({op:m[5],inp:m[6],out:m[7],fmt:m[8],global:+m[4]});}
console.log("lists",lists.map(x=>x.length).join(","));
const win=process.argv[3]||"48..49";const ls=t.filter(l=>l.startsWith("clocks window "+win+" "));
const by={};let all=0;
ls.forEach((l,d)=>{const ticks=[...l.matchAll(/n(\d+):(\d+)/g)].map(m=>[+m[1],+m[2]]);const max=Math.max(...ticks.map(x=>x[0]));
 const nodes=lists.slice().reverse().find(x=>x.length>max&&x.length===ticks.length)||lists.slice().reverse().find(x=>x.length>max);
 let tot=0;for(const[i,v] of ticks){tot+=v;const n=nodes[i];const k=n.op+(n.op.startsWith("Contr")||n.op.startsWith("Expert")?"/"+n.fmt:"");(by[k]??={n:0,t:0});by[k].n++;by[k].t+=v;}
 all+=tot;console.log("die",d,"nodes",ticks.length,"of list",nodes.length,"ms",(tot/1e6).toFixed(2));});
console.log("sum ms",(all/1e6).toFixed(2));
for(const[k,v] of Object.entries(by).sort((a,b)=>b[1].t-a[1].t).slice(0,25))console.log(k.padEnd(24),String(v.n).padStart(5),(v.t/1e6).toFixed(2).padStart(8),"ms",(v.t/v.n/1e3).toFixed(1).padStart(7),"us/node");
