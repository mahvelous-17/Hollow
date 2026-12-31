--!strict
--[[
	Hunt-target NPC used to test and tune combat: an ordinary office worker of the
	kind the player stalks on a hunt. Not a training dummy: it wanders, panics and
	flees from whoever hurt it, staggers, can be knocked down, ragdolls on death
	and respawns.

	Spawns one NPC on every BasePart tagged "HollowHuntTargetSpawn" (or named
	"HuntTargetSpawn" inside Workspace.HollowCombatTest). Marker parts are made
	invisible at runtime. The hunt thread can replace this with its own NPCs: any
	Model with a Humanoid + HumanoidRootPart is a valid combat target.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local NpcTarget = {}

local HEALTH = 120
local WALK = 7
local FLEE = 17
local WANDER_RADIUS = 9
local REGEN_DELAY = 6
local REGEN_PER_SEC = 6
local RESPAWN = 7

-- Default Roblox R15 animations (public, owned by Roblox).
local ANIM = {
	idle = "rbxassetid://507766388",
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
}

local LOOKS = {
	{ suit = Color3.fromRGB(38, 44, 58), legs = Color3.fromRGB(34, 36, 42), skin = Color3.fromRGB(234, 196, 160) },
	{ suit = Color3.fromRGB(70, 66, 60), legs = Color3.fromRGB(44, 42, 40), skin = Color3.fromRGB(222, 182, 146) },
	{ suit = Color3.fromRGB(28, 28, 32), legs = Color3.fromRGB(28, 28, 32), skin = Color3.fromRGB(240, 206, 172) },
	{ suit = Color3.fromRGB(116, 96, 84), legs = Color3.fromRGB(52, 50, 58), skin = Color3.fromRGB(214, 170, 132) },
}

local Combat: any

local function buildModel(look: { suit: Color3, legs: Color3, skin: Color3 }): Model
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = look.skin
	desc.LeftArmColor = look.suit
	desc.RightArmColor = look.suit
	desc.TorsoColor = look.suit
	desc.LeftLegColor = look.legs
	desc.RightLegColor = look.legs
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = "OfficeWorker"
	for _, d in model:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy() -- no player Animate/Health scripts on server NPCs
		end
	end
	-- white shirt collar + dark tie: small parts welded to the chest so it reads as a salaryman
	local torso = model:FindFirstChild("UpperTorso") :: BasePart
	local function addon(name: string, size: Vector3, offset: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = torso.CFrame * offset
		local w = Instance.new("WeldConstraint")
		w.Part0 = torso
		w.Part1 = p
		w.Parent = p
		p.Parent = model
	end
	addon("Collar", Vector3.new(0.7, 0.9, 0.06), CFrame.new(0, 0.3, -0.52), Color3.fromRGB(236, 236, 232))
	addon("Tie", Vector3.new(0.18, 0.75, 0.08), CFrame.new(0, 0.2, -0.56), Color3.fromRGB(92, 18, 26))

	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.MaxHealth = HEALTH
	hum.Health = HEALTH
	hum.WalkSpeed = WALK
	hum.BreakJointsOnDeath = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.DisplayName = "Office worker"
	hum.RequiresNeck = false
	model:SetAttribute("BaseWalkSpeed", WALK)
	model:SetAttribute("CombatTarget", true)
	return model
end

local function ragdoll(model: Model, impulse: Vector3)
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") and m.Name ~= "Root" then
			local a0 = Instance.new("Attachment")
			a0.CFrame = m.C0
			a0.Parent = m.Part0
			local a1 = Instance.new("Attachment")
			a1.CFrame = m.C1
			a1.Parent = m.Part1
			local bs = Instance.new("BallSocketConstraint")
			bs.Attachment0 = a0
			bs.Attachment1 = a1
			bs.LimitsEnabled = true
			bs.UpperAngle = 50
			bs.TwistLimitsEnabled = true
			bs.TwistLowerAngle = -40
			bs.TwistUpperAngle = 40
			bs.Parent = m.Parent
			m.Enabled = false
		end
	end
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = p.Name ~= "HumanoidRootPart" and p.Name ~= "Collar" and p.Name ~= "Tie"
		end
	end
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	if torso then
		torso:ApplyImpulse(impulse * torso.AssemblyMass)
	end
end

local function fadeOut(model: Model, t: number)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 1 then
			TweenService:Create(p, TweenInfo.new(t), { Transparency = 1 }):Play()
		elseif p:IsA("Decal") then
			TweenService:Create(p, TweenInfo.new(t), { Transparency = 1 }):Play()
		end
	end
end

local function run(spawnCF: CFrame, look: { suit: Color3, legs: Color3, skin: Color3 }, folder: Instance)
	local model = buildModel(look)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	model:PivotTo(spawnCF + Vector3.new(0, 3, 0))
	model.Parent = folder
	root:SetNetworkOwner(nil)
	CollectionService:AddTag(model, "HollowHuntTarget")

	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local tracks: { [string]: AnimationTrack } = {}
	for k, id in ANIM do
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, tr = pcall(function()
			return (animator :: Animator):LoadAnimation(a)
		end)
		if ok and tr then
			tr.Looped = true
			tracks[k] = tr
		end
	end
	local playing = ""
	local function playAnim(k: string, speed: number)
		if playing ~= k then
			for name, tr in tracks do
				if name ~= k and tr.IsPlaying then
					tr:Stop(0.2)
				end
			end
			if tracks[k] then
				tracks[k]:Play(0.2)
			end
			playing = k
		end
		if tracks[k] then
			tracks[k]:AdjustSpeed(speed)
		end
	end

	local lastHurt = -math.huge
	local fleeFrom: Model? = nil
	local fleeUntil = 0
	local lastHealth = hum.Health

	local disconnect = Combat.onHit(function(info)
		if info.victim == model then
			lastHurt = os.clock()
			fleeFrom = info.attacker
			fleeUntil = os.clock() + 4.5
		end
	end)

	hum.HealthChanged:Connect(function(h)
		if h < lastHealth then
			lastHurt = os.clock()
		end
		lastHealth = h
	end)

	hum.Died:Connect(function()
		disconnect()
		for _, tr in tracks do
			tr:Stop(0.1)
		end
		if model:GetAttribute("Downed") == true then -- devoured: clients let the body fade (DownController)
			task.delay(RESPAWN, function()
				model:Destroy()
				run(spawnCF, look, folder)
			end)
			return
		end
		local push = Vector3.new(0, 8, 0)
		if fleeFrom then
			local ar = fleeFrom:FindFirstChild("HumanoidRootPart") :: BasePart?
			if ar then
				local d = root.Position - ar.Position
				d = Vector3.new(d.X, 0, d.Z)
				if d.Magnitude > 0.01 then
					push += d.Unit * 22
				end
			end
		end
		ragdoll(model, push)
		task.delay(RESPAWN - 1.5, function()
			fadeOut(model, 1.2)
		end)
		task.delay(RESPAWN, function()
			model:Destroy()
			run(spawnCF, look, folder)
		end)
	end)

	-- brain: 5 Hz
	task.spawn(function()
		local home = spawnCF.Position
		local nextWander = 0
		while model.Parent and hum.Health > 0 do
			local t = os.clock()
			local stunned = Combat and (function()
				local u = model:GetAttribute("StunnedUntil")
				return model:GetAttribute("Downed") == true or (type(u) == "number" and u > Workspace:GetServerTimeNow())
			end)()

			if not stunned then
				if fleeFrom and t < fleeUntil and fleeFrom.Parent then
					local ar = fleeFrom:FindFirstChild("HumanoidRootPart") :: BasePart?
					if ar then
						local away = root.Position - ar.Position
						away = Vector3.new(away.X, 0, away.Z)
						if away.Magnitude < 0.1 then
							away = Vector3.new(1, 0, 0)
						end
						-- keep fleeing roughly around home so they never run off the map
						local goal = root.Position + away.Unit * 10
						if (goal - home).Magnitude > 40 then
							goal = home + (goal - home).Unit * 40
						end
						hum.WalkSpeed = FLEE
						model:SetAttribute("BaseWalkSpeed", FLEE)
						hum:MoveTo(goal)
					end
				else
					if hum.WalkSpeed ~= WALK then
						hum.WalkSpeed = WALK
						model:SetAttribute("BaseWalkSpeed", WALK)
					end
					if t > nextWander then
						nextWander = t + 3 + math.random() * 4
						local ang = math.random() * math.pi * 2
						local r = math.random() * WANDER_RADIUS
						hum:MoveTo(home + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r))
					end
				end
			end

			if t - lastHurt > REGEN_DELAY and hum.Health < hum.MaxHealth then
				hum.Health = math.min(hum.MaxHealth, hum.Health + REGEN_PER_SEC * 0.2)
			end

			local speed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
			if speed > 11 then
				playAnim("run", speed / 16)
			elseif speed > 0.8 then
				playAnim("walk", speed / 8)
			else
				playAnim("idle", 1)
			end
			task.wait(0.2)
		end
	end)
end

function NpcTarget.start(combatService: any)
	Combat = combatService
	local markers: { BasePart } = {}
	for _, p in CollectionService:GetTagged("HollowHuntTargetSpawn") do
		if p:IsA("BasePart") then
			table.insert(markers, p)
		end
	end
	local test = Workspace:FindFirstChild("HollowCombatTest")
	if test then
		for _, p in test:GetDescendants() do
			if p:IsA("BasePart") and p.Name == "HuntTargetSpawn" and not table.find(markers, p) then
				table.insert(markers, p)
			end
		end
	end
	if #markers == 0 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "HollowHuntTargets"
	folder.Parent = Workspace
	for i, m in markers do
		m.Transparency = 1
		m.CanCollide = false
		m.CanQuery = false
		run(m.CFrame, LOOKS[(i - 1) % #LOOKS + 1], folder)
	end
end

return NpcTarget
