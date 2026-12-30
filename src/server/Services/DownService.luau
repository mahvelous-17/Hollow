--!strict
--[[
	Puts beaten players and NPCs on the ground instead of killing them, and lets players devour them.
	Rules and numbers: shared Combat/Downed. Only hits from CombatService put someone down: falls,
	trains, starving and resetting still kill. In a story part (PvPSafe) hits kill too, because the
	story has its own answer to dying.

	Everyone who is down carries a ProximityPrompt (B). The server checks every press itself.
	Remotes: Down.Devour to every client ("start" | "stop" | "done", eater, victim,
	seconds until the kagune is out), and
	Down.Cancel from the eater (B again).

	DownService.devoured:Connect(function(eater: Player, victim: Model, victimPlayer: Player?) end)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local Downed = require(Hollow:WaitForChild("Combat"):WaitForChild("Downed"))
local Net = require(Hollow:WaitForChild("Net"))
local Signal = require(Hollow:WaitForChild("Signal"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local PvPService = require(script.Parent:WaitForChild("PvPService"))

local DownService = {}
DownService.devoured = Signal.new() :: any

type Down = {
	model: Model,
	hum: Humanoid,
	root: BasePart,
	player: Player?,
	prompt: ProximityPrompt,
	breaks: boolean, -- BreakJointsOnDeath as it was
	eater: Player?,
	eaterChar: Model?,
	doneAt: number,
	takes: number, -- how long this meal is, with pulling the kagune out
	held: boolean, -- an NPC anchored where it lies, so that whatever moves it can't
}

local downs: { [Model]: Down } = {}
local devourRemote: RemoteEvent

local now = CharacterState.now

local function stopEating(d: Down, how: "stop" | "done")
	local eater, char = d.eater, d.eaterChar
	if not eater or not char then
		return
	end
	d.eater, d.eaterChar = nil, nil
	char:SetAttribute("Devouring", nil)
	if eater.Parent then
		Movement.unlock(eater, "Devour")
	end
	d.model:SetAttribute("BeingDevoured", nil)
	if how == "stop" then
		d.model:SetAttribute("DownUntil", now() + math.max(Downed.left(d.model) - d.takes, Downed.SAVED))
	end
	devourRemote:FireAllClients(how, char, d.model)
end

--- Forget someone who was down: they died, left or got up.
local function forget(d: Down)
	stopEating(d, "stop")
	downs[d.model] = nil
	d.prompt:Destroy()
	if d.player and d.player.Parent then
		Movement.unlock(d.player, "Downed")
	end
end

local function rise(d: Down)
	forget(d)
	if d.held then
		d.root.Anchored = false
	end
	d.hum.BreakJointsOnDeath = d.breaks
	d.hum.Health = d.hum.MaxHealth * Downed.RISE_HEALTH
	d.model:SetAttribute("SafeUntil", now() + Downed.RISE_SAFE)
	d.model:SetAttribute("Downed", nil)
	if d.player then
		PvPService.gotUp(d.player)
	end
end

local function finish(d: Down)
	local eater, char = d.eater, d.eaterChar
	if not eater or not char then
		return
	end
	stopEating(d, "done")
	if d.player then
		PvPService.devoured(d.player, eater)
		PlayerState.add(eater, "Hunger", -Downed.FOOD)
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * Downed.HEAL)
	end
	d.root.Anchored = true -- the body stays as it lay
	forget(d)
	d.hum.Health = 0 -- Downed stays set: nobody can hit or devour what is left
	DownService.devoured:Fire(eater, d.model, d.player)
end

local function tryDevour(eater: Player, d: Down)
	local char = eater.Character
	if d.eater or not char or not Net.allow(eater, "Down.Devour", 4) or not Downed.mayDevour(char, d.model) then
		return
	end
	d.eater, d.eaterChar = eater, char
	local wait = CombatService.draw(char)
	d.takes = wait + Downed.DEVOUR_TIME
	d.doneAt = now() + d.takes
	-- they cannot get up in the middle of it
	d.model:SetAttribute("DownUntil", now() + Downed.left(d.model) + d.takes)
	d.model:SetAttribute("BeingDevoured", true)
	char:SetAttribute("Devouring", true)
	char:SetAttribute("SafeUntil", 0) -- open to anyone while eating
	char:SetAttribute("IFrameUntil", 0)
	Movement.lock(eater, "Devour")
	devourRemote:FireAllClients("start", char, d.model, wait)
end

--- A killing hit from CombatService. Returns true if it puts them down instead.
local function onLethal(victim: Model, attacker: Model): boolean
	local player = Players:GetPlayerFromCharacter(victim)
	local hum = victim:FindFirstChildOfClass("Humanoid")
	local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or downs[victim] or victim:GetAttribute("CanBeDowned") == false then
		return false
	end
	if player and player:GetAttribute("PvPSafe") == true then
		return false
	end
	for _, other in downs do
		if other.eaterChar == victim then
			stopEating(other, "stop")
		end
	end
	CombatService.disarm(victim)
	hum.Health = 1
	victim:SetAttribute("Breakout", 0)
	victim:SetAttribute("DownUntil", now() + (if Players:GetPlayerFromCharacter(attacker) then Downed.DOWN_TIME else Downed.DOWN_TIME_NPC))
	victim:SetAttribute("Downed", true)
	if player then
		Movement.lock(player, "Downed")
		PvPService.downed(player)
	else
		CollectionService:AddTag(victim, "HollowDowned") -- how clients find it (DownController)
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Devour"
	prompt.ActionText = "Devour"
	prompt.ObjectText = if player then player.DisplayName elseif hum.DisplayName ~= "" then hum.DisplayName else victim.Name
	prompt.KeyboardKeyCode = Enum.KeyCode.B
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = Downed.REACH
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom -- PromptController draws it
	local d: Down = {
		model = victim, hum = hum, root = root, player = player, prompt = prompt,
		breaks = hum.BreakJointsOnDeath, eater = nil, eaterChar = nil, doneAt = 0, takes = 0, held = false,
	}
	hum.BreakJointsOnDeath = false
	downs[victim] = d
	prompt.Triggered:Connect(function(eater)
		tryDevour(eater, d)
	end)
	prompt.Parent = root
	return true
end

local function step()
	local t = now()
	for model, d in downs do
		if not model:IsDescendantOf(workspace) or d.hum.Health <= 0 then
			forget(d)
			continue
		end
		if d.hum.Health ~= 1 then
			d.hum.Health = 1 -- no healing on the ground
		end
		if not d.player and not d.held and not d.root.Anchored and d.hum.FloorMaterial ~= Enum.Material.Air then
			d.held = true
			d.root.Anchored = true
		end
		local char = d.eaterChar
		if char then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if not d.eater or d.eater.Character ~= char or not hum or hum.Health <= 0 or CharacterState.isStunned(char) or Downed.gap(char, model) > Downed.LEASH then
				stopEating(d, "stop")
			elseif t >= d.doneAt then
				finish(d)
			end
			continue
		end
		local left = Downed.left(model)
		d.prompt.Enabled = left > Downed.RISE_TIME
		if left <= 0 then
			rise(d)
		end
	end
end

local function eating(char: Model): Down?
	for _, d in downs do
		if d.eaterChar == char then
			return d
		end
	end
	return nil
end

function DownService.init()
	devourRemote = Net.event("Down", "Devour")
	Net.event("Down", "Cancel").OnServerEvent:Connect(function(player: Player)
		local d = player.Character and eating(player.Character)
		if d and Net.allow(player, "Down.Cancel", 4) then
			stopEating(d, "stop")
		end
	end)
	CombatService.onLethal = onLethal
	CombatService.onHit(function(info)
		local d = eating(info.victim)
		if d then
			stopEating(d, "stop") -- any hit saves the one on the ground
		end
	end)
end

function DownService.start()
	local function watch(player: Player)
		player.CharacterRemoving:Connect(function(char)
			local d = eating(char)
			if d then
				stopEating(d, "stop")
			end
			-- the next character starts free, whatever happened to this one
			Movement.unlock(player, "Downed")
			Movement.unlock(player, "Devour")
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	RunService.Heartbeat:Connect(step)
end

return DownService
