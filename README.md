# recipe

GPU/CPU ML training and inference in Rust.

**Devices**

```bash
recipe run train.rs --cfg recipe --device amd0.cpu.archy:nv7.nv8 --ctx 4096 -p "text"
```

```bash
recipe run rnj-1.rs --device cpu.cpu --ctx 128 "Hello"  // the processor as two dies, each with its share of the threads
recipe rnj-1.rs --device archy:nv6.nv7 export           // rnj-1.die0.nv6.(ll|ptx|tsv), rnj-1.die1.nv7.(ll|ptx|tsv)
```

`export` runs the script up to its placement and writes every die's program:
its LLVM IR, the object its device loads (`so`, `hsaco`, `ptx` or `cubin`), and the table
of its nodes in execution order.

```bash
recipe run train.rs                                 // a free GPU, or the turn for one
recipe run train.rs --device amd0                   // this GPU of this machine at once
recipe run train.rs --device archy:0000:05:00.0     // the GPU at this address on the bus of archy
```

A run without `--device` takes a free GPU from the placement service of the
machine, `nates-dsh.sock` in the runtime directory. Recipe reads the memory of
the run from its model and data and asks for the fewest GPUs that hold it: on this
machine first, then on any other, then in the order of those who wait. The GPU
stays with the run until it ends. A GPU of this machine that the service does not
list is taken at once. `DSH_GPUS` names the GPUs of a run that a job scheduler
starts. Without the service the run takes the GPU of its own machine.

The AMD backend supports discrete GPUs only and requires gfx8 or newer. AMD APUs and integrated GPUs are unsupported.

Install the matching `recipe` and `librecipe.rlib` together. The library embeds
the native LLVM templates for the compiled devices. A model can run after the
build directory is removed. Set `RECIPE_TEMPLATE_ROOT` only to override the
templates with matching `.ll` files from another directory.

## Script dependencies

```rust
//! ```cargo
//! [dependencies]
//! serde_json = "1"
//! ```
use recipe::*;

