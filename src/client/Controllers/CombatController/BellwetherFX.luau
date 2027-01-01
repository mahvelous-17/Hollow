--!strict
--[[
	Bellwether's fire (client only). Every blow sets the air alight where it passes: a few large pictures of
	burning gas, overlapping so that they join into one body of fire, which rises, breaks up and goes out
	through red to smoke by itself. The pictures come out of a fluid simulation
	(tools/ui_art/bellwether_fire_sim.py). Two kinds:

	lick     a ragged flame that burns from its root, so it has a direction
	billow   fire that rolls out from a point

	cut      fire along the path of a fist, streaming back off it and up
	comet    fire streaming off something that charges
	bloom    a ball of fire out of a hit
	horns    two great flames that part like horns, one to each side. Bellwether's own mark
	crown    a ring of fire that runs out along the ground
	plume    a pillar of fire

	When a blow stops on its target its fire all but stops too (`freeze`), and it is gone before the next
	punch of a string lands. Emitters are pooled, and everything runs off `step`, once a frame.
]]

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local BellwetherFX = {}

local LICKS = { "rbxassetid://134847832903728", "rbxassetid://135811998790935", "rbxassetid://100414806413782" } -- 4 x 4 frames, once through
local BILLOWS = { "rbxassetid://140550957198433", "rbxassetid://73141527025060", "rbxassetid://86713835916072" }
BellwetherFX.LICK = LICKS[2]
local EMBER = "rbxasset://textures/particles/sparkles_main.dds"

local FAR = 180 -- studs from the camera at which nothing is drawn
local MAX_JETS = 420 -- flames in the air at once, everybody's together
local MAX_LAMPS = 4
local GLOW = 0.16 -- how much it only adds light: more, and where flames overlap they turn white
local BRIGHT = 1.2
local HELD = 0.1 -- how fast fire moves while its blow is stopped on a target

local PALE = Color3.fromRGB(255, 214, 130)
local ORANGE = Color3.fromRGB(255, 112, 20)
local RED = Color3.fromRGB(170, 26, 6)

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

-- ------------------------------------------------------------------ flames
type Jet = { at: Attachment, e: ParticleEmitter, src: Model?, left: number, held: number }
type Flame = {
	size: number, -- studs: a lick from root to tip, a billow right across once it has opened
	life: number,
	speed: number, -- it is thrown this fast the way it points, and slows down
	z: number?,
	clear: boolean?, -- all but invisible
}
local spareJets: { Jet } = {}
local burning: { Jet } = {}

local function newJet(): Jet
	local a = Instance.new("Attachment")
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	e.EmissionDirection = Enum.NormalId.Top
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.FlipbookStartRandom = false
	e.LightInfluence = 0
	e.SpreadAngle = Vector2.zero
	e.Drag = 4.5
	e.Acceleration = Vector3.new(0, 11, 0) -- hot gas rises
	e.LightEmission = GLOW
	e.Brightness = BRIGHT
	e.Texture = LICKS[1]
	e.Parent = a
	a.Parent = host
	return { at = a, e = e, src = nil, left = 0, held = 0 }
end

