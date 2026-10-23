import fs from "fs";
// aggregate.mjs corpus.jsonl : step time per die against node count and the summed row-group chain of its contractions.
const BLOCK = { f32: 1, f16: 1, q4_0: 32, q8_0: 32, q5_0: 32, q2k: 256, q3k: 256, q4k: 256, q5k: 256, q6k: 256, iq2xxs: 256, iq2xs: 256, iq3xxs: 256, iq1s: 256, iq4nl: 32, iq3s: 256, iq2s: 256, iq4xs: 256, iq1m: 256 };
const rows = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse)
	.filter((r) => r.cls === "decode" && r.unit === "ticks" && /^nv[0-5]$/.test(r.device) && r.n >= (process.argv[3] ? +process.argv[3] : 3) && !r.model.startsWith("unknown"));
const WAVES = 16, GROUPS = 16, LANES = 32;
const chain = (rowsN, terms, unit) => {
	const rowGroups = Math.ceil(rowsN / LANES), perGroup = Math.max(1, Math.ceil(rowGroups / GROUPS));
	const teams = Math.min(perGroup, WAVES), teamSize = Math.floor(WAVES / teams), rounds = Math.ceil(perGroup / teams);
	return rounds * Math.ceil(Math.ceil(terms / unit) / teamSize);
};
const d = new Map();
for (const r of rows) {
	const k = r.model + "|" + r.trace.split("/").pop() + "|" + r.device;
	const s = d.get(k) || d.set(k, { model: r.model, t: 0, nodes: 0, chain: 0, contractions: 0, bytes: 0 }).get(k);
	s.t += r.median; s.nodes++;
	if (r.op === "Contraction") {
		const fmts = Object.keys(r.formats), unit = fmts.length === 1 ? (BLOCK[fmts[0]] === 1 ? 32 : BLOCK[fmts[0]] || 256) : 256;
		const [terms] = r.inp.split("x").map(Number), [outRows] = r.out.split("x").map(Number);
		s.chain += chain(Math.max(1, Math.round(outRows * r.share)), terms, unit); s.contractions++;
	}
}
console.log("model | trace | die".padEnd(60), "nodes contr  sum-chain step-ms");
for (const [k, s] of d) if (s.nodes >= 100 && (k.includes("sc2clk") || k.includes("gbar-q27") || k.includes("q2trace") || k.includes("team4") || k.includes("probe-target-f32.trace|nv2") || k.includes("base.trace|nv2"))) console.log(k.padEnd(60), String(s.nodes).padStart(5), String(s.contractions).padStart(5), String(s.chain).padStart(9), (s.t / 1e6).toFixed(1).padStart(8));
