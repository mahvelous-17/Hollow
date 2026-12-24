--!strict
--[[
	The game menu (M, D-pad right, or the Menu button on touch). Full screen: page names on the
	left with a brush stroke behind the open one, the page in the middle, and the player's own
	character on the right in front of the crimson circle, with the page's name in brush lettering.
	Pages live in Pages.luau; add one by adding a line to PAGES, a builder there and a word in Art.
	The game keeps running behind it, so opening the menu never pauses a fight.
]]
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Icons = require(Ui:WaitForChild("Icons"))
local Kit = require(Ui:WaitForChild("Kit"))
local Portrait = require(Ui:WaitForChild("Portrait"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))
local Pages = require(script:WaitForChild("Pages"))

local player = Players.LocalPlayer
local C, T = Theme.Color, Theme.Text

local MenuController = {}

local PAGES = { "Status", "Kagune", "Controls", "Settings" }
local NAV_X, NAV_W, NAV_H = 40, 250, 58
local BODY_X = 336 -- where the page starts
local BODY_W = 540

type Tab = { button: TextButton, sweep: Frame, label: TextLabel }

local gui: ScreenGui
local stage: Frame -- everything that slides in
local scene: Frame -- the circle, the character and the lettering
local lettering: ImageLabel
local tabs: { Tab } = {}
local bodies: { ScrollingFrame } = {}
local blur: BlurEffect
local openButton: Frame
local current = 1
local top = 0 -- where the pages start, set by the screen's height

local function light(i: number, over: boolean)
	local tab = tabs[i]
	local on = i == current
	Kit.tween(tab.label, Theme.Tween.Move, { Position = UDim2.fromOffset(if on then 30 elseif over then 22 else 14, 0), TextColor3 = if on or over then C.Paper else C.Mute })
	Kit.tween(tab.sweep, if on then Theme.Tween.Move else Theme.Tween.Fast, { Size = UDim2.fromScale(if on then 1 elseif over then 0.06 else 0, 1) })
end

local function show(index: number)
	current = (index - 1) % #PAGES + 1
	Art.set(lettering, PAGES[current])
	lettering.ImageTransparency = 1
	lettering.Position = UDim2.new(1, -22, 0, 74)
	Kit.tween(lettering, Theme.Tween.Fade, { ImageTransparency = 0.05, Position = UDim2.new(1, -38, 0, 74) })
	for i, body in bodies do
		body.Visible = i == current
		light(i, false)
	end
	local body = bodies[current]
	body.CanvasPosition = Vector2.zero
	local rest = UDim2.fromOffset(BODY_X, top)
	body.Position = rest + UDim2.fromOffset(18, 0)
	Kit.tween(body, Theme.Tween.Move, { Position = rest })
end

