--!strict
--[[
	The uppercut and the dash (client only, purely visual), for every form and for Ratchet.

	  rise   an uppercut has landed (the Rise of a form): torn sheets wind up round whoever was hit, tongues
	         flick out of a cracked road, a ring of squeezed air drops away under the one who struck, and mist
	         and splinters are dragged up after them both
	  dash   sheets drawn off the shoulders and heels, as long as the way covered so far. They let go of the
	         body, and are burnt away from the far end. A low fan where the foot pushed off, and one torn ring

	The light is that of the form (TONES). With nothing drawn a dash is only pale air. Bellwether's fire is made
	of pixels, so it uses its own flames instead of the sheets.

	Meshes and pictures: blender/movement/surge_fx.py, in ReplicatedStorage.Hollow.Combat.SurgeFxKit. Nothing
	fades like a picture: it is eaten, in four states. Everything is pooled and runs off one step a frame.
	Workspace.HollowFxTimeScale slows it down for a look.
]]
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SurgeFX = {}

local MIST = "rbxassetid://102773791162265" -- 8 x 8 frames, once through
local CHIP = "rbxassetid://139658161475090" -- 2 x 2 splinters
local STAR = "rbxasset://textures/particles/sparkles_main.dds"

-- ------------------------------------------------------------------ tuning
local FAR = 160 -- studs from the camera at which nothing is drawn
local MAX_SHEETS = 48 -- on screen at once, everybody's together
local MAX_SPRAYS = 30
local EATEN = 0.065 -- how long each burnt state stands
local LONG = 12 -- studs: the length of Slip at scale 1
local DASH_HOLD = 0.24 -- seconds the sheets stay on the body
local HEAT = 1.9 -- how hot everything burns
local CLIMB = 0.75 -- how much of the rise the sheets go along with
local GROUND = 7 -- studs under the body in which there is a road to break

type Tone = { tint: Color3, glow: Color3, light: Color3, power: number, night: number?, mist: ColorSequence, chip: ColorSequence, lamp: number, clear: number }

local rgb = Color3.fromRGB
local function smoke(a: Color3, b: Color3, c: Color3): ColorSequence
	return ColorSequence.new({ ColorSequenceKeypoint.new(0, a), ColorSequenceKeypoint.new(0.3, b), ColorSequenceKeypoint.new(1, c) })
end
--- tint: of the sheets themselves. glow, power: of the light in them. light: of the lamp and the sparks.
local function tone(tint: Color3, glow: Color3, light: Color3, power: number, deep: Color3, dark: Color3): Tone
	return {
		tint = tint, glow = glow, light = light, power = power, lamp = 1, clear = 0.02,
		mist = smoke(light:Lerp(deep, 0.6), deep, dark),
		chip = ColorSequence.new(light:Lerp(Color3.new(1, 1, 1), 0.55), light),
	}
end

