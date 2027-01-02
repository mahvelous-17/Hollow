--!strict
--[[
	The sparring partner: a masked ghoul that fights back. Walk up to it with the kagune out and
	it draws its own, circles, attacks in strings of lashes on a steady beat, and now and then
	blocks or parries. It uses the same moves, hits and stuns as players do (CombatService).
	Put the kagune away or walk off and it goes home and heals. Numbers: Config.Sparring.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local Config = require(Hollow:WaitForChild("Config"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))

local S = Config.Sparring
local WALK, CHASE = 8, 17
local REACH = 8 -- a lash lands from here
local CIRCLE = 10 -- distance it keeps between strings
local SKEWER_FROM, SKEWER_TO = 9, 15
local REACT = 0.08 -- seconds until it answers an attack
local PARRY_EARLY = 0.11 -- its parry goes up this long before the hit, however slow the weapon is
local HEAL_DELAY, HEAL = 5, 20 -- seconds after a fight, health per second
local RESPAWN = 5
local TICK = 0.1

local COAT = Color3.fromRGB(33, 32, 38)
local SKIN = Color3.fromRGB(206, 178, 158)
local MASK = Color3.fromRGB(226, 220, 208)
local SLIT = Color3.fromRGB(120, 14, 26)

-- Default Roblox R15 animations (public, owned by Roblox).
local ANIM = {
	idle = "rbxassetid://507766388",
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
}

local SparringService = {}

local function flat(v: Vector3): Vector3
	return v * Vector3.new(1, 0, 1)
end

local function build(): Model
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = SKIN
	for _, limb in { "LeftArmColor", "RightArmColor", "TorsoColor", "LeftLegColor", "RightLegColor" } do
		(desc :: any)[limb] = COAT
	end
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = "SparringPartner"
	for _, d in model:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local function addon(to: string, size: Vector3, offset: CFrame, color: Color3)
		local base = model:FindFirstChild(to) :: BasePart
		local p = Instance.new("Part")
		p.Name = "Outfit"
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
		p.CFrame = base.CFrame * offset
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = base, p
		weld.Parent = p
		p.Parent = model
	end
	-- a plain pale mask with two dark slits, and a hood
	addon("Head", Vector3.new(0.92, 0.98, 0.14), CFrame.new(0, 0, -0.58), MASK)
	addon("Head", Vector3.new(0.24, 0.07, 0.04), CFrame.new(-0.21, 0.12, -0.66) * CFrame.Angles(0, 0, -0.25), SLIT)
	addon("Head", Vector3.new(0.24, 0.07, 0.04), CFrame.new(0.21, 0.12, -0.66) * CFrame.Angles(0, 0, 0.25), SLIT)
	addon("Head", Vector3.new(1.32, 0.3, 1.32), CFrame.new(0, 0.58, 0.06), COAT)
	addon("Head", Vector3.new(1.32, 1.3, 0.3), CFrame.new(0, 0.05, 0.6), COAT)
	addon("Head", Vector3.new(0.16, 1.2, 1.2), CFrame.new(-0.64, 0.05, 0.06), COAT)
	addon("Head", Vector3.new(0.16, 1.2, 1.2), CFrame.new(0.64, 0.05, 0.06), COAT)

	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.MaxHealth, hum.Health = S.Health, S.Health
	hum.WalkSpeed = WALK
	hum.BreakJointsOnDeath = false
	hum.RequiresNeck = false
	hum.DisplayName = "Sparring partner"
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	model:SetAttribute("BaseWalkSpeed", WALK)
	model:SetAttribute("KaguneStays", true) -- drawn for a whole fight, see CombatService
	return model
end

--- Idle, walk and run by the speed it really has.
local function animator(hum: Humanoid): (number) -> ()
	local player = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local tracks: { [string]: AnimationTrack } = {}
	for name, id in ANIM do
		local a = Instance.new("Animation")
		a.AnimationId = id
		local ok, track = pcall(function()
			return (player :: Animator):LoadAnimation(a)
		end)
		if ok then
			track.Looped = true
			tracks[name] = track
		end
	end
	local playing = ""
	return function(speed: number)
		local want = if speed > 11 then "run" elseif speed > 0.8 then "walk" else "idle"
		if want ~= playing then
			if tracks[playing] then
				tracks[playing]:Stop(0.2)
			end
			if tracks[want] then
				tracks[want]:Play(0.2)
			end
			playing = want
		end
		if tracks[want] then
			tracks[want]:AdjustSpeed(if want == "run" then speed / 16 elseif want == "walk" then speed / 8 else 1)
		end
	end
end

local function rootOf(model: Model?): BasePart?
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if hum and hum.Health > 0 and root and root:IsA("BasePart") and (model :: Model):GetAttribute("Downed") ~= true then root else nil
end

--- The closest player it may fight: near, kagune out, and not in a story part.
local function findRival(home: Vector3, from: Vector3): Model?
	local best: Model?, bestDist = nil, S.Notice
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = rootOf(char)
		if char and root and char:GetAttribute("MarrowOut") == true and p:GetAttribute("PvPSafe") ~= true then
			local d = flat(root.Position - from).Magnitude
			if d < bestDist and flat(root.Position - home).Magnitude < S.Leash then
				best, bestDist = char, d
			end
		end
	end
	return best
end

local function spawnOne(at: CFrame)
	local model = build()
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model:PivotTo(at)
	model.Parent = Workspace
	root:SetNetworkOwner(nil)
	CollectionService:AddTag(model, "HollowCombatant")
	local animate = animator(hum)

	-- turns it to its rival while it walks any way it likes
	local turn = Instance.new("AlignOrientation")
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = root:FindFirstChild("RootAttachment") :: Attachment
	turn.Responsiveness = 30
	turn.MaxTorque = 1e6
	turn.Enabled = false
	turn.Parent = root

	local home = at.Position
	local rival: Model? = nil
	local nextString = 0 -- when it attacks next
	local lashesLeft, nextLash = 0, 0
	local airborne = false -- this string ends in an air combo: its fourth is the Rise
	local skewerAt = 0
	local guardUntil = 0
	local side = 1
	local lastFight = -math.huge
	local watched: RBXScriptConnection? = nil

	local function rest(extra: number)
		lashesLeft = 0
		nextString = os.clock() + extra + S.Rest[1] + math.random() * (S.Rest[2] - S.Rest[1])
		side = if math.random() < 0.5 then 1 else -1
	end

	-- its answer to an attack: sometimes a parry, sometimes a block
	local function onRivalAttack(char: Model)
		local theirs = rootOf(char)
		if char:GetAttribute("Attacking") ~= true or not theirs or (theirs.Position - root.Position).Magnitude > 14 or os.clock() < guardUntil then
			return
		end
		local roll = math.random()
		local parry = roll < S.ParryChance
		if not parry and roll > S.ParryChance + S.BlockChance then
			return
		end
		task.delay(REACT, function()
			if parry then
				task.wait(math.max(CombatService.landsIn(char) - PARRY_EARLY, 0))
			end
			if model.Parent and hum.Health > 0 and CombatService.guard(model, true, parry) then
				guardUntil = os.clock() + (if parry then 0.35 else 1)
				if parry then
					nextString = os.clock() + 0.45 -- straight into an answer
				end
			end
		end)
	end

	local function fight(char: Model?)
		if rival == char then
			return
		end
		rival = char
		if watched then
			watched:Disconnect()
			watched = nil
		end
		turn.Enabled = char ~= nil
		hum.AutoRotate = char == nil
		model:SetAttribute("MarrowOut", char ~= nil)
		if char then
			watched = char:GetAttributeChangedSignal("Attacking"):Connect(function()
				onRivalAttack(char)
			end)
			rest(1.2) -- its kagune has to grow first
		else
			CombatService.guard(model, false)
		end
	end

	local function speed(v: number)
		model:SetAttribute("BaseWalkSpeed", v)
		if model:GetAttribute("Attacking") ~= true and model:GetAttribute("Blocking") ~= true then
			hum.WalkSpeed = v
		end
	end

	local function step(t: number)
		local theirs = rootOf(rival)
		if not theirs or not rival or rival:GetAttribute("MarrowOut") ~= true or flat(theirs.Position - home).Magnitude > S.Leash then
			fight(findRival(home, root.Position))
			theirs = rootOf(rival)
		end
		if not theirs then
			if flat(home - root.Position).Magnitude > 2 then
				speed(WALK)
				hum:MoveTo(home)
			end
			if t - lastFight > HEAL_DELAY and hum.Health < hum.MaxHealth then
				hum.Health = math.min(hum.MaxHealth, hum.Health + HEAL * TICK)
			end
			return
		end
		lastFight = t

		local to = flat(theirs.Position - root.Position)
		local dist = to.Magnitude
		local dir = if dist > 0.1 then to.Unit else flat(root.CFrame.LookVector).Unit
		turn.CFrame = CFrame.lookAt(Vector3.zero, dir)

		if model:GetAttribute("Blocking") == true then
			if t >= guardUntil then
				CombatService.guard(model, false)
			end
			return
		end
		if lashesLeft > 0 then
			if t >= nextLash then
				if dist > REACH + 4 or not CombatService.performMove(model, if airborne and lashesLeft == 2 then "Rise" else "Lash", dir) then
					rest(0) -- they got away
				else
					lashesLeft -= 1
					nextLash = t + S.Beat
					if lashesLeft == 0 then
						rest(0.6)
					end
				end
			end
			hum:MoveTo(theirs.Position - dir * 5)
			return
		end
		if t >= nextString then
			if dist <= REACH then
				airborne = math.random() < S.AirChance
				lashesLeft, nextLash = if airborne then 5 else math.random(2, 4), t
			elseif dist >= SKEWER_FROM and dist <= SKEWER_TO and t >= skewerAt and CombatService.performMove(model, "Skewer", dir) then
				skewerAt = t + 9
				rest(0.6)
			else
				speed(CHASE)
				hum:MoveTo(theirs.Position - dir * 5)
			end
			return
		end
		-- between strings: circle at a distance
		speed(if dist > CIRCLE + 6 then CHASE else WALK)
		local around = CFrame.Angles(0, side * 0.45, 0) * -dir
		hum:MoveTo(theirs.Position + around * CIRCLE)
	end

	local unhook = CombatService.onHit(function(info)
		if info.victim == model then
			lastFight = os.clock()
			rest(0.2)
			if info.attackerPlayer and rival == nil then
				fight(info.attacker)
			end
		end
	end)
	hum.Died:Once(function()
		unhook()
		fight(nil)
		hum:ChangeState(Enum.HumanoidStateType.Physics)
		task.delay(RESPAWN, function()
			model:Destroy()
			spawnOne(at)
		end)
	end)

	task.spawn(function()
		while model.Parent and hum.Health > 0 do
			if model:GetAttribute("Downed") == true then
				fight(nil)
				rest(1)
				lastFight = os.clock()
				hum.WalkSpeed = 0
			elseif not CharacterState.isStunned(model) then
				step(os.clock())
			end
			animate(flat(root.AssemblyLinearVelocity).Magnitude)
			task.wait(TICK)
		end
	end)
end

function SparringService.start()
	if not S.Enabled then
		return
	end
	local ground = Workspace:Raycast(S.At + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0))
	if ground then
		local at = ground.Position + Vector3.new(0, 3.2, 0)
		spawnOne(CFrame.lookAt(at, Vector3.new(0, at.Y, 0)))
	end
end

return SparringService
