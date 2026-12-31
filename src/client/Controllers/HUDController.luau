--!strict
-- The main HUD: the player's portrait in a ring of kagune with the rank on it, health, food, money
-- and suspicion painted beside it (bottom left, top left on touch), and a stamina stroke at the
-- bottom centre that only shows while it is in use.
-- Bars read Player attributes, so they always show the server's values. The server counts hunger
-- up to 100 = starving; the bar shows what is left before that, so like health it empties.
-- API: HUDController.flash("Hunger" | "Stamina" | "Health")   -- pulse a bar to draw attention
--      HUDController.setVisible(on)                 -- hide for cutscenes
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local StateKeys = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("StateKeys"))
local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Portrait = require(Ui:WaitForChild("Portrait"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))

local player = Players.LocalPlayer
local C, T = Theme.Color, Theme.Text

local HUDController = {}

-- same thresholds as Prologue.Settings.HUNGER on the server
local HUNGRY, STARVING = 60, 85
local LOW_HEALTH = 0.3
local STAMINA_LOW = 0.22
local QUIET_AFTER = 5 -- seconds without a change before a quiet HUD slides away

local gui: ScreenGui
local vitals: Frame
local bars: { [string]: Kit.Bar } = {}
local rankLabel: TextLabel
local healthText: TextLabel
local healthMax: TextLabel
local hungerText: TextLabel
local moneyText: TextLabel
local suspicion: Frame
local suspicionText: TextLabel
local dying = false
local lastChange = os.clock()

local RING = 172 -- the painted ring; its hole is 0.575 of that
local LEFT = 158 -- where the bars start