local TONES: { [string]: Tone } = {
	Marrow = tone(rgb(206, 16, 30), rgb(255, 34, 46), rgb(255, 46, 58), 1.5, rgb(120, 10, 22), rgb(30, 4, 10)),
	Myriad = tone(rgb(176, 14, 92), rgb(240, 50, 140), rgb(236, 74, 142), 1.5, rgb(74, 6, 74), rgb(30, 8, 40)),
	Lantern = tone(rgb(240, 30, 66), rgb(255, 60, 110), rgb(255, 92, 120), 1.6, rgb(92, 20, 110), rgb(20, 16, 70)),
	Executioner = tone(rgb(150, 6, 14), rgb(255, 22, 22), rgb(220, 24, 30), 1.3, rgb(86, 4, 10), rgb(20, 3, 6)),
	Bellwether = tone(rgb(255, 120, 30), rgb(255, 130, 40), rgb(255, 130, 40), 1.6, rgb(150, 40, 10), rgb(40, 14, 10)),
	StormlineMint = tone(rgb(30, 206, 128), rgb(90, 255, 176), rgb(96, 255, 178), 1.5, rgb(8, 84, 72), rgb(6, 30, 32)),
	StormlineViolet = tone(rgb(110, 84, 226), rgb(150, 116, 255), rgb(150, 116, 255), 1.6, rgb(44, 28, 110), rgb(16, 12, 44)),
	Aristocrat = tone(rgb(142, 84, 255), rgb(150, 104, 255), rgb(150, 104, 255), 1.7, rgb(56, 34, 150), rgb(16, 12, 50)),
	Omen = tone(rgb(40, 40, 46), rgb(214, 214, 226), rgb(190, 190, 196), 0.5, rgb(16, 16, 18), rgb(5, 5, 6)),
	Ratchet = tone(rgb(255, 176, 60), rgb(255, 200, 110), rgb(255, 190, 84), 1.3, rgb(170, 88, 22), rgb(46, 26, 16)),
	Redline = tone(rgb(255, 60, 36), rgb(255, 62, 34), rgb(255, 62, 30), 1.5, rgb(150, 22, 12), rgb(36, 10, 12)),
	Air = tone(rgb(168, 176, 192), rgb(190, 204, 228), rgb(200, 210, 228), 0.2, rgb(132, 134, 140), rgb(90, 90, 96)),
}
-- black, so at night it takes a good deal of light to see it at all: what glows is multiplied by the tint
TONES.Omen.night, TONES.Omen.lamp, TONES.Omen.mist = 5, 0, ColorSequence.new(rgb(14, 14, 16), rgb(4, 4, 5))
TONES.Omen.chip = ColorSequence.new(rgb(60, 60, 64), rgb(8, 8, 9))
TONES.Air.lamp, TONES.Air.clear = 0, 0.35
TONES.Air.chip = ColorSequence.new(rgb(112, 114, 120))

local TURN = CFrame.Angles(0, math.pi, 0) -- the importer turned every mesh round
local UP = CFrame.Angles(math.pi / 2, 0, 0) -- what opened along -Z opens upwards

local AWAY = CFrame.new(0, 4000, 0)

local folder: Instance? = nil
local kit: Instance? = nil
local fire: any = nil -- BellwetherFX

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end
local function sat(x: number): number
	return math.clamp(x, 0, 1)
end
local function out3(x: number): number
	return 1 - (1 - sat(x)) ^ 3
end
local function rand(a: number, b: number): number
	return a + (b - a) * math.random()
end

local function near(pos: Vector3): boolean
	local cam = Workspace.CurrentCamera
	return kit ~= nil and cam ~= nil and (pos - cam.CFrame.Position).Magnitude < FAR
end

local function formOf(model: Model): string
	local form = model:GetAttribute("KaguneForm")
	return if type(form) == "string" then form else "Marrow"
end

local function toneOf(model: Model, drawn: boolean): Tone
	if not drawn then
		return TONES.Air
	end
	local form = formOf(model)
	if form == "Stormline" then
		local pole = model:GetAttribute("Pole")
		return if type(pole) == "number" and pole < 0 then TONES.StormlineViolet else TONES.StormlineMint
	elseif form == "Ratchet" then
		local till = model:GetAttribute("RedlineUntil")
		return if type(till) == "number" and till > Workspace:GetServerTimeNow() then TONES.Redline else TONES.Ratchet
	end
	return TONES[form] or TONES.Marrow
end

local function power(t: Tone): number
	local clock = Lighting.ClockTime
	return HEAT * (if t.night and (clock < 6 or clock > 18) then t.night else t.power)
end

-- ------------------------------------------------------------------ sheets
type Sheet = { part: BasePart, sa: SurfaceAppearance, name: string, base: Vector3, center: Vector3, glow: number, tone: Tone? }
local spare: { [string]: { Sheet } } = {}
local out = 0

