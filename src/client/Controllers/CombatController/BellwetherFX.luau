--!strict
--[[
	Bellwether's fire (client only). Every flame is a solid shape with ridges, a dark rim and painted
	light on it (blender/bellwether_fire_kit.py), so it turns, overlaps and has a near and a far side. It wears one of four
	skins, from fresh to burnt out, and tears apart instead of fading.

	cut      the crescent a fist leaves: a white-hot blade along the path of the knuckles, and a fan of
	         flames that stand up off it as it passes
	comet    flames that stream back all round something that charges
	bloom    flames thrown out of a hit, toward whoever looks. It opens from the middle, so the target shows through
	horns    a pair of ram's horns of fire that coil out of a heavy blow. Bellwether's own mark
	crown    a ring of flames that runs out along the ground
	plume    a pillar of flames that turns as it rises

	A punch shows one or two of these, never a pile. When a blow stops on its target its strokes stop
	too (`freeze`), and all of it is gone before the next punch of a string lands. Parts are pooled, and
	everything runs off `step`, once a frame. The shapes are in ReplicatedStorage.Hollow.Combat.BellwetherFireKit.
]]

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BellwetherFX = {}

BellwetherFX.LICK = "rbxassetid://86921538826781" -- 4 x 4 frames, once through
local EMBER = "rbxasset://textures/particles/sparkles_main.dds"

local FAR = 180 -- studs from the camera at which nothing is drawn
local MAX_LAMPS = 4
local MAX_PIECES = 190 -- flames on screen at once, everybody's together

local PALE = Color3.fromRGB(255, 214, 130)
local ORANGE = Color3.fromRGB(255, 112, 20)
local RED = Color3.fromRGB(170, 26, 6)

--[[ Each mesh as it was imported: its middle from its own origin, and its size, at scale 1. The importer
	turns a mesh half round, which `put` undoes. In the kit's own axes: a Flame is rooted at the origin,
	stands along +Y and is blown toward +X; the Blade is part of a circle of radius 1 in the XZ plane, its
	head at -Z and its tail toward +X; a Horn faces +Z. ]]
local KIT: { [string]: { Vector3 } } = {
	Flame1 = { Vector3.new(-0.1646, 0.5, -0.0067), Vector3.new(1.0304, 1, 0.3497) },
	Flame2 = { Vector3.new(-0.2594, 0.5, 0.0334), Vector3.new(1.2197, 1, 0.3478) },
	Flame3 = { Vector3.new(-0.1251, 0.48, -0.0198), Vector3.new(0.9407, 0.96, 0.3198) },
	Blade = { Vector3.new(-0.5089, 0, 0.1855), Vector3.new(1.0178, 0.1184, 1.6567) },
	HornR = { Vector3.new(-0.1477, -0.0819, -0.1369), Vector3.new(0.855, 1.0084, 0.4222) },
	HornL = { Vector3.new(0.1477, -0.0819, -0.1369), Vector3.new(0.855, 1.0084, 0.4222) },
}
local HALF_ROUND = CFrame.Angles(0, math.pi, 0)
local AWAY = CFrame.new(0, 6000, 0) -- where spare parts wait

local folder: Folder
local kit: Instance? = nil
local host: Part -- sits at the origin, so an attachment's place in it is its place in the world
local ready = false
local eye = CFrame.identity

local function near(pos: Vector3): boolean
	return ready and (pos - eye.Position).Magnitude < FAR
end

local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end

local function sat(x: number): number
	return math.clamp(x, 0, 1)
end

local function out3(x: number): number
	return 1 - (1 - sat(x)) ^ 3
end

local function unit(v: Vector3, other: Vector3): Vector3
	return if v.Magnitude > 1e-4 then v.Unit else other
end

