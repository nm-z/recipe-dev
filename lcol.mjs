// Print channel c of llama-eval-callback tensors at every token row: node name regex, channel index.
// usage: node lcol.mjs <evalcb.txt> <name regex>
import fs from "node:fs";
const [path, pattern] = process.argv.slice(2);
const lines = fs.readFileSync(path, "utf8").split("\n");
const seen = new Set();
for (let i = 0; i < lines.length; i++) {
	const head = lines[i].match(/^common_debug_cb_eval: +([A-Za-z0-9_.-]+) = \(\w+\) (\S+)\(.*\) = \{(.*)\}/) || lines[i].match(/^common_debug_cb_eval: +([A-Za-z0-9_.-]+) = (.*)/);
	if (!head || !new RegExp(pattern).test(head[1]) || seen.has(head[1])) continue;
	seen.add(head[1]);
	const rows = [];
	for (let j = i + 1; j < lines.length && !lines[j].includes("sum ="); j++) {
		const row = lines[j].match(/^\s*\[\s*([^\]]*\.\.\.[^\]]*)\]/);
		if (row) rows.push(row[1].split("...")[0].split(",").map(Number).filter((v, k) => k < 3));
	}
	console.log(head[1].padEnd(22), lines[i].slice(lines[i].indexOf("=") + 1, lines[i].indexOf("=") + 40).trim(), "row0:", rows[0].join(" "));
}
