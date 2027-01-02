--!strict
--[[
	The server's side of the skill trees in a fight (every rule and number: shared Combat/SkillTrees).
	What a skill changes about a move itself is done by SkillTrees.tune in CombatService.startMove. This is the
	rest: what happens once a hit has landed or a parry has caught one. Only players have skills.

	  server -> Combat.Skill(seconds, moveId?)   to the attacker: every cooldown is this much shorter, or only
	                                             that of moveId. Their client keeps its own clock
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Deps = require(Shared:WaitForChild("Deps"))
local Kits = require(Shared:WaitForChild("Kits"))
local SkillTrees = require(Shared:WaitForChild("SkillTrees"))
local Services = script.Parent.Parent
local Movement = require(Services:WaitForChild("Movement")) :: any
local PlayerState = require(Services:WaitForChild("PlayerState"))

local Skill = {}
local api: any
local remote: RemoteEvent

-- the last swing that paid for something: one swing pays once, however many it meets
local paid: { [Model]: string } = setmetatable({}, { __mode = "k" }) :: any
local swiftRun: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
-- who burns, and the run that burns them. A new one takes the place of the old one
local burning: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function heal(model: Model, amount: number)
	local hum = api.alive(model)
	if hum and amount > 0 then
		hum.Health = math.min(hum.Health + amount, hum.MaxHealth)
	end
end

local function haste(model: Model, player: Player, seconds: number, moveId: string?)
	local ready = api.state(model).readyAt
	if moveId then
		ready[moveId] = 0
	else
		for id, at in ready do
			ready[id] = at - seconds
		end
	end
	remote:FireClient(player, seconds, moveId)
end

local function swift(player: Player, share: number)
	local run = (swiftRun[player] or 0) + 1
	swiftRun[player] = run
	Movement.setSpeed(player, "Skill", 1 + share)
	task.delay(SkillTrees.SWIFT_TIME, function()
		if swiftRun[player] == run and player.Parent then
			Movement.setSpeed(player, "Skill", nil)
		end
	end)
end

local EMBER = ColorSequence.new(Color3.fromRGB(255, 150, 90), Color3.fromRGB(150, 16, 26))
local TICKS = 3

local function burn(victim: Model, total: number)
	local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local run = (burning[victim] or 0) + 1
	burning[victim] = run
	local embers = root:FindFirstChild("SkillBurn") :: ParticleEmitter?
	if not embers then
		local new = Instance.new("ParticleEmitter")
		new.Name = "SkillBurn"
		new.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		new.Color = EMBER
		new.LightEmission = 0.8
		new.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.34), NumberSequenceKeypoint.new(1, 0) })
		new.Transparency = NumberSequence.new(0.1, 1)
		new.Lifetime = NumberRange.new(0.5, 0.9)
		new.Speed = NumberRange.new(1, 3)
		new.SpreadAngle = Vector2.new(60, 60)
		new.Acceleration = Vector3.new(0, 5, 0)
		new.Rate = 16
		new.Parent = root
		embers = new
	end
	for i = 1, TICKS do
		task.delay(SkillTrees.BURN_TIME * i / TICKS, function()
			if burning[victim] ~= run then
				return
			end
			local hum = api.alive(victim)
			if hum and hum.Health > 1 and not victim:FindFirstChildOfClass("ForceField") then
				hum.Health = math.max(hum.Health - total / TICKS, 1)
			end
			if i == TICKS or not hum then
				burning[victim] = nil
				if embers and embers.Parent then
					embers:Destroy()
				end
			end
		end)
	end
end

--- What the damage of a hit is multiplied by, for who deals it and who takes it.
function Skill.share(attacker: Model, victim: Model, hum: Humanoid): number
	local health = hum.Health / math.max(hum.MaxHealth, 1)
	local share = 1
	if health < SkillTrees.LOW then
		share *= (1 + SkillTrees.trait(attacker, "execute")) * (1 - SkillTrees.trait(victim, "grit"))
	elseif health > SkillTrees.FRESH then
		share *= 1 + SkillTrees.trait(attacker, "fresh")
	end
	return share
end

--- And what it takes out of a guard.
function Skill.guard(attacker: Model, victim: Model): number
	return (1 + SkillTrees.trait(attacker, "guard")) * (1 - SkillTrees.trait(victim, "keep"))
end

--- A blow that does not come from a move of its own (Polar, Wound, Course name who it hits).
function Skill.blow(attacker: Model, moveId: string, blow: any): any
	local m = SkillTrees.of(attacker).moves[moveId]
	if not m or (m.dmg == 0 and m.stun == 0) then
		return blow
	end
	local new = table.clone(blow)
	new.damage, new.stun = blow.damage * (1 + m.dmg), blow.stun + m.stun
	return new
end

--- A hit landed on someone who was standing. `beaten`: it put them down.
function Skill.struck(attacker: Model, player: Player?, victim: Model, moveId: string, damage: number, shielded: boolean, beaten: boolean, token: number)
	local stats = SkillTrees.of(attacker)
	if not player or shielded or next(stats.moves) == nil and next(stats.traits) == nil then
		return
	end
	local traits = stats.traits
	heal(attacker, damage * SkillTrees.extra(stats, moveId, "steal"))
	local heat = SkillTrees.extra(stats, moveId, "burn")
	if heat > 0 and not beaten then
		burn(victim, heat)
	end
	if beaten and traits.winHeal then
		heal(attacker, traits.winHeal)
	end

	local swing = `{moveId}:{token}`
	if paid[attacker] == swing then
		return
	end
	paid[attacker] = swing
	local kit = Kits.of(attacker)
	if traits.swift and not Kits.isBasic(moveId) then
		swift(player, traits.swift)
	end
	if moveId == kit.chain[#kit.chain] then
		if traits.finishHaste then
			haste(attacker, player, traits.finishHaste)
		end
		if traits.wind then
			PlayerState.add(player, "Stamina", traits.wind)
		end
	elseif moveId == kit.Drop and traits.reset then
		haste(attacker, player, 0, kit.Skewer)
	end
end

--- `victim` parried something.
function Skill.parried(victim: Model)
	local player = Players:GetPlayerFromCharacter(victim)
	if not player then
		return
	end
	heal(victim, SkillTrees.trait(victim, "parryHeal"))
	local seconds = SkillTrees.trait(victim, "parryHaste")
	if seconds > 0 then
		haste(victim, player, seconds)
	end
end

function Skill.init(theApi: any)
	api = theApi
end

--- Early, so that no client waits for it.
function Skill.remotes()
	remote = Deps.event("Combat", "Skill")
end

return Skill
