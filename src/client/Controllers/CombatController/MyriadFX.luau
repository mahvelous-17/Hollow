--!strict
--[[
	Myriad's own effects (client only). Its light is a liquid that hardens: what the tails throw off is
	wet, sets into dark crystal with rose light inside, and shatters.

	- streak  a thin line of light after a spear, with crystal splinters setting along it
	- trail   the ghost of a centipede that runs after a spear. Loud, so only Burrow has it
	- cut     a sweep: a burning edge, a torn sheet of liquid behind it, crystal teeth along the rim
	- thorns  crystal that bursts out of the road over roots of light, stands, and shatters
	- drill   three blades wound round a line
	- splash  heavy liquid thrown up: eight solid shapes, one for each moment
	- burst   a hit: a star of crystal, a splash, shards, drops that land and lie on the road

	The shapes and their surfaces are Blender meshes (blender/myriad_fx_kit.py) in
	ReplicatedStorage.Hollow.Combat.MyriadFxKit; the mist is simulated (tools/ui_art/myriad_mist.py).
	Solid things here never fade like a picture: they grow, shrink or break. Everything is pooled and
	runs off `step`, once a frame.
]]

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MyriadFX = {}

local MIST = "rbxassetid://90981995617520" -- 8 x 8 frames, once through
MyriadFX.MIST = MIST
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local FAR = 180 -- studs from the camera at which nothing is drawn
local MAX_LINKS = 90 -- on screen at once, everybody's together
local MAX_BITS = 80
local MAX_LAMPS = 4
local MAX_THORNS = 26
local GRAVITY = 78

local HOT = Color3.fromRGB(236, 74, 142) -- where the light is deepest
local LIT = Color3.fromRGB(186, 10, 88)
local DEEP = Color3.fromRGB(74, 6, 74) -- what it cools to
local WINE = Color3.fromRGB(66, 4, 38) -- the liquid
local INK = Color3.fromRGB(52, 16, 66) -- the mist
MyriadFX.GLOW = LIT

--[[ MyriadFx.json: the middle of each mesh from its own origin, and its size, at scale 1. What each
	one is and which way it faces is written in blender/myriad_fx_kit.py. ]]
local KIT: { [string]: { Vector3 } } = {
	LinkCore = { Vector3.new(0, 0, 0), Vector3.new(0.2164, 0.1152, 1.24) },
	LinkBlades = { Vector3.new(0, 0.0019, 0.3407), Vector3.new(2.0034, 0.2089, 1.3399) },
	CutEdge = { Vector3.new(0, 0, -0.6305), Vector3.new(1.9357, 0.0376, 0.7444) },
	CutSheet = { Vector3.new(0.2297, -0.004, -0.6212), Vector3.new(1.3928, 0.367, 0.6923) },
	CutComb = { Vector3.new(-0.0293, 0, -0.6873), Vector3.new(2.0174, 0.102, 0.9696) },
	Thorns1 = { Vector3.new(0.0969, 0.6016, 0.232), Vector3.new(2.2703, 1.6798, 1.7903) },
	Thorns2 = { Vector3.new(0.0798, 0.6204, 0.2999), Vector3.new(2.3282, 1.7231, 2.0527) },
	Thorns3 = { Vector3.new(0.1819, 0.6286, 0.059), Vector3.new(2.0948, 1.7517, 2.2722) },
	Star = { Vector3.new(0.1612, 0.2, -0.134), Vector3.new(1.5703, 1.3644, 1.6719) },
	Shard1 = { Vector3.new(-0.0131, 0.0115, 0), Vector3.new(0.3056, 0.1867, 1) },
	Shard2 = { Vector3.new(0.0308, 0.0035, 0), Vector3.new(0.2432, 0.1694, 1) },
	Shard3 = { Vector3.new(-0.0029, -0.007, 0), Vector3.new(0.2303, 0.1527, 1) },
	Drill = { Vector3.new(-0.0258, 0.0085, -0.0042), Vector3.new(1.5317, 1.5366, 1.0124) },
	DrillCore = { Vector3.new(0.0266, -0.0321, -0.0022), Vector3.new(1.7087, 1.646, 1.0065) },
	Veins = { Vector3.new(-0.1607, 0, -0.0162), Vector3.new(1.9207, 0.0255, 1.6616) },
	Splash1 = { Vector3.new(-0.0009, 0.1169, -0.0008), Vector3.new(0.829, 0.4856, 0.8352) },
	Splash2 = { Vector3.new(-0.0004, 0.1873, -0.0016), Vector3.new(0.9203, 0.5236, 0.9299) },
	Splash3 = { Vector3.new(-0.0016, 0.2468, -0.0047), Vector3.new(1.0141, 0.6188, 1.1502) },
	Splash4 = { Vector3.new(0.0126, 0.2925, 0.0002), Vector3.new(1.2567, 0.7542, 1.4597) },
	Splash5 = { Vector3.new(0.0319, 0.3068, 0.0104), Vector3.new(1.551, 0.9129, 1.8159) },
	Splash6 = { Vector3.new(0.0179, 0.3409, 0.0111), Vector3.new(1.8097, 0.9616, 2.2294) },
	Splash7 = { Vector3.new(-0.1484, 0.3681, 0.2494), Vector3.new(1.8215, 0.9257, 2.2333) },
	Splash8 = { Vector3.new(-0.1678, 0.3471, 0.2862), Vector3.new(2.1559, 0.8599, 2.699) },
}

