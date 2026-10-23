import fs from "fs";const t=fs.readFileSync("clk.trace","utf8").split("\n");
const lists=[];let cur=null;for(const l of t){const m=l.match(/^precision node (\d+) block (\d+) (\S+), node \d+ (\S+), input (\S+), output (\S+),/);if(!m)continue;if(+m[1]===0){cur=[];lists.push(cur);}if(cur&&cur.length===+m[1])cur.push({i:+m[1],kind:m[3],op:m[4],inp:m[5],out:m[6]});}
console.log("lists",lists.map(x=>x.length).join(","));
const l=t.filter(l=>l.startsWith("clocks window 41..42"))[0];
const ticks=[...l.matchAll(/n(\d+):(\d+)/g)].map(m=>[+m[1],+m[2]]);
const nodes=lists.find(x=>x.length===ticks.length)||lists[lists.length-1];console.log("using list of",nodes.length,"for",ticks.length,"clocks");
const by={};let total=0;for(const [i,v] of ticks){const k=nodes[i]?.op??"?";total+=v;(by[k]??={n:0,t:0});by[k].n++;by[k].t+=v;}
console.log("total ms",(total/1e6).toFixed(2));
for(const [k,v] of Object.entries(by).sort((a,b)=>b[1].t-a[1].t))console.log(k.padEnd(14),String(v.n).padStart(5),(v.t/1e6).toFixed(2).padStart(8),"ms",(v.t/v.n/1e3).toFixed(1).padStart(7),"us/node");
console.log(nodes.slice(0,40).map(n=>`${String(n.i).padStart(4)} ${n.op.padEnd(12)} ${n.inp.padEnd(11)}-> ${n.out.padEnd(11)} ${(ticks[n.i][1]/1e3).toFixed(1)}`).join("\n"));
