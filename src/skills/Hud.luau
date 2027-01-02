--!strict
--[[
	The moves, bottom centre: black diamonds (Kit.slot), the attack first with its combo marks, then E, the other
	abilities the form has (R, Z, X, and V with its meter), and block, dash and draw smaller at the
	end. Over them the breakout meter (PvP), stamina (HUDController) and the strength of the guard.
	Bottom right: the name and the sign of the kagune the player wears.
	On touch the tiles are hidden: TouchController puts the same state on the touch buttons.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Config = require(Hollow:WaitForChild("Config"))
local Kits = require(Hollow:WaitForChild("Combat"):WaitForChild("Kits"))
local PvP = require(Hollow:WaitForChild("Combat"):WaitForChild("PvP"))
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Sound = require(Ui:WaitForChild("Sound"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))
local PolarityBar = require(script.Parent:WaitForChild("PolarityBar"))
local KaguneVoice = require(script.Parent:WaitForChild("KaguneVoice"))
local WoundBar = require(script.Parent:WaitForChild("WoundBar"))
local CourseBar = require(script.Parent:WaitForChild("CourseBar"))
local GearBar = require(script.Parent:WaitForChild("GearBar"))

local C = Theme.Color
local player = Players.LocalPlayer

local Hud = {}

local moves: Frame
local between: UIListLayout
local charged, pinnedNow = false, false
local emblem: Frame
local sign: ImageLabel
local nameWord: Kit.Word
local hints: Frame
-- by input: "Lash", "Skewer", "Guard", "Draw", "Block", "Dash"
local tiles: { [string]: Kit.Tile } = {}
local ORDER = { "Lash", "Skewer", "Guard", "Third", "Fourth", "Ultimate", "Block", "Dash", "Draw" }
local pips: { Frame } = {}
local combo = 0
local switchKey: TextLabel
local switch: { holder: Frame }
local fly: { holder: Frame, key: TextLabel, label: TextLabel }
local KEYS = {
	Lash = { "M1", "R2" },
	Skewer = { "E", "Y" },
	Guard = { "R", "L2" },
	Third = { "Z", "R1" },
	Fourth = { "X", "X" },
	Ultimate = { "V", "D-pad ←" },
	Draw = { "1", "D-pad ↓" },
	Block = { "F", "L1" },
	Dash = { "Q", "B" },
	Form = { "G", "D-pad ↑" },
	Fly = { "T", "D-pad ←" },
}
local guard: { holder: Frame, show: Kit.Fade, on: boolean, bar: Kit.Bar, word: Kit.Word }
local breakout: { holder: Frame, show: Kit.Fade, cells: { Frame } }
local polarity: PolarityBar.Bar -- Stormline's
local wounds: WoundBar.Bar -- Executioner's
local courses: CourseBar.Bar -- Aristocrat's
local gears: GearBar.Bar -- Ratchet's
local teethNow = 0 -- what Overwind would spend, on its tile
local polar, cutting, tabled, geared, touch = false, false, false, false, false
local platesNow = 0 -- what Carve would spend, on its tile
local openNow = 0 -- cuts that Reopen would tear, on its tile
local ready = "" -- what Polarity would do, on its tile

--- What stands over the moves: with the polarity bar there, the rest makes room for it.
local function place()
	local lift = (if touch then 100 else 0) - (if cutting or tabled or geared then 38 elseif polar then 20 else 0)
	guard.holder.Position = UDim2.new(0.5, 0, 1, -180 + lift - (if cutting or tabled or geared then 4 else 0))
	breakout.holder.Position = UDim2.new(0.5, 0, 1, -170 + lift)
	polarity.holder.Position = UDim2.new(0.5, 0, 1, if touch then -46 else -162)
	wounds.holder.Position = UDim2.new(0.5, 0, 1, if touch then -40 else -150)
	courses.holder.Position = UDim2.new(0.5, 0, 1, if touch then -38 else -148)
	gears.holder.Position = UDim2.new(0.5, 0, 1, if touch then -44 else -154)
end

local function hint(name: string, key: string, order: number, parent: Instance): { holder: Frame, key: TextLabel, label: TextLabel }
	local holder = Kit.box({ Name = name, LayoutOrder = order, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X }, parent)
	Kit.row(holder, 6)
	return {
		holder = holder,
		key = Kit.key(key, { LayoutOrder = 1 }, holder),
		label = Kit.text(name, { LayoutOrder = 2, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextSize = Theme.Text.Small, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4 }, holder),
	}
end

--- A short thin line, for things that are counted.
local function notch(order: number, w: number, h: number, parent: Instance): Frame
	local bed = Kit.make("Frame", { LayoutOrder = order, Size = UDim2.fromOffset(w, h), BackgroundColor3 = C.Edge, BackgroundTransparency = 0.25 }, parent)
	return Kit.make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Mute, ZIndex = 2 }, bed)
