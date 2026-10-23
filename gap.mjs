import fs from "fs";
// gap.mjs rows.jsonl trace window : clock-line interval of each node against its phase-clock total.
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse).filter((r) => r.cls === "decode");
const byNode = new Map(rows.map((r) => [r.node, r]));
const lines = fs.readFileSync(process.argv[3], "utf8").split("\n");
const w = lines.find((l) => l.startsWith("clocks window " + process.argv[4] + ".."));
const T = new Map([...w.matchAll(/n(\d+):(-?\d+)/g)].map((m) => [+m[1], +m[2] / 1e3]));
const phase = new Map();
for (const l of lines) {
	if (!l.startsWith("probe phase ") || !l.includes(" window " + process.argv[4] + " ")) continue;
	const m = l.match(/node (\d+) staged (\d+) route (\d+) chunk (\d+) exit (\d+)/);
	phase.set(+m[1], +m[5] / 1e3);
}
let both = 0, sumT = 0, sumP = 0, gapSum = 0;
const gaps = [];
for (const [node, p] of phase) {
	const idx = byNode.has(node) ? node : node + 1;
	if (!T.has(idx)) continue;
	both++; sumT += T.get(idx); sumP += p; gaps.push(T.get(idx) - p);
}
gaps.sort((a, b) => a - b);
console.log("nodes with both", both, "sum interval us", sumT.toFixed(0), "sum phase us", sumP.toFixed(0), "median interval-phase us", gaps[gaps.length >> 1].toFixed(1), "p10", gaps[Math.floor(gaps.length * 0.1)].toFixed(1), "p90", gaps[Math.floor(gaps.length * 0.9)].toFixed(1));
const nodesAll = [...T.keys()].length;
let nonPhase = 0;
for (const [i, t] of T) if (![...phase.keys()].some((n) => (byNode.has(n) ? n : n + 1) === i)) nonPhase += t;
console.log("nodes in clock line", nodesAll, "sum all us", [...T.values()].reduce((a, b) => a + b, 0).toFixed(0), "sum of nodes without phase clock us", nonPhase.toFixed(0), "count", nodesAll - both);
