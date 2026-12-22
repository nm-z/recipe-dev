-- Dumps the per-layer embedding of a GGUF from llama.cpp: the table rows of each
-- token, the stream before the block, the gate, the gated value, the convolution
-- output and the stream after it. The graph stops there, so no later layer is read.
-- luajit ple-reference.lua LIBRARIES MODEL OUT THREADS
local ffi = require("ffi")
local libraries, model_path, out, threads = arg[1], arg[2], arg[3], tonumber(arg[4])
ffi.cdef[[
typedef struct llama_model llama_model; typedef struct llama_context llama_context; typedef struct llama_memory_i * llama_memory_t;
struct ggml_tensor { int type; void * buffer; int64_t ne[4]; size_t nb[4]; int op; int32_t op_params[16]; int32_t flags; struct ggml_tensor * src[10]; struct ggml_tensor * view_src; size_t view_offs; void * data; char name[64]; void * extra; char padding[8]; };
typedef bool (*eval_callback)(struct ggml_tensor * t, bool ask, void * user);
struct llama_batch { int32_t n_tokens; int32_t * token; float * embd; int32_t * pos; int32_t * n_seq_id; int32_t ** seq_id; int8_t * logits; };
struct llama_model_params { void * devices; const void * tensor_buft_overrides; int32_t n_gpu_layers; int split_mode; int load_mode; int lazy_mode; int32_t main_gpu; const float * tensor_split; void * progress_callback; void * progress_user; const void * kv_overrides; bool vocab_only, check_tensors, use_extra_bufts, no_host, no_alloc, load_mtp; };
struct llama_context_params { uint32_t n_ctx, n_batch, n_ubatch, n_seq_max, n_rs_seq, n_outputs_max, n_outputs_max_per_seq; int32_t n_threads, n_threads_batch;
	int ctx_type, rope_scaling_type, pooling_type, attention_type, flash_attn_type;
	float rope_freq_base, rope_freq_scale, yarn_ext_factor, yarn_attn_factor, yarn_beta_fast, yarn_beta_slow; uint32_t yarn_orig_ctx;
	eval_callback cb_eval; void * cb_eval_user_data; int type_k, type_v; size_t moe_cache_size; float moe_cache_cpu_share; const char * kv_offload_dir; void * abort_callback; void * abort_callback_data;
	bool embeddings, offload_kqv, no_perf, op_offload, swa_full, kv_unified; void * samplers; size_t n_samplers; struct llama_context * ctx_other; };
void ggml_backend_load_all_from_path(const char * dir);
void llama_backend_init(void); void llama_numa_init(int numa);
struct llama_model_params llama_model_default_params(void); struct llama_context_params llama_context_default_params(void);
llama_model * llama_model_load_from_file(const char * path, struct llama_model_params params);
llama_context * llama_init_from_model(llama_model * model, struct llama_context_params params);
llama_memory_t llama_get_memory(const llama_context * ctx); void llama_memory_clear(llama_memory_t mem, bool data);
struct llama_batch llama_batch_get_one(int32_t * tokens, int32_t n); int32_t llama_decode(llama_context * ctx, struct llama_batch batch);
struct ggml_type_traits { const char * type_name; int64_t blck_size; int64_t blck_size_interleave; size_t type_size; bool is_quantized; void (*to_float)(const void * x, float * y, int64_t k); void * from_float_ref; };
const struct ggml_type_traits * ggml_get_type_traits(int type);
]]
local base = ffi.load(libraries .. "/libggml-base.so.1", true)
local ggml = ffi.load(libraries .. "/libggml.so.1", true)
local llama = ffi.load(libraries .. "/libllama.so.1", true)
jit.off()

-- PLE_EVERY=1 also dumps every other named step of layer 0.
local every = os.getenv("PLE_EVERY") == "1"
local run, stopped, conv
local function save(name, t)
	if every and ((t.type ~= 0 and t.type ~= 26) or t.nb[0] ~= 4 or t.ne[3] ~= 1) then io.write(run, " ", name, " is left out\n") return end
	assert((t.type == 0 or t.type == 26) and t.nb[0] == 4, name .. " holds no whole 4-byte rows")
	local f = assert(io.open(("%s/%s.%s.%s"):format(out, run, name, t.type == 0 and "f32" or "i32"), "ab"))
	local bytes, length = ffi.cast("const char *", t.data), tonumber(t.ne[0]) * 4
	for c = 0, tonumber(t.ne[2]) - 1 do for b = 0, tonumber(t.ne[1]) - 1 do f:write(ffi.string(bytes + b * t.nb[1] + c * t.nb[2], length)) end end
	f:close()
	io.write(("%s %s [%d,%d,%d,%d]\n"):format(run, name, tonumber(t.ne[0]), tonumber(t.ne[1]), tonumber(t.ne[2]), tonumber(t.ne[3])))
