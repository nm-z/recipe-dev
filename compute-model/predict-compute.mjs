#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { execFileSync } from "node:child_process";

const FORMATS = {
	q4k: { weights: 256, bytes: 144 },
	q5k: { weights: 256, bytes: 176 },
	q6k: { weights: 256, bytes: 210 },
	q8_0: { weights: 32, bytes: 34 },
	iq1s: { weights: 256, bytes: 50 },
	iq2xxs: { weights: 256, bytes: 66 },
	iq2xs: { weights: 256, bytes: 74 },
	iq3xxs: { weights: 256, bytes: 98 },
	iq4nl: { weights: 32, bytes: 18 },
	f32: { weights: 1, bytes: 4 },
};
const ORDER = ["q4k", "q5k", "q6k", "q8_0", "iq1s", "iq2xxs", "iq2xs", "iq3xxs", "iq4nl", "f32"];
const OPS = new Set(["Contraction", "ExpertIn", "ExpertOut"]);
const SCHEDULERS = 4;
const WORKGROUPS = 16;
const WAVES = 16;
const LANES = 32;
const CLOCK_MHZ = Number(process.env.M60_SM_CLOCK_MHZ || 1174);
const CUOBJDUMP = process.env.CUOBJDUMP || "/opt/cuda/bin/cuobjdump";

function usage() {
	return "Usage: node predict-compute.mjs <rows.jsonl> <trace.trace> [<rows.jsonl> <trace.trace> ...] -- <artifact.cubin>...";
}

function fail(message) {
	throw new Error(message + "\n" + usage());
}

const args = process.argv.slice(2);
const separator = args.indexOf("--");
if (separator < 2 || separator % 2 !== 0) fail("Supply one or more rows and trace pairs before --");
const pairs = [];
for (let i = 0; i < separator; i += 2) pairs.push({ rows: args[i], trace: args[i + 1] });
const cubins = args.slice(separator + 1);
if (!cubins.length || cubins.some((file) => !file.endsWith(".cubin"))) fail("Supply cached artifact.cubin paths after --");

function median(values) {
	if (!values.length) return NaN;
	const sorted = [...values].sort((a, b) => a - b);
	const middle = sorted.length >> 1;
	return sorted.length % 2 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2;
}

function shape(value) {
	const match = /^(\d+)x(\d+)/.exec(value || "");
	return match ? [+match[1], +match[2]] : null;
}

function chain(rows, terms, unitWeights) {
	const rowGroups = Math.ceil(rows / LANES);
	const perWorkgroup = Math.max(1, Math.ceil(rowGroups / WORKGROUPS));
	const teams = Math.min(perWorkgroup, WAVES);
	const teamSize = Math.floor(WAVES / teams);
	const rounds = Math.ceil(perWorkgroup / teams);
	return rounds * Math.ceil(Math.ceil(terms / unitWeights) / teamSize);
}

function sassFunctions(sass) {
	const headers = [...sass.matchAll(/^\s*Function : ([^\r\n]+)/gm)];
	return headers.map((header, index) => ({
		name: header[1].trim(),
		text: sass.slice(header.index, index + 1 < headers.length ? headers[index + 1].index : sass.length),
	}));
}

function loopMetrics(functionText) {
	const instructions = [];
	for (const line of functionText.split(/\r?\n/)) {
		const match = /\/\*([0-9a-f]{4,})\*\/\s+(.*?)\s*;/i.exec(line);
		if (match) instructions.push({ address: Number.parseInt(match[1], 16), text: match[2].trim() });
	}
	const loops = [];
	for (const branch of instructions) {
		const match = /\bBRA\s+(?:CC\.\w+,\s*)?0x([0-9a-f]+)/i.exec(branch.text);
		if (!match) continue;
		const start = Number.parseInt(match[1], 16);
		if (start > branch.address) continue;
		const body = instructions.filter((instruction) => instruction.address >= start && instruction.address <= branch.address);
		const opCounts = new Map();
		for (const instruction of body) {
			const op = instruction.text.replace(/^@!?P\d+\s+/, "").split(/[\s.]/)[0];
			opCounts.set(op, (opCounts.get(op) || 0) + 1);
		}
		const ffma = opCounts.get("FFMA") || 0;
		const fadd = opCounts.get("FADD") || 0;
		if (ffma < 16 && fadd < 128) continue;
		loops.push({
			instructions: body.length,
			i2f: opCounts.get("I2F") || 0,
			ffma,
			fadd,
			start,
			end: branch.address,
		});
	}
	return loops.sort((a, b) => a.instructions - b.instructions || b.ffma - a.ffma);
}

