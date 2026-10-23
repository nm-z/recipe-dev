// List GGUF tensor names, ggml types, shapes and offsets matching a pattern.
// usage: node gguf-types.mjs <pattern> <shard...>
import fs from 'node:fs';
const [pattern, ...shards] = process.argv.slice(2);
const match = new RegExp(pattern);
for (const path of shards) {
	const fd = fs.openSync(path, 'r');
	const header = Buffer.alloc(64 << 20);
	fs.readSync(fd, header, 0, header.length, 0);
	let at = 8;
	const u32 = () => { const v = header.readUInt32LE(at); at += 4; return v; };
	const u64 = () => { const v = Number(header.readBigUInt64LE(at)); at += 8; return v; };
	const str = () => { const n = u64(); const s = header.toString('utf8', at, at + n); at += n; return s; };
	const sizes = { 0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8 };
	const skip = (type) => { if (type === 8) str(); else if (type === 9) { const inner = u32(); const n = u64(); for (let i = 0; i < n; i++) skip(inner); } else at += sizes[type]; };
	const count = u64(), kvs = u64();
	for (let i = 0; i < kvs; i++) { str(); skip(u32()); }
	for (let i = 0; i < count; i++) {
		const name = str(); const dims = u32(); const shape = []; for (let d = 0; d < dims; d++) shape.push(u64());
		const type = u32(); const offset = u64();
		if (match.test(name)) console.log(path.split('/').pop(), name, type, JSON.stringify(shape), offset);
	}
}
