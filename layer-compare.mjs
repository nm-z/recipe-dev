// Per-layer relative error of Recipe against llama-eval-callback on the values llama prints.
// usage: node layer-compare.mjs <evalcb.txt> <recipe.log>
import fs from 'node:fs';
const [evalPath, logPath] = process.argv.slice(2);
// llama: tensor name -> rows of [first three, last three] per token
const llama = new Map();
const lines = fs.readFileSync(evalPath, 'utf8').split('\n');
for (let i = 0; i < lines.length; i++) {
	const head = lines[i].match(/^common_debug_cb_eval: +([A-Za-z0-9_.-]+) = /);
	if (!head || llama.has(head[1])) continue;
	const rows = [];
	for (let j = i + 1; j < lines.length && !lines[j].includes('sum ='); j++) {
		const row = lines[j].match(/^\s*\[\s*([^\]]*\.\.\.[^\]]*)\]/);
		if (row) {
			const [a, b] = row[1].split('...');
			rows.push([...a.split(','), ...b.split(',')].map((text) => text.trim()).filter((text) => text !== '').map(Number));
		}
	}
	llama.set(head[1], rows);
}
// recipe: node lines with every position's row
const recipe = [];
for (const line of fs.readFileSync(logPath, 'utf8').split('\n')) {
	const head = line.match(/^values node (\d+) block (\d+) ([a-z]+), node \d+ ([A-Za-z]+), input (\d+)x\d+, output (\d+)x/);
	if (!head) continue;
	const rows = [...line.matchAll(/ row (\d+) (\[[^\]]*\])/g)].map((match) => JSON.parse(match[2]));
	recipe.push({ node: +head[1], block: +head[2], kind: head[3], op: head[4], input: +head[5], output: +head[6], rows });
}
const edges = (row) => [...row.slice(0, 3), ...row.slice(-3)];
const error = (a, b) => {
	let num = 0, den = 0;
	for (let t = 0; t < Math.min(a.length, b.length); t++) for (let k = 0; k < 6; k++) { num += (a[t][k] - b[t][k]) ** 2; den += b[t][k] ** 2; }
	return Math.sqrt(num / den);
};
// the mixer output and the whole feed-forward output of each layer, in order
const mixers = recipe.filter((r) => (r.kind === 'delta' || r.kind === 'attn') && r.op === 'Contraction' && r.input === 6144 && r.output === 2560);
const ffns = recipe.filter((r, index) => r.kind === 'moe' && r.op === 'Elementwise' && r.output === 2560 && recipe[index - 1]?.op === 'ExpertOut');
for (let layer = 0; layer < Math.max(mixers.length, ffns.length); layer++) {
	const out = [];
	const mixer = mixers[layer];
	if (mixer) {
		const name = llama.has(`linear_attn_out-${layer}`) ? `linear_attn_out-${layer}` : `attn_output-${layer}`;
		out.push(`${name} ${error(mixer.rows.map(edges), llama.get(name) ?? []).toFixed(4)}`);
	}
	const ffn = ffns[layer];
	if (ffn) out.push(`ffn_out-${layer} ${error(ffn.rows.map(edges), llama.get(`ffn_out-${layer}`) ?? []).toFixed(4)}`);
	console.log(`layer ${layer}: ${out.join('  ')}`);
}
