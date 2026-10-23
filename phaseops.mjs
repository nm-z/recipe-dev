import fs from "fs";
// phaseops.mjs rows.jsonl trace window : phase clocks by node class for one decode window, against the clock-line step.
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse).filter((r) => r.cls === "decode");
const byNode = new Map(rows.map((r) => [r.node, r]));
const lines = fs.readFileSync(process.argv[3], "utf8").split("\n");
const w = lines.find((l) => l.startsWith("clocks window " + process.argv[4] + ".."));
const T = new Map([...w.matchAll(/n(\d+):(-?\d+)/g)].map((m) => [+m[1], +m[2] / 1e3]));
const step = [...T.values()].reduce((a, b) => a + b, 0);
const classes = new Map();
const seen = new Set();
for (const l of lines) {
	if (!l.startsWith("probe phase ") || !l.includes(" window " + process.argv[4] + " ")) continue;
	const m = l.match(/node (\d+) staged (\d+) route (\d+) chunk (\d+) exit (\d+)/);
	const node = +m[1];
	const idx = byNode.has(node) ? node : node + 1;
	const r = byNode.get(idx);
	if (!r || seen.has(idx)) continue;
	seen.add(idx);
	const key = r.op + " " + (Object.keys(r.formats)[0] || "-");
	const c = classes.get(key) || classes.set(key, { n: 0, stage: 0, route: 0, compute: 0, exit: 0, interval: 0, mb: 0 }).get(key);
	c.n++; c.stage += +m[2] / 1e3; c.route += +m[3] / 1e3; c.compute += (+m[4] - +m[2]) / 1e3; c.exit += (+m[5] - +m[4]) / 1e3; c.interval += T.get(idx) || 0; c.mb += r.bytes / 1e6;
}
console.log(`window ${process.argv[4]}: step ${step.toFixed(0)} us over ${T.size} nodes; ${seen.size} nodes carry phase clocks`);
console.log("class".padEnd(24), "n   stage   route  compute exit  | interval  MB");
let phased = 0, intervals = 0;
for (const [k, c] of [...classes].sort((a, b) => b[1].interval - a[1].interval)) {
	phased += c.stage + c.compute + c.exit; intervals += c.interval;
	console.log(k.padEnd(24), String(c.n).padStart(3), c.stage.toFixed(0).padStart(7), c.route.toFixed(0).padStart(7), c.compute.toFixed(0).padStart(8), c.exit.toFixed(0).padStart(5), " |", c.interval.toFixed(0).padStart(7), c.mb.toFixed(0).padStart(6));
}
console.log(`sum phase (stage+compute+exit) ${phased.toFixed(0)} us, sum intervals of those nodes ${intervals.toFixed(0)} us, nodes without phase clocks ${(step - intervals).toFixed(0)} us`);
