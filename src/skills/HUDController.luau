--!strict
-- The main HUD, as little as it can be: the rank in a diamond, the name, a line of health with its
-- number and a thinner one of food (bottom left, top left on touch), and a line of stamina over the
-- moves that only shows while it is in use.
-- The edge of the screen closes in red when health is low.
-- Bars read Player attributes, so they always show the server's values. The server counts hunger
-- up to 100 = starving; the bar shows what is left before that, so like health it empties.
-- API: HUDController.flash("Hunger" | "Stamina" | "Health")   -- pulse a bar to draw attention
--      HUDController.setVisible(on)                 -- hide for cutscenes
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Net = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Net"))
local SkillTrees = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("SkillTrees"))
local StateKeys = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("StateKeys"))
local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Sound = require(Ui:WaitForChild("Sound"))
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
local rankWord: Kit.Word
local rankSlot: Kit.Slot
local healthWord: Kit.Word
local hungerText: TextLabel
local moneyWord: Kit.Word
local suspicion: Frame
local suspicionText: TextLabel
local dying = false
local lastChange = os.clock()

local LEFT, LONG = 62, 270 -- where the lines start, and how long they are

local edge: ImageLabel -- red round the screen
local levelText: TextLabel
local earned: Frame
local earnedText: TextLabel
local rise: Frame
local riseWord: Kit.Word
local riseText: TextLabel

local function build()
	local back = Kit.gui("HollowVignette", 1, { ScreenInsets = Enum.ScreenInsets.None })
	edge = Art.sprite("Vignette", { Name = "Low", Size = UDim2.fromScale(1, 1), ImageColor3 = Color3.fromRGB(150, 4, 16), ImageTransparency = 1 }, back)

	gui = Kit.gui("HollowHUD", 5)
	local root = Kit.root(gui, 0.72, true)

	vitals = Kit.box({ Name = "Vitals", Size = UDim2.fromOffset(410, 92) }, root)
	Art.sprite("Glow", { Name = "Shade", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.42, 0.5), Size = UDim2.fromOffset(620, 230), ImageColor3 = C.Ink, ImageTransparency = 0.4, ZIndex = 0 }, vitals)

	-- the rank, in a diamond
	local rank = Kit.box({ Name = "Rank", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(20, 38), Size = UDim2.fromOffset(40, 40), ZIndex = 3 }, vitals)
	rankSlot = Kit.slot("SlotMain", nil, 46, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }, rank)
	rankWord = Kit.letters("", 19, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), MaxWidth = 26, ZIndex = 2 }, rank)

	-- name and money over the lines
	Kit.letters(player.DisplayName, 18, { Name = "Who", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromOffset(LEFT, 26), MaxWidth = 160, ZIndex = 3 }, vitals)
	moneyWord = Kit.letters("¥0", 16, { Name = "Money", AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromOffset(LEFT + LONG, 26), Color = C.Bone, MaxWidth = 105, ZIndex = 3 }, vitals)
	bars.Health = Kit.bar(LONG, 11, { Name = "Health", Position = UDim2.fromOffset(LEFT, 33), ZIndex = 3 }, C.Red, C.Paper, vitals)
	healthWord = Kit.letters("100", 20, { Name = "Number", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(LEFT + LONG + 19, 38), ZIndex = 3 }, vitals)
	bars.Hunger = Kit.bar(LONG, 3, { Name = "Food", Position = UDim2.fromOffset(LEFT, 51), ZIndex = 3 }, C.Bone, C.Red, vitals)
	hungerText = Kit.text("", { Position = UDim2.fromOffset(LEFT, 59), TextSize = T.Small, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4, ZIndex = 3 }, vitals)

	suspicion = Kit.box({ Name = "Suspicion", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(LEFT + LONG, 58), Size = UDim2.fromOffset(180, 20), ZIndex = 3 }, vitals)
	Kit.row(suspicion, 6, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	local mark = Kit.box({ Name = "Mark", LayoutOrder = 1, Size = UDim2.fromOffset(10, 20) }, suspicion)
	Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(6, 6), Rotation = 45, BackgroundColor3 = C.Amber }, mark)
	suspicionText = Kit.text("", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextSize = T.Small, TextColor3 = C.Amber, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4 }, suspicion)

	-- the level under the rank. What was earned shows for a moment, with how far the next one is
	levelText = Kit.text("", { Name = "Level", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(20, 64), Size = UDim2.fromOffset(60, 18), TextSize = T.Small, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4, ZIndex = 3 }, vitals)
	earned = Kit.box({ Name = "Earned", Position = UDim2.fromOffset(LEFT + 60, 59), Size = UDim2.fromOffset(LONG - 60, 30), ZIndex = 3 }, vitals)
	earnedText = Kit.text("", { Size = UDim2.fromOffset(LONG - 60, 18), TextSize = T.Small, TextColor3 = C.Bone, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4 }, earned)
	bars.Xp = Kit.bar(LONG - 60, 2, { Name = "Xp", Position = UDim2.fromOffset(0, 22) }, C.Paper, C.Bone, earned)

	-- a new level, over the middle of the screen
	rise = Kit.box({ Name = "NewLevel", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 150), Size = UDim2.fromOffset(420, 90), ZIndex = 4 }, root)
	Art.sprite("Glow", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(520, 220), ImageColor3 = C.Ink, ImageTransparency = 0.35, ZIndex = 0 }, rise)
	riseWord = Kit.letters("", 38, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), ZIndex = 2 }, rise)
	riseText = Kit.text("", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 52), Size = UDim2.fromOffset(420, 22), TextSize = T.Body, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.Bone, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4, ZIndex = 2 }, rise)

	-- over the moves on a desktop; there are none at the bottom on touch
	bars.Stamina = Kit.bar(260, 3, { Name = "Stamina", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -152) }, C.Bone, C.Mute, root)
