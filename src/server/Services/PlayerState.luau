--!strict
-- Server-authoritative per-player state. Values mirror to Player attributes (read them on the
-- client with ReplicatedStorage.Hollow.StateKeys). Keys and ranges live in StateKeys.
--   PlayerState.add(player, "Hunger", 5)
--   PlayerState.changed:Connect(function(player, key, new, old) end)
-- Not persisted yet: a DataStore layer will load/save behind this same API.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local StateKeys = require(Hollow:WaitForChild("StateKeys"))
local Signal = require(Hollow:WaitForChild("Signal"))

local PlayerState = {}
PlayerState.changed = Signal.new() :: Signal.Signal<Player, string, any, any>
PlayerState.loaded = Signal.new() :: Signal.Signal<Player>

local store: { [Player]: { [string]: any } } = {}

local function spec(key: string): StateKeys.Spec
	local s = StateKeys.specs[key]
	assert(s, `PlayerState: unknown key "{key}"`)
	return s
end

local function clean(player: Player, key: string, value: any): any
	local s = spec(key)
	if s.values then
		assert(table.find(s.values, value), `PlayerState: bad value {value} for {key}`)
		return value
	end
	assert(type(value) == "number" and value == value, `PlayerState: {key} needs a number`)
	local hi = s.max
	if s.maxKey then
		hi = PlayerState.get(player, s.maxKey)
	end
	if s.min then
		value = math.max(s.min, value)
	end
	if hi then
		value = math.min(hi, value)
	end
	return value
end

local function ensure(player: Player): { [string]: any }
	local data = store[player]
	if not data then
		data = {}
		for key, s in StateKeys.specs do
			data[key] = s.default
			player:SetAttribute(key, s.default)
		end
		store[player] = data
	end
	return data
end

function PlayerState.get(player: Player, key: string): any
	local data = ensure(player)
	local v = data[key]
	if v == nil then
		return spec(key).default
	end
	return v
end

function PlayerState.set(player: Player, key: string, value: any)
	if player.Parent == nil then
		return
	end
	local data = ensure(player)
	local old = data[key]
	local new = clean(player, key, value)
	if new == old then
		return
	end
	data[key] = new
	-- Stamina changes every frame; replicate whole numbers only, and only when they change.
	if key == "Stamina" then
		local shown = if new > 0 and new < 1 then 1 else math.floor(new + 0.5)
		if player:GetAttribute(key) ~= shown then
			player:SetAttribute(key, shown)
		end
	else
		player:SetAttribute(key, new)
	end
	PlayerState.changed:Fire(player, key, new, old)
	if key == "MaxStamina" and data.Stamina > new then
		PlayerState.set(player, "Stamina", new)
	end
end

function PlayerState.add(player: Player, key: string, delta: number)
	PlayerState.set(player, key, PlayerState.get(player, key) + delta)
end

-- Snapshot for save code / debugging.
function PlayerState.snapshot(player: Player): { [string]: any }
	return table.clone(ensure(player))
end

function PlayerState.init()
	Players.PlayerAdded:Connect(function(p)
		ensure(p)
		PlayerState.loaded:Fire(p)
	end)
	for _, p in Players:GetPlayers() do
		ensure(p)
		PlayerState.loaded:Fire(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		task.defer(function()
			store[p] = nil
		end)
	end)
end

return PlayerState
