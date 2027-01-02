--!strict
--[[
	The game menu (M, D-pad right, or the Menu button on touch). Full screen and black: the pages as
	tabs along the top with a pull of the brush behind the open one, the player's own character large
	in the middle with their kagune, and what a page has to say on either side of it. On Status they
	stand to the right instead, inside a crimson ring and with the name of the page in kanji.
	Pages live in Pages.luau; add one by adding a line to PAGES and a builder there. Skills is not a page:
	its tab leads to the skill tree, a screen of its own (SkillController).
	The game keeps running behind it, so opening the menu never pauses a fight.
]]
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Sides = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Sides"))
local StateKeys = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("StateKeys"))
local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Icons = require(Ui:WaitForChild("Icons"))
local Kit = require(Ui:WaitForChild("Kit"))
local Portrait = require(Ui:WaitForChild("Portrait"))
local Sound = require(Ui:WaitForChild("Sound"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))
local Pages = require(script:WaitForChild("Pages"))

local player = Players.LocalPlayer
local C, T = Theme.Color, Theme.Text

local MenuController = {}

-- `turn`: how the character stands on this page; without it the page has the screen for itself
-- `screen`: no page, but a screen of its own that the tab leads to
local PAGES: { { name: string, turn: number?, screen: string? } } = {
	{ name = "Status", turn = 0 },
	{ name = "Kagune", turn = 0 },
	{ name = "Abilities" },
	{ name = "Skills", screen = "Skills" }, -- SkillController
	{ name = "Controls" },
	{ name = "Settings" },
}
local TAB_GAP, TAB_H = 50, 40 -- between the words
local BACK = 162 -- how far to turn to show a kagune that is out

type Tab = { button: TextButton, word: Kit.Word }

local gui: ScreenGui
local dim: Frame
local stage: Frame
local fadeStage: Kit.Fade
local scene: Frame -- the character
local fadeScene: Kit.Fade
local stand: Frame -- all of that but the shades; moves aside for a page
local ring: Frame
local fadeRing: Kit.Fade
local ringSize, letterAt = UDim2.new(), UDim2.new() -- where those two rest
local lettering: ImageLabel
local fadeLettering: Kit.Fade
local figure: Portrait.Figure
local pad: Frame -- dragging here turns the character
local shades: { Frame } = {}
-- where the character stands on a page, from the middle, and how far it may reach to each side
type Stance = { x: number, half: number, left: number, right: number }
local stances: { [string]: Stance } = {}
local wings: Frame -- the kagune as a picture, while the real one is away
local fadeWings: Kit.Fade
local wingArt: { ImageLabel } = {}
local wingSize = 400
local wingPage = 0 -- the page that size was for
local mark: Kit.Stroke
local tabs: { Tab } = {}
local relayout: () -> ()
local bodies: { Frame } = {}
local fadeBody: { Kit.Fade } = {}
local paintFoot: () -> ()
local under: Frame
local blur: BlurEffect
local openButton: Frame
local current = 1
local top = 0 -- where the pages start, set by the screen's height
local preview = "" -- the kagune shown on the character
local wasLive = false -- and whether that is the real one

local function light(i: number, over: boolean)
	tabs[i].word.tint(if i == current or over then C.Paper else C.Mute, Theme.Tween.Fast)
end

--- The brush goes behind the open tab. The paint fills 0.04..0.85 of its picture.
local function brush(instant: boolean?)
	local tab = tabs[current]
	local long = (tab.word.width() + 46) / 0.81
	mark.paint(false, 0)
	mark.frame.Size = UDim2.fromOffset(long, 46)
	local x = tab.button.Position.X
	mark.frame.Position = UDim2.new(x.Scale, x.Offset + tab.button.Size.X.Offset / 2 - long * 0.445, 0, tab.button.Position.Y.Offset + TAB_H / 2 - 23)
	mark.paint(true, if instant then 0 else 0.42)
end

-- pictures that show both sides already stand in the middle, once
local BOTH = { Lantern = true, Ratchet = true }
-- the widest picture: smaller on Status, to stay clear of the kanji
local WIDE = { Myriad = true }

