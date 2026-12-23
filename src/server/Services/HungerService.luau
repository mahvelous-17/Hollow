--!strict
-- HungerService: the basic ghoul hunger loop (server-authoritative; value lives in PlayerState "Hunger",
-- 0 = fed .. 100 = starving).
--  * Hunger rises over time while the player is awake (not during the wake-up cutscene).
--  * >= STARVING: walk speed multiplier (Movement "Hunger") and, at 100, slow health loss to a floor.
--  * Human food never helps (see PrologueService fridge). Feeding is other systems' job:
--    PlayerState.add(player, "Hunger", -amount).
-- Client feedback (growls, heartbeat, vision pulse) is HungerController, driven by the attribute.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(ReplicatedStorage.Hollow.Prologue.Settings)
local PlayerState = require(script.Parent.PlayerState)
local Movement = require(script.Parent.Movement)

local HungerService = {}
local H = Settings.HUNGER

local slowed: { [Player]: boolean } = {}

local function applyEffects(player: Player, hunger: number)
	local wantSlow = hunger >= H.STARVING
	if wantSlow ~= (slowed[player] == true) then
		slowed[player] = wantSlow or nil
		Movement.setSpeed(player, "Hunger", wantSlow and H.SLOW_MULT or nil)
	end
end

function HungerService.init()
	PlayerState.changed:Connect(function(player: Player, key: string, new: any)
		if key == "Hunger" and typeof(new) == "number" then
			applyEffects(player, new)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		slowed[p] = nil
	end)
end

function HungerService.start()
	local perTick = H.DRAIN_PER_MIN * H.TICK / 60
	while true do
		task.wait(H.TICK)
		for _, player in ipairs(Players:GetPlayers()) do
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 and player:GetAttribute("PrologueStage") ~= "Intro" then
				PlayerState.add(player, "Hunger", perTick)
				local hunger = PlayerState.get(player, "Hunger") :: number
				if hunger >= 100 and hum.Health > H.STARVE_FLOOR then
					hum.Health = math.max(H.STARVE_FLOOR, hum.Health - H.STARVE_DAMAGE)
				end
			end
		end
	end
end

return HungerService
