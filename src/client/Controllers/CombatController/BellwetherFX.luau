--!strict
--[[
	Bellwether's fire (client only). Nothing in it is a solid thing: every blow throws flames into the air
	one after another, each somewhere of its own in space, and they lick, twist, rise and tear apart by
	themselves. A flame is a moving picture of burning gas, worked out in three dimensions
	(tools/ui_art/bellwether_fire_volume.py), so its hot middle glows through a thin red skin.

	cut      the stream of fire a fist leaves along its path, hottest on the path itself
	comet    fire streaming off something that charges
	bloom    fire that bursts out of a hit and opens from the middle, so the target shows through
	horns    two coils of fire that run up and round like a ram's horns. Bellwether's own mark
	crown    a ring of fire that runs out along the ground
	plume    a pillar of fire

	When a blow stops on its target its fire all but stops too (`freeze`), and it is gone before the next
	punch of a string lands. Emitters are pooled, and everything runs off `step`, once a frame.
]]

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local BellwetherFX = {}

local TONGUES = { "rbxassetid://108861686556244", "rbxassetid://85047508673573", "rbxassetid://118279250508957" } -- 4 x 4 frames, once through
BellwetherFX.LICK = TONGUES[1]
local EMBER = "rbxasset://textures/particles/sparkles_main.dds"

local FAR = 180 -- studs from the camera at which nothing is drawn
local MAX_JETS = 420 -- flames in the air at once, everybody's together
local MAX_LAMPS = 4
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
	tall: number, -- studs from root to tip
	life: number,
	speed: number, -- it is thrown this fast the way it points, and slows down
	thin: number?, -- above 0 is narrower
	hot: number?, -- 0 to 1: how much it only adds light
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
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.FlipbookStartRandom = false
	e.LightInfluence = 0
	e.SpreadAngle = Vector2.zero
	e.Drag = 5
	e.Acceleration = Vector3.new(0, 7, 0) -- hot gas rises
	e.Texture = TONGUES[1]
	e.Parent = a
	a.Parent = host
	return { at = a, e = e, src = nil, left = 0, held = 0 }
end

