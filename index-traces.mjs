import fs from "fs";
const files = fs.readFileSync("clock-traces.txt", "utf8").trim().split("\n");
for (const f of files) {
	const text = fs.readFileSync(f, "utf8");
	const lines = text.split("\n");
	let windows = 0, precision = 0, tapes = new Set(), maxNode = 0, unit = "", first = "";
	for (const l of lines) {
		if (l.startsWith("clocks window ")) { windows++; if (!unit) unit = (l.match(/window \S+ (\S+)/) || [])[1] || ""; }
		else if (l.startsWith("precision node ")) { precision++; }
		else if (l.startsWith("native tape device=")) tapes.add(l.match(/device=(\S+)/)[1] + " weights=" + (l.match(/weights=(\d+)/) || [])[1]);
		else if (!first && l.startsWith("bind ")) first = l.slice(0, 90);
	}
	const st = fs.statSync(f);
	console.log([f.replace("/home/nate/codex/", ""), (st.size / 1e6).toFixed(1) + "MB", st.mtime.toISOString().slice(5, 16), "win=" + windows, "prec=" + precision, unit, [...tapes].join("+"), first].join(" | "));
}
