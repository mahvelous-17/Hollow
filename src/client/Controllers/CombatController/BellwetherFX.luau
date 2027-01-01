--!strict
--[[
	Bellwether's fire (client only), painted: brush-stroke flames with a white-hot edge, an orange body and
	charred tips (tools/ui_art/bellwether_paint.py). Every piece is a flat painting on a Beam that goes
	through four pictures, from fresh to burnt out, so it tears apart instead of fading.

	cut      the crescent a fist leaves. Its hot edge is the path of the knuckles; the flames stand off it
	comet    the same stroke pulled straight behind something that charges
	bloom    flames thrown out of a hit. It opens from the middle, so the target shows through at once
	horns    a pair of ram's horns of fire that curl out of a heavy blow. Bellwether's own mark
	crown    a ring of standing flames that runs out along the ground
	plume    a pillar of flame

	A punch shows one or two of these, never a pile. When a blow stops on its target its strokes stop
	too (`freeze`), and all of it is gone before the next punch of a string lands. Everything runs off
	`step`, once a frame.
]]

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local BellwetherFX = {}

local ART = { -- four stages each
	Slash = { "rbxassetid://133071863989942", "rbxassetid://91977894237919", "rbxassetid://128410982625794", "rbxassetid://84475482902075" },
	Wall = { "rbxassetid://73894699133714", "rbxassetid://125376646809633", "rbxassetid://71851179430159", "rbxassetid://105036164118055" },
	Bloom = { "rbxassetid://121375475930557", "rbxassetid://93382665124009", "rbxassetid://94413420744626", "rbxassetid://137611787768324" },
	Plume = { "rbxassetid://125450641289698", "rbxassetid://127713043985819", "rbxassetid://81421772928376", "rbxassetid://94587792878336" },
	Horn = { "rbxassetid://114807391167456", "rbxassetid://85290554982645", "rbxassetid://97831019281528", "rbxassetid://135858270438192" },
}
local EDGE = "rbxassetid://114557957612433"
BellwetherFX.LICK = "rbxassetid://86921538826781" -- 4 x 4 frames, once through
local EMBER = "rbxasset://textures/particles/sparkles_main.dds"

local FAR = 180 -- studs from the camera at which nothing is drawn
local MAX_BEAMS = 260 -- on screen at once, everybody's together
local MAX_LAMPS = 4
local CUT_SLICES, CROWN_SLICES = 8, 12
local EDGE_AT = 0.06 -- where the hot edge lies in the Slash pictures, from their top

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

-- ------------------------------------------------------------------ painted beams
type Slice = { beam: Beam, a: Attachment, b: Attachment, clear: number }
type Strip = { slices: { Slice }, art: string, from: number, each: number }
local CLEAR: { NumberSequence } = {}
for i = 0, 20 do
	CLEAR[i] = NumberSequence.new(i / 20)
end

local spare: { Slice } = {}
local beams = 0

local function newSlice(): Slice
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	local o = Instance.new("Beam")
	o.Attachment0, o.Attachment1 = a, b
	o.TextureMode, o.TextureSpeed = Enum.TextureMode.Stretch, 0
	o.LightInfluence, o.FaceCamera, o.Segments = 0, false, 5
	o.Transparency = CLEAR[20]
	a.Parent, b.Parent, o.Parent = host, host, a
	return { beam = o, a = a, b = b, clear = 20 }
end

--- A picture laid over `count` beams end to end. `repeats`: how many times it runs along them all.
local function strip(art: string, count: number, repeats: number, glow: boolean, z: number): Strip?
	if beams + count > MAX_BEAMS then
		return nil
	end
	beams += count
	local s: Strip = { slices = {}, art = "", from = math.random(), each = repeats / count }
	if repeats == 1 then
		s.from = 0
	end
	for i = 1, count do
		local k = table.remove(spare) or newSlice()
		local o = k.beam
		o.LightEmission = if glow then 1 else 0
		o.Brightness = if glow then 1.1 else 1
		o.ZOffset = z
		o.TextureLength = s.each
		o.CurveSize0, o.CurveSize1 = 0, 0
		s.slices[i] = k
	end
	return s
