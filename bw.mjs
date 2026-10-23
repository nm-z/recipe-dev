import fs from "fs";
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse)
	.filter((r) => r.cls === "decode" && r.unit === "ticks" && /^nv[0-5]$/.test(r.device) && r.n >= 3 && !r.model.startsWith("unknown"));
const d = new Map();
for (const r of rows) {
	const k = r.model + "|" + r.trace.split("/").pop() + "|" + r.device;
	const s = d.get(k) || d.set(k, { bytes: 0, t: 0, nodes: 0, contractionBytes: 0 }).get(k);
	s.bytes += r.bytes; s.t += r.median; s.nodes++;
}
console.log("model | trace | die".padEnd(64), "nodes  weights MB  step ms  GB/s");
const rates = [];
for (const [k, s] of d) {
	if (s.nodes < 100 || !s.bytes) continue;
	const gbs = s.bytes / s.t;
	rates.push(gbs);
	console.log(k.padEnd(64), String(s.nodes).padStart(5), (s.bytes / 1e6).toFixed(0).padStart(10), (s.t / 1e6).toFixed(1).padStart(8), gbs.toFixed(1).padStart(6));
}