local folder: Folder
local host: Part -- sits at the origin, so an attachment's place in it is its place in the world
local kit: Instance? = nil
local eye = Vector3.zero

local function near(pos: Vector3): boolean
	return kit ~= nil and (pos - eye).Magnitude < FAR
end

local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end

local function out3(x: number): number
	return 1 - (1 - math.clamp(x, 0, 1)) ^ 3
end

--- Rises past 1 and settles back: something hard driven out fast.
local function spring(x: number): number
	local t = math.clamp(x, 0, 1) - 1
	return 1 + 2.4 * t * t * t + 1.4 * t * t
end

local function anyWay(): Vector3
	local y, a = rand(-1, 1), rand(0, 2 * math.pi)
	local r = math.sqrt(1 - y * y)
	return Vector3.new(r * math.cos(a), y, r * math.sin(a))
end

--- A frame at `at` with +Y along `up`, turned at random round it.
local function standing(at: Vector3, up: Vector3): CFrame
	local n = if up.Magnitude > 1e-3 then up.Unit else Vector3.yAxis
	local side = n:Cross(if math.abs(n.Z) > 0.9 then Vector3.xAxis else Vector3.zAxis).Unit
	return CFrame.fromMatrix(at, side, n) * CFrame.Angles(0, rand(0, 2 * math.pi), 0)
end

