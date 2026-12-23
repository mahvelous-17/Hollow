--!strict
--[[
	Building blocks for Hollow screens. Everything is laid out in points of a 720 high screen
	inside Kit.root, which scales it to the real one, so offsets are safe on phones and 4K alike.
]]
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Art = require(script.Parent:WaitForChild("Art"))
local State = require(script.Parent:WaitForChild("State"))
local Theme = require(script.Parent:WaitForChild("Theme"))

export type Device = "Keyboard" | "Gamepad" | "Touch"

local Kit = {}

function Kit.make(class: string, props: { [string]: any }, parent: Instance?): any
	local o: any = Instance.new(class)
	if o:IsA("GuiObject") then
		o.BorderSizePixel = 0
	end
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local make = Kit.make

function Kit.tween(o: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local t = TweenService:Create(o, info, goal) -- a newer tween on the same property wins by itself
	t:Play()
	return t
end

function Kit.corner(parent: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

--- A see-through holder.
function Kit.box(props: { [string]: any }, parent: Instance?): Frame
	props.BackgroundTransparency = 1
	return make("Frame", props, parent)
end

function Kit.row(parent: Instance, gap: number, props: { [string]: any }?): UIListLayout
	local all: { [string]: any } = {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, gap),
	}
	for k, v in props or {} do
		all[k] = v
	end
	return make("UIListLayout", all, parent)
end

function Kit.column(parent: Instance, gap: number): UIListLayout
	return make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, gap) }, parent)
end

--- Text that hugs its own width by default. Pass Size and AutomaticSize to change that.
function Kit.text(text: string, props: { [string]: any }, parent: Instance?): TextLabel
	local size = props.TextSize or Theme.Text.Body
	local all: { [string]: any } = {
		BackgroundTransparency = 1,
		FontFace = Theme.Font.Medium,
		TextSize = size,
		TextColor3 = Theme.Color.Paper,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutomaticSize = if props.Size then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, math.ceil(size * 1.2)),
		Text = text,
	}
	for k, v in props do
		all[k] = v
	end
	return make("TextLabel", all, parent)
end

--- A bone key cap. The width follows the label.
function Kit.key(label: string, props: { [string]: any }, parent: Instance?): TextLabel
	local all: { [string]: any } = {
		Name = "Key",
		BackgroundColor3 = Theme.Color.Paper,
		TextColor3 = Theme.Color.Ink,
		FontFace = Theme.Font.Heavy,
		TextSize = Theme.Text.Small,
		TextXAlignment = Enum.TextXAlignment.Center,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(20, 20),
		BackgroundTransparency = 0,
	}
	for k, v in props do
		all[k] = v
	end
	local cap = Kit.text(label, all, parent)
	Kit.corner(cap, 3)
	make("UIStroke", { Color = Theme.Color.Ink, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, cap)
	make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }, cap)
	return cap
end

--- Capitals in the display face, with a soft ink edge so they read over the game.
function Kit.title(text: string, size: number, props: { [string]: any }, parent: Instance?): TextLabel
	props.TextSize = size
	props.FontFace = props.FontFace or Theme.Display
	props.TextStrokeColor3 = Theme.Color.Ink
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.6
	return Kit.text(string.upper(text), props, parent)
end

export type Bar = { frame: Frame, set: (number, boolean?) -> (), tint: (Color3) -> (), fade: (number, TweenInfo?) -> (), share: () -> number }

