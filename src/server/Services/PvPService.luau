--!strict
--[[
	Who beat whom. CombatService deals the damage; this service keeps the score between players:
	  - spawn safety and who is out of PvP because of the story (shared Combat/PvP)
	  - who is in combat (InFightUntil, read with PvP.inCombat). Leaving the game in a fight counts as a loss
	  - Kills and Deaths (PlayerState), Streak, and the kill feed: PvP.Feed to every client
	      (killer name, victim name, killer UserId, victim UserId, streak, left, devoured)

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
-- `down`: they are lying beaten, so that hit counts however long ago it was. `eaten`: by was the devourer
local lastHit: { [Player]: { by: Player, at: number, down: boolean?, eaten: boolean? } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

--- One real player attacked another: both are in combat for FIGHT_TIME from now.
local function fight(a: Player, v: Player)
	local til = now() + PvP.FIGHT_TIME
	a:SetAttribute("InFightUntil", til)
	v:SetAttribute("InFightUntil", til)
end

local function lost(victim: Player, left: boolean)
	local hit = lastHit[victim]
	lastHit[victim] = nil
	victim:SetAttribute("InFightUntil", 0)
	victim:SetAttribute("Streak", 0)
	if not hit or (not hit.down and now() - hit.at > PvP.FIGHT_TIME) or not hit.by.Parent then
		return
	end
	local killer = hit.by
	local streak = (killer:GetAttribute("Streak") or 0) :: number + 1
	killer:SetAttribute("Streak", streak)
	PlayerState.add(killer, "Kills", 1)
	PlayerState.add(victim, "Deaths", 1)
	feed:FireAllClients(killer.DisplayName, victim.DisplayName, killer.UserId, victim.UserId, streak, left, hit.eaten == true)
	PvPService.beaten:Fire(killer, victim, streak)
end

--- DownService: `victim` went down. Dying or leaving from here on is a loss to whoever put them there.
function PvPService.downed(victim: Player)
	local hit = lastHit[victim]
	if hit and now() - hit.at <= PvP.FIGHT_TIME then
		hit.down = true
	end
end

--- DownService: they got up again. The fight goes on from here.
function PvPService.gotUp(victim: Player)
	local hit = lastHit[victim]
	if hit then
		hit.down, hit.at = nil, now()
	end
end

--- DownService: `by` devoured `victim`, who dies now. The win goes to the one who devoured them.
function PvPService.devoured(victim: Player, by: Player)
	lastHit[victim] = { by = by, at = now(), down = true, eaten = true }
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
			local before = lastHit[v]
			-- the hit that put them down is told here after DownService has heard of it
			local down = v.Character ~= nil and v.Character:GetAttribute("Downed") == true
			lastHit[v] = { by = a, at = now(), down = down or (before and before.down) }
			fight(a, v)
		end
	end)
	CombatService.onParry(function(attacker, victim)
		local a, v = Players:GetPlayerFromCharacter(attacker), Players:GetPlayerFromCharacter(victim)
		if a and v and a ~= v then
			fight(a, v)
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
		local hit = lastHit[player]
		if (PvP.inCombat(player) or (hit and hit.down)) and not closing then
			lost(player, true)
		end
		lastHit[player] = nil
	end)
end

return PvPService