local function take(name: string, t: Tone): Sheet?
	local list = spare[name]
	local s = list and table.remove(list)
	if not s then
		local tpl = kit and kit:FindFirstChild(name)
		if not tpl then
			return nil
		end
		local part = tpl:Clone() :: BasePart
		s = { part = part, sa = part:FindFirstChildOfClass("SurfaceAppearance") :: SurfaceAppearance, name = name, base = part.Size, center = tpl:GetAttribute("Center") :: Vector3, glow = -1 }
	end
	local sheet = s :: Sheet
	if sheet.tone ~= t then
		sheet.tone = t
		sheet.sa.Color, sheet.sa.EmissiveTint = t.tint, t.glow
	end
	if sheet.part.Parent ~= folder then
		sheet.part.Parent = folder
	end
	out += 1
	return sheet
end

local function give(s: Sheet?)
	if s then
		-- put away, not taken out of the world: a part that comes back into it is not drawn for its first frames
		s.part.Transparency = 1
		s.part.CFrame = AWAY
		out -= 1
		local list = spare[s.name]
		if not list then
			list = {}
			spare[s.name] = list
		end
		table.insert(list, s)
	end
end

local function put(s: Sheet, at: CFrame, scale: Vector3, clear: number, glow: number)
	s.part.Size = s.base * scale
	s.part.CFrame = at * CFrame.new(s.center * scale) * TURN
	s.part.Transparency = math.clamp(clear, 0.02, 1) -- under 0.02 the engine cuts the soft edges hard
	if math.abs(s.glow - glow) > 0.05 then
		s.glow = glow
		s.sa.EmissiveStrength = glow
	end
end

--- One shape in the air. `draw` places it: seconds since it began in, where, how big, how clear, how bright out.
--- grown: the meshes it goes through before it is whole. whole: when it starts to be eaten.
type Shape = {
	mesh: string, tone: Tone, t: number, whole: number, each: number, grown: { { till: number, mesh: string } }?,
	draw: (number, number) -> (CFrame, Vector3, number, number), sheet: Sheet?,
}
local shapes: { Shape } = {}

local function add(mesh: string, t: Tone, wait: number, whole: number, each: number, draw: (number, number) -> (CFrame, Vector3, number, number), grown: { { till: number, mesh: string } }?)
	if #shapes < MAX_SHEETS then
		table.insert(shapes, { mesh = mesh, tone = t, t = -wait, whole = whole, each = each, draw = draw, grown = grown })
	end
end

--- True when nothing of it is left.
local function drawShape(s: Shape, dt: number): boolean
	s.t += dt
	if s.t < 0 then
		return false
	end
	local name = s.mesh
	local eaten = 0
	if s.t > s.whole then
		if s.mesh == "Crack" then
			eaten = (s.t - s.whole) / (4 * s.each)
		else
			local state = math.floor((s.t - s.whole) / s.each) + 2
			eaten = (s.t - s.whole) / (3 * s.each)
			name = s.mesh .. "_" .. math.min(state, 4)
		end
		if eaten >= 1 then
			give(s.sheet)
			s.sheet = nil
			return true
		end
	elseif s.grown then
		for _, g in s.grown do
			if s.t < g.till then
				name = g.mesh
				break
			end
		end
	end
	if not s.sheet or s.sheet.name ~= name then
		give(s.sheet)
		s.sheet = take(name, s.tone)
	end
	local sheet = s.sheet
	if not sheet then
		return true
	end
	local at, scale, clear, glow = s.draw(s.t, eaten)
	put(sheet, at, scale, s.tone.clear + (1 - s.tone.clear) * clear, power(s.tone) * glow)
	return false
end