local function wingAt(side: number, size: number): UDim2
	return UDim2.new(0.5, side * size * 0.41, 0.5, -20 - size * 0.1)
end

--- Puts a kagune on the character: the real one if it is worn and out, or else its picture.
local function dress(form: string)
	local real = form == State.form
	figure.kagune(real)
	wasLive = figure.live()
	local shown = not (real and wasLive)
	local flat = shown and PAGES[current].turn ~= nil
	if flat and (preview ~= form or wingPage ~= current or not wings.Visible) then
		wingPage = current
		local full = wingSize * (if WIDE[form] and PAGES[current].name == "Status" then 0.76 else 1)
		for i, side in { -1, 1 } do
			local w = wingArt[i]
			w.Visible = side > 0 or not BOTH[form]
			if BOTH[form] then
				local size = full * 1.75
				Art.set(w, "Big" .. form)
				w.Position, w.Size = UDim2.new(0.5, 0, 0.5, -20), UDim2.fromOffset(size * 0.8, size * 0.8)
				Kit.tween(w, TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0.5, -40), Size = UDim2.fromOffset(size, size) })
				continue
			end
			Art.set(w, "Big" .. form)
			if side < 0 then
				Art.mirror(w)
			end
			w.Position, w.Size = wingAt(side, full * 0.7), UDim2.fromOffset(full * 0.7, full * 0.7)
			Kit.tween(w, TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = wingAt(side, full), Size = UDim2.fromOffset(full, full) })
		end
	end
	preview = form
	fadeWings(flat)
	figure.look(if shown or PAGES[current].name ~= "Kagune" then PAGES[current].turn or 0 else BACK)
end

--- Moves the character to where the open page wants it.
local function place(instant: boolean)
	local page = PAGES[current]
	local s = stances[page.name]
	if not s then
		return
	end
	local info = if instant then TweenInfo.new(0) else TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	Kit.tween(stand, info, { Position = UDim2.fromOffset(s.x, 0) })
	Kit.tween(shades[1], info, { Size = UDim2.new(0, s.left, 1, 0) })
	Kit.tween(shades[2], info, { Size = UDim2.new(0, s.right, 1, 0) })
	pad.Size = UDim2.new(0, s.half * 2, 1, -150)
	wingSize = math.clamp(s.half / 0.91, 200, 430)
	figure.room(s.half / math.max(gui.AbsoluteSize.Y * stage.Size.Y.Scale * (stage.Parent :: Frame).Size.Y.Scale - 20, 1))
	local own = page.name == "Status"
	fadeRing(own, instant)
	fadeLettering(own, instant)
	if own then
		-- the ring opens and the kanji come down
		ring.Size, lettering.Position = UDim2.fromOffset(ringSize.X.Offset * 0.8, ringSize.Y.Offset * 0.8), letterAt - UDim2.fromOffset(0, 30)
		Kit.tween(ring, TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = ringSize })
		Kit.tween(lettering, TweenInfo.new(0.8, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = letterAt })
	end
end

--- Another kagune is on: a diamond of light flies off the character.
local function burst()
	for i = 1, 2 do
		local wave = Art.sprite(if i == 1 then "SlotMain" else "SlotHalo", { Name = "Wave", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(260, 260), ImageColor3 = C.Red, ImageTransparency = 0.1, ZIndex = 2 }, stand)
		local wide = if i == 1 then 1150 else 900
		Kit.tween(wave, TweenInfo.new(0.95, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(wide, wide) })
		Kit.tween(wave, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { ImageTransparency = 1 }).Completed:Once(function()
			wave:Destroy()
		end)
	end
end

