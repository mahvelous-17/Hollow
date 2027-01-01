--!strict
--[[
	Ratchet's own effects (client only, purely visual): the light its golden ring throws.

	  cut      a solid crescent with hooks on its rim, made from the path the blade really takes. It grows in six
	           steps after the point of the sword, hangs, and is burnt away from the old end in four
	  wake     a thin sheet that leans the other way, late and sinking
	  lance    Drive's: three sheets wound round the line of the thrust
	  sun      the ring itself as light, with the dial turning inside it: where a blow lands, and round the real
	           ring while teeth are wound
	  crown    hooked spikes thrown up out of the road by a heavy blow, and the cracks that glow under it
	  mist, embers, splinters: torn off the old end of a cut, and by every hit

	Gold, and red in Redline. Meshes and pictures: blender/warden/ratchet_fx.py (RatchetFxKit), in the space of the
	HumanoidRootPart. Everything is pooled and runs off `step`, once a frame, after the blade has been placed.
]]
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local RatchetFX = {}

local MIST = "rbxassetid://102773791162265" -- 8 x 8 frames, once through
local CHIP = "rbxassetid://139658161475090" -- 2 x 2 splinters
local FLASH = "rbxassetid://139610928785884"
local STAR = "rbxasset://textures/particles/sparkles_main.dds"

-- ------------------------------------------------------------------ tuning
local FAR = 180 -- studs from the camera at which nothing is drawn
local MAX_CUTS = 12 -- on screen at once, everybody's together
local GLOW = 1.2 -- of a cut while it is whole
local EATEN = { 0.06, 0.07, 0.08, 0.1 } -- how long each burnt state stands
local WAKE_LIFE = 0.5
local STEPS = { 0.3, 0.44, 0.58, 0.72, 0.86, 1 } -- how much of the crescent each step of the mesh covers

type Tone = { tint: Color3, glow: Color3, light: Color3, pale: Color3, mist: ColorSequence, ember: ColorSequence }
local GOLD: Tone = {
	tint = Color3.new(1, 1, 1), glow = Color3.fromRGB(255, 236, 200), light = Color3.fromRGB(255, 190, 84), pale = Color3.fromRGB(255, 244, 218),
	mist = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 190, 84)), ColorSequenceKeypoint.new(0.3, Color3.fromRGB(170, 88, 22)), ColorSequenceKeypoint.new(1, Color3.fromRGB(46, 26, 16)) }),
	ember = ColorSequence.new(Color3.fromRGB(255, 240, 200), Color3.fromRGB(255, 142, 30)),
}
local RED: Tone = {
	tint = Color3.fromRGB(255, 104, 84), glow = Color3.fromRGB(255, 62, 34), light = Color3.fromRGB(255, 62, 30), pale = Color3.fromRGB(255, 196, 170),
	mist = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 84, 44)), ColorSequenceKeypoint.new(0.3, Color3.fromRGB(150, 22, 12)), ColorSequenceKeypoint.new(1, Color3.fromRGB(36, 10, 12)) }),
	ember = ColorSequence.new(Color3.fromRGB(255, 200, 160), Color3.fromRGB(255, 40, 10)),
}

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

