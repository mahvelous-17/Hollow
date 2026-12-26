--!strict
--[[
	The light Stormline gives off (client only), made of solid things: forked lightning, the cut a
	blade leaves, hits, current crawling over a target, and the road breaking under a slam.

	The shapes are Blender meshes (blender/stormline_fx_kit.py) in
	ReplicatedStorage.Hollow.Combat.StormlineFxKit, so they have a front and a back and a depth, go
	behind and in front of a body, and look right from any side. Around them: slabs of the road
	that heave up, chunks and embers that fly, bounce and come to rest, smoke that takes its light
	from the scene (tools/ui_art/stormline_smoke.py), and lamps that throw real shadows.

	Bolts are struck again with another mesh, turned another way, every few frames, which is what
	makes them flicker. Everything is pooled and runs off `step`, once a frame.
]]

local Debris = game:GetService("Debris")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local StormlineFX = {}

local function id(n: number): string
	return "rbxassetid://" .. n
end
local SMOKE = id(99753679304085) -- 4 x 4 frames
local SPARK = id(130039709626531)
StormlineFX.SLASH = id(91400295717669) -- the thin streak on a blade's own trail

local FAR = 180 -- studs from the camera at which nothing is drawn
local MAX_BOLTS = 18 -- on screen at once, everybody's together
local MAX_BITS = 70 -- chunks and embers
local MAX_LAMPS = 5
local RESTRIKE = 0.045 -- seconds a bolt keeps one shape
local GRAVITY = 78

local HOT = Color3.fromRGB(170, 255, 214) -- the channel itself
local LIT = Color3.fromRGB(30, 206, 128) -- its glow and forks
local DEEP = Color3.fromRGB(8, 84, 72) -- what it cools to
local BODY = Color3.fromRGB(14, 112, 84) -- the thick of a cut
local ASPHALT = Color3.fromRGB(58, 59, 63)

--[[ StormFx.json: the middle of each mesh from its own origin, and its size, at scale 1.
	Bolts run along +Z and are 10 long; bursts, webs and cracks have a radius of 1; a slash lies on
	a circle of radius 1 in the XZ plane and covers 150 degrees, its head 75 to the right. ]]
