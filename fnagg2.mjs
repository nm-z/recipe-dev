import fs from "fs";const t=fs.readFileSync(process.argv[2],"utf8").split("\n");
let nodes=[];for(const l of t){const m=l.match(/^precision node (\d+) block (\d+) (\S+), node (\d+) (\S+), input (\S+), output (\S+),.*read (\d+) format (\S+)/);if(m&&nodes.length===+m[1])nodes.push({block:+m[2],op:m[5],inp:m[6],out:m[7],read:+m[8],fmt:m[9]});}
const ls=t.filter(l=>l.startsWith("clocks window "+process.argv[3]+" "));
let off=0;const by={};const perdie=[];
ls.forEach((l,d)=>{const ticks=[...l.matchAll(/n(\d+):(\d+)/g)].map(m=>[+m[1],+m[2]]);const s={};let tot=0,rd=0;
 for(const[i,v] of ticks){const n=nodes[off+i];tot+=v;rd+=n.read;const k=n.op+(/Contr|Expert/.test(n.op)?"/"+n.fmt:"");(by[k]??={n:0,t:0,r:0});by[k].n++;by[k].t+=v;by[k].r+=n.read;}
 if(ticks.length)console.log("die",d,"global",off+".."+(off+ticks.length-1),"blocks",nodes[off].block+".."+nodes[off+ticks.length-1].block,"ms",(tot/1e6).toFixed(2),"MB",(rd/1e6).toFixed(0));off+=ticks.length+1;});
console.log("nodes",nodes.length,"mapped",off);
for(const[k,v] of Object.entries(by).sort((a,b)=>b[1].t-a[1].t).slice(0,22))console.log(k.padEnd(24),String(v.n).padStart(5),(v.t/1e6).toFixed(2).padStart(8),"ms",(v.t/v.n/1e3).toFixed(1).padStart(7),"us/node",(v.r/v.t).toFixed(1).padStart(6),"GB/s");