const kernelVariants = new Map();
for (const cubin of cubins) {
	if (!fs.existsSync(cubin)) fail("Cached cubin does not exist: " + cubin);
	const sass = execFileSync(CUOBJDUMP, ["-sass", cubin], { encoding: "utf8", maxBuffer: 512 * 1024 * 1024 });
	const functions = sassFunctions(sass);
	for (const format of ORDER) {
		const preferred = [
			"packed_lanes_body_$_" + format + "_lanes32",
			"packed_lanes_body_$_" + format,
		];
		let candidate = null;
		for (const name of preferred) {
			const matches = functions.filter((item) => item.name === name);
			for (const item of matches) {
				const loops = loopMetrics(item.text);
				if (loops.length && (!candidate || loops[0].instructions > candidate.loop.instructions)) {
					candidate = { name, loop: loops[0] };
				}
			}
			if (candidate) break;
		}
		if (!candidate) continue;
		const variants = kernelVariants.get(format) || kernelVariants.set(format, []).get(format);
		variants.push({ ...candidate, artifact: cubin });
	}
}
const kernelMetrics = new Map();
for (const [format, variants] of kernelVariants) {
	const instructionCounts = variants.map((variant) => variant.loop.instructions);
	const i2fCounts = variants.map((variant) => variant.loop.i2f);
	kernelMetrics.set(format, {
		name: variants[0].name,
		loop: {
			instructions: median(instructionCounts),
			instructionMin: Math.min(...instructionCounts),
			instructionMax: Math.max(...instructionCounts),
			i2f: median(i2fCounts),
			i2fMin: Math.min(...i2fCounts),
			i2fMax: Math.max(...i2fCounts),
		},
		variants: variants.length,
	});
}