local KIT: { [string]: { Vector3 } } = {
	Bolt1Core = { Vector3.new(-0.0001, 0.2673, 4.998), Vector3.new(0.5799, 0.5788, 10.01) },
	Bolt1Sheath = { Vector3.new(0.0393, 0.2089, 5.488), Vector3.new(2.942, 2.709, 11.02) },
	Bolt2Core = { Vector3.new(-0.1464, 0.28, 4.998), Vector3.new(0.5016, 0.5984, 10.01) },
	Bolt2Sheath = { Vector3.new(0.3032, -0.085, 5.253), Vector3.new(3.762, 3.862, 10.54) },
	Bolt3Core = { Vector3.new(0.1867, -0.1091, 5), Vector3.new(0.6056, 0.8048, 10.01) },
	Bolt3Sheath = { Vector3.new(-0.1704, 0.1799, 4.999), Vector3.new(2.794, 2.956, 10.03) },
	Bolt4Core = { Vector3.new(0.3246, -0.2775, 5.005), Vector3.new(0.6857, 0.5989, 10.02) },
	Bolt4Sheath = { Vector3.new(1.205, 0.1159, 5.489), Vector3.new(3.275, 3.749, 11.01) },
	Arc1 = { Vector3.new(-0.2196, 0.4499, -0.0013), Vector3.new(0.4722, 0.9166, 2.017) },
	Arc2 = { Vector3.new(0.0896, 0.3965, 0.0003), Vector3.new(0.3103, 0.8058, 2.021) },
	Arc3 = { Vector3.new(-0.0696, 0.2559, -0.0003), Vector3.new(0.468, 0.5695, 2.016) },
	Burst1Core = { Vector3.new(-0.0918, -0.0114, 0.0346), Vector3.new(1.534, 1.481, 1.226) },
	Burst1Sheath = { Vector3.new(-0.1106, -0.0344, -0.2626), Vector3.new(1.577, 1.746, 1.502) },
	Burst2Core = { Vector3.new(-0.0366, -0.0018, -0.0795), Vector3.new(0.9235, 0.9751, 1.569) },
	Burst2Sheath = { Vector3.new(0.0133, -0.0687, 0.035), Vector3.new(1.524, 1.757, 1.627) },
	Slash1Edge = { Vector3.new(0, 0, -0.6289), Vector3.new(1.932, 0.0369, 0.7412) },
	Slash1Flow = { Vector3.new(0.112, 0.0149, -0.6222), Vector3.new(1.552, 0.4394, 0.6333) },
	Slash1Veins = { Vector3.new(0.0797, 0.0101, -0.6405), Vector3.new(1.704, 0.3393, 0.8144) },
	Slash2Edge = { Vector3.new(0, 0, -0.6289), Vector3.new(1.932, 0.0369, 0.7412) },
	Slash2Flow = { Vector3.new(0.1642, 0.0429, -0.6018), Vector3.new(1.47, 0.5986, 0.6109) },
	Slash2Veins = { Vector3.new(0.0331, 0.0143, -0.603), Vector3.new(1.536, 0.384, 0.6999) },
	Web1Core = { Vector3.new(0.0562, 0.0609, -0.029), Vector3.new(1.704, 0.1236, 1.318) },
	Web1Sheath = { Vector3.new(0.0812, 0.0462, -0.0766), Vector3.new(2.139, 0.1669, 1.568) },
	Web2Core = { Vector3.new(0.0476, 0.0732, -0.1017), Vector3.new(1.702, 0.1485, 1.553) },
	Web2Sheath = { Vector3.new(0.1162, 0.0691, -0.0179), Vector3.new(1.923, 0.1733, 1.844) },
	Crack1 = { Vector3.new(0.0472, 0.0569, -0.0553), Vector3.new(2.298, 0.2946, 2.066) },
	Crack1Seam = { Vector3.new(0.0254, 0.004, -0.0155), Vector3.new(1.738, 0.0259, 1.73) },
	Crack2 = { Vector3.new(-0.0111, 0.0585, -0.0159), Vector3.new(2.283, 0.283, 2.263) },
	Crack2Seam = { Vector3.new(-0.0252, 0.004, -0.0154), Vector3.new(1.829, 0.0258, 1.677) },
	Rock1 = { Vector3.new(0.0042, 0.022, 0.0187), Vector3.new(0.7569, 0.4668, 0.6382) },
	Rock2 = { Vector3.new(0.0162, 0.0021, -0.0092), Vector3.new(0.7595, 0.4706, 0.6805) },
	Rock3 = { Vector3.new(-0.0131, -0.013, -0.0233), Vector3.new(0.8532, 0.469, 0.6528) },
}

local folder: Folder
local eye = Vector3.zero
local last = 0

-- ------------------------------------------------------------------ meshes
local spare: { [string]: { BasePart } } = {}
local templates: Instance? = nil

local function plain(p: BasePart)
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
end

--- A mesh from the kit, hidden until it is placed. nil until the kit has arrived.
local function take(name: string, material: Enum.Material, color: Color3): BasePart?
	local list = spare[name]
	local p = list and table.remove(list)
	if not p then
		local tpl = templates and templates:FindFirstChild(name)
		if not tpl then
			return nil
		end
		p = (tpl:Clone()) :: BasePart
		plain(p :: BasePart)
	end
	local part = p :: BasePart
	part.Material, part.Color, part.Transparency = material, color, 0
	part.Parent = folder
	return part
end

local function give(p: BasePart)
	local list = spare[p.Name]
	if not list then
		list = {}
		spare[p.Name] = list
	end
	p.Parent = nil
	table.insert(list, p)
end

--- Put a mesh so its own origin sits at `cf`, stretched by `scale`.
local function place(p: BasePart, cf: CFrame, scale: Vector3)
	local def = KIT[p.Name]
	p.Size = def[2] * scale
	p.CFrame = cf * CFrame.new(def[1] * scale)
end

local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end