fn main() {
	let config: serde_json::Value = serde_json::from_str(r#"{"width":32}"#).unwrap();
	let model = recipe.model().layer(config["width"].as_u64().unwrap() as usize);
}
```

```bash
recipe run model.rs --device archy:cpu
```

The leading `cargo` doc block contains Cargo dependency tables. Recipe links the
installed `recipe` library; no `recipe` dependency is needed in the block. Cargo
stores dependencies and a per-script lockfile under `$CARGO_HOME/recipe-scripts`
(`~/.cargo/recipe-scripts` by default). Path dependencies use absolute paths.
Scripts without a dependency block compile directly with `rustc`.

## **Data**

```rust
let data = recipe.data("measurements/")
	.target(["temperature"])
	.norm(z_score)
	.split(0.8);
```

```rust
let data = recipe.data(["model.gguf", "rows.csv"]).target("next");
```

```rust
data("path or file"|auto)
	.set("additional")
	.test("test set")
	.include([features])|exclude([features])
```

## **Model**

```rust
let model = recipe.model()
	.conv(16, 5).pool(64).gelu()
	.layer(32).gelu()
	.layer(1)
	.loss(mae);
```

`conv(filters, kernel).int(8)` accepts windows of any positive width that fits the input. Inference quantizes each activation group in the window, multiplies signed bytes from the Q8_0 checkpoint and accumulates integer products up to each scale boundary. Training follows the precision table's `train` setting.

```rust
frozen.blck.atvn.prec = block
	│      │    │    └─ precision it computes in
	│      │    └────── activation maps in written order
	│      └─────────── ""
	└────────────────── frozen qualifier
```

```rust
let model = recipe.model()
	.embed(tokenizer.ggml.tokens, gemma3.embedding_length).fp(16)
	.layer(gemma3.feed_forward_length).int(4).gelu().fp(16)
	.layer(gemma3.embedding_length).int(8)
	.layer(tokenizer.ggml.tokens).int(8);

recipe.train().run(&model, &data);
recipe.infer().run(&model, &data);
```

```rb
attn(heads).int(8)
	.kv(kv_heads).fp(16)
	.qk(rms).fp(16)
	.rope(neox, head_width, rope_base)
	.yarn(factor, original_context, fast, slow).fp(32)
```

```rust
let attention = recipe.model()
	.delta(48, 4).keys(16, 128).values(128)
	.delta_norms(l2, rms)
	.delta_activations(Activation::Silu, Activation::Sigmoid)
	.delta_gates(Activation::Softplus, Activation::Sigmoid)
	.norm(rms);
let gate = HyperGate {
	read: recipe.model().no(bias).norm(rms).layer(320).scale(0.25).silu().layer(4 * qwen35.embedding_length).sigmoid(),
	write: recipe.model().no(bias).norm(rms).layer(4).scale(0.25).sigmoid().scale(2.0),
	mean: 0.25,
};
let model = recipe.model()
	.e(qwen35.attention.layer_norm_rms_epsilon)
	.embed(tokenizer.ggml.tokens, qwen35.embedding_length)
	.hyper_gate(4, &attention, gate);
```

```rust
	conv(filters, kernel)
	dconv(kernel)
		.dilate(steps)
	rnn(hidden)
	gru(hidden)
	lstm(hidden)
	delta(heads, kernel)
		.keys(count, width)
		.values(width)
		.delta_norms(l2, rms)
		.delta_activations(convolution, output)
		.delta_gates(decay, write)
	perc(width)
	glu(hidden, activation)
	ple(&ngram).ple_math(PleMath {
		key_norm: BlockNormalization::Rms, query_norm: BlockNormalization::Rms,
		output_norm: BlockNormalization::Rms,
		gate: PleGate::signed_root_sigmoid(1e-6, true), convolution: Activation::Silu,
	})
	estimators:
		svm()
		bayes()
	trees:
		cbst(trees)
		xgbst(trees)
		lgbm(trees)
	attention:
		attn(heads)
		attn_heads(heads) // head plane for a block product before the output layer
			.width(d)
			.head(width)
			.kv(heads).fp(...)
			.window(positions)
			.qk(rms|l2)
			.rope(neox|sections([...])|interleaved([...]), dims, base)
			.yarn(factor, og_ctx, b_fast, b_slow)
			.index(heads, width, block, keep)
				.score(rms|l2, dims)
atvn:
	relu()
	leak()
	sigmoid()
	tanh()
	selu()
	gelu()
	silu()
	elu()
	prelu()
	cos()
	sqrt()
	exp()
	log()
	ln()
	huber()
	tan()
	scale(factor)
	e(value)
	norm(batch|layer|rms|l2)
feature reduction:
	pool(size)
	kmeans(clusters)
	knn(neighbors)
loss:
	.loss(mse|rmse|huber|mae|bce|ce|focal)
exclude:
	.no(bias)
prec:
	.fp(8|16|32|64)
	.int(4|8|16|32)
	.bf(16)
	.tf(32)
```

**compositions**
```rust
	block * block  // f(x) * g(x) = z
	block + block  // f(x) + g(x) = z
	.res([blocks]) // f(x) + x = y
	.recur([blocks]])
	.ensemble([blocks])
	.moe(topk, [blocks])
	.hyper(lanes, &branch, mean)
	.hyper_gate(lanes, &branch, HyperGate { read, write, mean })
```

```rust
let expert = [
	layer(640).silu() * layer(640),
	layer(2560),
];
let routed = moe(10, [expert; 512]);
let shared = expert * layer(1).sigmoid();
let combined = routed + shared;
```

```rust
let experts = recipe.model().gguf_moe(256, 8, 512, Activation::Silu, Scoring::Softmax, true,
	SharedExpert::Gated { count: 1, gate: Activation::Sigmoid }, 1.0, false);
```

## **Train**

```rust
recipe.train()
	.lr(0.0001)
	.stop(0.1)
	.epochs(100000)
	.save("model.ogdl")
	.run(&model, &data);
```

A GGUF file in the data sources binds the model's weights, and the table sources supply the rows. A target width that differs from the model's output adds a projection with random weights.

---

chopping block boundry welcome to sloptown:

---

```rust
train()
	.lr(rate)
	.stop(loss)
	.epochs(count)
	.seed(value)
	.optimizer(adamw)
	.save(path)|.resume(path)
	.rat(history|rolling|online|learned|full, command)
	.target(value)
	.repeat(penalty, window)
	.log([run, time, epoch, r2, loss, blck, tile, score, choices, window]|all|dev)
	.run(&model, &data)
