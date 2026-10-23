// Relative error between llama-eval-callback tensors and Recipe traced nodes on the printed edge values.
// usage: node pair-compare.mjs <evalcb.txt> <recipe.log> name[#occurrence]=node ...
import fs from 'node:fs';
const [evalPath, logPath, ...pairs] = process.argv.slice(2);
const llama = new Map();
const lines = fs.readFileSync(evalPath, 'utf8').split('\n');
for (let i = 0; i < lines.length; i++) {
	const head = lines[i].match(/^common_debug_cb_eval: +([A-Za-z0-9_.-]+) = /);
	if (!head) continue;
	const rows = [];
	for (let j = i + 1; j < lines.length && !lines[j].includes('sum ='); j++) {
		const row = lines[j].match(/^\s*\[\s*([^\[\]]*\.\.\.[^\[\]]*)\]/);
		if (row) {
			const [a, b] = row[1].split('...');
			rows.push([...a.split(','), ...b.split(',')].map((text) => text.trim()).filter((text) => text !== '').map(Number));
		}
	}
	llama.set(head[1], [...(llama.get(head[1]) ?? []), rows]);
}
const recipe = new Map();
for (const line of fs.readFileSync(logPath, 'utf8').split('\n')) {
	const head = line.match(/^values node (\d+) /);
	if (head) recipe.set(+head[1], [...line.matchAll(/ row (\d+) (\[[^\]]*\])/g)].map((match) => JSON.parse(match[2])));
}
for (const pair of pairs) {
	const [left, node] = pair.split('=');
	const [name, occurrence = '0'] = left.split('#');
	const a = (recipe.get(+node) ?? []).map((row) => [...row.slice(0, 3), ...row.slice(-3)]);
	const b = llama.get(name)?.[+occurrence] ?? [];
	let num = 0, den = 0;
	for (let t = 0; t < Math.min(a.length, b.length); t++) for (let k = 0; k < 6; k++) { num += (a[t][k] - b[t][k]) ** 2; den += b[t][k] ** 2; }
	const per = a.map((row, t) => { let n = 0, d = 0; for (let k = 0; k < 6; k++) { n += (row[k] - (b[t]?.[k] ?? NaN)) ** 2; d += (b[t]?.[k] ?? 0) ** 2; } return Math.sqrt(n / d).toFixed(3); });
	console.log(`${left} node ${node} error ${Math.sqrt(num / den).toFixed(4)} per token ${per.join(" ")}`);
}
