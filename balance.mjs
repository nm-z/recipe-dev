import fs from "fs";
// balance.mjs rows.jsonl trace window : wave-slot utilization of each packed contraction (row groups x units over 16 workgroups x 16 waves) against its phase-clock compute time.
const BLOCK = { f32: 1, q4_0: 32, q8_0: 32, q5_0: 32, q2k: 256, q3k: 256, q4k: 256, q5k: 256, q6k: 256, iq2xxs: 256, iq2xs: 256, iq3xxs: 256, iq1s: 256, iq4nl: 32, iq3s: 256, iq2s: 256, iq4xs: 256, iq1m: 256 };
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse).filter((r) => r.cls === "decode");
const byNode = new Map(rows.map((r) => [r.node, r]));
const lines = fs.readFileSync(process.argv[3], "utf8").split("\n").filter((l) => l.startsWith("probe phase ") && l.includes(" window " + process.argv[4] + " "));
let compute = 0, lost = 0, n = 0;
const worst = [];
for (const l of lines) {
	const m = l.match(/node (\d+) staged (\d+) route (\d+) chunk (\d+)/);
	const r = byNode.get(+m[1]) || byNode.get(+m[1] + 1);
	if (!r || r.op !== "Contraction" || r.share !== 1) continue;
	const fmts = Object.keys(r.formats);
	const unit = fmts.length === 1 ? (BLOCK[fmts[0]] === 1 ? 32 : BLOCK[fmts[0]] || 256) : 256;
	const [terms] = r.inp.split("x").map(Number), [outRows] = r.out.split("x").map(Number);
	const G = Math.ceil(outRows / 32), units = Math.ceil(terms / unit);
	const perGroup = Math.max(1, Math.ceil(G / 16)), teams = Math.min(perGroup, 16), teamSize = Math.floor(16 / teams), rounds = Math.ceil(perGroup / teams);
	const actual = rounds * Math.ceil(units / teamSize), ideal = (G * units) / 256;
	const util = Math.min(1, ideal / actual);
	const c = (+m[4] - +m[2]) / 1e3;
	compute += c; lost += c * (1 - util); n++;
	worst.push({ node: r.node, shape: terms + "->" + outRows, G, units, perGroup, teams, rounds, util, c });
}
worst.sort((a, b) => b.c * (1 - b.util) - a.c * (1 - a.util));
console.log(`window ${process.argv[4]}: ${n} contractions, compute ${compute.toFixed(0)} us, lost to quantization ${lost.toFixed(0)} us (${(100 * lost / compute).toFixed(0)}%)`);
for (const w of worst.slice(0, 8)) console.log(w.node, w.shape, "groups", w.G, "units", w.units, "per WG", w.perGroup, "teams", w.teams, "rounds", w.rounds, "util", w.util.toFixed(2), "compute us", w.c.toFixed(0));