all:
	run, time, epoch, r2, loss, blck, score, choices, window
dev:
	all, tile
```

## **RAT**

```rust
	.loss(mae|mse|...)|.loss(&evaluator)
```

```rust
let evaluator = recipe.model().layer(16).gelu().layer(1).loss(mse);
let proposer = recipe.model().layer(1).loss(&evaluator);
recipe.train().epochs(n).rat(online, "./command").target(0).run(&proposer, &recipe.data(auto));
```

```
<- reset | choose a=v,... | close
-> state s=v,...
	actions a,...
	choice v,...
	ready
-> score v
```

## **Infer**

```rust
let report = recipe.infer().chat([time, pp, tg, input, out, cached]).run(&model, &data);
let prediction = recipe.predict("model.ogdl", &input);
```

```rust
infer()
	.tokens(count)
	.mtp(path)
	.chat(text|[time, pp, tg, input, out, cached, mtp])
	.log([chat, debug, hc_values])
	.run(&model, &data)
predict(path, &input)
tokenizer.encode(text)|tokenizer.decode(&ids)|tokenizer.stop_ids()
sampler()
	.temperature(value)|.top_k(count)|.top_p(mass)|.min_p(ratio)|.repeat(penalty, window)|.seed(value)
	.sample(&logits, &previous)
decode(path, &prompt, &mut sampler, &stop, budget)
infer_ids(path, &[&ids])
serve(path, address, requests)
place(path, &[blocks])
	.decode(&prompt, &mut sampler, &stop, budget)
	.serve(address, requests)
	.clear()
	.split()[]|.resident_bytes()[]|.moved_bytes()
	.memory()[]
```

```rust
let report = recipe.infer().score().run(&model, &data);
let score = report.score.as_ref().unwrap();
score.tokens[] // id, piece, logprob, rank
score.words[] // text, tokens, logprob
score.logprob|score.tokens.len()|score.perplexity
recipe.infer().score_ids(&ids).run(&model, &data)
```

Score the same text twice to compare two runs: another device, precision profile, placement, weight format, or build. The first run records every position's logits, and the second reports its distance from them.

```sh
RECIPE_REFERENCE_WRITE=/path/reference.bin RNJ_PROMPT_FILE=text.txt RECIPE_SCORE=1 recipe run rnj-1.rs --device cpu
RECIPE_REFERENCE=/path/reference.bin RNJ_PROMPT_FILE=text.txt RECIPE_SCORE=1 recipe run rnj-1.rs --device cpu --cfg llamacpp
```

```rust
let comparison = score.comparison.as_ref().unwrap();
println!("{comparison}");
comparison.(kl|pearson|spearman|max_abs|max_relative).(mean|median|p99|min|max)
comparison.(top1|top5|relative_max|relative_p99|growth)
comparison.(logprob|reference_logprob|perplexity|reference_perplexity)
comparison.positions[].(kl|pearson|spearman|max_abs|max_relative|top1|top5|logprob|reference_logprob)
comparison.buckets(rows)[].(first|last|kl|pearson|relative|max_relative|top1)
comparison.ok()|comparison.failures[]
```

`max_relative` divides the largest logit error at a position by the reference's logit range there. `growth` is the rise of a line fitted through it from the first position to the last. `ok()` is false when an error exceeds `logit-error-bound`, or when the growth exceeds `logit-error-growth` over at least `logit-error-growth-positions` positions.

Another program can write the reference. All numbers are little-endian:

```text
"RCPREF01" | u32 version = 1 | u32 vocabulary | u64 positions
per position: u64 index | u32 id of the largest logit | f64 logits[vocabulary]
```

For a short rnj-1 text, compare with llama.cpp's CPU attention using FP16 KV. The `llamacpp-kv` profile rounds the running value sum after each rescale and addition. The regular `llamacpp` profile keeps the accumulator wide.

```sh
RECIPE_INPUT=model.gguf RNJ_PROMPT_FILE=text.txt RECIPE_SCORE=1 recipe run rnj-1.rs --device cpu --cfg llamacpp-kv --ctx 128
```

## GGUF tensors

An ordered plan supplies every weighted node directly, including transformed planes. `infer`, `decode`, and `place_bound` use the supplied graph and plan.

```rust
let file = recipe.gguf(path);
let decay = file.tensor("blk.0.ssm_a").unwrap();
let plan = file.plan()
	.table(file.tensor("token_embd.weight").unwrap())
	.node(&[query, key, value])
	.node(&[]).values(decay, file.values(decay).unwrap().iter().map(|a| (-a).ln()).collect());