end
local wanted = { ["ple_embd"] = true, ["l_last-0"] = true, ["ple_gate-1"] = true, ["ple_gated_value-1"] = true, ["ple_conv_out-1"] = true }
-- The steps of layer 0, in the order of the graph; the attention and the expert branch share the mixer's names.
for _, name in ipairs { "hc_inject", "hc_mixed", "hc_combine", "linear_attn_out", "final_output", "ffn_moe_topk", "ffn_moe_out", "ffn_shexp_gated" } do wanted[name .. "-0"] = true end
local seen, weights = {}, {}
-- The first and the last row of every weight of the two layers as ggml decodes them.
local function weight(t)
	local name = ffi.string(t.name)
	if weights[name] or not name:find("^blk%.%d+%.[%w_.]+$") or t.data == nil then return end
	weights[name] = true
	local width, rows = tonumber(t.ne[0]), tonumber(t.ne[1] * t.ne[2])
	local values, f = ffi.new("float[?]", width), assert(io.open(out .. "/weight." .. name .. ".f32", "wb"))
	for _, row in ipairs { 0, rows - 1 } do
		local at = ffi.cast("const char *", t.data) + row * t.nb[1]
		if t.type == 0 then ffi.copy(values, at, width * 4) else base.ggml_get_type_traits(t.type).to_float(at, values, width) end
		f:write(ffi.string(values, width * 4))
	end
	f:close()
end
local function final(t)
	local add = t.src[1]
	return conv ~= nil and add ~= nil and add.src[1] == conv
end
local callback = ffi.cast("eval_callback", function(t, ask)
	if stopped then return ask end
	local name = ffi.string(t.name)
	if ask then
		for i = 0, 9 do if t.src[i] ~= nil then weight(t.src[i]) end end
		if name == "ple_conv_out-1" then conv = t end
		return wanted[name] == true or (every and name:find("%-0$") ~= nil) or final(t)
	end
	if final(t) then
		save("ple_out", t)
		stopped = true
		return false
	end
	if name == "ple_embd" then
		local rows = t.src[0].src[1]
		assert(rows.type == 26, "row numbers are not i32")
		local f = assert(io.open(("%s/%s.rows.txt"):format(out, run), "a"))
		local values, heads = ffi.cast("int32_t *", rows.data), 16
		for token = 0, tonumber(rows.ne[0]) / heads - 1 do
			local line = {}
			for head = 0, heads - 1 do line[head + 1] = values[token * heads + head] end
			f:write(table.concat(line, " "), "\n")
		end
		f:close()
	elseif name == "l_last-0" then
		save("ple_in", t)
		return true
	end
	local step = name:match("^(.*)%-0$")
	if step then
		seen[step] = (seen[step] or 0) + 1
		save(step .. "." .. seen[step], t)
	else
		save((name:gsub("%-1$", "")), t)
	end
	return true
end)

llama.llama_backend_init()
ggml.ggml_backend_load_all_from_path(libraries)
llama.llama_numa_init(1)
local mp = llama.llama_model_default_params()
io.write(("defaults: layers %d load %d lazy %d extra %s\n"):format(mp.n_gpu_layers, mp.load_mode, mp.lazy_mode, tostring(mp.use_extra_bufts)))
mp.n_gpu_layers, mp.load_mode, mp.lazy_mode, mp.use_extra_bufts, mp.load_mtp = 0, 1, 2, false, false
local model = llama.llama_model_load_from_file(model_path, mp)
assert(model ~= nil, "model did not load")
local cp = llama.llama_context_default_params()
io.write(("defaults: ctx %d batch %d ubatch %d swa %s\n"):format(cp.n_ctx, cp.n_batch, cp.n_ubatch, tostring(cp.swa_full)))
cp.n_ctx, cp.n_batch, cp.n_ubatch, cp.n_threads, cp.n_threads_batch, cp.cb_eval = 64, 64, 64, threads, threads, callback
local context = llama.llama_init_from_model(model, cp)
assert(context ~= nil, "context did not start")
local plain = { 760, 3841, 13477, 37550, 33075, 888, 279, 15217, 5388, 11, 1179, 424, 68967 }
local ended = { 760, 3841, 13477, 37550, 33075, 248044, 279, 15217, 5388, 11, 1179, 424, 248044 }
local function decode(name, ids, chunks)
	run = name
	llama.llama_memory_clear(llama.llama_get_memory(context), true)
	local at = 1
	for _, count in ipairs(chunks) do
		stopped, conv, seen = false, nil, {}
		local tokens = ffi.new("int32_t[?]", count)
		for i = 0, count - 1 do tokens[i] = ids[at + i] end
		at = at + count
		local started = os.time()
		io.write(("%s %d tokens: code %d, stopped %s, %d s\n"):format(name, count, llama.llama_decode(context, llama.llama_batch_get_one(tokens, count)), tostring(stopped), os.time() - started))
		io.stdout:flush()
	end
end
decode("whole", plain, { 13 })
if not every then
	decode("split", plain, { 12, 1 })
	decode("ended", ended, { 13 })
end
os.exit(0)
