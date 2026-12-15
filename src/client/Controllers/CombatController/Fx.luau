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

local Fx = {}

local COLORS = MarrowLash.Colors
local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local SHAKE_DEGREES = 4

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

--- Contact flash + cut streak + sparks. dir = attack direction (world, flat).
function Fx.impact(pos: Vector3, dir: Vector3, heavy: boolean)
	local core = flashPart(Enum.PartType.Ball, COLORS.hot, CFrame.new(pos), Vector3.one * 0.6)
	tween(core, 0.12, { Size = Vector3.one * (if heavy then 4.2 else 2.6), Transparency = 1 })
	Debris:AddItem(core, 0.15)

	-- the cut: a thin neon streak across the body, perpendicular to the swing
	local side = dir:Cross(Vector3.new(0, 1, 0))
	if side.Magnitude < 1e-3 then
		side = Vector3.new(1, 0, 0)
	end
	local tilt = (math.random() - 0.5) * 1.6
	local streakCF = CFrame.lookAt(pos, pos + side.Unit) * CFrame.Angles(0, 0, tilt)
	local streak = flashPart(Enum.PartType.Block, COLORS.glow, streakCF, Vector3.new(0.12, 0.12, 0.5))
	tween(streak, 0.1, { Size = Vector3.new(0.18, 0.06, if heavy then 9 else 6.5) })
	task.delay(0.08, function()
		tween(streak, 0.14, { Transparency = 1, Size = Vector3.new(0.02, 0.02, if heavy then 10 else 7) })
	end)
	Debris:AddItem(streak, 0.3)

	emitAt("Sparks", pos, if heavy then 26 else 14, dir)
	emitAt("Ichor", pos, if heavy then 12 else 6, dir + Vector3.new(0, 0.6, 0))

	local light = Instance.new("PointLight")
	light.Color = COLORS.glow
	light.Range = if heavy then 18 else 11
	light.Brightness = 3
	light.Shadows = false
	light.Parent = core
	tween(light, 0.12, { Brightness = 0 })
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
	RunService:BindToRenderStep("HollowCombatCamera", Enum.RenderPriority.Camera.Value + 1, cameraStep)

	-- preload all combat audio so the first hit is not silent
	local ContentProvider = game:GetService("ContentProvider")
	task.spawn(function()
		local list = {}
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
