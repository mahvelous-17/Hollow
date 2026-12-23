--!strict
--[[
	Procedural textures for the Marrow Lash, generated on the client into
	EditableImages (no uploads needed, nothing to moderate, tiny download).

	  muscle     512x512  seamless striated crimson muscle: fibres, bellies,
	                      pale tendon streaks and bright branching veins
	  muscleN    512x512  matching tangent-space normal map (fibre relief)
	  muscleR    512x512  matching roughness map (wet, glossy crests)
	  hitburst   256x256  anime impact star (crimson / pink / white core)
	  wisp       256x256  cel flame lick for the aura
	  shockring  256x256  jagged ground ring with radial needles
	  speedlines 512x256  focus-line wedges for the screen overlay
	  arc        256x256  crescent slash (fallback if the uploaded arc fails)

	Same maths as tools/combat_textures.py (the PNG versions in assets/combat).
	Generation is spread over frames. If EditableImage is unavailable (for
	example the experience has the Mesh/Image API setting off), get() returns
	nil and callers fall back to plain parts.
]]

local AssetService = game:GetService("AssetService")

local TexGen = {}

local cache: { [string]: Content } = {}
local images: { [string]: EditableImage } = {}
local building: { [string]: boolean } = {}
local disabled = false

local TAU = math.pi * 2
local sin, cos, exp, sqrt, abs, floor, atan2 =
	math.sin, math.cos, math.exp, math.sqrt, math.abs, math.floor, math.atan2

local function clamp01(x: number): number
	return if x < 0 then 0 elseif x > 1 then 1 else x
end

local function wrapAngle(a: number): number
	return (a + math.pi) % TAU - math.pi
end

-- --------------------------------------------------------------- canvas
type Canvas = { w: number, h: number, r: buffer }

local function newCanvas(w: number, h: number): Canvas
	return { w = w, h = h, r = buffer.create(w * h * 4) }
end

--- Straight-alpha "over" composite of colour c (0..255) with coverage a (0..1).
local function over(cv: Canvas, x: number, y: number, cr: number, cg: number, cb: number, a: number)
	if a <= 0 then
		return
	end
	local o = (y * cv.w + x) * 4
	local b = cv.r
	local da = buffer.readu8(b, o + 3) / 255
	local oa = a + da * (1 - a)
	if oa <= 0 then
		return
	end
	local k = a / oa
	buffer.writeu8(b, o, floor(buffer.readu8(b, o) + (cr - buffer.readu8(b, o)) * k + 0.5))
	buffer.writeu8(b, o + 1, floor(buffer.readu8(b, o + 1) + (cg - buffer.readu8(b, o + 1)) * k + 0.5))
	buffer.writeu8(b, o + 2, floor(buffer.readu8(b, o + 2) + (cb - buffer.readu8(b, o + 2)) * k + 0.5))
	buffer.writeu8(b, o + 3, floor(oa * 255 + 0.5))
end

local function finish(name: string, cv: Canvas): Content?
	local ok, img = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(cv.w, cv.h) })
	end)
	if not ok or not img then
		disabled = true
		warn("[Hollow] EditableImage unavailable, combat textures fall back:", img)
		return nil
	end
	local ei = img :: EditableImage
	ei:WritePixelsBuffer(Vector2.zero, Vector2.new(cv.w, cv.h), cv.r)
	images[name] = ei
	local c = Content.fromObject(ei)
	cache[name] = c
	return c
end

-- yield every `rows` rows so a frame never stalls
local function breathe(y: number, rows: number)
	if y % rows == rows - 1 then
		task.wait()
	end
end

-- --------------------------------------------------------------- muscle
local function periodic(rng: Random, octaves: { { number } }): { { number } }
	local terms = {}
	for _, o in octaves do
		local fu, fv, amp = o[1], o[2], o[3]
		for _ = 1, 3 do
			table.insert(terms, { rng:NextInteger(-fu, fu), rng:NextInteger(-fv, fv), rng:NextNumber() * TAU, amp })
		end
	end
	return terms
end

