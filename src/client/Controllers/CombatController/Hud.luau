--!strict
--[[
	Ability HUD, bottom right: painted tiles for block and draw (small), E, R when the form has a
	guard, and the attack (largest, with four combo marks), under the kagune's name. Guard strength
	shows at the bottom centre, above stamina.
	On touch the tiles are hidden: TouchController puts the same state on the touch buttons.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MarrowLash = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MarrowLash"))
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))

local C = Theme.Color

local Hud = {}

local holder: Frame
local nameLabel: TextLabel
local underline: ImageLabel
-- by input: "Lash", "Skewer", "Guard", "Draw", "Block"
local tiles: { [string]: Kit.Tile } = {}
local pips: { Frame } = {}
local switchKey: TextLabel
local fly: { holder: Frame, key: TextLabel, label: TextLabel }
local KEYS = {
	Lash = { "M1", "R2" },
	Skewer = { "E", "Y" },
	Guard = { "R", "L2" },
	Draw = { "1", "D-pad ↓" },
	Block = { "F", "L1" },
	Form = { "G", "D-pad ↑" },
	Fly = { "T", "D-pad ←" },
}
local guard: { holder: Frame, bar: Kit.Bar, label: TextLabel }

function Hud.init()
	local gui = Kit.gui("HollowCombatHUD", 4)
	local root = Kit.root(gui, 0.72, true)

	holder = Kit.box({ Name = "Abilities", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -30, 1, -18), Size = UDim2.fromOffset(460, 196) }, root)
	Art.sprite("Panel", { Name = "Wash", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 34, 1, 0), Size = UDim2.fromOffset(500, 150), Rotation = 180, ImageColor3 = C.Ink, ImageTransparency = 0.3 }, holder)

	underline = Art.sprite("Line", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 8, 0, 21), Size = UDim2.fromOffset(230, 16), Rotation = 180, ImageColor3 = C.Red }, holder)
	nameLabel = Kit.title(MarrowLash.ABILITY_NAME, 30, { Name = "Kagune", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, -8), Size = UDim2.fromOffset(0, 36), AutomaticSize = Enum.AutomaticSize.X, TextXAlignment = Enum.TextXAlignment.Right }, holder)
	local switch = Kit.box({ Name = "Switch", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -236, 0, 6), Size = UDim2.fromOffset(120, 20) }, holder)
	Kit.row(switch, 6, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	switchKey = Kit.key(KEYS.Form[1], { LayoutOrder = 1 }, switch)
	Kit.text("Switch", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextSize = Theme.Text.Small, FontFace = Theme.Font.Bold, TextStrokeTransparency = 0.5 }, switch)

	local flyHint = Kit.box({ Name = "Fly", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -350, 0, 6), Size = UDim2.fromOffset(110, 20), Visible = false }, holder)
	Kit.row(flyHint, 6, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	local flyKey = Kit.key(KEYS.Fly[1], { LayoutOrder = 1 }, flyHint)
	local flyLabel = Kit.text("Fly", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextSize = Theme.Text.Small, FontFace = Theme.Font.Bold, TextStrokeTransparency = 0.5 }, flyHint)
	fly = { holder = flyHint, key = flyKey, label = flyLabel }

	local row = Kit.box({ Name = "Tiles", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 134) }, holder)
	Kit.row(row, 12, { HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom })
	for order, spec in { { "Block", 52 }, { "Draw", 52 }, { "Skewer", 76 }, { "Guard", 76 }, { "Lash", 98 } } :: { { any } } do
		local input = spec[1]
		local art = if Art.has(input) then input else "Carapace"
		tiles[input] = Kit.tile(art, spec[2], KEYS[input][1], { Name = input, LayoutOrder = order }, row)
	end
	tiles.Block.title.Text = "Block"
	tiles.Guard.frame.Visible = false

	-- combo marks over the attack: slanted cuts that fill with blood
	local marks = Kit.box({ Name = "Combo", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(52, -5), Size = UDim2.fromOffset(84, 8) }, tiles.Lash.frame)
	Kit.row(marks, 5, { HorizontalAlignment = Enum.HorizontalAlignment.Center })
	for i = 1, 4 do
		local cut = Kit.box({ LayoutOrder = i, Size = UDim2.fromOffset(16, 8) }, marks)
		pips[i] = Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(17, 5), Rotation = -24, BackgroundColor3 = C.InkSoft }, cut)
		Kit.make("UIStroke", { Color = C.Ink, Thickness = 1.5 }, pips[i])
	end

	local g = Kit.box({ Name = "Guard", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -56), Size = UDim2.fromOffset(300, 36), Visible = false }, root)
	guard = {
		holder = g,
		label = Kit.title("Guard", 18, { Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center }, g),
		bar = Kit.bar(300, 12, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1) }, C.Paper, C.Red, g),
	}

	Kit.onDevice(function(device)
		local pad = if device == "Gamepad" then 2 else 1
		for input, tile in tiles do
			tile.key.Text = KEYS[input][pad]
		end
		switchKey.Text = KEYS.Form[pad]
		fly.key.Text = KEYS.Fly[pad]
		holder.Visible = device ~= "Touch"
	end)
	State.menuChanged:Connect(function(open)
		root.Visible = not open
	end)
	Hud.setDrawn(false)
