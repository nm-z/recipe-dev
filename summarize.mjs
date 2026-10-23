import fs from "fs";
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse).filter((r) => r.cls === "decode" && r.unit === "ticks" && r.model.startsWith(process.argv[3]) && r.trace.includes(process.argv[4] || ""));
const by = new Map();
for (const r of rows) {
	const fmt = Object.keys(r.formats).sort().join("+") || "-";
	const k = r.op + " " + fmt;
	const g = by.get(k) || by.set(k, { n: 0, ns: 0, bytes: 0, times: [], gbs: [] }).get(k);
	g.n++; g.ns += r.median; g.bytes += r.bytes; g.times.push(r.median);
	if (r.bytes) g.gbs.push(r.bytes / r.median);
}
let total = 0;
for (const g of by.values()) total += g.ns;
const med = (a) => { const s = [...a].sort((x, y) => x - y); return s.length ? s[s.length >> 1] : 0; };
console.log("nodes-rows", rows.length, "total us per (die-step sum)", (total / 1e3).toFixed(0));
for (const [k, g] of [...by].sort((a, b) => b[1].ns - a[1].ns).slice(0, 14)) console.log(k.padEnd(28), String(g.n).padStart(6), (g.ns / 1e3).toFixed(0).padStart(9), "us", "med", (med(g.times) / 1e3).toFixed(1).padStart(7), "us", g.gbs.length ? "GB/s med " + med(g.gbs).toFixed(1) : "");