local function buildMuscle(): (Content?, Content?)
	local N = 512
	local rng = Random.new(7)
	local warpTerms = periodic(rng, { { 2, 2, 1.0 }, { 3, 4, 0.5 } })
	local veins = {}
	for _ = 1, 3 do
		local v = {
			k = rng:NextInteger(1, 2),
			ph = rng:NextNumber() * TAU,
			c0 = rng:NextNumber() * TAU,
			branches = {},
		}
		for _ = 1, 3 do
			table.insert(v.branches, { bv = rng:NextNumber() * TAU, sgn = if rng:NextNumber() < 0.5 then -1 else 1 })
		end
		table.insert(veins, v)
	end

	local col = newCanvas(N, N)
	local height = table.create(N * N, 0) :: { number }
	local b = col.r
	for y = 0, N - 1 do
		local v = y / N * TAU
		-- per-row vein centres (they wander along v only)
		local centres = {}
		local branchRows = {}
		for i, vn in veins do
			local c = vn.c0 + 0.22 * sin(vn.k * v + vn.ph) + 0.1 * sin(5 * v + vn.ph * 2) + 0.05 * sin(9 * v + vn.ph * 3)
			centres[i] = c
			for _, br in vn.branches do
				local dv = wrapAngle(v - br.bv)
				if dv > 0 and dv < 0.6 then
					table.insert(branchRows, { c + dv * br.sgn * 0.8, 1 - dv / 0.6 })
				end
			end
		end
		local s2v = 1.3 * sin(2 * v)
		for x = 0, N - 1 do
			local u = x / N * TAU
			local warp = 0
			for _, t in warpTerms do
				warp += t[4] * sin(t[1] * u + t[2] * v + t[3])
			end
			warp /= 3.2
			local fib = (0.5 + 0.5 * sin(24 * u + 2.2 * warp + s2v))
				+ 0.6 * (0.5 + 0.5 * sin(41 * u + 2.2 * warp + s2v))
				+ 0.35 * (0.5 + 0.5 * sin(67 * u + 2.2 * warp + s2v))
			fib = (fib / 1.95) ^ 1.6
			local bund = 0.5 + 0.5 * sin(6 * u + 1.5 * warp)
			local shade = 0.35 + 0.45 * fib + 0.2 * bund
			local r = 38 + 72 * shade
			local g = 5 + 16 * shade
			local bl = 9 + 17 * shade
			local ten = clamp01((sin(3 * u + 0.8 * warp + 0.6) - 0.93) * 14) * 0.6
			r = r * (1 - ten) + 78 * ten
			g = g * (1 - ten) + 30 * ten
			bl = bl * (1 - ten) + 34 * ten
			local vein = 0
			for _, c in centres do
				local d = wrapAngle(u - c)
				if abs(d) < 0.08 then
					vein = math.max(vein, exp(-(d / 0.022) ^ 2))
				end
			end
			for _, br in branchRows do
				local d = wrapAngle(u - br[1])
				if abs(d) < 0.07 then
					vein = math.max(vein, exp(-(d / 0.02) ^ 2) * br[2])
				end
			end
			local vk = vein * 0.6
			r = r * (1 - vk) + 31 * vk
			g = g * (1 - vk) + 5 * vk
			bl = bl * (1 - vk) + 9 * vk
			local o = (y * N + x) * 4
			buffer.writeu8(b, o, floor(math.min(r, 255)))
			buffer.writeu8(b, o + 1, floor(math.min(g, 255)))
			buffer.writeu8(b, o + 2, floor(math.min(bl, 255)))
			buffer.writeu8(b, o + 3, 255)
			-- relief: fibres + bellies raised, veins slightly raised, tendons flat
			height[y * N + x + 1] = fib * 0.6 + bund * 0.9 + vein * 0.5 - ten * 0.3
		end
		breathe(y, 24)
	end
	local colour = finish("muscle", col)

	-- normal map from the height field (wrapping, so it tiles)
	local nm = newCanvas(N, N)
	local nb = nm.r
	local STRENGTH = 2.2
	for y = 0, N - 1 do
		local yu, yd = ((y - 1) % N) * N, ((y + 1) % N) * N
		local yr = y * N
		for x = 0, N - 1 do
			local xl, xr = (x - 1) % N, (x + 1) % N
			local dx = (height[yr + xr + 1] - height[yr + xl + 1]) * STRENGTH
			local dy = (height[yd + x + 1] - height[yu + x + 1]) * STRENGTH
			local inv = 1 / sqrt(dx * dx + dy * dy + 1)
			local o = (yr + x) * 4
			buffer.writeu8(nb, o, floor((-dx * inv * 0.5 + 0.5) * 255))
			buffer.writeu8(nb, o + 1, floor((dy * inv * 0.5 + 0.5) * 255))
			buffer.writeu8(nb, o + 2, floor((inv * 0.5 + 0.5) * 255))
			buffer.writeu8(nb, o + 3, 255)
		end
		breathe(y, 64)
	end
	local normal = finish("muscleN", nm)

	-- roughness: wet flesh. Raised fibres and bellies catch a glossy highlight,
	-- grooves stay duller; tendons are drier still.
	local rm = newCanvas(N, N)
	local rb = rm.r
	for y = 0, N - 1 do
		for x = 0, N - 1 do
			local i = y * N + x
			local h = clamp01(height[i + 1] / 2)
			local v = floor((0.68 - 0.38 * h) * 255)
			local o = i * 4
			buffer.writeu8(rb, o, v)
			buffer.writeu8(rb, o + 1, v)
			buffer.writeu8(rb, o + 2, v)
			buffer.writeu8(rb, o + 3, 255)
		end
		breathe(y, 64)
	end
	finish("muscleR", rm)
	return colour, normal
