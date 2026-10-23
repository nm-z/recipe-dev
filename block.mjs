import fs from "fs";
// block.mjs corpus.jsonl [trace] [device] : per-block (layer) decode time against the block's weight bytes.
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse)
	.filter((r) => r.cls === "decode" && r.unit === "ticks" && /^nv[0-5]$/.test(r.device) && r.n >= 3 && !r.model.startsWith("unknown") && (!process.argv[3] || r.trace.includes(process.argv[3])) && (!process.argv[4] || r.device === process.argv[4]));
const blocks = new Map();
for (const r of rows) {
	const k = r.model + "|" + r.trace + "|" + r.device + "|" + r.block;
	const b = blocks.get(k) || blocks.set(k, { model: r.model, trace: r.trace, device: r.device, nodes: 0, bytes: 0, t: 0, contractions: 0 }).get(k);
	b.nodes++; b.bytes += r.bytes; b.t += r.median; if (r.op === "Contraction") b.contractions++;
}
const stat = (x, y) => {
	const n = x.length, mx = x.reduce((a, b) => a + b, 0) / n, my = y.reduce((a, b) => a + b, 0) / n;
	let sxy = 0, sxx = 0, syy = 0;
	for (let i = 0; i < n; i++) { sxy += (x[i] - mx) * (y[i] - my); sxx += (x[i] - mx) ** 2; syy += (y[i] - my) ** 2; }
	return { n, slope: sxy / sxx, intercept: my - sxy / sxx * mx, r2: syy ? sxy * sxy / (sxx * syy) : 0 };
};
const groups = new Map();
for (const b of blocks.values()) (groups.get(b.model + " " + b.trace.split("/").pop() + " " + b.device) || groups.set(b.model + " " + b.trace.split("/").pop() + " " + b.device, []).get(b.model + " " + b.trace.split("/").pop() + " " + b.device)).push(b);
console.log("model trace die".padEnd(60), "blocks  R2(block~bytes) GB/s-equiv intercept-us  R2(block~bytes+nodes)");
for (const [k, list] of groups) {
	if (list.length < 8) continue;
	const s = stat(list.map((b) => b.bytes / 1e6), list.map((b) => b.t / 1e3));
	// two-variable least squares: t = a + b*MB + c*nodes
	const X = list.map((b) => [1, b.bytes / 1e6, b.nodes]), y = list.map((b) => b.t / 1e3);
	const A = [[0, 0, 0], [0, 0, 0], [0, 0, 0]], v = [0, 0, 0];
	X.forEach((x, i) => { for (let p = 0; p < 3; p++) { v[p] += x[p] * y[i]; for (let q = 0; q < 3; q++) A[p][q] += x[p] * x[q]; } });
	const solve = (M, b) => { const n = 3, m = M.map((r, i) => [...r, b[i]]); for (let i = 0; i < n; i++) { let p = i; for (let r = i + 1; r < n; r++) if (Math.abs(m[r][i]) > Math.abs(m[p][i])) p = r; [m[i], m[p]] = [m[p], m[i]]; for (let r = i + 1; r < n; r++) { const f = m[r][i] / m[i][i]; for (let c = i; c <= n; c++) m[r][c] -= f * m[i][c]; } } const x = [0, 0, 0]; for (let i = n - 1; i >= 0; i--) { let s = m[i][n]; for (let c = i + 1; c < n; c++) s -= m[i][c] * x[c]; x[i] = s / m[i][i]; } return x; };
	const beta = solve(A, v);
	const my = y.reduce((a, b) => a + b, 0) / y.length;
	let ss = 0, sr = 0;
	X.forEach((x, i) => { const p = x[0] * beta[0] + x[1] * beta[1] + x[2] * beta[2]; ss += (y[i] - my) ** 2; sr += (y[i] - p) ** 2; });
	console.log(k.padEnd(60), String(s.n).padStart(5), s.r2.toFixed(2).padStart(10), (1e3 / s.slope).toFixed(1).padStart(10), s.intercept.toFixed(0).padStart(10), (1 - sr / ss).toFixed(2).padStart(14));
}
