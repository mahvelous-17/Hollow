--!native
--[[
	ExecutionerPressure v7, "blood orbit": layered crescents after the reference Stary chose. Client only, visual only.
	Same calls as before: swing(src, move), contact(src, victim, pos, aim, move), prepare().

	Every attack is built from the same bands, laid along the stinger's real path:
	  cut     near-black body with molten red in it, torn and smoky at the old end, eaten away in four painted stages
	  heat    light only: a white-hot sliver on the cutting edge with a red halo. First thing to go
	  cross   a second, later crescent turned through the first, so the two interlock
	  mist    crimson smoke, let go where the streaks burn away
	  ink     loose dark orbits closer round the body. Last thing to go
	Cuts follow the recorded path of the point. Thrusts (Impale, Puncture) wind two bands round the stinger
	and close them on its point, which is what makes a stab readable from behind.
	contact   confirmed, unguarded hits only
	ruin      what each move does to the road and the air as it lands (ExecutionerRuin draws it), hit or miss
]]
local RunService = game:GetService("RunService")
local Ruin = require(script.Parent:WaitForChild("ExecutionerRuin"))
local V, rng, UP = Vector3.new, Random.new(), Vector3.yAxis

local Pressure = {}
local ART = {
	Cut_1 = 129398498582931,
	Cut_2 = 120085655332572,
	Cut_3 = 89271993721193,
	Cut_4 = 139167805376025,
	Heat = 127454954418630,
	Ink = 97173466046186,
	Flash = 120574046797352,
	Burst = 91448841107871,
	Spark = 76042460190431,
	Core = 132047327236505,
	Pierce = 106571227658378,
}
local TEX = { Cut = { "Cut_1", "Cut_2", "Cut_3", "Cut_4" }, Heat = "Heat", Ink = "Ink", Flash = "Flash", Burst = "Burst", Spark = "Spark", Pierce = "Pierce", Core = "Core" }
-- power: size and weight. over: longest the cut may run on after the hit time. upright: the cut falls or rises.
-- lean: how the cut it leaves on the target lies, in degrees from level.
-- from: how long before the hit it starts to draw. rise: it ends at its highest point.
-- cross: { turn of the second crescent about the way we face, its size }. heavy: lights the road on a hit.
local STYLE = {
	Flense = { lean = 26, power = 1, over = 0.1, from = 0.1, cross = { -0.36, 0.5 } },
	Reave = { lean = -26, power = 1.06, over = 0.1, from = 0.1, cross = { 0.36, 0.5 } },
	Impale = { lean = 2, power = 1.1, thrust = true, long = 11, round = 10, turn = 4.6 },
	Guillotine = { power = 1.4, over = 0.12, upright = 2.5, cross = { 0.6, 0.5 }, cleave = true },
	Puncture = { power = 1.25, thrust = true, long = 17, round = 11.5, turn = 5.2 },
	Hookrise = { lean = 68, power = 1.25, over = 0.13, upright = 3.5, from = 0.09, rise = true, cross = { 0.6, 0.5 } },
	Headfall = { power = 1.4, over = 0.12, upright = 3, from = 0.11, cross = { 0.6, 0.5 }, cleave = true },
}
local function art(name)
	return "rbxassetid://" .. ART[name]
end

local SLICES = 9
local REACH = 38 -- studs of path the crescent covers
local WIDE = 9 -- band width; the painted shape uses most of it
local RIM = 0.35 -- where the painted cutting edge lies, from the middle of the band
local CANT = math.rad(66) -- inner side raised, so the face is turned to the player behind it
local HOLD = 0.03
-- when each painted stage ends, after the hold: a cut has gone before the next blow of a chain lands
local STAGE = { 0.045, 0.09, 0.14, 0.19 }
local GLOW = 1.05
local RED = Color3.fromRGB(255, 26, 40)

local function unit(v, other)
	return if v.Magnitude > 1e-4 then v.Unit else other
end
local function sat(x)
	return math.clamp(x, 0, 1)
end
local function ease(x)
	x = sat(x)
	return x * x * (3 - 2 * x)
end

-- ------------------------------------------------------------------ pieces
local function beam(s, tex, z, emission, bright)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = workspace.Terrain, workspace.Terrain
	local o = Instance.new("Beam")
	o.Attachment0, o.Attachment1 = a, b
	o.Texture, o.TextureMode, o.TextureLength, o.TextureSpeed = art(tex), Enum.TextureMode.Stretch, 1, 0
	o.LightInfluence, o.LightEmission, o.Brightness = 0, emission, bright or 1
	o.Transparency = NumberSequence.new(0)
	o.Segments, o.ZOffset, o.FaceCamera, o.Enabled = 5, z, false, true
	o.Parent = a
	table.insert(s.made, a)
	table.insert(s.made, b)
	return { o = o, a = a, b = b, clear = 0, off = false }
end
-- Slices are hidden by transparency: switching a Beam off and on again loses its texture offset.
local function clear(k, t)
	t = math.floor(sat(t) * 40 + 0.5) / 40
	if k.clear ~= t then
		k.clear = t
		k.o.Transparency = NumberSequence.new(t)
	end
end
local function ribbon(s, tex, z, emission, bright)
	local r = {}
	for i = 1, SLICES do
		r[i] = beam(s, tex, z, emission, bright)
		r[i].o.TextureLength = 1 / SLICES
		r[i].o:SetTextureOffset((i - 1) / SLICES)
	end
	return r
end
--- A straight camera-facing sprite from tail to head.
local function bolt(k, tail, head, width)
	local d = head - tail
	k.o.Enabled = width > 0.01 and d.Magnitude > 0.05
	if k.o.Enabled then
		local cf = CFrame.lookAlong(head, d) * CFrame.Angles(0, math.pi / 2, 0)
		k.a.WorldCFrame, k.b.WorldCFrame = cf, cf - d
		k.o.Width0, k.o.Width1 = width, width
	end
end

local live = {}
local function begin(s)
	s.t, s.made = 0, {}
	table.insert(live, s)
	return s
end

