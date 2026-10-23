import fs from "fs";const t=fs.readFileSync(process.argv[2],"utf8").split("\n");
let nodes=[];for(const l of t){const m=l.match(/^precision node (\d+) block (\d+) (\S+), node (\d+) (\S+), input (\S+), output (\S+),.*format (\S+)/);if(m&&nodes.length===+m[1])nodes.push({op:m[5],inp:m[6],out:m[7],fmt:m[8]});}
const ls=t.filter(l=>l.startsWith("clocks window "+process.argv[3]+" "));
ls.forEach((l,d)=>{const ticks=[...l.matchAll(/n(\d+):(\d+)/g)].map(m=>[+m[1],+m[2]]);if(!ticks.length){console.log("die",d,"empty",l.slice(0,120));return;}
 const v=ticks.map(x=>x[1]).sort((a,b)=>a-b);const q=p=>(v[Math.floor(p*(v.length-1))]/1e3).toFixed(1);
 console.log("die",d,"n",v.length,"range",ticks[0][0]+".."+ticks[ticks.length-1][0],"min",q(0),"p10",q(.1),"p50",q(.5),"p90",q(.9),"max",q(1),"us");
 const ew=ticks.filter(([i])=>nodes[i].op==="Elementwise").slice(0,6).map(([i,x])=>nodes[i].inp+"->"+nodes[i].out+":"+(x/1e3).toFixed(1));console.log("  ew",ew.join(" "));});
