--!strict
-- Every per-player state value. The server (Services.PlayerState) owns them and
-- mirrors them to Player attributes so clients can read and observe them.
-- Adding a key = one line here.
export type Key = "Hunger" | "Morality" | "Suspicion" | "Stamina" | "MaxStamina" | "Money" | "Rating" | "Kills" | "Deaths"

export type Spec = { default: any, min: number?, max: number?, maxKey: string?, values: { string }? }

local StateKeys = {}

StateKeys.RATINGS = { "E", "D", "C", "B", "A", "S", "SS", "SSS" }

StateKeys.specs = {
	Hunger = { default = 20, min = 0, max = 100 }, -- 0 fed, 100 starving
	Morality = { default = 0, min = -100, max = 100 }, -- -100 ruthless, +100 compassionate
	Suspicion = { default = 0, min = 0, max = 100 },
	Stamina = { default = 100, min = 0, maxKey = "MaxStamina" },
	MaxStamina = { default = 100, min = 50, max = 300 },
	Money = { default = 0, min = 0, max = 1e12 },
	Rating = { default = "E", values = StateKeys.RATINGS },
	Kills = { default = 0, min = 0, max = 1e9 }, -- other players only (PvPService)
	Deaths = { default = 0, min = 0, max = 1e9 },
} :: { [string]: Spec }

-- Read a value on either side.
function StateKeys.get(player: Player, key: Key): any
	local v = player:GetAttribute(key)
	if v == nil then
		return StateKeys.specs[key].default
	end
	return v
end

-- Call fn now and on every change. Returns the connection.
function StateKeys.observe(player: Player, key: Key, fn: (any) -> ()): RBXScriptConnection
	fn(StateKeys.get(player, key))
	return player:GetAttributeChangedSignal(key):Connect(function()
		fn(StateKeys.get(player, key))
	end)
end

return StateKeys