--- path: the point of the blade as measured in play (PATHS in ratchet_fx.py). from, till: the seconds it cuts.
--- hold: how long it hangs whole. slide: where it drifts once it is free. lean, size: of its contact.
type Shape = { kit: string, from: number, till: number, hold: number, slide: Vector3, lean: number, size: number, heavy: boolean?, path: { Vector3 }? }
local SHAPES: { [string]: Shape } = {
	Notch = { kit = "Notch", from = 0.315, till = 0.455, hold = 0.11, slide = v(-1, -0.3, 0.4), lean = 0.55, size = 1.1,
		path = { v(3.72, 3.25, 8.13), v(3.98, 5.96, 5.79), v(3.23, 8.58, 0.36), v(1.99, 7.47, -5.62), v(0.75, 3.87, -9.29), v(-0.72, -0.6, -10.55), v(-3.53, -2.4, -9.86), v(-5.72, -2.5, -8.97), v(-7.5, -2.4, -7.6) } },
	Backspin = { kit = "Backspin", from = 0.315, till = 0.455, hold = 0.11, slide = v(-0.8, 0, 0.9), lean = 1.5, size = 1.1,
		path = { v(-2.51, -1.25, 9.02), v(3.52, -1.05, 8.73), v(8.1, -0.92, 5.08), v(9.77, -0.7, -1.01), v(7.68, -0.58, -6.64), v(2.85, -0.41, -10.03), v(-5.09, -1.09, -9.29), v(-9.3, -1.54, -4.55), v(-9.98, -1.77, -0.06) } },
	Crank = { kit = "Crank", from = 0.365, till = 0.505, hold = 0.12, slide = v(0.8, 0.9, 0.5), lean = -0.8, size = 1.25,
		path = { v(-7.81, -2.4, -3.56), v(-7.07, -2.2, -5.11), v(-5.55, -1.69, -7.01), v(-2.62, -0.25, -8.76), v(1.61, 1.91, -8.84), v(5.49, 5.21, -5.26), v(7.05, 6.1, -1.05), v(7.22, 5.92, 2.1), v(6.96, 5.35, 4.23) } },
	Deadfall = { kit = "Deadfall", from = 0.615, till = 0.72, hold = 0.16, slide = v(0, -0.5, 0.4), lean = 0.08, size = 1.6, heavy = true,
		path = { v(0.74, 2.53, 8.85), v(0.68, 5.29, 6.96), v(0.61, 8.08, 2.63), v(0.3, 7.96, -4.55), v(0.22, 5.27, -8.5), v(0.08, 0.91, -10.93), v(0, -2.3, -11.21) } },
	Overwind = { kit = "Overwind", from = 0.365, till = 0.505, hold = 0.17, slide = v(-0.7, -0.4, 0.3), lean = 0.3, size = 1.7, heavy = true,
		path = { v(4.84, 1.53, 8.23), v(5.18, 3.91, 6.42), v(3.41, 7.13, 4.29), v(2.55, 8.59, 0.44), v(2.14, 7.88, -4.51), v(1.23, 5.25, -8.29), v(0, 0.9, -10.54), v(-1.61, -2.1, -10.58), v(-3.33, -2.4, -10.22), v(-4.57, -2.4, -9.83) } },
	Drive = { kit = "Drive", from = 0.15, till = 0.27, hold = 0.2, slide = v(0, 0, -2.2), lean = 0.1, size = 0.9 },
	DriveOut = { kit = "DriveOut", from = 0.59, till = 0.675, hold = 0.1, slide = v(0.8, 0.3, 0.3), lean = 1.2, size = 1,
		path = { v(0.21, -1.1, -10.78), v(2.4, -0.9, -10.1), v(5.77, 0.24, -8.55), v(8.45, 1.49, -5.63), v(9.19, 1.94, -4.07), v(9.3, 2.06, -3.5) } },
	Jackup = { kit = "Jackup", from = 0.165, till = 0.39, hold = 0.1, slide = v(-0.2, 1.1, 0.3), lean = -0.15, size = 1.1,
		path = { v(5.18, -2.4, -7.55), v(4.66, -2.2, -7.92), v(3.97, -1.31, -8.5), v(2.95, 0.35, -8.97), v(1.48, 2.35, -9.03), v(0.23, 5.87, -7.61), v(-0.26, 8.5, -5.01), v(-0.6, 9.72, -2.51), v(-0.85, 10.2, 0.55), v(-1.03, 9.77, 3.45) } },
	Piledrive = { kit = "Piledrive", from = 0.165, till = 0.275, hold = 0.13, slide = v(-0.2, -0.9, 0.3), lean = 0.3, size = 1.4, heavy = true,
		path = { v(1.41, 3.76, 8.75), v(1.82, 4.83, 7.91), v(2.46, 6.47, 6.14), v(3.19, 8.09, 2.81), v(3.57, 8.33, -1.97), v(2.8, 5.79, -7.21), v(0.51, -0.25, -10.17), v(-0.26, -3.95, -9.56) } },
}

local TURN = CFrame.Angles(0, math.pi, 0) -- the importer turned every mesh round

local folder: Instance
local kit: Instance? = nil

local function sat(x: number): number
	return math.clamp(x, 0, 1)
end

local function out3(x: number): number
	return 1 - (1 - sat(x)) ^ 3
end

local function near(pos: Vector3): boolean
	local cam = Workspace.CurrentCamera
	return kit ~= nil and cam ~= nil and (pos - cam.CFrame.Position).Magnitude < FAR
end

-- ------------------------------------------------------------------ meshes
type Sheet = { part: BasePart, sa: SurfaceAppearance, name: string, base: Vector3, center: Vector3, glow: number, tone: Tone? }
local spare: { [string]: { Sheet } } = {}

local function take(name: string, tone: Tone): Sheet?
	local list = spare[name]
	local s = list and table.remove(list)
	if not s then
		local tpl = kit and kit:FindFirstChild(name)
		if not tpl then
			return nil
		end
		local part = tpl:Clone() :: BasePart
		s = { part = part, sa = part:FindFirstChildOfClass("SurfaceAppearance") :: SurfaceAppearance, name = name, base = (tpl :: BasePart).Size, center = tpl:GetAttribute("Center") :: Vector3, glow = -1 }
	end
	local sheet = s :: Sheet
	if sheet.tone ~= tone then
		sheet.tone = tone
		sheet.sa.Color, sheet.sa.EmissiveTint = tone.tint, tone.glow
	end
	sheet.part.Parent = folder
	return sheet