const nodes = [];
let unmatchedPhases = 0;
let nonPackedPhases = 0;
let mixedNodes = 0;
let unsplittableMixedNodes = 0;
for (const pair of pairs) {
	const rows = fs.readFileSync(pair.rows, "utf8").trim().split(/\r?\n/).filter(Boolean).map(JSON.parse);
	const metadata = new Map();
	for (const row of rows) {
		if (row.cls !== "decode") continue;
		if (!metadata.has(row.node)) metadata.set(row.node, row);
	}
	const lines = fs.readFileSync(pair.trace, "utf8").split(/\r?\n/);
	const deviceCount = Math.max(1, new Set(lines.map((line) => /^native tape device=(\S+)/.exec(line)?.[1]).filter(Boolean)).size);
	const rowShards = new Set();
	const termShards = new Set();
	for (const line of lines) {
		const split = /^split region starts \[([0-9, ]*)\] end (\d+) period (\d+) unit (\d+)/.exec(line);
		if (!split) continue;
		const period = +split[3];
		const unit = +split[4];
		if (period % unit || (period / unit) % deviceCount) fail("Split region does not divide evenly across devices: " + line);
		for (const index of split[1].split(",").map((value) => Number(value.trim())).filter(Number.isFinite)) rowShards.add(index);
		termShards.add(+split[2]);
	}
	const decodeStarts = [];
	for (const line of lines) {
		const match = /^clocks window (\d+)\.\.(\d+) /.exec(line);
		if (match && +match[2] - +match[1] === 1) decodeStarts.push(+match[1]);
	}
	if (!decodeStarts.length) fail("Trace has no single-token decode window: " + pair.trace);
	const window = Math.min(...decodeStarts);
	const traceName = path.basename(pair.trace);
	for (const line of lines) {
		const match = /^probe phase (\S+) window (\d+) node (\d+) staged (-?\d+) route (-?\d+) chunk (-?\d+) exit (-?\d+)/.exec(line);
		if (!match || +match[2] !== window) continue;
		const device = match[1];
		const phaseNode = +match[3];
		const row = metadata.get(phaseNode) || metadata.get(phaseNode + 1);
		if (!row) {
			unmatchedPhases++;
			continue;
		}
		if (!OPS.has(row.op)) {
			nonPackedPhases++;
			continue;
		}
		const input = shape(row.inp);
		const output = shape(row.out);
		const computeUs = (+match[6] - +match[4]) / 1000;
		if (!input || !output || computeUs <= 0) {
			unmatchedPhases++;
			continue;
		}
		const rowShare = rowShards.has(phaseNode) ? 1 / deviceCount : 1;
		const termShare = termShards.has(phaseNode) ? 1 / deviceCount : 1;
		const localRows = Math.max(1, Math.ceil(output[0] * rowShare));
		const localTerms = Math.max(1, Math.ceil(input[0] * termShare));
		const formats = Object.entries(row.formats || {}).filter(([format, bytes]) => FORMATS[format] && Number(bytes) > 0);
		if (!formats.length) {
			nonPackedPhases++;
			continue;
		}
		if (formats.length > 1) mixedNodes++;
		const segments = [];
		let rowSum = 0;
		for (const [format, byteValue] of formats) {
			const spec = FORMATS[format];
			let rowsForFormat = localRows;
			if (formats.length > 1) {
				const bytesPerRow = Math.ceil(input[0] / spec.weights) * spec.bytes;
				const estimatedRows = Number(byteValue) / bytesPerRow;
				rowsForFormat = Math.round(estimatedRows * rowShare);
				if (Math.abs(estimatedRows - rowsForFormat) > 0.02) {
					unsplittableMixedNodes++;
					segments.length = 0;
					break;
				}
			}
			rowSum += rowsForFormat;
			const n = chain(rowsForFormat, localTerms, spec.weights);
			const metric = kernelMetrics.get(format);
			if (n <= 0) {
				segments.length = 0;
				break;
			}
			segments.push({ format, units: n, baseUs: metric ? SCHEDULERS * metric.loop.instructions * n / CLOCK_MHZ : NaN });
		}
		if (!segments.length || (formats.length > 1 && Math.abs(rowSum - localRows) > 1)) continue;
		nodes.push({
			key: traceName + "|" + device + "|" + phaseNode,
			trace: traceName,
			device,
			node: phaseNode,
			op: row.op,
			formats: segments.map((segment) => segment.format),
			segments,
			computeUs,
			train: false,
		});
	}
}

const groups = new Map();
for (const node of nodes) {
	const key = node.trace + "|" + node.device;
	(groups.get(key) || groups.set(key, []).get(key)).push(node);
}
for (const group of groups.values()) {
	group.sort((a, b) => a.node - b.node);
	let mixedIndex = 0;
	for (const node of group) {
		if (node.formats.length !== 1) {
			node.train = mixedIndex++ % 2 === 0;
			continue;
		}
		const format = node.formats[0];
		const pure = group.filter((entry) => entry.formats.length === 1 && entry.formats[0] === format);
		node.train = pure.indexOf(node) % 2 === 0;
	}
}

