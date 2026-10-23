import fs from "fs";
// predict2.mjs corpus.jsonl : leave-one-model-out at block level, scored on per-die decode step time.
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse)
	.filter((r) => r.cls === "decode" && r.unit === "ticks" && /^nv[0-5]$/.test(r.device) && r.n >= 3 && !r.model.startsWith("unknown"));
const blocks = new Map();
for (const r of rows) {
	const k = r.model + "|" + r.trace + "|" + r.device + "|" + r.block;
	const b = blocks.get(k) || blocks.set(k, { model: r.model, trace: r.trace, device: r.device, t: 0, x: [1, 0, 0, 0, 0] }).get(k);
	b.t += r.median / 1e3;
	b.x[1] += r.bytes / 1e6;
	if (r.op === "Contraction") b.x[2]++;
	else if (r.op === "Exchange") b.x[4]++;
	else b.x[3]++;
}
const FEATURES = ["const", "MB", "contractions", "other nodes", "exchanges"];
function ridge(X, y, lambda) {
	const p = X[0].length, A = Array.from({ length: p }, () => new Array(p).fill(0)), v = new Array(p).fill(0);
	X.forEach((x, i) => { for (let a = 0; a < p; a++) { v[a] += x[a] * y[i]; for (let b = 0; b < p; b++) A[a][b] += x[a] * x[b]; } });
	for (let a = 1; a < p; a++) A[a][a] += lambda;
	const m = A.map((r, i) => [...r, v[i]]);
	for (let i = 0; i < p; i++) { let q = i; for (let r = i + 1; r < p; r++) if (Math.abs(m[r][i]) > Math.abs(m[q][i])) q = r; [m[i], m[q]] = [m[q], m[i]]; for (let r = i + 1; r < p; r++) { const f = m[r][i] / m[i][i]; for (let c = i; c <= p; c++) m[r][c] -= f * m[i][c]; } }
	const beta = new Array(p).fill(0);
	for (let i = p - 1; i >= 0; i--) { let s = m[i][p]; for (let c = i + 1; c < p; c++) s -= m[i][c] * beta[c]; beta[i] = s / m[i][i]; }
	return beta;
}
const list = [...blocks.values()];
const models = [...new Set(list.map((b) => b.model))];
const full = ridge(list.map((b) => b.x), list.map((b) => b.t), 1e-3);
console.log("all-model fit:", FEATURES.map((f, i) => f + "=" + full[i].toFixed(3)).join(" "), "(us per block, us per MB, us per node)");
console.log("held-out model".padEnd(28), "trace".padEnd(30), "die", "measured ms", "predicted ms", "error");
for (const held of models) {
	const train = list.filter((b) => b.model !== held);
	if (train.length < 20) continue;
	const beta = ridge(train.map((b) => b.x), train.map((b) => b.t), 1e-3);
	const steps = new Map();
	for (const b of list.filter((b) => b.model === held)) {
		const k = b.trace + "|" + b.device;
		const s = steps.get(k) || steps.set(k, { m: 0, p: 0, trace: b.trace, device: b.device }).get(k);
		s.m += b.t; s.p += b.x.reduce((a, v, i) => a + v * beta[i], 0);
	}
	const errors = [];
	for (const s of steps.values()) {
		const e = (s.p / s.m - 1) * 100;
		errors.push(e);
		console.log(held.padEnd(28), s.trace.split("/").pop().padEnd(30), s.device, (s.m / 1e3).toFixed(1).padStart(9), (s.p / 1e3).toFixed(1).padStart(10), e.toFixed(0).padStart(6) + "%");
	}
}
