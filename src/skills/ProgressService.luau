--!strict
--[[
	Levels, skill points and the skills they bought, and the only thing that is saved for now.
	The trees and every rule about them: shared Combat/SkillTrees.

	  ProgressService.award(player, 150, "Mission")   -- experience for anything; missions should use this
	  ProgressService.levelled:Connect(function(player, level) end)

	Remotes:  Progress.Take(form, id) -> (ok, reason?)     RemoteFunction
	          Progress.Reset(form) -> (ok, reason?)        RemoteFunction, free, not in a fight
	          Progress.Gain -> client (amount, reason, levels gained)
	Attributes of the player: Level, Xp, Skill_<Form> (see SkillTrees), and
	  Progress  "Loading" | "Ready" | "Unsaved"   Unsaved: play goes on, but nothing is kept

	Saving. One key for each player. A server claims it when they join and gives it back when they leave, so
	two servers never write the same player. If loading fails they play on with a fresh start that is NEVER
	written over what is stored; it is tried again in the background, and what they earned meanwhile is added.
	Studio has a store of its own, and works without one when API access is off.

	Studio: set the attribute TestXp on a player, on the server, to give them that much experience.
]]
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Net = require(Hollow:WaitForChild("Net"))
local PvP = require(Hollow:WaitForChild("Combat"):WaitForChild("PvP"))
local Signal = require(Hollow:WaitForChild("Signal"))
local SkillTrees = require(Hollow:WaitForChild("Combat"):WaitForChild("SkillTrees"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DownService = require(script.Parent:WaitForChild("DownService"))
local PvPService = require(script.Parent:WaitForChild("PvPService"))

local ProgressService = {}
ProgressService.levelled = Signal.new() :: Signal.Signal<Player, number>

-- experience for each thing. To level 15 takes about 5,000
local XP = {
	PLAYER = 100, -- beating a player...
	AGAIN = { 1, 0.5, 0.25, 0 }, -- ...and the same one again within AGAIN_TIME, so that two friends cannot farm
	AGAIN_TIME = 600,
	DEVOUR = 30,
	PARTNER = 30, -- the sparring partner
	NPC = 15,
	HUNT = 150, -- the first hunt of the story, once
}

local VERSION = 1
local STORE = if RunService:IsStudio() then "HollowProgress_Studio" else "HollowProgress"
local AUTOSAVE = 60
local STALE = 180 -- a claim this old belongs to a server that is gone
local SERVER = HttpService:GenerateGUID(false)

type Profile = { v: number, level: number, xp: number, skills: { [string]: string }, hunt: boolean? }
type Session = {
	profile: Profile,
	saving: boolean, -- the key is ours to write
	busy: boolean, -- a write is on its way
	gone: boolean,
	wins: { [number]: { times: number, at: number } }, -- by the UserId of who was beaten
}
local sessions: { [Player]: Session } = {}
local store: DataStore? = nil
local gain: RemoteEvent

local function fresh(): Profile
	return { v = VERSION, level = 1, xp = 0, skills = {} }
end

local function keyOf(player: Player): string
	return "player_" .. player.UserId
end

--- What is stored, made safe to use: bad or missing numbers, and skills that the trees no longer have.
local function clean(raw: any): Profile
	local p = fresh()
	if type(raw) ~= "table" then
		return p
	end
	if type(raw.level) == "number" and raw.level == raw.level then
		p.level = math.clamp(math.floor(raw.level), 1, SkillTrees.MAX_LEVEL)
	end
	if type(raw.xp) == "number" and raw.xp == raw.xp then
		p.xp = math.clamp(math.floor(raw.xp), 0, SkillTrees.need(p.level))
	end
	p.hunt = raw.hunt == true or nil
	if type(raw.skills) == "table" then
		for form in SkillTrees.TREES do
			local owned = SkillTrees.mend(form, SkillTrees.parse(form, raw.skills[form]))
			if next(owned) and SkillTrees.spent(form, owned) <= p.level then
				p.skills[form] = SkillTrees.write(owned)
			end
		end
	end
	return p
end

local function show(player: Player, profile: Profile)
	player:SetAttribute("Level", profile.level)
	player:SetAttribute("Xp", profile.xp)
	for form in SkillTrees.TREES do
		player:SetAttribute(SkillTrees.attribute(form), profile.skills[form] or "")
	end
end

-- ------------------------------------------------------------------ the store
type Answer = "ok" | "taken" | "failed"

--- Change what is stored, with retries. `change` returns nil to leave it alone.
local function update(key: string, tries: number, change: (any) -> any): (boolean, any)
	local wait = 1
	for i = 1, tries do
		local ok, result = pcall(function()
			return (store :: DataStore):UpdateAsync(key, change)
		end)
		if ok then
			return true, result
		end
		if i == tries then
			warn(`[Hollow] progress {key}: {result}`)
		else
			task.wait(wait)
			wait *= 2
		end
	end
	return false, nil
end

--- Claim a player's progress for this server and read it.
local function claim(player: Player): (Answer, Profile?)
	local taken = false
	local ok, raw = update(keyOf(player), 3, function(old: any)
		taken = false
		local data = if type(old) == "table" then old else fresh()
		local lock = data.lock
		if type(lock) == "table" and lock.server ~= SERVER and os.time() - (tonumber(lock.at) or 0) < STALE then
			taken = true
			return nil
		end
		data.lock = { server = SERVER, at = os.time() }
		return data
	end)
	if taken then
		return "taken"
	elseif not ok or type(raw) ~= "table" then
		return "failed"
	end
	return "ok", clean(raw)
end

--- Write a player's progress. `leave` gives the key back. False if it could not be written.
local function save(player: Player, session: Session, leave: boolean): boolean
	while session.busy do
		task.wait(0.1)
	end
	if not session.saving or not store then
		return false
	end
	session.busy = true
	local lost = false
	local p = session.profile
	local ok = update(keyOf(player), if leave then 4 else 2, function(old: any)
		local lock = type(old) == "table" and old.lock
		if type(lock) == "table" and lock.server ~= SERVER then
			lost = true -- another server has it now: what it writes is newer
			return nil
		end
		lost = false
		return {
			v = VERSION, level = p.level, xp = p.xp, skills = table.clone(p.skills), hunt = p.hunt,
			lock = if leave then nil else { server = SERVER, at = os.time() },
		}
	end)
	session.busy = false
	if lost then
		session.saving = false
		if player.Parent then
			player:SetAttribute("Progress", "Unsaved")
		end
	end
	if leave then
		session.saving = false
	end
	return ok and not lost
end

-- ------------------------------------------------------------------ experience
local function add(profile: Profile, amount: number): number
	local before = profile.level
	profile.xp += amount
	while profile.level < SkillTrees.MAX_LEVEL and profile.xp >= SkillTrees.need(profile.level) do
		profile.xp -= SkillTrees.need(profile.level)
		profile.level += 1
	end
	if profile.level >= SkillTrees.MAX_LEVEL then
		profile.xp = 0
	end
	return profile.level - before
end

--- Experience up to here from nothing.
local function total(profile: Profile): number
	local sum = profile.xp
	for level = 1, profile.level - 1 do
		sum += SkillTrees.need(level)
	end
	return sum
end

function ProgressService.award(player: Player, amount: number, reason: string)
	local session = sessions[player]
	amount = math.floor(amount)
	if not session or amount <= 0 or amount ~= amount or session.profile.level >= SkillTrees.MAX_LEVEL then
		return
	end
	local levels = add(session.profile, amount)
	show(player, session.profile)
	gain:FireClient(player, amount, reason, levels)
	if levels > 0 then
		ProgressService.levelled:Fire(player, session.profile.level)
	end
end

-- ------------------------------------------------------------------ spending
local function mayChange(player: Player, form: any): (Session?, string?)
	local session = sessions[player]
	if not session or type(form) ~= "string" or not SkillTrees.ours(player, form) then
		return nil, "Not right now."
	elseif player:GetAttribute("Progress") == "Loading" then
		return nil, "Your progress is still loading."
	elseif PvP.inCombat(player) then
		return nil, "Not in a fight."
	end
	return session, nil
end

local function take(player: Player, form: any, id: any): (boolean, string?)
	if not Net.allow(player, "Progress.Take", 5) then
		return false, "Not so fast."
	end
	local session, why = mayChange(player, form)
	if not session or type(id) ~= "string" then
		return false, why or "Not right now."
	end
	local owned = SkillTrees.owned(player, form)
	local ok, reason = SkillTrees.mayTake(form, owned, id, session.profile.level, SkillTrees.points(player))
	if not ok then
		return false, reason
	end
	owned[id] = true
	session.profile.skills[form] = SkillTrees.write(owned)
	show(player, session.profile)
	return true
end

local function reset(player: Player, form: any): (boolean, string?)
	if not Net.allow(player, "Progress.Reset", 2) then
		return false, "Not so fast."
	end
	local session, why = mayChange(player, form)
	if not session then
		return false, why
	end
	session.profile.skills[form] = nil
	show(player, session.profile)
	return true
end

-- ------------------------------------------------------------------ players
local function added(player: Player)
	if sessions[player] then
		return
	end
	local session: Session = { profile = fresh(), saving = false, busy = false, gone = false, wins = {} }
	sessions[player] = session
	show(player, session.profile)
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal("TestXp"):Connect(function()
			local v = player:GetAttribute("TestXp")
			if type(v) == "number" then
				player:SetAttribute("TestXp", nil)
				ProgressService.award(player, v, "Test")
			end
		end)
	end
	if not store then
		player:SetAttribute("Progress", "Unsaved")
		return
	end
	player:SetAttribute("Progress", "Loading")
	-- back in the same server before the last save was through: that one goes first
	for other, old in table.clone(sessions) do
		while other ~= player and other.UserId == player.UserId and sessions[other] == old do
			task.wait(0.1)
		end
	end
	local wait = 3
	for try = 1, 40 do
		local answer, profile = claim(player)
		if answer == "ok" and profile then
			session.saving = true
			if session.gone then
				save(player, { profile = profile, saving = true, busy = false, gone = true, wins = {} }, true) -- give it back as it was
				return
			end
			add(profile, total(session.profile)) -- what they earned while they waited
			profile.hunt = profile.hunt or session.profile.hunt
			session.profile = profile
			player:SetAttribute("Progress", "Ready")
			show(player, profile)
			return
		end
		if session.gone then
			return
		end
		if try == 4 then
			warn(`[Hollow] the progress of {player.Name} could not be loaded ({answer}). Trying on`)
		end
		task.wait(wait)
		wait = math.min(wait * 1.5, 30)
	end
	player:SetAttribute("Progress", "Unsaved")
end

local function removing(player: Player)
	local session = sessions[player]
	if session and not session.gone then
		session.gone = true
		save(player, session, true)
		sessions[player] = nil
	end
end

function ProgressService.init()
	gain = Net.event("Progress", "Gain")
	Net.func("Progress", "Take").OnServerInvoke = take
	Net.func("Progress", "Reset").OnServerInvoke = reset
end

function ProgressService.start()
	local ok, result = pcall(function()
		local s = DataStoreService:GetDataStore(STORE)
		if RunService:IsStudio() then
			s:GetAsync("probe") -- fails when Studio may not use the API
		end
		return s
	end)
	if ok then
		store = result
	else
		warn(`[Hollow] progress is not saved here: {result}`)
	end
	Players.PlayerAdded:Connect(added)
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
	Players.PlayerRemoving:Connect(removing)
	game:BindToClose(function()
		local left = 0
		for player in table.clone(sessions) do
			left += 1
			task.spawn(function()
				removing(player)
				left -= 1
			end)
		end
		local from = os.clock()
		while (left > 0 or next(sessions)) and os.clock() - from < (if RunService:IsStudio() then 5 else 25) do
			task.wait(0.1)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE / 2)
			-- not all at once: each player has a turn of their own
			for player, session in table.clone(sessions) do
				if session.saving and not session.gone then
					task.delay(player.UserId % AUTOSAVE / 2, function()
						if not session.gone then
							save(player, session, false)
						end
					end)
				end
			end
			task.wait(AUTOSAVE / 2)
		end
	end)

	PvPService.beaten:Connect(function(killer, victim)
		local session = sessions[killer]
		if not session or killer == victim then
			return
		end
		local win = session.wins[victim.UserId]
		if not win or os.clock() - win.at > XP.AGAIN_TIME then
			win = { times = 0, at = os.clock() }
			session.wins[victim.UserId] = win
		end
		win.times += 1
		ProgressService.award(killer, XP.PLAYER * XP.AGAIN[math.min(win.times, #XP.AGAIN)], "Fight won")
	end)
	DownService.devoured:Connect(function(eater: Player, _, victimPlayer: Player?)
		local session = sessions[eater]
		local win = session and victimPlayer and session.wins[victimPlayer.UserId]
		if not win or win.times < #XP.AGAIN then
			ProgressService.award(eater, XP.DEVOUR, "Devoured")
		end
	end)
	CombatService.onHit(function(info)
		if info.attackerPlayer and not info.victimPlayer and (info.killed or info.victim:GetAttribute("Downed") == true) then
			local partner = info.victim.Name == "SparringPartner"
			ProgressService.award(info.attackerPlayer, if partner then XP.PARTNER else XP.NPC, if partner then "Sparring" else "Beaten")
		end
	end)
	local function watchHunt(player: Player)
		player:GetAttributeChangedSignal("HuntOutcome"):Connect(function()
			local session = sessions[player]
			if session and player:GetAttribute("HuntOutcome") and player:GetAttribute("Progress") ~= "Loading" and not session.profile.hunt then
				session.profile.hunt = true
				ProgressService.award(player, XP.HUNT, "First hunt")
			end
		end)
	end
	Players.PlayerAdded:Connect(watchHunt)
	for _, player in Players:GetPlayers() do
		watchHunt(player)
	end
end

return ProgressService
