--!strict
-- Resolves the foundation modules (PlayerState, Movement, Net) with small fallbacks, so the hunt
-- still runs in a place where the foundation has not landed yet. Contract:
-- /mnt/project-files/foundation/CONTRACT.md (docs/FOUNDATION.md in the repo).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Deps = {}

local function tryRequire(parent: Instance?, name: string): any
	local m = parent and parent:FindFirstChild(name)
	if m and m:IsA("ModuleScript") then
		local ok, res = pcall(require, m)
		if ok then
			return res
		end
		warn("[Hunt] could not require " .. m:GetFullName() .. ": " .. tostring(res))
	end
	return nil
end

local function services(): Instance?
	local h = ServerScriptService:FindFirstChild("Hollow")
	return h and h:FindFirstChild("Services")
end

-- PlayerState ---------------------------------------------------------------------------
local RANGES: { [string]: { number } } = {
	Hunger = { 0, 100 },
	Morality = { -100, 100 },
	Suspicion = { 0, 100 },
}
local fallbackState = {}
function fallbackState.get(player: Player, key: string): any
	return player:GetAttribute(key)
end
function fallbackState.set(player: Player, key: string, value: any)
	local r = RANGES[key]
	if r and type(value) == "number" then
		value = math.clamp(value, r[1], r[2])
	end
	player:SetAttribute(key, value)
end
function fallbackState.add(player: Player, key: string, delta: number)
	local cur = player:GetAttribute(key)
	fallbackState.set(player, key, (type(cur) == "number" and cur or 0) + delta)
end

-- TrainService (apartment/railway thread). Optional: nil when it is not installed.
function Deps.train(): any
	return tryRequire(services(), "TrainService")
end

function Deps.state(): any
	return tryRequire(services(), "PlayerState") or fallbackState
end

-- Movement ------------------------------------------------------------------------------
-- Fallback writes the same replicated attributes the foundation's client controller reads, and
-- also drives the Humanoid directly so a bare place behaves.
local locks: { [Player]: { [string]: boolean } } = {}
local speeds: { [Player]: { [string]: number } } = {}
local fallbackMove = {}
local function applyMove(player: Player)
	local any = false
	for _ in pairs(locks[player] or {}) do
		any = true
	end
	local mult = 1
	for _, m in pairs(speeds[player] or {}) do
		mult *= m
	end
	player:SetAttribute("LockMove", any)
	player:SetAttribute("LockJump", any)
	player:SetAttribute("SpeedMult", mult)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = any and 0 or 16 * mult
		hum.JumpPower = any and 0 or 50
	end
end
function fallbackMove.lock(player: Player, reason: string, _flags: any?)
	locks[player] = locks[player] or {}
	locks[player][reason] = true
	applyMove(player)
end
function fallbackMove.unlock(player: Player, reason: string)
	if locks[player] then
		locks[player][reason] = nil
	end
	applyMove(player)
end
function fallbackMove.setSpeed(player: Player, reason: string, mult: number?)
	speeds[player] = speeds[player] or {}
	speeds[player][reason] = mult
	applyMove(player)
end
Players.PlayerRemoving:Connect(function(p)
	locks[p] = nil
	speeds[p] = nil
end)

function Deps.movement(): any
	return tryRequire(services(), "Movement") or fallbackMove
end

-- Net -----------------------------------------------------------------------------------
-- Same paths as the foundation's Net: ReplicatedStorage.Hollow.Remotes.<ns>.<name>
local function folder(parent: Instance, name: string): Instance
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f :: Instance
end
local fallbackNet = {}
function fallbackNet.event(ns: string, name: string): RemoteEvent
	local dir = folder(folder(folder(ReplicatedStorage, "Hollow"), "Remotes"), ns)
	local ev = dir:FindFirstChild(name)
	if not ev then
		ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = dir
	end
	return ev :: RemoteEvent
end
local calls: { [Player]: { [string]: { number } } } = {}
function fallbackNet.allow(player: Player, key: string, perSecond: number): boolean
	calls[player] = calls[player] or {}
	local now = os.clock()
	local list = calls[player][key] or {}
	local kept = {}
	for _, t in ipairs(list) do
		if now - t < 1 then
			table.insert(kept, t)
		end
	end
	if #kept >= perSecond then
		calls[player][key] = kept
		return false
	end
	table.insert(kept, now)
	calls[player][key] = kept
	return true
end
Players.PlayerRemoving:Connect(function(p)
	calls[p] = nil
end)

function Deps.net(): any
	local h = ReplicatedStorage:FindFirstChild("Hollow")
	return tryRequire(h, "Net") or fallbackNet
end

-- The apartment thread's PrologueService (optional)
function Deps.prologue(): any
	return tryRequire(services(), "PrologueService")
end

return Deps
