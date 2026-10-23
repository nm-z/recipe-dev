import fs from "fs";
const r = fs.readFileSync(process.argv[2], "utf8").trim().split("\n").map(JSON.parse);
const m = {};
for (const x of r) { const k = x.model + " " + x.device.replace(/[0-9]+/, "N"); m[k] = (m[k] || 0) + 1; }
console.log(m);
