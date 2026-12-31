--!strict
-- The pages of the menu. Each builder fills a frame Pages.WIDTH wide and keeps it up to date by itself.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local StateKeys = require(Hollow:WaitForChild("StateKeys"))
local Combat = Hollow:WaitForChild("Combat")
local Kits = require(Combat:WaitForChild("Kits"))
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Icons = require(Ui:WaitForChild("Icons"))
local Kit = require(Ui:WaitForChild("Kit"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))

local player = Players.LocalPlayer
local C, T = Theme.Color, Theme.Text

local Pages = {}
Pages.WIDTH = 520
Pages.build = {} :: { [string]: (Frame) -> () }

local W = Pages.WIDTH
local HALF = (W - 32) / 2

local function heading(text: string, y: number, parent: Instance): TextLabel
	return Kit.title(text, 22, { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(W, 28), TextColor3 = C.Paper }, parent)
end

local function onCharacter(fn: (Model) -> ())
	if player.Character then
		task.spawn(fn, player.Character)
	end
	player.CharacterAdded:Connect(fn)
end

-- ------------------------------------------------------------------ status
type Meter = { bar: Kit.Bar, value: TextLabel, note: TextLabel }

local function meter(label: string, color: Color3, x: number, y: number, parent: Instance): Meter
	local f = Kit.box({ Name = label, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(HALF, 84) }, parent)
	Kit.text(label, { Position = UDim2.fromOffset(0, 5), FontFace = Theme.Font.Bold }, f)
	local value = Kit.title("", 22, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(HALF, 0), Size = UDim2.fromOffset(150, 28), TextXAlignment = Enum.TextXAlignment.Right }, f)
	local note = Kit.text("", { Name = "Note", Position = UDim2.fromOffset(0, 52), Size = UDim2.fromOffset(HALF, 34), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = T.Small, TextColor3 = C.Mute }, f)
	return { bar = Kit.bar(HALF, 16, { Position = UDim2.fromOffset(0, 31) }, color, C.Mute, f), value = value, note = note }
end