const fits = new Map();
const tableRows = [];
for (const format of ORDER) {
	const pure = nodes.filter((node) => node.formats.length === 1 && node.formats[0] === format).sort((a, b) => a.trace.localeCompare(b.trace) || a.device.localeCompare(b.device) || a.node - b.node);
	const train = pure.filter((node) => node.train);
	const held = pure.filter((node) => !node.train);
	const metric = kernelMetrics.get(format);
	let eta = NaN;
	let medianUnitUs = NaN;
	let error = NaN;
	if (pure.length) {
		medianUnitUs = median(pure.map((node) => node.computeUs / node.segments[0].units));
		if (metric && train.length && held.length) {
			const fitted = train.filter((node) => Number.isFinite(node.segments[0].baseUs));
			const numerator = fitted.reduce((sum, node) => sum + node.segments[0].baseUs ** 2, 0);
			const denominator = fitted.reduce((sum, node) => sum + node.segments[0].baseUs * node.computeUs, 0);
			eta = denominator > 0 ? numerator / denominator : NaN;
			error = median(held.map((node) => Math.abs((node.segments[0].baseUs / eta) / node.computeUs - 1))) * 100;
			if (eta > 0 && eta <= 1.5) fits.set(format, eta);
		}
	}
	tableRows.push({ format, metric, medianUnitUs, eta, error, train: train.length, held: held.length });
}

const heldNodeErrors = [];
let predictedNodes = 0;
let totalSegments = 0;
for (const node of nodes) {
	if (node.train) continue;
	let predictedUs = 0;
	let valid = true;
	for (const segment of node.segments) {
		const eta = fits.get(segment.format);
		if (!eta || !Number.isFinite(segment.baseUs)) {
			valid = false;
			break;
		}
		predictedUs += segment.baseUs / eta;
		totalSegments++;
	}
	if (!valid || predictedUs <= 0) continue;
	predictedNodes++;
	heldNodeErrors.push(Math.abs(predictedUs / node.computeUs - 1) * 100);
}

function display(value, digits = 2) {
	return Number.isFinite(value) ? value.toFixed(digits) : "n/a";
}

console.log("# Compute model per format");
console.log("");
console.log("SASS comes from cached artifact.cubin files. Compute time uses the first decode window and phase-clock delta (chunk minus staged). The fit uses alternate nodes per format; the remaining nodes are held out. Split-region rows or terms are reduced by the die count. The M60 model uses 4 schedulers, 16 workgroups, 16 waves, 32 output lanes, and 1,174 MHz. The fit uses the median SASS count when cached cubins differ.");
console.log("");
console.log("| Format | Weights per unit | SASS instructions per unit | I2F per unit | Measured us per unit | Fitted eta | Held-out median error | Train/test nodes |");
console.log("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |");
for (const row of tableRows) {
	const instructionCount = row.metric ? row.metric.loop.instructionMin === row.metric.loop.instructionMax ? String(row.metric.loop.instructionMin) : row.metric.loop.instructionMin + "-" + row.metric.loop.instructionMax : "n/a";
	const i2f = row.metric ? row.metric.loop.i2fMin === row.metric.loop.i2fMax ? String(row.metric.loop.i2fMin) : row.metric.loop.i2fMin + "-" + row.metric.loop.i2fMax : "n/a";
	const weights = String(FORMATS[row.format].weights);
	const measured = display(row.medianUnitUs, 4);
	const eta = display(row.eta, 3);
	const error = display(row.error, 1) + (Number.isFinite(row.error) ? "%" : "");
	console.log("| " + row.format + " | " + weights + " | " + instructionCount + " | " + i2f + " | " + measured + " | " + eta + " | " + error + " | " + row.train + "/" + row.held + " |");
}
console.log("");
const allError = median(heldNodeErrors);
console.log("Supported held-out nodes: " + predictedNodes + "/" + nodes.filter((node) => !node.train).length + "; median absolute percentage error: " + display(allError, 1) + "%; threshold: 25%.");
console.log("Phase nodes without a matching shape: " + unmatchedPhases + "; non-packed phases: " + nonPackedPhases + "; mixed-format nodes: " + mixedNodes + "; mixed nodes without a valid row split: " + unsplittableMixedNodes + ".");
console.log("Cached artifact variants: " + [...kernelMetrics].map(([format, metric]) => format + "=" + metric.variants).join(", ") + ".");
if (!Number.isFinite(allError) || allError > 25) process.exitCode = 1;
