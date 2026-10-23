import fs from 'node:fs';
const root=process.argv[2];
const text=fs.readFileSync(root+'/trace.log','utf8');
const names=['post','gather','release','peer_wait','acquire','readback'];
const grouped=new Map(),dies=new Map();
for(const line of text.split('\n')) {
	const m=line.match(/^exchange_phases node=(\S+) window=(\d+)\.\.(\d+) op=(\d+) exchange=(\d+) block=(\d+) region=(\d+) kind=(\w+) ns=(\[.*\])$/);
	if(!m || +m[2]<40 || +m[3]!==+m[2]+1) continue;
	const clocks=m[9].match(/\d+/g).map(BigInt);
	const key=[m[1],m[4],m[5]].join('/');
	const row=grouped.get(key)??{node:m[1],op:+m[4],exchange:+m[5],block:+m[6],region:+m[7],kind:m[8],count:0,...Object.fromEntries(names.map(n=>[n,0]))};
	const die=dies.get(m[1])??{node:m[1],windows:new Set(),count:0,...Object.fromEntries(names.map(n=>[n,0]))};
	for(let i=0;i<names.length;i++) {const delta=Number(clocks[i+1]-clocks[i])/1000;row[names[i]]+=delta;die[names[i]]+=delta;}
	row.count++;die.count++;die.windows.add(+m[2]);
	grouped.set(key,row);dies.set(m[1],die);
}
const regions=[...grouped.values()].map(r=>({...r,...Object.fromEntries(names.map(n=>[n+'_us',r[n]/r.count])),total_us:names.reduce((a,n)=>a+r[n],0)/r.count})).map(r=>Object.fromEntries(Object.entries(r).filter(([k])=>!names.includes(k))));
const sums=[...dies.values()].map(d=>({node:d.node,decode_steps:d.windows.size,exchange_count:d.count,...Object.fromEntries(names.map(n=>[n+'_ms',d[n]/d.windows.size/1000])),total_ms:names.reduce((a,n)=>a+d[n],0)/d.windows.size/1000}));
const kernels=new Map();
for(const line of text.split('\n').filter(l=>l.startsWith('kernel {'))) {
	const k=JSON.parse(line.slice(7));if(k.begin<40 || k.end!==k.begin+1)continue;
	const r=kernels.get(k.node)??{node:k.node,count:0,seconds:0};r.count++;r.seconds+=k.device_seconds;kernels.set(k.node,r);
}
const kernel_sums=[...kernels.values()].map(r=>({node:r.node,steps:r.count,mean_step_ms:r.seconds/r.count*1000}));
fs.writeFileSync(root+'/phases.json',JSON.stringify({regions,sums,kernel_sums},null,'\t')+'\n');
const fields=['node','block','region','kind','exchange','count',...names.map(n=>n+'_us'),'total_us'];
const fmt=(v)=>typeof v==='number'?Number.isInteger(v)?String(v):v.toFixed(3):'`'+v+'`';
const table=(columns,rows)=>'| '+columns.map(c=>'`'+c+'`').join(' | ')+' |\n| '+columns.map(()=> '---').join(' | ')+' |\n'+rows.map(r=>'| '+columns.map(c=>fmt(r[c])).join(' | ')+' |').join('\n')+'\n';
fs.writeFileSync(root+'/regions.md',table(fields,regions));
fs.writeFileSync(root+'/sums.md',table(['node','decode_steps','exchange_count',...names.map(n=>n+'_ms'),'total_ms'],sums));
fs.writeFileSync(root+'/kernel.md',table(['node','steps','mean_step_ms'],kernel_sums));
process.stdout.write(JSON.stringify({regions:regions.length,sums,kernel_sums})+'\n');
