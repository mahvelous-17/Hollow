--!strict
-- Studio only: press P in a playtest to try the next run style. The choice that ships is Config.Movement.RunStyle.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Character = script.Parent:WaitForChild("CharacterController")
local Clips = require(Character:WaitForChild("Clips"))
local Locomotion = require(Character:WaitForChild("Locomotion"))

local RunStyleController = {}

function RunStyleController.start()
	if not RunService:IsStudio() then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "RunStylePicker"
	gui.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, 0.03)
	label.Size = UDim2.fromOffset(330, 30)
	label.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
	label.BackgroundTransparency = 0.3
	label.BorderSizePixel = 0
	label.TextColor3 = Color3.fromRGB(235, 235, 240)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 15
	label.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local names = {}
	for _, style in Clips.styles do
		table.insert(names, style.name)
	end
	table.insert(names, "Previous")
	local function show()
		label.Text = `Run style: {Locomotion.style}   (press P for the next one)`
	end
	show()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.P then
			local at = table.find(names, Locomotion.style) or 0
			Locomotion.style = names[at % #names + 1]
			show()
		end
	end)
end

return RunStyleController
