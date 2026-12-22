-- layer(32) . norm(rms) . layer(1) . scale(1/1024) under AdamW, 256 rows of 4 inputs, independent of Recipe.
-- The starting weights come from Recipe's generator (next_weight) with the same seed.
-- arg: format of the weights, format of the activations, seed, lowest input. Inputs step by 0.5; -0.75 is symmetric around zero.
local wide = function(v) return v end
local function fp32(v) return (string.unpack("<f", string.pack("<f", v))) end
local function narrow(shift)
	local half, mask = (1 << (shift - 1)) - 1, ~((1 << shift) - 1)
	return function(v)
		local bits = string.unpack("<I4", string.pack("<f", v))
		return (string.unpack("<f", string.pack("<I4", (bits + half + ((bits >> shift) & 1)) & mask & 0xFFFFFFFF)))
	end
end
local formats = { fp64 = wide, fp32 = fp32, fp16 = narrow(13), bf16 = narrow(16) }
local W, A, seed, lowest_input = formats[arg[1]], formats[arg[2]], math.tointeger(tonumber(arg[3])), tonumber(arg[4])
local state = seed
local function draw(scale)
	state = state * 6364136223846793005 + 1442695040888963407
	return ((state >> 11) / 9007199254740992.0 * 2.0 - 1.0) * scale
end
local N, R, S, eps, rate = 32, 256, 1 / 1024, 1e-5, 0.02
-- 1..128 first matrix by output row, 129..160 its bias, 161..192 the scales, 193..224 the last matrix, 225 its bias
local p, g, m, v = {}, {}, {}, {}
for i = 1, 225 do p[i] = 0; m[i] = 0; v[i] = 0 end
for i = 1, 160 do local w = draw(0.01 / math.sqrt(5)); if i <= 128 then p[i] = W(w) end end
for i = 161, 192 do p[i] = 1 end
for i = 193, 225 do local w = draw(0.01 / math.sqrt(33)); if i <= 224 then p[i] = W(w) end end
local xs, ts = {}, {}
for r = 0, R - 1 do local x, t = {}, 0; for c = 0, 3 do x[c + 1] = ((r >> (2 * c)) & 3) / 2 + lowest_input; t = t + x[c + 1] end; xs[r + 1] = x; ts[r + 1] = t * S end
local first, lowest, out = nil, math.huge, {}
local marks = { [200] = true, [400] = true, [800] = true }
local h, u, n = {}, {}, {}
for t = 0, 800 do
	local loss = 0
	for i = 1, 225 do g[i] = 0 end
	for r = 1, R do
		local x, sq = xs[r], 0
		for k = 1, N do local at = (k - 1) * 4; h[k] = A(p[at + 1] * x[1] + p[at + 2] * x[2] + p[at + 3] * x[3] + p[at + 4] * x[4] + p[128 + k]); sq = sq + h[k] * h[k] end
		local inv, y = A(1 / math.sqrt(sq / N + eps)), p[225]
		for k = 1, N do u[k] = A(h[k] * inv); n[k] = A(u[k] * p[160 + k]); y = y + p[192 + k] * n[k] end
		local e = A(y) * S - ts[r]; loss = loss + e * e / R
		local d, proj = 2 * e * S / R, 0
		g[225] = g[225] + d
		for k = 1, N do local a = d * p[192 + k]; g[192 + k] = g[192 + k] + d * n[k]; g[160 + k] = g[160 + k] + a * u[k]; proj = proj + a * p[160 + k] * u[k] end
		for k = 1, N do
			local a, at = inv * (d * p[192 + k] * p[160 + k] - u[k] * proj / N), (k - 1) * 4
			g[128 + k] = g[128 + k] + a
			for c = 1, 4 do g[at + c] = g[at + c] + a * x[c] end
		end
	end
	first = first or loss; lowest = math.min(lowest, loss)
	if marks[t] then local b = 0; for i = 129, 160 do b = math.max(b, math.abs(p[i])) end; out[#out + 1] = string.format("%d:%.6f(bias %.1e)", t, lowest / first, b) end
	for i = 1, 225 do
		m[i] = 0.9 * m[i] + 0.1 * g[i]; v[i] = 0.999 * v[i] + 0.001 * g[i] * g[i]
		p[i] = W(p[i] - rate * ((m[i] / (1 - 0.9 ^ (t + 1))) / (math.sqrt(v[i] / (1 - 0.999 ^ (t + 1))) + 1e-8) + 0.01 * p[i]))
	end
end
print(string.format("plateau outside inputs=%s.. weights=%s activations=%s seed=%d lowest %s", arg[4], arg[1], arg[2], seed, table.concat(out, " ")))
