import fs from "fs";
// shard.mjs one-die.trace four-die.trace types.txt
const bits = { 0: 32, 1: 16, 8: 8.5, 12: 4.5, 13: 5.5, 14: 6.5625, 16: 2.0625, 19: 1.5625, 20: 4.5, 30: 16 };
const types = new Map();
for (const l of fs.readFileSync(process.argv[4], "utf8").split("\n")) {
	const m = l.match(/ (\S+) (\d+) \[([\d,]+)\]/);
	if (m) types.set(m[1], { bits: bits[+m[2]], count: m[3].split(",").reduce((a, b) => a * +b, 1) });
}
const one = fs.readFileSync(process.argv[2], "utf8").split("\n");
const nodes = [];
for (const l of one) {
	const m = l.match(/^precision node (\d+) block (\d+) (\S+), node (\d+) (\S+),/);
	if (m && nodes.length === +m[1]) nodes.push({ kind: m[3], op: m[5].replace(/,$/, ""), held: 0, read: 0, t: 0, tensors: [] });
}
for (const l of one) {
	const m = l.match(/^bind block \d+ \S+, node (\d+) .* tensor (\S+) \[/);
	if (!m || !nodes[+m[1]]) continue;
	const ty = types.get(m[2]);
	if (!ty) continue;
	const bytes = (ty.count * ty.bits) / 8;
	const n = nodes[+m[1]];
	n.held += bytes;
	n.read += /_exps\./.test(m[2]) ? (bytes * 10) / 512 : /token_embd/.test(m[2]) ? 0 : bytes;
	n.tensors.push(m[2]);
}
let steps = 0;
for (const l of one) {
	if (!l.startsWith("clocks window ") || l.startsWith("clocks window 0..")) continue;
	steps++;
	for (const m of l.matchAll(/n(\d+):(\d+)/g)) if (nodes[+m[1]]) nodes[+m[1]].t += +m[2];
}
const split = new Set();
const seen = new Set();
for (const l of fs.readFileSync(process.argv[3], "utf8").split("\n")) {
	const m = l.match(/^split region starts \[([\d, ]+)\] end (\d+)/);
	if (!m || seen.has(l)) continue;
	seen.add(l);
	const lo = Math.min(...m[1].split(",").map(Number));
	for (let i = lo; i <= +m[2]; i++) split.add(i);
}
const sum = (f) => nodes.reduce((a, n, i) => a + (f(n, i) ? 1 : 0), 0);
const agg = (f, k) => nodes.reduce((a, n, i) => a + (f(n, i) ? n[k] : 0), 0);
const isSplit = (n, i) => split.has(i);
const isWhole = (n, i) => !split.has(i);
const mb = (x) => (x / 1e6).toFixed(1);
console.log("nodes", nodes.length, "split nodes", sum(isSplit), "whole nodes", sum(isWhole), "decode windows", steps);
console.log("held MB split", mb(agg(isSplit, "held")), "whole", mb(agg(isWhole, "held")));
console.log("read MB per token split", mb(agg(isSplit, "read")), "whole", mb(agg(isWhole, "read")));
console.log("1-die step ms split nodes", (agg(isSplit, "t") / steps / 1e6).toFixed(2), "whole nodes", (agg(isWhole, "t") / steps / 1e6).toFixed(2));
const whole = nodes.map((n, i) => ({ i, ...n })).filter((n) => !split.has(n.i) && (n.read > 1e6 || n.t / steps > 50e3)).sort((a, b) => b.read - a.read);
for (const n of whole.slice(0, 25)) console.log("whole node", n.i, n.kind, n.op, "read MB", mb(n.read), "1-die us", (n.t / steps / 1e3).toFixed(0), n.tensors.join(" "));