-- ------------------------------------------------------------------ particles
local function keys(...: number): NumberSequence
	local n = { ... }
	local k = {}
	for i = 1, #n, 2 do
		k[(i + 1) // 2] = NumberSequenceKeypoint.new(n[i], n[i + 1])
	end
	return NumberSequence.new(k)
end

type Spray = { at: Attachment, mist: ParticleEmitter, chips: ParticleEmitter, sparks: ParticleEmitter, freeAt: number, tone: Tone? }
local sprays: { Spray } = {}

local function emitter(at: Attachment, name: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.LightInfluence = 0
	for k, value in props do
		(e :: any)[k] = value
	end
	e.Parent = at
	return e
end

local function newSpray(): Spray
	local at = Instance.new("Attachment")
	at.Name = "SurgeSpray"
	at.Parent = Workspace.Terrain
	local mist = emitter(at, "Mist", {
		Texture = MIST, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		LightEmission = 0.35, Size = keys(0, 1, 0.35, 2.3, 1, 3.4), Transparency = keys(0, 0.45, 0.4, 0.66, 1, 1),
		Lifetime = NumberRange.new(0.35, 0.75), Speed = NumberRange.new(2, 9), SpreadAngle = Vector2.new(28, 28), Drag = 3,
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-40, 40),
	})
	local chips = emitter(at, "Chips", {
		Texture = CHIP, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2, FlipbookMode = Enum.ParticleFlipbookMode.Loop,
		FlipbookFramerate = NumberRange.new(0), FlipbookStartRandom = true, LightEmission = 0.5, Brightness = 1.6,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.34, 0.16), NumberSequenceKeypoint.new(0.6, 0.26, 0.12), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.3, 0.7), Speed = NumberRange.new(6, 20), SpreadAngle = Vector2.new(34, 34), Drag = 2.4,
		Acceleration = v(0, -22, 0), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-260, 260),
	})
	local sparks = emitter(at, "Sparks", {
		Texture = STAR, LightEmission = 1, Brightness = 2.4, Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22, 0.08), NumberSequenceKeypoint.new(1, 0.02) }), Squash = NumberSequence.new(1.8),
		Lifetime = NumberRange.new(0.2, 0.5), Speed = NumberRange.new(14, 36), SpreadAngle = Vector2.new(26, 26), Drag = 2.6,
		Acceleration = v(0, -30, 0),
	})
	return { at = at, mist = mist, chips = chips, sparks = sparks, freeAt = 0 }
end

--- Mist, splinters and sparks thrown from `pos` along `dir`.
local function tear(pos: Vector3, dir: Vector3, t: Tone, mist: number, chips: number, sparks: number)
	local now = os.clock()
	local s: Spray? = nil
	for _, x in sprays do
		if x.freeAt < now then
			s = x
			break
		end
	end
	if not s then
		if #sprays >= MAX_SPRAYS then
			return
		end
		s = newSpray()
		table.insert(sprays, s :: Spray)
	end
	local spray = s :: Spray
	spray.freeAt = now + 0.8
	if spray.tone ~= t then
		spray.tone = t
		spray.mist.Color, spray.chips.Color, spray.sparks.Color = t.mist, t.chip, t.chip
		local dark = t == TONES.Omen
		spray.mist.LightEmission, spray.chips.LightEmission = if dark then 0 else 0.35, if dark then 0 else 0.5
	end
	dir = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis
	spray.at.WorldCFrame = CFrame.lookAlong(pos, dir, if math.abs(dir.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis) * CFrame.Angles(-math.pi / 2, 0, 0)
	spray.mist:Emit(mist)
	spray.chips:Emit(chips)
	if t.lamp > 0 then
		spray.sparks:Emit(sparks)
	end
end

-- dust takes the light of the street, never that of the fighter
local dust: ParticleEmitter? = nil
local function puff(pos: Vector3, dir: Vector3, count: number, speed: number)
	local e = dust
	if not e or not e.Parent then
		local at = Instance.new("Attachment")
		at.Name = "SurgeDust"
		at.Parent = Workspace.Terrain
		e = emitter(at, "Dust", {
			Texture = MIST, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			LightInfluence = 1, LightEmission = 0, Color = ColorSequence.new(rgb(150, 146, 142)),
			Size = keys(0, 0.8, 0.3, 2.4, 1, 3.8), Transparency = keys(0, 0.45, 0.4, 0.7, 1, 1),
			Lifetime = NumberRange.new(0.4, 0.85), SpreadAngle = Vector2.new(30, 24), Drag = 5, Acceleration = v(0, 2, 0),
			Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-50, 50),
		})
		dust = e
	end
	local d = e :: ParticleEmitter
	d.Speed = NumberRange.new(speed * 0.3, speed);
	(d.Parent :: Attachment).WorldCFrame = CFrame.lookAlong(pos, dir) * CFrame.Angles(-math.pi / 2, 0, 0)
	d:Emit(count)