-- ------------------------------------------------------------------ the path
--- Even spacing by distance, then two light smoothing passes: frame hitches must not kink the edge.
local function settle(trail)
	local total, at = 0, { 0 }
	for i = 2, #trail do
		total += (trail[i] - trail[i - 1]).Magnitude
		at[i] = total
	end
	local n, out, j = 25, {}, 1
	for i = 0, n - 1 do
		local want = total * i / (n - 1)
		while j < #trail - 1 and at[j + 1] < want do
			j += 1
		end
		-- Catmull-Rom between recorded points, so a 30 fps swing is still a curve
		local a, b, c, d = trail[math.max(j - 1, 1)], trail[j], trail[j + 1], trail[math.min(j + 2, #trail)]
		local k = sat((want - at[j]) / math.max(at[j + 1] - at[j], 1e-4))
		out[i + 1] = 0.5 * ((2 * b) + (c - a) * k + (2 * a - 5 * b + 4 * c - d) * k * k + (3 * b - a - 3 * c + d) * k * k * k)
	end
	for _ = 1, 3 do
		local was = table.clone(out)
		for i = 2, n - 1 do
			out[i] = was[i] * 0.5 + (was[i - 1] + was[i + 1]) * 0.25
		end
	end
	return out, total
end
local function along(p, u)
	local x = sat(u) * (#p - 1)
	local i = math.min(math.floor(x) + 1, #p - 1)
	return p[i]:Lerp(p[i + 1], x - i + 1)
end
--- Lays a band along `at(u)`: position, the way the point went, the way in from the cutting edge. u: 0 = the point.
local function lay(set, at, from, to, width)
	local p, gp, wp = at(from)
	for i, k in set do
		local q, gq, wq = at(from + (to - from) * i / #set)
		local a, b = p + wp * (width * RIM), q + wq * (width * RIM)
		local gap = (b - a).Magnitude / 3
		k.a.WorldCFrame = CFrame.fromMatrix(a, -gp, -wp, (-gp):Cross(-wp))
		k.b.WorldCFrame = CFrame.fromMatrix(b, -gq, -wq, (-gq):Cross(-wq))
		k.o.CurveSize0, k.o.CurveSize1 = gap, gap
		k.o.Width0, k.o.Width1 = width, width
		p, gp, wp = q, gq, wq
	end
end
local function hide(set)
	for _, k in set do
		k.far = nil
		clear(k, 1)
	end
end
--- Clears a band from the old end to the point. x: 0 = whole, 1 = gone.
local function burn(set, veil, x)
	local function c(u)
		return math.floor((veil + (1 - veil) * sat(x * 1.9 - (1 - u) * 0.9)) * 40 + 0.5) / 40
	end
	for i, k in set do
		local a, b = c((i - 1) / #set), c(i / #set)
		if k.clear ~= a or k.far ~= b then
			k.clear, k.far = a, b
			k.o.Transparency = NumberSequence.new(a, b)
		end
	end
end
--- A crescent: its painted stages and the light on its edge.
local function band(s, z, glow)
	local b = { body = {}, glow = glow }
	for i, tex in TEX.Cut do
		b.body[i] = ribbon(s, tex, z, 0, 1)
		hide(b.body[i])
	end
	b.heat = ribbon(s, TEX.Heat, z + 0.3, 1, glow)
	return b
end
--- gone: seconds since the cut was spent, negative before that. Returns true when nothing is left.
local function wear(b, at, width, gone, veil)
	local left = gone - HOLD
	local stage = 1
	while stage <= 4 and left > STAGE[stage] do
		stage += 1
	end
	for i, set in b.body do
		if i == stage then
			lay(set, at, 0, 1, width)
			for _, k in set do
				clear(k, veil)
			end
		else
			hide(set)
		end
	end
	-- the light burns down from the old end into the point
	local e = sat(gone / 0.17)
	if e < 1 then
		lay(b.heat, at, 0, 1, width)
		burn(b.heat, veil, e)
		for _, k in b.heat do
			k.o.Brightness = b.glow * (1 - 0.5 * e)
		end
	else
		hide(b.heat)
	end
	return stage > 4
end
local function lampOf(s)
	local at = Instance.new("Attachment")
	at.Parent = workspace.Terrain
	table.insert(s.made, at)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = RED, 15, 0, false
	l.Parent = at
	return { at = at, o = l }
end

-- ------------------------------------------------------------------ mist
-- Crimson smoke let go where the streaks burn away. The emitters are kept and reused: smoke outlives its cut.
local MIST = "rbxassetid://102773791162265" -- 8 x 8 frames, once through
local puffs = {}
local function newPuff()
	local at = Instance.new("Attachment")
	at.Name = "ExecutionerMist"
	at.Parent = workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Enabled, e.Texture = false, MIST
	e.FlipbookLayout, e.FlipbookMode = Enum.ParticleFlipbookLayout.Grid8x8, Enum.ParticleFlipbookMode.OneShot
	e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(205, 16, 32)), ColorSequenceKeypoint.new(0.4, Color3.fromRGB(110, 6, 18)), ColorSequenceKeypoint.new(1, Color3.fromRGB(26, 2, 8)) })
	e.LightEmission, e.LightInfluence, e.Brightness = 0.15, 0, 1.4
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2, 0.4), NumberSequenceKeypoint.new(1, 3.6, 0.8) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.3, 0.45), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime, e.Speed, e.Drag = NumberRange.new(0.35, 0.65), NumberRange.new(2, 6), 3
	e.SpreadAngle, e.Rotation, e.RotSpeed = Vector2.new(30, 30), NumberRange.new(0, 360), NumberRange.new(-30, 30)
	e.Parent = at
	return { at = at, e = e, free = 0 }
end
--- A wisp at `p`, thrown along `y`.
local function wisp(p, y, side, n)
	local now, puff = os.clock(), nil
	for _, x in puffs do
		if x.free < now then
			puff = x
			break
		end
	end
	if not puff then
		if #puffs >= 36 then
			return
		end
		puff = newPuff()
		table.insert(puffs, puff)
	end
	puff.free = now + 0.7
	local z = unit(y:Cross(side), UP)
	puff.at.WorldCFrame = CFrame.fromMatrix(p, y:Cross(z), y, z)
	puff.e:Emit(n)
end
--- Called every frame; lets go of a wisp at each fifth of the band as the burn passes it.
local function smoke(s, at, width, gone)
	s.wisps = s.wisps or 0
	while s.wisps < 5 and gone > 0.05 + s.wisps * 0.045 do
		local u = 0.9 - s.wisps * 0.17
		s.wisps += 1
		local p, go, w = at(u)
		-- with the cut, a little outward
		wisp(p + w * width * 0.18, unit(go - w * 0.4, UP), w, 2)
	end
end

-- ------------------------------------------------------------------ painted pieces
local MOST = 110 -- live things at once, everybody's together
local KEEP = 1.7 -- seconds a cut stays open on its target; longer than any gap inside a chain
local PETAL_STAGE = { 0.06, 0.11, 0.17, 0.24 }

local function crowded(pos)
	return #live >= MOST or (pos - workspace.CurrentCamera.CFrame.Position).Magnitude > 170
end
--- Two directions on a plane: along the cut, and the side it bulges to.
local function across(normal, angle)
	local x = unit(normal:Cross(UP), V(1, 0, 0))
	local y = x:Cross(normal)
	local line = x * math.cos(angle) + y * math.sin(angle)
	return line, normal:Cross(line)
end
--- One painted crescent that stands on its own. where(): its middle, asked every frame, so it stays with a target.
--- o: line, bow, long (half its length), width, wait, slow (how long it lasts), mark (stays open on `on` until set off),
--- through (flatter, and laid so that it runs through the middle instead of round it: 0 = straight, 1 = as bent as the rest).
local function petal(model, where, o)
	local p = where()
	if not p or crowded(p) then
		return
	end
	local s = begin({ kind = "Petal", src = { model = model }, where = where, o = o, on = o.on, stage = 1 })
	s.ink, s.heat = beam(s, "Cut_1", 1.6, 0, 1), beam(s, TEX.Heat, 1.9, 1, GLOW * 1.3)
	for _, k in { s.ink, s.heat } do
		k.o.Segments = 14
		clear(k, 1)
	end
end
local function updatePetal(s)
	local o, t = s.o, s.t - (s.o.wait or 0)
	local mid = s.where()
	if not mid then
		return true
	end
	local thin, held = 1, false
	if o.mark then
		held = s.t < (s.fire or KEEP)
		t = s.t - (s.fire or KEEP)
		thin = if s.fire and not held then 1 else 0.42
	end
	if t < 0 and not held then
		return false
	end
	local long, width, stage, glow
	if held then
		-- an open wound: it gapes as it is made, then breathes. It whitens just before it is set off
		local fresh = 1 - sat(s.t / 0.12)
		long = o.long * (0.5 + 0.5 * sat(s.t / 0.05))
		width = o.width * (thin + 1.1 * fresh * fresh + 0.03 * math.sin(s.t * 14))
		stage = if s.t < 0.1 then 1 else 2
		glow = if s.fire then 0 else 0.12 + 0.3 * (0.5 + 0.5 * math.sin(s.t * 21)) * sat(s.t / 0.2)
	else
		local slow = o.slow or 1
		local open = 1 - (1 - sat(t / (0.2 * slow))) ^ 3
		long = o.long * (0.45 + 0.55 * sat(t / 0.045) + 0.22 * open)
		width = o.width * thin * (0.55 + 0.45 * sat(t / 0.035))
		mid += o.bow * (o.long * 0.16 * open)
		stage = 1
		while stage <= 4 and t > PETAL_STAGE[stage] * slow do
			stage += 1
		end
		if stage > 4 then
			return true
		end
		glow = sat(t / (0.13 * slow)) ^ 1.5
	end
	if stage ~= s.stage then
		s.stage = stage
		s.ink.o.Texture = art(TEX.Cut[stage])
	end
	local line, bow = o.line, o.bow
	if o.through then
		mid -= bow * (long * 0.72 * o.through)
	end
	local bend = o.through or 1
	local x0, x1 = unit(bow * bend - line * 0.55, -line), unit(-bow * bend - line * 0.55, -line)
	local y0, y1 = unit(bow - x0 * bow:Dot(x0), bow), unit(bow - x1 * bow:Dot(x1), bow)
	local p, q = mid + line * long - y0 * width * RIM, mid - line * long - y1 * width * RIM
	for _, k in { s.ink, s.heat } do
		k.a.WorldCFrame = CFrame.fromMatrix(p, x0, y0, x0:Cross(y0))
		k.b.WorldCFrame = CFrame.fromMatrix(q, x1, y1, x1:Cross(y1))
		k.o.CurveSize0, k.o.CurveSize1 = long * 0.95, long * 0.95
		k.o.Width0, k.o.Width1 = width, width
	end
	clear(s.ink, 0)
	clear(s.heat, glow)
	return false
end

--- A torn tongue of red thrown out from `pos`.
local function tongue(model, pos, dir, long, width, wait)
	if crowded(pos) then
		return
	end
	local s = begin({ kind = "Tongue", src = { model = model }, pos = pos, dir = dir.Unit, long = long, width = width, wait = wait or 0, life = rng:NextNumber(0.17, 0.28) })
	s.k = beam(s, TEX.Burst, 1.8, 0.25, 1.4)
	s.k.o.FaceCamera, s.k.o.Enabled = true, false
end
local function updateTongue(s)
	local x = (s.t - s.wait) / s.life
	if x <= 0 then
		return false
	elseif x >= 1 then
		return true
	end
	local head, tail = 1 - (1 - x) ^ 2.6, 0.75 * x ^ 1.6
	local sag = UP * (s.long * 0.1 * x * x)
	bolt(s.k, s.pos + s.dir * (s.long * tail), s.pos + s.dir * (s.long * head) - sag, s.width * 2 * math.min(x * 9, 1) * (1 - x) ^ 0.7) -- the painted shape fills under half of the width
	return false
end
--- Tongues thrown round `dir`: a few long ones that lead, short ones that fill. spread 1 = about 45 degrees.
local function spray(model, pos, dir, n, long, spread, width, wait)
	for i = 1, n do
		local lead = i <= n * 0.35
		local s = spread * (if lead then 0.4 else 1)
		local way = unit(dir, UP) + V(rng:NextNumber(-s, s), rng:NextNumber(-s, s), rng:NextNumber(-s, s))
		tongue(model, pos + way * 0.5, way, long * (if lead then rng:NextNumber(0.85, 1.15) else rng:NextNumber(0.4, 0.75)), width * (if lead then 1 else rng:NextNumber(0.5, 0.85)), (wait or 0) + rng:NextNumber(0, 0.03))
	end
end
--- Tongues all the way round `axis`, leaning along it.
local function ring(model, pos, axis, n, long, width, wait)
	local turn = rng:NextNumber(0, 1)
	for i = 1, n do
		local side = across(axis, (i + turn) / n * 2 * math.pi)
		tongue(model, pos + side * 0.6, side + axis * 0.4, long * (if i % 2 == 0 then rng:NextNumber(0.5, 0.7) else rng:NextNumber(0.9, 1.1)), width, wait)
	end
end

local embers = {}
--- Sparks off the edge: thrown along `dir`, slowed by the air, then lifted by their own heat.
local function ember(p, dir, n)
	local now, spot = os.clock(), nil
	for _, x in embers do
		if x.free < now then
			spot = x
			break
		end
	end
	if not spot then
		if #embers >= 40 then
			return
		end
		local at = Instance.new("Attachment")
		at.Name = "ExecutionerEmber"
		at.Parent = workspace.Terrain
		local e = Instance.new("ParticleEmitter")
		e.Enabled, e.Texture = false, "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 214, 196)), ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 58, 44)), ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 4, 18)) })
		e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 2.4
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.34, 0.14), NumberSequenceKeypoint.new(0.5, 0.2, 0.08), NumberSequenceKeypoint.new(1, 0) })
		e.Squash = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(0.4, 0.4), NumberSequenceKeypoint.new(1, 0) })
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		e.EmissionDirection = Enum.NormalId.Top
		e.Lifetime, e.Speed, e.Drag = NumberRange.new(0.25, 0.85), NumberRange.new(8, 34), 5
		e.SpreadAngle, e.Acceleration = Vector2.new(38, 38), V(0, 9, 0)
		e.Parent = at
		spot = { at = at, e = e, free = 0 }
		table.insert(embers, spot)
	end
	spot.free = now + 0.9
	local y = unit(dir, UP)
	local x = unit(y:Cross(if math.abs(y.Y) > 0.9 then V(1, 0, 0) else UP), V(1, 0, 0))
	spot.at.WorldCFrame = CFrame.fromMatrix(p, x, y, x:Cross(y))
	spot.e:Emit(n)
