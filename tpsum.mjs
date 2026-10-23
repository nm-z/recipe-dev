import fs from "fs";
const t = fs.readFileSync(process.argv[2], "utf8").split("\n");
const nodes = [];
for (const l of t) {
	const m = l.match(/^precision node (\d+) block (\d+) (\S+), node (\d+) (\S+),/);
	if (m && nodes.length === +m[1]) nodes.push({ block: +m[2], kind: m[3], op: m[5].replace(/,$/, "") });
}
const wins = t.filter((l) => l.startsWith("clocks window ") && !l.startsWith("clocks window 0.."));
const dies = [];
let seen = {};
for (const l of wins) {
	const w = l.split(" ")[2];
	const d = (seen[w] = (seen[w] ?? -1) + 1);
	dies[d] ??= { n: 0, tot: 0, by: {} };
	const D = dies[d];
	D.n++;
	for (const m of l.matchAll(/n(\d+):(\d+)/g)) {
		const n = nodes[+m[1]];
		const k = n ? (n.op === "Exchange" ? "Exchange" : n.kind) : "?";
		D.by[k] = (D.by[k] ?? 0) + +m[2];
		D.tot += +m[2];
	}
}
console.log("nodes", nodes.length, "exchange nodes", nodes.filter((n) => n.op === "Exchange").length, "nodes per line", [...wins[0].matchAll(/n(\d+):/g)].length);
dies.forEach((D, d) => console.log("die", d, "windows", D.n, "step ms", (D.tot / D.n / 1e6).toFixed(2), Object.entries(D.by).sort((a, b) => b[1] - a[1]).map(([k, v]) => k + " " + (v / D.n / 1e6).toFixed(2)).join(", ")));
