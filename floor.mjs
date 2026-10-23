import fs from "fs";
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse).filter((r) => r.cls === "decode" && r.unit === "ticks" && r.n >= 3 && r.model === process.argv[3] && r.trace.endsWith(process.argv[4]) && r.device === process.argv[5]);
rows.sort((a, b) => a.node - b.node);
const byNode = new Map(rows.map((r) => [r.node, r]));
const med = (a) => { const s = [...a].sort((x, y) => x - y); return s.length ? s[s.length >> 1] : 0; };
const g = new Map();
for (const r of rows) {
	if (r.op === "Contraction" || r.op === "Exchange" || r.op === "Gather") continue;
	const p = byNode.get(r.node - 1);
	const k = r.op + " after " + (p ? p.op : "-");
	(g.get(k) || g.set(k, []).get(k)).push(r.median / 1e3);
}
console.log(process.argv.slice(3).join(" "), "nodes", rows.length);
for (const [k, v] of [...g].sort((a, b) => b[1].length - a[1].length).slice(0, 12)) console.log(k.padEnd(30), String(v.length).padStart(4), "median us", med(v).toFixed(1).padStart(7), "min", Math.min(...v).toFixed(1), "max", Math.max(...v).toFixed(1));