local function numbers(...: number): NumberSequence
	local v = { ... }
	local keys = {}
	for i = 1, #v, 2 do
		keys[(i + 1) // 2] = NumberSequenceKeypoint.new(v[i], v[i + 1])
	end
	return NumberSequence.new(keys)
end

-- ------------------------------------------------------------------ meshes
local spare: { [string]: { BasePart } } = {}

local function plain(p: BasePart)
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
end

--- A mesh from the kit; with a colour it is pure light, without one it wears its own surface.
local function take(name: string, light: Color3?): BasePart?
	local list = spare[name]
	local p = list and table.remove(list)
	if not p then
		local tpl = kit and kit:FindFirstChild(name)
		if not tpl then
			return nil
		end
		p = tpl:Clone() :: BasePart
		plain(p :: BasePart)
	end
	local part = p :: BasePart
	if light then
		part.Material, part.Color = Enum.Material.Neon, light
	end
	part.Transparency = 0
	part.Parent = folder
	return part
end

local function give(p: BasePart?)
	if p then
		local list = spare[p.Name]
		if not list then
			list = {}
			spare[p.Name] = list
		end
		p.Parent = nil
		table.insert(list, p)
	end
end

--- Put a mesh so its own origin sits at `cf`, stretched by `scale`.
local function put(p: BasePart?, cf: CFrame, scale: Vector3)
	if p then
		local def = KIT[p.Name]
		p.Size = def[2] * scale:Max(Vector3.one * 0.01)
		p.CFrame = cf * CFrame.new(def[1] * scale)
	end
end

-- ------------------------------------------------------------------ things that live for a while
--- `draw(age, share of its life)`; `done` puts its parts back. Returning true from draw ends it.
type Live = { start: number, life: number, draw: (number, number) -> any, done: () -> () }
local living: { Live } = {}

local function live(life: number, draw: (number, number) -> any, done: () -> ())
	table.insert(living, { start = os.clock(), life = life, draw = draw, done = done })
	draw(0, 0)
end

-- ------------------------------------------------------------------ light
local lamps = 0
local spareLamps: { Attachment } = {}

local function attachment(cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.CFrame = cf
	a.Parent = host
	return a
end

local function lamp(pos: Vector3, bright: number, range: number, life: number)
	if lamps >= MAX_LAMPS then
		return
	end
	lamps += 1
	local a = table.remove(spareLamps)
	if not a then
		a = attachment(CFrame.new(pos))
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 60, 160)
		l.Shadows = true
		l.Parent = a
	end
	local at = a :: Attachment
	local light = at:FindFirstChildOfClass("PointLight") :: PointLight
	at.Position = pos
	light.Range = range
	light.Enabled = true
	live(life, function(_, x)
		light.Brightness = bright * (1 - x) ^ 1.8
	end, function()
		light.Enabled = false
		lamps -= 1
		table.insert(spareLamps, at)
	end)
end

-- ------------------------------------------------------------------ particles
local function spot(pos: Vector3, dir: Vector3, life: number): ParticleEmitter
	local d = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis
	local a = attachment(CFrame.lookAlong(pos, d, if math.abs(d.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis))
	Debris:AddItem(a, life + 0.5)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.EmissionDirection = Enum.NormalId.Front
	e.Parent = a
	return e
end

--- Dark mist that rolls out along `dir` and thins.
function MyriadFX.mist(pos: Vector3, dir: Vector3, size: number, count: number, spread: number?)
	if not near(pos) then
		return
	end
	local e = spot(pos, dir, 1.3)
	e.Texture = MIST
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(214, 34, 138)), ColorSequenceKeypoint.new(0.22, Color3.fromRGB(112, 24, 104)), ColorSequenceKeypoint.new(1, INK) })
	e.LightEmission, e.LightInfluence = 0.12, 0.45
	e.Size = numbers(0, size * 0.6, 0.3, size * 1.1, 1, size * 1.6)
	e.Transparency = numbers(0, 0.35, 0.3, 0.45, 1, 1)
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(size * 0.6, size * 2.6)
	local s = spread or 60
	e.SpreadAngle = Vector2.new(s, s)
	e.Drag = 4
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-50, 50)
	e:Emit(count)
end

--- Glints: splinters too small to be more than light.
function MyriadFX.glints(pos: Vector3, dir: Vector3, count: number, speed: number)
	if not near(pos) then
		return
	end
	local e = spot(pos, dir, 0.9)
	e.Texture = SPARK
	e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, HOT), ColorSequenceKeypoint.new(0.4, LIT), ColorSequenceKeypoint.new(1, DEEP) })
	e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 2.5
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Size = numbers(0, 0.42, 0.5, 0.22, 1, 0)
	e.Squash = numbers(0, 2.2, 0.4, 1, 1, 0)
	e.Lifetime = NumberRange.new(0.2, 0.7)
	e.Speed = NumberRange.new(speed * 0.35, speed)
	e.SpreadAngle = Vector2.new(55, 55)
	e.Drag = 4.5
	e.Acceleration = Vector3.new(0, -26, 0)
	e:Emit(count)
end

-- ------------------------------------------------------------------ shards and drops
type Bit = { p: BasePart, at: Vector3, v: Vector3, turn: CFrame, spin: Vector3, floor: number, age: number, life: number, size: number, drop: boolean, lain: boolean }
local bits: { Bit } = {}
local spareDrops: { BasePart } = {}

local function ground(pos: Vector3, far: number, ignore: { Instance }?): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or { folder :: Instance }
	for _ = 1, 5 do -- through whoever stands there, down to the road
		local hit = Workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -far - 2, 0), params)
		if not hit then
			return nil
		end
		local who = hit.Instance:FindFirstAncestorOfClass("Model")
		if not who or not who:FindFirstChildOfClass("Humanoid") then
			return hit
		end
		params:AddToFilter(who)
	end
	return nil
end

local function throw(p: BasePart, at: Vector3, v: Vector3, floor: number, life: number, size: number, drop: boolean)
	table.insert(bits, { p = p, at = at, v = v, turn = CFrame.Angles(rand(0, 6), rand(0, 6), rand(0, 6)), spin = anyWay() * rand(6, 20), floor = floor, age = 0, life = life, size = size, drop = drop, lain = false })