let prediction = file.infer(&model, &plan, &input, channels);
let placed = file.place_bound(&model, &plan, positions, &[]);
```

`table` binds a mapped embedding by path. `tensor.rows(first, count).every(period)` selects periodic row views. `attention_from` names rotary factors; `attn(heads).window(positions)` selects the sliding window. `node(&[])` starts a node whose planes are all transformed; `values` appends a transformed plane to that node.

A script names the file tensors a block reads. A delta block names its nine, an attention block its projections, biases, scales, rotary factors and indexer, a mixture-of-experts block its router, expert banks, selection bias and shared expert, a hyper-connection block its gate projections and head mixer, a per-layer embedding block its projections, scales and taps, and a normalization its scale and, for `norm(layer)`, its bias.

`norm(layer)` learns one scale and one bias per channel. A missing scale starts at one and a missing bias starts at zero. The file can set the denominator epsilon with `attention.layer_norm_epsilon`. A script can override it with `.e(...)`.

```rust
let delta = recipe.model().delta(heads, kernel).keys(key_heads, state).values(state)
	.delta_norms(l2, rms).delta_activations(Activation::Silu, Activation::Silu).delta_gates(Activation::Softplus, Activation::Sigmoid)
	.delta_from(DeltaTensors::block(layer));
model = model.res([norm(rms).scale_from("blk.0.attn_norm.weight"), Block::from(delta).norm(rms).scale_from("blk.0.post_attention_norm.weight")]);
```

```rust
DeltaTensors { alpha, beta, decay_bias, decay, qkv, conv, norm, gate, out }
DeltaTensors::block(layer)
binding.listing()
```

```rust
let attention = recipe.model().attn_heads(heads).kv(kv).head(width).qk(rms).rope(neox, dims, base)
	.attention_from(AttentionTensors::block(layer));
model = model.res([norm(rms).scale_from("blk.3.attn_norm.weight"), Block::from(attention * gate), layer(width)]);
```

```rust
AttentionTensors { q, k, v, q_bias, k_bias, v_bias, q_norm, k_norm, factors, out, indexer }
IndexerTensors { q_proj, k_proj, q_norm, k_norm }
```

```rust
let experts = recipe.model().gguf_moe(count, used, hidden, Activation::Silu, Scoring::Softmax, true, shared, 1.0, false)
	.moe_from(MoeTensors::block(layer));