function Pages.build.Status(page: Frame)
	-- the ladder of ranks, with the player's own in a splash of blood
	heading("Rank", 0, page)
	local n = #StateKeys.RATINGS
	local steps: { [string]: { letter: TextLabel, blot: ImageLabel } } = {}
	Art.sprite("Line", { Position = UDim2.fromOffset(-6, 84), Size = UDim2.fromOffset(W + 30, 14), ImageColor3 = C.InkSoft }, page)
	for i, rank in StateKeys.RATINGS do
		local cell = Kit.box({ Name = rank, Position = UDim2.fromOffset((i - 1) * W / n, 34), Size = UDim2.fromOffset(W / n, 50) }, page)
		local blot = Art.sprite("Splash", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(112, 112), ImageColor3 = C.Red }, cell)
		steps[rank] = { blot = blot, letter = Kit.title(rank, 24, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 1, ZIndex = 2 }, cell) }
	end
	StateKeys.observe(player, "Rating", function(v)
		for rank, step in steps do
			local on = rank == v
			step.blot.Visible = on
			step.letter.TextColor3 = if on then C.Paper else C.Mute
			step.letter.TextTransparency = if on then 0 else 0.35
			step.letter.TextSize = if on then 36 else 24
		end
	end)

	local right = HALF + 32
	local health = meter("Health", C.Red, 0, 122, page)
	onCharacter(function(char)
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if hum then
			local function refresh()
				health.bar.set(hum.Health / math.max(hum.MaxHealth, 1))
				health.value.Text = `{math.ceil(hum.Health)} / {math.ceil(hum.MaxHealth)}`
			end
			refresh()
			hum.HealthChanged:Connect(refresh)
		end
	end)
	health.note.Text = "Heals slowly by itself."

	local stamina = meter("Stamina", C.Paper, right, 122, page)
	stamina.note.Text = "Spent by sprinting and dodging."
	local function refreshStamina()
		local now, max = StateKeys.get(player, "Stamina"), StateKeys.get(player, "MaxStamina")
		stamina.bar.set(now / math.max(max, 1))
		stamina.value.Text = `{math.floor(now)} / {math.floor(max)}`
	end
	refreshStamina()
	player:GetAttributeChangedSignal("Stamina"):Connect(refreshStamina)
	player:GetAttributeChangedSignal("MaxStamina"):Connect(refreshStamina)

	local food = meter("Food", C.Paper, 0, 222, page)
	StateKeys.observe(player, "Hunger", function(v)
		food.bar.set(1 - v / 100)
		food.bar.tint(if v >= 60 then C.RedSoft else C.Paper)
		food.value.Text = if v >= 85 then "STARVING" elseif v >= 60 then "HUNGRY" else "FED"
		food.note.Text = if v >= 85
			then "You are slower, and your body is giving out."
			elseif v >= 60 then "Human food won't help."
			else "Runs down with time."
	end)

	local suspicion = meter("Suspicion", C.Amber, right, 222, page)
	suspicion.note.Text = "How closely the city is watching you."
	StateKeys.observe(player, "Suspicion", function(v)
		suspicion.bar.set(v / 100)
		suspicion.value.Text = `{math.floor(v)}%`
	end)

	-- morality runs both ways from the middle
	heading("Morality", 326, page)
	local verdict = Kit.title("", 22, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(W, 326), Size = UDim2.fromOffset(200, 28), TextXAlignment = Enum.TextXAlignment.Right }, page)
	local track = Kit.bar(W, 10, { Name = "Morality", Position = UDim2.fromOffset(0, 368) }, Color3.new(1, 1, 1), C.Mute, page)
	Kit.make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C.Red), ColorSequenceKeypoint.new(0.5, C.InkSoft), ColorSequenceKeypoint.new(1, C.Paper) }) }, Art.sprite("Bar", { Size = UDim2.fromScale(1, 1), ZIndex = 4 }, track.frame))
	local mark = Kit.diamond(34, { Name = "Mark", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 5 }, track.frame)
	Kit.text("Ruthless", { Position = UDim2.fromOffset(0, 388), TextSize = T.Small, TextColor3 = C.Mute }, page)
	Kit.text("Compassionate", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(W, 388), TextSize = T.Small, TextColor3 = C.Mute }, page)
	StateKeys.observe(player, "Morality", function(v)
		Kit.tween(mark, Theme.Tween.Move, { Position = UDim2.fromScale((v + 100) / 200, 0.5) })
		verdict.Text = if v <= -20 then "RUTHLESS" elseif v >= 20 then "COMPASSIONATE" else "UNDECIDED"
	end)

	heading("Yen", 432, page)
	local money = Kit.title("", 30, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(W, 426), Size = UDim2.fromOffset(300, 38), TextXAlignment = Enum.TextXAlignment.Right }, page)
	StateKeys.observe(player, "Money", function(v)
		money.Text = "¥" .. Kit.comma(v)
	end)

	heading("Player fights", 480, page)
	local score = Kit.title("", 30, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(W, 474), Size = UDim2.fromOffset(300, 38), TextXAlignment = Enum.TextXAlignment.Right }, page)
	local function refreshScore()
		score.Text = `{Kit.comma(StateKeys.get(player, "Kills"))} WON, {Kit.comma(StateKeys.get(player, "Deaths"))} LOST`
	end
	refreshScore()
	player:GetAttributeChangedSignal("Kills"):Connect(refreshScore)
	player:GetAttributeChangedSignal("Deaths"):Connect(refreshScore)
	Kit.box({ Name = "End", Size = UDim2.fromOffset(1, 522) }, page)
end