local function build()
	gui = Kit.gui("HollowMenu", 30, { IgnoreGuiInset = true, ClipToDeviceSafeArea = false, Enabled = false })
	-- wider than the safe area, to cover the strips beside a notch as well.
	-- Active, so clicks on the menu never reach the attack button behind it
	local dim = Kit.make("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 400, 1, 400), BackgroundColor3 = Color3.new(1, 1, 1), Active = true }, gui)
	Kit.make("UIGradient", {
		Rotation = 12,
		Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C.Ink), ColorSequenceKeypoint.new(0.6, C.Ink), ColorSequenceKeypoint.new(1, Color3.fromRGB(46, 8, 16)) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.04), NumberSequenceKeypoint.new(0.6, 0.1), NumberSequenceKeypoint.new(1, 0.3) }),
	}, dim)
	local root = Kit.root(gui, 0.8, false)
	stage = Kit.box({ Name = "Stage", Size = UDim2.fromScale(1, 1) }, root)

	-- right: the circle, the character, the word
	scene = Kit.box({ Name = "Scene", Position = UDim2.fromOffset(BODY_X + BODY_W - 40, 0), Size = UDim2.new(1, -(BODY_X + BODY_W - 40), 1, 0) }, stage)
	Art.sprite("Splash", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.42, 0.56), Size = UDim2.fromOffset(900, 900), ImageColor3 = C.Red, ImageTransparency = 0.82 }, scene)
	Art.sprite("Backdrop", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 6), Size = UDim2.fromOffset(720, 523) }, scene)
	local figure = Kit.make("ViewportFrame", { Name = "Figure", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 640, 1, -40), BackgroundTransparency = 1, ZIndex = 2 }, scene)
	Portrait.new(figure, "Body")
	-- ink over the scene where a narrow screen pushes it under the page
	local veil = Kit.make("Frame", { Name = "Veil", Size = UDim2.new(0, BODY_X + BODY_W + 40, 1, 0), BackgroundColor3 = C.Ink, ZIndex = 2 }, stage)
	Kit.make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.5), NumberSequenceKeypoint.new(0.7, 0.12), NumberSequenceKeypoint.new(0.9, 0.12), NumberSequenceKeypoint.new(1, 1) }) }, veil)
	lettering = Art.sprite("Status", { Name = "Lettering", AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(92, 184), ImageColor3 = C.Paper, ZIndex = 3 }, stage)

	-- left: name of the game and the pages
	local head = Kit.box({ Name = "Head", Position = UDim2.fromOffset(NAV_X, 0), Size = UDim2.fromOffset(NAV_W, 80), ZIndex = 4 }, stage)
	Art.sprite("Line", { Position = UDim2.fromOffset(-14, 52), Size = UDim2.fromOffset(230, 20), ImageColor3 = C.Red }, head)
	Kit.title("Hollow", 50, { Position = UDim2.fromOffset(12, -2), ZIndex = 2 }, head)

	for i, page in PAGES do
		local button = Kit.make("TextButton", { Name = page, Size = UDim2.fromOffset(NAV_W, NAV_H), BackgroundTransparency = 1, Text = "", ZIndex = 4 }, stage)
		local sweep = Kit.box({ Name = "Sweep", Size = UDim2.fromScale(0, 1), ClipsDescendants = true }, button)
		Art.sprite("Bar", { Size = UDim2.fromOffset(NAV_W, NAV_H), ImageColor3 = C.Red }, sweep)
		local label = Kit.title(page, 30, { Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(200, NAV_H), ZIndex = 2 }, button)
		tabs[i] = { button = button, sweep = sweep, label = label }

		local body = Kit.make("ScrollingFrame", {
			Name = page,
			Size = UDim2.fromOffset(BODY_W, 100),
			BackgroundTransparency = 1,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = C.Mute,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Selectable = false,
			ZIndex = 4,
		}, stage)
		bodies[i] = body
		-- a fixed width inside, so nothing hides under the scroll bar
		local inner = Kit.box({ Name = "Page", Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(Pages.WIDTH, 0), AutomaticSize = Enum.AutomaticSize.Y }, body)
		Pages.build[page](inner)
	end
	for i, tab in tabs do
		Kit.button(tab.button, function(on)
			light(i, on)
		end, function()
			show(i)
		end)
	end

	local close = Kit.make("TextButton", { Name = "Close", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -28, 0, 16), Size = UDim2.fromOffset(48, 48), BackgroundTransparency = 1, Text = "", ZIndex = 5 }, stage)
	local closeInk = Art.sprite("Splash", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(2.2, 2.2), ImageColor3 = C.Red, ImageTransparency = 1 }, close)
	Icons.new(close, "Close", C.Paper, 3)
	Kit.button(close, function(on)
		Kit.tween(closeInk, Theme.Tween.Fast, { ImageTransparency = if on then 0 else 1 })
	end, function()
		MenuController.setOpen(false)
	end)

	-- foot: which keys work here, on screens with room for it
	local foot = Kit.box({ Name = "Foot", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, NAV_X + 14, 1, -36), Size = UDim2.fromOffset(300, 22), ZIndex = 4 }, stage)
	Kit.onDevice(function(device)
		foot:ClearAllChildren()
		Kit.row(foot, 7)
		if device == "Touch" then
			return
		end
		local pad = device == "Gamepad"
		for i, part in (if pad then { "L1", "R1", ":Page", "B", ":Close" } else { "Q", "E", ":Page", "M", ":Close" }) do
			if part:sub(1, 1) == ":" then
				Kit.text(part:sub(2), { LayoutOrder = i, Size = UDim2.fromOffset(if part == ":Page" then 48 else 40, 20), TextSize = T.Small, TextColor3 = C.Mute }, foot)
			else
				Kit.key(part, { LayoutOrder = i }, foot)
			end
		end
	end)

	-- tall screens get air above the page; short ones (phones) use all their height
	local function layout()
		local h = root.Size.Y.Scale * gui.AbsoluteSize.Y
		top = math.clamp((h - 470) / 2.6, 18, 110)
		head.Position = UDim2.fromOffset(NAV_X, top - 10)
		foot.Visible = h > 560
		lettering.Visible = root.Size.X.Scale * gui.AbsoluteSize.X > 1200
		for i, tab in tabs do
			tab.button.Position = UDim2.fromOffset(NAV_X, top + (if h > 560 then 104 else 80) + (i - 1) * (NAV_H + 6))
			bodies[i].Size = UDim2.fromOffset(BODY_W, h - top - 24)
			bodies[i].Position = UDim2.fromOffset(BODY_X, top)
		end
	end
	root:GetPropertyChangedSignal("Size"):Connect(layout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	blur = Kit.make("BlurEffect", { Name = "HollowMenuBlur", Size = 0, Enabled = false }, Lighting)

	-- how to get here: a key hint, or a button on touch. A visible button frees the mouse (see
	-- CameraController.anyButtons), so it must only exist as a button on touch.
	local hud = Kit.gui("HollowMenuHint", 6)
	local hudRoot = Kit.root(hud, 0.72, true)
	openButton = Kit.box({ Name = "Open", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -28, 0, 8), Size = UDim2.fromOffset(120, 44) }, hudRoot)
	Kit.onDevice(function(device)
		openButton:ClearAllChildren()
		if device == "Touch" then
			-- to the right of the vitals, clear of the player list and the jump button
			openButton.AnchorPoint = Vector2.zero
			openButton.Position = UDim2.fromOffset(492, 8)
			local b = Kit.make("TextButton", { Name = "Menu", Size = UDim2.fromOffset(48, 48), BackgroundColor3 = C.Ink, Text = "" }, openButton)
			Kit.corner(b, 1000)
			Kit.make("UIStroke", { Color = C.Paper, Transparency = 0.25, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
			Icons.new(b, "Menu", C.Paper, 2.5)
			Kit.button(b, function(on)
				b.BackgroundTransparency = if on then 0 else Theme.PanelAlpha
			end, function()
				MenuController.setOpen(true)
			end)
		else
			openButton.AnchorPoint = Vector2.new(0, 1)
			openButton.Position = UDim2.new(0, 34, 1, -190)
			Kit.row(openButton, 6, { VerticalAlignment = Enum.VerticalAlignment.Bottom })
			Kit.key(if device == "Gamepad" then "D-pad →" else "M", { LayoutOrder = 1 }, openButton)
			Kit.text("Menu", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextSize = T.Small, FontFace = Theme.Font.Bold, TextStrokeTransparency = 0.7 }, openButton)
		end
	end)
	State.menuChanged:Connect(function(open)
		openButton.Visible = not open
	end)
	show(1)
end

local SINK = "Hollow_MenuSink"

function MenuController.setOpen(open: boolean)
	-- never over the wake-up cutscene, which owns the screen
	if open == State.menuOpen or (open and player:GetAttribute("PrologueStage") == "Intro") then
		return
	end
	State.setMenuOpen(open)
	if open then
		gui.Enabled = true
		blur.Enabled = true
		stage.Position = UDim2.fromOffset(-26, 0)
		Kit.tween(stage, Theme.Tween.Move, { Position = UDim2.new() })
		scene.Position = UDim2.fromOffset(BODY_X + BODY_W + 40, 0)
		Kit.tween(scene, TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(BODY_X + BODY_W - 40, 0) })
		Kit.tween(blur, Theme.Tween.Move, { Size = 24 })
		show(current)
		if Kit.device() == "Gamepad" then
			GuiService.SelectedObject = tabs[current].button
		end
		-- fight keys do nothing in the menu; B closes it and the bumpers change page
		ContextActionService:BindActionAtPriority(SINK, function(_, state, input)
			if state == Enum.UserInputState.Begin then
				if input.KeyCode == Enum.KeyCode.ButtonB then
					MenuController.setOpen(false)
				elseif input.KeyCode == Enum.KeyCode.ButtonL1 or input.KeyCode == Enum.KeyCode.Q then
					show(current - 1)
				elseif input.KeyCode == Enum.KeyCode.ButtonR1 or input.KeyCode == Enum.KeyCode.E then
					show(current + 1)
				end
			end
			return Enum.ContextActionResult.Sink
		end, false, 3000, Enum.KeyCode.One, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.R, Enum.KeyCode.F, Enum.KeyCode.G, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2)
	else
		ContextActionService:UnbindAction(SINK)
		GuiService.SelectedObject = nil
		gui.Enabled = false
		blur.Size = 0
		blur.Enabled = false
	end
end

function MenuController.init()
	build()
end

function MenuController.start()
	ContextActionService:BindAction("Hollow_Menu", function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		if input.KeyCode == Enum.KeyCode.DPadRight and State.menuOpen then
			return Enum.ContextActionResult.Pass -- moves the focus there
		end
		MenuController.setOpen(not State.menuOpen)
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.M, Enum.KeyCode.DPadRight)

	State.settingChanged:Connect(function(name, value)
		if name == "MouseSpeed" then
			UserInputService.MouseDeltaSensitivity = value
		end
	end)
	player:GetAttributeChangedSignal("PrologueStage"):Connect(function()
		if player:GetAttribute("PrologueStage") == "Intro" then
			MenuController.setOpen(false)
		end
	end)
end

return MenuController