local function build()
	gui = Kit.gui("HollowHUD", 5)
	local root = Kit.root(gui, 0.72, true)

	vitals = Kit.box({ Name = "Vitals", Size = UDim2.fromOffset(470, RING) }, root)
	Art.sprite("Panel", { Name = "Wash", Position = UDim2.fromOffset(70, 22), Size = UDim2.fromOffset(440, 130), ImageColor3 = C.Ink, ImageTransparency = 0.3 }, vitals)

	-- portrait
	local mid = UDim2.fromOffset(RING / 2, RING / 2)
	local disc = Kit.make("Frame", { Name = "Portrait", AnchorPoint = Vector2.new(0.5, 0.5), Position = mid, Size = UDim2.fromOffset(RING * 0.6, RING * 0.6), BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 2 }, vitals)
	Kit.corner(disc, 1000)
	Kit.make("UIGradient", { Rotation = 60, Color = ColorSequence.new(Color3.fromRGB(120, 22, 34), Color3.fromRGB(16, 8, 12)) }, disc)
	local view = Kit.make("ViewportFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, disc)
	Kit.corner(view, 1000)
	Portrait.new(view, "Head")
	Art.sprite("Ring", { AnchorPoint = Vector2.new(0.5, 0.5), Position = mid, Size = UDim2.fromOffset(RING, RING), ZIndex = 3 }, vitals)
	local _, letter = Kit.diamond(50, { Name = "Rank", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(RING / 2, RING - 20), ZIndex = 4 }, vitals)
	rankLabel = letter

	-- health: the number stands on the stroke
	local numbers = Kit.box({ Position = UDim2.fromOffset(LEFT, 26), Size = UDim2.fromOffset(200, 40), ZIndex = 2 }, vitals)
	Kit.row(numbers, 5, { VerticalAlignment = Enum.VerticalAlignment.Bottom })
	healthText = Kit.title("100", 36, { LayoutOrder = 1, Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X }, numbers)
	healthMax = Kit.title("/ 100", 17, { LayoutOrder = 2, Size = UDim2.fromOffset(0, 27), AutomaticSize = Enum.AutomaticSize.X, TextColor3 = C.Mute }, numbers)
	bars.Health = Kit.bar(290, 24, { Name = "Health", Position = UDim2.fromOffset(LEFT, 69), ZIndex = 2 }, C.Red, C.Paper, vitals)
	for i = 1, 3 do
		Kit.make("Frame", { Name = "Tick", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(i / 4, 0.1), Size = UDim2.new(0, 2, 0.8, 0), Rotation = 12, BackgroundColor3 = C.Ink, BackgroundTransparency = 0.35, ZIndex = 4 }, bars.Health.frame)
	end

	-- food
	bars.Hunger = Kit.bar(214, 11, { Name = "Hunger", Position = UDim2.fromOffset(LEFT, 105), ZIndex = 2 }, C.Paper, C.Red, vitals)
	for _, at in { HUNGRY, STARVING } do -- where hunger starts to bite
		Kit.make("Frame", { Name = "Tick", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(1 - at / 100, 0), Size = UDim2.new(0, 2, 1, 0), Rotation = 12, BackgroundColor3 = C.Ink, ZIndex = 4 }, bars.Hunger.frame)
	end
	hungerText = Kit.text("", { Position = UDim2.fromOffset(LEFT + 226, 101), Size = UDim2.fromOffset(80, 19), TextSize = T.Small, FontFace = Theme.Font.Bold, TextStrokeTransparency = 0.6, ZIndex = 2 }, vitals)

	-- money, set to the end of the health bar
	local purse = Kit.box({ Name = "Money", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(LEFT + 290, 38), Size = UDim2.fromOffset(150, 26), ZIndex = 2 }, vitals)
	Kit.row(purse, 7, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	local coin = Kit.make("Frame", { LayoutOrder = 1, Size = UDim2.fromOffset(20, 20), BackgroundColor3 = C.Amber }, purse)
	Kit.corner(coin, 1000)
	Kit.make("UIStroke", { Color = C.Ink, Thickness = 1.5 }, coin)
	Kit.text("¥", { Size = UDim2.fromScale(1, 1), TextSize = 15, TextColor3 = C.Ink, FontFace = Theme.Font.Heavy, TextXAlignment = Enum.TextXAlignment.Center }, coin)
	moneyText = Kit.title("0", 21, { LayoutOrder = 2, Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X }, purse)

	suspicion = Kit.box({ Name = "Suspicion", Position = UDim2.fromOffset(LEFT, 126), Size = UDim2.fromOffset(240, 20), ZIndex = 2 }, vitals)
	Kit.row(suspicion, 8)
	local mark = Kit.box({ LayoutOrder = 1, Size = UDim2.fromOffset(13, 13) }, suspicion)
	Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(9, 9), Rotation = 45, BackgroundColor3 = C.Amber }, mark)
	suspicionText = Kit.text("", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextSize = T.Small, TextColor3 = C.Amber, FontFace = Theme.Font.Bold, TextStrokeTransparency = 0.6 }, suspicion)

	bars.Stamina = Kit.bar(300, 9, { Name = "Stamina", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -34) }, C.Paper, C.Mute, root)
end

local function setStaminaAlpha(shown: boolean)
	bars.Stamina.fade(if shown then 0 else 1, Theme.Tween.Fade)
end

local touchLayout = false
local away = false
local function place(instant: boolean?)
	local x = if away then -500 else (if touchLayout then 0 else 14)
	local y = if touchLayout then 0 else 1
	vitals.AnchorPoint = Vector2.new(0, y)
	Kit.tween(vitals, if instant then TweenInfo.new(0) else Theme.Tween.Move, { Position = UDim2.new(0, x, y, if touchLayout then -6 else -8) })
end

function HUDController.flash(name: string)
	local b = bars[name]
	if not b then
		return
	end
	lastChange = os.clock()
	-- the stroke flares outward and is gone
	local flare = Art.sprite("Bar", { Name = "Flare", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ImageColor3 = C.RedSoft, ImageTransparency = 0.1, ZIndex = 6 }, b.frame)
	local tw = Kit.tween(flare, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { ImageTransparency = 1, Size = UDim2.new(1, 36, 1, 26) })
	tw.Completed:Once(function()
		flare:Destroy()
	end)