end

--- Name the tiles after the moves of a kagune form (shared Combat/Kits).
function Hud.setKit(kit: { name: string, Skewer: string, Guard: string?, flies: boolean?, lash: string? })
	fly.holder.Visible = kit.flies == true
	nameLabel.Text = string.upper(kit.name)
	local titles: { [string]: string } = { Lash = kit.lash or (if kit.Guard then "Rend" else "Lash"), Skewer = kit.Skewer, Guard = kit.Guard or "" }
	for input, title in titles do
		local t = tiles[input]
		t.title.Text = title
		if Art.has(title) then
			t.set(title)
		end
	end
	tiles.Guard.frame.Visible = kit.Guard ~= nil
	underline.Size = UDim2.fromOffset(40, 16)
	Kit.tween(underline, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(230, 16) })
	Hud.setDrawn(State.drawn)
end

--- In combat with another player the wings are grounded: the hint is dimmed.
function Hud.setGrounded(on: boolean)
	fly.key.BackgroundTransparency = if on then 0.6 else 0
	fly.label.TextColor3 = if on then C.Mute else C.Paper
end

--- Whether the kagune is out. While it is away the moves do nothing, so they are dimmed.
function Hud.setDrawn(out: boolean)
	State.drawn = out
	tiles.Draw.title.Text = if out then "Sheathe" else "Draw"
	for input, t in tiles do
		if input ~= "Draw" then
			t.dim(not out)
		end
	end
end

--- Guard strength, 0..1. `broken`: it cannot be raised again yet.
function Hud.setGuard(share: number, shown: boolean, broken: boolean)
	if guard.holder.Visible ~= shown then
		guard.holder.Visible = shown
		guard.bar.set(share, true)
	end
	if not shown then
		return
	end
	guard.bar.set(share)
	guard.bar.tint(if broken then C.Red elseif share < 0.35 then C.Amber else C.Paper)
	guard.label.Text = if broken then "GUARD BROKEN" else "GUARD"
	guard.label.TextColor3 = if broken then C.RedSoft else C.Paper
end

--- idx = last lash in the chain (0..4)
function Hud.setCombo(idx: number)
	for i, p in pips do
		p.BackgroundColor3 = if i <= idx then C.Red else C.InkSoft
	end
end

function Hud.pulse(which: string)
	tiles[which].pulse()
end

--- remaining, total in seconds
function Hud.setCooldown(which: string, remaining: number, total: number)
	State.cooldowns[which] = { remaining = math.max(remaining, 0), total = total }
	tiles[which].cooldown(remaining, total)
end

return Hud
