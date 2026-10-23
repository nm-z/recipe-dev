import fs from "fs";
import { execSync } from "child_process";
// sparse-fetch.mjs : rebuild the Flash Next shards on this machine with only the tensors of the first N blocks, embedding and output, at their original offsets.
const NAME = /^(blk\.[0-3]\.|token_embd|output)/;
const SOURCE = "/data/archy-models/unsloth/Qwen3.8-Flash-Next-IQ1_S/Qwen3.8-Flash-Next-UD-IQ1_S-0000";
const DEST = process.argv[2];
fs.mkdirSync(DEST, { recursive: true });
function parse(path) {
	const fd = fs.openSync(path, "r");
	const buf = Buffer.alloc(64 << 20);
	fs.readSync(fd, buf, 0, buf.length, 0);
	let o = 8;
	const u32 = () => { const v = buf.readUInt32LE(o); o += 4; return v; };
	const u64 = () => { const v = Number(buf.readBigUInt64LE(o)); o += 8; return v; };
	const str = () => { const n = u64(); const s = buf.toString("utf8", o, o + n); o += n; return s; };
	const skip = (t) => {
		switch (t) {
			case 0: case 1: case 7: o += 1; break;
			case 2: case 3: o += 2; break;
			case 4: case 5: case 6: o += 4; break;
			case 8: str(); break;
			case 9: { const et = u32(), n = u64(); for (let i = 0; i < n; i++) skip(et); break; }
			case 10: case 11: case 12: o += 8; break;
		}
	};
	const nt = u64(), nkv = u64();
	let alignment = 32;
	for (let i = 0; i < nkv; i++) { const key = str(); const t = u32(); if (key === "general.alignment") { alignment = buf.readUInt32LE(o); } skip(t); }
	const tensors = [];
	for (let i = 0; i < nt; i++) {
		const name = str();
		const nd = u32();
		for (let j = 0; j < nd; j++) u64();
		u32();
		tensors.push({ name, offset: u64() });
	}
	const dataStart = Math.ceil(o / alignment) * alignment;
	return { tensors, dataStart };
}
let total = 0;
for (const shard of [1, 2, 3]) {
	const header = `/home/nate/codex/flashnext/probes/headers/flashnext-${shard}.gguf`;
	const remote = `${SOURCE}${shard}-of-00003.gguf`;
	const size = +execSync(`ssh sentry "stat -c %s ${remote}"`).toString().trim();
	const local = `${DEST}/Qwen3.8-Flash-Next-UD-IQ1_S-0000${shard}-of-00003.gguf`;
	const { tensors, dataStart } = parse(header);
	const sorted = [...tensors].sort((a, b) => a.offset - b.offset);
	const ends = new Map(sorted.map((t, i) => [t.name, (i + 1 < sorted.length ? sorted[i + 1].offset : size - dataStart)]));
	fs.closeSync(fs.openSync(local, "w"));
	fs.truncateSync(local, size);
	// The first 64 MiB (header and the first tensors) come from the local header copy.
	const first = fs.readFileSync(header);
	const fdw = fs.openSync(local, "r+");
	fs.writeSync(fdw, first, 0, Math.min(first.length, size), 0);
	fs.closeSync(fdw);
	let picked = 0, bytes = 0;
	for (const t of tensors) {
		if (!NAME.test(t.name)) continue;
		const start = dataStart + t.offset, length = ends.get(t.name) - t.offset;
		picked++; bytes += length;
		for (let at = 0; at < length; at += 1 << 30) {
			const part = Math.min(1 << 30, length - at);
			execSync(`ssh sentry "dd if=${remote} bs=4M iflag=skip_bytes,count_bytes skip=${start + at} count=${part} status=none" | dd of=${local} bs=4M oflag=seek_bytes seek=${start + at} conv=notrunc status=none`, { stdio: ["ignore", "inherit", "inherit"], shell: "/bin/bash" });
		}
	}
	total += bytes;
	console.log(`shard ${shard}: ${tensors.length} tensors, ${picked} fetched, ${(bytes / 1e9).toFixed(2)} GB, file ${(size / 1e9).toFixed(1)} GB apparent`);
}
console.log("fetched GB", (total / 1e9).toFixed(2));