end

local function give(s: Sheet?)
	if s then
		s.part.Parent = nil
		local list = spare[s.name]
		if not list then
			list = {}
			spare[s.name] = list
		end
		table.insert(list, s)
	end
end

local function put(s: Sheet, at: CFrame, scale: number, clear: number, glow: number)
	s.part.Size = s.base * scale
	s.part.CFrame = at * CFrame.new(s.center * scale) * TURN
	s.part.Transparency = math.clamp(clear, 0.02, 1) -- under 0.02 the engine cuts the soft edges hard
	if math.abs(s.glow - glow) > 0.05 then
		s.glow = glow
		s.sa.EmissiveStrength = glow
	end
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

type Spray = { at: Attachment, mist: ParticleEmitter, chips: ParticleEmitter, embers: ParticleEmitter, freeAt: number, tone: Tone? }
local sprays: { Spray } = {}

local function newSpray(): Spray
	local at = Instance.new("Attachment")
	at.Name = "RatchetSpray"
	at.Parent = Workspace.Terrain
	local m = Instance.new("ParticleEmitter")
	m.Name = "Mist"
	m.Enabled = false
	m.Texture = MIST
	m.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	m.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	m.LightEmission, m.LightInfluence, m.Brightness = 0.55, 0, 1.1
	m.Size = keys(0, 1.6, 0.35, 3.2, 1, 4.6)
	m.Transparency = keys(0, 0.35, 0.35, 0.55, 1, 1)
	m.Lifetime = NumberRange.new(0.45, 0.95)
	m.Speed = NumberRange.new(1, 6)
	m.SpreadAngle = Vector2.new(35, 35)
	m.Drag = 3
	m.Acceleration = v(0, 2.5, 0)
	m.Rotation = NumberRange.new(0, 360)
	m.RotSpeed = NumberRange.new(-25, 25)
	m.Parent = at
	local c = Instance.new("ParticleEmitter")
	c.Name = "Chips"
	c.Enabled = false
	c.Texture = CHIP
	c.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
	c.FlipbookMode = Enum.ParticleFlipbookMode.Loop
	c.FlipbookFramerate = NumberRange.new(0)
	c.FlipbookStartRandom = true
	c.LightEmission, c.LightInfluence, c.Brightness = 0.7, 0, 2
	c.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.42, 0.2), NumberSequenceKeypoint.new(0.6, 0.32, 0.16), NumberSequenceKeypoint.new(1, 0) })
	c.Lifetime = NumberRange.new(0.3, 0.8)
	c.Speed = NumberRange.new(2, 11)
	c.SpreadAngle = Vector2.new(70, 70)
	c.Drag = 2.6
	c.Acceleration = v(0, -7, 0)
	c.Rotation = NumberRange.new(0, 360)
	c.RotSpeed = NumberRange.new(-220, 220)
	c.Parent = at
	local e = Instance.new("ParticleEmitter")
	e.Name = "Embers"
	e.Enabled = false
	e.Texture = STAR
	e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 3
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.26, 0.1), NumberSequenceKeypoint.new(1, 0.02) })
	e.Squash = NumberSequence.new(1.8)
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Lifetime = NumberRange.new(0.25, 0.7)
	e.Speed = NumberRange.new(10, 34)
	e.SpreadAngle = Vector2.new(48, 48)
	e.Drag = 2.4
	e.Acceleration = v(0, -48, 0)
	e.Parent = at
	return { at = at, mist = m, chips = c, embers = e, freeAt = 0 }
end

