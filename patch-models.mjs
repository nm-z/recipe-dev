import fs from "fs";
let s = fs.readFileSync("corpus.mjs", "utf8");
s = s.replace("const gguf = MODELS[embed] ? header(MODELS[embed].path) : null;", "const gguf = MODELS[embed] ? (MODELS[embed].paths || [MODELS[embed].path]).reduce((all, p) => { for (const [k, v] of header(p)) all.set(k, v); return all; }, new Map()) : null;");
fs.writeFileSync("corpus.mjs", s);
const m = JSON.parse(fs.readFileSync("models.json", "utf8"));
m["2560x248320"] = { name: "qwen3.8-flash-next-iq1s", paths: [1, 2, 3].map((i) => "/home/nate/codex/flashnext/probes/headers/flashnext-" + i + ".gguf") };
fs.writeFileSync("models.json", JSON.stringify(m));