end

local function paintCombo()
	for i, p in pips do
		local on = i <= combo
		Kit.tween(p, if on then Theme.Tween.Press else Theme.Tween.Fade, { BackgroundColor3 = if on then State.accent:Lerp(Color3.new(1, 1, 1), 0.12) else C.Paper, BackgroundTransparency = if on then 0 else 0.72 })
	end
end

function Hud.init()
	local gui = Kit.gui("HollowCombatHUD", 4)
	local root = Kit.root(gui, 0.72, true)

	-- the moves
	moves = Kit.box({ Name = "Moves", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(500, 140) }, root)
	Art.sprite("Glow", { Name = "Shade", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 70), Size = UDim2.fromOffset(720, 260), ImageColor3 = C.Ink, ImageTransparency = 0.45, ZIndex = 0 }, moves)

	local row = Kit.box({ Name = "Tiles", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 124), ZIndex = 3 }, moves)
	between = Kit.row(row, 14, { HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom })
	for order, input in ORDER do
		local small = input == "Block" or input == "Dash" or input == "Draw"
		local edge = if input == "Lash" then "SlotMain" elseif input == "Ultimate" then "SlotLast" elseif small then "SlotSmall" else "SlotEdge"
		local art = if Art.has(input) then input else "Carapace"
		tiles[input] = Kit.tile(edge, art, if input == "Lash" then 90 elseif small then 52 else 76, KEYS[input][1], { Name = input, LayoutOrder = order }, row)
	end
	tiles.Block.title.Text = "Block"
	tiles.Dash.title.Text = "Dash"
	for _, input in { "Guard", "Third", "Fourth", "Ultimate" } do
		tiles[input].frame.Visible = false
	end

	-- combo marks along the two upper sides of the attack: lines that light up from left to right
	for i, share in { 0.14, 0.38, 0.62, 0.86 } do
		pips[i] = notch(i, 16, 3, tiles.Lash.frame)
		local bed = pips[i].Parent :: Frame
		local left = share < 0.5
		local up = if left then share * 2 else (1 - share) * 2
		bed.AnchorPoint = Vector2.new(0.5, 0.5)
		bed.Position = UDim2.fromOffset(90 * share + (if left then -8 else 8), 45 - 45 * up - 8)
		bed.Rotation = if left then -45 else 45
	end

	-- breaking out of a combo: one cell for every hit taken
	local b = Kit.box({ Name = "Breakout", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -170), Size = UDim2.fromOffset(300, 12), Visible = false }, root)
	Kit.row(b, 4)
	local cells: { Frame } = {}
	local cellW = (300 - 4 * (PvP.BREAKOUT_HITS - 1)) / PvP.BREAKOUT_HITS
	for i = 1, PvP.BREAKOUT_HITS do
		cells[i] = notch(i, cellW, 3, b)
	end
	breakout = { holder = b, show = Kit.fader(b, 0.15, 0.35), cells = cells }

	-- the kagune: its sign and its name over a hairline
	emblem = Kit.box({ Name = "Kagune", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -28, 1, -20), Size = UDim2.fromOffset(320, 90) }, root)
	Art.sprite("Glow", { Name = "Shade", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 60, 0.5, 10), Size = UDim2.fromOffset(560, 240), ImageColor3 = C.Ink, ImageTransparency = 0.45, ZIndex = 0 }, emblem)
	sign = Art.sprite("SignMarrow", { Name = "Sign", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 1, -48), Size = UDim2.fromOffset(38, 38), ZIndex = 2 }, emblem)
	nameWord = Kit.letters("", 22, { Name = "Name", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -44, 1, -47), MaxWidth = 230, ZIndex = 2 }, emblem)
	Kit.line({ Name = "Under", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 1, -29), Size = UDim2.fromOffset(280, 1), BackgroundTransparency = 0.55 }, 1, 0, emblem)
	hints = Kit.box({ Name = "Hints", AnchorPoint = Vector2.new(1, 1), Size = UDim2.fromOffset(200, 20), ZIndex = 2 }, emblem)
	Kit.row(hints, 14, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
	fly = hint("Fly", KEYS.Fly[1], 1, hints)
	fly.holder.Visible = false
	switch = hint("Switch", KEYS.Form[1], 2, hints)
	switchKey = switch.key

	local g = Kit.box({ Name = "Guard", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -178), Size = UDim2.fromOffset(260, 28), Visible = false }, root)
	guard = {
		holder = g,
		on = false,
		show = Kit.fader(g, 0.12, 0.35),
		word = Kit.letters("Guard", 16, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) }, g),
		bar = Kit.bar(260, 4, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1) }, C.Bone, C.Red, g),
	}

	polarity = PolarityBar.new(root)
	wounds = WoundBar.new(root)
	courses = CourseBar.new(root)
	gears = GearBar.new(root)

	paintCombo()
	Kit.onDevice(function(device)
		local pad = if device == "Gamepad" then 2 else 1
		for input, tile in tiles do
			tile.key.Text = KEYS[input][pad]
		end
		switchKey.Text = KEYS.Form[pad]
		hints.Position = UDim2.new(1, if device == "Gamepad" then -124 else -190, 1, 0) -- left of the menu's own
		fly.key.Text = KEYS.Fly[pad]
		moves.Visible = device ~= "Touch"
		emblem.Visible = device ~= "Touch"
		touch = device == "Touch"
		place()
	end)
	local fade = Kit.fader(root)
	State.menuChanged:Connect(function(open)
		fade(not open)
	end)
	Hud.setDrawn(false)

	local function watchBreakout(char: Model)
		local function refresh()
			local v = char:GetAttribute("Breakout")
			local n = if type(v) == "number" then math.floor(v * PvP.BREAKOUT_HITS + 0.5) else 0
			breakout.show(n > 0)
			for i, cell in breakout.cells do
				cell.BackgroundColor3 = if n >= PvP.BREAKOUT_HITS then C.Paper else C.Mute
				cell.Visible = i <= n or n == 0 -- they leave as they were
			end
		end
		char:GetAttributeChangedSignal("Breakout"):Connect(refresh)
		refresh()
	end
	if player.Character then
		watchBreakout(player.Character)
	end
	player.CharacterAdded:Connect(watchBreakout)

	-- the dash belongs to the character controller, which tells of every one
	local controller = script.Parent.Parent:FindFirstChild("CharacterController")
	if controller then
		local movement = require(controller) :: any
		movement.dodged:Connect(function(_, kind: string)
			if kind == "Dash" then
				task.spawn(function()
					Hud.pulse("Dash")
					local total = Config.Dodges.Dash.Cooldown
					local untilAt = os.clock() + total
					while os.clock() < untilAt do
						Hud.setCooldown("Dash", untilAt - os.clock(), total)
						task.wait()
					end
					Hud.setCooldown("Dash", 0, total)
				end)
			end
		end)
	end
