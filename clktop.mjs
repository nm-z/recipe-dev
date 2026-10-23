import fs from "fs";const t=fs.readFileSync("clk.trace","utf8").split("\n");
const nodes=[];for(const l of t){const m=l.match(/^precision node (\d+) block (\d+) (\S+), node \d+ (\S+), input (\S+), output (\S+),/);if(m&&nodes.length===+m[1])nodes.push({i:+m[1],b:m[2],kind:m[3],op:m[4],inp:m[5],out:m[6]});}
const l=t.filter(l=>l.startsWith("clocks window 41..42"))[0];
const ticks=new Map([...l.matchAll(/n(\d+):(\d+)/g)].map(m=>[+m[1],+m[2]]));
const rows=nodes.slice(0,60).map(n=>`${String(n.i).padStart(4)} ${n.kind.padEnd(10)} ${n.op.padEnd(12)} ${n.inp.padEnd(12)} -> ${n.out.padEnd(12)} ${((ticks.get(n.i)||0)/1e3).toFixed(1)} us`);console.log(rows.join("\n"));
