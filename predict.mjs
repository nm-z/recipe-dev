import fs from "fs";
// predict.mjs corpus.jsonl : leave-one-model-out node-time model, scored on per-die decode step time.
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse)
	.filter((r) => r.cls === "decode" && r.unit === "ticks" && !r.model.startsWith("unknown") && /^nv[0-5]$/.test(r.device) && r.n >= 3);
const med = (a) => { const s = [...a].sort((x, y) => x - y); return s.length ? s[s.length >> 1] : 0; };
const fmtOf = (r) => Object.keys(r.formats).sort().join("+") || "-";
const elems = (r) => { const [c, l] = r.out.split("x").map(Number); return c * (r.span || 1); };
const classOf = (r) => r.op === "Contraction" ? "Contraction " + fmtOf(r) : r.op;
// A trace/die is one measured step total; keep complete traces only (the die's node list is whole).
const dies = new Map();
for (const r of rows) {
	const k = r.trace + "|" + r.device;
	(dies.get(k) || dies.set(k, { trace: r.trace, model: r.model, device: r.device, nodes: [] }).get(k)).nodes.push(r);
}
const models = [...new Set(rows.map((r) => r.model))];
function fit(train) {
	// Contraction: t = F + bytes / BW per format; others: t = per-op median of t per element band.
	const floor = med(train.filter((r) => r.op !== "Contraction").map((r) => r.median));
	const by = new Map();
	for (const r of train) {
		const c = classOf(r);
		(by.get(c) || by.set(c, []).get(c)).push(r);
	}
	const model = new Map();
	for (const [c, list] of by) {
		if (c.startsWith("Contraction") && list.some((r) => r.bytes > 0)) {
			const rates = list.filter((r) => r.bytes > 0 && r.median > floor).map((r) => r.bytes / (r.median - floor));
			model.set(c, { kind: "bw", floor, rate: med(rates) });
		} else model.set(c, { kind: "const", value: med(list.map((r) => r.median)) });
	}
	return { floor, model, all: med(train.map((r) => r.median)) };
}
function predict(m, r) {
	const c = classOf(r);
	const p = m.model.get(c);
	if (!p) return m.model.get(r.op)?.value ?? m.all;
	return p.kind === "bw" ? p.floor + (p.rate ? r.bytes / p.rate : 0) : p.value;
}
console.log("model".padEnd(28), "die trace".padEnd(34), "measured ms", "predicted ms", "error");
for (const held of models) {
	const train = rows.filter((r) => r.model !== held);
	if (!train.length) continue;
	const m = fit(train);
	for (const d of dies.values()) {
		if (d.model !== held || d.nodes.length < 100) continue;
		const measured = d.nodes.reduce((s, r) => s + r.median, 0);
		const predicted = d.nodes.reduce((s, r) => s + predict(m, r), 0);
		console.log(held.padEnd(28), (d.device + " " + d.trace).padEnd(34), (measured / 1e6).toFixed(1).padStart(9), (predicted / 1e6).toFixed(1).padStart(10), ((predicted / measured - 1) * 100).toFixed(0).padStart(6) + "%");
	}
}
