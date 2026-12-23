--!strict
-- The Butcher: Hollow's first antagonist (original character).
-- A hulking ghoul who wears the dial of an old meat scale as his face: cracked glass, a needle
-- pinned past the last mark, one red eye behind it. His predatory organ grows from the right
-- forearm as a cleaver of dark bone. He "weighs" his prey and lets the light ones go, so the
-- player survives their first meeting either way (escape, or be judged too light).
--
-- Chase AI in the style of Dead by Daylight: a little faster than you, so you escape with loops,
-- dropped barriers (stun him / make him break them), vaults he takes slowly, hiding spots he only
-- finds if he saw you get in, and line-of-sight breaks that make him lose you.
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Hunt"):WaitForChild("HuntConfig"))
local B = Config.Butcher

-- The player's jog and sprint, read live from ReplicatedStorage.Hollow.Config.Movement, so the
-- chase stays fair whenever movement is retuned. nil if that config is missing.
local function playerSpeeds(): (number?, number?)
	local ok, jog, sprint = pcall(function()
		local m = ReplicatedStorage:WaitForChild("Hollow"):FindFirstChild("Config")
		local mv = m and (require(m :: ModuleScript) :: any).Movement
		return mv and mv.WalkSpeed, mv and mv.SprintSpeed
	end)
	if ok and type(jog) == "number" and type(sprint) == "number" then
		return jog, sprint
	end
	return nil, nil
end

local Butcher = {}
Butcher.__index = Butcher

-- Model --------------------------------------------------------------------------------------
local SKIN = Color3.fromRGB(148, 140, 134)
local RUBBER = Color3.fromRGB(34, 32, 32)
local BONE = Color3.fromRGB(70, 12, 18)

local function weldPart(host: BasePart, name: string, size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = size.Magnitude > 1
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local w = Instance.new("WeldConstraint")
	w.Part0 = host
	w.Part1 = p
	w.Parent = p
	p.Parent = host
	return p
end

local function dialFace(face: Part)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Right
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 160
	g.LightInfluence = 1
	local disc = Instance.new("Frame")
	disc.Size = UDim2.fromScale(1, 1)
	disc.BackgroundColor3 = Color3.fromRGB(226, 216, 190)
	disc.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = disc
	disc.Parent = g
	-- tick numbers 0..90 round the upper 270 degrees, red danger band past 80
	for k = 0, 9 do
		local a = math.rad(-135 + k * 30)
		local t = Instance.new("TextLabel")
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = UDim2.fromScale(0.5 + math.sin(a) * 0.36, 0.5 - math.cos(a) * 0.36)
		t.Size = UDim2.fromScale(0.14, 0.1)
		t.BackgroundTransparency = 1
		t.Text = tostring(k * 10)
		t.TextScaled = true
		t.Font = Enum.Font.Antique
		t.TextColor3 = k >= 8 and Color3.fromRGB(170, 20, 20) or Color3.fromRGB(40, 34, 30)
		t.Parent = disc
	end
	local unit = Instance.new("TextLabel")
	unit.AnchorPoint = Vector2.new(0.5, 0.5)
	unit.Position = UDim2.fromScale(0.5, 0.7)
	unit.Size = UDim2.fromScale(0.36, 0.11)
	unit.BackgroundTransparency = 1
	unit.Text = "精肉  kg"
	unit.TextScaled = true
	unit.Font = Enum.Font.Antique
	unit.TextColor3 = Color3.fromRGB(60, 50, 44)
	unit.Parent = disc
	-- old blood and rust round the rim
	local grime = Instance.new("UIGradient")
	grime.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.75, Color3.fromRGB(220, 200, 180)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 60, 50)),
	})
	grime.Rotation = 120
	grime.Parent = disc
	g.Parent = face
end

local template: Model? = nil

