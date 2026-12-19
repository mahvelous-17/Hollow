--!strict
--[[
	Small ability HUD for Marrow Lash, bottom right: two slots (Lash, Skewer) with
	key hints, four combo pips and a cooldown sweep. Its own ScreenGui so it does
	not touch the foundation HUD.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MarrowLash = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MarrowLash"))
local COLORS = MarrowLash.Colors

local Hud = {}

local gui: ScreenGui
local pips: { Frame } = {}
local skewerShade: Frame
local skewerTimer: TextLabel
local lashSlot: Frame
local skewerSlot: Frame
local lashKey: TextLabel
local skewerKey: TextLabel

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function slot(name: string, title: string, key: string, order: number): (Frame, TextLabel)
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromOffset(74, 74)
	f.BackgroundColor3 = Color3.fromRGB(14, 12, 16)
	f.BackgroundTransparency = 0.25
	f.LayoutOrder = order
	f.ClipsDescendants = true
	corner(f, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.glow
	stroke.Transparency = 0.55
	stroke.Thickness = 1.5
	stroke.Parent = f

	local t = Instance.new("TextLabel")
	t.Name = "Title"
	t.BackgroundTransparency = 1
	t.Position = UDim2.new(0, 0, 1, -22)
	t.Size = UDim2.new(1, 0, 0, 16)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 11
	t.TextColor3 = Color3.fromRGB(236, 228, 216)
	t.Text = string.upper(title)
	t.ZIndex = 3
	t.Parent = f

	local k = Instance.new("TextLabel")
	k.Name = "Key"
	k.BackgroundColor3 = COLORS.sinew
	k.Position = UDim2.fromOffset(6, 6)
	k.Size = UDim2.fromOffset(26, 18)
	k.Font = Enum.Font.GothamBlack
	k.TextSize = 11
	k.TextColor3 = Color3.fromRGB(255, 236, 232)
	k.Text = key
	k.ZIndex = 3
	corner(k, 4)
	k.Parent = f
	return f, k
end

function Hud.init()
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "HollowCombatHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = pg

	local holder = Instance.new("Frame")
	holder.Name = "Abilities"
	holder.AnchorPoint = Vector2.new(1, 1)
	holder.Position = UDim2.new(1, -24, 1, -24)
	holder.Size = UDim2.fromOffset(160, 96)
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 14)
	name.Font = Enum.Font.GothamBold
	name.TextSize = 12
	name.TextXAlignment = Enum.TextXAlignment.Right
	name.TextColor3 = COLORS.glow
	name.Text = string.upper(MarrowLash.ABILITY_NAME)
	name.Parent = holder

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(0, 20)
	row.Size = UDim2.new(1, 0, 0, 74)
	row.Parent = holder
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	lashSlot, lashKey = slot("Lash", "Lash", "M1", 1)
	lashSlot.Parent = row
	skewerSlot, skewerKey = slot("Skewer", "Skewer", "E", 2)
	skewerSlot.Parent = row

	-- combo pips
	local pipRow = Instance.new("Frame")
	pipRow.BackgroundTransparency = 1
	pipRow.Position = UDim2.new(0, 0, 0, 30)
	pipRow.Size = UDim2.new(1, 0, 0, 10)
	pipRow.ZIndex = 3
	pipRow.Parent = lashSlot
	local pl = Instance.new("UIListLayout")
	pl.FillDirection = Enum.FillDirection.Horizontal
	pl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	pl.Padding = UDim.new(0, 5)
	pl.Parent = pipRow
	for i = 1, 4 do
		local p = Instance.new("Frame")
		p.Size = UDim2.fromOffset(8, 8)
		p.Rotation = 45
		p.BackgroundColor3 = Color3.fromRGB(70, 60, 64)
		p.BorderSizePixel = 0
		p.ZIndex = 3
		p.Parent = pipRow
		pips[i] = p
	end

	-- cooldown shade (drains downward)
	skewerShade = Instance.new("Frame")
	skewerShade.Name = "Cooldown"
	skewerShade.AnchorPoint = Vector2.new(0, 1)
	skewerShade.Position = UDim2.fromScale(0, 1)
	skewerShade.Size = UDim2.fromScale(1, 0)
	skewerShade.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	skewerShade.BackgroundTransparency = 0.35
	skewerShade.BorderSizePixel = 0
	skewerShade.ZIndex = 2
	skewerShade.Parent = skewerSlot
	skewerTimer = Instance.new("TextLabel")
	skewerTimer.BackgroundTransparency = 1
	skewerTimer.Position = UDim2.fromOffset(0, 24)
	skewerTimer.Size = UDim2.new(1, 0, 0, 20)
	skewerTimer.Font = Enum.Font.GothamBlack
	skewerTimer.TextSize = 18
	skewerTimer.TextColor3 = Color3.fromRGB(255, 255, 255)
	skewerTimer.Text = ""
	skewerTimer.ZIndex = 4
	skewerTimer.Parent = skewerSlot

	local function refreshKeys()
		local pad = UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled
		lashKey.Text = if pad then "R2" else "M1"
		skewerKey.Text = if pad then "Y" else "E"
	end
	refreshKeys()
	UserInputService.LastInputTypeChanged:Connect(function(t)
		local pad = t.Name:find("Gamepad") ~= nil
		lashKey.Text = if pad then "R2" else "M1"
		skewerKey.Text = if pad then "Y" else "E"
	end)
end

--- idx = last lash in the chain (0..4)
function Hud.setCombo(idx: number)
	for i, p in pips do
		local on = i <= idx
		p.BackgroundColor3 = if on then COLORS.glow else Color3.fromRGB(70, 60, 64)
		if on and i == idx then
			p.Size = UDim2.fromOffset(12, 12)
			TweenService:Create(p, TweenInfo.new(0.15), { Size = UDim2.fromOffset(8, 8) }):Play()
		end
	end
end

function Hud.pulse(which: string)
	local f = if which == "Skewer" then skewerSlot else lashSlot
	local s = f:FindFirstChildOfClass("UIStroke")
	if s then
		s.Transparency = 0
		TweenService:Create(s, TweenInfo.new(0.3), { Transparency = 0.55 }):Play()
	end
end

--- remaining, total in seconds
function Hud.setSkewerCooldown(remaining: number, total: number)
	if remaining <= 0 then
		if skewerShade.Size.Y.Scale > 0 then
			skewerShade.Size = UDim2.fromScale(1, 0)
			skewerTimer.Text = ""
			Hud.pulse("Skewer")
		end
		return
	end
	skewerShade.Size = UDim2.fromScale(1, remaining / total)
	skewerTimer.Text = string.format("%.0f", math.ceil(remaining))
end

return Hud
