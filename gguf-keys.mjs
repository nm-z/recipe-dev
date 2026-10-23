// Print GGUF metadata keys (and scalar values) matching a pattern.
// usage: node gguf-keys.mjs <pattern> <shard>
import fs from 'node:fs';
const [pattern, path] = process.argv.slice(2);
const match = new RegExp(pattern);
const fd = fs.openSync(path, 'r');
const header = Buffer.alloc(64 << 20);
fs.readSync(fd, header, 0, header.length, 0);
let at = 8;
const u32 = () => { const v = header.readUInt32LE(at); at += 4; return v; };
const u64 = () => { const v = Number(header.readBigUInt64LE(at)); at += 8; return v; };
const str = () => { const n = u64(); const s = header.toString('utf8', at, at + n); at += n; return s; };
const read = { 0: () => header.readUInt8(at++), 1: () => header.readInt8(at++), 2: () => { const v = header.readUInt16LE(at); at += 2; return v; }, 3: () => { const v = header.readInt16LE(at); at += 2; return v; }, 4: u32, 5: () => { const v = header.readInt32LE(at); at += 4; return v; }, 6: () => { const v = header.readFloatLE(at); at += 4; return v; }, 7: () => header.readUInt8(at++) !== 0, 8: str, 10: u64, 11: () => { const v = header.readBigInt64LE(at); at += 8; return v; }, 12: () => { const v = header.readDoubleLE(at); at += 8; return v; } };
const value = (type) => { if (type === 9) { const inner = u32(); const n = u64(); const items = []; for (let i = 0; i < n; i++) items.push(value(inner)); return `[${n} items]`; } return read[type](); };
u64(); const kvs = u64();
for (let i = 0; i < kvs; i++) { const key = str(); const v = value(u32()); if (match.test(key)) console.log(key, String(v).slice(0, 120)); }