end

--- Something that happens a moment later, on the same clock.
local function later(model, wait, play)
	begin({ kind = "Later", src = { model = model }, wait = wait, play = play })
end

--- The finisher. Every cut left open on the target tears wide, slashes close in on it from all sides, one great
--- cut falls through the middle, and it bursts.
local function sentence(model, on, aim)
	local function where()
		return if on.Parent then on.Position - aim * 0.8 + V(0, 0.4, 0) else nil
	end
	local n = 0
	for _, s in live do
		if s.kind == "Petal" and s.o.mark and s.on == on and s.src.model == model and not s.fire then
			s.fire = s.t + 0.07 + 0.03 * n
			n += 1
		end
	end
	local first = 0.09 + 0.03 * n
	for i = 1, 8 do
		local normal = unit(-aim + V(rng:NextNumber(-0.55, 0.55), rng:NextNumber(-0.35, 0.55), rng:NextNumber(-0.55, 0.55)), -aim)
		local line, bow = across(normal, i * 2.4 + rng:NextNumber(-0.25, 0.25)) -- the golden angle: no two lie alike
		petal(model, where, { line = line, bow = bow, long = rng:NextNumber(4.6, 7.4), width = rng:NextNumber(3.6, 5.6), wait = first + 0.022 * i, through = if i % 2 == 1 then 0.35 else nil })
	end
	local last = first + 0.022 * 8 + 0.05
	local _, side = across(-aim, math.pi / 2)
	petal(model, where, { line = UP, bow = side, long = 12, width = 11, wait = last, slow = 1.35 })
	petal(model, where, { line = -UP, bow = -side, long = 10, width = 7, wait = last + 0.03, slow = 1.2 })
	later(model, last, function()
		local p = where()
		if not p then
			return
		end
		ring(model, p, -aim, 13, 11, 2.7)
		spray(model, p, aim + UP * 0.5, 7, 13, 0.5, 3)
		for i = 1, 7 do
			local a = i / 7 * 2 * math.pi
			local way = aim:Cross(UP).Unit * math.cos(a) + UP * math.sin(a)
			wisp(p + way * 1.5, way, aim, 3)
			ember(p + way, way - aim * 0.3, 9)
		end
		Ruin.flare(p - aim * 2 + UP, 5.5, 34, 0.45)
	end)