--- Opens a page. `way` is where the player is going in the row: 1 right, -1 left.
local function show(index: number, way: number?)
	local new = (index - 1) % #PAGES + 1
	local move = way or (if new > current then 1 else -1)
	while PAGES[new].screen do -- the keys walk past it
		new = (new - 1 + move) % #PAGES + 1
	end
	local old = current
	current = new
	for i in tabs do
		light(i, false)
	end
	if old ~= new then
		brush()
	end
	local rest = UDim2.fromOffset(0, top)
	for i, body in bodies do
		if i ~= new and body.Visible then
			fadeBody[i](false)
			Kit.tween(body, Theme.Tween.Fade, { Position = rest - UDim2.fromOffset(22 * move, 0) })
		end
	end
	local body = bodies[new]
	if old ~= new then
		body.Position = rest + UDim2.fromOffset(34 * move, 0)
	end
	fadeBody[new](true)
	Kit.tween(body, Theme.Tween.Page, { Position = rest })
	local page = PAGES[new]
	if old ~= new then
		place(not scene.Visible)
	end
	fadeScene(page.turn ~= nil)
	local opened = Pages.opened[page.name]
	if opened then
		opened()
	end
	if page.name ~= "Kagune" then
		dress(State.form)
	end
	paintFoot()
end