end

function HUDController.setVisible(on: boolean)
	if gui then
		gui.Enabled = on
	end
end

function HUDController.init()
	build()
end

local function watchHealth(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	local function refresh(instant: boolean?)
		local share = hum.Health / math.max(hum.MaxHealth, 1)
		dying = share <= LOW_HEALTH
		bars.Health.set(share, instant)
		healthText.Text = tostring(math.ceil(hum.Health))
		healthText.TextColor3 = if dying then C.RedSoft else C.Paper
		healthMax.Text = `/ {math.ceil(hum.MaxHealth)}`
		lastChange = os.clock()
	end
	refresh(true)
	hum.HealthChanged:Connect(function()
		refresh()
	end)
	hum:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		refresh()
	end)
end

function HUDController.start()
	-- ours replaces the default health bar. The core scripts may not be ready on the first frames
	task.spawn(function()
		for _ = 1, 20 do
			if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, false) then
				return
			end
			task.wait(0.25)
		end
	end)

	Kit.onDevice(function(device)
		touchLayout = device == "Touch"
		place(true)
	end)
	State.menuChanged:Connect(function(open)
		vitals.Visible = not open
		bars.Stamina.frame.Visible = not open
	end)

	StateKeys.observe(player, "Rating", function(v)
		rankLabel.Text = v
		rankLabel.TextSize = if #v >= 3 then 15 else 23
	end)
	StateKeys.observe(player, "Money", function(v)
		moneyText.Text = Kit.comma(v)
	end)
	StateKeys.observe(player, "Suspicion", function(v)
		suspicion.Visible = v > 0
		suspicionText.Text = `Suspicion {math.ceil(v)}%`
	end)
	StateKeys.observe(player, "Hunger", function(v)
		bars.Hunger.set(1 - v / 100)
		bars.Hunger.tint(if v >= HUNGRY then C.RedSoft else C.Paper)
		local text = if v >= STARVING then "Starving" elseif v >= HUNGRY then "Hungry" else "Fed"
		if hungerText.Text ~= text then
			hungerText.Text = text
			hungerText.TextColor3 = if v >= HUNGRY then C.RedSoft else C.Paper
			lastChange = os.clock()
		end
	end)

	local staminaShown = true
	local fullSince = os.clock()
	local function stamina()
		local share = StateKeys.get(player, "Stamina") / math.max(StateKeys.get(player, "MaxStamina"), 1)
		local tired = player:GetAttribute("Exhausted") == true or share < STAMINA_LOW
		bars.Stamina.set(share)
		bars.Stamina.tint(if tired then C.Red else C.Paper)
		if share < 0.999 then
			fullSince = math.huge
		elseif fullSince == math.huge then
			fullSince = os.clock()
		end
	end
	for _, key in { "Stamina", "MaxStamina", "Exhausted" } do
		player:GetAttributeChangedSignal(key):Connect(stamina)
	end
	stamina()

	if player.Character then
		task.spawn(watchHealth, player.Character)
	end
	player.CharacterAdded:Connect(watchHealth)

	-- slow things: hiding what is not in use, and the pulse of a starving or dying body
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local show = now - fullSince < 1.2 or fullSince == math.huge
		if show ~= staminaShown then
			staminaShown = show
			setStaminaAlpha(show)
		end
		local hunger = StateKeys.get(player, "Hunger")
		local wave = 0.5 - 0.5 * math.cos(now * 5)
		bars.Hunger.fade(if hunger >= STARVING then 0.45 * wave else 0)
		bars.Health.fade(if dying then 0.45 * wave else 0)
		local rest = State.settings.QuietHud == true and hunger < HUNGRY and bars.Health.share() > 0.99 and now - lastChange > QUIET_AFTER
		if rest ~= away then
			away = rest
			place()
		end
	end)
end

return HUDController
