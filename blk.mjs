import fs from "fs";
const t = fs.readFileSync(process.argv[2], "utf8").split("\n");
const nodes = [];
for (const l of t) {
	const m = l.match(/^precision node (\d+) block (\d+) (\S+), node (\d+) (\S+),/);
	if (m && nodes.length === +m[1]) nodes.push({ block: +m[2], kind: m[3], op: m[5] });
}
const wins = t.filter((l) => l.startsWith("clocks window "));
const by = {};
let steps = 0, total = 0;
for (const l of wins) {
	const head = l.slice(0, 40);
	const ticks = [...l.matchAll(/n(\d+):(\d+)/g)].map((m) => [+m[1], +m[2]]);
	if (ticks.length < nodes.length * 0.9 || l.startsWith("clocks window 0..")) continue;
	steps++;
	for (const [i, v] of ticks) {
		const n = nodes[i];
		if (!n) continue;
		const k = String(n.block).padStart(3) + " " + n.kind;
		by[k] ??= { n: 0, t: 0 };
		by[k].t += v; total += v;
	}
}
console.log("nodes", nodes.length, "windows", wins.length, "full windows", steps, "ms per full window", (total / steps / 1e6).toFixed(2));
for (const [k, v] of Object.entries(by).sort()) console.log(k.padEnd(20), (v.t / steps / 1e3).toFixed(0).padStart(7), "us");