```

```rust
MoeTensors { router, selection_bias, gate, up, down, shared }
SharedTensors { gate_input, gate, up, down }
```

```rust
model = model.hyper_gate(lanes, &branch, gate).hyper_from(HyperTensors::mixer(layer, "attn"));
model = model.hyper_head_from(HyperTensors::head()).layer(vocabulary);
model = model.ple(&table).ple_math(math).ple_from(PleTensors::block(layer));
```

```rust
HyperTensors { norm, down, up, inject }
PleTensors { key, norm_key, norm_query, value, norm_conv, conv }
```

## Terminal chat and remote execution

```bash
recipe run rnj-1.rs --device archy:nv6.nv7 --ctx 128 "Hello"
```

## GGUF statistics

```bash
recipe stats model.gguf
recipe keys model.gguf
recipe conventions model.gguf
```

GGUF tensor pairing, feed-forward and expert activations, expert routing, delta math, and per-layer embedding math come from the named `[architecture.<name>]` section in `Cargo.toml`. A new architecture needs an explicit `rope-pairs` value (`halves` or `neighbours`). Models with feed-forward or expert blocks name `feed-forward-activation` or `expert-activation`. An expert model also names `expert-scoring` (`softmax` or `sigmoid`) and `expert-renormalize`; declared GGUF metadata overrides those two manifest choices. Gated-delta models name `delta-convolution`, `delta-output`, `delta-qk-norm`, and `delta-value-norm`; per-layer embedding models name their three `ple-*-norm` fields, convolution activation, gate, floor, and width scaling. Sliding-window models whose files omit them name `global-attention-period` and `sliding-rope-base`. Unknown names fail instead of taking another architecture's defaults.

Each row declares its tensor layout with `attention-gate`, `attention-projection`, `ffn-projection`, `qk-norm`, `rope-factors`, `attention-bias`, `values-from-keys`, `attn-pre-norm`, `attn-post-norm`, `ffn-pre-norm`, `ffn-post-norm`, `layer-output-scale`, `output`, `output-norm`, `selection-bias`, `decay-bias` and `indexer-score-norm`. A dash means the architecture lacks that block. Only `rope-factors`, `layer-output-scale` and `output` allow `optional`. Run `recipe conventions model.gguf` to compare the declarations with the file header. The command exits 1 on disagreement. Model construction requires every declared tensor and checks its shape.

## Dataset schema

```bash
recipe schema probe measurements/ > proposal.json
recipe schema check proposal.json answers.json schema.json --jev http://127.0.0.1:18464/v1/systemone
recipe schema finalize proposal.json answers.json schema.json
```

`check` uses `curl` to send one active question at a time to a local Jev endpoint. Add `--model name` to select a model other than `jev-1.13`. Each request contains counts, dimensions, type evidence, and previous answers. It excludes column snippets and inactive questions. The command validates the categorical answers, writes the answers and loader schema, and prints one `id choice probability` line per question.

The proposal, answers, and schema must name distinct files. The command rejects paths that differ only by letter case, including when the files do not exist yet.

Column `snippets` contain the first, middle, and last row, with a zero-based `row`, up to 64 UTF-8 bytes of `text`, and the full value length in `bytes`. Empty tables have no snippets.

The answers file names one choice for each question on the active branch:

```json
{"schema_version":1,"status":"ok","answers":[{"id":"parse","choice":"table","probability":0.99}]}
```

A SQLite file uses the `sqlite_table` parse path. The answers name one table and its feature types:

```json
{"id":"sqlite_table","choice":"samples"}
```

A SQLite file in WAL mode is read with the committed frames of its `-wal` file laid over the main file, and a row longer than its page is read through its overflow pages.

The probe records each WAV file's sample rate and frame count, and an `envelope`: 16 hexadecimal digits, one per span of the samples, ranked by mean amplitude from `0` (quietest) to `f` (loudest).

```rust
let data = recipe.data("measurements/").schema("schema.json").target(["temperature"]);
```

## Precision and reference checks

```toml
[precision]
default-config = "recipe"

[precision.<name>]
sum|embed|attn|rope|atvn|norm|res = "int4"|"int8"|"int16"|"int32"|"fp8"|"fp16"|"bf16"|"tf32"|"fp32"|"fp64"
acc|<kind>-acc = "fp32"|"fp64"
train = "fp16"|"bf16"|"fp32"|"fp64"
fp8 = "e4m3"|"e5m2"
rope-angle = "direct"|"chain"
attn-softmax = "full"|"online"|"online-kv"
math = "portable"|"libm"
gelu-table = "none"|"fp16"
exact-cpu = true|false
tolerance = 0.05
step = 32

[storage.<name>]
kv = "fp8"|"fp16"|"bf16"|"fp32"
fp8 = "e4m3"|"e5m2"
```

Integer checkpoints train in fp32 when the table omits `train`.
A precision table can start with `extends = "name"` to inherit an earlier table and override individual settings.
The `stored` profile uses fp32 keys and values to compare pretrained logits with the first training forward. Its KV cache uses twice the bytes of the default `recipe` profile's fp16 cache.

```bash
RECIPE_REFERENCE_WRITE=/path/reference.bin recipe run model.rs --device archy:nv0
RECIPE_REFERENCE=/path/reference.bin recipe run model.rs --device archy:nv0
```

## Reporting

```rust
let trained = recipe.train().run(&model, &data);
let report = recipe.infer().chat([time, pp, tg, input, out, cached]).run(&model, &data);
println!("loss {} r2 {}", trained.fnl.loss, trained.fnl.r2);
println!("prediction {:?} tok/s {}", report.prediction, report.tg());
println!("dead {} buffers {} bytes", report.dead_buffers, report.dead_bytes);
println!("reference {:?}", report.reference);
for operation in &report.operations {
	println!("{} {} {:?} {:?}", operation.node, operation.operation, operation.fingerprints, operation.cache_fingerprints);
}
println!("{}", model.memory(&data, 32768));
```

```rust
let report = recipe.infer()
	.log([log::metadata, log::tensors, log::ngram])
	.chat([infer::time, infer::metadata, infer::tensors, infer::ngram])
	.run(&model, &data);
