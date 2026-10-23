// Print one array key of a GGUF header.
import fs from 'node:fs';
const [path, want] = process.argv.slice(2);
const fd = fs.openSync(path, 'r'); const buffer = Buffer.alloc(64 << 20); fs.readSync(fd, buffer, 0, buffer.length, 0);
let at = 16; const u32 = () => { const v = buffer.readUInt32LE(at); at += 4; return v; }; const u64 = () => { const v = Number(buffer.readBigUInt64LE(at)); at += 8; return v; };
const str = () => { const n = u64(); const s = buffer.toString('utf8', at, at + n); at += n; return s; };
const sizes = { 0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8 };
const read = type => { if (type === 8) return str(); if (type === 9) { const inner = u32(); const n = u64(); return Array.from({ length: n }, () => read(inner)); } const v = type === 4 ? buffer.readUInt32LE(at) : type === 5 ? buffer.readInt32LE(at) : type === 10 ? Number(buffer.readBigUInt64LE(at)) : type === 6 ? buffer.readFloatLE(at) : buffer[at]; at += sizes[type]; return v; };
const kvs = Number(buffer.readBigUInt64LE(16)); at = 24;
for (let i = 0; i < kvs; i++) { const key = str(); const value = read(u32()); if (key === want) { console.log(key, JSON.stringify(value)); break; } }