local function numbers(...: number): NumberSequence
	local v = { ... }
	local keys = {}
	for i = 1, #v, 2 do
		keys[(i + 1) // 2] = NumberSequenceKeypoint.new(v[i], v[i + 1])
	end
	return NumberSequence.new(keys)
end

-- ------------------------------------------------------------------ things that live for a while
type Live = { src: Model?, age: number, life: number, held: number, draw: (number) -> (), done: () -> () }
local living: { Live } = {}

--- `src`: whose blow it belongs to, so that it stops when the blow does.
local function live(src: Model?, life: number, draw: (number) -> (), done: () -> ())
	table.insert(living, { src = src, age = 0, life = life, held = 0, draw = draw, done = done })
	draw(0)
end

--- The blow stopped on its target: what it has drawn stops with it.
function BellwetherFX.freeze(src: Model, duration: number)
	for _, l in living do
		if l.src == src then
			l.held = math.max(l.held, duration)
		end
	end
end

-- ------------------------------------------------------------------ solid flames
type Piece = { shape: string, stage: number, part: BasePart? }
local spares: { [string]: { BasePart } } = {}
local pieces = 0

local function newPart(shape: string, stage: number): BasePart?
	local from = kit and kit:FindFirstChild(shape)
	local skins = kit and kit:FindFirstChild("Skins")
	local skin = skins and skins:FindFirstChild("Skin" .. stage)
	if not from or not skin then
		return nil
	end
	local p = from:Clone() :: BasePart
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Name = shape .. stage
	p.CFrame = AWAY
	skin:Clone().Parent = p
	p.Parent = folder
	return p
end

local function give(p: BasePart)
	local list = spares[p.Name]
	if not list then
		list = {}
		spares[p.Name] = list
	end
	p.CFrame = AWAY
	table.insert(list, p)
end

local function piece(shape: string): Piece?
	if pieces >= MAX_PIECES then
		return nil
	end
	pieces += 1
	return { shape = shape, stage = 0, part = nil }
end

--- Which skin it wears; 0 or 5 for none, which hides it.
local function dress(k: Piece, stage: number): BasePart?
	if k.stage ~= stage then
		if k.part then
			give(k.part)
			k.part = nil
		end
		k.stage = stage
		if stage >= 1 and stage <= 4 then
			local list = spares[k.shape .. stage]
			k.part = list and table.remove(list) or newPart(k.shape, stage)
		end
	end
	return k.part
end

local function put(k: Piece, stage: number, cf: CFrame, scale: Vector3)
	local p = dress(k, stage)
	if p then
		local def = KIT[k.shape]
		p.Size = def[2] * scale
		p.CFrame = cf * HALF_ROUND * CFrame.new(def[1] * scale)
	end
end

local function drop(list: { Piece })
	for _, k in list do
		dress(k, 0)
	end
	pieces -= #list
end

local function flames(count: number): { Piece }
	local list = {}
	for i = 1, count do
		local k = piece("Flame" .. (i % 3 + 1))
		if k then
			table.insert(list, k)
		end
	end
	return list
end

--- Stand a flame on `foot`, its tips toward `up` and bent over toward `blow`.
local function stand(k: Piece, stage: number, foot: Vector3, up: Vector3, blow: Vector3, long: number, wide: number)
	local y = unit(up, Vector3.yAxis)
	local x = unit(blow - y * blow:Dot(y), y:Cross(if math.abs(y.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis).Unit)
	put(k, stage, CFrame.fromMatrix(foot, x, y, x:Cross(y)), Vector3.new(wide, math.max(long, 0.05), wide * 1.5))
end

--- 0 to 1 as it shoots up, a little past it on the way.
local function spring(x: number): number
	local t = sat(x)
	return t * (1 + 0.55 * math.sin(t * math.pi))
end

--- Which of the four pictures to show `t` seconds after it was spent; 5 when it is over.
local function stageAt(t: number, ends: { number }): number
	local stage = 1
	while stage <= 4 and t > ends[stage] do
		stage += 1
	end
	return stage
end

-- ------------------------------------------------------------------ light and sparks
local lamps = 0
local spareLamps: { Attachment } = {}

local function attachment(cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.CFrame = cf
	a.Parent = host
	return a
end

--- Firelight on the street and on whoever stands there.
local function lamp(pos: Vector3, bright: number, range: number, life: number)
	if lamps >= MAX_LAMPS then
		return
	end
	lamps += 1
	local a = table.remove(spareLamps)
	if not a then
		a = attachment(CFrame.new(pos))
		local l = Instance.new("PointLight")
		l.Color = ORANGE
		l.Shadows = false
		l.Parent = a
	end
	local at = a :: Attachment
	local light = at:FindFirstChildOfClass("PointLight") :: PointLight
	at.Position = pos
	light.Range = range
	light.Enabled = true
	live(nil, life, function(age)
		light.Brightness = bright * (1 - sat(age / life)) ^ 1.6
	end, function()
		light.Enabled = false
		lamps -= 1
		table.insert(spareLamps, at)
	end)
end

--- Burning chips thrown out as streaks, that slow, drift up and wink out.
function BellwetherFX.embers(pos: Vector3, dir: Vector3, count: number, speed: number)
	if not near(pos) then
		return
	end
	local d = unit(dir, Vector3.yAxis)
	local a = attachment(CFrame.lookAlong(pos, d, if math.abs(d.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis))
	Debris:AddItem(a, 1.5)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.EmissionDirection = Enum.NormalId.Front
	e.Texture = EMBER
	e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, PALE), ColorSequenceKeypoint.new(0.3, ORANGE), ColorSequenceKeypoint.new(1, RED) })
	e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 2.5
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Size = numbers(0, 0.3, 0.5, 0.18, 1, 0)
	e.Squash = numbers(0, 1.8, 0.4, 0.7, 1, 0)
	e.Lifetime = NumberRange.new(0.3, 0.8)
	e.Speed = NumberRange.new(speed * 0.35, speed)
	e.SpreadAngle = Vector2.new(48, 48)
	e.Drag = 3.4
	e.Acceleration = Vector3.new(0, 4, 0)
	e.Parent = a
	e:Emit(count)
end

-- ------------------------------------------------------------------ the pieces
export type Cut = {
	ahead: Vector3, -- of the body that throws it: 0 degrees
	side: Vector3, -- 90 degrees
	up: Vector3, -- the way its flames stand
	middle: Vector3,
	radius: number, -- to the knuckles
	wide: number, -- how far the flames stand off
	from: number, -- degrees
	to: number,
	sweep: number, -- seconds the fist takes
	slow: number?, -- how long it takes to burn out, 1 is usual
}
local SPENT = { 0.075, 0.15, 0.225, 0.3 }
local TALL_LEAN, SHORT_LEAN = math.rad(8), math.rad(54) -- outward: a row of tall flames, and a low one in front of it

--- The stroke a fist leaves along part of a circle. `body` is asked again while the fist still moves, so
--- the fire stays with it; then it is left hanging.
function BellwetherFX.cut(src: Model?, body: () -> CFrame?, def: Cut)
	local first = body()
	if not first or not near(first.Position) then
		return
	end
	local frame: CFrame = first
	local blade = piece("Blade")
	local list = flames(12)
	local long, when = {}, {}
	for i in list do
		local f = (i - 0.5) / #list
		when[i] = (1 - (1 - f) ^ (1 / 1.6)) * def.sweep -- the fist goes by
		long[i] = def.wide * (0.42 + 0.72 * math.min(f / 0.75, 1)) * (if f > 0.9 then 0.7 else 1) * (if i % 2 == 0 then rand(0.95, 1.15) else rand(0.62, 0.8))
	end
	local slow = def.slow or 1
	local way = math.sign(def.to - def.from)
	local span = math.abs(math.rad(def.to - def.from)) * def.radius / math.max(#list, 1)
	lamp(frame:PointToWorldSpace(def.middle + def.ahead * def.radius * 0.7), 2, 13, def.sweep + 0.25)
	live(src, def.sweep + SPENT[4] * slow + 0.05, function(age)
		if age <= def.sweep then
			frame = body() or frame
		end
		local go = sat(age / def.sweep)
		local gone = math.max(age - def.sweep, 0) / slow
		local head = def.from + (def.to - def.from) * (1 - (1 - go) ^ 1.6)
		local grow = 1 + 0.10 * out3(gone / SPENT[4])
		local r = def.radius * (0.9 + 0.1 * go) * grow
		local function spot(deg: number): (Vector3, Vector3)
			local t = math.rad(deg)
			return def.ahead * math.cos(t) + def.side * math.sin(t), (def.side * math.cos(t) - def.ahead * math.sin(t)) * way
		end
		if blade then
			local out, on = spot(head)
			local o, x = frame:VectorToWorldSpace(out), frame:VectorToWorldSpace(-on)
			local thick = r * (0.5 + 0.8 * go) * (1 - 0.6 * sat(gone / SPENT[4]))
			put(blade, stageAt(gone, SPENT), CFrame.fromMatrix(frame:PointToWorldSpace(def.middle), x, (-o):Cross(x), -o), Vector3.new(r, thick, r))
		end
		for i, k in list do
			local f = (i - 0.5) / #list
			local mine = age - when[i]
			if mine <= 0 then
				dress(k, 0)
				continue
			end
			local late = gone - 0.06 * f -- the far end burns out first
			local out, on = spot(def.from + (def.to - def.from) * f)
			local fan = if i % 2 == 0 then TALL_LEAN else SHORT_LEAN
			local up = def.up * math.cos(fan) + out * math.sin(fan)
			local foot = def.middle + out * (r - 0.15) + up * (0.5 * sat(late / SPENT[4]))
			local tall = long[i] * spring(mine / 0.08) * (1 + 0.25 * sat(late / SPENT[4]))
			local wide = math.max(long[i] * 0.85, span * 1.9) * (0.5 + 0.5 * sat(mine / 0.05)) * (1 - 0.45 * sat(late / SPENT[4]))
			stand(k, stageAt(late, SPENT), frame:PointToWorldSpace(foot), frame:VectorToWorldSpace(up), frame:VectorToWorldSpace(-on), tall, wide)
		end
	end, function()
		drop(list)
		if blade then
			drop({ blade })
		end
	end)
end

--- Flames that stream back all round something that charges: `head()` is its front and the way it goes.
function BellwetherFX.comet(src: Model?, head: () -> (Vector3?, Vector3), long: number, wide: number, run: number)
	local first, way = head()
	if not first or not near(first) then
		return
	end
	local pos: Vector3 = first
	local list = flames(9)
	local seed = rand(0, 6)
	live(src, run + SPENT[4], function(age)
		if age <= run then
			local p, w = head()
			if p then
				pos, way = p, w
			end
		end
		local gone = math.max(age - run, 0)
		local reach = out3(age / 0.14)
		local cf = CFrame.lookAlong(pos, way, if math.abs(way.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis)
		for i, k in list do
			-- each leaves the front, slides back along the stream and goes out, over and over
			local flow = (age * 4.5 + i * 0.382) % 1
			local turn = seed + i * 2.4 + age * 5
			local round = cf.RightVector * math.cos(turn) + cf.UpVector * math.sin(turn)
			local up = round * (0.62 - 0.35 * flow) - way
			local stage = if gone > 0 then stageAt(gone, SPENT) else 1 + math.floor(flow * 2.6)
			stand(k, stage, pos + round * wide * 0.13 - way * (long * 0.5 * flow), up, -way, long * 0.55 * reach * (1 - 0.35 * flow), wide * 0.8 * (1 - 0.4 * flow))
		end
	end, function()
		drop(list)
	end)
end

local OPENS = { 0.045, 0.11, 0.185, 0.26 }

--- Flames thrown out of a hit, round the line of sight of whoever is looking and partly toward them.
function BellwetherFX.bloom(pos: Vector3, size: number)
	if not near(pos) then
		return
	end
	local list = flames(8)
	local dirs, spin = {}, {}
	local turn = rand(0, 2 * math.pi)
	for i in list do
		local a = turn + (i + rand(-0.3, 0.3)) / #list * 2 * math.pi
		local flat = eye.RightVector * math.cos(a) + eye.UpVector * math.sin(a)
		dirs[i] = unit(flat - eye.LookVector * (if i % 2 == 0 then rand(0.35, 0.9) else rand(-0.5, 0.1)), flat)
		spin[i] = { size * (if i % 2 == 0 then rand(0.34, 0.42) else rand(0.44, 0.56)), rand(0, 0.03) }
	end
	local across = eye.LookVector
	live(nil, OPENS[4] + 0.03, function(age)
		for i, k in list do
			local mine = math.max(age - spin[i][2], 0)
			local late = out3(mine / OPENS[4])
			local d = dirs[i]
			stand(k, stageAt(mine, OPENS), pos + d * size * (0.05 + 0.24 * late), d, d:Cross(across), spin[i][1] * (0.5 + 0.5 * spring(mine / 0.05)), size * 0.42 * (1 - 0.4 * late))
		end
	end, function()
		drop(list)
	end)
	lamp(pos - eye.LookVector, 2 + size * 0.15, 8 + size, 0.3)
end

local CURLS = { 0.1, 0.19, 0.28, 0.37 }

--- A pair of ram's horns that coil out of a heavy blow, one to each side of `pos`.
function BellwetherFX.horns(pos: Vector3, size: number)
	if not near(pos) then
		return
	end
	for _, side in { -1, 1 } do
		local k = piece(if side > 0 then "HornR" else "HornL")
		if k then
			live(nil, CURLS[4], function(age)
				local go = out3(age / 0.14)
				local late = out3(age / CURLS[4])
				local wide = size * (0.3 + 0.7 * go + 0.1 * late)
				local right = unit(eye.RightVector * Vector3.new(1, 0, 1), Vector3.xAxis)
				-- it swings up and out from the blow as it unrolls, and turns its side to you
				local cf = CFrame.fromMatrix(pos + right * (side * wide * 0.5) + Vector3.yAxis * (wide * 0.26 * go), right, Vector3.yAxis)
				put(k, stageAt(age, CURLS), cf * CFrame.Angles(0, side * (0.9 - 1.3 * late), 0) * CFrame.Angles(0, 0, side * (1.2 * (1 - go) - 0.1)), Vector3.new(wide, wide, wide * 1.3))
			end, function()
				drop({ k })
			end)
		end
	end
end

local RUNS = { 0.12, 0.22, 0.31, 0.4 }

--- A ring of flames that runs out along the ground from radius `r0` to `r1`.
function BellwetherFX.crown(ground: Vector3, r0: number, r1: number, tall: number)
	if not near(ground) then
		return
	end
	local list = flames(if r1 > 7 then 28 else 18)
	local turn = rand(0, 2 * math.pi)
	local each = {}
	for i in list do
		each[i] = { rand(0.65, 1.15), rand(0, 0.05) }
	end
	live(nil, RUNS[4], function(age)
		local go = out3(age / RUNS[4])
		for i, k in list do
			local a = turn + i / #list * 2 * math.pi + 0.5 * go
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local r = (r0 + (r1 - r0) * go) * (if i % 2 == 0 then 1 else 0.93)
			local wide = math.clamp(2 * math.pi * r / #list * 1.4, tall * 0.4, tall * 0.62)
			stand(k, stageAt(age + each[i][2], RUNS), ground + out * r, Vector3.yAxis + out * (if i % 2 == 0 then 0.35 else 0.05), Vector3.new(-out.Z, 0, out.X), tall * each[i][1] * spring(age / 0.09) * (1 - 0.25 * go), wide)
		end
	end, function()
		drop(list)
	end)
end

--- A pillar of flames that jumps out of the ground and turns as it goes: one tall, the rest round it.
function BellwetherFX.plume(foot: Vector3, wide: number, tall: number)
	if not near(foot) then
		return
	end
	local list = flames(8)
	local seed = rand(0, 6)
	local each = {}
	for i in list do
		each[i] = if i == 1 then 1 elseif i == 2 then 0.8 else rand(0.38, 0.62)
	end
	live(nil, RUNS[4], function(age)
		local late = sat(age / RUNS[4])
		for i, k in list do
			local a = seed + i * 1.05 + age * 5
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local off = if i <= 2 then 0.04 else 0.24
			stand(k, stageAt(age + 0.012 * i, RUNS), foot + out * (wide * off * (1 + 0.5 * late)) + Vector3.yAxis * (tall * 0.07 * late), Vector3.yAxis + out * (if i <= 2 then 0.05 else 0.4), Vector3.new(-out.Z, 0, out.X), tall * each[i] * spring(age / 0.11), wide * (if i <= 2 then 0.95 else 0.62) * (1 - 0.35 * late))
		end
	end, function()
		drop(list)
	end)
	lamp(foot + Vector3.yAxis * 3, 3.2, 20, 0.45)
end

-- ------------------------------------------------------------------ running it
local last = 0
function BellwetherFX.step(now: number, camera: CFrame)
	eye = camera
	local dt = math.clamp(now - last, 0, 0.1)
	last = now
	for i = #living, 1, -1 do
		local l = living[i]
		local pause = math.min(l.held, dt)
		l.held -= pause
		l.age += dt - pause
		if l.age >= l.life then
			table.remove(living, i)
			l.done()
		else
			l.draw(l.age)
		end
	end
end

function BellwetherFX.init(parent: Folder)
	folder = parent
	host = Instance.new("Part")
	host.Anchored = true
	host.CanCollide, host.CanQuery, host.CanTouch = false, false, false
	host.Name = "BellwetherFire"
	host.Transparency = 1
	host.Size = Vector3.one * 0.05
	host.CFrame = CFrame.identity
	host.Parent = parent
	task.spawn(function()
		local from = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("BellwetherFireKit")
		pcall(function()
			ContentProvider:PreloadAsync({ from, BellwetherFX.LICK } :: { any })
		end)
		kit = from
		-- made ahead, a few each frame, so that no punch has to wait for its flames
		for stage = 1, 4 do
			for shape in KIT do
				for _ = 1, if shape:sub(1, 5) == "Flame" then 9 elseif shape == "Blade" then 3 else 1 do
					local p = newPart(shape, stage)
					if p then
						give(p)
					end
				end
				task.wait()
			end
		end
		-- and each drawn once, a speck in front of the camera: a skin is only sent to the screen when it
		-- is first seen, and the first punch would be bare
		local warm: { Piece } = {}
		for shape in KIT do
			for stage = 1, 4 do
				local k = piece(shape)
				if k then
					dress(k, stage)
					table.insert(warm, k)
				end
			end
		end
		local till = os.clock() + 1.5
		while os.clock() < till do
			local cam = Workspace.CurrentCamera
			if cam then
				for i, k in warm do
					put(k, k.stage, cam.CFrame * CFrame.new((i - #warm / 2) * 0.02, 0, -4), Vector3.one * 0.06)
				end
			end
			task.wait()
		end
		drop(warm)
		ready = true
	end)
end

return BellwetherFX