println!("GGUF metadata {}", report.gguf.metadata.len());
println!("GGUF tensors {}", report.gguf.tensors.len());
if let Some(table) = &report.gguf.ngram {
	println!("{} {:?}", table.table.name, table.table.shape);
	println!("head offsets {:?}", table.head_offsets);
}
```

```rust
report.*
	tensors[].*
		(name|device|block|node|row_start|shape|input_window|dtype|bytes)
	(load|compile).seconds()
	path
	(formats|memory|links|aot|tiles|grids)[]
	llvm.(instructions|intrinsics)[]
infer().run().peak_resident_bytes  // Process high-water mark on Linux, None when unavailable
train().run().*
	(itl|fnl).*
		(loss|r2)
		predictions[]
		rat.(eval|pred).(r2|reward)
	(loss|r2)[][]
	predictions[][][]
	rat.(eval|pred).(r2|reward)[][]
	(initial_loss|final_loss|r2|epoch_seconds)()
	(initial_predictions|predictions)()[]
	(evaluator_r2|validation_r2|predicted_reward|measured_reward)()
	tile()[]
	rows
infer().run().*
	gguf.*
		metadata[] (key, value)
		tensors[].(name|shape|kind|offset|bytes)
		ngram?.(table|ngram_size|heads_per_ngram|layer|kernel|head_offsets|head_vocab_sizes)
	(pp|tg)()
	time.seconds()
	prediction
	(input_ids|output_ids|logits)[]
	(input|out|cached|reply_limit)
	mtp.(drafted|accepted|verifications)
	(context|requests)
	history[].*
		(time|prediction|input_ids|output_ids|logits|input|out|cached|reply_limit|mtp|reference|operations|tensors)
	(dead_buffers|dead_bytes)
	reference.*
		(steps|worst)
		flips[]
			(step, reference, actual, gap)
		failures[]
			(step, message)
	operations[].*
		(device|model|block|node|operation)
		(begin|end|positions|ticks|seconds)
		(fingerprints|cache_fingerprints|cache_channel_fingerprints)[]
			(position, fingerprint)
decode().*
	(ids|logits)[]
	(cached|prefill_seconds|generation_seconds)
	mtp.(drafted|accepted|verifications)
	reference.(steps|worst|flips[]|failures[])
model.memory(&data, positions).*|place().memory()[].*
	(device|input|weights|values|contexts|scratch|dead|dead_buffers|total())
```

## Approved

```rust
.rope(neox|pairs, dims, base)
```

## Proposed

```rust
.yarn(factor, og_ctx, b_fast, b_slow).scale(direct|chain)       // .yarn(factor, og_ctx, b_fast, b_slow)

delta(heads, kernel)
	.keys(count, width)
	.qk(l2|rms)
	.delta_gates(softplus, sigmoid)

let attention = recipe.model().attn_heads(heads).kv(kv).head(head);
let gate = recipe.model().no(bias).layer(heads * head).sigmoid();
let model = recipe.model().block(attention * gate).layer(width);

hyper(lanes, &branch, mean)
hyper_gate(lanes, &branch, HyperGate { read, write, mean })

moe(topk, [experts])                                            // moe(topk, [blocks])
	.route(softmax|sigmoid)
	.renorm()

ple(&ngram).ple_math(PleMath { key_norm, query_norm, output_norm, gate, convolution })
	.silu()

mtp([blocks])                                                   // .mtp(path)
	.file(path)
```
