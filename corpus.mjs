import fs from "fs";
// corpus.mjs TRACE... > rows.jsonl : per-node measured times from RECIPE_TRACE logs, joined to GGUF tensor types.
const BLOCKS = { f32: [1, 4], f16: [1, 2], bf16: [1, 2], q4_0: [32, 18], q4_1: [32, 20], q5_0: [32, 22], q5_1: [32, 24], q8_0: [32, 34], q2k: [256, 84], q3k: [256, 110], q4k: [256, 144], q5k: [256, 176], q6k: [256, 210], iq2xxs: [256, 66], iq2xs: [256, 74], iq3xxs: [256, 98], iq1s: [256, 50], iq4nl: [32, 18], iq3s: [256, 110], iq2s: [256, 82], iq4xs: [256, 136], iq1m: [256, 56] };
const TYPES = { 0: "f32", 1: "f16", 2: "q4_0", 3: "q4_1", 6: "q5_0", 7: "q5_1", 8: "q8_0", 10: "q2k", 11: "q3k", 12: "q4k", 13: "q5k", 14: "q6k", 16: "iq2xxs", 17: "iq2xs", 18: "iq3xxs", 19: "iq1s", 20: "iq4nl", 21: "iq3s", 22: "iq2s", 23: "iq4xs", 29: "iq1m", 30: "bf16" };
function header(path) {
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
	o = 8;
	const nt = u64(), nkv = u64();
	for (let i = 0; i < nkv; i++) { str(); skip(u32()); }
	const tensors = new Map();
	for (let i = 0; i < nt; i++) {
		const name = str();
		const nd = u32();
		let elements = 1;
		for (let j = 0; j < nd; j++) elements *= u64();
		const type = TYPES[u32()] || "?";
		u64();
		const [block, bytes] = BLOCKS[type] || [1, 4];
		tensors.set(name, { type, elements, bytes: Math.ceil(elements / block) * bytes });
	}
	return tensors;
}
const MODELS = JSON.parse(fs.readFileSync(process.env.MODELS, "utf8"));
const median = (a) => { const s = [...a].sort((x, y) => x - y); return s[s.length >> 1]; };
for (const trace of process.argv.slice(2)) {
	const lines = fs.readFileSync(trace, "utf8").split("\n");
	const bind = [], nodes = [];
	let embed = "", unit = "", devices = [];
	for (const l of lines) {
		let m;
		if (l.startsWith("bind block ")) {
			m = l.match(/^bind block (\d+) (\S+), node (\d+) (\S+), input (\S+), output (\S+), offset=(\d+) count=(\d+), source=(-?\d+) (.*)$/);
			if (m) {
				const rest = m[10];
				let names = [];
				const one = rest.match(/^tensor (\S+) /);
				if (one) names = [one[1]];
				else { const many = rest.match(/^\d+ views of (.*)$/); if (many) names = many[1].split(", "); }
				bind.push({ block: +m[1], op: m[4], count: +m[8], names });
				if (!embed && names[0] === "token_embd.weight") embed = rest.match(/\[([^\]]*)\]/)[1].replace(/, /g, "x");
			}
		} else if (l.startsWith("precision node ")) {
			m = l.match(/^precision node (\d+) block (\d+) (\S+), node \d+ (\S+), input (\S+), output (\S+),(.*)/);
			if (m && nodes.length === +m[1]) nodes.push({ block: +m[2], kind: m[3], op: m[4], inp: m[5], out: m[6], count: +((m[7].match(/count=(\d+)/) || [])[1] || 0) });
		} else if (l.startsWith("native tape device=")) {
			const d = l.match(/device=(\S+)/)[1];
			devices.push(d);
		}
	}
	const gguf = MODELS[embed] ? (MODELS[embed].paths || [MODELS[embed].path]).reduce((all, p) => { for (const [k, v] of header(p)) all.set(k, v); return all; }, new Map()) : null;
	const model = MODELS[embed]?.name || "unknown:" + embed;
	// Local node -> global bind entry by block, op and order within the block.
	const seen = new Map();
	const byKey = new Map();
	for (const b of bind) { const k = b.block + "/" + b.op; (byKey.get(k) || byKey.set(k, []).get(k)).push(b); }
	const meta = nodes.map((n) => {
		const k = n.block + "/" + n.op;
		const order = seen.get(k) || 0;
		seen.set(k, order + 1);
		const candidates = byKey.get(k) || [];
		const b = candidates[order % Math.max(candidates.length, 1)];
		let bytes = 0, formats = {};
		if (b && gguf) for (const name of b.names) { const t = gguf.get(name); if (t) { bytes += t.bytes; formats[t.type] = (formats[t.type] || 0) + t.bytes; } }
		const share = b && b.count ? Math.min(1, n.count / b.count) : 1;
		return { bytes: Math.round(bytes * (n.op === "Contraction" ? share : 1)), formats, share };
	});
	// Clock lines: per window, one line per die in order; each line omits its die's last node.
	const perWindow = new Map();
	for (const l of lines) {
		if (!l.startsWith("clocks window ")) continue;
		const m = l.match(/^clocks window (\d+)\.\.(\d+) (\S+) (.*)$/);
		if (!m) continue;
		unit = m[3];
		const key = m[1] + ".." + m[2];
		const w = perWindow.get(key) || { count: 0, off: 0 };
		perWindow.set(key, w);
		const die = w.count++;
		const ticks = [...m[4].matchAll(/n(\d+):(-?\d+)/g)].map((x) => [+x[1], +x[2]]);
		const rows = ticks.map(([i, v]) => ({ die, node: w.off + i, v }));
		w.off += ticks.length + 1;
		w.rows = (w.rows || []).concat(rows);
		w.span = +m[2] - +m[1];
	}
	const groups = new Map();
	for (const [key, w] of perWindow) for (const r of w.rows || []) {
		const cls = w.span === 1 ? "decode" : "prefill" + w.span;
		const gk = r.die + "|" + cls + "|" + r.node;
		const g = groups.get(gk) || groups.set(gk, { die: r.die, cls, node: r.node, span: w.span, v: [] }).get(gk);
		g.v.push(r.v);
	}
	for (const g of groups.values()) {
		const n = nodes[g.node];
		if (!n) continue;
		const m = meta[g.node];
		console.log(JSON.stringify({ trace: trace.replace(/^.*\/codex\//, ""), model, device: devices[g.die] || "?", unit, cls: g.cls, span: g.span, node: g.node, block: n.block, kind: n.kind, op: n.op, inp: n.inp, out: n.out, params: n.count, bytes: m.bytes, formats: m.formats, share: +m.share.toFixed(4), n: g.v.length, median: median(g.v), min: Math.min(...g.v), max: Math.max(...g.v) }));
	}
}
