import fs from "fs";const fd=fs.openSync(process.argv[2],"r");const buf=Buffer.alloc(64<<20);fs.readSync(fd,buf,0,buf.length,0);let o=0;
const u32=()=>{const v=buf.readUInt32LE(o);o+=4;return v},u64=()=>{const v=Number(buf.readBigUInt64LE(o));o+=8;return v},str=()=>{const n=u64();const s=buf.toString("utf8",o,o+n);o+=n;return s};
const skip=(t)=>{switch(t){case 0:case 1:case 7:o+=1;break;case 2:case 3:o+=2;break;case 4:case 5:case 6:o+=4;break;case 8:str();break;case 9:{const et=u32(),n=u64();for(let i=0;i<n;i++)skip(et);break}case 10:case 11:case 12:o+=8;break}};
o=8;const nt=u64(),nkv=u64();for(let i=0;i<nkv;i++){str();skip(u32());}
const T={0:"f32",1:"f16",8:"q8_0",6:"q5_0",7:"q5_1",2:"q4_0",12:"q4k",13:"q5k",14:"q6k",10:"q2k",11:"q3k",16:"iq2xxs",17:"iq2xs",18:"iq3xxs",19:"iq1s",20:"iq4nl",21:"iq3s",22:"iq2s",23:"iq4xs",29:"iq1m",30:"bf16"};
const agg={};for(let i=0;i<nt;i++){const name=str();const nd=u32();const dims=[];for(let j=0;j<nd;j++)dims.push(u64());const ty=u32();u64();const k=name.replace(/blk\.\d+\./,"blk.N.")+" "+(T[ty]||ty)+" "+dims.join("x");agg[k]=(agg[k]||0)+1;}
for(const[k,v] of Object.entries(agg).sort())if(k.startsWith("blk"))console.log(v,k);