end

-- --------------------------------------------------------------- sprites
--- Radius of a straight polygon edge from (ro, 0) to (ri, alpha), at angle phi.
local function edgeRadius(ro: number, ri: number, alpha: number, phi: number): number
	return ro * ri * sin(alpha) / (ro * sin(phi) + ri * sin(alpha - phi))
end

local function starRadius(theta: number, n: number, rin: number, routs: { number }, rot: number): number
	local half = math.pi / n
	local a = (theta - rot) % TAU
	local k = floor(a / (2 * half))
	local f = a - k * 2 * half -- 0..2*half
	local ro = routs[(k % n) + 1]
	if f <= half then
		return edgeRadius(ro, rin, half, f)
	end
	local ro2 = routs[((k + 1) % n) + 1]
	return edgeRadius(ro2, rin, half, 2 * half - f)
end

local function buildHitburst(): Content?
	local S = 256
	local cv = newCanvas(S, S)
	local rng = Random.new(11)
	local c = S / 2
	local l1, l2, l3 = {}, {}, {}
	for i = 1, 14 do
		local l = 0.62 + rng:NextNumber() * 0.38
		l1[i] = S * 0.48 * l
		l2[i] = S * 0.36 * l
	end
	for i = 1, 10 do
		l3[i] = S * 0.24 * (0.7 + rng:NextNumber() * 0.3)
	end
	for y = 0, S - 1 do
		for x = 0, S - 1 do
			local dx, dy = x + 0.5 - c, y + 0.5 - c
			local r = sqrt(dx * dx + dy * dy)
			local th = atan2(dy, dx)
			over(cv, x, y, 255, 40, 58, clamp01(starRadius(th, 14, S * 0.11, l1, 0.1) - r + 0.5))
			over(cv, x, y, 255, 140, 150, clamp01(starRadius(th, 14, S * 0.08, l2, 0.1) - r + 0.5))
			over(cv, x, y, 255, 255, 255, clamp01(starRadius(th, 10, S * 0.06, l3, 0.4) - r + 0.5))
			over(cv, x, y, 255, 255, 255, clamp01(S * 0.09 - r + 0.5))
		end
		breathe(y, 64)
	end
	return finish("hitburst", cv)
end

local function buildWisp(): Content?
	local S = 256
	local cv = newCanvas(S, S)
	local function prof(t: number): number
		if t < 0.28 then
			local q = (0.28 - t) / 0.28
			return sqrt(math.max(0, 1 - q * q))
		end
		return (1 - (t - 0.28) / 0.72) ^ 1.4
	end
	local layers = {
		{ 1.0, 120, 6, 20, 0.10 },
		{ 0.72, 235, 36, 56, 0.09 },
		{ 0.38, 255, 170, 176, 0.07 },
	}
	for y = 0, S - 1 do
		local t = (0.92 - (y + 0.5) / S) / 0.84
		if t < 0 or t > 1 then
			continue
		end
		local p = prof(t)
		for _, L in layers do
			local w = S * 0.26 * L[1] * p
			local xl = S / 2 + S * L[5] * sin(t * 5) * t - w
			local xr = S / 2 + S * L[5] * sin(t * 5 + 0.4) * t + w * 0.8
			for x = math.max(0, floor(xl) - 1), math.min(S - 1, floor(xr) + 1) do
				local px = x + 0.5
				over(cv, x, y, L[2], L[3], L[4], clamp01(px - xl + 0.5) * clamp01(xr - px + 0.5))
			end
		end
		breathe(y, 128)
	end
	return finish("wisp", cv)
end

local function jagged(rng: Random, n: number, lo: number, hi: number): { number }
	local t = {}
	for i = 1, n do
		t[i] = lo + rng:NextNumber() * (hi - lo)
	end
	return t
end

local function sampleRing(t: { number }, theta: number): number
	local n = #t
	local a = (theta % TAU) / TAU * n
	local i = floor(a)
	local f = a - i
	return t[(i % n) + 1] * (1 - f) + t[((i + 1) % n) + 1] * f
end