--- Mist, splinters and embers torn off at `pos`, thrown along `dir`.
local function tear(pos: Vector3, dir: Vector3, tone: Tone, mist: number, chips: number, embers: number)
	local now = os.clock()
	local s: Spray? = nil
	for _, x in sprays do
		if x.freeAt < now then
			s = x
			break
		end
	end
	if not s then
		if #sprays >= 28 then
			return
		end
		s = newSpray()
		table.insert(sprays, s :: Spray)
	end
	local spray = s :: Spray
	spray.freeAt = now + 1
	if spray.tone ~= tone then
		spray.tone = tone
		spray.mist.Color, spray.chips.Color, spray.embers.Color = tone.mist, tone.ember, tone.ember
	end
	dir = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis
	spray.at.WorldCFrame = CFrame.lookAlong(pos, dir, if math.abs(dir.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis) * CFrame.Angles(-math.pi / 2, 0, 0)
	if mist > 0 then
		spray.mist:Emit(mist)
	end
	if chips > 0 then
		spray.chips:Emit(chips)
	end
	if embers > 0 then
		spray.embers:Emit(embers)
	end
end

local lamps: { PointLight } = {}
local function lampAt(pos: Vector3, range: number, tone: Tone): PointLight
	local l = table.remove(lamps)
	if not l then
		local at = Instance.new("Attachment")
		at.Name = "RatchetLamp"
		at.Parent = Workspace.Terrain
		l = Instance.new("PointLight")
		l.Shadows = false
		l.Parent = at
	end
	local lamp = l :: PointLight;
	(lamp.Parent :: Attachment).WorldPosition = pos
	lamp.Color, lamp.Range, lamp.Brightness, lamp.Enabled = tone.light, range, 0, true
	return lamp
end

local function putOut(lamp: PointLight?)
	if lamp then
		lamp.Enabled = false
		table.insert(lamps, lamp)
	end
end

-- ------------------------------------------------------------------ the cut
export type Source = {
	model: Model,
	time: () -> number?, -- seconds into the move, nil once it is over
	tip: () -> Vector3?,
	stopped: () -> boolean, -- held by hitstop
}
type Cut = {
	shape: Shape, src: Source, root: BasePart, tone: Tone, scale: number,
	at: CFrame, -- the space the meshes are placed in
	along: number, -- how far the point has come down its path
	step: number, -- which mesh is shown
	sheet: Sheet?, wake: Sheet?,
	torn: number, -- how much of it has been torn off, in eighths
	age: number, -- since it left the body; negative before
	flare: number, lamp: PointLight?,
}
local cuts: { Cut } = {}

--- Where on its path the point is, never going back: 0 to 1, and how far beside it.
local function follow(path: { Vector3 }, p: Vector3, from: number): (number, Vector3)
	local n = #path - 1
	local best, where, off = math.huge, from, Vector3.zero
	for i = math.max(1, math.floor(from * n)), n do
		local a, b = path[i], path[i + 1]
		local d = b - a
		local t = sat((p - a):Dot(d) / d:Dot(d))
		local q = a + d * t
		local far = (p - q).Magnitude
		if far < best then
			best, where, off = far, (i - 1 + t) / n, p - q
		end
	end
	return math.max(where, from), off
end

local function show(c: Cut, which: string)
	local name = c.shape.kit .. "_" .. which
	if not c.sheet or c.sheet.name ~= name then
		give(c.sheet)
		c.sheet = take(name, c.tone)
	end
end

--- An attack has begun. `src` answers for the blade until the move is over. `size`: how much bigger than life.
function RatchetFX.swing(moveId: string, src: Source, size: number, hot: boolean)
	local shape = SHAPES[moveId]
	local root = src.model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not shape or not root or #cuts >= MAX_CUTS or not near(root.Position) then
		return
	end
	table.insert(cuts, {
		shape = shape, src = src, root = root, tone = if hot then RED else GOLD, scale = size, at = root.CFrame,
		along = 0, step = 0, torn = 0, age = -1, flare = 0,
	})
end

local function shed(c: Cut, upTo: number)
	local path = c.shape.path
	while c.torn < upTo do
		c.torn += 1
		local x = (c.torn - 0.5) / 8
		local here, back
		if path then
			local i = x * (#path - 1)
			local k = math.min(math.floor(i), #path - 2)
			local a, b = path[k + 1], path[k + 2]
			here, back = a:Lerp(b, i - k) * 0.92, a - b
		else
			local turn = CFrame.Angles(0, 0, x * 9)
			here, back = turn * v(1.6 * (1 - x), 0, 0) + v(0, 0, -2.5 - 12 * x), turn * v(0.4, 1, 0.9)
		end
		-- thick at the old end, only splinters by the new one
		tear(c.at * (here * c.scale), c.at:VectorToWorldSpace(back), c.tone, if x < 0.7 then 1 else 0, if x < 0.6 then 2 else 3, if c.torn % 2 == 0 then 3 else 1)
	end
end

local function drop(c: Cut)
	give(c.sheet)
	give(c.wake)
	putOut(c.lamp)
	c.sheet, c.wake, c.lamp = nil, nil, nil
end

--- True when nothing of it is left.
local function drawCut(c: Cut, dt: number): boolean
	local shape = c.shape
	if c.age < 0 then
		local t, tip = c.src.time(), c.src.tip()
		if not c.root.Parent or not t or not tip then
			if c.step == 0 then
				return true -- stopped before it cut anything
			end
			c.age = shape.hold
		elseif t < shape.from then
			return false
		else
			local space = c.root.CFrame
			if shape.path then
				local along, off = follow(shape.path, space:PointToObjectSpace(tip) / c.scale, c.along)
				c.along = math.max(along, 0.9 * (t - shape.from) / (shape.till - shape.from))
				if off.Magnitude > 1.2 then
					off = off.Unit * 1.2
				end
				c.at = space * CFrame.new(off * c.scale)
			else
				c.along = sat((t - shape.from) / (shape.till - shape.from))
				c.at = space
			end
			local reach = 0.2 + 0.8 * sat(c.along / 0.96)
			local step = #STEPS
			for i, s in STEPS do
				if s >= reach - 0.03 then
					step = i
					break
				end
			end
			c.step = math.max(c.step, step)
			show(c, "Cut" .. c.step)
			local lamp = c.lamp or lampAt(tip, 16, c.tone)
			c.lamp = lamp;
			(lamp.Parent :: Attachment).WorldPosition = tip
			lamp.Brightness = 1.1 * sat(c.along)
			shed(c, math.floor(sat(c.along) * 6.99))
			if c.along >= 0.96 or t >= shape.till then
				c.step = #STEPS
				show(c, "Cut6")
				c.age = 0
				c.wake = take(shape.kit .. "_Wake", c.tone)
				shed(c, 8)
			end
		end
	elseif not c.src.stopped() then
		c.age += dt
	end

	c.flare = math.max(0, c.flare - dt / 0.14)
	local age = math.max(c.age, 0)
	local left = age - shape.hold
	local state, whole = 0, shape.hold
	for i, long in EATEN do
		if left > 0 then
			state = i
			left -= long
		end
		whole += long
	end
	local x = sat(age / whole)
	if x >= 1 then
		give(c.sheet)
		c.sheet = nil
	else
		if state > 0 then
			show(c, "Cut6_" .. (state + 1))
		end
		if c.sheet then
			-- it slides on a little along the way it was going, then hangs; the lance keeps turning
			local on = CFrame.new(shape.slide * (out3(x) * c.scale))
			if not shape.path then
				on *= CFrame.Angles(0, 0, 9 * (c.along + age))
			end
			put(c.sheet, c.at * on, c.scale * (1 + 0.04 * out3(x)), 0.02 + 0.5 * sat((x - 0.75) / 0.25) ^ 2, GLOW * (1 - 0.55 * x) * (1 + 0.6 * c.flare))
		end
	end
	if c.wake then
		local w = age / WAKE_LIFE
		if w >= 1 then
			give(c.wake)
			c.wake = nil
		else
			local late = CFrame.new(0.5 * w, -0.9 * w * w, 0.7 * w)
			put(c.wake, c.at * late, c.scale * (0.94 + 0.12 * out3(w)), 0.15 + 0.85 * w ^ 1.3, 1.2 * (1 - w))
		end
	end
	if c.lamp and c.age >= 0 then
		c.lamp.Brightness = 1.1 * (1 - x) ^ 2
	end
	return x >= 1 and c.wake == nil
end

-- ------------------------------------------------------------------ suns, crowns, cracks: things that open and fade
-- states: the meshes it goes through, each until its share of the life
type Bloom = { at: CFrame, states: { { till: number, mesh: string } }, tone: Tone, from: number, to: number, tall: number, life: number, spin: number, glow: number, clear: number, hang: number, t: number, sheet: Sheet? }
local blooms: { Bloom } = {}

local function bloom(at: CFrame, states: { { till: number, mesh: string } }, tone: Tone, from: number, to: number, life: number, more: { [string]: number }?)
	local m = more or {} :: { [string]: number }
	table.insert(blooms, { at = at, states = states, tone = tone, from = from, to = to, life = life, tall = m.tall or 0, spin = m.spin or 0, glow = m.glow or 2, clear = m.clear or 0.02, hang = m.hang or 0.4, t = -(m.wait or 0) })
end

local function drawBloom(b: Bloom, dt: number): boolean
	b.t += dt
	if b.t < 0 then
		return false
	end
	local x = b.t / b.life
	if x >= 1 then
		give(b.sheet)
		b.sheet = nil
		return true
	end
	for _, state in b.states do
		if x < state.till then
			if not b.sheet or b.sheet.name ~= state.mesh then
				give(b.sheet)
				b.sheet = take(state.mesh, b.tone)
			end
			break
		end
	end
	local s = b.sheet
	if s then
		local open = 1 - (1 - x) ^ 5
		local fade = sat((x - b.hang) / (1 - b.hang))
		local scale = b.from + (b.to - b.from) * open
		local at = b.at * CFrame.Angles(0, 0, b.spin * (b.t + 0.3 * open))
		put(s, at, scale, b.clear + (1 - b.clear) * fade ^ 1.6, b.glow * (1 - 0.8 * fade))
		if b.tall > 0 then -- it shoots up, and sinks a little as it burns out
			local y = sat(b.t / 0.07)
			local high = (0.15 + 0.85 * out3(y)) * (1 - 0.25 * fade) * b.tall
			s.part.Size = s.base * v(scale, scale * high, scale)
			s.part.CFrame = b.at * CFrame.new(s.center * v(scale, scale * high, scale)) * TURN
		end
	end
	return false
end

local SUN = { { till = 0.55, mesh = "Sun" }, { till = 1, mesh = "Sun_2" } }
local DIAL = { { till = 1, mesh = "Dial" } }
local CROWN = { { till = 0.34, mesh = "Crown" }, { till = 0.5, mesh = "Crown_2" }, { till = 0.66, mesh = "Crown_3" }, { till = 0.82, mesh = "Crown_4" }, { till = 1, mesh = "Crown_5" } }
local CRACK = { { till = 1, mesh = "Crack" } }
local LAID = CFrame.Angles(-math.pi / 2, 0, 0) -- flat on the road

--- The ring, and the dial that turns the other way inside it, open at `at` (facing along it).
function RatchetFX.sun(at: CFrame, size: number, life: number, hot: boolean, wait: number?)
	if not near(at.Position) then
		return
	end
	local tone = if hot then RED else GOLD
	bloom(at, SUN, tone, 0.2 * size, size, life, { spin = 7, glow = 2.2, wait = wait or 0 })
	bloom(at * CFrame.new(0, 0, 0.1), DIAL, tone, 0.15 * size, 0.92 * size, life * 0.8, { spin = -5, glow = 2.6, hang = 0.25, wait = wait or 0 })
end

--- Slabs of the road itself, thrown up round the blow. They take the colour of what was hit, never of who was.
local function breakRoad(pos: Vector3, size: number)
	local bodies = {}
	for _, h in Workspace:GetPartBoundsInRadius(pos, 9) do
		local model = h:FindFirstAncestorWhichIsA("Model")
		if model and model:FindFirstChildOfClass("Humanoid") then
			table.insert(bodies, model)
		end
	end
	local look = RaycastParams.new()
	look.FilterType = Enum.RaycastFilterType.Exclude
	look.FilterDescendantsInstances = { folder, table.unpack(bodies) }
	local hit = Workspace:Raycast(pos + v(0, 2, 0), v(0, -6, 0), look)
	local colour = if hit and hit.Instance:IsA("BasePart") then hit.Instance.Color else Color3.fromRGB(58, 58, 62)
	local stuff = if hit then hit.Material else Enum.Material.Asphalt
	for i = 1, 11 do
		local a = (i + math.random() * 0.6) / 11 * 2 * math.pi
		local out = v(math.cos(a), 0, math.sin(a))
		local s = 0.45 + math.random() ^ 2 * 1.1
		local slab = Instance.new("WedgePart")
		slab.Name = "RoadSlab"
		slab.Size = v(s, s * 0.42, s * (0.9 + 0.7 * math.random()))
		slab.Color, slab.Material = colour:Lerp(Color3.new(), 0.25 * math.random()), stuff
		slab.CanQuery, slab.CanTouch = false, false
		slab.CFrame = CFrame.new(pos + out * (1.6 + 1.6 * math.random()) * size + v(0, 0.5, 0)) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		slab.Parent = folder
		slab.AssemblyLinearVelocity = out * (9 + 9 * math.random()) + v(0, 20 + 18 * math.random(), 0)
		slab.AssemblyAngularVelocity = v(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 26
		task.delay(1.3 + 0.3 * math.random(), function()
			TweenService:Create(slab, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = slab.Size * 0.05 }):Play()
		end)
		Debris:AddItem(slab, 2)
	end
end

--- A heavy blow has come down at `pos` on the road. `teeth`: how many were spent in it.
function RatchetFX.slam(pos: Vector3, teeth: number, hot: boolean)
	if not near(pos) then
		return
	end
	local tone = if hot then RED else GOLD
	local size = 0.8 + 0.1 * teeth
	local turn = CFrame.new(pos + v(0, 0.06, 0)) * CFrame.Angles(0, math.random() * 6.28, 0)
	bloom(turn * LAID, CRACK, tone, 0.5 * size, 1.15 * size, 2.2, { glow = 4, hang = 0.3 })
	bloom(turn * CFrame.new(0, 0.1, 0) * LAID, SUN, tone, 0.3 * size, 1.9 * size, 0.55, { spin = 5, glow = 2.4, hang = 0.3 })
	bloom(turn * CFrame.new(0, 0.18, 0) * LAID, DIAL, tone, 0.2 * size, 1.5 * size, 0.45, { spin = -5, glow = 2.6, hang = 0.2 })
	bloom(turn, CROWN, tone, 0.55 * size, 0.95 * size, 0.5, { tall = 1.15, glow = 2.6, hang = 0.7 })
	for i = 1, 6 do
		local a = i / 6 * 2 * math.pi
		local out = v(math.cos(a), 0, math.sin(a))
		tear(pos + out * 2.4 * size + v(0, 0.4, 0), out + v(0, 0.9, 0), tone, 2, 4, 7 + teeth)
	end
	breakRoad(pos, size)
end

-- ------------------------------------------------------------------ the light round the real ring
type Halo = { sun: Sheet?, dial: Sheet?, tone: Tone?, turn: number, seen: number }
local halos: { [Model]: Halo } = {}

--- Every frame while the blade is drawn. `at`: the middle of its ring. `strength`: 0 to 1, none at 0.
function RatchetFX.halo(model: Model, at: CFrame, strength: number, hot: boolean, dt: number)
	local h = halos[model]
	if strength < 0.02 or not near(at.Position) then
		if h then
			give(h.sun)
			give(h.dial)
			halos[model] = nil
		end
		return
	end
	if not h then
		h = { turn = 0, seen = 0 }
		halos[model] = h
	end
	local tone = if hot then RED else GOLD
	if h.tone ~= tone then
		h.tone = tone
		give(h.sun)
		give(h.dial)
		h.sun, h.dial = take("Sun", tone), take("Dial", tone)
	end
	h.turn += dt * (0.5 + 2.2 * strength)
	local breath = 0.5 + 0.5 * math.sin(os.clock() * 2.4)
	local clear = 1 - strength * (0.62 + 0.2 * breath)
	if h.sun then
		put(h.sun, at * CFrame.new(0, 0, 0.05) * CFrame.Angles(0, 0, -h.turn), 0.66 + 0.16 * strength + 0.02 * breath, clear, 0.6 + 1.2 * strength)
	end
	if h.dial then
		put(h.dial, at * CFrame.Angles(0, 0, 1.6 * h.turn), 0.5 + 0.1 * strength, math.min(1, clear + 0.18), 0.5 + strength)
	end
end

-- ------------------------------------------------------------------ contact
type Bolt = { beam: Beam, a: Attachment, b: Attachment }
type Hit = { t: number, pos: Vector3, line: Vector3, scale: number, tone: Tone, bolts: { Bolt }, lamp: PointLight, light: Highlight }
local hits: { Hit } = {}
local spareBolts: { Bolt } = {}
local LIFE = 0.26

local function bolt(): Bolt
	local k = table.remove(spareBolts)
	if k then
		return k
	end
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Name, b.Name = "RatchetFlash", "RatchetFlash"
	a.Parent, b.Parent = Workspace.Terrain, Workspace.Terrain
	local o = Instance.new("Beam")
	o.Attachment0, o.Attachment1 = a, b
	o.Texture, o.TextureMode, o.TextureLength, o.TextureSpeed = FLASH, Enum.TextureMode.Stretch, 1, 0
	o.LightInfluence, o.LightEmission, o.Brightness = 0, 0.8, 1.5
	o.FaceCamera, o.Segments, o.ZOffset = true, 1, 2.5
	o.Enabled = false
	o.Parent = a
	return { beam = o, a = a, b = b }
end

local function lay(k: Bolt, from: Vector3, to: Vector3, width: number, clear: number)
	k.beam.Enabled = width > 0.02 and clear < 1
	k.a.WorldPosition, k.b.WorldPosition = from, to
	k.beam.Width0, k.beam.Width1 = width, width
	k.beam.Transparency = NumberSequence.new(sat(clear))
end

--- An attack has landed on `victim`. `teeth`: how many are in it (Overwind).
function RatchetFX.contact(moveId: string, model: Model, victim: Model, pos: Vector3, aim: Vector3, teeth: number, hot: boolean)
	if not near(pos) then
		return
	end
	local shape = SHAPES[moveId] or SHAPES.Notch
	local tone = if hot then RED else GOLD
	local size = shape.size * (1 + 0.07 * teeth)
	for _, c in cuts do
		if c.src.model == model then
			c.flare = 1
		end
	end
	local body = victim:FindFirstChild("UpperTorso") or victim:FindFirstChild("HumanoidRootPart")
	local at = (if body and body:IsA("BasePart") then body.Position else pos) - aim * 1.1
	local side = aim:Cross(Vector3.yAxis)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local h = Instance.new("Highlight")
	h.Name = "RatchetHit"
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.OutlineTransparency = 1
	h.FillColor, h.FillTransparency = tone.pale, 0.62
	h.Adornee = victim
	h.Parent = folder
	local bolts = { bolt(), bolt() }
	for _, k in bolts do
		k.beam.Color = ColorSequence.new(tone.pale, tone.light)
	end
	table.insert(hits, { t = 0, pos = at, line = (Vector3.yAxis + side * shape.lean).Unit, scale = size, tone = tone, bolts = bolts, lamp = lampAt(at, 16, tone), light = h })
	-- the ring of the sword stamped on them, and sparks thrown back along the cut and on through
	local face = CFrame.lookAlong(at - aim * 0.4, aim) * CFrame.Angles(0.25 * shape.lean, 0.3, math.random() * 6)
	RatchetFX.sun(face, (if shape.heavy then 1.05 else 0.68) * size, if shape.heavy then 0.5 else 0.36, hot)
	tear(at, v(0, 0.5, 0) - aim, tone, 1, 6, if shape.heavy then 22 else 12)
	tear(at, aim + side * shape.lean * 0.6, tone, 2, 6, if shape.heavy then 22 else 12)
end

local function drawHit(h: Hit, dt: number): boolean
	local x = h.t / LIFE
	h.t += dt
	if x >= 1 then
		for _, k in h.bolts do
			k.beam.Enabled = false
			table.insert(spareBolts, k)
		end
		putOut(h.lamp)
		h.light:Destroy()
		return true
	end
	-- full length within two frames; then it narrows to a thread, and a second one crosses it
	local open = out3(h.t / 0.045)
	local long = (4.4 + 2.8 * open) * h.scale
	local thin = (1 - x) ^ 1.7
	lay(h.bolts[1], h.pos + h.line * long * (1 - 0.5 * x * x), h.pos - h.line * long * (0.85 + 0.25 * x), 2.3 * h.scale * thin, x ^ 3)
	local y = sat((h.t - 0.02) / (LIFE - 0.02))
	local cross = (Vector3.new(h.line.X, 0, h.line.Z) * 2.2 + Vector3.yAxis * 0.35)
	cross = if cross.Magnitude > 0.5 then cross.Unit else Vector3.yAxis
	lay(h.bolts[2], h.pos + cross * long * 0.75 * out3(y * 2), h.pos - cross * long * 0.75 * out3(y * 2), if y > 0 then 1.3 * h.scale * (1 - y) else 0, 0.2 + 0.8 * y)
	h.lamp.Brightness = 2.6 * (1 - x) ^ 2
	h.light.FillColor = h.tone.pale:Lerp(h.tone.light, sat(x * 2.5))
	h.light.FillTransparency = 0.62 + 0.38 * sat(x * 1.8)
	return false
end

--- Embers and a breath of mist, for small things: the point touching the road, a tooth going home.
function RatchetFX.spit(pos: Vector3, dir: Vector3, mist: number, embers: number, hot: boolean)
	if near(pos) then
		tear(pos, dir, if hot then RED else GOLD, mist, math.floor(embers / 3), embers)
	end
end

-- ------------------------------------------------------------------ API
--- One of everything that wears a picture, so the pictures are here before the first cut.
function RatchetFX.pictures(): { Instance }
	local s, k = newSpray(), bolt()
	table.insert(sprays, s)
	table.insert(spareBolts, k)
	return { s.mist, s.chips, k.beam }
end

function RatchetFX.init(fxFolder: Instance, fxKit: Instance)
	folder, kit = fxFolder, fxKit
	-- A sheet shows as bare grey until it has been drawn once with its picture. So one of each is drawn now, as a
	-- speck too small and too clear to see, and waits in the pool after that.
	task.spawn(function()
		local first = {}
		for _, tpl in fxKit:GetChildren() do
			local s = if tpl:IsA("MeshPart") then take(tpl.Name, GOLD) else nil
			if s then
				table.insert(first, s)
			end
		end
		local till = os.clock() + 2
		while os.clock() < till do
			local camera = Workspace.CurrentCamera
			if camera then
				for _, s in first do
					s.part.Size = s.base * 0.002
					s.part.CFrame = camera.CFrame * CFrame.new(0, 0, -6)
					s.part.Transparency = 0.97
				end
			end
			task.wait()
		end
		for _, s in first do
			give(s)
		end
	end)
end

--- The character is gone, or no Warden any more.
function RatchetFX.forget(model: Model)
	local h = halos[model]
	if h then
		give(h.sun)
		give(h.dial)
		halos[model] = nil
	end
end

function RatchetFX.step(dt: number)
	for i = #cuts, 1, -1 do
		if drawCut(cuts[i], dt) then
			drop(cuts[i])
			table.remove(cuts, i)
		end
	end
	for i = #blooms, 1, -1 do
		if drawBloom(blooms[i], dt) then
			table.remove(blooms, i)
		end
	end
	for i = #hits, 1, -1 do
		if drawHit(hits[i], dt) then
			table.remove(hits, i)
		end
	end
end

return RatchetFX
