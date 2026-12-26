--!strict
--[[
	The light Stormline gives off (client only): bolts, blade slashes, hits, current crawling over
	a target, and the web of lightning on the road.

	All of it is painted (tools/ui_art/stormline_vfx.py) and shown on beams and particles, additive
	and self-lit. A bolt is a picture of forked lightning on a beam that turns to the camera; it is
	struck again with another picture and another bend every few frames, which is what makes it
	flicker. A slash is one wide beam bent along the swing, its tail catching up with its head.

	Bolts and slashes are pooled. Call `step` once a frame.
]]

local Debris = game:GetService("Debris")
local ContentProvider = game:GetService("ContentProvider")
local Workspace = game:GetService("Workspace")

local StormlineFX = {}

local function id(n: number): string
	return "rbxassetid://" .. n
end
local BOLTS = { id(129328075928066), id(106520856492523), id(106046292144569), id(84130266951511) }
local SLASH = id(91400295717669)
local BURST, CRAWL = id(137999154232751), id(127107805030627) -- 4 x 4 frames each
local GROUND, SPARK, GLOW = id(94253066899412), id(130039709626531), id(119474367864351)
StormlineFX.SLASH = SLASH

local MAX_BOLTS = 26 -- on screen at once, everybody's together
local FAR = 180 -- studs from the camera at which bolts stop
local RESTRIKE = 0.034 -- seconds a bolt keeps one shape
local WHITE = ColorSequence.new(Color3.new(1, 1, 1))
local COOL = ColorSequence.new(Color3.new(0.5, 1, 0.88)) -- keeps a big light from going plain white

local host: Part -- sits at the origin, so an attachment's place in it is its place in the world
local eye = Vector3.zero

local function jitter(r: number): Vector3
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * (2 * r)
end

local function attachment(): Attachment
	local a = Instance.new("Attachment")
	a.Parent = host
	return a
end

local function beam(texture: string, a: Attachment, b: Attachment): Beam
	local m = Instance.new("Beam")
	m.Texture = texture
	m.TextureMode = Enum.TextureMode.Stretch
	m.TextureLength = 1
	m.TextureSpeed = 0
	m.LightEmission = 1
	m.LightInfluence = 0
	m.Color = WHITE
	m.FaceCamera = true
	m.Attachment0, m.Attachment1 = a, b
	m.Enabled = false
	m.Parent = host
	return m
end

-- ------------------------------------------------------------------ bolts
type Bolt = { a: Attachment, b: Attachment, main: Beam, ghost: Beam, from: Vector3, to: Vector3, start: number, life: number, struck: number, size: number, wild: number }
local bolts: { Bolt } = {}
local spareBolts: { Bolt } = {}

