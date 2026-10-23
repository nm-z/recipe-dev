import fs from "fs";const t=fs.readFileSync("clk.trace","utf8").split("\n");
const nodes=[];for(const l of t){const m=l.match(/^precision node (\d+) block (\d+) (\S+), node \d+ (\S+), input (\S+), output (\S+),.* format (\S+)/);if(m&&nodes.length===+m[1])nodes.push({kind:m[3],op:m[4],inp:m[5],out:m[6],fmt:m[7]});}
const lines=t.filter(l=>l.startsWith("clocks window 41..42"));const l=lines[0];
const ticks=[...l.matchAll(/n(\d+):(\d+)/g)].map(m=>[+m[1],+m[2]]);
let total=0;const by={};const byop={};
for(const [i,v] of ticks){const n=nodes[i]||{op:"?",kind:"?"};total+=v;const k=n.op;(by[k]??={n:0,t:0});by[k].n++;by[k].t+=v;}
console.log("nodes",ticks.length,"known",nodes.length,"total ms",(total/1e6).toFixed(2));
for(const [k,v] of Object.entries(by).sort((a,b)=>b[1].t-a[1].t))console.log(k.padEnd(14),String(v.n).padStart(5),(v.t/1e6).toFixed(2).padStart(8),"ms",(v.t/v.n/1e3).toFixed(1).padStart(7),"us/node");
const small=ticks.filter(([i,v])=>nodes[i]&&nodes[i].op!=="Contraction").map(([i,v])=>v).sort((a,b)=>a-b);console.log("non-contraction median us",(small[small.length>>1]/1e3).toFixed(1),"min",(small[0]/1e3).toFixed(1));
