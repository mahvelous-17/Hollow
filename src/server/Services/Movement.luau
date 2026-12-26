--!strict
-- Server side of sprint, dodge and stamina, plus movement locks for other systems.
--   Movement.lock(player, "Intro")                          -- lock everything
--   Movement.lock(player, "Combat", { sprint = true })
--   Movement.unlock(player, "Combat")
--   Movement.setSpeed(player, "Hunger", 0.85)                -- nil clears
--   Movement.spend(player, amount)                          -- false when stamina runs out
-- The client predicts sprint and dodge for responsiveness; the server owns stamina, cooldowns,
-- i-frames and the replicated character attributes (Sprinting, Dodging, IFrameUntil, and DodgeKind,
-- DodgeDir and DodgeStart, which other clients use to draw the roll).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Net = require(Hollow:WaitForChild("Net"))
local Config = require(Hollow:WaitForChild("Config"))
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local Signal = require(Hollow:WaitForChild("Signal"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))

local M = Config.Movement
local DODGES = Config.Dodges

export type LockSpec = { move: boolean?, jump: boolean?, sprint: boolean?, dodge: boolean? }

type PState = {
	locks: { [string]: LockSpec },
	speeds: { [string]: number },
	sprinting: boolean,
	exhausted: boolean,
	lastUse: number,
	lastDodge: number,
	dodgeCooldown: number,
}

local Movement = {}
Movement.dodged = Signal.new() :: Signal.Signal<Player, Vector3>

local states: { [Player]: PState } = {}

local function st(player: Player): PState
	local s = states[player]
	if not s then
		s = { locks = {}, speeds = {}, sprinting = false, exhausted = false, lastUse = 0, lastDodge = -math.huge, dodgeCooldown = 0 }
		states[player] = s
	end
	return s
end

local function publishLocks(player: Player)
	local s = st(player)
	local flags = { move = false, jump = false, sprint = false, dodge = false }
	for _, spec in s.locks do
		for k in flags do
			if (spec :: any)[k] then
				flags[k] = true
			end
		end
	end
	player:SetAttribute("LockMove", flags.move)
	player:SetAttribute("LockJump", flags.jump)
	player:SetAttribute("LockSprint", flags.sprint or flags.move)
	player:SetAttribute("LockDodge", flags.dodge or flags.move)
	local mult = 1
	for _, m in s.speeds do
		mult *= m
	end
	player:SetAttribute("SpeedMult", mult)
	if (flags.sprint or flags.move) and s.sprinting then
		Movement._setSprinting(player, false)
	end
end

function Movement.lock(player: Player, reason: string, spec: LockSpec?)
	st(player).locks[reason] = spec or { move = true, jump = true, sprint = true, dodge = true }
	publishLocks(player)
end

function Movement.unlock(player: Player, reason: string)
	st(player).locks[reason] = nil
	publishLocks(player)
end

function Movement.isLocked(player: Player, what: "move" | "jump" | "sprint" | "dodge"): boolean
	local attr = ({ move = "LockMove", jump = "LockJump", sprint = "LockSprint", dodge = "LockDodge" })[what]
	return player:GetAttribute(attr) == true
end

function Movement.setSpeed(player: Player, reason: string, multiplier: number?)
	assert(multiplier == nil or (type(multiplier) == "number" and multiplier >= 0), "bad multiplier")
	st(player).speeds[reason] = multiplier
	publishLocks(player)
end

--- Take stamina for something that goes on for a while (flying). Returns false when it runs out,
--- which also winds the player: they must recover before they can sprint again.
function Movement.spend(player: Player, amount: number): boolean
	local s = st(player)
	s.lastUse = os.clock()
	local left = PlayerState.get(player, "Stamina") - amount
	PlayerState.set(player, "Stamina", math.max(left, 0))
	if left <= 0 then
		s.exhausted = true
	end
	return left > 0
end

function Movement.isSprinting(player: Player): boolean
	return st(player).sprinting
end

function Movement._setSprinting(player: Player, on: boolean)
	local s = st(player)
	s.sprinting = on
	local char = player.Character
	if char then
		char:SetAttribute("Sprinting", on)
	end
end

local function onSprint(player: Player, on: any)
	if type(on) ~= "boolean" or not Net.allow(player, "Movement.Sprint", 10, 20) then
		return
	end
	local s = st(player)
	if on then
		if s.exhausted or Movement.isLocked(player, "sprint") or not CharacterState.canAct(player.Character) then
			-- tell the client it was refused so it stops predicting
			Net.event("Movement", "SprintDenied"):FireClient(player)
			return
		end
	end
	Movement._setSprinting(player, on)
