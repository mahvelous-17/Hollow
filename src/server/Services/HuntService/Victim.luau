--!strict
-- Mabuchi: a salaryman who missed the last train, sitting on a beer crate in the shrine alley.
-- The player's first prey. Spare him and he walks home; feed and he stays in the alley.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Hunt"):WaitForChild("HuntConfig"))

local Victim = {}
Victim.__index = Victim

local function weld(host: BasePart, name: string, size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	local w = Instance.new("WeldConstraint")
	w.Part0 = host
	w.Part1 = p
	w.Parent = p
	p.Parent = host
	return p
end

local template: Model? = nil
local function buildTemplate(): Model
	local d = Instance.new("HumanoidDescription")
	local skin = Color3.fromRGB(214, 176, 146)
	d.HeadColor = skin
	d.TorsoColor = Color3.fromRGB(232, 232, 228) -- white shirt
	d.LeftArmColor = Color3.fromRGB(232, 232, 228)
	d.RightArmColor = Color3.fromRGB(232, 232, 228)
	d.LeftLegColor = Color3.fromRGB(46, 48, 56) -- suit trousers
	d.RightLegColor = Color3.fromRGB(46, 48, 56)
	d.BodyTypeScale = 0
	d.ProportionScale = 0
	d.WidthScale = 1
	local m = Players:CreateHumanoidModelFromDescription(d, Enum.HumanoidRigType.R15)
	m.Name = Config.Victim.Name
	local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	local animate = m:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local function bp(n: string): BasePart
		return m:FindFirstChild(n) :: BasePart
	end
	for _, n in ipairs({ "LeftHand", "RightHand" }) do
		bp(n).Color = skin
	end
	for _, n in ipairs({ "LeftFoot", "RightFoot" }) do
		bp(n).Color = Color3.fromRGB(30, 24, 20)
	end
	local head, ut = bp("Head"), bp("UpperTorso")
	local hs, us = head.Size, ut.Size
	-- greying hair, glasses
	weld(head, "Hair", Vector3.new(hs.X + 0.06, 0.3, hs.Z + 0.06), head.CFrame * CFrame.new(0, hs.Y / 2 - 0.08, 0.04), Color3.fromRGB(70, 68, 66), Enum.Material.Fabric)
	weld(head, "HairBack", Vector3.new(hs.X + 0.06, 0.6, 0.2), head.CFrame * CFrame.new(0, 0.15, hs.Z / 2), Color3.fromRGB(70, 68, 66), Enum.Material.Fabric)
	for k = -1, 1, 2 do
		weld(head, "Lens", Vector3.new(0.32, 0.22, 0.04), head.CFrame * CFrame.new(k * 0.22, 0.12, -hs.Z / 2 - 0.02), Color3.fromRGB(30, 30, 30), Enum.Material.Glass).Transparency = 0.4
	end
	weld(head, "Bridge", Vector3.new(0.14, 0.04, 0.04), head.CFrame * CFrame.new(0, 0.14, -hs.Z / 2 - 0.02), Color3.fromRGB(30, 30, 30), Enum.Material.Metal)
	-- loosened red tie, open jacket draped over the shoulder
	weld(ut, "Tie", Vector3.new(0.26, 1.1, 0.06), ut.CFrame * CFrame.new(0.08, -0.05, -us.Z / 2 - 0.03) * CFrame.Angles(0, 0, math.rad(-8)), Color3.fromRGB(150, 28, 34), Enum.Material.Fabric)
	weld(ut, "Jacket", Vector3.new(0.9, 1.5, us.Z + 0.12), ut.CFrame * CFrame.new(-0.6, 0, 0.05), Color3.fromRGB(46, 48, 56), Enum.Material.Fabric)
	-- a konbini bag with skewers in it
	local rh = bp("RightHand")
	local bag = weld(rh, "Bag", Vector3.new(0.6, 0.7, 0.4), rh.CFrame * CFrame.new(0, -0.6, 0), Color3.fromRGB(245, 245, 240), Enum.Material.Plastic)
	bag.Transparency = 0.15
	m:ScaleTo(1.0)
	for _, x in ipairs(m:GetDescendants()) do
		if x:IsA("BasePart") then
			x.CanTouch = false
		end
	end
	return m
end

function Victim.spawn(seat: BasePart, parent: Instance, session: any)
	local self = setmetatable({}, Victim)
	if not template then
		template = buildTemplate()
	end
	self.session = session
	self.model = (template :: Model):Clone()
	self.hum = self.model:FindFirstChildOfClass("Humanoid") :: Humanoid
	self.root = self.model:FindFirstChild("HumanoidRootPart") :: BasePart
	self.model:PivotTo(seat.CFrame + Vector3.new(0, 3, 0))
	self.model.Parent = parent
	self.root:SetNetworkOwner(nil)
	self.alive = true

	local animator = self.hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", self.hum)
	local function load(id: string, looped: boolean): AnimationTrack
		local a = Instance.new("Animation")
		a.AnimationId = id
		local t = animator:LoadAnimation(a)
		t.Looped = looped
		return t
	end
	self.tracks = { sit = load(Config.Anims.Sit, true), idle = load(Config.Anims.Idle, true), walk = load(Config.Anims.Walk, true) }

	-- he sits on the crate (Seat part placed by the ground builder)
	if seat:IsA("Seat") then
		seat.Disabled = false
		task.defer(function()
			seat:Sit(self.hum)
			self.tracks.sit:Play()
		end)
	else
		self.tracks.idle:Play()
	end
	self.seat = seat

	-- drunk murmur: a soft hiccup of breath (BillboardGui-free; the player hears him)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = "Approach"
	p.ObjectText = Config.Victim.Name
	p.HoldDuration = 0
	p.MaxActivationDistance = 10
	p.RequiresLineOfSight = false
	p.Style = Enum.ProximityPromptStyle.Custom
	p:SetAttribute("HuntPrompt", true)
	p.Parent = self.root
	self.prompt = p
	return self
end

function Victim:standUp()
	self.hum.Sit = false
	self.hum.Jump = true
	self.tracks.sit:Stop(0.3)
	self.tracks.idle:Play(0.3)
	if self.seat and self.seat:IsA("Seat") then
		self.seat.Disabled = true
	end
end

function Victim:face(pos: Vector3)
	local p = self.root.Position
	self.root.CFrame = CFrame.lookAt(p, Vector3.new(pos.X, p.Y, pos.Z))
end

-- spared: he walks off down the alley and out of the story
function Victim:walkHome(points: { Vector3 })
	if self.prompt then
		self.prompt:Destroy()
		self.prompt = nil
	end
	self:standUp()
	task.spawn(function()
		task.wait(0.8)
		self.hum.WalkSpeed = 8
		self.tracks.idle:Stop(0.2)
		self.tracks.walk:Play(0.2)
		for _, pt in ipairs(points) do
			if not self.alive then
				return
			end
			self.hum:MoveTo(pt)
			local done = false
			local c = self.hum.MoveToFinished:Connect(function()
				done = true
			end)
			local t0 = os.clock()
			while not done and os.clock() - t0 < 8 do
				task.wait(0.1)
			end
			c:Disconnect()
		end
		self:destroy()
	end)
end

-- invisible ForceField: CombatService skips any model that holds one
function Victim:shield()
	if not self.model:FindFirstChildOfClass("ForceField") then
		local ff = Instance.new("ForceField")
		ff.Visible = false
		ff.Parent = self.model
	end
end

-- fed on: he slumps where he sat; a dark pool under him
function Victim:die()
	if self.prompt then
		self.prompt:Destroy()
		self.prompt = nil
	end
	self.tracks.sit:Stop(0.1)
	if self.seat and self.seat:IsA("Seat") then
		self.seat.Disabled = true
	end
	self.hum.Sit = false
	self.hum.BreakJointsOnDeath = false
	self.hum:ChangeState(Enum.HumanoidStateType.Physics)
	for _, j in ipairs(self.model:GetDescendants()) do
		if j:IsA("Motor6D") and j.Parent and j.Part0 and j.Part1 then
			local a0 = Instance.new("Attachment")
			a0.CFrame = j.C0
			a0.Parent = j.Part0
			local a1 = Instance.new("Attachment")
			a1.CFrame = j.C1
			a1.Parent = j.Part1
			local s = Instance.new("BallSocketConstraint")
			s.Attachment0 = a0
			s.Attachment1 = a1
			s.LimitsEnabled = true
			s.TwistLimitsEnabled = true
			s.UpperAngle = 50
			s.Parent = j.Parent
			j.Enabled = false
		end
	end
	for _, x in ipairs(self.model:GetDescendants()) do
		if x:IsA("BasePart") and x.Parent == self.model then
			x.CanCollide = x.Name ~= "HumanoidRootPart"
		end
	end
	self.root.AssemblyLinearVelocity = self.root.CFrame.LookVector * 6
	local pool = Instance.new("Part")
	pool.Name = "Pool"
	pool.Shape = Enum.PartType.Cylinder
	pool.Size = Vector3.new(0.04, 4.6, 3.6)
	local floor = self.session.ground:clampToGround(self.seat.Position + self.seat.CFrame.LookVector * 1.5 - Vector3.new(0, 1.5, 0))
	pool.CFrame = CFrame.new(floor + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pool.Color = Color3.fromRGB(58, 6, 10)
	pool.Material = Enum.Material.Glass
	pool.Transparency = 0.15
	pool.Anchored = true
	pool.CanCollide = false
	pool.CanQuery = false
	pool.CanTouch = false
	pool.Parent = self.model
	self.alive = false
end

function Victim:destroy()
	self.alive = false
	if self.model then
		self.model:Destroy()
	end
end

return Victim