end

-- ------------------------------------------------------------------ ruin
local plan
--- Where the point is meant to pass between two moments, for a tear that follows the sweep.
local function swept(s, root, from, to, n, inward)
	local out = {}
	for i = 0, n do
		local p = root * plan(s, from + (to - from) * i / n)
		out[i + 1] = root.Position + (p - root.Position) * V(inward, 0, inward)
	end
	return out
end
--- A line on the road straight ahead.
local function ahead(root, from, to, side, veer)
	local a = root.Position + root.LookVector * from + root.RightVector * (side or 0)
	return { a, a + root.LookVector * (to - from) + root.RightVector * (veer or 0) }
end
local RUIN = {
	sweep = function(s, root, tip)
		local hit = s.move.hitAt
		local line = swept(s, root, hit - 0.045, hit + 0.07, 8, 0.86)
		local go = unit(line[#line] - line[1], root.LookVector)
		spray(s.src.model, tip, go + root.LookVector * 0.35, 5, 7, 0.35, 2)
		for i = 2, #line do
			ember(line[i] + UP * 0.6, line[i] - line[i - 1] + UP, 4)
		end
		Ruin.flare(root.Position + root.LookVector * 6 + UP * 1.5, 2.6, 20, 0.22)
	end,
	Impale = function(s, root, tip)
		ring(s.src.model, tip - s.go * 1.5, s.go, 9, 6, 1.9)
		spray(s.src.model, tip, s.go, 5, 10, 0.2, 2.2)
		ember(tip, s.go, 16)
		Ruin.flare(tip + UP * 0.5, 3, 20, 0.24)
	end,
	Puncture = function(s, root, tip)
		Ruin.gash(ahead(root, 4, 26), { wide = 1.35, time = 0.09, hold = 0.85, slab = 1.6 }, 5)
		for k = 0, 2 do -- the line bursts open three times along its length
			ring(s.src.model, tip - s.go * (11 - 5 * k), s.go, 7 + k * 2, 5 + 1.5 * k, 1.8, 0.022 * k)
		end
		spray(s.src.model, tip, s.go, 6, 14, 0.2, 2.6)
		ember(tip, s.go, 24)
		Ruin.scatter(tip - UP, s.go + UP * 0.5, 9, 8, 46, 0.8)
		Ruin.flare(tip - s.go * 3 + UP, 4, 28, 0.34)
	end,
	cleave = function(s, root)
		local foot = root.Position + root.LookVector * 8.5
		spray(s.src.model, foot - UP * 2, UP + root.LookVector * 0.5, 9, 12, 0.6, 2.8)
		for i = -2, 2 do
			ember(foot + root.RightVector * i - UP * 2, UP + root.RightVector * (i * 0.3), 9)
		end
		Ruin.flare(foot + UP, 5, 34, 0.5)
		for k = 0, 4 do
			wisp(foot + root.LookVector * (k * 3 - 2) - UP * 2, unit(UP + root.LookVector * 0.4, UP), root.RightVector, 2)
		end
	end,
	Hookrise = function(s, root, tip)
		spray(s.src.model, tip, UP + root.LookVector * 0.25, 7, 11, 0.35, 2.4)
		ember(tip - UP * 3, UP, 18)
		Ruin.flare(tip, 3, 22, 0.28)
	end,
}
--- Once for each strike, on the frame the blow lands. An interrupted strike never gets here.
local function strike(s, root, tip)
	if s.t < s.move.hitAt - 0.02 or s.struck or not s.src.live() then
		return
	end
	s.struck = true
	local play = RUIN[s.move.id] or (if s.style.cleave then RUIN.cleave else RUIN.sweep)
	play(s, root, tip)
end

-- ------------------------------------------------------------------ cuts
local last = {}
function Pressure.swing(src, move)
	local style = STYLE[move.id] or STYLE.Flense
	return begin({ kind = if style.thrust then "Thrust" else "Cut", src = src, move = move, trail = {}, far = 0, style = style })
end

--- The band's frame on the recorded path. swell: how far it has been thrown outward. arch: how far its middle rises
--- (sweeps) or leans right (falling cuts), so that two of them open into a loop instead of a flat line.
local function onPath(s, swell, arch)
	local function place(u)
		local p = along(s.path, u)
		if s.style.upright then
			return p + s.right * (arch * math.sin(math.pi * sat(u)))
		end
		return p + UP * (arch * math.sin(math.pi * sat(u)) + 1.6 * sat((u - 0.4) / 0.6) ^ 2)
	end
	return function(u)
		local p = place(u)
		-- the tangent of the line as drawn: anything else kinks where two slices meet
		local go = unit(place(math.max(u - 0.03, 0)) - place(math.min(u + 0.03, 1)), UP)
		if s.style.upright then
			-- a falling or rising cut is edge-on from behind, so its face leans out to the right
			local out = p - s.hub
			out = unit(out - s.right * out:Dot(s.right) - go * out:Dot(go), UP)
			return p + out * swell, go, unit(s.right * math.sin(CANT) - out * math.cos(CANT), -out)
		end
		local out = (p - s.hub) * V(1, 0, 1)
		out = unit(out - go * out:Dot(go), UP)
		local up = go:Cross(out)
		up = if up.Y < 0 then -up else up
		return p + out * swell, go, (up * math.sin(CANT) - out * math.cos(CANT)).Unit
	end
end
--- The same path turned about the way the player faces and drawn in toward `mid`.
local function turned(at, mid, look, angle, size, late)
	local spin = CFrame.fromAxisAngle(look, angle)
	return function(u)
		local p, go, w = at(late + (1 - late) * u)
		return mid + spin * ((p - mid) * size), spin * go, spin * w
	end
end

--- Where the move means the point to be at time t, in the space of the HumanoidRootPart.
local function planned(move, t)
	local keys = move.tendrils.R or move.tendrils.L
	for i = 2, #keys do
		local b = keys[i]
		if t <= b.t or i == #keys then
			local a = keys[i - 1]
			local z, c = keys[math.max(i - 2, 1)].pos, keys[math.min(i + 1, #keys)].pos
			local k = sat((t - a.t) / math.max(b.t - a.t, 1e-4))
			return 0.5 * ((2 * a.pos) + (b.pos - z) * k + (2 * z - 5 * a.pos + 4 * b.pos - c) * k * k + (3 * a.pos - z - 3 * b.pos + c) * k * k * k)
		end
	end
	return keys[1].pos
end
--- The same, from the tail itself when it says: it starts where the last strike ended, and it runs out.
function plan(s, t)
	return if s.src.plan then s.src.plan(t) else planned(s.move, t)
end
--- Adds the point to the trail. A slow frame leaves a gap, or skips the whole swing: that part is drawn
--- from the plan, bent to meet the points that were seen.
local function follow(s, root, tip, t)
	local start = s.move.hitAt - (s.style.from or 0.14)
	if t <= start then
		return
	end
	local off = tip - root * plan(s, t)
	off = if off.Magnitude > 3 then off.Unit * 3 else off
	local from, was = s.seen or start, s.off or off
	local stop = math.min(t, s.move.hitAt + s.style.over)
	local prev = s.trail[1]
	if t - from > 1 / 40 and stop > from and (not prev or (tip - prev).Magnitude > 1.5) then
		local n = math.min(math.ceil((stop - from) * 60), 24)
		for i = if prev then 1 else 0, n - 1 do
			local k = i / n
			table.insert(s.trail, 1, root * plan(s, from + (stop - from) * k) + was:Lerp(off, k))
		end
		prev = s.trail[1]
	end
	if t <= s.move.hitAt + s.style.over and (not prev or (tip - prev).Magnitude > 0.12) then
		table.insert(s.trail, 1, tip)
	end
	s.seen, s.off = t, off
end

local function updateCut(s)
	local t = s.t
	if not s.frozen then
		local tip = s.src.point(1)
		if not tip then
			return true
		end
		local root = s.src.model:GetPivot()
		local hub = root.Position + UP * (s.style.upright or 0)
		follow(s, root, tip, t)
		strike(s, root, tip)
		local long = 0
		for i = 2, #s.trail do
			long += (s.trail[i] - s.trail[i - 1]).Magnitude
			if long > REACH then
				for j = #s.trail, i + 1, -1 do
					s.trail[j] = nil
				end
				break
			end
		end
		local r = ((tip - hub) * V(1, 0, 1)).Magnitude
		s.far = math.max(s.far, r)
		s.top = if t > s.move.hitAt then math.max(s.top or -math.huge, tip.Y) else nil
		-- the cut is over when the tail starts to fold back in
		if (s.style.rise and t > s.move.hitAt and tip.Y < s.top - 0.3) or (not s.style.upright and t > s.move.hitAt + 0.05 and r < s.far * 0.8) or t > s.move.hitAt + s.style.over or not s.src.live() then
			s.frozen = t
			if #s.trail > 5 then
				table.remove(s.trail, 1)
			end
		end
		if #s.trail < 4 then
			return s.frozen ~= nil
		end
		s.hub, s.right, s.look = hub, root.RightVector, root.LookVector
		s.path, s.long = settle(s.trail)
		if not s.cut then
			s.cut = band(s, 0, GLOW)
			s.cross = band(s, -0.6, GLOW * 0.5)
			s.ink = ribbon(s, TEX.Ink, -1, 0, 1)
			s.lamp = lampOf(s)
		end
		s.lamp.at.WorldPosition = tip
		last[s.src.model] = select(2, onPath(s, 0, 0)(0.06))
	end
	if not s.cut then
		return true
	end
	local gone = if s.frozen then t - s.frozen else -1
	local open = 1 - (1 - sat(gone / 0.3)) ^ 2 -- once let go, everything drifts outward and slows
	local size = WIDE * s.style.power * ease((s.long - 3) / 11) * (if s.style.upright then 1.05 else 1)
	local mid = s.hub + UP * (if s.style.upright then 0 else 1.6)
	local main = onPath(s, 1.1 * open + (if s.style.upright then 2 else 0), if s.style.upright then 0.8 else 3 * s.style.power)
	wear(s.cut, main, size, gone, 0)
	smoke(s, main, size, gone)
	-- the second one is a beat behind and goes a beat later
	local c = s.style.cross
	local two = turned(onPath(s, 0.4 + 1.6 * open, if s.style.upright then 0.8 else -4.4 * s.style.power), mid, s.look, c[1] * (1 + 0.25 * open), 0.86, 0.12)
	local over = wear(s.cross, two, size * c[2] * ease((t - s.move.hitAt + 0.02) / 0.09), gone - 0.03, 0)
	-- ink hangs closest to the body, turned the other way
	local y = sat(gone / 0.32)
	lay(s.ink, turned(onPath(s, 0.8 * open, -1), mid - UP * 0.8 * y, s.look, -c[1] * (0.7 + 0.5 * open), 0.62 + 0.1 * open, 0), 0, 1, size * 0.95)
	burn(s.ink, if s.frozen then 0.3 else 0.55, y)
	s.lamp.o.Brightness = 0.06 * (1 - sat(gone / 0.18))
	return over and y >= 1
end

-- ------------------------------------------------------------------ thrusts
local LEAD = 0.1 -- the bands start to wind this long before the hit
--- A spiral round the stinger that closes on its point. k: how much of it is wound, a0: where it starts.
local function wound(s, head, k, a0, size, squeeze)
	local st = s.style
	local side = s.go:Cross(UP).Unit
	local top = side:Cross(s.go)
	local function place(q)
		local back = 1 - q
		local g = a0 + st.turn * q
		local r = st.round * size * squeeze * back ^ 0.5
		return head - s.go * (st.long * size * back) + (side * math.cos(g) + top * math.sin(g)) * r, side * math.cos(g) + top * math.sin(g)
	end
	return function(u)
		local q = k * (1 - sat(u) ^ 0.75) -- the painted middle sits halfway back, near enough to be seen past the player
		local p, out = place(q)
		local go = unit((place(math.min(q + 0.03, 1))) - (place(math.max(q - 0.03, 0))), s.go)
		local w = s.go * 0.55 - out
		return p, go, unit(w - go * w:Dot(go), -out)
	end
end
local function updateThrust(s)
	local t, st = s.t, s.style
	if not s.frozen then
		local tip = s.src.point(1)
		if not tip then
			return true
		end
		if t < s.move.hitAt - LEAD then
			return not s.src.live()
		end
		local root = s.src.model:GetPivot()
		if t > s.move.hitAt and not s.reached then
			s.reached = true
			if t - (s.seen or 0) > 1 / 40 then
				tip = root * plan(s, s.move.hitAt)
			end
		end
		s.seen = t
		local reach = (tip - root.Position):Dot(root.LookVector)
		if reach > s.far then
			local line = unit(tip - (s.src.point(0.8) or root.Position), root.LookVector)
			s.far, s.tip, s.go = reach, tip, unit(line + root.LookVector * 2, root.LookVector)
		end
		if s.tip then
			strike(s, root, s.tip)
		end
		if s.tip and not s.cut then
			s.turn = rng:NextNumber(-0.25, 0.25)
			s.cut = band(s, 0, GLOW)
			s.cross = band(s, -0.4, GLOW * 0.7)
			s.ink = ribbon(s, TEX.Ink, -0.8, 0, 1)
			s.core = beam(s, TEX.Core, 0.5, 0.6, 1.5)
			s.core.o.FaceCamera = true
			s.lamp = lampOf(s)
		end
		if s.cut and ((t > s.move.hitAt and reach < s.far - 0.4) or t > s.move.hitAt + 0.15 or not s.src.live()) then
			s.frozen = t
		end
	end
	if not s.cut then
		return s.frozen ~= nil
	end
	local a = t - (s.move.hitAt - LEAD)
	local gone = if s.frozen then t - s.frozen else -1
	local k = 0.25 + 0.75 * ease(a / 0.12)
	local head = s.tip + s.go * (1.4 * st.power)
	-- thrown open, then it tightens on the stinger while the thrust holds
	local squeeze = (1 + 0.35 * (1 - sat(a / 0.16)) ^ 2) * (1 - 0.18 * ease((a - 0.12) / 0.3))
	local spin = s.turn + 0.5 * ease(a / 0.4)
	local size = WIDE * st.power * ease(sat(a / 0.05) * 0.5 + 0.5)
	local main = wound(s, head, k, 2.6 + spin, 1, squeeze)
	wear(s.cut, main, size, gone, 0)
	smoke(s, main, size, gone)
	local over = wear(s.cross, wound(s, head - s.go * 0.8, math.max(k - 0.08, 0.2), 5.5 + spin * 1.4, 0.82, squeeze), size * 0.72, gone - 0.03, 0)
	local y = sat(gone / 0.36)
	lay(s.ink, wound(s, head - s.go * 3, k, 0.9 - spin, 0.9, 1.25 + 0.3 * y), 0, 1, size * 1.1)
	burn(s.ink, if s.frozen then 0.3 else 0.55, y)
	local c = sat((t - s.move.hitAt - 0.035) / 0.09)
	local to = s.tip + s.go * (2.2 + 0.8 * c) * st.power
	bolt(s.core, (s.tip - s.go * 6 * st.power):Lerp(to, 0.6 * c), to, if c < 1 then 3 * st.power * (1 - 0.75 * c) else 0)
	clear(s.core, c ^ 2.5)
	s.lamp.at.WorldPosition = s.tip
	s.lamp.o.Brightness = 0.06 * (1 - sat(gone / 0.18))
	return over and y >= 1
end

-- ------------------------------------------------------------------ contact
--- One flat strip from tail to head, its face turned by `roll` about the line.
local function strip(k, tail, head, side, width)
	local d = head - tail
	local x = -unit(d, UP)
	local cf = CFrame.fromMatrix(head, x, side, x:Cross(side))
	k.a.WorldCFrame, k.b.WorldCFrame = cf, cf - d
	k.o.Width0, k.o.Width1 = width, width
end

--- Impact crescents: the same art as the cut, one Beam each, flat to the camera. { turn on the screen, size, delay }.
local ARCS = { { 0.12, 1, 0 }, { math.pi + 0.5, 0.72, 0.025 } }
local ARC_STAGE = { 0.075, 0.13, 0.19, 0.26 }
local function newArc(s)
	local a = { body = {}, heat = beam(s, TEX.Heat, 2.6, 1, 1) }
	for i, tex in TEX.Cut do
		a.body[i] = beam(s, tex, 2.3, 0, 1)
	end
	for _, k in { a.heat, table.unpack(a.body) } do
		k.o.Segments = 16
		clear(k, 1)
	end
	return a
end
--- line: head to tail on the screen, bow: the side it bulges to.
local function drawArc(a, mid, line, bow, long, width, t)
	local x0, x1 = unit(bow - line * 0.55, -line), unit(-bow - line * 0.55, -line)
	local y0, y1 = unit(bow - x0 * bow:Dot(x0), bow), unit(bow - x1 * bow:Dot(x1), bow)
	local p, q = mid + line * long - y0 * width * RIM, mid - line * long - y1 * width * RIM
	local stage = 1
	while stage <= 4 and t > ARC_STAGE[stage] do
		stage += 1
	end
	local function put(k, veil)
		k.a.WorldCFrame = CFrame.fromMatrix(p, x0, y0, x0:Cross(y0))
		k.b.WorldCFrame = CFrame.fromMatrix(q, x1, y1, x1:Cross(y1))
		k.o.CurveSize0, k.o.CurveSize1 = long * 0.95, long * 0.95
		k.o.Width0, k.o.Width1 = width, width
		clear(k, veil)
	end
	for i, k in a.body do
		put(k, if t >= 0 and i == stage then 0 else 1)
	end
	put(a.heat, if t >= 0 then sat(t / 0.11) ^ 1.5 else 1)
end
--- A confirmed, unguarded hit.
function Pressure.contact(src, victim, pos, aim, move)
	local body = victim:FindFirstChild("UpperTorso") or victim:FindFirstChild("Torso") or victim:FindFirstChild("HumanoidRootPart")
	if not body then
		return
	end
	aim = unit(aim * V(1, 0, 1), V(0, 0, -1))
	local style = STYLE[move.id] or STYLE.Flense
	local cut = last[src.model] or aim:Cross(UP)
	cut = if style.thrust then aim else unit(cut - aim * cut:Dot(aim) * 0.7, aim:Cross(UP))
	local s = begin({ kind = "Contact", src = src, cut = cut, scale = style.power, thrust = style.thrust })
	-- just past the body on the side the point leaves by, so the attacker's own back does not cover it
	s.pos = body.Position + (if style.thrust then aim * 0.6 + V(0, 0.7, 0) else cut * 0.7 - aim * body.Size.Z * 0.5) + V(0, 0.6, 0)
	-- the flash stays dark on a thrust: with the wound it would cross into a star
	s.flash, s.burst = beam(s, TEX.Flash, 2.4, 1, 2), beam(s, TEX.Burst, 2.2, 0.3, 1.3)
	s.flash.o.FaceCamera, s.burst.o.FaceCamera = true, true
	-- it goes out through the back: torn red and embers, thrown the way the blow went
	local out = if style.thrust then aim + UP * 0.12 elseif style.cleave then aim + UP * 0.5 elseif style.rise then UP + aim * 0.3 else cut + aim * 0.35 + UP * 0.12
	spray(src.model, s.pos, out, math.floor(7 * style.power), 8.5 * style.power, if style.thrust then 0.3 else 0.5, 2.3 * style.power)
	spray(src.model, s.pos, -out, 3, 4.5 * style.power, 0.8, 1.6)
	ember(s.pos, out, 14)
	ember(s.pos, UP - aim * 0.5, 8)
	-- each blow of a chain leaves its cut open on the target; the finisher sets them all off
	if style.cleave then
		sentence(src.model, body, aim)
	elseif style.lean then
		local line, bow = across(-aim, math.rad(style.lean + rng:NextNumber(-7, 7)))
		local lift = rng:NextNumber(-0.3, 0.8)
		petal(src.model, function()
			return if body.Parent then body.Position - aim * 1.4 + UP * lift else nil
		end, { line = line, bow = if move.id == "Reave" then -bow else bow, long = 6.4, width = 5, mark = true, on = body, through = 0.35 })
	end
	Ruin.flare(s.pos - aim * 1.5 + UP, 3 * style.power, 18 * style.power, 0.24)
	s.sparks = {}
	local n = if style.thrust then 6 else math.floor(8 * style.power + 0.5)
	for i = 1, n do
		local spread = if style.thrust then 0.3 elseif i <= n * 0.7 then 0.13 else 0.36
		local way = unit(cut + V(rng:NextNumber(-spread, spread), rng:NextNumber(-spread, spread) + 0.08, rng:NextNumber(-spread, spread)) - (if style.thrust then V() else aim * 0.2), cut)
		local k = beam(s, TEX.Spark, 2.5, 0.4, 1.4)
		k.o.FaceCamera = true
		s.sparks[i] = { k = k, vel = way * rng:NextNumber(38, 92) * style.power ^ 0.5, wait = rng:NextNumber(0, 0.03), life = rng:NextNumber(0.08, 0.2), w = rng:NextNumber(0.07, 0.15) }
	end
	s.arcs = {}
	for i in ARCS do
		s.arcs[i] = newArc(s)
	end
	for i = 1, if style.power > 1.3 then 4 else 3 do
		wisp(s.pos + V(rng:NextNumber(-1, 1), rng:NextNumber(-0.6, 1), rng:NextNumber(-1, 1)), unit(cut + UP * 0.4, UP), aim:Cross(UP), 2)
	end
	local at = Instance.new("Attachment")
	at.WorldPosition = s.pos
	at.Parent = workspace.Terrain
	table.insert(s.made, at)
	if style.thrust then -- the wound, face on to the player behind: all of it in one place, leaning
		s.wound = beam(s, TEX.Pierce, 4, 0.1, 1.1)
		s.side = aim:Cross(UP).Unit
	end
	if style.cleave then -- the finisher goes on into the road: two tongues of pressure parting ahead of the cut
		local skip = RaycastParams.new()
		skip.FilterDescendantsInstances = { src.model, victim, workspace:FindFirstChild("HollowCombatFX") }
		local floor = workspace:Raycast(body.Position, V(0, -9, 0), skip)
		if floor then
			s.floor, s.split = floor.Position + UP * 0.12, {}
			for i, turn in { 0.5, -0.62 } do
				s.split[i] = { k = beam(s, TEX.Burst, 0.3, 0, 1.6), way = CFrame.Angles(0, turn, 0) * aim, long = if i == 1 then 13 else 10 }
			end
		end
	end
	s.lamp = Instance.new("PointLight")
	s.lamp.Color, s.lamp.Range, s.lamp.Brightness = RED, 12, 0
	s.lamp.Parent = at
	return s
end
local function updateContact(s)
	local t = s.t
	local x = sat(t / 0.075)
	-- opens in one frame, then the back end races to the front
	local head, tail = 3.4 + 1.8 * x, -3.0 + 5.4 * x ^ 1.6
	local line = s.cut
	-- drawn on a plane that faces the camera, lying along the cut as the player sees it
	local view = unit(workspace.CurrentCamera.CFrame.Position - s.pos, UP)
	local flat = line - view * line:Dot(view)
	flat = if s.thrust or flat.Magnitude < 0.2 then unit(view:Cross(UP) + UP * 0.8, UP) else flat.Unit
	for i, a in s.arcs do
		local cfg = ARCS[i]
		local n = t - cfg[3]
		local turn = CFrame.fromAxisAngle(view, cfg[1])
		local l, open = turn * flat, 1 - (1 - sat(n / 0.16)) ^ 3
		local bow = view:Cross(l)
		drawArc(a, s.pos + view * 1.5 + bow * (0.3 + 0.9 * open), l, bow, (2.6 + 2.6 * open) * cfg[2] * s.scale, 4.6 * cfg[2] * s.scale, n)
	end
	if s.wound then -- snaps to full size within a frame, holds two, then shuts like an eye
		local y = sat(t / 0.14)
		local size = (4.5 + 1.9 * (1 - (1 - sat(t / 0.04)) ^ 2)) * s.scale
		local shut = 1 - ease((y - 0.45) / 0.55)
		strip(s.wound, s.pos - s.side * size * 0.5 * shut, s.pos + s.side * size * 0.5 * shut, s.cut:Cross(s.side), size)
		clear(s.wound, y ^ 5)
		s.wound.o.Enabled = y < 1
	end
	bolt(s.flash, s.pos + line * tail * s.scale, s.pos + line * head * s.scale, if x < 1 and not s.wound then 4.6 * s.scale * (1 - x) ^ 1.3 else 0)
	local b = sat((t - 0.016) / 0.15) -- one beat behind the flash: thrown forward, thinning
	local from = -0.6 + 3.2 * b ^ 1.5
	bolt(s.burst, s.pos + s.cut * from * s.scale, s.pos + s.cut * (3.4 + 2.6 * (1 - (1 - b) ^ 2)) * s.scale, if b > 0 and b < 1 then 3 * s.scale * (1 - b) ^ 0.8 else 0)
	if s.split then
		for i, g in s.split do
			local y = sat((t - 0.02 * i) / 0.26)
			local out = 1 - (1 - y) ^ 3
			g.k.o.Enabled = y > 0 and y < 1
			strip(g.k, s.floor + g.way * (g.long * 0.75 * y ^ 1.8 - 1), s.floor + g.way * (2 + g.long * out), g.way:Cross(UP), 4.4 * (1 - 0.5 * y))
			clear(g.k, y ^ 2.5)
		end
	end
	for _, k in s.sparks do
		local y = (t - k.wait) / k.life
		if y <= 0 or y >= 1 then
			k.k.o.Enabled = false
		else
			local n = t - k.wait
			local p = s.pos + s.cut * 0.8 + k.vel * n * (1 - 0.35 * y) - UP * 16 * n * n
			local v = k.vel * (1 - 0.7 * y) - UP * 32 * n
			bolt(k.k, p - v * 0.034, p, k.w * (1 - y * 0.7))
		end
	end
	s.lamp.Brightness = 0.2 * (1 - sat(t / 0.13))
	return t > 0.3
end

-- ------------------------------------------------------------------ running
Pressure.stats = { live = 0, ms = 0 }
function Pressure.step(dt)
	Ruin.step(dt)
	if #live == 0 then
		return
	end
	local c = os.clock()
	dt = math.min(dt, 0.4) -- keeps pace with the tail through a slow frame
	for i = #live, 1, -1 do
		local s = live[i]
		local ok, done = pcall(function()
			-- the strike's own time, so the cut holds with the tail through a hit-stop; after it, plain time
			local at = s.src.time and s.src.time()
			s.t = if at then math.max(at, s.t) else s.t + dt
			if not s.src.model.Parent or s.t > 4 then
				return true
			end
			if s.kind == "Petal" then
				return updatePetal(s)
			elseif s.kind == "Tongue" then
				return updateTongue(s)
			elseif s.kind == "Later" then
				if s.t >= s.wait then
					s.play()
					return true
				end
				return false
			end
			return if s.kind == "Cut" then updateCut(s) elseif s.kind == "Thrust" then updateThrust(s) else updateContact(s)
		end)
		if not ok then
			warn("[ExecutionerPressure] " .. tostring(done))
			Pressure.stats.error = tostring(done)
			done = true
		end
		if done then
			for _, o in s.made do
				o:Destroy()
			end
			table.remove(live, i)
		end
	end
	Pressure.stats.live, Pressure.stats.ms = #live, (os.clock() - c) * 1000
end
RunService:BindToRenderStep("ExecutionerPressure", Enum.RenderPriority.Last.Value - 10, Pressure.step)

function Pressure.init(folder)
	Ruin.init(folder)
end

--- Art is fetched ahead of time, on the kind of object that wears it: ids alone still left the first Beam a white slab.
function Pressure.prepare()
	local list = {}
	for _, v in TEX do
		for _, name in if type(v) == "table" then v else { v } do
			local b = Instance.new("Beam")
			b.Texture = art(name)
			table.insert(list, b)
		end
	end
	local puff = newPuff()
	table.insert(puffs, puff)
	game:GetService("ContentProvider"):PreloadAsync({ puff.e, table.unpack(list) })
	-- and drawn once, too small to see, so nothing is uploaded to the graphics card in the middle of a fight
	local s = { made = {} }
	local cam = workspace.CurrentCamera
	for _, b in list do
		local at = Instance.new("Attachment")
		local to = Instance.new("Attachment")
		at.Parent, to.Parent = workspace.Terrain, workspace.Terrain
		at.WorldPosition = cam.CFrame * V(0, 0, -20)
		to.WorldPosition = cam.CFrame * V(0.05, 0, -20)
		b.Attachment0, b.Attachment1, b.Width0, b.Width1, b.FaceCamera = at, to, 0.02, 0.02, true
		b.Transparency = NumberSequence.new(0.9)
		b.Parent = at
		table.insert(s.made, at)
		table.insert(s.made, to)
	end
	task.wait(1)
	for _, o in s.made do
		o:Destroy()
	end
end

return Pressure