end

--- Hidden by transparency: a beam that is switched off and on again loses its place in the picture.
local function fade(k: Slice, clear: number)
	local step = math.floor(sat(clear) * 20 + 0.5)
	if k.clear ~= step then
		k.clear = step
		k.beam.Transparency = CLEAR[step]
	end
end

local function wear(s: Strip, art: string)
	if s.art ~= art then
		s.art = art
		for i, k in s.slices do
			k.beam.Texture = art
			k.beam:SetTextureOffset((s.from + (i - 1) * s.each) % 1)
		end
	end
end

local function free(s: Strip?)
	if s then
		beams -= #s.slices
		for _, k in s.slices do
			fade(k, 1)
			table.insert(spare, k)
		end
	end
end

--- Lay a strip along `at(u)`, u from 0 to 1: a place on its bottom edge in the world, which way it runs
--- there, and which way the picture stands off it.
local function lay(s: Strip, at: (number) -> (Vector3, Vector3, Vector3), wide: number, edge: number, clear: number)
	local n = #s.slices
	local p, go, up = at(1) -- a Beam starts at the top of its picture, which is the head
	for i, k in s.slices do
		local q, go2, up2 = at(1 - i / n)
		local a, b = p + up * (wide * (0.5 - edge)), q + up2 * (wide * (0.5 - edge))
		k.a.CFrame = CFrame.fromMatrix(a, -go, up, up:Cross(go))
		k.b.CFrame = CFrame.fromMatrix(b, -go2, up2, up2:Cross(go2))
		local bend = (b - a).Magnitude / 3
		k.beam.CurveSize0, k.beam.CurveSize1 = bend, bend
		k.beam.Width0, k.beam.Width1 = wide, wide
		fade(k, clear)
		p, go, up = q, go2, up2
	end
end

--- Hang a one-beam strip up as a picture `size` studs across and `tall` high. `right` may be turned
--- round to mirror it.
local function hang(s: Strip, middle: Vector3, right: Vector3, up: Vector3, size: number, tall: number, clear: number)
	local k = s.slices[1]
	local rot = CFrame.fromMatrix(Vector3.zero, -up, -right, up:Cross(right))
	k.a.CFrame = rot + (middle + up * (tall / 2))
	k.b.CFrame = rot + (middle - up * (tall / 2))
	k.beam.Width0, k.beam.Width1 = size, size
	fade(k, clear)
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

--- The stroke a fist leaves along part of a circle. `body` is asked again while the fist still moves, so
--- the fire stays with it; then it is left hanging.
function BellwetherFX.cut(src: Model?, body: () -> CFrame?, def: Cut)
	local first = body()
	if not first or not near(first.Position) then
		return
	end
	local frame: CFrame = first
	local paint, edge = strip("Slash", CUT_SLICES, 1, false, 0.6), strip("Edge", CUT_SLICES, 1, true, 0.8)
	if edge then
		wear(edge, EDGE)
	end
	local slow = def.slow or 1
	local lean = math.rad(18)
	live(src, def.sweep + SPENT[4] * slow, function(age)
		if age <= def.sweep then
			frame = body() or frame
		end
		local go = sat(age / def.sweep)
		local gone = math.max(age - def.sweep, 0) / slow
		local head = def.from + (def.to - def.from) * (1 - (1 - go) ^ 1.6)
		local tail = def.from + (head - def.from) * 0.35 * sat(gone / SPENT[4]) -- it draws in after the fist
		local grow = 1 + 0.10 * out3(gone / SPENT[4])
		local r = def.radius * (0.9 + 0.1 * go) * grow
		local way = math.sign(def.to - def.from)
		local function at(u: number): (Vector3, Vector3, Vector3)
			local t = math.rad(tail + (head - tail) * u)
			local out = def.ahead * math.cos(t) + def.side * math.sin(t)
			local on = (def.side * math.cos(t) - def.ahead * math.sin(t)) * way
			local up = def.up * math.cos(lean) + out * math.sin(lean) -- opened like a bowl, toward whoever stands behind
			return frame:PointToWorldSpace(def.middle + out * r), frame:VectorToWorldSpace(on), (frame:VectorToWorldSpace(up))
		end
		local wide = def.wide * (0.45 + 0.55 * go) * grow
		if paint then
			wear(paint, ART.Slash[math.min(stageAt(gone, SPENT), 4)])
			lay(paint, at, wide, EDGE_AT, if go < 0.04 then 1 else 0)
		end
		if edge then
			lay(edge, at, wide, EDGE_AT, if go < 0.04 then 1 else (gone / 0.15) ^ 1.4)
		end
	end, function()
		free(paint)
		free(edge)
	end)