local function buildTemplate(): Model
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = SKIN
	desc.TorsoColor = Color3.fromRGB(52, 48, 46)
	desc.LeftArmColor = SKIN
	desc.RightArmColor = SKIN
	desc.LeftLegColor = Color3.fromRGB(40, 38, 40)
	desc.RightLegColor = Color3.fromRGB(40, 38, 40)
	desc.BodyTypeScale = 0
	desc.ProportionScale = 0
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = "TheButcher"
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.NameDisplayDistance = 0
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.BreakJointsOnDeath = false
	hum.RequiresNeck = false
	-- he cannot be hurt in the prologue: CombatService skips any model holding a ForceField
	hum.MaxHealth = 1e6
	hum.Health = 1e6
	local ff = Instance.new("ForceField")
	ff.Visible = false
	ff.Parent = model
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end

	local function bp(n: string): BasePart
		return model:FindFirstChild(n) :: BasePart
	end
	-- gloves and boots
	for _, n in ipairs({ "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand" }) do
		bp(n).Color = Color3.fromRGB(22, 22, 24)
		bp(n).Material = Enum.Material.SmoothPlastic
	end
	for _, n in ipairs({ "LeftFoot", "RightFoot", "LeftLowerLeg", "RightLowerLeg" }) do
		bp(n).Color = Color3.fromRGB(26, 24, 22)
	end

	local head, ut, lt = bp("Head"), bp("UpperTorso"), bp("LowerTorso")
	local hs = head.Size

	-- the scale dial he wears as a face
	local front = head.CFrame * CFrame.new(0, 0.02, -hs.Z / 2 - 0.12) * CFrame.Angles(0, math.rad(90), 0)
	weldPart(head, "DialRim", Vector3.new(0.3, 1.62, 1.62), front, Color3.fromRGB(96, 98, 100), Enum.Material.Metal, Enum.PartType.Cylinder)
	local face = weldPart(head, "DialFace", Vector3.new(0.04, 1.36, 1.36), front * CFrame.new(0.16, 0, 0), Color3.fromRGB(226, 216, 190), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	dialFace(face)
	-- needle pinned past the last mark
	local needleCF = front * CFrame.new(0.19, 0, 0) * CFrame.Angles(math.rad(-160), 0, 0) * CFrame.new(0, 0.3, 0)
	weldPart(head, "Needle", Vector3.new(0.03, 0.62, 0.05), needleCF, Color3.fromRGB(150, 16, 16), Enum.Material.Metal)
	weldPart(head, "NeedleHub", Vector3.new(0.06, 0.14, 0.14), front * CFrame.new(0.2, 0, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Metal, Enum.PartType.Cylinder)
	local glass = weldPart(head, "DialGlass", Vector3.new(0.02, 1.38, 1.38), front * CFrame.new(0.24, 0, 0), Color3.fromRGB(200, 220, 230), Enum.Material.Glass, Enum.PartType.Cylinder)
	glass.Transparency = 0.75
	for k, a in ipairs({ 32, -58, 104 }) do
		weldPart(head, "Crack", Vector3.new(0.02, 0.03, 0.5 + k * 0.12), front * CFrame.new(0.26, 0.18 - k * 0.12, -0.15 + k * 0.08) * CFrame.Angles(math.rad(a), 0, 0), Color3.fromRGB(20, 20, 20))
	end
	-- the eye behind the glass (red sclera, like the ghouls of the setting)
	local eye = weldPart(head, "Eye", Vector3.new(0.2, 0.2, 0.2), front * CFrame.new(0.21, 0.2, 0.3), Color3.fromRGB(255, 30, 30), Enum.Material.Neon, Enum.PartType.Ball)
	local eyeLight = Instance.new("PointLight")
	eyeLight.Color = Color3.fromRGB(255, 40, 30)
	eyeLight.Range = 5
	eyeLight.Brightness = 2
	eyeLight.Parent = eye
	-- leather straps holding it on
	for k = -1, 1, 2 do
		weldPart(head, "Strap", Vector3.new(hs.X + 0.12, 0.16, hs.Z + 0.12), head.CFrame * CFrame.new(0, k * 0.28, 0.04), Color3.fromRGB(58, 40, 30), Enum.Material.Leather)
	end

	-- hunched mass across the shoulders and heavy arms
	weldPart(ut, "Hunch", Vector3.new(2.3, 1.5, 1.4), ut.CFrame * CFrame.new(0, 0.45, 0.3), Color3.fromRGB(52, 48, 46), Enum.Material.Fabric, Enum.PartType.Ball)
	for _, n in ipairs({ "LeftUpperArm", "RightUpperArm" }) do
		local a = bp(n)
		weldPart(a, "Muscle", a.Size * Vector3.new(1.3, 0.95, 1.3), a.CFrame, SKIN, Enum.Material.SmoothPlastic)
	end
	-- rubber apron, stained
	local us, ls = ut.Size, lt.Size
	weldPart(ut, "Apron", Vector3.new(us.X * 0.92, 1.7, 0.12), ut.CFrame * CFrame.new(0, -0.15, -us.Z / 2 - 0.06), RUBBER, Enum.Material.Rubber)
	weldPart(lt, "ApronSkirt", Vector3.new(ls.X * 1.05, 2.1, 0.12), lt.CFrame * CFrame.new(0, -0.9, -ls.Z / 2 - 0.08), RUBBER, Enum.Material.Rubber)
	weldPart(ut, "ApronNeck", Vector3.new(0.14, 0.9, us.Z + 0.2), ut.CFrame * CFrame.new(-0.5, 0.75, 0) * CFrame.Angles(0, 0, math.rad(-20)), RUBBER, Enum.Material.Rubber)
	weldPart(ut, "ApronNeck", Vector3.new(0.14, 0.9, us.Z + 0.2), ut.CFrame * CFrame.new(0.5, 0.75, 0) * CFrame.Angles(0, 0, math.rad(20)), RUBBER, Enum.Material.Rubber)
	for k, off in ipairs({ Vector3.new(-0.3, -0.4, 0), Vector3.new(0.35, 0.2, 0), Vector3.new(0.1, -1.2, 0) }) do
		local host = k < 3 and ut or lt
		local base = k < 3 and ut.CFrame * CFrame.new(0, -0.15, -us.Z / 2 - 0.13) or lt.CFrame * CFrame.new(0, -0.9, -ls.Z / 2 - 0.15)
		weldPart(host, "Stain", Vector3.new(0.5 + k * 0.15, 0.4 + k * 0.1, 0.02), base * CFrame.new(off), Color3.fromRGB(70, 18, 14), Enum.Material.SmoothPlastic)
	end
	-- belt with meat hooks
	weldPart(lt, "Belt", Vector3.new(ls.X + 0.15, 0.24, ls.Z + 0.15), lt.CFrame * CFrame.new(0, 0.05, 0), Color3.fromRGB(50, 36, 26), Enum.Material.Leather)
	for k = 0, 2 do
		local base = lt.CFrame * CFrame.new(ls.X / 2 + 0.05, -0.1 - k * 0.05, -0.3 + k * 0.3)
		weldPart(lt, "Hook", Vector3.new(0.05, 0.7, 0.05), base * CFrame.new(0, -0.35, 0), Color3.fromRGB(120, 116, 110), Enum.Material.Metal)
		weldPart(lt, "Hook", Vector3.new(0.05, 0.05, 0.25), base * CFrame.new(0, -0.7, 0.1), Color3.fromRGB(120, 116, 110), Enum.Material.Metal)
		weldPart(lt, "Hook", Vector3.new(0.05, 0.2, 0.05), base * CFrame.new(0, -0.62, 0.22), Color3.fromRGB(120, 116, 110), Enum.Material.Metal)
	end

	-- predatory organ: a cleaver of dark bone grown out of the right forearm
	local rla, rh = bp("RightLowerArm"), bp("RightHand")
	weldPart(rla, "Growth", rla.Size * Vector3.new(1.35, 1.05, 1.35), rla.CFrame, BONE, Enum.Material.SmoothPlastic)
	local bladeCF = rh.CFrame * CFrame.new(0.25, -2.0, -0.35)
	weldPart(rh, "Blade", Vector3.new(0.16, 3.6, 1.7), bladeCF, BONE, Enum.Material.SmoothPlastic)
	local tip = Instance.new("WedgePart")
	tip.Name = "BladeTip"
	tip.Size = Vector3.new(0.16, 0.9, 1.7)
	tip.CFrame = bladeCF * CFrame.new(0, -2.25, 0) * CFrame.Angles(math.rad(180), 0, 0)
	tip.Color = BONE
	tip.Material = Enum.Material.SmoothPlastic
	tip.Anchored = false
	tip.CanCollide = false
	tip.CanQuery = false
	tip.CanTouch = false
	tip.Massless = true
	local tw = Instance.new("WeldConstraint")
	tw.Part0 = rh
	tw.Part1 = tip
	tw.Parent = tip
	tip.Parent = rh
	weldPart(rh, "Edge", Vector3.new(0.06, 3.9, 0.08), bladeCF * CFrame.new(0, -0.25, -0.86), Color3.fromRGB(255, 52, 40), Enum.Material.Neon)
	for k = -1, 1, 2 do
		weldPart(rh, "Vein", Vector3.new(0.18, 3.0, 0.07), bladeCF * CFrame.new(0, 0.1, k * 0.35) * CFrame.Angles(math.rad(k * 6), 0, 0), Color3.fromRGB(150, 24, 30), Enum.Material.SmoothPlastic)
	end

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanTouch = false
			if d.Parent == model then
				d.CanQuery = false
			end
		end
	end
	model:ScaleTo(B.Scale)
	return model
end

function Butcher.build(): Model
	if not template then
		template = buildTemplate()
		;(template :: Model).Parent = nil
	end
	return (template :: Model):Clone()
end

-- AI -----------------------------------------------------------------------------------------
export type Ctx = {
	player: Player,
	ground: any,
	onHit: (hits: number) -> (),
	onCaught: (pulledFromHide: boolean) -> (),
	onLost: () -> (),
	onEvent: (kind: string, data: any?) -> (),
}

local function anim(animator: Animator, id: string, priority: Enum.AnimationPriority, looped: boolean): AnimationTrack
	local a = Instance.new("Animation")
	a.AnimationId = id
	local t = animator:LoadAnimation(a)
	t.Priority = priority
	t.Looped = looped
	return t
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Butcher.new(ctx: Ctx, cf: CFrame, parent: Instance)
	local self = setmetatable({}, Butcher)
	self.ctx = ctx
	self.model = Butcher.build()
	self.hum = self.model:FindFirstChildOfClass("Humanoid") :: Humanoid
	self.root = self.model:FindFirstChild("HumanoidRootPart") :: BasePart
	self.head = self.model:FindFirstChild("Head") :: BasePart
	self.model:PivotTo(cf)
	self.model.Parent = parent
	self.root:SetNetworkOwner(nil)
	self.hum.WalkSpeed = B.WalkSpeed
	self.hum.AutoRotate = true
	self.state = "Idle"
	self.hits = 0
	self.alive = true
	self.lastSeen = nil :: Vector3?
	self.lastSeenAt = 0
	local _, sprint0 = playerSpeeds()
	self.topSpeed = sprint0 and sprint0 * Config.Player.ChaseSpeedMult or 18 -- assume a full sprint until seen otherwise
	self.nextSwing = 0
	self.path = nil :: { PathWaypoint }?
	self.pathGoal = nil :: Vector3?
	self.pathAt = 0
	self.wp = 1
	self.stepDist = 0
	self.lastPos = self.root.Position

	local animator = self.hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", self.hum)
	self.tracks = {
		idle = anim(animator, Config.Anims.Idle, Enum.AnimationPriority.Idle, true),
		walk = anim(animator, Config.Anims.Walk, Enum.AnimationPriority.Movement, true),
		run = anim(animator, Config.Anims.Run, Enum.AnimationPriority.Movement, true),
		slash = anim(animator, Config.Anims.Slash, Enum.AnimationPriority.Action, false),
	}
	self.tracks.idle:Play()
	self.current = "idle"

	-- heavy footsteps, positional
	local fs = Instance.new("Sound")
	fs.Name = "Footstep"
	fs.SoundId = Config.Sounds.BarrierDrop
	fs.Volume = 0.5
	fs.PlaybackSpeed = 0.55
	fs.RollOffMaxDistance = 90
	fs.RollOffMinDistance = 8
	fs.Parent = self.root
	self.footstep = fs
	local growl = Instance.new("Sound")
	growl.Name = "Growl"
	growl.SoundId = Config.Sounds.Growl
	growl.Volume = 1.2
	growl.PlaybackSpeed = 0.8
	growl.RollOffMaxDistance = 160
	growl.Parent = self.root
	self.growl = growl
	local swing = Instance.new("Sound")
	swing.Name = "Swing"
	swing.SoundId = Config.Sounds.Hit
	swing.Volume = 1
	swing.Parent = self.root
	self.swingSound = swing

	self.model:SetAttribute("HuntButcherFor", ctx.player.UserId)
	task.spawn(function()
		self:_loop()
	end)
	return self
end

function Butcher:_setAnim(name: string, speed: number?)
	if self.current ~= name then
		local cur = self.tracks[self.current]
		if cur then
			cur:Stop(0.2)
		end
		self.tracks[name]:Play(0.2)
		self.current = name
	end
	if speed then
		self.tracks[name]:AdjustSpeed(speed)
	end
end

function Butcher:_target(): (Model?, BasePart?)
	local char = self.ctx.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then
		return nil, nil
	end
	return char, hrp
end

function Butcher:_clear(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local hit = workspace:Raycast(from, to - from, params)
	return hit == nil
end

-- can he see the player? (eye ray to head)
function Butcher:_canSee(char: Model, hrp: BasePart): boolean
	if self.ctx.player:GetAttribute("HuntHidden") then
		return false
	end
	local d = (hrp.Position - self.root.Position).Magnitude
	if d > B.SightRange then
		return false
	end
	local head = char:FindFirstChild("Head") :: BasePart?
	local to = head and head.Position or hrp.Position
	return self:_clear(self.head.Position, to, { self.model, char })
end

-- can he walk straight there? (knee-height ray, so low walls force a path)
function Butcher:_walkable(char: Model, hrp: BasePart): boolean
	local from = self.root.Position - Vector3.new(0, self.root.Size.Y * 0.5, 0)
	local to = hrp.Position - Vector3.new(0, 1.2, 0)
	if not self:_clear(from, Vector3.new(to.X, from.Y, to.Z), { self.model, char }) then
		return false
	end
	-- and does the ground continue (no drop off a deck)
	return math.abs(hrp.Position.Y - self.root.Position.Y) < 6
end

function Butcher:_followPath(goal: Vector3)
	local now = os.clock()
	local needNew = (not self.path)
		or (not self.pathGoal)
		or ((self.pathGoal :: Vector3) - goal).Magnitude > 4
		or now - self.pathAt > 2.5
	if needNew and now - self.pathAt > B.RepathInterval then
		self.pathAt = now
		local path = PathfindingService:CreatePath({
			AgentRadius = 2.2,
			AgentHeight = 8,
			AgentCanJump = false,
			AgentCanClimb = false,
			WaypointSpacing = 4,
			Costs = { HuntBarrier = 2, HuntVault = 6 },
		})
		local ok = pcall(function()
			path:ComputeAsync(self.root.Position, goal)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			self.path = path:GetWaypoints()
			self.pathGoal = goal
			self.wp = math.min(2, #(self.path :: { PathWaypoint }))
		else
			self.path = nil
			self.hum:MoveTo(goal)
			return
		end
	end
	local wps = self.path
	if not wps then
		self.hum:MoveTo(goal)
		return
	end
	local wp = wps[self.wp]
	while wp and (flat(wp.Position) - flat(self.root.Position)).Magnitude < 3 do
		self.wp += 1
		wp = wps[self.wp]
	end
	if wp then
		self.hum:MoveTo(wp.Position)
		self.nextWp = wp.Position
	else
		self.hum:MoveTo(goal)
		self.nextWp = goal
	end
end

function Butcher:_chaseSpeed(hrp: BasePart): number
	local v = flat(hrp.AssemblyLinearVelocity).Magnitude
	local bursting = (self.ctx.player:GetAttribute("HuntBurstUntil") or 0) > workspace:GetServerTimeNow()
	if not bursting and v < 45 then
		self.topSpeed = math.max(self.topSpeed * 0.997, v)
	end
	local jog, sprint = playerSpeeds()
	if jog and sprint then
		-- faster than your (adrenaline) jog, slower than your (adrenaline) sprint
		local mult = Config.Player.ChaseSpeedMult
		local hi = sprint * mult * B.ChaseSprintRatio
		local lo = math.min(jog * mult * B.ChaseJogRatio, hi)
		return math.clamp(self.topSpeed * B.ChaseSprintRatio, lo, hi)
	end
	return math.clamp(self.topSpeed * B.ChaseSpeedRatio, B.ChaseSpeedMin, B.ChaseSpeedMax)
end

-- obstacles: dropped barriers he must break, walls he must vault
function Butcher:_obstacles(goal: Vector3): boolean
	local ground = self.ctx.ground
	local pos = self.root.Position
	local ahead = self.nextWp or goal
	local dir = flat(ahead - pos)
	if dir.Magnitude < 0.1 then
		return false
	end
	dir = dir.Unit
	local b = ground:barrierAhead(pos, dir, 6)
	if b then
		self:_break(b)
		return true
	end
	local v = ground:vaultAhead(pos, ahead, 4.5)
	if v then
		self:_vault(v, ahead)
		return true
	end
	return false
end

function Butcher:_break(b: any)
	self.state = "Breaking"
	self.hum:MoveTo(self.root.Position)
	self:_setAnim("idle")
	self.tracks.slash:Play(0.1, 1, 0.7)
	self.ctx.ground:breakBarrier(b, B.BreakTime)
	task.wait(B.BreakTime)
	self.path = nil
	if self.alive and self.state == "Breaking" then
		self.state = "Chase"
	end
end

function Butcher:_vault(v: any, ahead: Vector3)
	self.state = "Vaulting"
	local from = self.root.CFrame
	local land = self.ctx.ground:vaultLanding(v, from.Position)
	self.root.Anchored = true
	self:_setAnim("idle")
	local mid = from.Position:Lerp(land, 0.5) + Vector3.new(0, 3, 0)
	local look = flat(land - from.Position)
	local rot = CFrame.lookAt(Vector3.zero, look.Magnitude > 0.1 and look or from.LookVector)
	local t1 = TweenService:Create(self.root, TweenInfo.new(B.VaultTime * 0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { CFrame = CFrame.new(mid) * rot.Rotation })
	t1:Play()
	t1.Completed:Wait()
	local t2 = TweenService:Create(self.root, TweenInfo.new(B.VaultTime * 0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { CFrame = CFrame.new(land + Vector3.new(0, from.Position.Y - v.groundY, 0)) * rot.Rotation })
	t2:Play()
	t2.Completed:Wait()
	self.root.Anchored = false
	self.path = nil
	if self.alive and self.state == "Vaulting" then
		self.state = "Chase"
	end
end

function Butcher:stun(t: number?)
	if not self.alive or self.state == "Caught" or self.state == "Leaving" then
		return
	end
	self.state = "Stunned"
	self.hum:MoveTo(self.root.Position)
	self:_setAnim("idle")
	self.growl:Play()
	self.ctx.onEvent("ButcherStunned")
	task.delay(t or B.StunTime, function()
		if self.alive and self.state == "Stunned" then
			self.state = "Chase"
			self.path = nil
		end
	end)
end

function Butcher:_swing(char: Model, hrp: BasePart)
	self.nextSwing = os.clock() + 1.2
	self.tracks.slash:Play(0.05, 1, 1.4)
	self.swingSound.PlaybackSpeed = 1.5
	self.swingSound:Play()
	task.wait(B.WindUp)
	if not self.alive or self.state ~= "Chase" then
		return
	end
	local d = (flat(hrp.Position) - flat(self.root.Position)).Magnitude
	local iframe = (char:GetAttribute("IFrameUntil") or 0) > workspace:GetServerTimeNow()
	if d <= B.HitRange + 1.2 and not iframe and not self.ctx.player:GetAttribute("HuntHidden") then
		self.hits += 1
		self.swingSound.PlaybackSpeed = 0.8
		self.swingSound:Play()
		if self.hits >= B.HitsToCatch then
			self.state = "Caught"
			self.hum:MoveTo(self.root.Position)
			self.ctx.onCaught(false)
			return
		end
		self.ctx.onHit(self.hits)
		-- wipe the blade: gives the player distance (DbD's post-hit cooldown)
		self.state = "Wipe"
		self.hum:MoveTo(self.root.Position)
		self:_setAnim("idle")
		task.delay(B.WipeTime, function()
			if self.alive and self.state == "Wipe" then
				self.state = "Chase"
				self.path = nil
			end
		end)
	else
		self.ctx.onEvent("ButcherMissed")
	end
end

-- scripted moves for reveals
function Butcher:walkTo(pos: Vector3, speed: number?)
	self.hum.WalkSpeed = speed or B.WalkSpeed
	self.hum:MoveTo(pos)
end

function Butcher:face(pos: Vector3)
	local p = self.root.Position
	self.root.CFrame = CFrame.lookAt(p, Vector3.new(pos.X, p.Y, pos.Z))
end

function Butcher:roar()
	self.growl:Play()
end

function Butcher:startChase()
	self.state = "Chase"
	self.lastSeenAt = os.clock()
end

function Butcher:leave(point: Vector3?)
	if not self.alive then
		return
	end
	self.state = "Leaving"
	self.hum.WalkSpeed = B.WalkSpeed
	local goal = point or (self.root.Position + self.root.CFrame.LookVector * -30)
	task.spawn(function()
		local t0 = os.clock()
		while self.alive and os.clock() - t0 < 8 and (flat(goal) - flat(self.root.Position)).Magnitude > 4 do
			self:_followPath(goal)
			task.wait(0.25)
		end
		self:fadeOut()
	end)
end

function Butcher:fadeOut()
	if not self.alive then
		return
	end
	self.alive = false
	for _, d in ipairs(self.model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			TweenService:Create(d, TweenInfo.new(1.2), { Transparency = 1 }):Play()
		elseif d:IsA("Decal") then
			TweenService:Create(d, TweenInfo.new(1.2), { Transparency = 1 }):Play()
		elseif d:IsA("SurfaceGui") then
			d.Enabled = false
		elseif d:IsA("Light") then
			d.Enabled = false
		end
	end
	task.delay(1.4, function()
		self.model:Destroy()
	end)
end

function Butcher:destroy()
	self.alive = false
	if self.model then
		self.model:Destroy()
	end
end

function Butcher:_animate(dt: number)
	local v = flat(self.root.AssemblyLinearVelocity).Magnitude
	if self.root.Anchored then
		return
	end
	if v > 13 then
		self:_setAnim("run", v / 18)
	elseif v > 1 then
		self:_setAnim("walk", v / 10)
	else
		self:_setAnim("idle")
	end
	-- heavy footsteps
	local p = self.root.Position
	self.stepDist += (flat(p) - flat(self.lastPos)).Magnitude
	self.lastPos = p
	local stride = v > 13 and 7 or 5
	if self.stepDist > stride then
		self.stepDist = 0
		self.footstep.PlaybackSpeed = 0.5 + math.random() * 0.12
		self.footstep:Play()
	end
end

function Butcher:_loop()
	local last = os.clock()
	while self.alive do
		local now = os.clock()
		local dt = now - last
		last = now
		local ok, err = pcall(function()
			self:_step(now)
			self:_animate(dt)
		end)
		if not ok then
			warn("[Hunt] Butcher step: " .. tostring(err))
		end
		task.wait(B.Tick)
	end
end

function Butcher:_step(now: number)
	local st = self.state
	if st ~= "Chase" and st ~= "Search" then
		return
	end
	local char, hrp = self:_target()
	if not char or not hrp then
		return
	end
	local seen = self:_canSee(char, hrp)
	if seen then
		self.lastSeen = hrp.Position
		self.lastSeenAt = now
		if st == "Search" then
			self.state = "Chase"
			st = "Chase"
			self.growl:Play()
			self.ctx.onEvent("ButcherFound")
		end
	end

	-- hidden: he only knows where you are if he saw you get in
	local hide = self.ctx.ground:hideOf(self.ctx.player)
	if hide and hide.seenEnter then
		local d = (flat(hide.outside) - flat(self.root.Position)).Magnitude
		self.hum.WalkSpeed = self:_chaseSpeed(hrp) * 0.8
		if d < 4 then
			self.state = "Caught"
			self.hum:MoveTo(self.root.Position)
			self:face(hide.inside)
			self.ctx.onCaught(true)
			return
		end
		self:_followPath(hide.outside)
		return
	end

	if st == "Chase" then
		self.hum.WalkSpeed = self:_chaseSpeed(hrp)
		local dist = (flat(hrp.Position) - flat(self.root.Position)).Magnitude
		if seen and self:_walkable(char, hrp) then
			self.path = nil
			self.nextWp = hrp.Position
			self.hum:MoveTo(hrp.Position + flat(hrp.AssemblyLinearVelocity) * 0.25)
			if dist < B.LungeRange and now >= self.nextSwing then
				self.hum.WalkSpeed *= B.LungeBoost
				if dist < B.HitRange then
					task.spawn(function()
						self:_swing(char, hrp)
					end)
				end
			end
		elseif self.lastSeen then
			self:_followPath(self.lastSeen :: Vector3)
			if not seen and (flat(self.lastSeen :: Vector3) - flat(self.root.Position)).Magnitude < 4 then
				-- reached the last place he saw you: start sniffing around
				self.state = "Search"
				self.searchStart = now
				self.searchGoal = nil
				self.ctx.onEvent("ButcherSearching")
			end
		end
		if not seen and now - self.lastSeenAt > B.LoseAfter then
			self.state = "Search"
			self.searchStart = now
			self.ctx.onEvent("ButcherSearching")
		end
		if self.state == "Chase" then
			self:_obstacles(hrp.Position)
		end
	elseif st == "Search" then
		self.hum.WalkSpeed = B.WalkSpeed * 1.2
		if now - (self.searchStart or now) > B.SearchTime then
			self.state = "Leaving"
			self.ctx.onLost()
			return
		end
		if not self.searchGoal or (flat(self.searchGoal) - flat(self.root.Position)).Magnitude < 4 then
			local base = self.lastSeen or self.root.Position
			local a = math.random() * math.pi * 2
			self.searchGoal = self.ctx.ground:clampToGround(base + Vector3.new(math.cos(a), 0, math.sin(a)) * math.random(6, 14))
		end
		self:_followPath(self.searchGoal)
		self:_obstacles(self.searchGoal)
	end
end

return Butcher
