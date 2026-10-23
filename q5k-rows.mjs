// float64 rows of a Q5_K tensor from a GGUF, dotted with an input row.
// usage: node q5k-rows.mjs <gguf shard...> -- <tensor name> <input.json> <first row> <rows>
import fs from 'node:fs';
const args = process.argv.slice(2);
const split = args.indexOf('--');
const shards = args.slice(0, split);
const [name, inputPath, firstArg, countArg] = args.slice(split + 1);
const input = JSON.parse(fs.readFileSync(inputPath, 'utf8'));
let tensor = null;
for (const path of shards) {
	const fd = fs.openSync(path, 'r');
	const header = Buffer.alloc(64 << 20);
	fs.readSync(fd, header, 0, header.length, 0);
	let at = 8;
	const u32 = () => { const v = header.readUInt32LE(at); at += 4; return v; };
	const u64 = () => { const v = Number(header.readBigUInt64LE(at)); at += 8; return v; };
	const str = () => { const n = u64(); const s = header.toString('utf8', at, at + n); at += n; return s; };
	const sizes = { 0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8 };
	let alignment = 32;
	const skip = (type) => { if (type === 8) str(); else if (type === 9) { const inner = u32(); const n = u64(); for (let i = 0; i < n; i++) skip(inner); } else at += sizes[type]; };
	const count = u64(), kvs = u64();
	for (let i = 0; i < kvs; i++) {
		const key = str(); const type = u32();
		if (key === 'general.alignment') { alignment = header.readUInt32LE(at); }
		skip(type);
	}
	const infos = [];
	for (let i = 0; i < count; i++) {
		const tname = str(); const dims = u32(); const shape = []; for (let d = 0; d < dims; d++) shape.push(u64());
		const type = u32(); const offset = u64();
		infos.push({ tname, shape, type, offset });
	}
	const dataStart = Math.ceil(at / alignment) * alignment;
	const found = infos.find((info) => info.tname === name);
	if (found) { tensor = { fd, ...found, dataStart }; break; }
	fs.closeSync(fd);
}
if (!tensor) throw new Error(`tensor ${name} not found`);
if (tensor.type !== 13) throw new Error(`tensor type ${tensor.type} is not Q5_K`);
const [columns] = tensor.shape;
const half = (bits) => { const s = bits >> 15, e = (bits >> 10) & 31, m = bits & 1023; const v = e === 0 ? m * 2 ** -24 : e === 31 ? NaN : (1 + m / 1024) * 2 ** (e - 15); return s ? -v : v; };
const scaleMin = (j, q) => j < 4 ? [q[j] & 63, q[j + 4] & 63] : [(q[j + 4] & 0xf) | ((q[j - 4] >> 6) << 4), (q[j + 4] >> 4) | ((q[j] >> 6) << 4)];
const rowBytes = columns / 256 * 176;
const first = Number(firstArg), count = Number(countArg);
const out = [];
for (let row = first; row < first + count; row++) {
	const bytes = Buffer.alloc(rowBytes);
	fs.readSync(tensor.fd, bytes, 0, rowBytes, tensor.dataStart + tensor.offset + row * rowBytes);
	let sum = 0;
	for (let b = 0; b < columns / 256; b++) {
		const blk = bytes.subarray(b * 176, (b + 1) * 176);
		const d = half(blk.readUInt16LE(0)), dmin = half(blk.readUInt16LE(2));
		const scales = blk.subarray(4, 16), qh = blk.subarray(16, 48), qs = blk.subarray(48, 176);
		let is = 0, u1 = 1, u2 = 2, ql = 0, k = b * 256;
		for (let j = 0; j < 256; j += 64) {
			const [sc1, m1] = scaleMin(is, scales), [sc2, m2] = scaleMin(is + 1, scales);
			for (let l = 0; l < 32; l++) sum += (d * sc1 * ((qs[ql + l] & 0xf) + (qh[l] & u1 ? 16 : 0)) - dmin * m1) * input[k++];
			for (let l = 0; l < 32; l++) sum += (d * sc2 * ((qs[ql + l] >> 4) + (qh[l] & u2 ? 16 : 0)) - dmin * m2) * input[k++];
			ql += 32; is += 2; u1 <<= 2; u2 <<= 2;
		}
	}
	out.push(sum);
}
console.log(JSON.stringify(out));