end

--- A stroke pulled straight behind something that charges: `head()` is its front and the way it goes.
function BellwetherFX.comet(src: Model?, head: () -> (Vector3?, Vector3), stand: Vector3, long: number, wide: number, run: number)
	local first, way = head()
	if not first or not near(first) then
		return
	end
	local pos: Vector3 = first
	local up = unit(stand, Vector3.yAxis)
	local paint, edge = strip("Slash", 4, 1, false, 0.6), strip("Edge", 4, 1, true, 0.8)
	if edge then
		wear(edge, EDGE)
	end
	live(src, run + SPENT[4], function(age)
		if age <= run then
			local p, w = head()
			if p then
				pos, way = p, w
			end
		end
		local gone = math.max(age - run, 0)
		local reach = long * out3(age / 0.16)
		-- turned about its own length to show its face, without ever jumping to the other side
		local face = unit(way:Cross(pos - eye.Position), up)
		up = if face:Dot(up) < 0 then -face else face
		local function at(u: number): (Vector3, Vector3, Vector3)
			local back = 1 - u
			return pos - way * (reach * back) + up * (0.35 * math.sin(back * 5 - age * 22) * back), way, up
		end
		if paint then
			-- it flickers between the two hot pictures while it burns
			local stage = if gone > 0 then stageAt(gone, SPENT) else 1 + math.floor(age / 0.05) % 2
			wear(paint, ART.Slash[math.min(stage, 4)])
			lay(paint, at, wide, EDGE_AT, 0)
		end
		if edge then
			lay(edge, at, wide, EDGE_AT, gone / 0.12)
		end
	end, function()
		free(paint)
		free(edge)
	end)
end

local OPENS = { 0.045, 0.11, 0.185, 0.26 }

--- Flames thrown out of a hit, turned to whoever is looking.
function BellwetherFX.bloom(pos: Vector3, size: number)
	if not near(pos) then
		return
	end
	local s = strip("Bloom", 1, 1, false, 1.5)
	if not s then
		return
	end
	local turn = rand(0, 2 * math.pi)
	live(nil, OPENS[4], function(age)
		local wide = size * (0.55 + 0.45 * sat(age / 0.04) + 0.3 * out3(age / OPENS[4]))
		local cf = eye * CFrame.Angles(0, 0, turn)
		wear(s, ART.Bloom[math.min(stageAt(age, OPENS), 4)])
		hang(s, pos, cf.RightVector, cf.UpVector, wide, wide, 0)
	end, function()
		free(s)
	end)
	lamp(pos - eye.LookVector, 2 + size * 0.15, 8 + size, 0.3)
end

local CURLS = { 0.1, 0.19, 0.28, 0.37 }

--- A pair of ram's horns that curl out of a heavy blow, one to each side of `pos`.
function BellwetherFX.horns(pos: Vector3, size: number)
	if not near(pos) then
		return
	end
	for _, side in { -1, 1 } do
		local s = strip("Horn", 1, 1, false, 1.2)
		if s then
			live(nil, CURLS[4], function(age)
				local go = out3(age / 0.14)
				local late = out3(age / CURLS[4])
				local wide = size * (0.35 + 0.65 * go + 0.12 * late)
				-- it swings up and out from the blow as it unrolls
				local cf = CFrame.fromMatrix(Vector3.zero, unit(eye.RightVector * Vector3.new(1, 0, 1), Vector3.xAxis), Vector3.yAxis)
				local tilt = cf * CFrame.Angles(0, 0, side * (1.1 * (1 - go) - 0.15))
				wear(s, ART.Horn[math.min(stageAt(age, CURLS), 4)])
				hang(s, pos + cf.RightVector * (side * wide * 0.46) + Vector3.yAxis * (wide * 0.24 * go), tilt.RightVector * side, tilt.UpVector, wide, wide, 0)
			end, function()
				free(s)
			end)
		end
	end
