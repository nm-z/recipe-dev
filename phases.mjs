import fs from "fs";
// phases.mjs corpus-rows.jsonl trace window : stage and compute phases of each packed contraction against its shape and bytes.
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse).filter((r) => r.cls === "decode");
const byNode = new Map(rows.map((r) => [r.node, r]));
const lines = fs.readFileSync(process.argv[3], "utf8").split("\n").filter((l) => l.startsWith("probe phase ") && l.includes(" window " + process.argv[4] + " "));
const out = [];
for (const l of lines) {
	const m = l.match(/node (\d+) staged (\d+) route (\d+) chunk (\d+) exit (\d+)/);
	const node = +m[1];
	const r = byNode.get(node) || byNode.get(node + 1);
	if (!r) continue;
	const [terms] = r.inp.split("x").map(Number), [outRows] = r.out.split("x").map(Number);
	out.push({ node: r.node, op: r.op, terms, outRows, mb: r.bytes / 1e6, fmt: Object.keys(r.formats).join("+"), stage: +m[2] / 1e3, compute: (+m[4] - +m[2]) / 1e3, exit: (+m[5] - +m[4]) / 1e3, total: +m[5] / 1e3 });
}
const stat = (x, y) => {
	const n = x.length, mx = x.reduce((a, b) => a + b, 0) / n, my = y.reduce((a, b) => a + b, 0) / n;
	let sxy = 0, sxx = 0, syy = 0;
	for (let i = 0; i < n; i++) { sxy += (x[i] - mx) * (y[i] - my); sxx += (x[i] - mx) ** 2; syy += (y[i] - my) ** 2; }
	return { n, slope: sxy / sxx, intercept: my - sxy / sxx * mx, r2: sxy * sxy / (sxx * syy) };
};
console.log("packed contraction nodes", out.length);
const c = out.filter((o) => o.op === "Contraction");
console.log("stage us ~ terms:", JSON.stringify(stat(c.map((o) => o.terms), c.map((o) => o.stage))));
console.log("compute us ~ MB:", JSON.stringify(stat(c.map((o) => o.mb), c.map((o) => o.compute))));
console.log("total us ~ MB:", JSON.stringify(stat(c.map((o) => o.mb), c.map((o) => o.total))));
for (const o of c.slice(0, 12)) console.log(o.node, o.fmt, o.terms + "->" + o.outRows, o.mb.toFixed(2) + "MB", "stage", o.stage.toFixed(1), "compute", o.compute.toFixed(1), "exit", o.exit.toFixed(1), "GB/s(compute)", (o.mb / o.compute * 1e3 / 1e3).toFixed(1));
{
	const trace = fs.readFileSync(process.argv[3], "utf8").split("\n");
	const w = trace.find((l) => l.startsWith("clocks window " + process.argv[4] + ".."));
	const step = [...w.matchAll(/n\d+:(-?\d+)/g)].reduce((s, m) => s + +m[1], 0) / 1e3;
	const phaseTotal = c.reduce((s, o) => s + o.total, 0);
	const model = c.reduce((s, o) => s + 32.74 + 9.86 * o.mb, 0);
	const others = rows.filter((r) => r.op !== "Contraction").reduce((s, r) => s + r.median / 1e3, 0);
	console.log(`window ${process.argv[4]}: step from clocks ${step.toFixed(0)} us; packed contractions by phase clocks ${phaseTotal.toFixed(0)} us (${c.length} nodes); fitted F+bytes/BW model ${model.toFixed(0)} us; non-contraction medians ${others.toFixed(0)} us`);
}