local function build()
	gui = Kit.gui("HollowMenu", 30, { IgnoreGuiInset = true, ClipToDeviceSafeArea = false, Enabled = false })
	-- wider than the safe area, to cover the strips beside a notch as well.
	-- Active, so clicks on the menu never reach the attack button behind it
	dim = Kit.make("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 400, 1, 400), BackgroundColor3 = Color3.new(), Active = true }, gui)
	local root = Kit.root(gui, 0.8, false)
	stage = Kit.box({ Name = "Stage", Size = UDim2.fromScale(1, 1), Visible = false }, root)
	fadeStage = Kit.fader(stage, 0.3, 0.17)

	-- the character, in a pool of cold light
	scene = Kit.box({ Name = "Scene", Size = UDim2.fromScale(1, 1) }, stage)
	fadeScene = Kit.fader(scene, 0.4, 0.2)
	stand = Kit.box({ Name = "Stand", Size = UDim2.fromScale(1, 1) }, scene)
	local function middle(name: string, w: number, h: number, z: number, y: number, more: { [string]: any }): ImageLabel
		more.AnchorPoint, more.Position, more.Size, more.ZIndex = Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.5, y), UDim2.fromOffset(w, h), z
		return Art.sprite(name, more, stand)
	end
	middle("Glow", 1000, 1000, 1, -20, { ImageColor3 = Color3.fromRGB(74, 76, 84), ImageTransparency = 0.5 })
	middle("Glow", 620, 90, 1, 0, { Name = "Floor", ImageColor3 = Color3.fromRGB(120, 122, 130), ImageTransparency = 0.6 }).Position = UDim2.fromScale(0.5, 0.92)

	-- two thin rings behind the character; the light on them goes slowly round
	ring = Kit.box({ Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.fromOffset(520, 520), ZIndex = 1 }, stand)
	Art.sprite("Glow", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.7, 1.7), ImageColor3 = C.Red, ImageTransparency = 0.72 }, ring)
	for i, share in { 1, 0.93 } do
		local circle = Kit.box({ Name = "Circle", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(share, share) }, ring)
		Kit.corner(circle, 1000)
		local edge = Kit.make("UIStroke", { Color = C.Red, Thickness = if i == 1 then 2.5 else 1, Transparency = if i == 1 then 0.05 else 0.4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, circle)
		local shine = Kit.make("UIGradient", { Rotation = i * 120, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 0.85) }) }, edge)
		Kit.tween(shine, TweenInfo.new(if i == 1 then 60 else 90, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = i * 120 + (if i == 1 then 360 else -360) })
	end
	fadeRing = Kit.fader(ring, 0.5, 0.2)
	lettering = Art.sprite("Status", { Name = "Lettering", AnchorPoint = Vector2.new(1, 0), ImageColor3 = C.Paper, ZIndex = 4 }, stand)
	fadeLettering = Kit.fader(lettering, 0.6, 0.2)

	wings = Kit.box({ Name = "Wings", Size = UDim2.fromScale(1, 1), ZIndex = 2 }, stand)
	for i, side in { -1, 1 } do
		wingArt[i] = Art.sprite("BigMarrow", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, side * 178, 0.5, -64), Size = UDim2.fromOffset(430, 430) }, wings)
	end
	fadeWings = Kit.fader(wings, 0.35, 0.2)
	local view = Kit.make("ViewportFrame", { Name = "Figure", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 18), Size = UDim2.new(0, 1000, 1, -20), BackgroundTransparency = 1, ZIndex = 3 }, stand)
	figure = Portrait.figure(view)

	-- darker behind the words at the sides
	for i, side in { -1, 1 } do
		shades[i] = Kit.make("Frame", { Name = "Shade", AnchorPoint = Vector2.new(i - 1, 0), Position = UDim2.fromScale(i - 1, 0), Size = UDim2.new(0, 500, 1, 0), BackgroundColor3 = Color3.new(), BackgroundTransparency = 0.12, ZIndex = 4 }, scene)
		Kit.make("UIGradient", { Rotation = if side < 0 then 0 else 180, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.72, 0.12), NumberSequenceKeypoint.new(1, 1) }) }, shades[i])
	end

	-- dragging turns the character
	pad = Kit.box({ Name = "Pad", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 90), Active = true, ZIndex = 5 }, stand)
	local held: InputObject? = nil
	local last = 0
	pad.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			held, last = input, input.Position.X
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if State.screen ~= "Menu" or not scene.Visible then
			return
		end
		if held and (input == held or (held.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then
			figure.turn((input.Position.X - last) * -0.45)
			last = input.Position.X
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 and math.abs(input.Position.X) > 0.2 then
			figure.turn(input.Position.X * -4)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if held and (input == held or input.UserInputType == held.UserInputType) then
			held = nil
		end
	end)

	-- the top: name of the game, the tabs with the keys that walk through them, money
	local head = Kit.box({ Name = "Head", Size = UDim2.new(1, 0, 0, 80), ZIndex = 6 }, stage)
	local title = Kit.letters("Hollow", 27, { AnchorPoint = Vector2.new(0, 0.5) }, head)
	local money = Kit.letters("", 20, { Name = "Money", AnchorPoint = Vector2.new(1, 0.5), MaxWidth = 150 }, head)
	StateKeys.observe(player, "Money", function(v)
		money.set("¥" .. Kit.comma(v))
	end)
	under = Kit.line({ Name = "Under", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(1, 0, 0, 1), BackgroundTransparency = 0.78 }, 1, 1, head)
	mark = Kit.stroke("Brush", { Name = "Mark", ImageColor3 = C.Red, ZIndex = 1 }, head)
	local ways: { TextLabel } = {}
	for i, side in { -1, 1 } do
		ways[i] = Kit.key("", { Name = "Way", AnchorPoint = Vector2.new(0.5, 0.5) }, head)
		ways[i]:SetAttribute("Side", side)
	end

	for i, page in PAGES do
		local button = Kit.make("TextButton", { Name = page.name, Size = UDim2.fromOffset(100, TAB_H), BackgroundTransparency = 1, Text = "", ZIndex = 3 }, head)
		tabs[i] = { button = button, word = Kit.letters(page.name, 18, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }, Kit.face(button)) }
		if page.screen then
			continue
		end
		local body = Kit.box({ Name = page.name, Size = UDim2.new(1, 0, 1, -160), Visible = false, ZIndex = 5 }, stage)
		bodies[i] = body
		fadeBody[i] = Kit.fader(body, 0.3, 0.14)
		Pages.build[page.name](body)
	end
	local function nameTabs() -- a Warden has a weapon where a ghoul has a kagune
		for i, page in PAGES do
			if page.name == "Kagune" then
				tabs[i].word.set(if Sides.of(player) == "Warden" then "Weapon" else page.name)
			end
		end
	end
	nameTabs()
	player:GetAttributeChangedSignal("Side"):Connect(function()
		nameTabs()
		relayout()
	end)
	for i, tab in tabs do
		Kit.button(tab.button, function(on)
			light(i, on)
		end, function()
			local screen = PAGES[i].screen
			if screen then
				State.setScreen(screen)
			elseif i ~= current then
				show(i)
			end
		end, {
			sound = "Page",
			quiet = true, -- the brush answers
			works = function()
				return i ~= current
			end,
		})
	end
	Pages.dress = dress
	Pages.start()

	local close = Kit.make("TextButton", { Name = "Close", AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Text = "", ZIndex = 3 }, head)
	local closeFace = Kit.face(close)
	Icons.new(closeFace, "Close", C.Paper, 1.4).frame.Size = UDim2.fromScale(0.4, 0.4)
	Kit.button(close, Kit.gem(closeFace), function()
		MenuController.setOpen(false)
	end, { round = true })

	-- foot: which keys work here, on screens with room for it
	local foot = Kit.box({ Name = "Foot", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -Pages.MARGIN, 1, -26), Size = UDim2.fromOffset(500, 22), ZIndex = 6 }, stage)
	paintFoot = function()
		foot:ClearAllChildren()
		local device = Kit.device()
		if device == "Touch" then
			return
		end
		Kit.row(foot, 8, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
		local pad_ = device == "Gamepad"
		local hints: { { string } } = {}
		if PAGES[current].turn then
			table.insert(hints, { if pad_ then "R" else "Drag", "Turn" })
		end
		table.insert(hints, { if pad_ then "B" else "M", "Close" })
		for i, h in hints do
			Kit.key(h[1], { LayoutOrder = i * 2 }, foot)
			local label = Kit.text(h[2], { LayoutOrder = i * 2 + 1, TextSize = T.Small, TextColor3 = C.Mute }, foot)
			Kit.make("UIPadding", { PaddingRight = UDim.new(0, if i < #hints then 14 else 0) }, label)
		end
	end
	Kit.onDevice(function(device)
		for i, key in { if device == "Gamepad" then "L1" else "Q", if device == "Gamepad" then "R1" else "E" } do
			ways[i].Text = key
			ways[i].Visible = device ~= "Touch"
		end
		paintFoot()
	end)

	-- short screens (phones) use all their height
	function relayout()
		local h, w = root.Size.Y.Scale * gui.AbsoluteSize.Y, root.Size.X.Scale * gui.AbsoluteSize.X
		local tall = h > 560
		local y = if tall then 48 else 34
		local m = if w > 1150 then Pages.MARGIN else 26
		top = if tall then 104 else 74
		title.frame.Position = UDim2.fromOffset(m, y)
		title.frame.Visible, money.frame.Visible = w > 1150, w > 1150 -- the tabs need the room
		close.Position = UDim2.new(1, -m + 8, 0, y)
		money.frame.Position = UDim2.new(1, -m - 48, 0, y)
		under.Position = UDim2.new(0.5, 0, 0, y + 29)
		foot.Visible = tall
		foot.Position = UDim2.new(1, -m, 1, -26)
		local all = 0
		for _, tab in tabs do
			all += tab.word.width()
		end
		-- closer together on a narrow phone, clear of the cross
		local gap = math.clamp((w - 2 * (m + 40) - all) / #tabs, 12, TAB_GAP)
		all += gap * #tabs
		local left = -all / 2
		local x = left
		for i, tab in tabs do
			local wide = tab.word.width() + gap
			tab.button.Size = UDim2.fromOffset(wide, TAB_H)
			tab.button.Position = UDim2.new(0.5, x, 0, y - TAB_H / 2)
			x += wide
			if bodies[i] then
				bodies[i].Size = UDim2.new(1, 0, 0, h - top - (if tall then 66 else 16))
			end
		end
		for i, key in ways do
			key.Position = UDim2.new(0.5, (key:GetAttribute("Side") :: number) * (-left + 22), 0, y)
		end
		-- what is left for the character between the blocks at the sides
		local free = math.max(math.min(w / 2 - m, Pages.REACH) - 350 * math.min(1, (h - top - 16) / Pages.HIGH), 150)
		local room = h - top - (if tall then 66 else 16)
		stances.Kagune = { x = 0, half = free, left = w / 2 - free + 90, right = w / 2 - free + 90 }
		-- on Status: between the words and the right-hand side, where the kanji stand
		local from, to = Pages.statusEnd(m, w, room) + 16, math.min(w - m, w / 2 + Pages.REACH + 70)
		local sign = if tall then 112 else 76
		local half = math.max((to - from - sign * 0.5) / 2, 120)
		stances.Status = { x = from + half - w / 2, half = half, left = from + 60, right = 0 }
		local across = math.min(half * 1.7, h * 0.74)
		ringSize = UDim2.fromOffset(across, across)
		lettering.Size = UDim2.fromOffset(sign, sign * 2)
		letterAt = UDim2.new(0.5, to - from - half, 0, top + (if tall then 6 else 0))
		Pages.layout(m, w, room)
		place(true)
		-- as a tween, so that it wins over what is still moving to the old place
		Kit.tween(bodies[current], TweenInfo.new(0), { Position = UDim2.fromOffset(0, top) })
		brush(true)
	end
	root:GetPropertyChangedSignal("Size"):Connect(relayout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	relayout()

	blur = Kit.make("BlurEffect", { Name = "HollowMenuBlur", Size = 0, Enabled = false }, Lighting)

	-- how to get here: a key hint, or a button on touch. A visible button frees the mouse (see
	-- CameraController.anyButtons), so it must only exist as a button on touch.
	local hud = Kit.gui("HollowMenuHint", 6)
	local hudRoot = Kit.root(hud, 0.72, true)
	openButton = Kit.box({ Name = "Open", Size = UDim2.fromOffset(120, 44) }, hudRoot)
	Kit.onDevice(function(device)
		openButton:ClearAllChildren()
		if device == "Touch" then
			-- to the right of the vitals, clear of the player list and the jump button
			openButton.AnchorPoint = Vector2.zero
			openButton.Position = UDim2.fromOffset(400, 8)
			local b = Kit.make("TextButton", { Name = "Menu", Size = UDim2.fromOffset(48, 48), BackgroundTransparency = 1, Text = "" }, openButton)
			local face = Kit.face(b)
			Icons.new(face, "Menu", C.Paper, 1.8)
			Kit.button(b, Kit.gem(face), function()
				MenuController.setOpen(true)
			end, { round = true })
			-- and the skill tree
			local s = Kit.make("TextButton", { Name = "Skills", Position = UDim2.fromOffset(56, 0), Size = UDim2.fromOffset(48, 48), BackgroundTransparency = 1, Text = "" }, openButton)
			local skillFace = Kit.face(s)
			Icons.new(skillFace, "Tree", C.Paper, 1.8)
			Kit.button(s, Kit.gem(skillFace), function()
				State.setScreen("Skills")
			end, { round = true })
		else
			-- on the line under the kagune, after its own keys (CombatController.Hud)
			openButton.AnchorPoint = Vector2.new(1, 1)
			openButton.Position = UDim2.new(1, -28, 1, -20)
			Kit.row(openButton, 6, { HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom })
			local function hint(key: string, text: string, order: number)
				Kit.key(key, { LayoutOrder = order }, openButton)
				Kit.text(text, { LayoutOrder = order + 1, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextSize = T.Small, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4 }, openButton)
			end
			if device ~= "Gamepad" then
				hint("N", "Skill tree", 1)
			end
			hint(if device == "Gamepad" then "D-pad →" else "M", "Menu", 3)
		end
	end)
	local fadeHint = Kit.fader(openButton)
	State.menuChanged:Connect(function(open)
		fadeHint(not open)
	end)
	fadeScene(false, true)
	show(1)
	-- the kagune comes out, goes back or changes while the menu is open
	task.spawn(function()
		while true do
			task.wait(0.25)
			if State.screen == "Menu" and figure.live() ~= wasLive then
				dress(preview)
			end
		end
	end)
	local first = true
	State.onForm(function(form)
		dress(form)
		if not first and State.screen == "Menu" and scene.Visible then
			burst()
		end
		first = false
	end)
end

local SINK = "Hollow_MenuSink"

function MenuController.setOpen(open: boolean)
	-- never over the wake-up cutscene, which owns the screen
	if open == (State.screen == "Menu") or (open and player:GetAttribute("PrologueStage") == "Intro") then
		return
	end
	State.setScreen(if open then "Menu" else "")
end

--- The menu comes, or goes: to the game or to another screen.
local function turn(open: boolean, to: string)
	if open then
		Sound.play("Open")
		gui.Enabled = true
		blur.Enabled = true
		stage.Interactable, dim.Active = true, true
		if not stage.Visible then
			dim.BackgroundTransparency = 1
		end
		Kit.tween(dim, TweenInfo.new(0.26, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { BackgroundTransparency = 0.05 })
		fadeStage(true)
		-- the picture comes a little nearer as it opens
		scene.Position = UDim2.fromOffset(0, 18)
		Kit.tween(scene, TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.new() })
		Kit.tween(blur, Theme.Tween.Page, { Size = 24 })
		show(current)
		place(true) -- so that the ring opens again
		-- and the kagune unfolds, at the size this screen gives it
		local form = if preview ~= "" then preview else State.form
		preview = ""
		dress(form)
		brush()
		-- the line runs out from the middle, the tabs come down to it one after the other
		under.Size = UDim2.new(0, 0, 0, 1)
		Kit.tween(under, TweenInfo.new(0.8, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0, 1) })
		for i, tab in tabs do
			tab.word.frame.Position = UDim2.new(0.5, 0, 0.5, -20)
			Kit.tween(tab.word.frame, TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, (i - 1) * 0.035), { Position = UDim2.fromScale(0.5, 0.5) })
		end
		-- and the player turns to look
		if PAGES[current].turn then
			figure.turn(55)
			figure.look(if wasLive and PAGES[current].name == "Kagune" then BACK else 0)
		end
		local body = bodies[current]
		body.Position = UDim2.fromOffset(0, top + 14)
		Kit.tween(body, Theme.Tween.Page, { Position = UDim2.fromOffset(0, top) })
		if Kit.device() == "Gamepad" then
			GuiService.SelectedObject = tabs[current].button
		end
		-- fight keys do nothing in the menu; B closes it and the bumpers change page
		ContextActionService:BindActionAtPriority(SINK, function(_, state, input)
			if state == Enum.UserInputState.Begin then
				if input.KeyCode == Enum.KeyCode.ButtonB then
					MenuController.setOpen(false)
				elseif input.KeyCode == Enum.KeyCode.ButtonL1 or input.KeyCode == Enum.KeyCode.Q then
					Sound.play("Page")
					show(current - 1, -1)
				elseif input.KeyCode == Enum.KeyCode.ButtonR1 or input.KeyCode == Enum.KeyCode.E then
					Sound.play("Page")
					show(current + 1, 1)
				end
			end
			return Enum.ContextActionResult.Sink
		end, false, 3000, Enum.KeyCode.One, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.R, Enum.KeyCode.F, Enum.KeyCode.G, Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.V, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2)
	else
		ContextActionService:UnbindAction(SINK)
		if to == "" then
			GuiService.SelectedObject = nil
			Sound.play("Close")
		end
		-- the game has the mouse again at once; the picture takes a moment to leave
		stage.Interactable, dim.Active = false, false
		local out = TweenInfo.new(0.24, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		Kit.tween(dim, out, { BackgroundTransparency = 1 })
		Kit.tween(blur, out, { Size = 0 })
		fadeStage(false, nil, function()
			task.wait(0.08) -- the shade is a little longer
			if State.screen ~= "Menu" then
				gui.Enabled = false
				blur.Enabled = false
			end
		end)
	end
end

function MenuController.init()
	build()
	State.screenChanged:Connect(function(new, old)
		if new == "Menu" then
			turn(true, new)
		elseif old == "Menu" then
			turn(false, new)
		end
	end)
end

function MenuController.start()
	ContextActionService:BindAction("Hollow_Menu", function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		if input.KeyCode == Enum.KeyCode.DPadRight and State.menuOpen then
			return Enum.ContextActionResult.Pass -- moves the focus there
		end
		MenuController.setOpen(State.screen ~= "Menu")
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