end

local RUNS = { 0.12, 0.22, 0.31, 0.4 }

--- A ring of standing flames that runs out along the ground from radius `r0` to `r1`.
function BellwetherFX.crown(ground: Vector3, r0: number, r1: number, tall: number)
	if not near(ground) then
		return
	end
	local s = strip("Wall", CROWN_SLICES, 3, false, 0.3)
	if not s then
		return
	end
	local turn = rand(0, 2 * math.pi)
	live(nil, RUNS[4], function(age)
		local go = out3(age / RUNS[4])
		local r = r0 + (r1 - r0) * go
		wear(s, ART.Wall[math.min(stageAt(age, RUNS), 4)])
		lay(s, function(u: number): (Vector3, Vector3, Vector3)
			local t = turn + u * 2 * math.pi
			local out = Vector3.new(math.cos(t), 0, math.sin(t))
			return ground + out * r, Vector3.new(-math.sin(t), 0, math.cos(t)), -(Vector3.yAxis + out * 0.45).Unit -- its hot edge is the bottom one
		end, tall * (0.5 + 0.5 * sat(age / 0.06)), 0.97, 0)
	end, function()
		free(s)
	end)
end

--- A pillar of flame that jumps out of the ground.
function BellwetherFX.plume(foot: Vector3, wide: number, tall: number)
	if not near(foot) then
		return
	end
	local s = strip("Plume", 1, 1, false, 0.9)
	if not s then
		return
	end
	local flip = if math.random() < 0.5 then -1 else 1
	live(nil, RUNS[4], function(age)
		local go = out3(age / 0.12)
		local late = sat(age / RUNS[4])
		local right = unit(eye.RightVector * Vector3.new(1, 0, 1), Vector3.xAxis)
		local h = tall * (0.3 + 0.7 * go + 0.1 * late)
		wear(s, ART.Plume[math.min(stageAt(age, RUNS), 4)])
		hang(s, foot + Vector3.yAxis * (h * 0.48 + tall * 0.06 * late), right * flip, Vector3.yAxis, wide * (1.15 - 0.3 * late), h, 0)
	end, function()
		free(s)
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
	host = Instance.new("Part")
	host.Anchored = true
	host.CanCollide, host.CanQuery, host.CanTouch = false, false, false
	host.Name = "BellwetherFire"
	host.Transparency = 1
	host.Size = Vector3.one * 0.05
	host.CFrame = CFrame.identity
	host.Parent = parent
	task.spawn(function()
		local list: { string } = { EDGE, BellwetherFX.LICK }
		for _, stages in ART :: { [string]: { string } } do
			table.move(stages, 1, 4, #list + 1, list)
		end
		pcall(function()
			ContentProvider:PreloadAsync(list :: any)
		end)
		-- every picture drawn once, a speck in front of the camera: a texture is only sent to the screen
		-- when it is first seen, and the first punch would be bare
		local warm = {}
		for i, id in list do
			local s = strip("Warm", 1, 1, false, 0)
			if s then
				wear(s, id)
				table.insert(warm, { s = s, x = (i - #list / 2) * 0.02 })
			end
		end
		local till = os.clock() + 1.5
		while os.clock() < till do
			local cam = Workspace.CurrentCamera
			if cam then
				local cf = cam.CFrame * CFrame.new(0, 0, -4)
				for _, w in warm do
					hang(w.s, cf.Position + cf.RightVector * w.x, cf.RightVector, cf.UpVector, 0.02, 0.02, 0.9)
				end
			end
			task.wait()
		end
		for _, w in warm do
			free(w.s)
		end
		ready = true
	end)
end

return BellwetherFX
