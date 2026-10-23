import fs from "fs";
// structure.mjs corpus.jsonl : does the row-group / team work count explain contraction time on whole (unsplit) nodes?
const BLOCK = { f32: 1, f16: 1, q4_0: 32, q4_1: 32, q5_0: 32, q5_1: 32, q8_0: 32, q2k: 256, q3k: 256, q4k: 256, q5k: 256, q6k: 256, iq2xxs: 256, iq2xs: 256, iq3xxs: 256, iq1s: 256, iq4nl: 32, iq3s: 256, iq2s: 256, iq4xs: 256, iq1m: 256 };
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse)
	.filter((r) => r.cls === "decode" && r.unit === "ticks" && r.op === "Contraction" && /^nv[0-5]$/.test(r.device) && r.n >= 3 && r.share === 1 && !r.model.startsWith("unknown") && Object.keys(r.formats).length === 1);
const WAVES = 16, GROUPS = 16, LANES = 32;
function chain(rowsN, terms, unit) {
	const rowGroups = Math.ceil(rowsN / LANES);
	const perGroup = Math.max(1, Math.ceil(rowGroups / GROUPS));
	const teams = Math.min(perGroup, WAVES);
	const teamSize = Math.floor(WAVES / teams);
	const rounds = Math.ceil(perGroup / teams);
	const units = Math.ceil(terms / unit);
	return { chain: rounds * Math.ceil(units / teamSize), rounds, teamSize, units };
}
const stat = (x, y) => {
	const n = x.length, mx = x.reduce((a, b) => a + b, 0) / n, my = y.reduce((a, b) => a + b, 0) / n;
	let sxy = 0, sxx = 0, syy = 0;
	for (let i = 0; i < n; i++) { sxy += (x[i] - mx) * (y[i] - my); sxx += (x[i] - mx) ** 2; syy += (y[i] - my) ** 2; }
	const b = sxy / sxx;
	return { n, slope: b, intercept: my - b * mx, r2: sxy * sxy / (sxx * syy) };
};
const groups = new Map();
for (const r of rows) {
	const fmt = Object.keys(r.formats)[0];
	const [terms, ] = r.inp.split("x").map(Number);
	const [outRows] = r.out.split("x").map(Number);
	const c = chain(outRows, terms, BLOCK[fmt] === 1 ? 32 : BLOCK[fmt]);
	const k = r.model + " " + fmt;
	(groups.get(k) || groups.set(k, { w: [], t: [], bytes: [] }).get(k));
	const g = groups.get(k);
	g.w.push(c.chain); g.t.push(r.median / 1e3); g.bytes.push(r.bytes / 1e6);
}
console.log("group".padEnd(38), "n", "chain->us: slope(us/unit)", "intercept us", "R2 chain", "R2 bytes");
for (const [k, g] of groups) {
	if (g.w.length < 8) continue;
	const a = stat(g.w, g.t), b = stat(g.bytes, g.t);
	console.log(k.padEnd(38), String(a.n).padStart(3), a.slope.toFixed(3).padStart(8), a.intercept.toFixed(1).padStart(8), a.r2.toFixed(2).padStart(6), b.r2.toFixed(2).padStart(6));
}
