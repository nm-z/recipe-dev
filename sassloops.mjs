import fs from "fs";const [file,fname]=process.argv.slice(2);const t=fs.readFileSync(file,"utf8").split("\n");
let s=t.findIndex(l=>l.includes("Function : "+fname));let e=t.findIndex((l,i)=>i>s&&l.includes("Function : "));if(e<0)e=t.length;const f=t.slice(s,e);
const ins=[];for(const l of f){const m=l.match(/\/\*([0-9a-f]{4,})\*\/\s+(.*?)\s*;/);if(m)ins.push({addr:parseInt(m[1],16),text:m[2].trim()});}
const loops=[];for(const x of ins){const b=x.text.match(/BRA\s+(?:CC\.\w+,\s*)?0x([0-9a-f]+)/);if(b){const to=parseInt(b[1],16);if(to<=x.addr)loops.push([to,x.addr]);}}
console.log(fname,"instructions",ins.length,"backward branches",loops.length);
for(const[a,b] of loops){const body=ins.filter(x=>x.addr>=a&&x.addr<=b);const ops={};for(const x of body){const op=x.text.replace(/^@!?P\d\s+/,"").split(/[\s.]/)[0];ops[op]=(ops[op]||0)+1;}if(!ops.FFMA&&!ops.FADD)continue;const top=Object.entries(ops).sort((x,y)=>y[1]-x[1]).slice(0,16).map(([k,v])=>k+":"+v).join(" ");console.log("loop",a.toString(16),"-",b.toString(16),"len",body.length,top);}