local function anyWay(): Vector3
	local y, a = rand(-1, 1), rand(0, 2 * math.pi)
	local r = math.sqrt(1 - y * y)
	return Vector3.new(r * math.cos(a), y, r * math.sin(a))
end

--- A frame at `at` whose Z runs along `dir`, rolled at random.
local function along(at: Vector3, dir: Vector3): CFrame
	return CFrame.lookAlong(at, -dir, if math.abs(dir.Unit.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis) * CFrame.Angles(0, 0, rand(0, 2 * math.pi))
end

--- What is dying cools from white to mint, or its last frames would be a chalky white line.
local function cooled(x: number): Color3
	return HOT:Lerp(LIT, math.clamp(x, 0, 1))
end

local function out3(x: number): number
	return 1 - (1 - math.clamp(x, 0, 1)) ^ 3
end

-- ------------------------------------------------------------------ things that live for a while
--- `draw(age, share of its life, seconds since the last frame)`; `done` puts its parts back.
type Live = { start: number, life: number, draw: (number, number, number) -> (), done: () -> () }
local living: { Live } = {}

local function live(life: number, draw: (number, number, number) -> (), done: () -> ())
	table.insert(living, { start = os.clock(), life = life, draw = draw, done = done })
	draw(0, 0, 0)
end

local function near(pos: Vector3): boolean
	return folder ~= nil and templates ~= nil and (pos - eye).Magnitude < FAR
end

-- ------------------------------------------------------------------ lamps
local lamps = 0
local spareLamps: { Attachment } = {}
local host: Part -- sits at the origin, so an attachment's place in it is its place in the world

local function attachment(pos: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Position = pos
	a.Parent = host
	return a
end

--- Light on the street and on whoever stands there, flickering out.
local function lamp(pos: Vector3, bright: number, range: number, life: number)
	if lamps >= MAX_LAMPS then
		return
	end
	lamps += 1
	local a = table.remove(spareLamps)
	if not a then
		a = attachment(pos)
		local l = Instance.new("PointLight")
		l.Color = LIT
		l.Shadows = true
		l.Parent = a
	end
	local at = a :: Attachment
	local light = at:FindFirstChildOfClass("PointLight") :: PointLight
	at.Position = pos
	light.Range = range
	light.Enabled = true
	live(life, function(_, x)
		light.Brightness = bright * (1 - x) ^ 1.6 * rand(0.65, 1)
	end, function()
		light.Enabled = false
		lamps -= 1
		table.insert(spareLamps, at)
	end)
end

-- ------------------------------------------------------------------ lightning
local bolts = 0

--- Forked lightning from a to b. `size` 1 suits its length; `life` in seconds; `wild` is how
--- far it strays.
function StormlineFX.bolt(a: Vector3, b: Vector3, size: number?, life: number?, wild: number?)
	local span = b - a
	local len = span.Magnitude
	if bolts >= MAX_BOLTS or len < 0.2 or not near(a) then
		return
	end
	bolts += 1
	local core: BasePart?, sheath: BasePart? = nil, nil
	local struck = -1
	local function drop()
		if core then
			give(core)
		end
		if sheath then
			give(sheath)
		end
		core, sheath = nil, nil
	end
	local thick = math.clamp((len / 10) ^ 0.7, 0.5, 1.5) * (size or 1)
	live(life or 0.12, function(age, x)
		if struck < 0 or age - struck >= RESTRIKE then
			struck = age
			drop()
			local name = "Bolt" .. math.random(4)
			core, sheath = take(name .. "Core", Enum.Material.Neon, HOT), take(name .. "Sheath", Enum.Material.Neon, LIT)
			local flip = math.random() < 0.3
			local cf = along(if flip then b else a, if flip then -span else span)
			local w = thick * rand(0.85, 1.2) * (0.7 + (wild or 0.25))
			local scale = Vector3.new(w, w, len / 10)
			if core and sheath then
				place(core, cf, scale)
				place(sheath, cf, scale)
			end
		end
		if core and sheath then
			core.Transparency = math.clamp((x - 0.55) / 0.45, 0, 1)
			core.Color = cooled((x - 0.2) * 2)
			sheath.Transparency = 0.3 + 0.7 * math.clamp((x - 0.3) / 0.7, 0, 1)
		end
	end, function()
		drop()
		bolts -= 1
	end)
end

-- ------------------------------------------------------------------ slashes
export type Slash = {
	radius: number, -- to the outer edge
	width: number, -- how full it is: 4 is as modelled
	from: number, -- degrees round the arc: 0 is straight ahead, 90 to the right
	to: number,
	sweep: number, -- seconds the head takes
	fade: number, -- and what is left after it
	span: number?,
}

--- A cut along part of a circle. `plane` gives its middle: -Z ahead, +X to the right, and the
--- circle lies in its XZ plane, so roll or pitch it to tilt the cut. It is asked again while the
--- head still moves, so the cut stays with the body.
function StormlineFX.slash(plane: () -> CFrame?, def: Slash)
	local first = plane()
	if not first or not near(first.Position) then
		return
	end
	local at: CFrame = first
	local one = "Slash" .. math.random(2)
	local edge = take(one .. "Edge", Enum.Material.Neon, HOT)
	local flow = take(one .. "Flow", Enum.Material.Neon, BODY)
	local glow = take(if one == "Slash1" then "Slash2Flow" else "Slash1Flow", Enum.Material.Neon, LIT)
	local veins = { take("Slash1Veins", Enum.Material.Neon, LIT), take("Slash2Veins", Enum.Material.Neon, HOT) }
	if not edge or not flow or not glow or not veins[1] or not veins[2] then
		return
	end
	local way = math.sign(def.to - def.from)
	local total = def.sweep + def.fade
	-- the head of the mesh turned to `deg`; the other way round it is laid on its back
	local function turned(deg: number): CFrame
		local cf = at * CFrame.Angles(0, -math.rad(deg - 75 * way), 0)
		return if way < 0 then cf * CFrame.Angles(0, 0, math.pi) else cf
	end
	live(total, function(age)
		if age < def.sweep then
			at = plane() or at
		end
		local go = math.clamp(age / def.sweep, 0, 1)
		local head = def.from + (def.to - def.from) * (1 - (1 - go) ^ 1.7)
		local left = math.clamp((age - def.sweep) / def.fade, 0, 1)
		local show = 1 - math.clamp(go * 3.2, 0, 1) -- it comes up out of nothing, not at full length
		local r = def.radius * (0.86 + 0.14 * go)
		local full = def.width / 4
		place(edge, turned(head), Vector3.new(r, r * (0.8 - 0.7 * left), r))
		edge.Transparency = math.max(show, 0.12 + 0.88 * left ^ 0.7)
		edge.Color = cooled(left * 3)
		-- the streams fall behind the edge, spread and fray as they die
		local lag = 7 * go + 16 * left
		local wide = r * (1 + 0.06 * left)
		local tall = r * full * (0.7 + 0.5 * go + 0.9 * left)
		place(flow, turned(head - way * lag * 0.6), Vector3.new(wide, tall, wide))
		flow.Transparency = math.max(show, 0.45 + 0.55 * left)
		place(glow, turned(head - way * lag), Vector3.new(wide * 0.985, tall * 1.15, wide * 0.985))
		glow.Transparency = math.max(show, 0.72 + 0.28 * left ^ 0.6)
		local beat = math.floor(age / 0.03) % 2 + 1
		for i, v in veins do
			local vein = v :: BasePart
			place(vein, turned(head - way * lag * 0.4), Vector3.new(wide, tall, wide))
			vein.Transparency = if i == beat then math.max(show, left ^ 1.5) else 1
			vein.Color = cooled(if i == 1 then 1 else left * 3)
		end
	end, function()
		give(edge)
		give(flow)
		give(glow)
		give(veins[1] :: BasePart)
		give(veins[2] :: BasePart)
	end)
end

-- ------------------------------------------------------------------ chunks and embers
type Bit = { p: BasePart, at: Vector3, v: Vector3, turn: CFrame, spin: Vector3, floor: number, age: number, life: number, size: Vector3, ember: boolean }
local bits: { Bit } = {}
local spareEmbers: { BasePart } = {}

local function floorUnder(pos: Vector3): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	for _ = 1, 4 do
		local hit = Workspace:Raycast(pos + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), params)
		if not hit then
			break
		end
		local who = hit.Instance:FindFirstAncestorOfClass("Model")
		if not who or not who:FindFirstChildOfClass("Humanoid") then
			return hit.Position.Y
		end
		params:AddToFilter(who)
	end
	return pos.Y - 3
end

local function throw(p: BasePart, at: Vector3, v: Vector3, floor: number, life: number, size: Vector3, ember: boolean)
	table.insert(bits, { p = p, at = at, v = v, turn = CFrame.Angles(rand(0, 6), rand(0, 6), rand(0, 6)), spin = anyWay() * rand(5, 15), floor = floor, age = 0, life = life, size = size, ember = ember })
end

local function dropBit(b: Bit)
	if b.ember then
		b.p.Parent = nil
		table.insert(spareEmbers, b.p)
	else
		give(b.p)
	end
end

local function stepBits(dt: number)
	for i = #bits, 1, -1 do
		local b = bits[i]
		b.age += dt
		if b.age >= b.life then
			dropBit(b)
			bits[i] = bits[#bits]
			bits[#bits] = nil
			continue
		end
		b.v -= Vector3.new(0, GRAVITY * dt, 0)
		b.at += b.v * dt
		local rest = b.floor + (if b.ember then 0.04 else b.size.Y * 0.4)
		if b.at.Y < rest and b.v.Y < 0 then
			b.at = Vector3.new(b.at.X, rest, b.at.Z)
			b.v = Vector3.new(b.v.X * 0.55, if b.v.Y < -7 then -b.v.Y * 0.36 else 0, b.v.Z * 0.55)
			b.spin *= 0.45
		end
		local left = 1 - b.age / b.life
		if b.ember then
			-- drawn out along the way it flies, cooling as it goes
			local fast = b.v.Magnitude
			local w = b.size.X * math.min(1, left * 2)
			b.p.Size = Vector3.new(w, w, math.clamp(fast * 0.01, 0.04, 0.35))
			b.p.CFrame = CFrame.lookAlong(b.at, if fast > 0.5 then b.v else Vector3.xAxis)
			b.p.Color = DEEP:Lerp(LIT, left)
		else
			local s = b.spin * dt
			b.turn = CFrame.Angles(s.X, s.Y, s.Z) * b.turn
			b.p.Size = b.size * math.min(1, left * 5)
			b.p.CFrame = CFrame.new(b.at) * b.turn
		end
	end
end

local function embers(pos: Vector3, dir: Vector3, count: number, speed: number)
	local floor = floorUnder(pos)
	local way = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis
	for _ = 1, math.min(count, MAX_BITS - #bits) do
		local p = table.remove(spareEmbers)
		if not p then
			p = Instance.new("Part")
			plain(p :: Part)
			p.Name = "Ember"
			p.Material = Enum.Material.Neon
		end
		(p :: BasePart).Parent = folder
		throw(p :: BasePart, pos, (way + anyWay() * 0.85 + Vector3.new(0, 0.25, 0)) * speed * rand(0.35, 1), floor, rand(0.3, 0.85), Vector3.one * rand(0.02, 0.045), true)
	end
end

--- Pieces of the road, thrown up and out.
local function rubble(ground: Vector3, radius: number, count: number, color: Color3)
	for i = 1, math.min(count, MAX_BITS - #bits) do
		local p = take("Rock" .. math.random(3), Enum.Material.Asphalt, color:Lerp(Color3.fromRGB(120, 122, 126), rand(0, 0.25)))
		if not p then
			return
		end
		p.CastShadow = true
		local a = (i + rand(-0.4, 0.4)) / count * 2 * math.pi
		local way = Vector3.new(math.cos(a), 0, math.sin(a))
		local s = 0.35 + 1.1 * math.random() ^ 2.2
		throw(p, ground + way * radius * rand(0.2, 0.6) + Vector3.new(0, 0.4, 0), way * rand(5, 17) + Vector3.new(0, rand(15, 36) / (0.7 + 0.5 * s), 0), ground.Y, rand(1.3, 2.1), KIT[p.Name][2] * s, false)
	end
end

-- ------------------------------------------------------------------ smoke and fine sparks
local function numbers(...: number): NumberSequence
	local v = { ... }
	local keys = {}
	for i = 1, #v, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(v[i], v[i + 1]))
	end
	return NumberSequence.new(keys)
end

--- Smoke that is dark unless something lights it. `ring`: it rolls outward along the road.
local function smoke(pos: Vector3, size: number, count: number, life: number, ring: boolean, thick: number)
	local at = attachment(pos)
	Debris:AddItem(at, life + 0.3)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = SMOKE
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.LightEmission = 0
	e.LightInfluence = 1
	e.Color = ColorSequence.new(Color3.fromRGB(196, 214, 208), Color3.fromRGB(150, 158, 160))
	e.Size = numbers(0, size * 0.45, 0.25, size * 0.85, 1, size * 1.35)
	e.Transparency = numbers(0, 1, 0.06, 1 - thick, 0.5, 1 - thick * 0.75, 1, 1)
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Rotation = NumberRange.new(-25, 25) -- the light in the picture comes from above
	e.RotSpeed = NumberRange.new(-14, 14)
	e.Drag = 3.2
	if ring then
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(82, 82)
		e.Speed = NumberRange.new(size * 1.2, size * 3)
		e.Acceleration = Vector3.new(0, 1.5, 0)
	else
		e.SpreadAngle = Vector2.new(180, 180)
		e.Speed = NumberRange.new(1, size * 0.9)
		e.Acceleration = Vector3.new(0, 3, 0)
	end
	e.Parent = at
	e:Emit(count)
end

local function sparks(pos: Vector3, dir: Vector3, count: number, speed: number)
	local at = attachment(pos)
	Debris:AddItem(at, 0.8)
	at.CFrame = CFrame.lookAlong(pos, if dir.Magnitude > 1e-3 then dir else Vector3.yAxis)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = SPARK
	e.Size = numbers(0, 0.42, 0.5, 0.28, 1, 0)
	e.Lifetime = NumberRange.new(0.14, 0.4)
	e.EmissionDirection = Enum.NormalId.Front
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Drag = 5
	e.Acceleration = Vector3.new(0, -45, 0)
	e.Squash = numbers(0, 1.6, 1, 0.5)
	e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 1.6
	e.Parent = at
	e:Emit(count)
end

--- Sparks alone, off a blade or a guard.
function StormlineFX.sparks(pos: Vector3, dir: Vector3, count: number, speed: number)
	if near(pos) then
		sparks(pos, dir, count, speed)
		embers(pos, dir, math.ceil(count * 0.4), speed * 0.8)
	end
end

-- ------------------------------------------------------------------ hits
--- A hit: a star of shards that bursts out of the point, lightning thrown out of it on all
--- sides, embers along `dir`, smoke, and light on everything near.
function StormlineFX.burst(pos: Vector3, dir: Vector3, size: number)
	if not near(pos) then
		return
	end
	local core = take("Burst" .. math.random(2) .. "Core", Enum.Material.Neon, HOT)
	if not core then
		return
	end
	local turn = CFrame.new(pos) * CFrame.Angles(rand(0, 6), rand(0, 6), rand(0, 6))
	local r = size * 0.5
	live(0.2, function(_, x)
		-- shards shoot out, then thin away while they still travel
		local s = r * (0.25 + 0.75 * out3(x * 2.4))
		place(core, turn, Vector3.one * s)
		core.Transparency = math.clamp((x - 0.35) / 0.65, 0, 1) ^ 0.8
		core.Color = cooled((x - 0.3) * 2)
	end, function()
		give(core)
	end)
	local arcs: BasePart? = nil
	local struck = -1
	live(0.12 + size * 0.012, function(age, x)
		if struck < 0 or age - struck >= RESTRIKE then
			struck = age
			if arcs then
				give(arcs)
			end
			arcs = take("Burst" .. math.random(2) .. "Sheath", Enum.Material.Neon, LIT)
			if arcs then
				place(arcs, CFrame.new(pos) * CFrame.Angles(rand(0, 6), rand(0, 6), rand(0, 6)), Vector3.one * r * (0.6 + 0.5 * out3(x * 1.6)))
			end
		end
		if arcs then
			arcs.Transparency = 0.1 + 0.9 * math.clamp((x - 0.4) / 0.6, 0, 1)
		end
	end, function()
		if arcs then
			give(arcs)
		end
	end)
	embers(pos, dir, math.round(3 + size * 0.7), 20 + size * 2)
	sparks(pos, dir, math.round(4 + size), 26 + size * 3)
	smoke(pos, size * 0.42, if size > 8 then 5 else 3, 0.8, false, 0.32)
	lamp(pos + Vector3.new(0, 0.6, 0) - dir * 1.5, 1.6 + size * 0.14, 9 + size, 0.22 + size * 0.01)
end

--- Current that keeps crawling over a body for `life` seconds: small arcs that leap from one
--- place on it to the next, all round it.
function StormlineFX.crawl(part: BasePart, size: number, life: number)
	if not near(part.Position) then
		return
	end
	local arcs: { { p: BasePart, on: CFrame } } = {}
	local struck = -1
	local function drop()
		for _, a in arcs do
			give(a.p)
		end
		table.clear(arcs)
	end
	live(life, function(age, x)
		if struck < 0 or age - struck >= 0.055 then
			struck = age
			drop()
			for i = 1, if x < 0.6 then 5 else 3 do
				local p = take("Arc" .. math.random(3), Enum.Material.Neon, if i % 2 == 0 then HOT else LIT)
				if p then
					-- a place on the body, the arc lying along it and leaping away from it
					local a = rand(0, 2 * math.pi)
					local away = Vector3.new(math.cos(a), rand(-0.2, 0.2), math.sin(a)).Unit
					local side = away:Cross(anyWay()).Unit
					local s = size * rand(0.12, 0.24)
					local at = Vector3.new(away.X * size * 0.2, rand(-0.42, 0.34) * size, away.Z * size * 0.14)
					table.insert(arcs, { p = p, on = CFrame.fromMatrix(at, away:Cross(side), away, side) })
					place(p, part.CFrame * arcs[#arcs].on, Vector3.new(s * 1.3, s, s))
				end
			end
		end
		for _, a in arcs do
			local s = a.p.Size / KIT[a.p.Name][2]
			a.p.CFrame = part.CFrame * a.on * CFrame.new(KIT[a.p.Name][1] * s)
		end
	end, drop)
end

-- ------------------------------------------------------------------ the road
--- Lightning spreading over the road round `pos`, `size` studs across. `broken`: the road gives
--- way under it as well, and glows in the cracks until it cools.
function StormlineFX.ground(pos: Vector3, size: number, life: number, ignore: { Instance }?, broken: boolean?)
	if not near(pos) then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	local hit: RaycastResult? = nil
	for _ = 1, 4 do -- through anyone standing there
		hit = Workspace:Raycast(pos + Vector3.new(0, 1, 0), Vector3.new(0, -9, 0), params)
		local who = hit and hit.Instance:FindFirstAncestorOfClass("Model")
		if not who or not who:FindFirstChildOfClass("Humanoid") then
			break
		end
		params:AddToFilter(who)
		hit = nil
	end
	if not hit then
		return
	end
	local up = hit.Normal
	local spot = hit.Position
	local flat = CFrame.fromMatrix(spot, up:Cross(Vector3.zAxis).Unit, up)

	local core: BasePart?, sheath: BasePart? = nil, nil
	local struck, count = -1, 0
	local function drop()
		if core then
			give(core)
		end
		if sheath then
			give(sheath)
		end
		core, sheath = nil, nil
	end
	live(life, function(age, x)
		-- it runs out over the road, then strikes again and again, weaker
		if struck < 0 or age - struck >= 0.07 + 0.05 * count then
			struck = age
			count += 1
			drop()
			local name = "Web" .. math.random(2)
			core, sheath = take(name .. "Core", Enum.Material.Neon, HOT), take(name .. "Sheath", Enum.Material.Neon, LIT)
			if core and sheath then
				local cf = flat * CFrame.Angles(0, rand(0, 6), 0)
				local r = size / 2 * (if count == 1 then 0.55 else rand(0.88, 1.05))
				local scale = Vector3.new(r, math.min(r, 7), r)
				place(core, cf, scale)
				place(sheath, cf, scale)
			end
		end
		if core and sheath then
			local wane = math.clamp((age - struck) / 0.14, 0, 1)
			core.Transparency = math.clamp(math.max((x - 0.35) / 0.4, wane * 0.6), 0, 1)
			core.Color = cooled(math.max(wane, x * 2))
			sheath.Transparency = math.clamp(0.1 + math.max((x - 0.5) / 0.5, wane * 0.35), 0, 1)
		end
	end, drop)
	lamp(spot + up * 2.2, if broken then 3.2 else 1.8, size * 1.1, life * 1.1)

	if not broken then
		smoke(spot + up * 0.6, size * 0.2, 5, 1, true, 0.25)
		return
	end
	local color = if hit.Instance.Color.G > 0.42 then ASPHALT else hit.Instance.Color
	local n = "Crack" .. math.random(2)
	local slabs, seam = take(n, Enum.Material.Asphalt, color:Lerp(Color3.fromRGB(104, 106, 110), 0.2)), take(n .. "Seam", Enum.Material.Neon, HOT)
	if slabs and seam then
		slabs.CastShadow = true
		local cf = flat * CFrame.Angles(0, rand(0, 6), 0)
		local r = size * 0.33
		live(2.6, function(age)
			local rise = math.clamp(age / 0.13, 0, 1)
			local over = rise + 0.28 * math.sin(math.min(rise, 1) * math.pi) -- past its height and back
			local sink = math.clamp((age - 1.9) / 0.7, 0, 1) ^ 2
			local s = r * (0.75 + 0.25 * out3(rise))
			place(slabs, cf * CFrame.new(0, -0.5 * sink, 0), Vector3.new(s, math.max(r * 1.25 * over * (1 - 0.9 * sink), 0.02), s))
			slabs.Transparency = math.clamp(sink * 2 - 1, 0, 1)
			local cool = math.clamp(age / 1.5, 0, 1)
			place(seam, cf, Vector3.new(s, r * 1.6, s))
			seam.Color = if cool < 0.25 then HOT:Lerp(LIT, cool * 4) else LIT:Lerp(DEEP, (cool - 0.25) / 0.75)
			seam.Transparency = math.clamp(math.max(cool ^ 2.2, 0.25 * rand(0, 1)), 0, 1)
		end, function()
			give(slabs)
			give(seam)
		end)
	end
	rubble(spot, size * 0.33, 18, color)
	embers(spot + up * 0.4, up, 14, 38)
	smoke(spot + up * 0.8, size * 0.26, 11, 1.7, true, 0.5)
end

-- ------------------------------------------------------------------ frame
function StormlineFX.step(now: number, camera: Vector3)
	eye = camera
	local dt = math.clamp(now - last, 0, 1 / 15)
	last = now
	for i = #living, 1, -1 do
		local l = living[i]
		local age = now - l.start
		if age >= l.life then
			table.remove(living, i)
			l.done()
		else
			l.draw(math.max(age, 0), math.clamp(age / l.life, 0, 1), dt)
		end
	end
	stepBits(dt)
end

function StormlineFX.init(parent: Folder)
	folder = parent
	host = Instance.new("Part")
	plain(host)
	host.Name = "StormlineLight"
	host.Transparency = 1
	host.Size = Vector3.one * 0.05
	host.CFrame = CFrame.identity
	host.Parent = parent
	task.spawn(function()
		local shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
		local kit = shared:WaitForChild("StormlineFxKit", 20)
		if not kit then
			return
		end
		local list: { any } = kit:GetChildren()
		table.insert(list, SMOKE)
		table.insert(list, SPARK)
		table.insert(list, StormlineFX.SLASH)
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
		templates = kit
	end)
end

return StormlineFX