local function buildShockring(): Content?
	local S = 256
	local cv = newCanvas(S, S)
	local rng = Random.new(5)
	local c = S / 2
	local outerA = jagged(rng, 48, 0.9, 1.05)
	local outerB = jagged(rng, 64, 0.9, 1.05)
	local needles = {}
	for i = 1, 28 do
		needles[i] = { rng:NextNumber() * TAU, S * (0.2 + rng:NextNumber() * 0.1), S * (0.33 + rng:NextNumber() * 0.07) }
	end
	for y = 0, S - 1 do
		for x = 0, S - 1 do
			local dx, dy = x + 0.5 - c, y + 0.5 - c
			local r = sqrt(dx * dx + dy * dy)
			local th = atan2(dy, dx)
			local ro = S * 0.47 * sampleRing(outerA, th)
			over(cv, x, y, 255, 40, 58, clamp01(ro - r + 0.5) * clamp01(r - S * 0.36 + 0.5))
			local ro2 = S * 0.43 * sampleRing(outerB, th)
			over(cv, x, y, 255, 236, 236, clamp01(ro2 - r + 0.5) * clamp01(r - S * 0.39 + 0.5))
			for _, nd in needles do
				if r > nd[2] and r < nd[3] then
					local half = 0.02 * (r - nd[2]) / (nd[3] - nd[2])
					local d = abs(wrapAngle(th - nd[1])) * r
					over(cv, x, y, 255, 255, 255, clamp01(half * r - d + 0.5) * 0.9)
				end
			end
		end
		breathe(y, 48)
	end
	return finish("shockring", cv)
end

local function buildSpeedlines(): Content?
	local W, H = 512, 256
	local cv = newCanvas(W, H)
	local rng = Random.new(3)
	for i = 1, 26 do
		local yc = (0.08 + rng:NextNumber() * 0.84) * H
		local x0 = rng:NextNumber() * 0.45 * W
		local x1 = x0 + (0.35 + rng:NextNumber() * 0.25) * W
		local th = 1.5 + rng:NextNumber() * 3.5
		local white = i % 3 ~= 0
		for y = math.max(0, floor(yc - th) - 1), math.min(H - 1, floor(yc + th) + 1) do
			for x = math.max(0, floor(x0)), math.min(W - 1, floor(x1)) do
				local px = x + 0.5
				local half = th * (px - x0) / (x1 - x0)
				local a = clamp01(half - abs(y + 0.5 - yc) + 0.5)
				if white then
					over(cv, x, y, 255, 255, 255, a)
				else
					over(cv, x, y, 255, 60, 76, a)
				end
			end
		end
	end
	return finish("speedlines", cv)
end

--- Crescent slash: hot white leading edge fading to crimson, tapered tips.
local function buildArc(): Content?
	local S = 256
	local cv = newCanvas(S, S)
	local c = S / 2
	local R = S * 0.47
	local oy = S * 0.13 -- inner circle pushed down: thick at the top, thin at the sides
	local Ri = S * 0.43
	for y = 0, S - 1 do
		for x = 0, S - 1 do
			local dx, dy = x + 0.5 - c, y + 0.5 - c
			local d1 = sqrt(dx * dx + dy * dy)
			local dy2 = dy - oy
			local d2 = sqrt(dx * dx + dy2 * dy2)
			local inside = clamp01(R - d1 + 0.5) * clamp01(d2 - Ri + 0.5)
			if inside > 0 and dy < S * 0.05 then
				local thick = math.max(R - (Ri + oy * (-dy / R)), 1)
				local s = clamp01((R - d1) / thick) -- 0 at the outer edge
				local fadeEnds = clamp01((S * 0.05 - dy) / (S * 0.22))
				local a = inside * fadeEnds * (1 - s * 0.75)
				local r = 255
				local g = 255 - 215 * clamp01(s * 2.2)
				local bl = 255 - 197 * clamp01(s * 2.2)
				over(cv, x, y, r, g, bl, a)
			end
		end
		breathe(y, 48)
	end
	return finish("arc", cv)
end

local builders: { [string]: () -> Content? } = {
	hitburst = buildHitburst,
	wisp = buildWisp,
	shockring = buildShockring,
	speedlines = buildSpeedlines,
	arc = buildArc,
}

-- --------------------------------------------------------------- API
--- Cached texture, or nil if not built yet / unavailable. Never yields.
function TexGen.get(name: string): Content?
	return cache[name]
end

--- Build everything in the background (call once at init).
function TexGen.warm(onReady: ((string) -> ())?)
	task.spawn(function()
		if disabled then
			return
		end
		for _, name in { "hitburst", "arc", "shockring", "speedlines", "wisp" } do
			if not cache[name] and not building[name] then
				building[name] = true
				local ok, err = pcall(builders[name])
				if not ok then
					warn("[Hollow] texture", name, "failed:", err)
				elseif onReady and cache[name] then
					onReady(name)
				end
				if disabled then
					return
				end
			end
		end
		if not cache.muscle and not building.muscle then
			building.muscle = true
			local ok, err = pcall(buildMuscle)
			if not ok then
				warn("[Hollow] muscle texture failed:", err)
			elseif onReady and cache.muscle then
				onReady("muscle")
			end
		end
	end)
end

return TexGen
