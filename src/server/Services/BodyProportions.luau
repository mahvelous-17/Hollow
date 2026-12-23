--!strict
-- Gives every player human proportions: longer legs, narrower shoulders, a smaller head. Clothes, hair and
-- accessories stay the player's own. The recorded movement is made for a body shaped like this.
-- Settings are in Config.Body; Enabled = false gives players their own proportions back.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Config"))
local BODY = Config.Body

local BodyProportions = {}

local function shape(character: Model)
	local hum = character:WaitForChild("Humanoid", 10)
	if not hum or (hum :: Humanoid).RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	for name, value in BODY.Scales do
		local scale = hum:WaitForChild(name, 5)
		if scale and scale:IsA("NumberValue") then
			scale.Value = value
		end
	end
end

function BodyProportions.start()
	if not BODY.Enabled then
		return
	end
	local function watch(player: Player)
		player.CharacterAppearanceLoaded:Connect(shape)
		if player.Character and player:HasAppearanceLoaded() then
			task.spawn(shape, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return BodyProportions