end

--- Name and paint the tiles after the moves of a kagune form (shared Combat/Kits).
function Hud.setKit(kit: { name: string, Skewer: string, Guard: string?, Third: string?, Fourth: string?, Ultimate: string?, flies: boolean?, lash: string? })
	local form = "Marrow"
	for id, k in Kits :: any do
		if k == kit then
			form = id
		end
	end
	local changed = form ~= State.form or nameWord.width() == 0
	State.setForm(form)
	local light = Theme.lightOf(form)
	Art.set(sign, "Sign" .. form)
	fly.holder.Visible = kit.flies == true
	nameWord.set(kit.name)
	local titles: { [string]: string } = { Lash = kit.lash or (if kit.Guard then "Rend" else "Lash"), Skewer = kit.Skewer, Guard = kit.Guard or "", Third = kit.Third or "", Fourth = kit.Fourth or "", Ultimate = kit.Ultimate or "" }
	for input, title in titles do
		local t = tiles[input]
		t.title.Text = if title == "TenThousandThorns" then "Thorns" elseif title == "DeathSentence" then "Sentence" elseif title == "GrandBanquet" then "Banquet" else title -- the whole name does not fit
		local art = if input == "Lash" then light.art else title
		if Art.has(art) then
			t.set(art)
			State.moveArt[input] = art
		end
	end
	ready = ""
	polar, cutting, tabled, geared = form == "Stormline", form == "Executioner", form == "Aristocrat", form == "Ratchet"
	openNow, platesNow, teethNow = 0, 0, 0
	switch.holder.Visible = not geared -- a Warden has one weapon
	tiles.Fourth.glow(false)
	tiles.Third.glow(false)
	place()
	local extra = 0
	for _, input in { "Guard", "Third", "Fourth", "Ultimate" } do
		local has = (kit :: any)[input] ~= nil
		tiles[input].frame.Visible = has
		extra += if has then 1 else 0
	end
	-- a full kit sits closer together
	local full = extra > 1
	between.Padding = UDim.new(0, if full then 7 else 14)
	moves.Size = UDim2.fromOffset(if full then 760 else 500, 140)
	if changed then
		nameWord.slam(1.3)
		sign.ImageTransparency = 1
		Kit.tween(sign, Theme.Tween.Fade, { ImageTransparency = 0 })
	end
	Hud.setDrawn(State.drawn)
