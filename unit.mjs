import fs from "fs";
// unit.mjs corpus.jsonl : contraction plus the nodes after it up to the next contraction or exchange, against bytes and the row-group chain.
const BLOCK = { f32: 1, f16: 1, q4_0: 32, q4_1: 32, q5_0: 32, q5_1: 32, q8_0: 32, q2k: 256, q3k: 256, q4k: 256, q5k: 256, q6k: 256, iq2xxs: 256, iq2xs: 256, iq3xxs: 256, iq1s: 256, iq4nl: 32, iq3s: 256, iq2s: 256, iq4xs: 256, iq1m: 256 };
const all = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse)
	.filter((r) => r.cls === "decode" && r.unit === "ticks" && /^nv[0-5]$/.test(r.device) && r.n >= 3 && !r.model.startsWith("unknown") && (!process.argv[3] || r.trace.includes(process.argv[3])) && (!process.argv[4] || r.device === process.argv[4]));
const byDie = new Map();
for (const r of all) (byDie.get(r.trace + "|" + r.device) || byDie.set(r.trace + "|" + r.device, []).get(r.trace + "|" + r.device)).push(r);
const WAVES = 16, GROUPS = 16, LANES = 32;
const chain = (rowsN, terms, unit) => {
	const rowGroups = Math.ceil(rowsN / LANES), perGroup = Math.max(1, Math.ceil(rowGroups / GROUPS));
	const teams = Math.min(perGroup, WAVES), teamSize = Math.floor(WAVES / teams), rounds = Math.ceil(perGroup / teams);
	return rounds * Math.ceil(Math.ceil(terms / unit) / teamSize);
};
const stat = (x, y) => {
	const n = x.length, mx = x.reduce((a, b) => a + b, 0) / n, my = y.reduce((a, b) => a + b, 0) / n;
	let sxy = 0, sxx = 0, syy = 0;
	for (let i = 0; i < n; i++) { sxy += (x[i] - mx) * (y[i] - my); sxx += (x[i] - mx) ** 2; syy += (y[i] - my) ** 2; }
	return { n, slope: sxy / sxx, intercept: my - sxy / sxx * mx, r2: syy ? sxy * sxy / (sxx * syy) : 0 };
};
const groups = new Map();
for (const [key, nodes] of byDie) {
	nodes.sort((a, b) => a.node - b.node);
	for (let i = 0; i < nodes.length; i++) {
		const r = nodes[i];
		if (r.op !== "Contraction" || r.share !== 1 || Object.keys(r.formats).length !== 1) continue;
		let t = r.median;
		for (let j = i + 1; j < nodes.length && nodes[j].node === nodes[j - 1].node + 1 && nodes[j].op !== "Contraction" && nodes[j].op !== "Exchange"; j++) t += nodes[j].median;
		const fmt = Object.keys(r.formats)[0];
		const [terms] = r.inp.split("x").map(Number), [outRows] = r.out.split("x").map(Number);
		const k = r.model + " " + fmt;
		const g = groups.get(k) || groups.set(k, { c: [], b: [], t: [], own: [] }).get(k);
		g.c.push(chain(outRows, terms, BLOCK[fmt] === 1 ? 32 : BLOCK[fmt])); g.b.push(r.bytes / 1e6); g.t.push(t / 1e3); g.own.push(r.median / 1e3);
	}
}
console.log("group".padEnd(36), "n  R2(unit~chain) R2(unit~bytes) R2(own~chain) R2(own~bytes) us/unit-step MB/s-equiv");
for (const [k, g] of groups) {
	if (g.t.length < (process.argv[3] ? 6 : 12)) continue;
	const a = stat(g.c, g.t), b = stat(g.b, g.t), c = stat(g.c, g.own), d = stat(g.b, g.own);
	console.log(k.padEnd(36), String(a.n).padStart(4), a.r2.toFixed(2).padStart(6), b.r2.toFixed(2).padStart(9), c.r2.toFixed(2).padStart(9), d.r2.toFixed(2).padStart(9), a.slope.toFixed(2).padStart(9), (b.slope ? (1e3 / b.slope).toFixed(0) : "-").padStart(6));
}
