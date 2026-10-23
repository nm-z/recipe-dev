// Sum GGUF tensor bytes by type and by name class across the shards given on the command line.
import fs from 'node:fs';
const blocks = { 0: [4, 1], 1: [2, 1], 2: [18, 32], 3: [20, 32], 6: [22, 32], 7: [24, 32], 8: [34, 32], 9: [36, 32], 10: [84, 256], 11: [110, 256], 12: [144, 256], 13: [176, 256], 14: [210, 256], 15: [292, 256], 16: [66, 256], 17: [74, 256], 18: [98, 256], 19: [50, 256], 20: [18, 32], 21: [110, 256], 22: [82, 256], 23: [136, 256], 24: [1, 1], 25: [2, 1], 26: [4, 1], 27: [8, 1], 28: [8, 1], 29: [56, 256], 30: [2, 1] };
const names = { 0: 'F32', 1: 'F16', 8: 'Q8_0', 10: 'Q2_K', 11: 'Q3_K', 12: 'Q4_K', 13: 'Q5_K', 14: 'Q6_K', 16: 'IQ2_XXS', 17: 'IQ2_XS', 18: 'IQ3_XXS', 19: 'IQ1_S', 20: 'IQ4_NL', 21: 'IQ3_S', 22: 'IQ2_S', 23: 'IQ4_XS', 29: 'IQ1_M', 30: 'BF16' };
const tensors = [];
for (const path of process.argv.slice(2)) {
	const fd = fs.openSync(path, 'r');
	const buffer = Buffer.alloc(64 << 20);
	fs.readSync(fd, buffer, 0, buffer.length, 0);
	let at = 8;
	const u32 = () => { const v = buffer.readUInt32LE(at); at += 4; return v; };
	const u64 = () => { const v = Number(buffer.readBigUInt64LE(at)); at += 8; return v; };
	const str = () => { const n = u64(); const s = buffer.toString('utf8', at, at + n); at += n; return s; };
	const sizes = { 0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8 };
	const skip = type => { if (type === 8) str(); else if (type === 9) { const inner = u32(); const n = u64(); for (let i = 0; i < n; i++) skip(inner); } else at += sizes[type]; };
	const count = u64(), kvs = u64();
	for (let i = 0; i < kvs; i++) { str(); skip(u32()); }
	for (let i = 0; i < count; i++) {
		const name = str(); const dims = u32(); let elements = 1; for (let d = 0; d < dims; d++) elements *= u64();
		const type = u32(); u64();
		const [bytes, per] = blocks[type];
		tensors.push({ name, type, bytes: elements / per * bytes, elements });
	}
}
const group = key => { const out = {}; for (const t of tensors) { const k = key(t); out[k] = (out[k] ?? 0) + t.bytes; } return Object.entries(out).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${(v / 2 ** 30).toFixed(3).padStart(9)} GiB  ${k}`).join('\n'); };
const kind = t => t.name.replace(/^blk\.\d+\./, 'blk.N.') + ' ' + (names[t.type] ?? t.type);
console.log(group(t => names[t.type] ?? String(t.type)));
console.log('');
console.log(group(kind));
