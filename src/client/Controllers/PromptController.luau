--!strict
-- Draws every ProximityPrompt in the Hollow style, in place of Roblox's default bubble.
-- Prompts with the HuntPrompt attribute are left to HuntController.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Theme = require(Ui:WaitForChild("Theme"))

local C = Theme.Color
local PromptController = {}

local PAD_NAMES = { ButtonX = "X", ButtonY = "Y", ButtonA = "A", ButtonB = "B" }

local function show(prompt: ProximityPrompt, input: Enum.ProximityPromptInputType)
	local bb = Kit.make("BillboardGui", {
		Name = "HollowPrompt",
		Adornee = prompt.Parent,
		AlwaysOnTop = true,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Size = UDim2.fromOffset(260, 44),
		SizeOffset = Vector2.new(prompt.UIOffset.X / 260, prompt.UIOffset.Y / 44),
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	local plate = Kit.make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		AutoButtonColor = false,
		-- only a button on touch: a clickable button would free the camera's mouse
		Active = input == Enum.ProximityPromptInputType.Touch,
		BackgroundColor3 = C.Ink,
		BackgroundTransparency = 1,
		Text = "",
	}, bb)
	-- an ink stroke behind the words, a little wider than they are
	Art.sprite("Bar", { Name = "Ink", Position = UDim2.fromOffset(-10, -4), Size = UDim2.new(1, 34, 1, 8), ImageColor3 = C.Ink, ImageTransparency = 0.15, ZIndex = 0 }, plate)
	local words = Kit.box({ Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X }, plate)
	Kit.make("UIPadding", { PaddingRight = UDim.new(0, 12) }, words)
	Kit.row(words, 10)
	local label = if input == Enum.ProximityPromptInputType.Gamepad
		then PAD_NAMES[prompt.GamepadKeyCode.Name] or prompt.GamepadKeyCode.Name
		elseif input == Enum.ProximityPromptInputType.Touch then "Tap"
		else prompt.KeyboardKeyCode.Name
	local key = Kit.key(label, { LayoutOrder = 1, Size = UDim2.fromOffset(40, 40), TextSize = 20 }, words)
	-- holding fills a red line under the key
	local fill = Kit.make("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, -5, 1, 0), Size = UDim2.fromOffset(0, 5), BackgroundColor3 = C.Red, ZIndex = 2 }, key)
	local action = Kit.text(prompt.ActionText, { LayoutOrder = 2, TextSize = 18, FontFace = Theme.Font.Bold }, words)
	if prompt.ObjectText ~= "" then
		Kit.text(prompt.ObjectText, { LayoutOrder = 3, TextSize = 16, TextColor3 = C.Mute }, words)
	end

	local conns = {
		prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
			action.Text = prompt.ActionText
		end),
		prompt.PromptButtonHoldBegan:Connect(function()
			Kit.tween(fill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.new(1, 10, 0, 5) })
		end),
		prompt.PromptButtonHoldEnded:Connect(function()
			Kit.tween(fill, Theme.Tween.Fast, { Size = UDim2.fromOffset(0, 5) })
		end),
	}
	if input == Enum.ProximityPromptInputType.Touch then
		plate.InputBegan:Connect(function(i: InputObject)
			if i.UserInputType == Enum.UserInputType.Touch then
				prompt:InputHoldBegin()
			end
		end)
		plate.InputEnded:Connect(function(i: InputObject)
			if i.UserInputType == Enum.UserInputType.Touch then
				prompt:InputHoldEnd()
			end
		end)
	end
	prompt.PromptHidden:Once(function()
		for _, c in conns do
			c:Disconnect()
		end
		bb:Destroy()
	end)
end

function PromptController.start()
	ProximityPromptService.PromptShown:Connect(function(prompt, input)
		if prompt:GetAttribute("HuntPrompt") then
			return
		end
		show(prompt, input)
	end)
	-- take every prompt over before it is first shown, or Roblox draws its own bubble too
	local function claim(d: Instance)
		if d:IsA("ProximityPrompt") and d.Style == Enum.ProximityPromptStyle.Default then
			d.Style = Enum.ProximityPromptStyle.Custom
		end
	end
	workspace.DescendantAdded:Connect(claim)
	for _, d in workspace:GetDescendants() do
		claim(d)
	end
end

return PromptController
