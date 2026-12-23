--!strict
-- HuntService: the prologue's first hunt and the first meeting with the Butcher.
--
-- PrologueStage "Outside" (set by the apartment thread's PrologueService) ->
--   Scent     follow a scent trail into the shrine alley
--   Encounter Mabuchi, a drunk salaryman. Choice: feed (Morality down, fully fed) or spare
--             (Morality up, still hungry -> Larder: scavenge the Butcher's leftovers, half fed)
--   Reveal    the Butcher appears (alley mouth if you fed, drops from the tracks if you scavenged)
--   Chase     Dead by Daylight style: lose him, hide unseen, or climb the stair to the tracks.
--             Two hits and he catches you, weighs you, and lets you go: "too light".
--   Done      PrologueStage "Done"; attributes HuntOutcome (Fed/Spared) and
--             ButcherEncounter (Escaped/Caught) for later story beats.
-- Design note: vault/Design/First hunt and the Butcher.md
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Hunt"):WaitForChild("HuntConfig"))
local Deps = require(script.Deps)
local Ground = require(script.Ground)
local Victim = require(script.Victim)
local Butcher = require(script.Butcher)

local S = Config.Stages

local HuntService = {}

local State: any, Move: any, Net: any
local EventRemote: RemoteEvent
local sessions: { [Player]: any } = {}

local function lineTime(text: string): number
	return math.clamp(1.3 + #text * 0.045, 2.0, 5.0)
end

local function linesTime(lines: { any }): number
	local t = 0
	for _, l in ipairs(lines) do
		t += lineTime(l.text)
	end
	return t
end

-- Session --------------------------------------------------------------------------------
local Session = {}
Session.__index = Session

function Session:fire(kind: string, data: any?)
	if self.player.Parent then
		EventRemote:FireClient(self.player, kind, data)
	end
end

function Session:setStage(stage: string, data: any?)
	self.stage = stage
	self.player:SetAttribute("HuntStage", stage)
	local payload = data or {}
	payload.stage = stage
	self.lastStage = payload
	self:fire("Stage", payload)
end

function Session:say(lines: { any }, focus: Instance?)
	local timed = {}
	for _, l in ipairs(lines) do
		table.insert(timed, { speaker = l.speaker, text = l.text, time = lineTime(l.text) })
	end
	self:fire("Dialogue", { lines = timed, focus = focus })
	task.wait(linesTime(lines) + 0.2)
end

function Session:alive(): boolean
	return self.active and self.player.Parent ~= nil
end

function Session:start()
	local root = Ground.find()
	if not root then
		warn("[Hunt] no hunt ground (Workspace._HeroLab.HuntGround). Run ServerStorage.HollowHuntGround.build().")
		return false
	end
	self.ground = Ground.new(root, self)
	self.runtime = Instance.new("Folder")
	self.runtime.Name = "HuntRuntime_" .. self.player.UserId
	self.runtime.Parent = root
	local seat = self.ground:marker("VictimSeat")
	if not seat then
		warn("[Hunt] VictimSeat marker missing")
		return false
	end
	self.victim = Victim.spawn(seat, self.runtime, self)
	table.insert(self.conns, (self.victim.prompt :: ProximityPrompt).Triggered:Connect(function(player: Player)
		if player == self.player and self.stage == S.Scent then
			task.spawn(function()
				self:encounter()
			end)
		end
	end))
	-- combat (Marrow Lash etc.) can reach him: the first wound before a choice means "feed"
	local lastHealth = self.victim.hum.Health
	table.insert(self.conns, self.victim.hum.HealthChanged:Connect(function(h: number)
		local hurt = h < lastHealth
		lastHealth = h
		if hurt and not self.outcome and (self.stage == S.Scent or self.stage == S.Encounter) then
			task.spawn(function()
				self:feed(0.2)
			end)
		end
	end))
	self.player:SetAttribute("PrologueStage", "Hunt")
	self:setStage(S.Scent, { objective = Config.Objectives.Scent, scent = self.ground:scentPath(), target = self.victim.model })
	return true
end

function Session:encounter()
	self:setStage(S.Encounter, { objective = "" })
	Move.lock(self.player, "Hunt", { move = true, jump = true, sprint = true, dodge = true })
	local char = self.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		-- face him
		local vp = self.victim.root.Position
		hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(vp.X, hrp.Position.Y, vp.Z))
	end
	self:say(Config.Victim.Encounter, self.victim.model)
	if not self:alive() or self.outcome then
		return
	end
	self.awaitingChoice = true
	self:fire("Choice", { choices = Config.Victim.Choices, focus = self.victim.model })
end

function Session:choose(id: string)
	if not self.awaitingChoice or self.stage ~= S.Encounter then
		return
	end
	self.awaitingChoice = false
	if id == "feed" then
		self:feed(1.1)
	else
		self.outcome = "Spared"
		self.victim:shield()
		State.add(self.player, "Morality", Config.Feed.SpareMorality)
		self:fire("Spared")
		self.victim:standUp()
		task.wait(0.6)
		self:say({ Config.Victim.SparedLines[1], Config.Victim.SparedLines[2] }, self.victim.model)
		local home = {}
		for _, n in ipairs({ "VictimExit1", "VictimExit2", "VictimExit3" }) do
			local m = self.ground:marker(n)
			if m then
				table.insert(home, m.Position)
			end
		end
		self.victim:walkHome(home)
		self:say({ Config.Victim.SparedLines[3] })
		if not self:alive() then
			return
		end
		Move.unlock(self.player, "Hunt")
		self:larder()
	end
end

-- The feed branch. Reached from the choice card, or when the player strikes Mabuchi with
-- combat before choosing (that counts as choosing to feed).
function Session:feed(delay: number)
	if self.outcome then
		return
	end
	self.outcome = "Fed"
	self.awaitingChoice = false
	if self.stage ~= S.Encounter then
		self:setStage(S.Encounter, { objective = "" })
	end
	Move.lock(self.player, "Hunt", { move = true, jump = true, sprint = true, dodge = true })
	self:fire("Feed", { target = self.victim.model })
	task.wait(delay)
	self.victim:die()
	State.add(self.player, "Hunger", Config.Feed.KillHunger)
	State.add(self.player, "Morality", Config.Feed.KillMorality)
	State.add(self.player, "Suspicion", Config.Feed.KillSuspicion)
	task.wait(2.2)
	self:say(Config.Victim.FedLines)
	if self:alive() then
		self:reveal("Fed")
	end
end

function Session:larder()
	local spot = self.ground:marker("Larder")
	if not spot then
		self:reveal("Spared")
		return
	end
	local p = Instance.new("ProximityPrompt")
	p.ActionText = "Feed on the scraps"
	p.ObjectText = ""
	p.HoldDuration = 2.2
	p.MaxActivationDistance = 9
	p.RequiresLineOfSight = false
	p.Style = Enum.ProximityPromptStyle.Custom
	p:SetAttribute("HuntPrompt", true)
	p.Parent = spot
	self.larderPrompt = p
	table.insert(self.conns, p.Triggered:Connect(function(player: Player)
		if player == self.player then
			self:eatScraps()
		end
	end))
	local path = {}
	local i = 1
	while true do
		local m = self.ground:marker("LarderScent" .. i)
		if not m then
			break
		end
		table.insert(path, m.Position)
		i += 1
	end
	table.insert(path, spot.Position)
	self:setStage(S.Larder, { objective = Config.Objectives.Larder, scent = path, target = spot })
end

function Session:eatScraps()
	if self.stage ~= S.Larder or not self.larderPrompt then
		return
	end
	self.larderPrompt:Destroy()
	self.larderPrompt = nil
	task.spawn(function()
		Move.lock(self.player, "Hunt", { move = true, jump = true, sprint = true, dodge = true })
		self:fire("Feed", { scraps = true })
		State.add(self.player, "Hunger", Config.Feed.ScrapsHunger)
		task.wait(2.6)
		if self:alive() then
			self:reveal("Spared")
		end
	end)
end

function Session:reveal(kind: string)
	self:setStage(S.Reveal, { objective = "" })
	Move.lock(self.player, "Hunt", { move = true, jump = true, sprint = true, dodge = true })
	local char = self.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	local ctx = {
		player = self.player,
		ground = self.ground,
		onHit = function(hits: number)
			self:onHit(hits)
		end,
		onCaught = function(pulled: boolean)
			task.spawn(function()
				self:caught(pulled)
			end)
		end,
		onLost = function()
			task.spawn(function()
				self:lost()
			end)
		end,
		onEvent = function(k: string, d: any?)
			self:fire(k, d)
		end,
	}
	local lines
	if kind == "Fed" then
		-- he walks in from the alley mouth, backlit by the street
		local m = self.ground:marker("ButcherAlley") :: BasePart
		self.butcher = Butcher.new(ctx, m.CFrame + Vector3.new(0, 5.5, 0), self.runtime)
		self:fire("Reveal", { butcher = self.butcher.model, kind = kind })
		task.wait(0.6)
		self.butcher:walkTo(hrp.Position:Lerp(self.butcher.root.Position, 0.55), 6)
		lines = Config.ButcherLines.RevealFed
	else
		-- he drops from the railway deck beside you
		local m = self.ground:marker("ButcherDrop") :: BasePart
		local mp = m.Position
		local cf = CFrame.lookAt(mp, Vector3.new(hrp.Position.X, mp.Y, hrp.Position.Z))
		self.butcher = Butcher.new(ctx, cf, self.runtime)
		self:fire("Reveal", { butcher = self.butcher.model, kind = kind })
		lines = Config.ButcherLines.RevealSpared
	end
	task.wait(0.8)
	self.butcher:face(hrp.Position)
	self:say(lines, self.butcher.model)
	if not self:alive() then
		return
	end
	self.butcher:roar()
	self:chase()
end

function Session:chase()
	Move.unlock(self.player, "Hunt")
	Move.setSpeed(self.player, "Chase", Config.Player.ChaseSpeedMult)
	self.player:SetAttribute("PrologueStage", "Chase")
	self.ground:enableChase()
	self.butcher:startChase()
	self:setStage(S.Chase, { objective = Config.Objectives.Chase, butcher = self.butcher.model })
	task.spawn(function()
		while self:alive() and self.stage == S.Chase do
			if self.ground:inEscape(self.player) then
				self:escaped()
				return
			end
			task.wait(0.2)
		end
	end)
end

function Session:onHit(hits: number)
	local until_ = workspace:GetServerTimeNow() + Config.Player.HitBurstTime
	self.player:SetAttribute("HuntInjured", true)
	self.player:SetAttribute("HuntBurstUntil", until_)
	Move.setSpeed(self.player, "HuntBurst", Config.Player.HitBurstMult)
	task.delay(Config.Player.HitBurstTime, function()
		Move.setSpeed(self.player, "HuntBurst", nil)
	end)
	self:fire("Hit", { hits = hits, max = Config.Butcher.HitsToCatch })
end

function Session:caught(pulled: boolean)
	if self.stage ~= S.Chase then
		return
	end
	self.stage = "Caught"
	if pulled then
		self.ground:leaveHide(self.player)
	end
	self.ground:disableChase()
	Move.lock(self.player, "Hunt", { move = true, jump = true, sprint = true, dodge = true })
	Move.setSpeed(self.player, "Chase", nil)
	local char = self.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp and self.butcher then
		-- knocked down in front of him
		local bp = self.butcher.root.Position
		local spot = self.ground:clampToGround(bp + self.butcher.root.CFrame.LookVector * 4.5)
		hrp.CFrame = CFrame.lookAt(spot + Vector3.new(0, 3, 0), Vector3.new(bp.X, spot.Y + 3, bp.Z))
		self.butcher:face(spot)
	end
	self:fire("Caught", { butcher = self.butcher and self.butcher.model, pulled = pulled })
	task.wait(1.5)
	self:say(Config.ButcherLines.Caught, self.butcher and self.butcher.model)
	self:fire("Fade", { out = true, time = 1.2 })
	task.wait(1.4)
	if self.butcher then
		self.butcher:destroy()
	end
	local back = Ground.apartmentMarker("FrontStep") or self.ground:marker("CaughtRespawn")
	if hrp and back then
		hrp.CFrame = back.CFrame + Vector3.new(0, 3, 0)
	end
	task.wait(0.6)
	self:fire("Fade", { out = false, time = 1.5 })
	self:finish("Caught")
end

function Session:lost()
	if self.stage ~= S.Chase then
		return
	end
	self:fire("Lost")
	local gu = self.ground:marker("GiveUp")
	self.butcher:leave(gu and gu.Position)
	self:finish("Escaped")
end

function Session:escaped()
	if self.stage ~= S.Chase then
		return
	end
	self.stage = "Escaping"
	local char = self.player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if self.butcher and self.butcher.alive then
		self.butcher.state = "Leaving"
		self.butcher.hum:MoveTo(self.butcher.root.Position)
		if hrp then
			self.butcher:face(hrp.Position)
		end
		self:fire("Escaped", { butcher = self.butcher.model })
		-- a train thunders past the platform between the player and the yard
		local train = Deps.train()
		if train and type(train.dispatch) == "function" then
			local ok, err = pcall(train.dispatch, "S", { passX = 150, passIn = 2.5 })
			if not ok then
				warn("[Hunt] train pass failed: " .. tostring(err))
			end
		end
		task.wait(0.8)
		self:say({ Config.ButcherLines.Escaped }, self.butcher.model)
		local gu = self.ground:marker("GiveUp")
		self.butcher:leave(gu and gu.Position)
	end
	self:finish("Escaped")
end

function Session:finish(result: string)
	self.ground:disableChase()
	Move.unlock(self.player, "Hunt")
	Move.setSpeed(self.player, "Chase", nil)
	Move.setSpeed(self.player, "HuntBurst", nil)
	self.player:SetAttribute("HuntInjured", nil)
	self.player:SetAttribute("HuntOutcome", self.outcome)
	self.player:SetAttribute("ButcherEncounter", result)
	self.player:SetAttribute("PrologueStage", "Done")
	self:setStage(S.Done, { objective = result == "Caught" and Config.Objectives.Caught or Config.Objectives.Escaped, result = result, outcome = self.outcome })
	self.active = false
	for _, c in ipairs(self.conns) do
		c:Disconnect()
	end
	sessions[self.player] = nil
	-- leave the scene as it is for a while, then tidy up
	local ground, runtime, victim = self.ground, self.runtime, self.victim
	task.delay(45, function()
		ground:reset()
		if victim then
			victim:destroy()
		end
		if runtime then
			runtime:Destroy()
		end
	end)
end

function Session:abort()
	self.active = false
	for _, c in ipairs(self.conns) do
		c:Disconnect()
	end
	if self.larderPrompt then
		self.larderPrompt:Destroy()
	end
	if self.ground then
		self.ground:disableChase()
		self.ground:reset()
	end
	if self.butcher then
		self.butcher:destroy()
	end
	if self.victim then
		self.victim:destroy()
	end
	if self.runtime then
		self.runtime:Destroy()
	end
	if self.player.Parent then
		Move.unlock(self.player, "Hunt")
		Move.setSpeed(self.player, "Chase", nil)
		Move.setSpeed(self.player, "HuntBurst", nil)
		self.player:SetAttribute("HuntStage", nil)
		self:fire("Stage", { stage = S.Idle, objective = "" })
	end
	sessions[self.player] = nil
end

-- Public API: begin(player) / stop(player) / session(player) ------------------------------
function HuntService.begin(player: Player): boolean
	if sessions[player] then
		return false
	end
	local s = setmetatable({
		player = player,
		stage = S.Idle,
		active = true,
		conns = {},
		move = Move,
		net = {
			fire = function(p: Player, kind: string, data: any?)
				EventRemote:FireClient(p, kind, data)
			end,
		},
	}, Session)
	sessions[player] = s
	local ok, res = pcall(function()
		return s:start()
	end)
	if not ok or not res then
		if not ok then
			warn("[Hunt] start failed: " .. tostring(res))
		end
		s:abort()
		return false
	end
	-- dying or respawning ends the hunt cleanly
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		table.insert(s.conns, hum.Died:Connect(function()
			s:abort()
		end))
	end
	return true
end

function HuntService.stop(player: Player)
	local s = sessions[player]
	if s then
		s:abort()
	end
end

function HuntService.session(player: Player): any
	return sessions[player]
end

function HuntService.init()
	State = Deps.state()
	Move = Deps.movement()
	Net = Deps.net()
	EventRemote = Net.event("Hunt", "Event")
	local choice: RemoteEvent = Net.event("Hunt", "Choice")
	local sync: RemoteEvent = Net.event("Hunt", "Sync")

	choice.OnServerEvent:Connect(function(player: Player, id: any)
		if not Net.allow(player, "Hunt.Choice", 4) then
			return
		end
		if type(id) ~= "string" or (id ~= "feed" and id ~= "spare") then
			return
		end
		local s = sessions[player]
		if s then
			task.spawn(function()
				s:choose(id)
			end)
		end
	end)
	sync.OnServerEvent:Connect(function(player: Player)
		if not Net.allow(player, "Hunt.Sync", 2) then
			return
		end
		local s = sessions[player]
		if s and s.lastStage then
			EventRemote:FireClient(player, "Stage", s.lastStage)
		end
	end)
end

local function watch(player: Player)
	local function check()
		local st = player:GetAttribute("PrologueStage")
		if (st == "Outside" or player:GetAttribute("HuntDebugStart")) and not sessions[player] and not player:GetAttribute("HuntOutcome") then
			player:SetAttribute("HuntDebugStart", nil)
			task.spawn(HuntService.begin, player)
		end
	end
	player:GetAttributeChangedSignal("PrologueStage"):Connect(check)
	player:GetAttributeChangedSignal("HuntDebugStart"):Connect(check)
	check()
	-- Studio-only QA hook: a server script sets HuntDebugAction to step the hunt without input.
	-- (Player attributes set by a client never replicate to the server, so this can't be abused.)
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal("HuntDebugAction"):Connect(function()
			local action = player:GetAttribute("HuntDebugAction")
			local s = sessions[player]
			if not s or type(action) ~= "string" then
				return
			end
			player:SetAttribute("HuntDebugAction", nil)
			task.spawn(function()
				if action == "approach" and s.stage == S.Scent then
					s:encounter()
				elseif action == "feed" or action == "spare" then
					s:choose(action)
				elseif action == "scraps" then
					s:eatScraps()
				elseif action == "strike" and s.victim then
					s.victim.hum:TakeDamage(10)
				elseif action == "barrier" then
					for _, b in ipairs(s.ground.barriers) do
						if not b.dropped then
							s.ground:dropBarrier(b)
							break
						end
					end
				end
			end)
		end)
	end
end

-- lifecycle (called by ServerScriptService.Hollow.Main after every init)
function HuntService.start()
	for _, p in ipairs(Players:GetPlayers()) do
		watch(p)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(p)
		local s = sessions[p]
		if s then
			s:abort()
		end
	end)
end

return HuntService