--- Throw one flame: rooted at `foot`, pointing `dir`.
local function flame(src: Model?, foot: Vector3, dir: Vector3, f: Flame)
	if #burning >= MAX_JETS then
		return
	end
	local j = table.remove(spareJets) or newJet()
	local up = unit(dir, Vector3.yAxis)
	local side = up:Cross(if math.abs(up.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis).Unit
	local e = j.e
	local size = f.tall * 1.15
	local hot = f.hot or 0
	j.at.CFrame = CFrame.fromMatrix(foot + up * (size * 0.42), side, up)
	e.Texture = TONGUES[math.random(#TONGUES)]
	e.Size = numbers(0, size * 0.75, 0.3, size, 1, size * 1.15)
	e.Squash = NumberSequence.new(f.thin or 0)
	e.Lifetime = NumberRange.new(f.life)
	e.Speed = NumberRange.new(math.max(f.speed, 0.5))
	e.LightEmission = 0.12 + 0.5 * hot
	e.Brightness = 1 + 0.6 * hot
	e.ZOffset = f.z or 0
	e.Transparency = NumberSequence.new(if f.clear then 0.99 else 0)
	e.TimeScale = 1
	e:Emit(1)
	j.src, j.left, j.held = src, f.life + 0.05, 0
	table.insert(burning, j)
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
local STEPS = 15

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
		local full = math.min(1, 0.45 + f) * (if i > STEPS - 3 then 0.75 else 1)
		local pos, out, on, up = place(f)
		-- the hot stream, along the path
		flame(src, pos + on * 0.5, stray(-on + up * 0.25, 0.12), { tall = def.wide * 0.55 * full, life = 0.24 * slow, speed = 3, thin = 0.5, hot = 0.9, z = 0.4 })
		-- what stands up off it, now leaning out, now in, so that it has a near side and a far side
		local lean = if i % 2 == 0 then rand(0.3, 0.9) else rand(-0.35, 0.15)
		flame(src, pos + out * rand(-0.5, 0.5), stray(up + out * lean - on * 0.45, 0.16), { tall = def.wide * full * rand(0.5, 0.95), life = rand(0.32, 0.44) * slow, speed = rand(4, 9) })
	end)
end

--- Fire streaming off something that charges: `head()` is its front and the way it goes.
function BellwetherFX.comet(src: Model?, head: () -> (Vector3?, Vector3), long: number, run: number)
	local first = head()
	if not first or not near(first) then
		return
	end
	spread(src, 16, run, function(i)
		local pos, way = head()
		if pos then
			local hot = i % 3 == 0
			flame(src, pos + stray(Vector3.zero, 0.3) * 0.3, stray(-way, 0.3), { tall = (if hot then 0.45 else rand(0.5, 0.8)) * long, life = rand(0.2, 0.34), speed = rand(2, 6), thin = 0.35, hot = if hot then 0.8 else 0, z = if hot then 0.3 else 0 })
		end
	end)
end

--- Fire that bursts out of a hit, all round and partly toward whoever looks.
function BellwetherFX.bloom(pos: Vector3, size: number)
	if not near(pos) then
		return
	end
	local turn = rand(0, 2 * math.pi)
	local count = 9
	for i = 1, count do
		local a = turn + (i + rand(-0.3, 0.3)) / count * 2 * math.pi
		local flat = eye.RightVector * math.cos(a) + eye.UpVector * math.sin(a)
		local d = unit(flat - eye.LookVector * (if i % 2 == 0 then rand(0.3, 0.8) else rand(-0.6, 0)), flat)
		flame(nil, pos + d * size * 0.07, d, { tall = size * rand(0.34, 0.6) * (1 - 0.5 * sat(-d.Y)), life = rand(0.24, 0.36), speed = rand(5, 12), z = 0.5 })
		if i % 3 == 0 then
			flame(nil, pos, d, { tall = size * 0.34, life = 0.17, speed = 6, hot = 1, z = 1 })
		end
	end
	lamp(pos - eye.LookVector, 2 + size * 0.15, 8 + size, 0.3)
end

--- Two coils of fire that run up out of a heavy blow and curl over, one to each side of `pos`.
function BellwetherFX.horns(pos: Vector3, size: number)
	if not near(pos) then
		return
	end
	local right = unit(eye.RightVector * Vector3.new(1, 0, 1), Vector3.xAxis)
	local back = right:Cross(Vector3.yAxis)
	local function coil(side: number, t: number): Vector3
		local a = -math.pi * 0.5 + 1.35 * 2 * math.pi * t
		local r = 0.42 * math.exp(-1.35 * t) * size
		-- it climbs toward you as it winds in
		return pos + right * (side * (size * 0.5 + r * math.cos(a))) + Vector3.yAxis * (size * 0.3 + r * math.sin(a)) + back * (size * 0.35 * t)
	end
	local count = 18
	spread(nil, count, 0.15, function(i)
		local t = (i - 1) / count
		for _, side in { -1, 1 } do
			local p = coil(side, t)
			local on = unit(coil(side, t + 0.03) - p, Vector3.yAxis)
			local out = unit(p - (pos + right * (side * size * 0.5) + Vector3.yAxis * (size * 0.3)), on)
			local fat = size * (0.26 - 0.14 * t)
			flame(nil, p - on * fat * 0.4, stray(on, 0.08), { tall = fat * 1.25, life = 0.3, speed = 2, thin = 0.2, hot = 0.55, z = 0.3 })
			if i % 2 == 0 then
				flame(nil, p, stray(out * 0.8 - on * 0.7, 0.2), { tall = fat * rand(0.8, 1.2), life = rand(0.3, 0.4), speed = 4 })
			end
		end
	end)
end

--- A ring of fire that runs out along the ground from radius `r0` to `r1`.
function BellwetherFX.crown(ground: Vector3, r0: number, r1: number, tall: number)
	if not near(ground) then
		return
	end
	local waves, each = 3, if r1 > 7 then 15 else 11
	local turn = rand(0, 2 * math.pi)
	spread(nil, waves, 0.2, function(w)
		local go = w / waves
		local r = r0 + (r1 - r0) * (1 - (1 - go) ^ 1.8)
		for i = 1, each do
			local a = turn + (i + w * 0.5 + rand(-0.25, 0.25)) / each * 2 * math.pi
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local low = 1 - 0.5 * sat(-out:Dot(eye.LookVector)) -- lower on the near side, so that it hides nobody
			flame(nil, ground + Vector3.yAxis * 0.5 + out * (r + rand(-0.4, 0.4)), stray(Vector3.yAxis + out * rand(0.1, 0.6), 0.12), { tall = tall * low * rand(0.7, 1.15) * (1.1 - 0.25 * go), life = rand(0.28, 0.42), speed = rand(2, 5), hot = if i % 4 == 0 then 0.5 else 0 })
		end
	end)
end

--- A pillar of fire that jumps out of the ground.
function BellwetherFX.plume(foot: Vector3, wide: number, tall: number)
	if not near(foot) then
		return
	end
	local count = 18
	spread(nil, count, 0.14, function(i)
		local a = i * 2.4
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local core = i % 3 == 0
		flame(nil, foot + out * (wide * (if core then 0.04 else 0.2)) + Vector3.yAxis * (tall * 0.3 * i / count), stray(Vector3.yAxis + out * (if core then 0 else 0.25), 0.08), { tall = tall * (if core then 0.75 else rand(0.4, 0.62)), life = rand(0.3, 0.45), speed = rand(8, 18), hot = if core then 0.7 else 0, z = if core then 0.3 else 0 })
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
			ContentProvider:PreloadAsync(TONGUES :: { any })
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
		for _ = 1, 12 do
			local cam = Workspace.CurrentCamera
			if cam then
				flame(nil, cam.CFrame:PointToWorldSpace(Vector3.new(0, -3, -10)), Vector3.yAxis, { tall = 6, life = 0.3, speed = 0.5, clear = true })
			end
			task.wait(0.1)
		end
	end)
end

return BellwetherFX