end

local function setStaminaAlpha(shown: boolean)
	bars.Stamina.fade(if shown then 0 else 1, Theme.Tween.Fade)
end

local touchLayout = false
local away = false
local function place(instant: boolean?)
	local x = if away then -520 else (if touchLayout then 14 else 26)
	local y = if touchLayout then 0 else 1
	vitals.AnchorPoint = Vector2.new(0, y)
	Kit.tween(vitals, if instant then TweenInfo.new(0) else Theme.Tween.Move, { Position = UDim2.new(0, x, y, if touchLayout then 4 else -10) })
end

function HUDController.flash(name: string)
	local b = bars[name]
	if not b then
		return
	end
	lastChange = os.clock()
	Kit.kick(0.25)
	-- light flares off the meter and is gone
	local flare = Art.sprite("Slash", { Name = "Flare", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ImageColor3 = C.RedSoft, ImageTransparency = 0.1, ZIndex = 6 }, b.frame)
	local tw = Kit.tween(flare, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { ImageTransparency = 1, Size = UDim2.new(1, 90, 1, 90) })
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
	local was = hum.Health
	local function refresh(instant: boolean?)
		local share = hum.Health / math.max(hum.MaxHealth, 1)
		dying = share <= LOW_HEALTH and hum.Health > 0
		rankSlot.mode(if dying then "lit" else "rest")
		local lost = (was - hum.Health) / math.max(hum.MaxHealth, 1)
		was = hum.Health
		bars.Health.set(share, instant)
		healthWord.set(tostring(math.ceil(hum.Health)))
		healthWord.tint(if dying then C.RedSoft else C.Paper)
		lastChange = os.clock()
		if lost > 0.01 and not instant then
			-- what was lost stays white for a moment, and the number jumps
			Kit.kick(0.25 + lost * 4)
			healthWord.slam(1.35 + math.min(lost * 2, 0.5))
		end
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
		bars.Stamina.frame.Position = UDim2.new(0.5, 0, 1, if touchLayout then -34 else -152)
		place(true)
	end)
	local fades = { Kit.fader(vitals), Kit.fader(bars.Stamina.frame) }
	State.menuChanged:Connect(function(open)
		for _, fade in fades do
			fade(not open)
		end
	end)

	StateKeys.observe(player, "Rating", function(v)
		rankWord.set(v)
		rankWord.slam(2)
		rankSlot.flash()
	end)
	StateKeys.observe(player, "Money", function(v)
		moneyWord.set("¥" .. Kit.comma(v))
		moneyWord.slam(1.25)
	end)
	local watched = Kit.fader(suspicion, 0.4, 0.5)
	StateKeys.observe(player, "Suspicion", function(v)
		watched(v > 0)
		if v > 0 then
			suspicionText.Text = `Suspicion {math.ceil(v)}%`
		end
	end)
	StateKeys.observe(player, "Hunger", function(v)
		bars.Hunger.set(1 - v / 100)
		bars.Hunger.tint(if v >= HUNGRY then C.RedSoft else C.Bone)
		local text = if v >= STARVING then "Starving" elseif v >= HUNGRY then "Hungry" else "Fed"
		if hungerText.Text ~= text then
			hungerText.Text = text
			hungerText.TextColor3 = if v >= HUNGRY then C.RedSoft else C.Paper
			lastChange = os.clock()
		end
	end)

	StateKeys.observe(player, "Side", function(v) -- Wardens do not hunger
		bars.Hunger.frame.Visible, hungerText.Visible = v ~= "Warden", v ~= "Warden"
	end)

	local function level()
		local lv, xp = player:GetAttribute("Level"), player:GetAttribute("Xp")
		if type(lv) == "number" and type(xp) == "number" then
			levelText.Text = `Lv {lv}`
			bars.Xp.set(if lv >= SkillTrees.MAX_LEVEL then 1 else xp / SkillTrees.need(lv))
		end
	end
	player:GetAttributeChangedSignal("Level"):Connect(level)
	player:GetAttributeChangedSignal("Xp"):Connect(level)
	level()
	local showEarned, showRise = Kit.fader(earned, 0.25, 0.5), Kit.fader(rise, 0.3, 0.6)
	showEarned(false, true)
	showRise(false, true)
	local sum, run = 0, 0
	Net.event("Progress", "Gain").OnClientEvent:Connect(function(amount: number, reason: string, levels: number)
		run += 1
		local mine = run
		sum += amount
		earnedText.Text = `+{Kit.comma(sum)} XP   {reason}`
		showEarned(true)
		lastChange = os.clock()
		if levels > 0 then
			riseWord.set(`Level {player:GetAttribute("Level") or ""}`)
			local key = if Kit.device() == "Touch" then "Open the menu" elseif Kit.device() == "Gamepad" then "D-pad right" else "Press M"
			riseText.Text = `{levels} new skill {if levels == 1 then "point" else "points"}. {key} to spend {if levels == 1 then "it" else "them"}.`
			showRise(true)
			riseWord.slam(1.5)
			Sound.play("Full", 0.8)
			task.delay(4, function()
				if run == mine then
					showRise(false)
				end
			end)
		end
		task.delay(4, function()
			if run == mine then
				sum = 0
				showEarned(false)
				showRise(false)
			end
		end)
	end)

	local staminaShown = true
	local fullSince = os.clock()
	local function stamina()
		local share = StateKeys.get(player, "Stamina") / math.max(StateKeys.get(player, "MaxStamina"), 1)
		local tired = player:GetAttribute("Exhausted") == true or share < STAMINA_LOW
		bars.Stamina.set(share)
		bars.Stamina.tint(if tired then C.Red else C.Bone)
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
		local red = if dying and not State.menuOpen then 0.25 + 0.25 * wave else 1
		edge.ImageTransparency += (red - edge.ImageTransparency) * 0.15
		local rest = State.settings.QuietHud == true and hunger < HUNGRY and bars.Health.share() > 0.99 and now - lastChange > QUIET_AFTER
		if rest ~= away then
			away = rest
			place()
		end
	end)
end

return HUDController
