import fs from "fs";const t=fs.readFileSync("rows.trace","utf8").split("\n");const e=fs.readFileSync("t-rows.err","utf8").split("\n");
const lists=[];let cur=null;for(const l of t){const m=l.match(/^precision node (\d+) .*?node \d+ (\S+), input (\d+)x\d+, output (\d+)x\d+,.* read (\d+) format (\S+)/);if(!m)continue;if(+m[1]===0){cur=[];lists.push(cur);}if(cur&&cur.length===+m[1])cur.push({op:m[2],inp:+m[3],out:+m[4],read:+m[5],fmt:m[6]});}
const nodes=lists[lists.length-1];const line=e.filter(l=>l.startsWith("probe rows nodes")).pop();
const times=[...line.matchAll(/"(\d+):(\d+)"/g)].map(m=>[+m[1],+m[2]]);
const by={};for(const[i,v] of times){const n=nodes[i];if(!n)continue;const k=n.fmt;(by[k]??={n:0,t:0,b:0,w:0});by[k].n++;by[k].t+=v;by[k].b+=n.read;by[k].w+=n.inp*n.out;}
let T=0;for(const v of Object.values(by))T+=v.t;
for(const[k,v] of Object.entries(by).sort((a,b)=>b[1].t-a[1].t))console.log(k.padEnd(8),String(v.n).padStart(4),"time",(v.t/1e3).toFixed(1).padStart(8),(100*v.t/T).toFixed(0).padStart(3)+"%","MB",(v.b/1e6).toFixed(0).padStart(6),"MB/time",(v.b/v.t).toFixed(1).padStart(7),"Mweights/time",(v.w/v.t/1e3).toFixed(1));
