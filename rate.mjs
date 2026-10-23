import fs from "fs";
// rate.mjs corpus.jsonl trace-list.txt : weights held by each die (native tape line) against its measured decode step.
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse)
	.filter((r) => r.cls === "decode" && r.unit === "ticks" && /^nv[0-5]$/.test(r.device) && r.n >= 3 && !r.model.startsWith("unknown"));
const step = new Map();
for (const r of rows) { const k = r.trace + "|" + r.device; const s = step.get(k) || step.set(k, { model: r.model, t: 0, nodes: 0 }).get(k); s.t += r.median; s.nodes++; }
const out = [];
for (const f of fs.readFileSync(process.argv[3], "utf8").trim().split("\n")) {
	if (!fs.existsSync(f)) continue;
	const rel = f.replace(/^.*\/codex\//, "");
	const tapes = [...fs.readFileSync(f, "utf8").matchAll(/^native tape device=(\S+) mode=inference .*weights=(\d+)/gm)].map((m) => [m[1], +m[2]]);
	for (const [device, weights] of tapes) {
		const s = step.get(rel + "|" + device);
		if (!s || s.nodes < 100) continue;
		out.push({ model: s.model, trace: rel.split("/").pop(), device, weightsGB: weights / 1e9, stepMs: s.t / 1e6, gbs: weights / s.t });
	}
}
console.log("model".padEnd(26), "trace".padEnd(24), "die", "weights GB", "step ms", "GB/s");
for (const o of out) console.log(o.model.padEnd(26), o.trace.padEnd(24), o.device, o.weightsGB.toFixed(2).padStart(9), o.stepMs.toFixed(1).padStart(8), o.gbs.toFixed(1).padStart(6));
const byModel = new Map();
for (const o of out) (byModel.get(o.model) || byModel.set(o.model, []).get(o.model)).push(o.gbs);
for (const [m, v] of byModel) console.log(m.padEnd(26), "rate GB/s: n", v.length, "min", Math.min(...v).toFixed(1), "median", [...v].sort((a, b) => a - b)[v.length >> 1].toFixed(1), "max", Math.max(...v).toFixed(1));