end

--- In combat with another player the wings are grounded: the hint is dimmed.
function Hud.setGrounded(on: boolean)
	fly.key.BackgroundTransparency = if on then 0.6 else 0.1
	fly.label.TextColor3 = if on then C.Mute else C.Paper
end

--- Whether the kagune is out. While it is away the moves do nothing, so they are dimmed.
local wave = 0
function Hud.setDrawn(out: boolean)
	local new = out ~= State.drawn
	State.drawn = out
	tiles.Draw.title.Text = if out then "Sheathe" else "Draw"
	tiles.Draw.glow(not out) -- the way in
	nameWord.tint(if out then C.Paper else C.Mute, Theme.Tween.Fade)
	Kit.tween(sign, Theme.Tween.Fade, { ImageColor3 = if out then State.tone:Lerp(Color3.new(1, 1, 1), 0.2) else C.Mute })
	for input, t in tiles do
		if input ~= "Draw" and input ~= "Dash" then
			if not (new and out) then
				t.dim(not out or (input == "Ultimate" and not charged))
			end
		end
	end
	-- coming out, it wakes the moves one after the other
	wave += 1
	if new and out then
		local mine = wave
		local i = 0
		for _, input in ORDER do
			local t = tiles[input]
			if input ~= "Draw" and input ~= "Dash" and t.frame.Visible then
				i += 1
				task.delay(i * 0.05, function()
					if mine == wave then
						t.dim(input == "Ultimate" and not charged)
						t.wake()
					end
				end)
			end
		end
	end
end

--- The ultimate's meter, 0..1. Full, its tile wakes.
function Hud.setMeter(share: number)
	tiles.Ultimate.fill(share)
	if (share >= 1) ~= charged then
		charged = share >= 1
		tiles.Ultimate.glow(charged)
		tiles.Ultimate.dim(not State.drawn or not charged)
		if charged and tiles.Ultimate.frame.Visible then
			tiles.Ultimate.pulse()
			if not ((cutting and KaguneVoice.bar("Executioner", "full")) or (tabled and KaguneVoice.bar("Aristocrat", "full"))) then
				Sound.play("Full")
			end
		end
		State.charged = charged
	end
end

