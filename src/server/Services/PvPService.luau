--!strict
--[[
	Who beat whom. CombatService deals the damage; this service keeps the score between players:
	  - spawn safety and who is out of PvP because of the story (shared Combat/PvP)
	  - who is in a fight (InFightUntil). Leaving the game in a fight counts as a loss
	  - Kills and Deaths (PlayerState), Streak, and the kill feed: PvP.Feed to every client
	      (killer name, victim name, killer UserId, victim UserId, streak, left)

	PvPService.beaten:Connect(function(killer, victim, streak) end)  -- for rewards, rank, missions
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Net = require(Hollow:WaitForChild("Net"))
local PvP = require(Hollow:WaitForChild("Combat"):WaitForChild("PvP"))
local Signal = require(Hollow:WaitForChild("Signal"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))

local PvPService = {}
PvPService.beaten = Signal.new() :: Signal.Signal<Player, Player, number>

local feed: RemoteEvent
-- the last player to hurt each player, until one of them dies
local lastHit: { [Player]: { by: Player, at: number } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function inFight(player: Player): boolean
	local t = player:GetAttribute("InFightUntil")
	return type(t) == "number" and t > now()
end

local function lost(victim: Player, left: boolean)
	local hit = lastHit[victim]
	lastHit[victim] = nil
	victim:SetAttribute("InFightUntil", 0)
	victim:SetAttribute("Streak", 0)
	if not hit or now() - hit.at > PvP.FIGHT_TIME or not hit.by.Parent then
		return
	end
	local killer = hit.by
	local streak = (killer:GetAttribute("Streak") or 0) :: number + 1
	killer:SetAttribute("Streak", streak)
	PlayerState.add(killer, "Kills", 1)
	PlayerState.add(victim, "Deaths", 1)
	feed:FireAllClients(killer.DisplayName, victim.DisplayName, killer.UserId, victim.UserId, streak, left)
	PvPService.beaten:Fire(killer, victim, streak)
end

local function onCharacter(player: Player, char: Model)
	lastHit[player] = nil
	player:SetAttribute("InFightUntil", 0)
	char:SetAttribute("SafeUntil", now() + PvP.SPAWN_SAFE)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if hum then
		hum.Died:Once(function()
			task.defer(lost, player, false) -- after onHit has named the one who did it
		end)
	end
end

local function added(player: Player)
	local function stage()
		local s = player:GetAttribute("PrologueStage")
		player:SetAttribute("PvPSafe", type(s) == "string" and (PvP.SAFE_STAGES :: any)[s] == true)
	end
	player:GetAttributeChangedSignal("PrologueStage"):Connect(stage)
	stage()
	player:SetAttribute("Streak", 0)
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

function PvPService.init()
	feed = Net.event("PvP", "Feed")
	CombatService.onHit(function(info)
		local a, v = info.attackerPlayer, info.victimPlayer
		if a and v and a ~= v then
			local t = now()
			lastHit[v] = { by = a, at = t }
			a:SetAttribute("InFightUntil", t + PvP.FIGHT_TIME)
			v:SetAttribute("InFightUntil", t + PvP.FIGHT_TIME)
		end
	end)
end

function PvPService.start()
	local closing = false -- a server that shuts down is nobody's loss
	game:BindToClose(function()
		closing = true
	end)
	Players.PlayerAdded:Connect(added)
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if inFight(player) and not closing then
			lost(player, true)
		end
		lastHit[player] = nil
	end)
end

return PvPService