--- A meter painted with one brush stroke, `w` by `h` points. A second stroke behind it shows
--- what was just lost and catches up after a moment.
function Kit.bar(w: number, h: number, props: { [string]: any }, color: Color3, lagColor: Color3, parent: Instance?): Bar
	props.Size = UDim2.fromOffset(w, h)
	local frame = Kit.box(props, parent)
	local rim = math.clamp(h * 0.18, 2, 4)
	local back = Art.sprite("Bar", { Name = "Back", Position = UDim2.fromOffset(-rim * 2, -rim), Size = UDim2.fromOffset(w + rim * 4, h + rim * 2), ImageColor3 = Theme.Color.Ink, ImageTransparency = 0.12 }, frame)
	local function layer(name: string, tint: Color3, z: number): (Frame, ImageLabel)
		local clip = Kit.box({ Name = name, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, ZIndex = z }, frame)
		return clip, Art.sprite("Bar", { Name = "Stroke", Size = UDim2.fromOffset(w, h), ImageColor3 = tint }, clip)
	end
	local lag, lagStroke = layer("Lag", lagColor, 2)
	local fill, stroke = layer("Fill", color, 3)
	-- wet paint: lit along the top, dark at the foot
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)), ColorSequenceKeypoint.new(0.45, Color3.fromRGB(226, 220, 222)), ColorSequenceKeypoint.new(1, Color3.fromRGB(128, 112, 120)) }) }, stroke)
	local shine = make("Frame", { Name = "Shine", Position = UDim2.fromOffset(h * 0.5, h * 0.2), Size = UDim2.fromOffset(w - h * 2.5, math.max(1, h * 0.09)), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.62, ZIndex = 2 }, fill)
	local shown = 1
	local function set(v: number, instant: boolean?)
		v = math.clamp(v, 0, 1)
		if math.abs(v - shown) < 0.001 and not instant then
			return
		end
		local down = v < shown
		shown = v
		local goal = { Size = UDim2.fromScale(v, 1) }
		if instant then
			Kit.tween(fill, TweenInfo.new(0), goal)
			Kit.tween(lag, TweenInfo.new(0), goal)
			return
		end
		Kit.tween(fill, Theme.Tween.Fast, goal)
		Kit.tween(lag, if down then TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.35) else Theme.Tween.Fast, goal)
	end
	return {
		frame = frame,
		set = set,
		share = function()
			return shown
		end,
		tint = function(c)
			stroke.ImageColor3 = c
		end,
		fade = function(alpha, info)
			if info then
				Kit.tween(back, info, { ImageTransparency = 0.12 + 0.88 * alpha })
				Kit.tween(lagStroke, info, { ImageTransparency = alpha })
				Kit.tween(stroke, info, { ImageTransparency = alpha })
				Kit.tween(shine, info, { BackgroundTransparency = 0.62 + 0.38 * alpha })
			else -- the paint alone, for a pulse
				stroke.ImageTransparency = alpha
			end
		end,
	}
end

export type Tile = { frame: Frame, art: ImageLabel, border: ImageLabel, key: TextLabel, title: TextLabel, set: (string) -> (), dim: (boolean) -> (), pulse: () -> (), cooldown: (number, number) -> () }

--- A painted ability in its bone border: key cap on the lower edge, name beneath, and a shade
--- that drains away with the cooldown.
function Kit.tile(art: string, size: number, key: string, props: { [string]: any }, parent: Instance?): Tile
	props.Size = props.Size or UDim2.fromOffset(size, size + 34)
	local frame = Kit.box(props, parent)
	local face = Kit.box({ Name = "Face", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(size / 2, size / 2), Size = UDim2.fromOffset(size, size) }, frame)
	local pop = make("UIScale", {}, face)
	local burst = Art.sprite("Splash", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.5, 1.5), ImageColor3 = Theme.Color.Red, ImageTransparency = 1 }, face)
	local picture = Art.sprite(art, { Name = "Art", Size = UDim2.fromScale(1, 1), ZIndex = 2 }, face)
	local clip = Kit.box({ Name = "Cooldown", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), ClipsDescendants = true, ZIndex = 3 }, face)
	local shade = Art.sprite(art, { Name = "Shade", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromOffset(size, size), ImageColor3 = Color3.new(), ImageTransparency = 0.22 }, clip)
	local timer = Kit.title("", size * 0.42, { Name = "Timer", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.2, ZIndex = 5 }, face)
	local border = Art.sprite("Frame", { Name = "Border", Size = UDim2.fromScale(1, 1), ZIndex = 4 }, face)
	local cap = Kit.key(key, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, size / 2, 0, size - 2), ZIndex = 6 }, frame)
	local title = Kit.text("", { Name = "Title", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(size / 2, size + 12), Size = UDim2.fromOffset(size + 20, 18), TextSize = Theme.Text.Small, FontFace = Theme.Font.Bold, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeColor3 = Theme.Color.Ink, TextStrokeTransparency = 0.5 }, frame)

	local function pulse()
		pop.Scale = 0.88
		Kit.tween(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		border.ImageColor3 = Theme.Color.RedSoft
		Kit.tween(border, Theme.Tween.Fade, { ImageColor3 = Color3.new(1, 1, 1) })
	end
	local cooling = false
	return {
		frame = frame,
		art = picture,
		border = border,
		key = cap,
		title = title,
		pulse = pulse,
		set = function(name)
			Art.set(picture, name)
			Art.set(shade, name)
		end,
		dim = function(on)
			Kit.tween(picture, Theme.Tween.Move, { ImageColor3 = if on then Color3.fromRGB(78, 74, 82) else Color3.new(1, 1, 1) })
			title.TextTransparency = if on then 0.4 else 0
		end,
		cooldown = function(remaining, total)
			if remaining > 0 then
				cooling = true
				clip.Size = UDim2.fromScale(1, math.clamp(remaining / total, 0, 1))
				timer.Text = tostring(math.ceil(remaining))
			elseif cooling then
				cooling = false
				clip.Size = UDim2.fromScale(1, 0)
				timer.Text = ""
				pulse()
				burst.ImageTransparency = 0.1
				Kit.tween(burst, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { ImageTransparency = 1 })
			end
		end,
	}
end

--- The bone diamond that carries a rank letter.
function Kit.diamond(size: number, props: { [string]: any }, parent: Instance?): (Frame, TextLabel)
	props.Size = UDim2.fromOffset(size, size)
	local holder = Kit.box(props, parent)
	local tilt = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.72, 0.72), Rotation = 45, BackgroundColor3 = Theme.Color.Ink }, holder)
	make("UIStroke", { Color = Theme.Color.Paper, Thickness = 2 }, tilt)
	make("UIStroke", { Color = Theme.Color.Red, Thickness = 1.5 }, make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -8, 1, -8), BackgroundTransparency = 1 }, tilt))
	return holder, Kit.title("", size * 0.46, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 1, ZIndex = 2 }, holder)