--- Stormline's bar, every frame. `out`, `into`: how many people Polarity would throw and drag now, which
--- its tile says.
function Hud.setPolarity(level: number, pole: number, dynamo: boolean, out: number, into: number, dt: number)
	polarity.show(polar and State.drawn)
	if not polar then
		return
	end
	polarity.set(level, pole, dynamo, dt)
	local now = if out > 0 and into > 0 then "Both" elseif out > 0 then "Repel" elseif into > 0 then "Attract" else "Polarity"
	if now ~= ready then
		ready = now
		tiles.Fourth.title.Text = now
		tiles.Fourth.glow(now ~= "Polarity")
	end
end

--- Executioner's bar, every frame: the cuts Reopen would tear now, and how Raw Molt has left us. `left`: seconds
--- until some of that has grown back.
function Hud.setWounds(cuts: number, raw: number, left: number)
	local char = player.Character
	wounds.show(((cutting and State.drawn) or raw > 0) and not (char and char:GetAttribute("Downed") == true)) -- DownController's line stands there
	wounds.set(cuts, raw, left)
	if cutting and cuts ~= openNow then
		if (cuts > 0) ~= (openNow > 0) then
			tiles.Third.glow(cuts > 0)
		end
		if cuts >= 5 and openNow < 5 then
			tiles.Third.pulse() -- as many as it can be: it breaks a block now
		end
		openNow = cuts
	end
end

--- Aristocrat's bar, every frame: the kinds on the table, seconds until they go, whether Carve just took them, and
--- how long Grand Banquet still runs.
function Hud.setCourses(kinds: { string }, left: number, spent: boolean, banquet: number)
	local char = player.Character
	courses.show(tabled and State.drawn and not (char and char:GetAttribute("Downed") == true))
	courses.set(kinds, left, spent, banquet)
	if tabled and #kinds ~= platesNow then
		if (#kinds >= 3) ~= (platesNow >= 3) then
			tiles.Fourth.glow(#kinds >= 3) -- worth spending
		end
		if #kinds >= 5 then
			tiles.Fourth.pulse()
		end
		platesNow = #kinds
	end
end

--- Ratchet's drum, every frame: teeth wound, seconds until they slip, and how long Redline still runs.
function Hud.setGears(teeth: number, left: number, redline: number)
	local char = player.Character
	gears.show(geared and State.drawn and not (char and char:GetAttribute("Downed") == true))
	gears.set(teeth, left, redline)
	if geared and teeth ~= teethNow then
		if (teeth >= 3) ~= (teethNow >= 3) then
			tiles.Fourth.glow(teeth >= 3) -- worth spending
		end
		if teeth >= 5 then
			tiles.Fourth.pulse()
		end
		teethNow = teeth
	end
end

--- What just became of our own cuts ("Cut", "Reopen", "Burst"), for the bar.
function Hud.woundBeat(kind: string, cuts: number)
	wounds.beat(kind, cuts)
end

--- Someone carries our needles: the same key sets them off, so its tile stays lit.
function Hud.setPinned(on: boolean)
	if on ~= pinnedNow then
		pinnedNow = on
		tiles.Third.glow(on)
		tiles.Third.title.Text = if on then "Shatter" else "Splinter"
		tiles.Third.set(tiles.Third.title.Text)
	end
end

--- Guard strength, 0..1. `broken`: it cannot be raised again yet.
function Hud.setGuard(share: number, shown: boolean, broken: boolean)
	if guard.on ~= shown then
		guard.on = shown
		guard.show(shown)
		if shown then
			guard.bar.set(share, true)
		end
	end
	if not shown then
		return
	end
	guard.bar.set(share)
	guard.bar.tint(if broken then C.Red elseif share < 0.35 then C.Amber else C.Bone)
	guard.word.set(if broken then "Guard broken" else "Guard")
	guard.word.tint(if broken then C.RedSoft else C.Paper)
end

--- idx = last lash in the chain (0..4)
function Hud.setCombo(idx: number)
	combo = idx
	paintCombo()
end

function Hud.pulse(which: string)
	local t = tiles[which]
	if t then
		t.pulse()
	end
end

--- remaining, total in seconds
function Hud.setCooldown(which: string, remaining: number, total: number)
	State.cooldowns[which] = { remaining = math.max(remaining, 0), total = total }
	tiles[which].cooldown(remaining, total)
end

return Hud
