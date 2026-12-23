--!strict
--[[
	Small ability HUD for Marrow Lash, bottom right: a slot per input (M1, E, and
	R when the form has a guard) with key hints, four combo pips and a cooldown sweep. Its own ScreenGui so it does
	not touch the foundation HUD. Above them: key hints for the draw and the block, and
	a slim bar of guard strength while blocking or while it refills.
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
local nameLabel: TextLabel
-- by input: "Lash", "Skewer", "Guard"
local slots: { [string]: Frame } = {}
local keys: { [string]: TextLabel } = {}
local cooldowns: { [string]: { shade: Frame, timer: TextLabel } } = {}
local KEYS = { Lash = { "M1", "R2" }, Skewer = { "E", "Y" }, Guard = { "R", "L2" }, Draw = { "Q", "D-DN" }, Block = { "F", "L1" } }
local drawHint: TextLabel
local blockHint: { TextLabel } = {}
local guardBar: Frame
local guardFill: Frame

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
	holder.Size = UDim2.fromOffset(244, 96)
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
	nameLabel = name

	-- small hint above the name: the key that pulls the kagune out or puts it away
	local hint = Instance.new("Frame")
	hint.Name = "Draw"
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.fromOffset(0, -24)
	hint.Size = UDim2.new(1, 0, 0, 18)
	hint.Parent = holder
	local hintRow = Instance.new("UIListLayout")
	hintRow.FillDirection = Enum.FillDirection.Horizontal
	hintRow.HorizontalAlignment = Enum.HorizontalAlignment.Right
	hintRow.VerticalAlignment = Enum.VerticalAlignment.Center
	hintRow.Padding = UDim.new(0, 6)
	hintRow.SortOrder = Enum.SortOrder.LayoutOrder
	hintRow.Parent = hint
	local hintKey = Instance.new("TextLabel")
	hintKey.Name = "Key"
	hintKey.BackgroundColor3 = COLORS.sinew
	hintKey.Size = UDim2.fromOffset(22, 18)
	hintKey.AutomaticSize = Enum.AutomaticSize.X
	hintKey.Font = Enum.Font.GothamBlack
	hintKey.TextSize = 11
	hintKey.TextColor3 = Color3.fromRGB(255, 236, 232)
	hintKey.Parent = hint
	corner(hintKey, 4)
	keys.Draw = hintKey
	drawHint = Instance.new("TextLabel")
	drawHint.Name = "Label"
	drawHint.BackgroundTransparency = 1
	drawHint.AutomaticSize = Enum.AutomaticSize.X
	drawHint.Size = UDim2.fromOffset(0, 18)
	drawHint.LayoutOrder = 1
	drawHint.Font = Enum.Font.GothamBold
	drawHint.TextSize = 11
	drawHint.TextColor3 = Color3.fromRGB(236, 228, 216)
	drawHint.Text = "DRAW KAGUNE"
	drawHint.Parent = hint
	-- the block's key, to the left of it, only while the kagune is out
	local blockKey = hintKey:Clone()
	blockKey.Name = "BlockKey"
	blockKey.LayoutOrder = -2
	keys.Block = blockKey
	local blockLabel = drawHint:Clone()
	blockLabel.Name = "BlockLabel"
	blockLabel.LayoutOrder = -1
	blockLabel.Text = "BLOCK"
	blockHint = { blockKey, blockLabel }
	for _, label in blockHint do
		label.Visible = false
		label.Parent = hint
	end

	guardBar = Instance.new("Frame")
	guardBar.Name = "Guard"
	guardBar.AnchorPoint = Vector2.new(1, 0)
	guardBar.Position = UDim2.new(1, 0, 0, -36)
	guardBar.Size = UDim2.fromOffset(158, 5)
	guardBar.BackgroundColor3 = Color3.fromRGB(14, 12, 16)
	guardBar.BackgroundTransparency = 0.25
	guardBar.BorderSizePixel = 0
	guardBar.Visible = false
	guardBar.Parent = holder
	corner(guardBar, 3)
	guardFill = Instance.new("Frame")
	guardFill.Name = "Fill"
	guardFill.Size = UDim2.fromScale(1, 1)
	guardFill.BorderSizePixel = 0
	guardFill.Parent = guardBar
	corner(guardFill, 3)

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

	for order, input in { "Lash", "Skewer", "Guard" } do
		slots[input], keys[input] = slot(input, input, KEYS[input][1], order)
		slots[input].Parent = row
	end
	slots.Guard.Visible = false

	-- combo pips
	local pipRow = Instance.new("Frame")
	pipRow.BackgroundTransparency = 1
	pipRow.Position = UDim2.new(0, 0, 0, 30)
	pipRow.Size = UDim2.new(1, 0, 0, 10)
	pipRow.ZIndex = 3
	pipRow.Parent = slots.Lash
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

	-- cooldown shades (drain downward)
	for _, input in { "Skewer", "Guard" } do
		local shade = Instance.new("Frame")
		shade.Name = "Cooldown"
		shade.AnchorPoint = Vector2.new(0, 1)
		shade.Position = UDim2.fromScale(0, 1)
		shade.Size = UDim2.fromScale(1, 0)
		shade.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		shade.BackgroundTransparency = 0.35
		shade.BorderSizePixel = 0
		shade.ZIndex = 2
		shade.Parent = slots[input]
		local timer = Instance.new("TextLabel")
		timer.BackgroundTransparency = 1
		timer.Position = UDim2.fromOffset(0, 24)
		timer.Size = UDim2.new(1, 0, 0, 20)
		timer.Font = Enum.Font.GothamBlack
		timer.TextSize = 18
		timer.TextColor3 = Color3.fromRGB(255, 255, 255)
		timer.Text = ""
		timer.ZIndex = 4
		timer.Parent = slots[input]
		cooldowns[input] = { shade = shade, timer = timer }
	end

	local function refreshKeys(pad: boolean)
		for input, label in keys do
			label.Text = KEYS[input][if pad then 2 else 1]
		end
	end
	refreshKeys(UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled)
	UserInputService.LastInputTypeChanged:Connect(function(t)
		refreshKeys(t.Name:find("Gamepad") ~= nil)
	end)
end

--- Name the slots after the moves of a kagune form (shared Combat/Kits).
function Hud.setKit(kit: { name: string, Skewer: string, Guard: string? })
	nameLabel.Text = string.upper(kit.name)
	for input, title in { Lash = if kit.Guard then "Rend" else "Lash", Skewer = kit.Skewer, Guard = kit.Guard or "" } do
		(slots[input]:FindFirstChild("Title") :: TextLabel).Text = string.upper(title)
	end
	slots.Guard.Visible = kit.Guard ~= nil
end

--- What the draw key does next.
function Hud.setDrawn(out: boolean)
	drawHint.Text = if out then "PUT AWAY" else "DRAW KAGUNE"
	for _, label in blockHint do
		label.Visible = out
	end
end

--- Guard strength, 0..1. `broken`: it cannot be raised again yet.
function Hud.setGuard(share: number, shown: boolean, broken: boolean)
	guardBar.Visible = shown
	if shown then
		guardFill.Size = UDim2.fromScale(share, 1)
		guardFill.BackgroundColor3 = if broken then Color3.fromRGB(96, 84, 88) else COLORS.glow
	end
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
	local f = slots[which]
	local s = f:FindFirstChildOfClass("UIStroke")
	if s then
		s.Transparency = 0
		TweenService:Create(s, TweenInfo.new(0.3), { Transparency = 0.55 }):Play()
	end
end

--- remaining, total in seconds
function Hud.setCooldown(which: string, remaining: number, total: number)
	local cd = cooldowns[which]
	if remaining <= 0 then
		if cd.shade.Size.Y.Scale > 0 then
			cd.shade.Size = UDim2.fromScale(1, 0)
			cd.timer.Text = ""
			Hud.pulse(which)
		end
		return
	end
	cd.shade.Size = UDim2.fromScale(1, remaining / total)
	cd.timer.Text = string.format("%.0f", math.ceil(remaining))
end

return Hud