end

--- 12500 -> 12,500
function Kit.comma(n: number): string
	local s, done = tostring(math.floor(n)), 0
	repeat
		s, done = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
	until done == 0
	return s
end

function Kit.gui(name: string, order: number, props: { [string]: any }?): ScreenGui
	local all: { [string]: any } = {
		Name = name,
		DisplayOrder = order,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}
	for k, v in props or {} do
		all[k] = v
	end
	return make("ScreenGui", all, Players.LocalPlayer:WaitForChild("PlayerGui"))
end

--- The layout space of a screen: 720 points high on a desktop, a little denser on phones.
function Kit.root(gui: ScreenGui, minScale: number, useHudScale: boolean): Frame
	local root = Kit.box({ Name = "Root", Size = UDim2.fromScale(1, 1) }, gui)
	local scaler = make("UIScale", {}, root)
	local function fit()
		local cam = Workspace.CurrentCamera
		local v = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		local s = math.clamp(math.min(v.X / 1280, v.Y / 720), minScale, 2.5)
		if useHudScale then
			s *= State.settings.HudScale
		end
		scaler.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	local sized: RBXScriptConnection? = nil
	local function watch()
		if sized then
			sized:Disconnect()
		end
		local cam = Workspace.CurrentCamera
		if cam then
			sized = cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
		end
		fit()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watch)
	State.settingChanged:Connect(function(name)
		if name == "HudScale" then
			fit()
		end
	end)
	watch()
	return root
end

function Kit.device(): Device
	local p = UserInputService.PreferredInput
	if p == Enum.PreferredInput.Touch then
		return "Touch"
	elseif p == Enum.PreferredInput.Gamepad then
		return "Gamepad"
	end
	return "Keyboard"
end

--- Calls fn now and whenever the player picks up another input device.
function Kit.onDevice(fn: (Device) -> ())
	fn(Kit.device())
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		fn(Kit.device())
	end)
end

--- Hover, gamepad focus and press feedback for a button: `light(on)` restyles it.
function Kit.button(b: GuiButton, light: (boolean) -> (), activate: () -> ())
	b.AutoButtonColor = false
	b.SelectionImageObject = make("Frame", { BackgroundTransparency = 1 }) -- `light` shows the focus
	local over = false
	local function refresh()
		light(over or GuiService.SelectedObject == b)
	end
	b.MouseEnter:Connect(function()
		over = true
		refresh()
	end)
	b.MouseLeave:Connect(function()
		over = false
		refresh()
	end)
	b.SelectionGained:Connect(refresh)
	b.SelectionLost:Connect(refresh)
	b.Activated:Connect(function()
		activate()
	end)
	refresh()
end

return Kit