-- ------------------------------------------------------------------ kagune
type MoveInfo = { icon: string, name: string, keys: { string }, text: string, move: string? }
local FORMS: { { form: string, text: string, moves: { MoveInfo } } } = {
	{
		form = "Marrow",
		text = "Four arms of bone and sinew. The fastest combos, and Skewer pulls runners back.",
		moves = {
			{ icon = "Lash", name = "Lash", keys = { "M1", "R2" }, text = "Four hits. The last one slams down and launches." },
			{ icon = "Skewer", name = "Skewer", keys = { "E", "Y" }, text = "Thrusts straight ahead and drags the target to you.", move = "Skewer" },
		},
	},
	{
		form = "Myriad",
		text = "Three armoured tails. Long reach, and Carapace turns a hit against its attacker.",
		moves = {
			{ icon = "Rend", name = "Rend", keys = { "M1", "R2" }, text = "Four hits. The last one drills through with all three tails." },
			{ icon = "Burrow", name = "Burrow", keys = { "E", "Y" }, text = "The tails dive and close like a jaw under the nearest target.", move = "Burrow" },
			{ icon = "Carapace", name = "Carapace", keys = { "R", "L2" }, text = "Wrap yourself up. A hit bursts the shell on everyone near.", move = "Carapace" },
		},
	},
	{
		form = "Lantern",
		text = "Burning moth wings. Wide attacks that hit all round, and a dive to close in. T to fly outside fights.",
		moves = {
			{ icon = "Lash", name = "Lash", keys = { "M1", "R2" }, text = "Wing cut, spin, a storm of burning scales, then both wings clap shut and launch." },
			{ icon = "Nightdive", name = "Nightdive", keys = { "E", "Y" }, text = "A low dive to a target up to 18 studs away. The wings shut on it like scissors.", move = "Nightdive" },
		},
	},
	{
		form = "Bellwether",
		text = "A tank: a horned gauntlet on each arm and a serpent for a tail. The slowest punches, and the hardest hits of all.",
		moves = {
			{ icon = "Toll", name = "Toll", keys = { "M1", "R2" }, text = "A right hook, a left hook, a clap that drags them in, then both fists come down together." },
			{ icon = "Stampede", name = "Stampede", keys = { "E", "Y" }, text = "You charge behind both fists. Hits up to 24 studs away.", move = "Stampede" },
			{ icon = "Devour", name = "Devour", keys = { "R", "L2" }, text = "Your tail bites 21 studs out and hauls its catch back to your fists.", move = "Devour" },
		},
	},
	{
		form = "Stormline",
		text = "Blades on your arms and legs, and lightning. The fastest hits, but only up close.",
		moves = {
			{ icon = "Jolt", name = "Jolt", keys = { "M1", "R2" }, text = "A straight punch, an elbow, a spinning kick, then a somersault that brings the heel down." },
			{ icon = "Surge", name = "Surge", keys = { "E", "Y" }, text = "A low dash that crosses both arms on a target up to 22 studs away.", move = "Surge" },
			{ icon = "Tempest", name = "Tempest", keys = { "R", "L2" }, text = "Up on your hands with your legs out, spinning. Four quick hits on everyone near.", move = "Tempest" },
		},
	},
}