end

-- ------------------------------------------------------------------ lamps, and whatever follows a body for a while
type Job = { t: number, life: number, step: (number, number) -> (), done: (() -> ())? }
local jobs: { Job } = {}
local function job(life: number, step: (number, number) -> (), done: (() -> ())?)
	table.insert(jobs, { t = 0, life = life, step = step, done = done })
end

local lamps: { PointLight } = {}
local function lamp(where: () -> Vector3, t: Tone, bright: number, range: number, life: number)
	if t.lamp <= 0 then
		return
	end
	local l = table.remove(lamps)
	if not l then
		local at = Instance.new("Attachment")
		at.Name = "SurgeLamp"
		at.Parent = Workspace.Terrain
		l = Instance.new("PointLight")
		l.Shadows = false
		l.Parent = at
	end
	local light = l :: PointLight
	light.Color, light.Range, light.Enabled = t.light, range, true
	job(life, function(_, x)
		(light.Parent :: Attachment).WorldPosition = where()
		light.Brightness = bright * t.lamp * (1 - x) ^ 2
	end, function()
		light.Enabled = false
		table.insert(lamps, light)
	end)
end

local look = RaycastParams.new()
look.FilterType = Enum.RaycastFilterType.Exclude
--- The road under `pos`, if there is one close by.
local function road(pos: Vector3, ignore: { Instance }): RaycastResult?
	if folder then
		table.insert(ignore, folder)
	end
	look.FilterDescendantsInstances = ignore
	return Workspace:Raycast(pos, v(0, -GROUND, 0), look)
end

--- Pieces of the road, lifted after whoever went up. They take the colour of what was broken.
local function rubble(hit: RaycastResult, count: number)
	local part = hit.Instance
	local colour = if part:IsA("BasePart") then part.Color else rgb(58, 58, 62)
	for i = 1, count do
		local a = (i + math.random() * 0.7) / count * 2 * math.pi
		local way = v(math.cos(a), 0, math.sin(a))
		local size = 0.25 + 0.6 * math.random() ^ 2
		local slab = Instance.new("WedgePart")
		slab.Name = "SurgeRubble"
		slab.Anchored, slab.CanCollide, slab.CanQuery, slab.CanTouch, slab.CastShadow = true, false, false, false, false
		slab.Size = v(size, size * 0.5, size * rand(0.9, 1.6))
		slab.Color, slab.Material = colour:Lerp(rgb(140, 138, 134), 0.25 * math.random()), hit.Material
		local from, speed = hit.Position + way * rand(0.8, 2.4), way * rand(3, 8) + v(0, rand(20, 40), 0)
		local turn, axis = rand(0, 6), v(rand(-1, 1), rand(-1, 1), rand(-1, 1)).Unit
		local base = slab.Size
		slab.CFrame = CFrame.new(from)
		slab.Parent = folder
		job(1.15, function(t, x)
			local y = from.Y + speed.Y * t - 42 * t * t
			local flat = from + speed * v(1, 0, 1) * out3(t)
			local low = math.max(y, hit.Position.Y + 0.1)
			if low == y then
				turn += 0.16
			end
			slab.CFrame = CFrame.new(flat.X, low, flat.Z) * CFrame.fromAxisAngle(axis, turn)
			slab.Size = base * (1 - sat((x - 0.75) / 0.25))
		end, function()
			slab:Destroy()
		end)
	end
