import fs from "fs";const t=fs.readFileSync(process.argv[2],"utf8").split("\n");
const lists=[];let cur=null;for(const l of t){const m=l.match(/^precision node (\d+) block (\d+) (\S+), node (\d+) (\S+), input (\S+), output (\S+),.*format (\S+)/);if(!m)continue;if(+m[1]===0){cur=[];lists.push(cur);}if(cur&&cur.length===+m[1])cur.push({op:m[5],fmt:m[8],inp:m[6],out:m[7]});}
console.log("lists",lists.length,lists.slice(-8).map(x=>x.length).join(","));
const ls=t.filter(l=>l.startsWith("clocks window "+process.argv[3]+" "));
ls.forEach((l,d)=>{const ticks=[...l.matchAll(/n(\d+):(\d+)/g)].map(m=>[+m[1],+m[2]]);const nodes=lists[lists.length-ls.length+d]||lists[lists.length-1];const by={};let tot=0;
 for(const[i,v] of ticks){const n=nodes[i];const k=n?n.op+(/Contr|Expert/.test(n.op)?"/"+n.fmt:""):"?";tot+=v;(by[k]??={n:0,t:0});by[k].n++;by[k].t+=v;}
 console.log("die",d,"nodes",ticks.length,"list",nodes.length,"ms",(tot/1e6).toFixed(1),Object.entries(by).sort((a,b)=>b[1].t-a[1].t).slice(0,8).map(([k,v])=>k+" "+(v.t/1e6).toFixed(1)+"/"+v.n).join(" | "));});
