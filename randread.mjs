// Random 4 KB reads from a file: serial latency and 16 at a time.
import fs from 'node:fs';
const path = process.argv[2];
const size = fs.statSync(path).size;
const fd = fs.openSync(path, 'r');
const buffer = Buffer.alloc(4096);
const offset = () => Math.floor(Math.random() * (size / 4096 - 1)) * 4096;
let start = process.hrtime.bigint();
for (let i = 0; i < 64; i++) fs.readSync(fd, buffer, 0, 4096, offset());
console.log('serial us per read', Number(process.hrtime.bigint() - start) / 64e3);
start = process.hrtime.bigint();
for (let round = 0; round < 4; round++) await Promise.all(Array.from({ length: 16 }, () => fs.promises.readFile ? new Promise((done) => fs.read(fd, Buffer.alloc(4096), 0, 4096, offset(), done)) : null));
console.log('16 parallel us per round', Number(process.hrtime.bigint() - start) / 4e3);