end

local function onDodge(player: Player, dir: any, kind: any)
	if not Net.allow(player, "Movement.Dodge", 4, 2) then
		return
	end
	if not Net.isVector3(dir) or type(kind) ~= "string" then
		return
	end
	local spec = DODGES[kind]
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if not spec or flat.Magnitude < 0.01 then
		return
	end
	flat = flat.Unit
	local char = player.Character
	local s = st(player)
	local now = os.clock()
	local stamina = PlayerState.get(player, "Stamina")
	-- small grace on the cooldown for network jitter
	if
		not CharacterState.canDodge(char, 0.12) -- the same leeway combat gives its next attack
		or Movement.isLocked(player, "dodge")
		or now - s.lastDodge < s.dodgeCooldown * 0.85
		or stamina < spec.Cost
	then
		Net.event("Movement", "DodgeDenied"):FireClient(player)
		return
	end
	assert(char)
	s.lastDodge = now
	s.dodgeCooldown = spec.Cooldown
	s.lastUse = now
	PlayerState.add(player, "Stamina", -spec.Cost)
	local t = workspace:GetServerTimeNow()
	char:SetAttribute("DodgeKind", kind)
	char:SetAttribute("DodgeDir", flat)
	char:SetAttribute("DodgeStart", t) -- last: observers read the two above when this changes
	char:SetAttribute("Dodging", true)
	local safe = char:GetAttribute("IFrameUntil") -- breaking free of a string gives longer safety than a dodge
	char:SetAttribute("IFrameUntil", math.max(if type(safe) == "number" then safe else 0, t + spec.IFrames))
	Movement.dodged:Fire(player, flat)
	-- Dodging ends with the i-frames: Combat treats it as invulnerable, and an attack may cancel the rest
	task.delay(spec.IFrames, function()
		if char.Parent and char:GetAttribute("DodgeStart") == t then
			char:SetAttribute("Dodging", false)
		end
	end)
end

local function onCharacter(player: Player, char: Model)
	local s = st(player)
	s.sprinting = false
	s.exhausted = false
	char:SetAttribute("Sprinting", false)
	char:SetAttribute("Dodging", false)
	char:SetAttribute("IFrameUntil", 0)
	PlayerState.set(player, "Stamina", PlayerState.get(player, "MaxStamina"))
end

function Movement.init()
	Net.event("Movement", "Sprint").OnServerEvent:Connect(onSprint)
	Net.event("Movement", "Dodge").OnServerEvent:Connect(onDodge)
	Net.event("Movement", "SprintDenied")
	Net.event("Movement", "DodgeDenied")

	local function added(p: Player)
		st(p)
		publishLocks(p)
		p.CharacterAdded:Connect(function(c)
			onCharacter(p, c)
		end)
		if p.Character then
			onCharacter(p, p.Character)
		end
	end
	Players.PlayerAdded:Connect(added)
	for _, p in Players:GetPlayers() do
		added(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		task.defer(function() -- others may still unlock while the character goes
			states[p] = nil
		end)
	end)
end

function Movement.start()
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for player, s in states do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then
				continue
			end
			local stamina = PlayerState.get(player, "Stamina")
			local maxS = PlayerState.get(player, "MaxStamina")
			local v = root.AssemblyLinearVelocity
			local moving = Vector2.new(v.X, v.Z).Magnitude > 3
			if s.sprinting and moving then
				s.lastUse = now
				stamina -= M.SprintDrain * dt
				if stamina <= 0 then
					stamina = 0
					s.exhausted = true
					Movement._setSprinting(player, false)
					Net.event("Movement", "SprintDenied"):FireClient(player)
				end
				PlayerState.set(player, "Stamina", stamina)
			elseif stamina < maxS and now - s.lastUse >= (if s.exhausted then M.ExhaustedRegenDelay else M.RegenDelay) then
				PlayerState.set(player, "Stamina", stamina + M.StaminaRegen * dt)
			end
			if s.exhausted and PlayerState.get(player, "Stamina") >= M.SprintMinToStart then
				s.exhausted = false
			end
			player:SetAttribute("Exhausted", s.exhausted)
		end
	end)
end

return Movement