local function throw(src: Model?, pos: Vector3, dir: Vector3, f: Flame, billow: boolean)
	if #burning >= MAX_JETS then
		return
	end
	local j = table.remove(spareJets) or newJet()
	local up = unit(dir, Vector3.yAxis)
	local side = up:Cross(if math.abs(up.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis).Unit
	local e = j.e
	local pics = if billow then BILLOWS else LICKS
	j.at.CFrame = CFrame.fromMatrix(if billow then pos else pos + up * (f.size * 0.4), side, up)
	e.Texture = pics[math.random(#pics)]
	e.Orientation = if billow then Enum.ParticleOrientation.FacingCamera else Enum.ParticleOrientation.VelocityParallel
	e.Rotation = if billow then NumberRange.new(-50, 50) else NumberRange.new(0)
	e.RotSpeed = if billow then NumberRange.new(-60, 60) else NumberRange.new(0)
	e.Size = numbers(0, f.size * 0.8, 0.25, f.size, 1, f.size * 1.2)
	e.Lifetime = NumberRange.new(f.life)
	e.Speed = NumberRange.new(math.max(f.speed, 0.5))
	e.ZOffset = f.z or 0
	e.Transparency = NumberSequence.new(if f.clear then 0.99 else 0)
	e.TimeScale = 1
	e:Emit(1)
	j.src, j.left, j.held = src, f.life + 0.05, 0
	table.insert(burning, j)
end

--- One flame, rooted at `foot` and pointing `dir`.
local function lick(src: Model?, foot: Vector3, dir: Vector3, f: Flame)
	throw(src, foot, dir, f, false)
end

--- Fire that rolls open from `pos` while it drifts `dir`.
local function billow(src: Model?, pos: Vector3, dir: Vector3, f: Flame)
	throw(src, pos, dir, f, true)
end

--- `dir` knocked off its line by up to about `much`.
local function stray(dir: Vector3, much: number): Vector3
	return unit(dir, Vector3.yAxis) + Vector3.new(rand(-much, much), rand(-much, much), rand(-much, much))
end

--- Call `fn(i)` for each of `count` things spread over `time` seconds, as their moments come.
local function spread(src: Model?, count: number, time: number, fn: (number) -> ())
	local done = 0
	live(src, time + 0.02, function(age)
		while done < count and age >= time * done / count do
			done += 1
			fn(done)
		end
	end, function()
		for i = done + 1, count do
			fn(i)
		end
	end)
end

--- The blow stopped on its target: what it has drawn stops with it.
function BellwetherFX.freeze(src: Model, duration: number)
	for _, l in living do
		if l.src == src then
			l.held = math.max(l.held, duration)
		end
	end
	for _, j in burning do
		if j.src == src then
			j.held = math.max(j.held, duration)
		end
	end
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
local STEPS = 11

--- The fire a fist leaves along part of a circle. `body` is asked again while the fist still moves.
function BellwetherFX.cut(src: Model?, body: () -> CFrame?, def: Cut)
	local first = body()
	if not first or not near(first.Position) then
		return
	end
	local frame: CFrame = first
	local slow = def.slow or 1
	local way = math.sign(def.to - def.from)
	local function place(f: number): (Vector3, Vector3, Vector3, Vector3)
		local t = math.rad(def.from + (def.to - def.from) * f)
		local out = def.ahead * math.cos(t) + def.side * math.sin(t)
		local on = (def.side * math.cos(t) - def.ahead * math.sin(t)) * way
		return frame:PointToWorldSpace(def.middle + out * def.radius), frame:VectorToWorldSpace(out), frame:VectorToWorldSpace(on), (frame:VectorToWorldSpace(def.up))
	end
	lamp(frame:PointToWorldSpace(def.middle + def.ahead * def.radius * 0.7), 2, 13, def.sweep + 0.25)
	spread(src, STEPS, def.sweep, function(i)
		frame = body() or frame
		local f = 1 - (1 - i / STEPS) ^ 1.5 -- a fist is fastest as it starts round
		local full = math.min(1, 0.55 + f)
		local pos, out, on, up = place(f)
		-- the fist leaves it behind, and then it climbs
		lick(src, pos + out * rand(-0.4, 0.4), stray(Vector3.yAxis * 0.75 + up * 0.25 - on * 0.9, 0.16), { size = def.wide * full * rand(0.75, 1.05), life = rand(0.36, 0.48) * slow, speed = rand(2, 6) })
		if i % 3 == 0 then
			billow(src, pos - on * 0.4 + out * rand(-0.5, 0.3), stray(Vector3.yAxis - on, 0.3), { size = def.wide * full * rand(0.5, 0.7), life = rand(0.32, 0.42) * slow, speed = rand(2, 5), z = 0.3 })
		end
	end)
end

--- Fire streaming off something that charges: `head()` is its front and the way it goes.
function BellwetherFX.comet(src: Model?, head: () -> (Vector3?, Vector3), long: number, run: number)
	local first = head()
	if not first or not near(first) then
		return
	end
	spread(src, 10, run, function(i)
		local pos, way = head()
		if pos then
			lick(src, pos, stray(Vector3.yAxis * 0.35 - way, 0.2), { size = long * rand(0.8, 1.1), life = rand(0.28, 0.4), speed = rand(2, 5) })
			if i % 3 == 0 then
				billow(src, pos, -way, { size = long * 0.55, life = 0.3, speed = 3, z = 0.3 })
			end
		end
	end)
end

--- Fire that bursts out of a hit, all round and partly toward whoever looks.
function BellwetherFX.bloom(pos: Vector3, size: number)
	if not near(pos) then
		return
	end
	local turn = rand(0, 2 * math.pi)
	for i = 1, 3 do
		local a = turn + i / 3 * 2 * math.pi
		local d = eye.RightVector * math.cos(a) + eye.UpVector * math.sin(a)
		billow(nil, pos + d * size * 0.13 - eye.LookVector * rand(-0.6, 0.8), d + Vector3.yAxis * 0.4, { size = size * rand(0.6, 0.8), life = rand(0.34, 0.44), speed = rand(3, 7), z = 0.5 })
	end
	for i = 1, 4 do -- and flames that get away from it, to the sides and up
		local a = math.pi * (i - 0.5 + rand(-0.3, 0.3)) / 4
		local d = eye.RightVector * math.cos(a) + Vector3.yAxis * math.sin(a) - eye.LookVector * rand(-0.4, 0.5)
		lick(nil, pos, d, { size = size * rand(0.5, 0.75), life = rand(0.3, 0.42), speed = rand(5, 11), z = 0.3 })
	end
	lamp(pos - eye.LookVector, 2 + size * 0.15, 8 + size, 0.3)
end

--- Two great flames that leap out of a heavy blow and part, one to each side of `pos`.
function BellwetherFX.horns(pos: Vector3, size: number)
	if not near(pos) then
		return
	end
	local right = unit(eye.RightVector * Vector3.new(1, 0, 1), Vector3.xAxis)
	spread(nil, 5, 0.14, function(i)
		local t = (i - 1) / 4
		for _, side in { -1, 1 } do
			-- each starts where the last one reached, and turns further up, so that the two bend like horns
			local foot = pos + right * (side * size * (0.12 + 0.42 * t)) + Vector3.yAxis * (size * (0.5 * t * t - 0.1))
			local dir = Vector3.yAxis * (0.45 + 1.1 * t) + right * (side * (1 - 0.75 * t))
			lick(nil, foot, stray(dir, 0.12), { size = size * (0.72 - 0.16 * t), life = rand(0.38, 0.5), speed = 4 + 4 * t })
			if i % 2 == 1 then
				billow(nil, foot, dir, { size = size * (0.5 - 0.15 * t), life = 0.38, speed = 4, z = 0.3 })
			end
		end
	end)
end

--- A ring of fire that runs out along the ground from radius `r0` to `r1`.
function BellwetherFX.crown(ground: Vector3, r0: number, r1: number, tall: number)
	if not near(ground) then
		return
	end
	local waves, each = 3, if r1 > 7 then 13 else 9
	local turn = rand(0, 2 * math.pi)
	spread(nil, waves, 0.2, function(w)
		local go = w / waves
		local r = r0 + (r1 - r0) * (1 - (1 - go) ^ 1.8)
		for i = 1, each do
			local a = turn + (i + w * 0.5 + rand(-0.25, 0.25)) / each * 2 * math.pi
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local low = 1 - 0.5 * sat(-out:Dot(eye.LookVector)) -- lower on the near side, so that it hides nobody
			lick(nil, ground + Vector3.yAxis * 0.3 + out * (r + rand(-0.4, 0.4)), stray(Vector3.yAxis + out * rand(0.1, 0.6), 0.12), { size = tall * 1.25 * low * rand(0.75, 1.2), life = rand(0.34, 0.5), speed = rand(2, 5) })
		end
	end)
end

--- A pillar of fire that jumps out of the ground.
function BellwetherFX.plume(foot: Vector3, wide: number, tall: number)
	if not near(foot) then
		return
	end
	local count = 9
	spread(nil, count, 0.14, function(i)
		local a = i * 2.4
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = foot + out * (wide * 0.16) + Vector3.yAxis * (tall * 0.45 * (i - 1) / count)
		lick(nil, at, stray(Vector3.yAxis + out * 0.15, 0.06), { size = tall * rand(0.6, 0.8), life = rand(0.36, 0.5), speed = rand(8, 16) })
		if i % 3 == 0 then
			billow(nil, at, Vector3.yAxis, { size = wide * 0.9, life = 0.4, speed = 10, z = 0.3 })
		end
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
	for i = #burning, 1, -1 do
		local j = burning[i]
		local pause = math.min(j.held, dt)
		j.held -= pause
		j.left -= dt - pause * (1 - HELD)
		local pace = if j.held > 0 then HELD else 1
		if j.e.TimeScale ~= pace then
			j.e.TimeScale = pace
		end
		if j.left <= 0 then
			burning[i] = burning[#burning]
			burning[#burning] = nil
			table.insert(spareJets, j)
		end
	end
end

function BellwetherFX.init(parent: Folder)
	host = Instance.new("Part")
	host.Anchored = true
	host.CanCollide, host.CanQuery, host.CanTouch = false, false, false
	host.Name = "BellwetherFire"
	host.Transparency = 1
	host.Size = Vector3.one * 0.05
	host.CFrame = CFrame.identity
	host.Parent = parent
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(LICKS :: { any })
			ContentProvider:PreloadAsync(BILLOWS :: { any })
		end)
		-- made ahead, a few each frame, so that no punch has to wait for its fire
		for i = 1, 200 do
			table.insert(spareJets, newJet())
			if i % 10 == 0 then
				task.wait()
			end
		end
		ready = true
		-- each picture shown a few times, large but all but clear: it is only sent to the screen, and sharp,
		-- once it has been seen at its size, and the first punch would be bare or a blur
		for i = 1, 20 do
			local cam = Workspace.CurrentCamera
			if cam then
				throw(nil, cam.CFrame:PointToWorldSpace(Vector3.new(0, -3, -10)), Vector3.yAxis, { size = 6, life = 0.3, speed = 0.5, clear = true }, i % 2 == 0)
			end
			task.wait(0.1)
		end
	end)
end

return BellwetherFX
