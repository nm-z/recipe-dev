// float64 rows of an IQ2_XXS tensor from a GGUF (ggml dequantize_row_iq2_xxs), dotted with an input row.
// usage: node iq2xxs-rows.mjs <grid.txt> <gguf shard...> -- <tensor name> <input.json> <first row> <rows>
import fs from 'node:fs';
const args = process.argv.slice(2);
const split = args.indexOf('--');
const grid = fs.readFileSync(args[0], 'utf8').split(',').filter((text) => text !== '').map(Number);
const shards = args.slice(1, split);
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
	for (let i = 0; i < kvs; i++) { const key = str(); const type = u32(); if (key === 'general.alignment') alignment = header.readUInt32LE(at); skip(type); }
	const infos = [];
	for (let i = 0; i < count; i++) { const tname = str(); const dims = u32(); const shape = []; for (let d = 0; d < dims; d++) shape.push(u64()); infos.push({ tname, shape, type: u32(), offset: u64() }); }
	const found = infos.find((info) => info.tname === name);
	if (found) { tensor = { fd, ...found, dataStart: Math.ceil(at / alignment) * alignment }; break; }
	fs.closeSync(fd);
}
if (!tensor || tensor.type !== 16) throw new Error(`${name} missing or not IQ2_XXS`);
const [columns] = tensor.shape;
const half = (bits) => { const s = bits >> 15, e = (bits >> 10) & 31, m = bits & 1023; const v = e === 0 ? m * 2 ** -24 : (1 + m / 1024) * 2 ** (e - 15); return s ? -v : v; };
const level = [8, 25, 43];
const popcount = (x) => { let c = 0; while (x) { c += x & 1; x >>= 1; } return c; };
const rowBytes = columns / 256 * 66;
const out = [];
for (let row = +firstArg; row < +firstArg + +countArg; row++) {
	const bytes = Buffer.alloc(rowBytes);
	fs.readSync(tensor.fd, bytes, 0, rowBytes, tensor.dataStart + tensor.offset + row * rowBytes);
	let sum = 0, k = 0;
	for (let b = 0; b < columns / 256; b++) {
		const d = half(bytes.readUInt16LE(b * 66));
		for (let ib = 0; ib < 8; ib++) {
			const base = b * 66 + 2 + ib * 8;
			const high = bytes.readUInt32LE(base + 4);
			const db = d * (0.5 + (high >>> 28)) * 0.25;
			for (let l = 0; l < 4; l++) {
				const point = grid[bytes[base + l]];
				const seven = (high >>> (7 * l)) & 127;
				const signs = seven | ((popcount(seven) & 1) << 7);
				for (let j = 0; j < 8; j++) sum += db * level[(point >> (2 * j)) & 3] * (signs & (1 << j) ? -1 : 1) * input[k++];
			}
		}
	}
	out.push(sum);
}
console.log(JSON.stringify(out.map((v) => +v.toFixed(5))));