function Pages.build.Kagune(page: Frame)
	local TAB, ROW = 46, 118
	local GAP = 20
	local COLS, LINE = 3, 14 -- tabs a line, and the space between lines
	local TAB_W = math.floor((W - GAP * (COLS - 1)) / COLS)
	local tabsHigh = math.ceil(#FORMS / COLS) * (TAB + LINE) - LINE
	local sheets: { Frame } = {}
	local tabs: { { sweep: ImageLabel, used: TextLabel, label: TextLabel } } = {}
	local keyLabels: { { label: TextLabel, keys: { string } } } = {}
	local open = 1
	local function pick(i: number)
		open = i
		for k, sheet in sheets do
			sheet.Visible = k == i
			tabs[k].sweep.ImageColor3 = if k == i then C.Red else C.InkSoft
			tabs[k].label.TextColor3 = if k == i then C.Paper else C.Mute
		end
	end
	for i, info in FORMS do
		local button = Kit.make("TextButton", { Name = info.form, Position = UDim2.fromOffset((i - 1) % COLS * (TAB_W + GAP), (i - 1) // COLS * (TAB + LINE)), Size = UDim2.fromOffset(TAB_W, TAB), BackgroundTransparency = 1, Text = "" }, page)
		local sweep = Art.sprite("Bar", { Size = UDim2.fromScale(1, 1) }, button)
		local label = Kit.title((Kits :: any)[info.form].name, 21, { Position = UDim2.fromOffset(18, 0), Size = UDim2.fromOffset(TAB_W - 36, TAB), ZIndex = 2 }, button)
		tabs[i] = { sweep = sweep, label = label, used = Kit.key("In use", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 1, -2), ZIndex = 3 }, button) }

		local sheet = Kit.box({ Name = info.form .. "Moves", Position = UDim2.fromOffset(0, tabsHigh + 16), Size = UDim2.fromOffset(W, 34 + #info.moves * ROW) }, page)
		sheets[i] = sheet
		Kit.text(info.text, { Size = UDim2.fromOffset(W, 22), TextColor3 = C.Mute }, sheet)
		for j, m in info.moves do
			local row = Kit.box({ Name = m.name, Position = UDim2.fromOffset(0, 40 + (j - 1) * ROW), Size = UDim2.fromOffset(W, ROW) }, sheet)
			Art.sprite("Panel", { Position = UDim2.fromOffset(44, 2), Size = UDim2.fromOffset(W - 44, 88), ImageColor3 = C.InkSoft, ImageTransparency = 0.5 }, row)
			local tile = Kit.tile(m.icon, 92, m.keys[1], { ZIndex = 2 }, row)
			table.insert(keyLabels, { label = tile.key, keys = m.keys })
			local cooldown = if m.move then Kits.cooldown(Kits.find(m.move) :: any) else 0
			Kit.title(m.name, 24, { Position = UDim2.fromOffset(112, 8), ZIndex = 2 }, row)
			if cooldown > 0 then
				Kit.text(`{cooldown} s cooldown`, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(W - 60, 14), TextSize = T.Small, FontFace = Theme.Font.Bold, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 2 }, row)
			end
			Kit.text(m.text, { Position = UDim2.fromOffset(112, 40), Size = UDim2.fromOffset(W - 112 - 60, 44), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 16, ZIndex = 2 }, row)
		end
		Kit.button(button, function(on)
			if i ~= open then
				label.TextColor3 = if on then C.Paper else C.Mute
			end
		end, function()
			pick(i)
		end)
	end
	Kit.onDevice(function(device)
		for _, k in keyLabels do
			k.label.Text = k.keys[if device == "Gamepad" then 2 else 1]
			k.label.Visible = device ~= "Touch"
		end
	end)
	-- the form in use opens first, and again whenever the player switches
	onCharacter(function(char)
		local function refresh()
			local name = Kits.of(char).name
			for i, info in FORMS do
				local used = (Kits :: any)[info.form].name == name
				tabs[i].used.Visible = used
				if used then
					pick(i)
				end
			end
		end
		refresh()
		char:GetAttributeChangedSignal("KaguneForm"):Connect(refresh)
	end)
	pick(open)
end

-- ------------------------------------------------------------------ controls
local CONTROLS = {
	{ "Fight" },
	{ "Draw or put away the kagune", "1", "D-pad ↓" },
	{ "Switch kagune", "G", "D-pad ↑" },
	{ "Combo (tap or hold)", "M1", "R2" },
	{ "Air combo (hold during a combo)", "Space", "A" },
	{ "First ability", "E", "Y" },
	{ "Second ability", "R", "L2" },
	{ "Block (hold)", "F", "L1" },
	{ "Parry (tap just before a hit)", "F", "L1" },
	{ "Punish (dash through a hit)", "Q", "B" },
	{ "Break out of a combo (after enough hits)", "Q", "B" },
	{ "Devour someone who is down", "B", "X" },
	{ "Shiftlock", "Left Ctrl", "R3" },
	{ "Move" },
	{ "Dash", "Q", "B" },
	{ "Sprint (hold)", "Shift", "L3" },
	{ "Roll (tap)", "Shift", "" },
	{ "Jump", "Space", "A" },
	{ "Lantern Moth: fly, again to glide down", "T", "D-pad ←" },
	{ "Flying: up", "Space", "A" },
	{ "Flying: down (or look down)", "C", "Look down" },
	{ "Flying: fast", "Shift", "L3" },
	{ "Turn the camera", "Hold M2", "Right stick" },
	{ "Free the mouse in shiftlock", "Left Alt", "" },
	{ "Menu", "M", "D-pad →" },
}

function Pages.build.Controls(page: Frame)
	local ROW, COL = 31, { W - 110, W }
	local y = 0
	for i, c in CONTROLS do
		if #c == 1 then
			y += if i > 1 then 14 else 0
			heading(c[1], y, page)
			if i == 1 then
				for k, name in { "Keyboard", "Gamepad" } do
					Kit.text(name, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(COL[k], y + 8), TextSize = T.Small, TextColor3 = C.Mute, TextXAlignment = Enum.TextXAlignment.Right }, page)
				end
			end
			y += 32
			continue
		end
		local row = Kit.box({ Name = c[1], Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(W, ROW) }, page)
		Kit.make("Frame", { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.InkSoft }, row)
		Kit.text(c[1], { Size = UDim2.new(1, -200, 1, 0) }, row)
		for k = 1, 2 do
			if c[k + 1] ~= "" then
				Kit.key(c[k + 1], { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, COL[k], 0.5, 0), Size = UDim2.fromOffset(24, 21), TextSize = 15 }, row)
			end
		end
		y += ROW
	end
	Kit.box({ Name = "End", Size = UDim2.fromOffset(1, y + 8) }, page)
end

-- ------------------------------------------------------------------ settings
type Choice = { value: any, text: string }
local SETTINGS: { { key: string, name: string, text: string, choices: { Choice } } } = {
	{ key = "HudScale", name = "HUD size", text = "Bars, abilities and hints.", choices = { { value = 0.8, text = "Small" }, { value = 1, text = "Normal" }, { value = 1.15, text = "Large" }, { value = 1.3, text = "Largest" } } },
	{ key = "QuietHud", name = "Quiet HUD", text = "Health and hunger slide away while nothing is wrong.", choices = { { value = false, text = "Off" }, { value = true, text = "On" } } },
	{ key = "CameraShake", name = "Camera shake", text = "Hits, landings and slams.", choices = { { value = 0, text = "Off" }, { value = 0.5, text = "Half" }, { value = 1, text = "Full" } } },
	{ key = "MouseSpeed", name = "Mouse speed", text = "How fast the mouse turns the camera.", choices = { { value = 0.5, text = "50%" }, { value = 0.75, text = "75%" }, { value = 1, text = "100%" }, { value = 1.25, text = "125%" }, { value = 1.5, text = "150%" }, { value = 2, text = "200%" } } },
}

function Pages.build.Settings(page: Frame)
	local ROW = 84
	for i, s in SETTINGS do
		local row = Kit.box({ Name = s.key, Position = UDim2.fromOffset(0, (i - 1) * ROW), Size = UDim2.fromOffset(W, ROW) }, page)
		Kit.title(s.name, 22, { Position = UDim2.fromOffset(0, 8), Size = UDim2.fromOffset(260, 28) }, row)
		Kit.text(s.text, { Position = UDim2.fromOffset(0, 38), Size = UDim2.fromOffset(280, 36), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = T.Small, TextColor3 = C.Mute }, row)
		Kit.make("Frame", { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.InkSoft }, row)
		local plate = Art.sprite("Bar", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(W - 112, 40), Size = UDim2.fromOffset(136, 46), ImageColor3 = C.InkSoft }, row)
		local value = Kit.title("", 21, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }, plate)
		local index = 1
		for k, c in s.choices do
			if c.value == State.settings[s.key] then
				index = k
			end
		end
		local ends: { { icon: Icons.Icon, last: number } } = {}
		local function refresh()
			value.Text = string.upper(s.choices[index].text)
			for _, e in ends do
				e.icon.setAlpha(if index == e.last then 0.75 else 0)
			end
		end
		for _, side in { { "Left", -1, W - 200, 1 }, { "Right", 1, W - 24, #s.choices } } :: { { any } } do
			local btn = Kit.make("TextButton", { Name = side[1], AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(side[3], 40), Size = UDim2.fromOffset(48, 48), BackgroundTransparency = 1, Text = "" }, row)
			local blot = Art.sprite("Splash", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(2.2, 2.2), ImageColor3 = C.Red, ImageTransparency = 1 }, btn)
			table.insert(ends, { icon = Icons.new(btn, side[1], C.Paper, 3), last = side[4] })
			Kit.button(btn, function(on)
				Kit.tween(blot, Theme.Tween.Fast, { ImageTransparency = if on then 0 else 1 })
			end, function()
				index = math.clamp(index + side[2], 1, #s.choices)
				State.set(s.key, s.choices[index].value)
				refresh()
			end)
		end
		refresh()
	end
	Kit.text("Settings last until you leave the game.", { Position = UDim2.fromOffset(0, #SETTINGS * ROW + 14), Size = UDim2.fromOffset(W, 20), TextSize = T.Small, TextColor3 = C.Mute }, page)
end

return Pages