end

local function retire(b: Bit)
	if b.drop then
		b.p.Parent = nil
		table.insert(spareDrops, b.p)
	else
		give(b.p)
	end
end

local function stepBits(dt: number)
	for i = #bits, 1, -1 do
		local b = bits[i]
		b.age += dt
		if b.age >= b.life then
			retire(b)
			bits[i] = bits[#bits]
			bits[#bits] = nil
			continue
		end
		local left = 1 - b.age / b.life
		if b.lain then
			-- a drop lies where it fell, spreads, and dries up
			local w = b.size * math.min(3.2, 1.6 + b.age * 5) * math.min(1, left * 2.5)
			b.p.Size = Vector3.new(w, 0.07, w * 0.8)
			continue
		end
		b.v -= Vector3.new(0, GRAVITY * dt, 0)
		b.at += b.v * dt
		if b.at.Y < b.floor + 0.05 and b.v.Y < 0 then
			b.at = Vector3.new(b.at.X, b.floor + 0.05, b.at.Z)
			if b.drop then
				b.lain = true
				b.p.CFrame = CFrame.new(b.at) * CFrame.Angles(0, rand(0, 6), 0)
				continue
			end
			b.v = Vector3.new(b.v.X * 0.55, if b.v.Y < -7 then -b.v.Y * 0.38 else 0, b.v.Z * 0.55)
			b.spin *= 0.5
		end
		if b.drop then
			local fast = b.v.Magnitude -- drawn out along the way it flies
			b.p.Size = Vector3.new(b.size, b.size, b.size * math.clamp(1 + fast * 0.03, 1, 2.6))
			b.p.CFrame = CFrame.lookAlong(b.at, if fast > 0.5 then b.v else Vector3.xAxis)
		else
			local s = b.spin * dt
			b.turn = CFrame.Angles(s.X, s.Y, s.Z) * b.turn
			put(b.p, CFrame.new(b.at) * b.turn, Vector3.one * (b.size * math.min(1, left * 3)))
		end
	end
end

--- Crystal splinters thrown out along `dir`. They bounce.
function MyriadFX.shards(pos: Vector3, dir: Vector3, count: number, speed: number, size: number, floor: number?)
	if not near(pos) then
		return
	end
	local hit = if floor then nil else ground(pos, 20)
	local low = floor or (if hit then hit.Position.Y else pos.Y - 20)
	local way = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis
	for _ = 1, math.min(count, MAX_BITS - #bits) do
		local p = take("Shard" .. math.random(3))
		if not p then
			return
		end
		throw(p, pos + anyWay() * size * 0.5, (way + anyWay() * 0.8 + Vector3.new(0, 0.3, 0)) * speed * rand(0.35, 1), low, rand(0.5, 1.1), size * rand(0.5, 1.2), false)
	end
end

local function drops(pos: Vector3, dir: Vector3, count: number, speed: number, size: number)
	local hit = ground(pos, 20)
	local floor = if hit then hit.Position.Y else pos.Y - 20
	local way = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis
	for _ = 1, math.min(count, MAX_BITS - #bits) do
		local p = table.remove(spareDrops)
		if not p then
			local new = Instance.new("Part")
			plain(new)
			new.Name = "Drop"
			new.Material = Enum.Material.SmoothPlastic
			new.Color = WINE
			new.Reflectance = 0.12
			local round = Instance.new("SpecialMesh")
			round.MeshType = Enum.MeshType.Sphere
			round.Parent = new
			p = new
		end
		local drop = p :: BasePart
		drop.Parent = folder
		throw(drop, pos, (way + anyWay() * 0.7 + Vector3.new(0, 0.35, 0)) * speed * rand(0.3, 1), floor, rand(0.9, 1.8), size * rand(0.5, 1.2), true)
	end
end

-- ------------------------------------------------------------------ the pieces
local SPLASHES = 8

--- Heavy liquid thrown up along `dir`. `size` is about how far it reaches.
function MyriadFX.splash(pos: Vector3, dir: Vector3, size: number, life: number?)
	if not near(pos) then
		return
	end
	local frame = 0
	local part: BasePart? = nil
	local cf = standing(pos, dir)
	live(life or 0.42, function(_, x)
		local at = out3(x * 1.05) ^ 0.9 * SPLASHES -- fast out, then it hangs
		local now = math.min(math.floor(at) + 1, SPLASHES)
		if now ~= frame then
			frame = now
			give(part)
			part = take("Splash" .. now)
		end
		-- it swells a little within each shape, so the change between two is not seen
		local s = size * 0.95 * (1 + 0.05 * (at % 1)) * (1 - 0.65 * math.clamp((x - 0.7) / 0.3, 0, 1) ^ 2)
		put(part, cf, Vector3.new(s, s * 1.25, s))
	end, function()
		give(part)
	end)
	drops(pos, dir, math.round(3 + size), 14 + size * 2.4, 0.16 + size * 0.022)
end

local links = 0

--- Calls `segment` for each `long` studs that `getTip` moves.
local function follow(getTip: () -> Vector3?, duration: number, long: number, segment: (Vector3, Vector3) -> ())
	local last: Vector3? = nil
	live(duration, function()
		local tip = getTip()
		if not tip then
			return true
		end
		if not last then
			if near(tip) then
				last = tip
			end
			return false
		end
		local from = last :: Vector3
		local gap = (tip - from).Magnitude
		if gap > long * 14 then
			last = tip -- it jumped: no line across the street
		elseif gap >= long * 0.85 then
			local n = math.max(1, math.round(gap / long))
			for k = 1, n do
				segment(from:Lerp(tip, (k - 1) / n), from:Lerp(tip, k / n))
			end
			last = tip
		end
		return false
	end, function() end)
end

--- The ghost of a centipede runs after `getTip` for `duration` seconds. Each segment springs open as
--- the spear leaves it, holds, then folds and breaks. `size`: how far its legs reach to each side.
function MyriadFX.trail(getTip: () -> Vector3?, duration: number, size: number, hold: number?)
	local long = size * 0.78
	local face = Vector3.yAxis
	local stay = hold or 0.2
	local count = 0
	local function segment(a: Vector3, b: Vector3)
		if links >= MAX_LINKS then
			return
		end
		local core, blades = take("LinkCore", HOT), take("LinkBlades")
		if not core or not blades then
			give(core)
			give(blades)
			return
		end
		links += 1
		count += 1
		local d = (b - a).Unit
		-- the legs spread across the line of sight, so they read from wherever one stands
		local see = eye - b
		see -= d * see:Dot(d)
		face = if see.Magnitude > 1e-2 then see.Unit else face
		local cf = CFrame.lookAlong((a + b) / 2, d, face) * CFrame.Angles(0, 0, 0.22 * math.sin(count * 1.9))
		local len = (b - a).Magnitude
		local breaks = count % 3 == 0
		live(stay + 0.17, function(age)
			local open = spring(age / 0.09)
			local shut = math.clamp((age - stay) / 0.17, 0, 1)
			local w = size * (0.12 + 0.88 * open) * (1 - shut ^ 2)
			-- a ripple of steps runs down the body
			local walk = 1 + 0.10 * math.sin(age * 42 - count * 1.1)
			put(blades, cf * CFrame.new(0, 0, shut * size * 0.4), Vector3.new(w * walk, size * (1 - 0.6 * shut), long * (1 + 0.9 * shut)))
			local c = size * 0.42 * (1 - shut) * (1 - 0.35 * math.clamp(age / stay, 0, 1))
			put(core, cf, Vector3.new(c, c, len * 1.02))
			core.Color = HOT:Lerp(LIT, math.clamp(age / stay * 1.4, 0, 1)):Lerp(DEEP, shut)
			core.Transparency = shut
			if breaks and shut > 0.25 then
				breaks = false
				MyriadFX.shards(cf.Position, d, 1, 9, size * 0.45)
			end
		end, function()
			links -= 1
			give(core)
			give(blades)
		end)
	end
	follow(getTip, duration, long, segment)
end

--- A thin line of light after `getTip`. Crystal splinters set along it, stand a moment and fall.
--- `size`: about how long a splinter is.
function MyriadFX.streak(getTip: () -> Vector3?, duration: number, size: number)
	local count = math.random(6)
	follow(getTip, duration, size * 0.9, function(a: Vector3, b: Vector3)
		if links >= MAX_LINKS then
			return
		end
		links += 1
		count += 1
		local core = take("LinkCore", HOT)
		local splinter = take("Shard" .. math.random(3))
		local d = (b - a).Unit
		local cf = CFrame.lookAlong((a + b) / 2, d, if math.abs(d.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis)
		-- each leans back from the way the spear went, a new side every time
		local set = cf * CFrame.Angles(0, 0, count * 1.25) * CFrame.Angles(math.rad(rand(28, 52)), 0, 0)
		local long = size * rand(0.7, 1.25)
		local len = (b - a).Magnitude
		local fell = false
		local falls = rand(0.24, 0.36)
		live(0.4, function(age)
			local line = math.clamp(age / 0.13, 0, 1)
			local c = size * 0.42 * (1 - line)
			put(core, cf, Vector3.new(c, c, len * 1.02))
			if core then
				core.Color = HOT:Lerp(LIT, line)
				core.Transparency = line ^ 2
			end
			if splinter and not fell then
				local grown = long * spring(age / 0.08)
				put(splinter, set * CFrame.new(0, 0, grown * 0.5), Vector3.new(grown * 0.8, grown * 0.8, grown))
				if age > falls then
					fell = true
					give(splinter)
					splinter = nil
					if count % 3 == 0 then
						MyriadFX.shards(cf.Position, d, 1, 7, long * 0.55)
					end
				end
			end
		end, function()
			links -= 1
			give(core)
			give(splinter)
		end)
	end)
end

export type Cut = {
	radius: number, -- to the edge
	from: number, -- degrees round the arc: 0 is straight ahead, 90 to the right
	to: number,
	sweep: number, -- seconds the head takes
	fade: number, -- and what is left after it
}

--- A cut along part of a circle. `plane` gives its middle: -Z ahead, +X to the right, and the circle
--- lies in its XZ plane. It is asked again while the head still moves, so the cut stays with the body.
function MyriadFX.cut(plane: () -> CFrame?, def: Cut)
	local first = plane()
	if not first or not near(first.Position) then
		return
	end
	local at: CFrame = first
	local edge, sheet, under = take("CutEdge", HOT), take("CutSheet"), take("CutSheet")
	local teeth: { BasePart? } = {}
	local long: { number } = {}
	for k = 1, 6 do
		teeth[k] = take("Shard" .. math.random(3))
		long[k] = def.radius * rand(0.16, 0.28)
	end
	local way = math.sign(def.to - def.from)
	-- the head of the mesh turned to `deg`; the other way round it is laid on its back
	local function turned(deg: number): CFrame
		local cf = at * CFrame.Angles(0, -math.rad(deg - 75 * way), 0)
		return if way < 0 then cf * CFrame.Angles(0, 0, math.pi) else cf
	end
	local shed = false
	live(def.sweep + def.fade, function(age)
		if age < def.sweep then
			at = plane() or at
		end
		local go = math.clamp(age / def.sweep, 0, 1)
		local head = def.from + (def.to - def.from) * (1 - (1 - go) ^ 1.7)
		local left = math.clamp((age - def.sweep) / def.fade, 0, 1)
		local r = def.radius * (0.7 + 0.3 * math.min(go * 1.6, 1))
		local thin = math.min(go * 3, 1) -- it opens out of the first instant
		put(edge, turned(head), Vector3.new(r, r * thin * 1.5 * (1 - left), r))
		if edge then
			edge.Color = HOT:Lerp(LIT, left * 2)
			edge.Transparency = math.max(1 - thin, left ^ 0.8)
		end
		-- the liquid falls behind the edge, spreads and sinks
		local sink = CFrame.new(0, -1.6 * left * left, 0)
		local tall = r * thin * (0.75 + 0.5 * go) * (1 - left ^ 3)
		put(sheet, sink * turned(head - way * (4 * go + 15 * left)), Vector3.new(r, tall, r))
		put(under, sink * turned(head - way * (16 * go + 30 * left)) * CFrame.Angles(0, 0, 0.09), Vector3.new(r * 0.9, tall * 1.2, r * 0.9))
		-- crystal sets along the rim as the head goes by, leaning after it, and is gone before the liquid
		for k, tooth in teeth do
			local behind = 8 + 15 * k
			local deg = head - way * behind
			local grown = long[k] * spring((go * 1.5 - k * 0.12) / 0.4) * (1 - math.clamp(left * 1.8, 0, 1) ^ 2)
			put(tooth, at * CFrame.Angles(0, -math.rad(deg), 0) * CFrame.new(0, 0, -r) * CFrame.Angles(0.25 * math.sin(k * 2.3), -way * 0.95, 0) * CFrame.new(0, 0, -grown * 0.45), Vector3.new(grown, grown, grown))
		end
		for _, p in { sheet, under } do
			if p then
				p.Transparency = math.clamp((left - 0.45) / 0.55, 0, 1)
			end
		end
		if left > 0.3 and not shed then
			shed = true
			for k = 0, 3 do
				local a = math.rad(head - way * (12 + 32 * k))
				local p = at * Vector3.new(math.sin(a) * r, 0, -math.cos(a) * r)
				local along = at:VectorToWorldSpace(Vector3.new(math.cos(a), 0.2, math.sin(a))) * way
				MyriadFX.shards(p, along, 2, 16, def.radius * 0.07)
			end
		end
	end, function()
		give(edge)
		give(sheet)
		give(under)
		for _, tooth in teeth do
			give(tooth)
		end
	end)
end

local standingNow = 0

--- Crystal bursts out of the road under `pos`: roots of light first, then the spikes, which stand for
--- `hold` seconds and shatter. `size`: their radius; `lean` tips them that way.
function MyriadFX.thorns(pos: Vector3, size: number, hold: number, lean: Vector3?, quiet: boolean?)
	if not near(pos) or standingNow >= MAX_THORNS then
		return
	end
	local hit = ground(pos, 26)
	if not hit then
		return
	end
	local mesh = take("Thorns" .. math.random(3))
	local veins = if quiet then nil else take("Veins", LIT)
	standingNow += 1
	local up = hit.Normal + (lean or Vector3.zero)
	local cf = standing(hit.Position, up)
	local flat = standing(hit.Position + hit.Normal * rand(0.04, 0.09), hit.Normal)
	local wide = size * rand(0.9, 1.1)
	local broken = false
	live(hold + 0.75, function(age)
		local rise = spring(age / 0.13)
		local wear = math.clamp((age - hold) / 0.1, 0, 1)
		if mesh then
			if wear < 1 then
				-- it creaks before it goes
				local shake = if age > hold - 0.12 then CFrame.Angles(rand(-0.03, 0.03), 0, rand(-0.03, 0.03)) else CFrame.identity
				put(mesh, cf * shake, Vector3.new(wide * (0.55 + 0.45 * rise), size * 1.05 * math.max(rise, 0.02), wide * (0.55 + 0.45 * rise)))
			else
				give(mesh)
				mesh = nil
			end
		end
		if wear > 0.2 and not broken then
			broken = true
			local n = math.round(2 + size * 0.9)
			MyriadFX.shards(hit.Position + up.Unit * size * 0.9, Vector3.yAxis, n, 12 + size * 2, 0.35 + size * 0.17, hit.Position.Y)
			MyriadFX.glints(hit.Position + up.Unit * size * 0.8, Vector3.yAxis, n + 3, 16 + size * 2)
			if not quiet then
				MyriadFX.mist(hit.Position + up.Unit * size * 0.5, Vector3.yAxis, size * 0.7, 2)
			end
		end
		if veins then
			local spread = size * 2.1 * (0.25 + 0.75 * out3(age / 0.2))
			local cool = math.clamp((age - 0.15) / (hold + 0.5), 0, 1)
			put(veins, flat, Vector3.new(spread, size * 1.6, spread))
			veins.Color = HOT:Lerp(LIT, math.min(age * 6, 1)):Lerp(DEEP, cool)
			veins.Transparency = cool ^ 2
		end
	end, function()
		standingNow -= 1
		give(mesh)
		give(veins)
	end)
end

--- Thorns running along a line on the road, each a moment after the last.
function MyriadFX.row(from: Vector3, to: Vector3, count: number, size: number, time: number, hold: number)
	local way = to - from
	local dir = if way.Magnitude > 1e-2 then way.Unit else Vector3.xAxis
	local side = dir:Cross(Vector3.yAxis)
	for k = 1, count do
		local x = (k - 0.5) / count
		task.delay(time * x, function()
			local s = if k % 2 == 0 then 1 else -1
			MyriadFX.thorns(from + way * x + side * s * size * 0.45, size * rand(0.8, 1.15), hold, side * s * 0.35 + dir * 0.3, k % 2 == 0)
		end)
	end
end

--- Three blades wound round a line and boring along it. `place`: its middle, -Z the way it drives.
function MyriadFX.drill(place: () -> CFrame?, radius: number, length: number, life: number)
	local first = place()
	if not first or not near(first.Position) then
		return
	end
	local at: CFrame = first
	local blades, core = take("Drill"), take("DrillCore", HOT)
	live(life, function(age, x)
		at = place() or at
		local open = out3(age / 0.12)
		local gone = math.clamp((x - 0.72) / 0.28, 0, 1)
		local r = radius * open * (1 - gone ^ 2 * 0.9)
		local cf = at * CFrame.new(0, 0, -length * 0.25 * gone) * CFrame.Angles(0, 0, age * 26)
		put(blades, cf, Vector3.new(r, r, length * (0.5 + 0.5 * open)))
		put(core, cf, Vector3.new(r * 1.02, r * 1.02, length * (0.5 + 0.5 * open)))
		if core then
			core.Color = HOT:Lerp(LIT, x)
			core.Transparency = gone
		end
	end, function()
		give(blades)
		give(core)
	end)
end

--- A hit going off along `dir`. `size` is about how far it reaches.
function MyriadFX.burst(pos: Vector3, dir: Vector3, size: number)
	if not near(pos) then
		return
	end
	local star = take("Star")
	local cf = standing(pos, dir)
	live(0.26, function(age, x)
		local s = size * 0.62 * spring(age / 0.08) * (1 - math.clamp((x - 0.5) / 0.5, 0, 1) ^ 2)
		put(star, cf * CFrame.Angles(0, 0.5 * x, 0), Vector3.new(s, s * 1.15, s))
	end, function()
		give(star)
	end)
	MyriadFX.splash(pos, dir, size * 0.62, 0.40)
	MyriadFX.shards(pos, dir, math.round(3 + size * 0.6), 20 + size * 2.5, 0.3 + size * 0.07)
	MyriadFX.glints(pos, dir, math.round(8 + size * 1.2), 28 + size * 3)
	MyriadFX.mist(pos, dir, size * 0.42, math.round(2 + size * 0.25))
	lamp(pos + (if dir.Magnitude > 0 then dir.Unit else Vector3.yAxis) * 0.5, 2 + size * 0.2, 9 + size, 0.3 + size * 0.02)
end

--- Only the light and mist of something large landing or tearing loose.
function MyriadFX.flare(pos: Vector3, bright: number, range: number, life: number)
	if near(pos) then
		lamp(pos, bright, range, life)
	end
end

-- ------------------------------------------------------------------ running it
local before = os.clock()
local kept: { BasePart } = {}
local keptAt: { CFrame } = {}

function MyriadFX.step(now: number, camera: CFrame)
	eye = camera.Position
	if #kept > 0 then -- they ride behind the camera, where nobody sees them
		local behind = camera * CFrame.new(0, 0, 25)
		for k = 1, #kept do
			keptAt[k] = behind
		end
		Workspace:BulkMoveTo(kept, keptAt, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local dt = math.clamp(now - before, 0, 1 / 20)
	before = now
	if #bits > 0 then
		stepBits(dt)
	end
	-- drawing one may add others, so those wait for the next frame
	for i = #living, 1, -1 do
		local l = living[i]
		local age = now - l.start
		if age >= l.life or l.draw(math.max(age, 0), math.clamp(age / l.life, 0, 1)) == true then
			table.remove(living, i)
			l.done()
		end
	end
end

function MyriadFX.init(parent: Folder)
	folder = parent
	host = Instance.new("Part")
	plain(host)
	host.Name = "MyriadLight"
	host.Transparency = 1
	host.Size = Vector3.one * 0.05
	host.CFrame = CFrame.identity
	host.Parent = parent
	task.spawn(function()
		local shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
		local found = shared:WaitForChild("MyriadFxKit", 20)
		if not found then
			warn("[Myriad] MyriadFxKit missing; its effects are off")
			return
		end
		local list: { any } = found:GetDescendants()
		table.insert(list, MIST)
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
		kit = found
		-- one of each shape stays in the world. Without that the engine lets go of the mesh, and the
		-- next blow comes without it: loading it again takes longer than the blow does.
		for name in KIT do
			local p = take(name)
			if p then
				p.CFrame = CFrame.new(0, -200, 0)
				table.insert(kept, p)
			end
		end
	end)
end

return MyriadFX