end

-- ------------------------------------------------------------------ the uppercut
local GROWN = { { till = 0.05, mesh = "Gyre1" }, { till = 0.09, mesh = "Gyre2" }, { till = 0.13, mesh = "Gyre3" } }

--- `attacker` has struck `victim` into the air. `held`: how long both hang in the blow before they go.
function SurgeFX.rise(attacker: Model, victim: Model, held: number)
	local from = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	local body = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not from or not body or not near(body.Position) then
		return
	end
	local form = formOf(attacker)
	local t = toneOf(attacker, true)
	local hit = road(body.Position, { attacker, victim })
	local foot = if hit then hit.Position else body.Position - v(0, 3, 0)
	local yaw = math.random() * 2 * math.pi
	local way = 1 -- which way round the mesh is wound
	local pixels = form == "Bellwether" and fire ~= nil

	if pixels then
		-- its plume is the uppercut already, and a ring of fire besides hides both fighters
		task.delay(held, function()
			fire.embers(foot + v(0, 1, 0), Vector3.yAxis, 16, 48)
		end)
	else
		-- tongues round the one who was hit at once, and the long sheets round both when the blow lets go
		local spin = function(time: number): CFrame
			return CFrame.Angles(0, yaw - way * (2.6 * out3(time / 0.3) + 0.9 * time), 0)
		end
		-- They climb with the fighters, for so does the view: on the road they would be out of sight at once. And they
		-- go round both: round the one in front alone, the other's back and kagune would hide them
		local function middle(): Vector3
			return body.Position:Lerp(from.Position, 0.55)
		end
		local at, low = foot, middle().Y
		add("Gyre4", t, held * 0.5, 0.2, EATEN, function(time, eaten)
			local open = out3(time / 0.16)
			local wide = 0.74 + 0.3 * open + 0.1 * eaten
			local now = middle()
			if body.Parent and from.Parent and eaten == 0 and (now - at).Magnitude < 25 then
				at = v(now.X, foot.Y + CLIMB * math.max(now.Y - low, 0), now.Z)
			end
			return CFrame.new(at + v(0, 1.6 * eaten, 0)) * spin(time), v(wide, 0.7 + 0.2 * open, wide), 0.35 * eaten ^ 2, 1 + 0.7 * (1 - open) - 0.45 * eaten
		end, GROWN)
		add("Splash", t, 0, 0.13, 0.055, function(time, eaten)
			local open = out3(time / 0.1)
			local wide = 0.3 + 0.45 * open
			return CFrame.new(foot) * CFrame.Angles(0, yaw - way * 1.1 * open, 0), v(wide, (0.15 + 0.6 * open) * (1 - 0.3 * eaten), wide), 0.5 * eaten ^ 2, 1.3 - 0.6 * eaten
		end)
	end
	if hit then
		local flat = CFrame.lookAlong(foot + hit.Normal * 0.07, if math.abs(hit.Normal.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis, hit.Normal) * CFrame.Angles(0, yaw, 0)
		add("Crack", t, 0, 0.5, 0.3, function(time, eaten)
			local wide = 0.35 + 0.45 * out3(time / 0.08)
			return flat, v(wide, 1, wide), 0.02 + 0.98 * eaten ^ 1.5, 3 * (1 - sat(time / 0.9)) ^ 2 + 0.1
		end)
		puff(foot + v(0, 0.3, 0), Vector3.yAxis, 7, 12)
		task.delay(held, rubble, hit, 7)
	end
	tear(foot + v(0, 0.5, 0), Vector3.yAxis, t, 3, 8, 12)

	-- air squeezed out under the one who struck, twice, left behind as they go up
	if not pixels then
		for i = 0, 1 do
			local at: CFrame? = nil
			add("Cone", t, held + 0.04 + 0.07 * i, 0.07, 0.05, function(time, eaten)
				if not at then
					at = CFrame.new(from.Position - v(0, 2.2, 0)) * UP * CFrame.Angles(0, 0, yaw + 2 * i)
				end
				local wide = (0.45 + (0.55 - 0.15 * i) * out3(time / 0.18))
				return (at :: CFrame) * CFrame.Angles(0, 0, way * 2.2 * time) * CFrame.new(0, 0, 1.4 * out3(time / 0.25)), v(wide, wide, 1 + eaten), 0.15 + 0.5 * eaten, 0.9 - 0.5 * eaten
			end)
		end
	end

	-- dragged up after both of them
	local last = -1
	task.delay(held, function()
		job(0.26, function(_, x)
			local i = math.floor(x * 5)
			if i > last and body.Parent and from.Parent then
				last = i
				tear(body.Position - v(0, 2, 0), -Vector3.yAxis, t, 1, 2, 2)
				if i % 2 == 0 then
					tear(from.Position - v(0, 2.4, 0), -Vector3.yAxis, t, 1, 1, 1)
				end
			end
		end)
	end)
	lamp(function()
		return foot + v(0, 2.5, 0)
	end, t, 2.6, 15, 0.45)
end

-- ------------------------------------------------------------------ the dash
--- `model` sets off along `dir`. `stand`: how high its root is over its feet.
function SurgeFX.dash(model: Model, dir: Vector3, grounded: boolean, stand: number)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not near(root.Position) then
		return
	end
	dir = if dir.Magnitude > 1e-3 then dir.Unit else root.CFrame.LookVector
	local body = root :: BasePart
	local drawn = model:GetAttribute("MarrowOut") == true
	local t = toneOf(model, drawn)
	local start = body.Position
	local foot = start - v(0, stand, 0)
	local away = CFrame.lookAlong(start, dir)
	local pixels = drawn and formOf(model) == "Bellwether" and fire ~= nil

	if grounded then
		puff(foot + v(0, 0.3, 0) - dir * 0.5, (v(0, 0.22, 0) - dir).Unit, 9, 22)
		tear(foot + v(0, 0.3, 0), v(0, 0.3, 0) - dir, t, if drawn then 1 else 0, if drawn then 6 else 3, 8)
	end
	lamp(function()
		return body.Position - dir
	end, t, 1.3, 11, 0.34)

	if pixels then
		if grounded then
			fire.embers(foot + v(0, 0.4, 0), v(0, 0.35, 0) - dir, 10, 34)
		end
		local right = away.RightVector
		for _, side in { -1, 1 } do -- small and low, off the heels: the view comes straight through what is left behind
			fire.comet(model, function()
				return if body.Parent then body.Position + right * (0.9 * side) - dir * 0.6 - v(0, stand * 0.6, 0) else nil, dir
			end, 1.25, 0.24)
		end
		return
	end

	-- the sheets: pinned where the dash began, and drawn out to where the body is
	local head, along, seen, loose = start, dir, 0, false
	local roll = rand(-0.22, 0.22)
	local mirror = if math.random() < 0.5 then -1 else 1 -- which way it turns as it goes
	add("Slip", t, 0.02, DASH_HOLD, EATEN, function(time, eaten)
		if not loose and body.Parent then
			local gone = body.Position - head
			local flat = body.Position - start
			if time >= DASH_HOLD or gone.Magnitude > 9 then
				loose = true -- over, or taken somewhere else
			else
				head = body.Position
				if flat.Magnitude > 1 then
					along = flat.Unit
				end
				seen = flat.Magnitude
			end
		end
		local long = math.clamp(seen + 0.6, 0.6, 15)
		local wide = 0.92 + 0.16 * eaten
		local at = CFrame.lookAlong(head - along * (0.7 - 1.2 * out3(eaten)), along, if math.abs(along.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis)
		-- it also lets go from behind: the far end creeps up after the body
		return at * CFrame.Angles(0, 0, roll + 0.5 * mirror * eaten), v(wide, wide, long / LONG * (1 - 0.25 * eaten)), 0.12 + 0.45 * eaten ^ 2, 1.1 - 0.5 * eaten
	end)

	if grounded then
		local low = CFrame.lookAlong(foot + v(0, 0.05, 0) + dir * 0.4, dir)
		add("Heel", t, 0, 0.09, 0.055, function(time, eaten)
			local open = out3(time / 0.09)
			return low * CFrame.new(0, 0, 0.7 * eaten), v(0.4 + 0.35 * open, 0.5 + 0.5 * open - 0.3 * eaten, 0.25 + 0.6 * open), 0.45 * eaten ^ 2, 1.2 - 0.6 * eaten
		end)
	end
	-- the ring it breaks through
	add("Cone", t, 0.03, 0.06, 0.045, function(time, eaten)
		local open = out3(time / 0.16)
		local wide = 0.5 + 0.55 * open
		return away * CFrame.new(0, -0.2, -2.2 + 1.4 * open) * CFrame.Angles(0, 0, roll * 5 + mirror * 3 * time), v(wide, wide * 1.15, 1 + 0.8 * eaten), 0.2 + 0.5 * eaten, 0.9 - 0.5 * eaten
	end)
	-- splinters shaken off on the way
	local last = 0
	job(DASH_HOLD, function(_, x)
		local i = math.floor(x * 5)
		if i > last and body.Parent and not loose then
			last = i
			tear(body.Position - dir * 1.4 + v(0, rand(-1.6, 1), 0), v(0, 0.25, 0) - dir, t, if drawn then 1 else 0, if drawn then 2 else 1, if drawn then 2 else 0)
		end
	end)
end

-- ------------------------------------------------------------------ running it
function SurgeFX.step(dt: number)
	local slow = Workspace:GetAttribute("HollowFxTimeScale")
	if type(slow) == "number" and slow > 0 then
		dt *= slow
	end
	for i = #shapes, 1, -1 do
		if drawShape(shapes[i], dt) then
			table.remove(shapes, i)
		end
	end
	for i = #jobs, 1, -1 do
		local j = jobs[i]
		j.t += dt
		local x = sat(j.t / j.life)
		j.step(j.t, x)
		if x >= 1 then
			table.remove(jobs, i)
			if j.done then
				j.done()
			end
		end
	end
end

--- How many sheets are out now, for tests.
function SurgeFX.count(): number
	return out
end

function SurgeFX.init(parent: Instance, bellwetherFire: any)
	folder, fire = parent, bellwetherFire
	task.spawn(function()
		local found = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("SurgeFxKit", 20)
		if not found then
			warn("[Hollow] SurgeFxKit is missing: no uppercut and dash effects")
			return
		end
		kit = found
		-- A sheet is not there, or bare grey, for the first fifth of a second that it is drawn in. So one of each is
		-- drawn now, at its real size or the engine fetches only a small picture, and far too clear to be seen.
		local first: { Sheet } = {}
		for _, tpl in found:GetChildren() do
			local s = if tpl:IsA("MeshPart") then take(tpl.Name, TONES.Marrow) else nil
			if s then
				table.insert(first, s)
			end
		end
		local till = os.clock() + 2
		while os.clock() < till do
			local camera = Workspace.CurrentCamera
			if camera then
				for _, s in first do
					s.part.CFrame = camera.CFrame * CFrame.new(0, 0, -16)
					s.part.Transparency = 0.995
				end
			end
			task.wait()
		end
		for _, s in first do
			give(s)
		end
	end)
	RunService:BindToRenderStep("HollowSurgeFx", Enum.RenderPriority.Last.Value + 6, SurgeFX.step)
end

return SurgeFX