--- Give a bolt a new shape between its ends.
local function strikeAgain(bolt: Bolt)
	local span = bolt.to - bolt.from
	local len = math.max(span.Magnitude, 0.1)
	local flip = math.random() < 0.5
	local p, q = if flip then bolt.to else bolt.from, if flip then bolt.from else bolt.to
	local way = (q - p) / len
	-- each end points its own way, so the whole bolt bends
	local side = way:Cross(jitter(1) + Vector3.new(0, 0.01, 0))
	local bend = (if side.Magnitude > 1e-3 then side.Unit else Vector3.yAxis) * bolt.wild
	local function place(at: Vector3, dir: Vector3): CFrame
		local x = dir.Unit
		local z = x:Cross(if math.abs(x.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis).Unit
		return CFrame.fromMatrix(at, x, z:Cross(x), z)
	end
	bolt.a.CFrame = place(p, way + bend)
	bolt.b.CFrame = place(q, way - bend * (if math.random() < 0.35 then -1 else 1))
	for i, m in { bolt.main, bolt.ghost } do
		m.Texture = BOLTS[math.random(#BOLTS)]
		m.CurveSize0, m.CurveSize1 = len * 0.33, len * 0.33
		local wide = math.clamp(len * 0.3, 0.7, 3.4) * bolt.size * (if i == 1 then 1 else 1.7)
		m.Width0, m.Width1 = wide * (0.85 + math.random() * 0.3), wide * (0.85 + math.random() * 0.3)
	end
end

--- Forked lightning from a to b. `size` 1 suits its length; `life` in seconds; `wild` is how
--- much it bends.
function StormlineFX.bolt(a: Vector3, b: Vector3, size: number?, life: number?, wild: number?)
	if #bolts >= MAX_BOLTS or (a - eye).Magnitude > FAR or not host then
		return
	end
	local bolt = table.remove(spareBolts)
	if not bolt then
		local p, q = attachment(), attachment()
		bolt = { a = p, b = q, main = beam(BOLTS[1], p, q), ghost = beam(BOLTS[2], p, q), from = a, to = b, start = 0, life = 0, struck = 0, size = 1, wild = 0 }
		bolt.main.Segments, bolt.ghost.Segments = 14, 10
		bolt.main.ZOffset = 0.3
	end
	local now = os.clock()
	bolt.from, bolt.to, bolt.start, bolt.life, bolt.struck = a, b, now, life or 0.12, now
	bolt.size, bolt.wild = size or 1, wild or 0.25
	strikeAgain(bolt)
	bolt.main.Enabled, bolt.ghost.Enabled = true, true
	table.insert(bolts, bolt)
end

local function stepBolts(now: number)
	for i = #bolts, 1, -1 do
		local bolt = bolts[i]
		local x = (now - bolt.start) / bolt.life
		if x >= 1 then
			bolt.main.Enabled, bolt.ghost.Enabled = false, false
			table.insert(spareBolts, bolt)
			table.remove(bolts, i)
			continue
		end
		if now - bolt.struck >= RESTRIKE then
			bolt.struck = now
			strikeAgain(bolt)
		end
		local fade = math.clamp((x - 0.45) / 0.55, 0, 1) ^ 1.5
		bolt.main.Brightness = 1.1 - 0.4 * x
		bolt.main.Transparency = NumberSequence.new(fade * 0.9)
		bolt.ghost.Brightness = 0.6
		bolt.ghost.Transparency = NumberSequence.new(0.45 + 0.5 * fade)
	end
end

-- ------------------------------------------------------------------ slashes
export type Slash = {
	radius: number, -- to the outer edge
	width: number, -- how far in the sheet reaches at its widest
	from: number, -- degrees round the arc: 0 is straight ahead, 90 to the right
	to: number,
	sweep: number, -- seconds the head takes
	fade: number, -- and the tail after it
	span: number?, -- most degrees it covers at once
}
type Live = { a: Attachment, b: Attachment, sheet: Beam, rim: Beam, plane: () -> CFrame?, at: CFrame, def: Slash, start: number }
local slashes: { Live } = {}
local spareSlashes: { Live } = {}

--- A cut along part of a circle. `plane` gives its middle: -Z ahead, +X to the right, and the
--- circle lies in its XZ plane, so roll or pitch it to tilt the cut. It is asked again while the
--- head still moves, so the cut stays with the body.
function StormlineFX.slash(plane: () -> CFrame?, def: Slash)
	local at = plane()
	if not at or not host or (at.Position - eye).Magnitude > FAR then
		return
	end
	local live = table.remove(spareSlashes)
	if not live then
		local p, q = attachment(), attachment()
		live = { a = p, b = q, sheet = beam(SLASH, p, q), rim = beam(BOLTS[1], p, q), plane = plane, at = at, def = def, start = 0 }
		live.sheet.FaceCamera = false
		live.sheet.Segments, live.rim.Segments = 36, 30
		live.rim.ZOffset = 0.2
	end
	live.plane, live.at, live.def, live.start = plane, at, def, os.clock()
	live.rim.Texture = BOLTS[math.random(#BOLTS)]
	table.insert(slashes, live)
end

local function onArc(at: CFrame, deg: number, r: number, way: number): CFrame
	local a = math.rad(deg)
	local out = Vector3.new(math.sin(a), 0, -math.cos(a))
	local along = Vector3.new(math.cos(a), 0, math.sin(a)) * way
	-- X runs along the cut and Z to its middle, whichever way it goes: the sheet's bright edge is
	-- on its -Z side
	return at * CFrame.fromMatrix(out * r, along, Vector3.yAxis * way, -out)
end

local function stepSlashes(now: number)
	for i = #slashes, 1, -1 do
		local s = slashes[i]
		local def = s.def
		local age = now - s.start
		local total = def.sweep + def.fade
		if age >= total then
			s.sheet.Enabled, s.rim.Enabled = false, false
			table.insert(spareSlashes, s)
			table.remove(slashes, i)
			continue
		end
		if age < def.sweep then
			s.at = s.plane() or s.at
		end
		local turn = def.to - def.from
		local way = math.sign(turn)
		local head = 1 - (1 - math.clamp(age / def.sweep, 0, 1)) ^ 1.6
		local tail = math.clamp((age - def.sweep * 0.5) / (total - def.sweep * 0.5), 0, 1) ^ 1.3 * 0.75
		local most = (def.span or 165) / math.abs(turn)
		tail = math.max(tail, head - most)
		local span = math.max(math.abs(turn) * (head - tail), 2)
		local out = math.clamp((age - def.sweep) / def.fade, 0, 1)
		local r = def.radius * (1 + 0.06 * out)
		-- the sheet hangs inward from the edge, so its middle line sits half its width in
		local width = def.width * math.min(1, span / 45)
		local mid = r - width / 2
		-- a beam draws its picture from its second end to its first, so the head is the first
		s.a.CFrame = onArc(s.at, def.from + turn * head, mid, -way)
		s.b.CFrame = onArc(s.at, def.from + turn * tail, mid, -way)
		local curve = 4 / 3 * math.tan(math.rad(span) / 4)
		s.sheet.CurveSize0, s.sheet.CurveSize1 = curve * mid, curve * mid
		s.sheet.Width0, s.sheet.Width1 = width, width
		s.sheet.Brightness = 1.6 - 0.8 * out
		s.sheet.Transparency = NumberSequence.new(out ^ 1.4)
		s.rim.CurveSize0, s.rim.CurveSize1 = curve * mid, curve * mid
		s.rim.Width0, s.rim.Width1 = 2.2, 0.5
		s.rim.Brightness = 1.2
		s.rim.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1 + 0.9 * out), NumberSequenceKeypoint.new(0.45, 0.35 + 0.65 * out), NumberSequenceKeypoint.new(1, 1) })
		s.sheet.Enabled, s.rim.Enabled = true, true
	end
end

-- ------------------------------------------------------------------ particles
local function numbers(...: number): NumberSequence
	local v = { ... }
	local keys = {}
	for i = 1, #v, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(v[i], v[i + 1]))
	end
	return NumberSequence.new(keys)
end

local function emitter(texture: string, size: NumberSequence, life: NumberRange, parent: Instance): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Texture = texture
	e.Size = size
	e.Lifetime = life
	e.Speed = NumberRange.new(0)
	e.Rotation = NumberRange.new(0, 360)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = 1.8
	e.Color = WHITE
	e.Parent = parent
	return e
end

local function frames(e: ParticleEmitter, mode: Enum.ParticleFlipbookMode, fps: number)
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = mode
	e.FlipbookFramerate = NumberRange.new(fps)
end

local function spot(pos: Vector3, life: number): Attachment
	local a = attachment()
	a.Position = pos
	Debris:AddItem(a, life)
	return a
end

local function sparks(at: Attachment, dir: Vector3, count: number, speed: number)
	at.CFrame = CFrame.lookAlong(at.Position, if dir.Magnitude > 1e-3 then dir else Vector3.yAxis)
	local e = emitter(SPARK, numbers(0, 0.75, 0.5, 0.5, 1, 0), NumberRange.new(0.16, 0.42), at)
	e.EmissionDirection = Enum.NormalId.Front
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Rotation = NumberRange.new(0)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(55, 55)
	e.Drag = 5
	e.Acceleration = Vector3.new(0, -45, 0)
	e.Squash = numbers(0, 1.4, 1, 0.4)
	e:Emit(count)
end

--- A hit: a star of light that breaks into current, a flash, and sparks thrown along `dir`.
function StormlineFX.burst(pos: Vector3, dir: Vector3, size: number)
	if not host or (pos - eye).Magnitude > FAR then
		return
	end
	local toward = eye - pos
	local front = pos + (if toward.Magnitude > 2 then toward.Unit * 0.8 else Vector3.zero)
	local at = spot(front, 1)
	local flash = emitter(GLOW, numbers(0, size * 0.5, 0.3, size * 0.75, 1, size * 0.3), NumberRange.new(0.14), at)
	flash.Transparency = numbers(0, 0.15, 1, 1)
	flash.Color = COOL
	flash.Brightness = 0.3
	flash:Emit(1)
	local star = emitter(BURST, NumberSequence.new(size), NumberRange.new(0.3), at)
	frames(star, Enum.ParticleFlipbookMode.OneShot, 50)
	star.Color = COOL
	star.Brightness = 0.75
	star.ZOffset = 1
	star:Emit(1)
	sparks(spot(pos, 1), dir, math.round(5 + size * 1.3), 26 + size * 3)
end

--- Current that keeps crawling over a body for `life` seconds.
function StormlineFX.crawl(part: BasePart, size: number, life: number)
	if (part.Position - eye).Magnitude > FAR then
		return
	end
	local e = emitter(CRAWL, numbers(0, size, 1, size * 1.12), NumberRange.new(0.09, 0.15), part)
	frames(e, Enum.ParticleFlipbookMode.Random, 0)
	e.FlipbookStartRandom = true
	e.LockedToPart = true
	e.Brightness = 0.9
	e.Transparency = numbers(0, 0, 0.6, 0.15, 1, 1)
	e.ZOffset = 1
	e.Rate = 24
	e.Enabled = true
	e:Emit(1)
	task.delay(life, function()
		e.Enabled = false
	end)
	Debris:AddItem(e, life + 0.4)
end

--- A web of lightning over the road round `pos`, `size` studs across.
function StormlineFX.ground(pos: Vector3, size: number, life: number, ignore: { Instance }?)
	if not host or (pos - eye).Magnitude > FAR then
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
	local at = spot(hit.Position + Vector3.new(0, 0.12, 0), life + 0.6)
	local function web(tex: string, from: number, to: number, t: number, clear: NumberSequence, bright: number)
		local e = emitter(tex, numbers(0, from, 0.18, to, 1, to * 1.04), NumberRange.new(t), at)
		e.EmissionDirection = Enum.NormalId.Top
		e.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		e.Speed = NumberRange.new(0.02)
		e.Transparency = clear
		e.Color = COOL
		e.Brightness = bright
		e:Emit(1)
	end
	-- it strikes, dies down, and strikes once more, turned
	web(GLOW, size * 0.5, size * 1.1, life, numbers(0, 0.45, 1, 1), 0.7)
	web(GROUND, size * 0.35, size, life, numbers(0, 0, 0.3, 0.05, 0.45, 0.6, 0.55, 0.2, 1, 1), 1.5)
	task.delay(life * 0.28, function()
		web(GROUND, size * 0.7, size * 0.85, life * 0.6, numbers(0, 0.2, 0.4, 0.4, 1, 1), 1.2)
	end)
end

--- Sparks alone, off a blade or a guard.
function StormlineFX.sparks(pos: Vector3, dir: Vector3, count: number, speed: number)
	if host and (pos - eye).Magnitude < FAR then
		sparks(spot(pos, 1), dir, count, speed)
	end
end

-- ------------------------------------------------------------------ frame
function StormlineFX.step(now: number, camera: Vector3)
	eye = camera
	stepBolts(now)
	stepSlashes(now)
end

function StormlineFX.init(folder: Folder)
	local p = Instance.new("Part")
	p.Name = "StormlineLight"
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.05
	p.CFrame = CFrame.identity
	p.Parent = folder
	host = p
	task.spawn(function()
		local list: { any } = { SLASH, BURST, CRAWL, GROUND, SPARK, GLOW }
		table.move(BOLTS, 1, #BOLTS, #list + 1, list)
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end)
end

return StormlineFX
