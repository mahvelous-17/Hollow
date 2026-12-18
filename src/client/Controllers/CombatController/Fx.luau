--!strict
--[[
	Combat feedback (client only): sounds, impact bursts, finisher shockwave and
	debris, hit flash, damage numbers, target health bar, camera shake.

	Readability rules (Project Hollow art direction): one hot colour (crimson)
	for this ability, bright white only at the exact contact point, everything
	fades in under 0.4 s, nothing covers the victim's silhouette for long.
	Particle textures are Roblox built-ins (rbxasset://), so no uploads needed.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local MarrowLash = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MarrowLash"))
local TexGen = require(script.Parent:WaitForChild("TexGen"))

local Fx = {}

local COLORS = MarrowLash.Colors
local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local SHAKE_DEGREES = 4
-- Slash-cut sprite generated with ForgeGUI and published to the owner's Roblox
-- account. Everything else anime-styled is generated in-game by TexGen.
local SLASH_SPRITE = "rbxassetid://89994634195614"

local fxFolder: Folder
local cameraApi: any = nil -- foundation CameraController (shake, punchFov), if present
local emitterPart: Part
local emitters: { [string]: ParticleEmitter } = {}
local soundGroup: SoundGroup

-- --------------------------------------------------------------- sound
local function pickPitch(range: { number }): number
	return range[1] + math.random() * (range[2] - range[1])
end

function Fx.sound(name: string, at: Vector3 | BasePart, volumeMul: number?)
	local def = (MarrowLash.Sounds :: any)[name]
	if not def then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = def.ids[math.random(1, #def.ids)]
	s.Volume = def.volume * (volumeMul or 1)
	s.PlaybackSpeed = pickPitch(def.pitch)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 12
	s.RollOffMaxDistance = 140
	s.SoundGroup = soundGroup
	if typeof(at) == "Vector3" then
		local a = Instance.new("Attachment")
		a.WorldPosition = at
		a.Parent = Workspace.Terrain
		s.Parent = a
		Debris:AddItem(a, 4)
	else
		s.Parent = at
		Debris:AddItem(s, 4)
	end
	s:Play()
end

-- --------------------------------------------------------------- particles
local function makeEmitter(name: string, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = emitterPart
	emitters[name] = e
	return e
end

local function buildEmitters()
	emitterPart = Instance.new("Part")
	emitterPart.Name = "CombatEmitter"
	emitterPart.Anchored = true
	emitterPart.CanCollide = false
	emitterPart.CanQuery = false
	emitterPart.CanTouch = false
	emitterPart.Transparency = 1
	emitterPart.Size = Vector3.new(0.2, 0.2, 0.2)
	emitterPart.Parent = fxFolder

	makeEmitter("Sparks", {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(COLORS.hot, COLORS.glow),
		LightEmission = 0.9,
		LightInfluence = 0,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0, 1),
		Lifetime = NumberRange.new(0.15, 0.3),
		Speed = NumberRange.new(26, 48),
		SpreadAngle = Vector2.new(70, 70),
		Drag = 6,
		Acceleration = Vector3.new(0, -30, 0),
		Rotation = NumberRange.new(0, 360),
	})
	makeEmitter("Ichor", {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(COLORS.glow, COLORS.sinew),
		LightEmission = 0.25,
		LightInfluence = 0.4,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.35, 0.6),
		Speed = NumberRange.new(10, 22),
		SpreadAngle = Vector2.new(50, 50),
		Acceleration = Vector3.new(0, -55, 0),
		Drag = 2,
	})
	makeEmitter("Dust", {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(120, 112, 104)),
		LightEmission = 0,
		LightInfluence = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.7, 1.2),
		Speed = NumberRange.new(14, 26),
		SpreadAngle = Vector2.new(180, 8),
		Drag = 5,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
	})
	makeEmitter("Emerge", {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(COLORS.glow, COLORS.sinew),
		LightEmission = 0.5,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new(0.2, 1),
		Lifetime = NumberRange.new(0.25, 0.45),
		Speed = NumberRange.new(6, 14),
		SpreadAngle = Vector2.new(60, 60),
		Acceleration = Vector3.new(0, -20, 0),
	})
end

local function emitAt(name: string, pos: Vector3, count: number, facing: Vector3?)
	local e = emitters[name]
	if not e then
		return
	end
	local dir = facing or Vector3.new(0, 1, 0)
	-- ParticleEmitter emits along the part's +Y; orient +Y along `dir`
	emitterPart.CFrame = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(-math.pi / 2, 0, 0)
	e:Emit(count)
end

-- --------------------------------------------------------------- shapes
local function flashPart(shape: Enum.PartType, color: Color3, cf: CFrame, size: Vector3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = shape
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = fxFolder
	return p
end

local function tween(inst: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end


-- --------------------------------------------------------------- smooth animation
-- Every effect below is driven per rendered frame with easing curves instead of
-- a couple of short tweens, so nothing pops in or snaps between states.
type Anim = { t0: number, dur: number, step: (number, number) -> (), done: (() -> ())? }
local anims: { Anim } = {}

local function animate(dur: number, step: (number, number) -> (), done: (() -> ())?)
	table.insert(anims, { t0 = os.clock(), dur = dur, step = step, done = done })
	step(0, 0)
end

local function easeOutCubic(x: number): number
	return 1 - (1 - x) ^ 3
end
local function easeOutExpo(x: number): number
	return if x >= 1 then 1 else 1 - 2 ^ (-10 * x)
end
local function easeOutBack(x: number): number
	local c1, c3 = 1.70158, 2.70158
	return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end
local function easeInQuad(x: number): number
	return x * x
end
--- 0..1 position of `x` inside [a, b], clamped.
local function span(x: number, a: number, b: number): number
	return math.clamp((x - a) / (b - a), 0, 1)
end

local function stepAnims()
	local now = os.clock()
	local i = 1
	while i <= #anims do
		local a = anims[i]
		local age = now - a.t0
		local x = math.clamp(age / a.dur, 0, 1)
		local ok, err = pcall(a.step, x, age)
		if not ok then
			warn("[Hollow fx]", err)
			x = 1
		end
		if x >= 1 then
			table.remove(anims, i)
			if a.done then
				a.done()
			end
		else
			i += 1
		end
	end
end

local function neonPart(color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = Vector3.new(0.1, 0.1, 0.1)
	return p
end

-- --------------------------------------------------------------- swoosh ribbons
-- A crescent smear that follows the real path of the kagune hook: sharp at the
-- leading point, fattest just behind it, thinning to nothing at the tail.
-- Drawn as a chain of Beams that share their end attachments. Each shared point
-- is oriented once per frame (tangent along the path, width across the path
-- and the view ray), so neighbouring beams meet edge to edge: one continuous
-- surface with no plate seams, overlaps or sawtooth on tight curves. Width,
-- colour and fade blend smoothly along it. Three layers sit on the same
-- points: a wide faint halo, the crimson body and a thin white-hot core.
-- Samples are Catmull-Rom subdivided, so a 5-stud-per-frame swing still bends
-- in a clean curve instead of a polyline.
local SWOOSH_LIFE = 0.2
local SUBDIV = 4
local SWOOSH_PTS = 64

type RibbonLayer = { beams: { Beam }, life: number, widthMul: number, kind: string }
type Swoosh = {
	model: Model,
	side: string,
	getTip: (Model, string) -> Vector3?,
	untilT: number,
	width: number,
	samples: { { p: Vector3, t: number, spd: number } },
	host: Part,
	atts: { Attachment },
	layers: { RibbonLayer },
	maxW: { number },
}
local swooshes: { Swoosh } = {}

local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

local function ribbonBeams(host: Part, atts: { Attachment }, brightness: number): { Beam }
	local beams = {}
	for i = 1, SWOOSH_PTS - 1 do
		local b = Instance.new("Beam")
		b.Attachment0 = atts[i]
		b.Attachment1 = atts[i + 1]
		b.FaceCamera = false -- width follows each shared point's SecondaryAxis, so joints meet edge to edge
		b.Segments = 1
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Brightness = brightness
		b.Enabled = false
		b.Parent = host
		beams[i] = b
	end
	return beams
end

--- Ribbon that follows `getTip(model, side)` for `duration` seconds.
function Fx.swoosh(model: Model, side: string, getTip: (Model, string) -> Vector3?, duration: number, heavy: boolean)
	local host = Instance.new("Part")
	host.Name = "Swoosh"
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.CastShadow = false
	host.Transparency = 1
	host.Size = Vector3.new(0.1, 0.1, 0.1)
	host.CFrame = CFrame.identity -- attachment Position == world position
	local atts = {}
	for i = 1, SWOOSH_PTS do
		local a = Instance.new("Attachment")
		a.Parent = host
		atts[i] = a
	end
	local sw: Swoosh = {
		model = model,
		side = side,
		getTip = getTip,
		untilT = os.clock() + duration,
		width = if heavy then 1.6 else 1.1,
		samples = {},
		host = host,
		atts = atts,
		maxW = table.create(SWOOSH_PTS, math.huge),
		layers = {
			{ beams = ribbonBeams(host, atts, 1.2), life = SWOOSH_LIFE * 1.15, widthMul = 1.75, kind = "halo" },
			{ beams = ribbonBeams(host, atts, 2), life = SWOOSH_LIFE, widthMul = 1, kind = "body" },
			{ beams = ribbonBeams(host, atts, 3), life = SWOOSH_LIFE * 0.55, widthMul = 0.3, kind = "core" },
		},
	}
	host.Parent = fxFolder
	table.insert(swooshes, sw)
end

-- crescent profile along the ribbon: sharp point, belly just behind it, long thin tail
local function ribbonWidth(u: number): number
	if u >= 1 then
		return 0
	end
	return math.min(1, u / 0.1) ^ 0.6 * (1 - u) ^ 1.3
end

local function ribbonAlpha(kind: string, u: number): number
	if u >= 1 then
		return 1
	end
	if kind == "core" then
		return 0.05 + 0.95 * u ^ 1.1
	elseif kind == "halo" then
		return 0.72 + 0.28 * u ^ 0.8
	end
	return 0.12 + 0.88 * u ^ 1.5
end

local function ribbonColor(kind: string, u: number): Color3
	if kind == "core" then
		return Color3.new(1, 1, 1):Lerp(COLORS.hot, math.min(u * 2, 1))
	elseif kind == "halo" then
		return COLORS.glow:Lerp(COLORS.sinew, u)
	end
	return COLORS.hot:Lerp(COLORS.glow, math.min(u * 3, 1)):Lerp(COLORS.sinew, math.max(u - 0.4, 0) / 0.6)
end

-- the smear only exists where the hook is really moving: width and opacity
-- grow with tip speed (studs/s), so it unrolls out of the swing and melts away
-- as the hook slows instead of bunching up into a blob at slow tips
local function speedWeight(spd: number): number
	local x = math.clamp((spd - 12) / 38, 0, 1)
	return x * x * (3 - 2 * x)
end

local function drawRibbon(sw: Swoosh, pts: { { p: Vector3, age: number, spd: number } }, camPos: Vector3)
	local n = math.min(#pts, SWOOSH_PTS)
	local lastAcross = Vector3.xAxis
	local maxW = sw.maxW
	for k = 1, n do
		local p = pts[k].p
		local tangent = pts[math.min(k + 1, n)].p - pts[math.max(k - 1, 1)].p
		if tangent.Magnitude < 1e-4 then
			tangent = Vector3.yAxis
		end
		tangent = tangent.Unit
		local across = tangent:Cross(camPos - p)
		if across.Magnitude < 1e-4 then
			across = lastAcross
		else
			across = across.Unit
			-- keep the side consistent so the strip never flips inside out
			if across:Dot(lastAcross) < 0 and k > 1 then
				across = -across
			end
		end
		lastAcross = across
		sw.atts[k].CFrame = CFrame.fromMatrix(p, tangent, across)
		-- on a bend tighter than half the ribbon, the inner edge would fold back
		-- over itself (white teeth). Cap the width at the local bend radius.
		maxW[k] = math.huge
		if k > 1 and k < n then
			local a = pts[k].p - pts[k - 1].p
			local b = pts[k + 1].p - pts[k].p
			local la, lb = a.Magnitude, b.Magnitude
			if la > 1e-4 and lb > 1e-4 then
				local turn = math.acos(math.clamp(a:Dot(b) / (la * lb), -1, 1))
				if turn > 1e-3 then
					maxW[k] = 1.6 * ((la + lb) * 0.5) / turn
				end
			end
		end
	end
	-- a ribbon can't be wider than it is long: while the smear is still only a
	-- frame or two long, keep it thin so it never pops in as a disc at the hook
	local length = 0
	for k = 2, n do
		length += (pts[k].p - pts[k - 1].p).Magnitude
	end
	local grow = math.clamp(length / (sw.width * 4), 0, 1)
	for _, layer in sw.layers do
		local w = sw.width * layer.widthMul * grow
		for k = 1, SWOOSH_PTS - 1 do
			local beam = layer.beams[k]
			if k < n then
				local ua = pts[k].age / layer.life
				local ub = pts[k + 1].age / layer.life
				local sa, sb = speedWeight(pts[k].spd), speedWeight(pts[k + 1].spd)
				if ua >= 1 or (sa <= 0 and sb <= 0) then
					beam.Enabled = false
				else
					beam.Width0 = math.clamp(w * ribbonWidth(ua) * sa, 0.01, maxW[k])
					beam.Width1 = math.clamp(w * ribbonWidth(ub) * sb, 0.01, maxW[k + 1])
					beam.Transparency = NumberSequence.new(
						1 - (1 - ribbonAlpha(layer.kind, ua)) * math.sqrt(sa),
						1 - (1 - ribbonAlpha(layer.kind, ub)) * math.sqrt(sb)
					)
					beam.Color = ColorSequence.new(ribbonColor(layer.kind, ua), ribbonColor(layer.kind, ub))
					beam.Enabled = true
				end
			elseif beam.Enabled then
				beam.Enabled = false
			end
		end
	end
end

local function stepSwooshes()
	local now = os.clock()
	local cam = Workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	local i = 1
	while i <= #swooshes do
		local sw = swooshes[i]
		if now < sw.untilT and sw.model.Parent then
			local tip = sw.getTip(sw.model, sw.side)
			if tip then
				local last = sw.samples[#sw.samples]
				if not last then
					table.insert(sw.samples, { p = tip, t = now, spd = 0 })
				elseif (last.p - tip).Magnitude > 0.03 then
					local raw = (tip - last.p).Magnitude / math.max(now - last.t, 1 / 240)
					-- light smoothing so one jittery frame does not pinch the ribbon
					table.insert(sw.samples, { p = tip, t = now, spd = last.spd * 0.35 + raw * 0.65 })
				end
			end
		end
		-- drop samples older than the longest layer
		while #sw.samples > 0 and now - sw.samples[1].t > SWOOSH_LIFE * 1.15 do
			table.remove(sw.samples, 1)
		end
		local s = sw.samples
		if #s == 0 and now >= sw.untilT then
			sw.host:Destroy()
			table.remove(swooshes, i)
		else
			-- head first, subdivided
			local pts = {}
			for k = #s, 1, -1 do
				local p1 = s[k]
				table.insert(pts, { p = p1.p, age = now - p1.t, spd = p1.spd })
				if k > 1 then
					local p0 = s[math.min(k + 1, #s)]
					local p2 = s[k - 1]
					local p3 = s[math.max(k - 2, 1)]
					for d = 1, SUBDIV - 1 do
						local f = d / SUBDIV
						table.insert(pts, {
							p = catmull(p0.p, p1.p, p2.p, p3.p, f),
							age = (now - p1.t) + ((now - p2.t) - (now - p1.t)) * f,
							spd = p1.spd + (p2.spd - p1.spd) * f,
						})
					end
				end
			end
			drawRibbon(sw, pts, camPos)
			i += 1
		end
	end
end

-- --------------------------------------------------------------- ring burst
--- Thin neon ring that expands and dissolves, facing the camera. Built from arc
--- segments, so it needs no texture.
function Fx.ringBurst(pos: Vector3, r0: number, r1: number, dur: number, thickness: number, color: Color3)
	local N = 18
	local segs = {}
	for i = 1, N do
		local p = neonPart(color)
		p.Parent = fxFolder
		segs[i] = p
	end
	local cam = Workspace.CurrentCamera
	local facing = if cam then (cam.CFrame.Position - pos).Unit else Vector3.zAxis
	local basis = CFrame.lookAt(pos, pos + facing)
	local spin = (math.random() - 0.5) * 0.6
	-- a shock ring is never a clean circle: drop a few arcs and vary the rest,
	-- so it reads as a pressure wave rather than a target symbol
	local weight = {}
	for i = 1, N do
		weight[i] = if math.random() < 0.22 then 0 else 0.55 + 0.45 * math.random()
	end
	animate(dur, function(x)
		local r = r0 + (r1 - r0) * easeOutExpo(x)
		local th = thickness * (1 - easeInQuad(x)) + 0.02
		local tr = 0.1 + 0.9 * easeInQuad(x)
		local rot = spin * x
		for i, p in segs do
			local a0 = (i - 1) / N * math.pi * 2 + rot
			local a1 = i / N * math.pi * 2 + rot
			local am = (a0 + a1) * 0.5
			local chord = 2 * r * math.sin((a1 - a0) / 2)
			p.Size = Vector3.new(chord + th * 0.5, th * weight[i] + 0.005, 0.03)
			p.Transparency = if weight[i] == 0 then 1 else tr
			p.CFrame = basis * CFrame.Angles(0, 0, am + math.pi / 2) * CFrame.new(0, -r, 0)
		end
	end, function()
		for _, p in segs do
			p:Destroy()
		end
	end)
end


-- --------------------------------------------------------------- anime sprites
--- Flat sprite on an invisible plane; visible from both sides. Returns the part
--- (resize it to scale the sprite) and its two image labels.
local function planeSprite(cf: CFrame, size: number, tex: string, brightness: number): (Part?, { ImageLabel })
	local content = TexGen.get(tex)
	if not content then
		return nil, {}
	end
	local p = Instance.new("Part")
	p.Name = "Sprite_" .. tex
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(size, 0.05, size)
	p.CFrame = cf
	local imgs = {}
	for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.LightInfluence = 0
		sg.Brightness = brightness
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = Vector2.new(256, 256)
		sg.MaxDistance = 200
		sg.Parent = p
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.ImageContent = content
		img.Parent = sg
		table.insert(imgs, img)
	end
	p.Parent = fxFolder
	return p, imgs
end

local function billboard(pos: Vector3, size: number, onTop: boolean): (Attachment, BillboardGui)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = Workspace.Terrain
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(size, size)
	bb.LightInfluence = 0
	bb.Brightness = 2
	bb.AlwaysOnTop = onTop
	bb.MaxDistance = 200
	bb.Parent = a
	return a, bb
end

--- Anime slash arc that sweeps open along the swing, then fades.
--- origin: attacker root CFrame facing the aim. roll tilts the swing plane.
function Fx.slashArc(origin: CFrame, roll: number, radius: number, mirror: boolean)
	local cf = origin * CFrame.new(0, 0.6, -radius * 0.3) * CFrame.Angles(0, 0, roll)
	local p, imgs = planeSprite(cf, radius * 2, "arc", 2.4)
	if not p then
		return
	end
	for _, img in imgs do
		local grad = Instance.new("UIGradient")
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.4, 0),
			NumberSequenceKeypoint.new(0.6, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		grad.Rotation = if mirror then 180 else 0
		grad.Offset = Vector2.new(-1, 0)
		grad.Parent = img
		tween(grad, 0.13, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Quart)
	end
	task.delay(0.12, function()
		tween(p, 0.26, { Size = Vector3.new(radius * 2.25, 0.05, radius * 2.25) }, Enum.EasingStyle.Sine)
		for _, img in imgs do
			tween(img, 0.26, { ImageTransparency = 1 }, Enum.EasingStyle.Sine)
		end
	end)
	Debris:AddItem(p, 0.42)
end

--- Star burst + cut sprite at the contact point. Everything eases in over a few
--- frames, drifts with the swing and dissolves; a ghost copy trails the cut so
--- it reads as motion, not a stamped image.
local function hitSprites(pos: Vector3, dir: Vector3, heavy: boolean)
	local burst = TexGen.get("hitburst")
	if burst then
		local a, bb = billboard(pos, if heavy then 9 else 6, true)
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.ImageContent = burst
		img.Parent = bb
		local rot0 = math.random(0, 359)
		animate(0.3, function(x)
			local grow = easeOutBack(span(x, 0, 0.3))
			local s2 = 0.3 + 0.75 * grow + 0.15 * span(x, 0.3, 1)
			img.Size = UDim2.fromScale(s2, s2)
			img.Rotation = rot0 + 40 * easeOutCubic(x)
			img.ImageTransparency = easeInQuad(span(x, 0.25, 1))
		end, function()
			a:Destroy()
		end)
	end
	-- the ForgeGUI cut: opens across the contact point, slides with the swing,
	-- then thins out. A fainter, wider ghost follows 2 frames behind.
	local cam = Workspace.CurrentCamera
	local screenDir = Vector2.new(1, 0)
	if cam then
		local a2 = cam:WorldToViewportPoint(pos)
		local b2 = cam:WorldToViewportPoint(pos + dir)
		local d2 = Vector2.new(b2.X - a2.X, b2.Y - a2.Y)
		if d2.Magnitude > 1e-3 then
			screenDir = d2.Unit
		end
	end
	local baseRot = math.deg(math.atan2(screenDir.Y, screenDir.X)) + math.random(-25, 25)
	for layer = 1, 2 do
		local ghost = layer == 2
		local size = (if heavy then 11 else 7.5) * (if ghost then 1.25 else 1)
		local att, bb2 = billboard(pos, size, true)
		local cut = Instance.new("ImageLabel")
		cut.BackgroundTransparency = 1
		cut.AnchorPoint = Vector2.new(0.5, 0.5)
		cut.Image = SLASH_SPRITE
		cut.ImageColor3 = if ghost then COLORS.glow else Color3.new(1, 1, 1)
		cut.Parent = bb2
		local delay = if ghost then 0.03 else 0
		local alpha0 = if ghost then 0.55 else 0
		animate(0.32 + delay, function(_, age)
			local t = math.max(age - delay, 0)
			local open = easeOutExpo(span(t, 0, 0.09))
			local fade = span(t, 0.1, 0.32)
			local slide = easeOutCubic(span(t, 0, 0.32)) * 0.12
			cut.Size = UDim2.fromScale(0.1 + 1.0 * open + 0.15 * fade, 0.9 * (1 - 0.65 * easeInQuad(fade)))
			cut.Position = UDim2.fromScale(0.5 + screenDir.X * slide, 0.5 + screenDir.Y * slide)
			cut.Rotation = baseRot + 6 * easeOutCubic(span(t, 0, 0.32))
			cut.ImageTransparency = if t <= 0 then 1 else alpha0 + (1 - alpha0) * easeInQuad(fade)
		end, function()
			att:Destroy()
		end)
	end
end

--- Expanding shock ring on a plane whose normal is `normal`.
function Fx.shockRing(pos: Vector3, normal: Vector3, from: number, to: number, dur: number)
	local cf = CFrame.lookAt(pos, pos + normal) * CFrame.Angles(-math.pi / 2, 0, 0)
	local p, imgs = planeSprite(cf, from, "shockring", 2)
	if not p then
		return
	end
	tween(p, dur, { Size = Vector3.new(to, 0.05, to) }, Enum.EasingStyle.Quart)
	for _, img in imgs do
		tween(img, dur, { ImageTransparency = 1 }, Enum.EasingStyle.Quad)
	end
	Debris:AddItem(p, dur + 0.05)
end

--- Anime focus lines around the screen edge (local player only).
local speedGui: ScreenGui? = nil
local speedToken = 0
function Fx.speedLines(duration: number)
	local tex = TexGen.get("speedlines")
	local lp = Players.LocalPlayer
	local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
	if not tex or not pg then
		return
	end
	local gui = speedGui
	if not gui or not gui.Parent then
		local g = Instance.new("ScreenGui")
		g.Name = "HollowSpeedLines"
		g.IgnoreGuiInset = true
		g.ResetOnSpawn = false
		g.DisplayOrder = -1
		g.Parent = pg
		for i = 1, 14 do
			local img = Instance.new("ImageLabel")
			img.Name = "Line" .. i
			img.BackgroundTransparency = 1
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.SizeConstraint = Enum.SizeConstraint.RelativeXX
			img.Size = UDim2.fromScale(0.6, 0.16)
			img.ImageContent = tex
			img.Parent = g
		end
		speedGui = g
		gui = g
	end
	local g = gui :: ScreenGui
	speedToken += 1
	local token = speedToken
	g.Enabled = true
	local t0 = os.clock()
	task.spawn(function()
		local frame = -1
		while speedToken == token do
			local age = os.clock() - t0
			if age > duration then
				break
			end
			local f = math.floor(age * 24) -- redraw on twos (24 fps feel)
			if f ~= frame then
				frame = f
				local fade = math.clamp(age / duration, 0, 1) ^ 2
				for i, img in g:GetChildren() do
					if img:IsA("ImageLabel") then
						local a = (i / 14) * math.pi * 2 + math.random() * 0.35
						local r = 0.5 + math.random() * 0.08
						img.Position = UDim2.fromScale(0.5 + math.cos(a) * r * 0.62, 0.5 + math.sin(a) * r * 0.62)
						img.Rotation = math.deg(a)
						img.ImageTransparency = 0.15 + 0.85 * fade + math.random() * 0.1
					end
				end
			end
			RunService.RenderStepped:Wait()
		end
		if speedToken == token then
			g.Enabled = false
		end
	end)
end

--- Contact flash + cut streak + ring + sparks. dir = attack direction (world, flat).
function Fx.impact(pos: Vector3, dir: Vector3, heavy: boolean)
	-- hot core: a brief white-hot pop. Neon loses its glow as it turns
	-- transparent, so a slow fade reads as a grey disc; keep it small and quick
	-- and let the point light carry the afterglow.
	local core = flashPart(Enum.PartType.Ball, COLORS.hot, CFrame.new(pos), Vector3.one * 0.4)
	local peak = if heavy then 1.9 else 1.25
	local light = Instance.new("PointLight")
	light.Color = COLORS.glow
	light.Range = if heavy then 18 else 11
	light.Brightness = 3
	light.Shadows = false
	light.Parent = core
	animate(0.26, function(x)
		local cx = span(x, 0, 0.5) -- the ball itself is done in ~0.13 s
		core.Size = Vector3.one * (0.4 + (peak - 0.4) * easeOutExpo(cx))
		core.Transparency = if cx >= 1 then 1 else 0.05 + 0.95 * easeInQuad(cx)
		core.Color = COLORS.hot:Lerp(COLORS.glow, cx)
		light.Brightness = 3 * (1 - easeOutCubic(x))
	end, function()
		core:Destroy()
	end)

	-- spark needles: thin neon spikes that shoot out of the contact point into a
	-- cone along the swing, then thin to hairlines. They start just off the
	-- centre and only fan forward, so with the ring they read as a spray, not a
	-- symbol. Each needle stretches out first, then its back end catches up.
	local fwd = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.zAxis
	local needleCount = if heavy then 9 else 6
	for k = 1, needleCount do
		local spread = Vector3.new(math.random() - 0.5, math.random() - 0.35, math.random() - 0.5) * 1.9
		local d = (fwd + spread).Unit
		if k == 1 then
			d = (fwd + Vector3.new(0, 0.15, 0)).Unit -- one long needle straight along the hit
		end
		local len = (if heavy then 5 else 3.4) * (0.55 + 0.45 * math.random()) * (if k == 1 then 1.4 else 1)
		local th0 = (if heavy then 0.1 else 0.065) * (0.7 + 0.6 * math.random())
		local needle = flashPart(Enum.PartType.Block, if k % 3 == 0 then COLORS.glow else COLORS.hot, CFrame.new(pos), Vector3.new(th0, th0, 0.1))
		local delay = math.random() * 0.025
		local dur = 0.16 + math.random() * 0.07
		animate(dur + delay, function(_, age)
			local x = math.clamp((age - delay) / dur, 0, 1)
			local head = 0.25 + len * easeOutExpo(x)
			local tail = 0.25 + len * easeOutCubic(span(x, 0.2, 1)) * 0.92
			local l = math.max(head - tail, 0.05)
			local th = th0 * (1 - easeInQuad(x)) + 0.01
			needle.Size = Vector3.new(th, th, l)
			needle.CFrame = CFrame.lookAt(pos + d * ((head + tail) * 0.5), pos + d * (head + 1))
			needle.Transparency = if age < delay then 1 else 0.05 + 0.9 * easeInQuad(span(x, 0.35, 1))
		end, function()
			needle:Destroy()
		end)
	end

	-- blood fan: a few droplets thrown along the hit, arcing under gravity and
	-- shrinking as they fly, so the hit leaves a wet trail instead of a pop
	local drops = if heavy then 9 else 5
	for _ = 1, drops do
		local v = (fwd * (8 + math.random() * 9)) + Vector3.new((math.random() - 0.5) * 7, 2 + math.random() * 5, (math.random() - 0.5) * 7)
		local r0 = 0.09 + math.random() * 0.1
		local drop = flashPart(Enum.PartType.Ball, COLORS.sinew, CFrame.new(pos), Vector3.one * r0)
		drop.Material = Enum.Material.SmoothPlastic
		drop.Reflectance = 0.15
		drop.Color = Color3.fromRGB(128, 8, 20)
		local life = 0.35 + math.random() * 0.2
		animate(life, function(_, age)
			local p = pos + v * age + Vector3.new(0, -46, 0) * (0.5 * age * age)
			local x = age / life
			drop.Size = Vector3.one * (r0 * (1 - 0.6 * x))
			drop.CFrame = CFrame.new(p)
			drop.Transparency = easeInQuad(span(x, 0.6, 1))
		end, function()
			drop:Destroy()
		end)
	end

	Fx.ringBurst(pos, 0.4, if heavy then 4.2 else 2.8, if heavy then 0.32 else 0.24, if heavy then 0.22 else 0.14, COLORS.glow)
	hitSprites(pos, dir, heavy)
	emitAt("Sparks", pos, if heavy then 26 else 14, dir)
	emitAt("Ichor", pos, if heavy then 12 else 6, dir + Vector3.new(0, 0.6, 0))
end

--- Ground slam: expanding ring, dust and a scatter of road debris.
function Fx.slam(pos: Vector3)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { fxFolder }
	local hit = Workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), params)
	local ground = if hit then hit.Position else pos
	local groundColor = if hit and hit.Instance:IsA("BasePart") then hit.Instance.Color else Color3.fromRGB(70, 70, 74)
	local groundMat = if hit and hit.Instance:IsA("BasePart") then hit.Instance.Material else Enum.Material.Asphalt
	if hit and hit.Instance:IsA("Terrain") then
		groundColor = Color3.fromRGB(80, 78, 74)
		groundMat = hit.Material
	end

	local ring = flashPart(Enum.PartType.Cylinder, COLORS.glow, CFrame.new(ground + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.15, 2, 2))
	ring.Transparency = 0.15
	tween(ring, 0.35, { Size = Vector3.new(0.05, 22, 22), Transparency = 1 })
	Debris:AddItem(ring, 0.4)

	local inner = flashPart(Enum.PartType.Cylinder, COLORS.hot, CFrame.new(ground + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.1, 1, 1))
	tween(inner, 0.18, { Size = Vector3.new(0.05, 9, 9), Transparency = 1 })
	Debris:AddItem(inner, 0.2)

	Fx.shockRing(ground + Vector3.new(0, 0.3, 0), Vector3.new(0, 1, 0), 3, 26, 0.32)
	emitAt("Dust", ground + Vector3.new(0, 0.5, 0), 14, Vector3.new(0, 1, 0))

	-- debris chunks from the ground surface
	for i = 1, 9 do
		local a = (i / 9) * math.pi * 2 + math.random() * 0.5
		local r = 2.5 + math.random() * 2.5
		local s = 0.5 + math.random() * 0.9
		local chunk = Instance.new("Part")
		chunk.Size = Vector3.new(s, s * 0.6, s * (0.8 + math.random() * 0.4))
		chunk.Color = groundColor
		chunk.Material = groundMat
		chunk.CanQuery = false
		chunk.CanTouch = false
		chunk.CollisionGroup = "Default"
		chunk.CFrame = CFrame.new(ground + Vector3.new(math.cos(a) * r, 0.6, math.sin(a) * r))
			* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		chunk.Parent = fxFolder
		chunk.AssemblyLinearVelocity = Vector3.new(math.cos(a) * 14, 26 + math.random() * 14, math.sin(a) * 14)
		chunk.AssemblyAngularVelocity = Vector3.new(math.random() * 20 - 10, math.random() * 20 - 10, math.random() * 20 - 10)
		task.delay(1.4, function()
			tween(chunk, 0.5, { Transparency = 1 })
		end)
		Debris:AddItem(chunk, 2)
	end
end

--- Short emerge burst where the tendrils break out of the back.
function Fx.emerge(model: Model, anchors: { Vector3 })
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	local back = if torso then -torso.CFrame.LookVector else Vector3.new(0, 1, 0)
	for _, p in anchors do
		emitAt("Emerge", p, 10, back + Vector3.new(0, 0.8, 0))
		Fx.shockRing(p + back * 0.4, back, 0.6, 4.5, 0.2)
	end
	if torso then
		Fx.sound("emerge", torso)
	end
end

-- --------------------------------------------------------------- victim feedback
local flashing: { [Model]: Highlight } = {}

function Fx.hitFlash(model: Model, heavy: boolean)
	local hl = flashing[model]
	if not hl then
		local h = Instance.new("Highlight")
		h.Name = "CombatHitFlash"
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.OutlineTransparency = 1
		h.Adornee = model
		h.Parent = fxFolder
		flashing[model] = h
		hl = h
	end
	local h = hl :: Highlight
	h.FillColor = Color3.new(1, 1, 1)
	h.FillTransparency = 0.05
	h.Enabled = true
	task.delay(if heavy then 0.07 else 0.045, function()
		h.FillColor = COLORS.glow
		tween(h, 0.22, { FillTransparency = 1 })
	end)
	task.delay(0.5, function()
		if flashing[model] == h and h.FillTransparency >= 0.99 then
			h:Destroy()
			flashing[model] = nil
		end
	end)
end

function Fx.damageNumber(pos: Vector3, amount: number, heavy: boolean, killed: boolean)
	local a = Instance.new("Attachment")
	a.WorldPosition = pos + Vector3.new((math.random() - 0.5) * 1.5, 1.2, 0)
	a.Parent = Workspace.Terrain
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(120, 40)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 120
	bb.Parent = a
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = if killed then "DOWN" else tostring(amount)
	label.TextColor3 = if heavy or killed then COLORS.glow else Color3.fromRGB(245, 240, 232)
	label.TextStrokeColor3 = Color3.fromRGB(20, 4, 8)
	label.TextStrokeTransparency = 0.2
	label.TextScaled = true
	label.Parent = bb
	local scale = Instance.new("UIScale")
	scale.Scale = 1.6
	scale.Parent = label
	tween(scale, 0.14, { Scale = if heavy then 1.15 else 0.9 }, Enum.EasingStyle.Back)
	tween(bb, 0.7, { StudsOffset = Vector3.new(0, 2.2, 0) })
	task.delay(0.45, function()
		tween(label, 0.3, { TextTransparency = 1, TextStrokeTransparency = 1 })
	end)
	Debris:AddItem(a, 0.9)
end

-- slim health bar over a damaged target, visible for a few seconds
local bars: { [Model]: { gui: BillboardGui, fill: Frame, lag: Frame, hideAt: number } } = {}

function Fx.healthBar(model: Model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local head = model:FindFirstChild("Head") :: BasePart?
	if not hum or not head or Players:GetPlayerFromCharacter(model) == Players.LocalPlayer then
		return
	end
	local bar = bars[model]
	if not bar then
		local bb = Instance.new("BillboardGui")
		bb.Name = "CombatHealth"
		bb.Size = UDim2.fromOffset(110, 22)
		bb.StudsOffset = Vector3.new(0, 2.4, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 80
		bb.Adornee = head
		bb.Parent = fxFolder
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Size = UDim2.new(1, 0, 0, 12)
		name.Font = Enum.Font.GothamMedium
		name.TextSize = 11
		name.TextColor3 = Color3.fromRGB(235, 230, 222)
		name.TextStrokeTransparency = 0.4
		name.Text = hum.DisplayName ~= "" and hum.DisplayName or model.Name
		name.Parent = bb
		local back = Instance.new("Frame")
		back.Position = UDim2.fromOffset(0, 14)
		back.Size = UDim2.new(1, 0, 0, 5)
		back.BackgroundColor3 = Color3.fromRGB(16, 12, 14)
		back.BackgroundTransparency = 0.2
		back.BorderSizePixel = 0
		back.Parent = bb
		local lag = Instance.new("Frame")
		lag.Size = UDim2.fromScale(1, 1)
		lag.BackgroundColor3 = COLORS.hot
		lag.BorderSizePixel = 0
		lag.Parent = back
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = COLORS.glow
		fill.BorderSizePixel = 0
		fill.Parent = back
		bar = { gui = bb, fill = fill, lag = lag, hideAt = 0 }
		bars[model] = bar
		model.Destroying:Once(function()
			bb:Destroy()
			bars[model] = nil
		end)
	end
	local b = bar :: any
	local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
	b.fill.Size = UDim2.fromScale(frac, 1)
	task.delay(0.25, function()
		tween(b.lag, 0.35, { Size = UDim2.fromScale(frac, 1) })
	end)
	b.gui.Enabled = true
	b.hideAt = os.clock() + 4
	task.delay(4.05, function()
		if bars[model] == b and os.clock() >= b.hideAt then
			b.gui.Enabled = false
		end
	end)
end

-- --------------------------------------------------------------- camera
local shakeAmp = 0
local shakeDecay = 0
local fovKick = 0

--- intensity 0..1 (1 = the heaviest hit in the game)
function Fx.shake(intensity: number, duration: number)
	if cameraApi and cameraApi.shake then
		cameraApi.shake(intensity * SHAKE_DEGREES, duration) -- foundation shake is in degrees
		return
	end
	shakeAmp = math.max(shakeAmp, intensity)
	shakeDecay = intensity / math.max(duration, 0.05)
end

function Fx.punchFov(delta: number, duration: number)
	if cameraApi and cameraApi.punchFov then
		cameraApi.punchFov(delta, duration)
		return
	end
	fovKick = delta
end

local fovApplied = 0
local function cameraStep(dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if shakeAmp > 0 then
		local t = os.clock() * 38
		local a = shakeAmp * shakeAmp
		local rot = CFrame.Angles(math.noise(t, 0.3) * 0.05 * a, math.noise(0.7, t) * 0.05 * a, math.noise(t, t) * 0.03 * a)
		cam.CFrame = cam.CFrame * rot
		shakeAmp = math.max(0, shakeAmp - shakeDecay * dt)
	end
	-- fov kick: add, then remove what we added last frame
	cam.FieldOfView -= fovApplied
	fovApplied = fovKick
	cam.FieldOfView += fovApplied
	fovKick = fovKick * math.exp(-dt * 12)
	if math.abs(fovKick) < 0.01 then
		fovKick = 0
	end
end

-- --------------------------------------------------------------- init
function Fx.init(folder: Folder, camera: any)
	fxFolder = folder
	cameraApi = camera
	soundGroup = SoundService:FindFirstChild("Combat") :: SoundGroup?
		or (function()
			local g = Instance.new("SoundGroup")
			g.Name = "Combat"
			g.Volume = 0.9
			g.Parent = SoundService
			return g
		end)()
	buildEmitters()
	TexGen.warm()
	RunService:BindToRenderStep("HollowCombatCamera", Enum.RenderPriority.Camera.Value + 1, cameraStep)
	-- after the tendrils have moved this frame, so swooshes sample the fresh hook position
	RunService:BindToRenderStep("HollowCombatFx", Enum.RenderPriority.Last.Value + 5, function()
		stepAnims()
		stepSwooshes()
	end)

	-- preload all combat audio so the first hit is not silent
	local ContentProvider = game:GetService("ContentProvider")
	task.spawn(function()
		local list: { Instance } = {}
		local slash = Instance.new("ImageLabel")
		slash.Image = SLASH_SPRITE
		table.insert(list, slash)
		for _, def in MarrowLash.Sounds do
			for _, id in def.ids do
				local s = Instance.new("Sound")
				s.SoundId = id
				table.insert(list, s)
			end
		end
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end)
end

return Fx
