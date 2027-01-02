--!strict
--[[
	The pages of the menu. Each builder fills a frame as wide as the screen and keeps it up to date by
	itself. What a page says stands in blocks (`block`) that shrink on low screens and are put in place
	by Pages.layout, so that the middle stays free for the character.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Net = require(Hollow:WaitForChild("Net"))
local Sides = require(Hollow:WaitForChild("Sides"))
local StateKeys = require(Hollow:WaitForChild("StateKeys"))
local Combat = Hollow:WaitForChild("Combat")
local Kits = require(Combat:WaitForChild("Kits"))
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Icons = require(Ui:WaitForChild("Icons"))
local Kit = require(Ui:WaitForChild("Kit"))
local Portrait = require(Ui:WaitForChild("Portrait"))
local Sound = require(Ui:WaitForChild("Sound"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))

local player = Players.LocalPlayer
local C, T = Theme.Color, Theme.Text
local WHITE = Color3.new(1, 1, 1)
local QUIET = Color3.fromRGB(150, 148, 152) -- a picture that is not chosen

local Pages = {}
Pages.MARGIN = 64
Pages.HIGH = 550 -- the height every block is drawn for
Pages.build = {} :: { [string]: (Frame) -> () }
Pages.opened = {} :: { [string]: () -> () } -- called each time a page comes up
Pages.dress = nil :: ((form: string) -> ())? -- puts a kagune on the character; set by the menu

type Place = (margin: number, wide: number, scale: number) -> number
type Block = { frame: Frame, scale: UIScale, high: number, place: Place }
local blocks: { Block } = {}

--- A part of a page, `w` points wide. `place` says where its left side goes.
local function block(name: string, w: number, h: number, place: Place, page: Frame): Frame
	local frame = Kit.box({ Name = name, Size = UDim2.fromOffset(w, h) }, page)
	table.insert(blocks, { frame = frame, scale = Kit.make("UIScale", {}, frame), high = h, place = place })
	return frame
end

function Pages.layout(margin: number, w: number, h: number)
	for _, b in blocks do
		local s = math.clamp(h / b.high, 0.6, 1)
		b.scale.Scale = s
		local x = b.place(margin, w, s) -- may choose a smaller scale
		b.frame.Position = UDim2.fromOffset(x, math.max(0, (h - b.high * b.scale.Scale) * 0.35))
	end
end

-- beside the character: near the edges, but never further out than this on a wide screen
Pages.REACH = 680
local REACH = Pages.REACH
local function onLeft(margin: number, w: number): number
	return math.max(margin, w / 2 - REACH)
end
local function onRight(wide: number): Place
	return function(margin, w, s)
		return math.min(w - margin, w / 2 + REACH) - wide * s
	end
end

local function rule(y: number, w: number, parent: Instance)
	Kit.line({ Name = "Rule", Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(w, 1) }, 0, 1, parent)
end

local function small(text: string, x: number, y: number, parent: Instance): TextLabel
	return Kit.text(text, { Position = UDim2.fromOffset(x, y), TextSize = 15, TextColor3 = C.Mute }, parent)
end

local function onCharacter(fn: (Model) -> ())
	if player.Character then
		task.spawn(fn, player.Character)
	end
	player.CharacterAdded:Connect(fn)
end

-- ------------------------------------------------------------------ status
type Meter = { bar: Kit.Bar, value: Kit.Word, note: TextLabel }

local COL = 320

--- Where the words of the Status page end; the character stands to the right of this.
function Pages.statusEnd(margin: number, w: number, h: number): number
	return onLeft(margin, w) + (COL * 2 + 56) * math.clamp(h / 520, 0.6, 1)
end

local function meter(label: string, color: Color3, y: number, parent: Instance): Meter
	local f = Kit.box({ Name = label, Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(COL, 70) }, parent)
	Kit.letters(label, 17, { Position = UDim2.fromOffset(0, 2) }, f)
	local value = Kit.letters("", 17, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(COL, 2) }, f)
	local note = Kit.text("", { Name = "Note", Position = UDim2.fromOffset(0, 36), Size = UDim2.fromOffset(COL, 18), TextSize = T.Small, TextColor3 = C.Mute }, f)
	return { bar = Kit.bar(COL, 4, { Position = UDim2.fromOffset(0, 27) }, color, C.Mute, f), value = value, note = note }
end

function Pages.build.Status(page: Frame)
	local left = block("Body", COL, 520, onLeft, page)
	-- the ladder of ranks: the brush lies behind the player's own, the ones above are still dark
	small("Rank", 0, 0, left)
	local right = block("Self", COL, 520, function(margin, w, s)
		return onLeft(margin, w) + (COL + 56) * s
	end, page)
	local meters: { Meter } = {}
	local n = #StateKeys.RATINGS
	local step = COL / n
	local steps: { Kit.Word } = {}
	local mark = Kit.stroke("Brush", { Name = "Mark", AnchorPoint = Vector2.new(0.445, 0.5), Size = UDim2.fromOffset(62, 40), ImageColor3 = C.Red }, left)
	for i, rank in StateKeys.RATINGS do
		steps[i] = Kit.letters(rank, 28, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((i - 0.5) * step, 46), MaxWidth = step - 6, ZIndex = 2 }, left)
	end
	local function refreshRank()
		local mine = table.find(StateKeys.RATINGS, StateKeys.get(player, "Rating")) or 1
		mark.frame.Position = UDim2.fromOffset((mine - 0.5) * step, 47)
		mark.paint(false, 0)
		mark.paint(true, 0.5)
		for i, letter in steps do
			letter.tint(if i <= mine then C.Paper else C.Mute)
			letter.fade(if i <= mine then 0 else 0.45)
		end
	end
	StateKeys.observe(player, "Rating", refreshRank)
	mark.frame:SetAttribute("Still", true)
	Pages.opened.Status = function()
		refreshRank()
		Kit.cascade(left, Vector2.new(0, 26), 0.16)
		Kit.cascade(right, Vector2.new(0, 26), 0.24)
		for i, m in meters do
			m.bar.run(0.08 + i * 0.07)
		end
	end
	rule(84, COL, left)

	-- the four that rise and fall
	local health = meter("Health", C.Red, 108, left)
	onCharacter(function(char)
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if hum then
			local function refresh()
				health.bar.set(hum.Health / math.max(hum.MaxHealth, 1))
				health.value.set(`{math.ceil(hum.Health)} / {math.ceil(hum.MaxHealth)}`)
			end
			refresh()
			hum.HealthChanged:Connect(refresh)
		end
	end)
	health.note.Text = "Heals slowly by itself."

	local stamina = meter("Stamina", C.Bone, 192, left)
	stamina.note.Text = "Spent by sprinting and dodging."
	local function refreshStamina()
		local now, max = StateKeys.get(player, "Stamina"), StateKeys.get(player, "MaxStamina")
		stamina.bar.set(now / math.max(max, 1))
		stamina.value.set(`{math.floor(now)} / {math.floor(max)}`)
	end
	refreshStamina()
	player:GetAttributeChangedSignal("Stamina"):Connect(refreshStamina)
	player:GetAttributeChangedSignal("MaxStamina"):Connect(refreshStamina)

	local food = meter("Food", C.Bone, 276, left)
	StateKeys.observe(player, "Hunger", function(v)
		food.bar.set(1 - v / 100)
		food.bar.tint(if v >= 60 then C.RedSoft else C.Bone)
		food.value.set(if v >= 85 then "Starving" elseif v >= 60 then "Hungry" else "Fed")
		food.note.Text = if v >= 85
			then "You are slower, and your body is giving out."
			elseif v >= 60 then "Human food won't help."
			else "Runs down with time."
	end)
	StateKeys.observe(player, "Side", function(v)
		if v == "Warden" then
			food.value.set("Human")
			food.note.Text = "Wardens do not hunger."
		end
	end)

	local suspicion = meter("Suspicion", C.Amber, 360, left)
	suspicion.note.Text = "How closely the city is watching you."
	meters[1], meters[2], meters[3], meters[4] = health, stamina, food, suspicion
	StateKeys.observe(player, "Suspicion", function(v)
		suspicion.bar.set(v / 100)
		suspicion.value.set(`{math.floor(v)}%`)
	end)

	-- next to it: what the player has made of themselves
	small("Morality", 0, 0, right)
	local verdict = Kit.letters("", 32, { Position = UDim2.fromOffset(0, 26), MaxWidth = COL }, right)
	local track = Kit.make("Frame", { Name = "Track", Position = UDim2.fromOffset(0, 86), Size = UDim2.fromOffset(COL, 2), BackgroundColor3 = WHITE }, right)
	Kit.make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C.Red), ColorSequenceKeypoint.new(0.5, C.InkSoft), ColorSequenceKeypoint.new(1, C.Paper) }) }, track)
	local pin = Kit.make("Frame", { Name = "Pin", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(9, 9), Rotation = 45, BackgroundColor3 = C.Paper, ZIndex = 3 }, track)
	Kit.make("UIStroke", { Color = C.Ink, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pin)
	small("Ruthless", 0, 100, right)
	Kit.text("Compassionate", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(COL, 100), TextSize = 15, TextColor3 = C.Mute }, right)
	StateKeys.observe(player, "Morality", function(v)
		Kit.tween(pin, Theme.Tween.Move, { Position = UDim2.fromScale((v + 100) / 200, 0.5) })
		verdict.set(if v <= -20 then "Ruthless" elseif v >= 20 then "Compassionate" else "Undecided")
	end)

	local function count(label: string, y: number): Kit.Word
		rule(y, COL, right)
		small(label, 0, y + 20, right)
		return Kit.letters("", 26, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(COL, y + 16), MaxWidth = 210 }, right)
	end
	local money, won, lost = count("Yen", 152), count("Fights won", 210), count("Fights lost", 268)
	local side = count("Side", 326)
	rule(384, COL, right)
	local change = Kit.make("TextButton", { Name = "ChangeSide", Position = UDim2.fromOffset(0, 396), Size = UDim2.fromOffset(150, 34), BackgroundTransparency = 1, Text = "" }, right)
	local changeWord = Kit.letters("Change side", 17, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Color = C.Mute }, Kit.face(change))
	Kit.button(change, function(on)
		changeWord.tint(if on then C.RedSoft else C.Mute, Theme.Tween.Fast)
	end, function()
		State.askSide:Fire()
	end)
	StateKeys.observe(player, "Side", function(v)
		side.set(if v == "None" then "-" else v)
	end)
	StateKeys.observe(player, "Money", function(v)
		money.set("¥" .. Kit.comma(v))
	end)
	StateKeys.observe(player, "Kills", function(v)
		won.set(Kit.comma(v))
	end)
	StateKeys.observe(player, "Deaths", function(v)
		lost.set(Kit.comma(v))
	end)
end

-- ------------------------------------------------------------------ the kagune and their moves
type MoveInfo = { icon: string, name: string, keys: { string }, text: string, move: string? }
-- `side`: only for that one. The rest are the ghouls'
local FORMS: { { form: string, text: string, side: string?, moves: { MoveInfo } } } = {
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
		text = "Three armoured tails. Long reach, crystal thorns, and a counter that turns a hit against its attacker.",
		moves = {
			{ icon = "Rend", name = "Rend", keys = { "M1", "R2" }, text = "Four hits. The last one drills through with all three tails." },
			{ icon = "Burrow", name = "Burrow", keys = { "E", "Y" }, text = "The tails dive and close like a jaw under the nearest target.", move = "Burrow" },
			{ icon = "Carapace", name = "Carapace", keys = { "R", "L2" }, text = "Wrap yourself up. A hit bursts the shell on everyone near.", move = "Carapace" },
			{ icon = "Splinter", name = "Splinter", keys = { "Z", "R1" }, text = "A spread of needles that stick. Press again to shatter them.", move = "Splinter" },
			{ icon = "Fracture", name = "Fracture", keys = { "X", "X" }, text = "The road stands up in front of you. Breaks a block and lifts.", move = "Fracture" },
			{ icon = "TenThousandThorns", name = "Ten Thousand Thorns", keys = { "V", "←" }, text = "With a full meter: a wood of thorns down the street, then it shatters.", move = "TenThousandThorns" },
		},
	},
	{
		form = "Lantern",
		text = "Burning moth wings. Wide attacks that hit all round, and a dive to close in. T to fly outside fights.",
		moves = {
			{ icon = "Wingcut", name = "Lash", keys = { "M1", "R2" }, text = "Wing cut, spin, a storm of burning scales, then both wings clap shut and launch." },
			{ icon = "Nightdive", name = "Nightdive", keys = { "E", "Y" }, text = "A low dive to a target up to 18 studs away. The wings shut on it like scissors.", move = "Nightdive" },
		},
	},
	{
		form = "Executioner",
		text = "One armoured scorpion tail. Every hit leaves a cut that stays open. Finish them off, or hold the cuts and spend them.",
		moves = {
			{ icon = "Sting", name = "Flense", keys = { "M1", "R2" }, text = "Three hits that each leave a cut. The fourth launches, and uses the cuts up." },
			{ icon = "Puncture", name = "Puncture", keys = { "E", "Y" }, text = "The tail coils low, then runs through everyone on a line 20 studs long. Two cuts.", move = "Puncture" },
			{ icon = "Molt", name = "Molt", keys = { "R", "L2" }, text = "Slip out, even mid-combo. Whoever hits your shell is cut. Use it a lot and you go Raw: hits hurt more.", move = "Molt" },
			{ icon = "Reopen", name = "Reopen", keys = { "Z", "R1" }, text = "Tear all their cuts at once from 45 studs, even in a combo. Five cuts break a block.", move = "Reopen" },
			{ icon = "Gallows", name = "Gallows", keys = { "X", "X" }, text = "Hook a wall or roof and fly to it, or drag in someone you have cut.", move = "Gallows" },
			{ icon = "DeathSentence", name = "Death Sentence", keys = { "V", "←" }, text = "With a full meter: for 8 seconds one target's cuts stay open and stack to ten. Then all burst.", move = "DeathSentence" },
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
		text = "Blades and lightning. You are plus or minus, and whoever you hit takes your charge. Likes repel, opposites attract.",
		moves = {
			{ icon = "Jolt", name = "Jolt", keys = { "M1", "R2" }, text = "A straight punch, an elbow, a spinning kick, then a somersault that brings the heel down." },
			{ icon = "Surge", name = "Surge", keys = { "E", "Y" }, text = "A low dash that crosses both arms on a target. Goes much further toward the other charge.", move = "Surge" },
			{ icon = "Tempest", name = "Tempest", keys = { "R", "L2" }, text = "Up on your hands, spinning. Four quick hits all round. Drags the other charge in first.", move = "Tempest" },
			{ icon = "Invert", name = "Invert", keys = { "Z", "R1" }, text = "Swap plus and minus, even in a combo. In time, it turns a flying body round.", move = "Invert" },
			{ icon = "Polarity", name = "Polarity", keys = { "X", "X" }, text = "Throws your own charge into walls and drags the other one in. Spends the bar.", move = "Polarity" },
			{ icon = "Dynamo", name = "Dynamo", keys = { "V", "←" }, text = "With a full meter: the bar stays full for a while, and every Invert pulses.", move = "Dynamo" },
		},
	},
	{
		form = "Aristocrat",
		text = "A duelist: a sword of shell grown round your right arm. Land different attacks to fill five plates; the same one twice in a row clears them.",
		moves = {
			{ icon = "Incision", name = "Incision", keys = { "M1", "R2" }, text = "A cut, the cut back, a lunging thrust, then a heavy finish that launches." },
			{ icon = "Elegance", name = "Piercing Elegance", keys = { "E", "Y" }, text = "One long thrust.", move = "Elegance" },
			{ icon = "Palate", name = "Palate", keys = { "R", "L2" }, text = "A short parry from any side. Catch a hit and you cut back at once. Miss, and you are open.", move = "Palate" },
			{ icon = "Sleight", name = "Sleight", keys = { "Z", "R1" }, text = "Drop your own swing before it lands, so they block nothing. Then start another.", move = "Sleight" },
			{ icon = "Carve", name = "Carve", keys = { "X", "X" }, text = "The sword grows for one wide cut that breaks a block. Spends your plates for reach and damage.", move = "Carve" },
			{ icon = "GrandBanquet", name = "Grand Banquet", keys = { "V", "←" }, text = "With a full meter: for 8 seconds, each attack that differs from the last lands a second cut.", move = "GrandBanquet" },
		},
	},
	{
		form = "Omen",
		text = "One dying black wing. It fights, and drags you after it.",
		moves = {
			{ icon = "Portent", name = "Portent", keys = { "M1", "R2" }, text = "A scythe cut, the cut back, a thrust with every blade shut, then the wing comes down over your head and launches." },
			{ icon = "Visitation", name = "Visitation", keys = { "E", "Y" }, text = "The wing wraps you like a shroud, then bursts open on everyone near.", move = "Visitation" },
		},
	},
}
table.insert(FORMS, {
	form = "Ratchet",
	side = "Warden",
	text = "Five steel fangs on one spine, driven by a saw wheel. Every clean hit winds a tooth, five at most, and lights a fang. Overwind lets them all go in one blow.",
	moves = {
		{ icon = "Notch", name = "Notch", keys = { "M1", "R2" }, text = "Four slow, heavy cuts: down, round, up, and into the road. Light hits do not stop the last two. Each clean hit winds a tooth." },
		{ icon = "Drive", name = "Drive", keys = { "E", "Y" }, text = "The motor pulls you into a thrust. The chain cuts three times.", move = "Drive" },
		{ icon = "Brace", name = "Brace", keys = { "R", "L2" }, text = "A short parry from any side. Catch a hit and you wind two teeth and can strike at once. Miss, and you are open.", move = "Brace" },
		{ icon = "Overwind", name = "Overwind", keys = { "X", "X" }, text = "Spends every tooth on one blow that breaks a block. More teeth, more reach and damage.", move = "Overwind" },
		{ icon = "Redline", name = "Redline", keys = { "V", "←" }, text = "With a full meter: for 8 seconds the drum stays full, and Overwind comes back in 3.5 seconds.", move = "Redline" },
	},
})
-- only what this build of the game has
for i = #FORMS, 1, -1 do
	if not (Kits :: any)[FORMS[i].form] then
		table.remove(FORMS, i)
	end
end

--- Whether this is for the side the player is on.
local function ours(i: number): boolean
	return (FORMS[i].side == "Warden") == (Sides.of(player) == "Warden")
end

local function nameOf(form: string): string
	return (Kits :: any)[form].name
end

local function coolOf(m: MoveInfo): number
	return if m.move then Kits.cooldown(Kits.find(m.move) :: any) else 0
end

--- The first move of a kagune is its attack; the ultimate is the one on V.
local function edgeOf(m: MoveInfo, i: number): string
	return if i == 1 then "SlotMain" elseif m.keys[1] == "V" then "SlotLast" else "SlotEdge"
end

local worn = 1
local wornChanged: { () -> () } = {}
local function watchWorn()
	State.onForm(function(form)
		for i, info in FORMS do
			if info.form == form then
				worn = i
			end
		end
		for _, fn in wornChanged do
			fn()
		end
	end)
end

--- Puts the shown kagune on. Black with a hairline; the brush runs behind the word under the pointer.
local function wearButton(y: number, parent: Instance, shown: () -> number): () -> ()
	local button = Kit.make("TextButton", { Name = "Wear", Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(170, 46), BackgroundTransparency = 1, Text = "" }, parent)
	local face = Kit.face(button)
	local plate = Kit.make("Frame", { Name = "Plate", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Ink, BackgroundTransparency = 0.3 }, face)
	local edge = Kit.make("UIStroke", { Color = C.Paper, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, plate)
	local paint = Kit.stroke("Brush", { AnchorPoint = Vector2.new(0.445, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(190, 46), ImageColor3 = C.Red, ZIndex = 2 }, face)
	local word = Kit.letters("Wear", 21, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 3 }, face)
	local over = false
	local function refresh()
		local on = shown() == worn
		word.set(if on then "Worn" else "Wear")
		word.tint(if on then C.Mute else C.Paper, Theme.Tween.Fade)
		paint.paint(over and not on)
		Kit.tween(edge, Theme.Tween.Fade, { Transparency = if on then 0.85 else 0.5 })
	end
	Kit.button(button, function(on)
		over = on
		refresh()
	end, function()
		Net.event("Combat", "Form"):FireServer(FORMS[shown()].form) -- the same request as G; the server decides
	end, {
		sound = "Wear",
		works = function()
			return shown() ~= worn
		end,
	})
	table.insert(wornChanged, refresh)
	return refresh
end

local keyLabels: { { label: TextLabel, keys: { string } } } = {}
local function keyFor(keys: { string }): string
	return keys[if Kit.device() == "Gamepad" then 2 else 1]
end

-- ------------------------------------------------------------------ kagune
type Card = { rim: Kit.Rim, picture: ImageLabel, plate: Frame, dot: Frame, sheet: Frame, show: Kit.Fade, wear: () -> () }

--- Every kagune as a small picture on the left; the chosen one on the character in the middle, and
--- what it does on the right.
function Pages.build.Kagune(page: Frame)
	local CELL, GAP, WIDE, ROW = 104, 10, 350, 50
	local grid = block("Grid", CELL * 3 + GAP * 2, 520, onLeft, page)
	local heading = small("Kagune", 0, 0, grid)
	local buttons: { TextButton } = {}
	local right = block("Detail", WIDE, 550, onRight(WIDE), page)
	local cards: { Card } = {}
	local open = 1

	local function paint(i: number, over: boolean)
		local card = cards[i]
		local on = i == open
		card.rim.fade(if on then 0 elseif over then 0.45 else 1, if on or over then Theme.Tween.Fast else Theme.Tween.Fade)
		Kit.tween(card.picture, Theme.Tween.Settle, { ImageColor3 = if on or over then WHITE else QUIET, Size = if on or over then UDim2.fromScale(1.12, 1.12) else UDim2.fromScale(1, 1) })
		Kit.tween(card.plate, Theme.Tween.Fade, { BackgroundTransparency = if on then 0 else 0.35 })
		Kit.tween(card.dot, Theme.Tween.Fade, { BackgroundTransparency = if i == worn then 0 else 1 })
	end
	local function pick(i: number, quiet: boolean?)
		local new = i ~= open
		open = i
		for k, card in cards do
			card.show(k == i)
			paint(k, false)
		end
		if new then
			cards[i].wear()
			Kit.cascade(cards[i].sheet, Vector2.new(30, 0), 0.16)
		end
		if Pages.dress and not quiet then
			Pages.dress(FORMS[i].form)
		end
	end

	for i, info in FORMS do
		local at = if info.side then 1 else i
		local button = Kit.make("TextButton", { Name = info.form, Visible = ours(i), Position = UDim2.fromOffset((at - 1) % 3 * (CELL + GAP), 30 + (at - 1) // 3 * (CELL + GAP)), Size = UDim2.fromOffset(CELL, CELL), BackgroundTransparency = 1, Text = "" }, grid)
		buttons[i] = button
		local face = Kit.face(button)
		local plate = Kit.make("Frame", { Name = "Plate", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Steel, ClipsDescendants = true }, face)
		Kit.make("UIStroke", { Color = C.Paper, Thickness = 1, Transparency = 0.86, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, plate)
		Kit.backlight(plate, 1)
		local picture = Art.sprite("Hero" .. info.form, { Name = "Art", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 2 }, plate)
		-- a small mark on the one in use
		local dot = Kit.make("Frame", { Name = "Worn", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -11, 0, 11), Size = UDim2.fromOffset(7, 7), Rotation = 45, BackgroundColor3 = C.Red, BackgroundTransparency = 1, ZIndex = 4 }, face)

		local sheet = Kit.box({ Name = info.form .. "Sheet", Size = UDim2.fromScale(1, 1), Visible = i == 1 }, right)
		Art.sprite("Sign" .. info.form, { Name = "Sign", Position = UDim2.fromOffset(-6, -8), Size = UDim2.fromOffset(52, 52), ImageColor3 = Theme.lightOf(info.form).accent:Lerp(WHITE, 0.15) }, sheet)
		Kit.letters(nameOf(info.form), 38, { Position = UDim2.fromOffset(0, 48), MaxWidth = WIDE }, sheet)
		rule(100, WIDE, sheet)
		Kit.text(info.text, { Position = UDim2.fromOffset(0, 112), Size = UDim2.fromOffset(WIDE, 58), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 16, TextColor3 = C.Bone }, sheet)
		for j, m in info.moves do
			local row = Kit.box({ Name = m.name, Position = UDim2.fromOffset(0, 180 + (j - 1) * ROW), Size = UDim2.fromOffset(WIDE, ROW) }, sheet)
			Kit.slot(edgeOf(m, j), m.icon, 42, { Name = "Slot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 21, 0.5, 0) }, row)
			Kit.letters(m.name, 19, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 58, 0.5, 0), MaxWidth = 190 }, row)
			local cool = coolOf(m)
			if cool > 0 then
				Kit.text(`{cool} s`, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -42, 0.5, 0), TextSize = 15, TextColor3 = C.Mute }, row)
			end
			table.insert(keyLabels, { label = Kit.key(m.keys[1], { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -2, 0.5, 0) }, row), keys = m.keys })
		end
		local wear = if info.side then function() end else wearButton(180 + #info.moves * ROW + 18, sheet, function()
			return i
		end)
		cards[i] = { rim = Kit.rim(face, 5), picture = picture, plate = plate, dot = dot, sheet = sheet, show = Kit.fader(sheet, 0.26, 0.12), wear = wear }
		Kit.button(button, function(on)
			if cards[i] then
				paint(i, on)
			end
		end, function()
			pick(i)
		end, {
			sound = "Page",
			works = function()
				return i ~= open
			end,
		})
	end
	table.insert(wornChanged, function()
		pick(worn, true) -- the one in use opens first, and again whenever the player switches
	end)
	StateKeys.observe(player, "Side", function(v)
		heading.Text = if v == "Warden" then "Weapon" else "Kagune"
		for i, button in buttons do
			button.Visible = ours(i)
		end
	end)
	Pages.opened.Kagune = function()
		pick(open)
		Kit.cascade(grid, Vector2.new(-30, 0), 0.2)
		Kit.cascade(cards[open].sheet, Vector2.new(30, 0), 0.2)
	end
end

-- ------------------------------------------------------------------ abilities
type Node = { form: number, move: number?, slot: Kit.Slot, size: UIScale, wait: number, show: Kit.Fade }
type Vein = { form: number, stroke: Kit.Stroke, wait: number, from: Vector2, to: Vector2 }

-- where the web lies on its sheet of 860 x 550, and the two rings its nodes sit on
local WEB = Vector2.new(860, 550)
local INNER, OUTER = Vector2.new(212, 128), Vector2.new(386, 236)

--- `share` 0..1 of the way round an ellipse, measured along it, so that the nodes are evenly apart.
local function around(ring: Vector2): (number) -> Vector2
	local points: { Vector2 } = {}
	local far = { 0 }
	for i = 0, 360 do
		local a = math.rad(i - 90)
		points[i + 1] = Vector2.new(math.cos(a) * ring.X, math.sin(a) * ring.Y)
		if i > 0 then
			far[i + 1] = far[i] + (points[i + 1] - points[i]).Magnitude
		end
	end
	return function(share)
		local want = share % 1 * far[361]
		for i = 2, 361 do
			if far[i] >= want then
				return points[i]
			end
		end
		return points[1]
	end
end

--- Every move of every kagune as one web that grows out of the player: crimson where it is worn.
function Pages.build.Abilities(page: Frame)
	local WIDE = 300
	local left = block("Detail", WIDE, 550, onLeft, page)
	local web = Kit.box({ Name = "Web", Size = UDim2.fromOffset(WEB.X, WEB.Y) }, page)
	local webScale = Kit.make("UIScale", {}, web)
	table.insert(blocks, {
		frame = web,
		scale = webScale,
		high = WEB.Y,
		place = function(margin: number, w: number, s: number)
			-- between the words on the left and the edge; a page keeps its own height
			local from = onLeft(margin, w) + WIDE * s + 24
			local room = math.min(w - 20, w / 2 + REACH + 60) - from
			local k = math.min(s, room / WEB.X)
			webScale.Scale = k
			return from + (room - WEB.X * k) / 2
		end,
	} :: Block)

	local nodes: { Node } = {}
	local veins: { Vein } = {}
	local chosen = 1
	local mid = WEB / 2

	-- the words
	local sign = Art.sprite("SignMarrow", { Name = "Sign", Position = UDim2.fromOffset(-6, -8), Size = UDim2.fromOffset(52, 52) }, left)
	local owner = small("", 52, 9, left)
	local name = Kit.letters("", 34, { Position = UDim2.fromOffset(0, 50), MaxWidth = WIDE }, left)
	rule(98, WIDE, left)
	local key = Kit.key("", { Position = UDim2.fromOffset(0, 114), Size = UDim2.fromOffset(24, 24) }, left)
	local cool = Kit.text("", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(WIDE, 116), TextSize = 15, TextColor3 = C.Mute }, left)
	local text = Kit.text("", { Position = UDim2.fromOffset(0, 154), Size = UDim2.fromOffset(WIDE, 110), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Bone }, left)
	local wear = wearButton(286, left, function()
		return if nodes[chosen] then nodes[chosen].form else worn
	end)

	local function paint(i: number, over: boolean)
		local n = nodes[i]
		local on, mine = i == chosen, n.form == worn
		n.slot.mode(if on then "lit" elseif over then "over" elseif mine then "mine" else "rest")
		n.slot.hold(on)
		Kit.tween(n.size, Theme.Tween.Settle, { Scale = if on then 1.16 elseif over then 1.08 else 1 })
	end
	local function tell()
		local n = nodes[chosen]
		local info = FORMS[n.form]
		local m = if n.move then info.moves[n.move] else nil
		Art.set(sign, "Sign" .. info.form)
		sign.ImageColor3 = Theme.lightOf(info.form).accent:Lerp(WHITE, 0.15)
		owner.Text = if m then nameOf(info.form) else `{#info.moves} abilities`
		name.set(if m then m.name else nameOf(info.form))
		text.Text = if m then m.text else info.text
		key.Visible = m ~= nil and Kit.device() ~= "Touch"
		text.Position = UDim2.fromOffset(0, if m then 154 else 112)
		local seconds = if m then coolOf(m) else 0
		cool.Text = if seconds > 0 then `{seconds} s cooldown` else ""
		if m then
			key.Text = keyFor(m.keys)
		end
		wear()
	end
	local function choose(i: number)
		local old = chosen
		chosen = i
		if nodes[old] then
			paint(old, false)
		end
		paint(i, false)
		tell()
		if old ~= i then
			nodes[i].slot.flash()
			for _, w in { name.frame, text } :: { GuiObject } do
				local y = w.Position.Y.Offset
				w.Position = UDim2.fromOffset(14, y)
				Kit.tween(w, Theme.Tween.Settle, { Position = UDim2.fromOffset(0, y) })
			end
		end
	end

	local function vein(form: number, from: Vector2, to: Vector2, thick: number, wait: number)
		local way = to - from
		local long = way.Magnitude
		local stroke = Kit.stroke("Vein" .. (#veins % 3 + 1), { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((from.X + to.X) / 2, (from.Y + to.Y) / 2), Size = UDim2.fromOffset(long, thick), Rotation = math.deg(math.atan2(way.Y, way.X)), ZIndex = 1 }, web)
		table.insert(veins, { form = form, stroke = stroke, wait = wait, from = from, to = to })
	end
	local function node(form: number, move: number?, at: Vector2, size: number, art: string, edge: string, wait: number)
		local i = #nodes + 1
		local button = Kit.make("TextButton", { Name = art, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Text = "", ZIndex = 3 }, web)
		local grow = Kit.make("UIScale", {}, button)
		local face = Kit.face(button)
		local slot = Kit.slot(edge, art, size, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }, face)
		nodes[i] = { form = form, move = move, slot = slot, size = grow, wait = wait, show = Kit.fader(button, 0.3, 0.1) }
		Kit.button(button, function(on)
			paint(i, on)
		end, function()
			choose(i)
		end, {
			sound = "Node",
			quiet = true, -- the slot answers
			works = function()
				return i ~= chosen
			end,
		})
	end

	-- each kagune gets as much of the circle as it has moves. Drawn again when the player changes sides
	local function weave()
		for _, n in nodes do
			n.slot.frame:FindFirstAncestorWhichIsA("TextButton"):Destroy()
		end
		for _, v in veins do
			v.stroke.frame:Destroy()
		end
		table.clear(nodes)
		table.clear(veins)
		local total = 0
		for f, info in FORMS do
			total += if ours(f) then #info.moves + 0.4 else 0
		end
		local inner, outer = around(INNER), around(OUTER)
		local at = -(#FORMS[1].moves + 0.4) / 2
		for f, info in FORMS do
			if not ours(f) then
				continue
			end
			local room = #info.moves + 0.4
			local hub = mid + inner((at + room / 2) / total)
			vein(f, mid, hub, 24, 0)
			node(f, nil, hub, 70, "Sign" .. info.form, "SlotMain", 0.3)
			for j, m in info.moves do
				-- alternately a little further in, so that it grows and is not drawn with a ruler
				local spot = mid + outer((at + 0.2 + j - 0.5) / total) * (if j % 2 == 0 then 0.93 else 1)
				vein(f, hub, spot, 20, 0.22 + j * 0.05)
				node(f, j, spot, 62, m.icon, if j == 1 then "SlotEdge" else edgeOf(m, j), 0.62 + j * 0.05)
			end
			at += room
		end
	end
	weave()

	-- the player, where it all comes from
	Art.sprite("Glow", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(mid.X, mid.Y), Size = UDim2.fromOffset(250, 250), ImageColor3 = C.Red, ImageTransparency = 0.72, ZIndex = 1 }, web)
	local core = Kit.slot("SlotMain", nil, 124, { Name = "Core", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(mid.X, mid.Y), ZIndex = 4 }, web)
	core.mode("mine", TweenInfo.new(0))
	local head = Kit.make("ViewportFrame", { Name = "Head", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.6, 0.6), BackgroundTransparency = 1, ZIndex = 5 }, core.frame)
	Portrait.head(head)

	local function recolor()
		for _, v in veins do
			local mine = v.form == worn
			v.stroke.frame.ImageColor3 = if mine then C.Red:Lerp(WHITE, 0.06) else C.Paper
			v.stroke.frame.ImageTransparency = if mine then 0 else 0.72
		end
		for i in nodes do
			paint(i, false)
		end
	end
	local run = 0
	-- the veins run out from the middle, first to the kagune and then to their moves
	local function grow()
		run += 1
		local mine = run
		for _, v in veins do
			v.stroke.paint(false, 0)
			task.delay(0.06 + v.wait, function()
				if run == mine then
					v.stroke.paint(true, 0.75)
				end
			end)
		end
		-- and what they reach opens
		for i, n in nodes do
			n.show(false, true)
			task.delay(n.wait, function()
				if run == mine then
					n.size.Scale = 0.6
					n.show(true)
					n.slot.wake()
					paint(i, false)
				end
			end)
		end
		core.flash()
		-- then blood runs through the ones that are worn, for as long as the page is open
		task.delay(1.6, function()
			while run == mine and State.menuOpen and page.Visible do
				for _, v in veins do
					if v.form == worn then
						local bead = Art.sprite("Glow", { Name = "Bead", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(v.from.X, v.from.Y), Size = UDim2.fromOffset(30, 30), ImageColor3 = C.Red:Lerp(WHITE, 0.45), ImageTransparency = 1, ZIndex = 2 }, web)
						local wait = if v.wait > 0 then 0.6 else 0
						Kit.tween(bead, TweenInfo.new(0.15, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 0, false, wait), { ImageTransparency = 0.1 })
						Kit.tween(bead, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, false, wait), { Position = UDim2.fromOffset(v.to.X, v.to.Y) }).Completed:Once(function()
							bead:Destroy()
						end)
					end
				end
				task.wait(2.4)
			end
		end)
	end
	table.insert(wornChanged, function()
		recolor()
		for i, n in nodes do -- its hub
			if n.form == worn and not n.move and (not nodes[chosen] or nodes[chosen].form ~= worn) then
				choose(i)
			end
		end
	end)
	Pages.opened.Abilities = function()
		tell()
		grow()
		Sound.play("Grow")
	end
	recolor()
	choose(1)
	local was = Sides.of(player)
	StateKeys.observe(player, "Side", function()
		if (Sides.of(player) == "Warden") ~= (was == "Warden") then
			was = Sides.of(player)
			weave()
			recolor()
			choose(1)
		end
	end)
end

-- ------------------------------------------------------------------ controls
local CONTROLS = {
	{ "Fight" },
	{ "Draw or put away the kagune or weapon", "1", "D-pad ↓" },
	{ "Switch kagune", "G", "D-pad ↑" },
	{ "Combo (tap or hold)", "M1", "R2" },
	{ "Air combo (hold during a combo)", "Space", "A" },
	{ "First ability", "E", "Y" },
	{ "Second ability", "R", "L2" },
	{ "Third ability", "Z", "R1" },
	{ "Fourth ability", "X", "X" },
	{ "Ultimate, with a full meter", "V", "D-pad ←" },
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
	{ "Skill tree", "N", "" },
}


function Pages.build.Controls(page: Frame)
	local WIDE, ROW = 510, 31
	local KEYS = { WIDE - 104, WIDE }
	local col: Frame? = nil
	local cols: { Frame } = {}
	local y, count = 0, 0
	for _, c in CONTROLS do
		if #c == 1 then
			count += 1
			local side = if count == 1 then -1 else 0
			local gap = if count == 1 then -40 else 40
			local new = block(c[1], WIDE, 540, function(_, w, s)
				return w / 2 + side * WIDE * s + gap * s
			end, page)
			col = new
			table.insert(cols, new)
			Kit.letters(c[1], 24, { Position = UDim2.fromOffset(0, 4) }, new)
			for k, name in { "Keyboard", "Gamepad" } do
				Kit.text(name, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(KEYS[k], 12), TextSize = T.Small, TextColor3 = C.Mute, TextXAlignment = Enum.TextXAlignment.Right }, new)
			end
			y = 40
			rule(y, WIDE, new)
			y += 6
			continue
		end
		local row = Kit.box({ Name = c[1], Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(WIDE, ROW) }, col)
		Kit.text(c[1], { Size = UDim2.new(1, -190, 1, 0), TextSize = 16, TextColor3 = C.Bone }, row)
		for k = 1, 2 do
			if c[k + 1] ~= "" then
				Kit.key(c[k + 1], { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, KEYS[k], 0.5, 0), Size = UDim2.fromOffset(24, 20) }, row)
			end
		end
		y += ROW
	end
	Pages.opened.Controls = function()
		for i, side in cols do
			Kit.cascade(side, Vector2.new(if i == 1 then -26 else 26, 0), 0.3)
		end
	end
end

-- ------------------------------------------------------------------ settings
type Choice = { value: any, text: string }
local SETTINGS: { { key: string, name: string, text: string, choices: { Choice } } } = {
	{ key = "HudScale", name = "HUD size", text = "Bars, abilities and hints.", choices = { { value = 0.8, text = "Small" }, { value = 1, text = "Normal" }, { value = 1.15, text = "Large" }, { value = 1.3, text = "Largest" } } },
	{ key = "QuietHud", name = "Quiet HUD", text = "Health and food hide while all is well.", choices = { { value = false, text = "Off" }, { value = true, text = "On" } } },
	{ key = "CameraShake", name = "Camera shake", text = "Hits, landings and slams.", choices = { { value = 0, text = "Off" }, { value = 0.5, text = "Half" }, { value = 1, text = "Full" } } },
	{ key = "MouseSpeed", name = "Mouse speed", text = "How fast the mouse turns the camera.", choices = { { value = 0.5, text = "50%" }, { value = 0.75, text = "75%" }, { value = 1, text = "100%" }, { value = 1.25, text = "125%" }, { value = 1.5, text = "150%" }, { value = 2, text = "200%" } } },
}


function Pages.build.Settings(page: Frame)
	local WIDE, ROW, TEXT = 600, 66, 320
	-- the list and what it says about the chosen row, together in the middle
	local list = block("List", WIDE, 520, function(_, w, s)
		return w / 2 - (WIDE + 70 + TEXT) / 2 * s
	end, page)
	local side = block("About", TEXT, 520, function(_, w, s)
		return w / 2 + (WIDE + 70 - TEXT) / 2 * s
	end, page)
	local title = Kit.letters("", 28, { Position = UDim2.fromOffset(0, 14), MaxWidth = TEXT }, side)
	rule(56, TEXT, side)
	local about = Kit.text("", { Position = UDim2.fromOffset(0, 70), Size = UDim2.fromOffset(TEXT, 80), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Bone }, side)
	Kit.text("Settings last until you leave the game.", { Position = UDim2.fromOffset(0, 160), Size = UDim2.fromOffset(TEXT, 20), TextSize = T.Small, TextColor3 = C.Mute }, side)

	local rows: { { name: Kit.Word, value: Kit.Word, paint: Kit.Stroke } } = {}
	local current = 0
	local function point(i: number)
		if i == current then
			return
		end
		current = i
		for k, r in rows do
			r.name.tint(if k == i then C.Paper else C.Mute, Theme.Tween.Fast)
			r.paint.paint(k == i)
		end
		title.set(SETTINGS[i].name)
		about.Text = SETTINGS[i].text
	end

	for i, s in SETTINGS do
		local y = (i - 1) * ROW
		local row = Kit.box({ Name = s.key, Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(WIDE, ROW), Active = true }, list)
		rule(ROW - 1, WIDE, row)
		local name = Kit.letters(s.name, 22, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0), Color = C.Mute }, row)
		local MID = WIDE - 126
		local stroke = Kit.stroke("Brush", { AnchorPoint = Vector2.new(0.445, 0.5), Position = UDim2.new(0, MID, 0.5, -2), Size = UDim2.fromOffset(190, 46), ImageColor3 = C.Red }, row)
		local window = Kit.box({ Name = "Value", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, MID, 0.5, -2), Size = UDim2.fromOffset(130, 40), ClipsDescendants = true, ZIndex = 3 }, row)
		local value = Kit.letters("", 21, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), MaxWidth = 124 }, window)
		rows[i] = { name = name, value = value, paint = stroke }
		-- one mark for every choice; the lit one slides
		local STEP = 14
		local dots = Kit.box({ Name = "Steps", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, MID, 0.5, 24), Size = UDim2.fromOffset(#s.choices * STEP, 2), ZIndex = 2 }, row)
		for k = 1, #s.choices do
			Kit.make("Frame", { Position = UDim2.fromOffset((k - 1) * STEP + 2, 0), Size = UDim2.fromOffset(STEP - 4, 2), BackgroundColor3 = C.Mute, BackgroundTransparency = 0.75 }, dots)
		end
		local dot = Kit.make("Frame", { Size = UDim2.fromOffset(STEP - 4, 2), BackgroundColor3 = C.Paper, ZIndex = 2 }, dots)
		local index = 1
		for k, c in s.choices do
			if c.value == State.settings[s.key] then
				index = k
			end
		end
		local ends: { { icon: Icons.Icon, last: number } } = {}
		local function refresh()
			value.set(s.choices[index].text)
			Kit.tween(dot, Theme.Tween.Settle, { Position = UDim2.fromOffset((index - 1) * STEP + 2, 0) })
			for _, e in ends do
				e.icon.setAlpha(if index == e.last then 0.75 else 0)
			end
		end
		for _, dir in { { "Left", -1, MID - 106, 1 }, { "Right", 1, MID + 106, #s.choices } } :: { { any } } do
			local btn = Kit.make("TextButton", { Name = dir[1], AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, dir[3], 0.5, -2), Size = UDim2.fromOffset(38, 38), BackgroundTransparency = 1, Text = "", ZIndex = 4 }, row)
			local face = Kit.face(btn)
			local icon = Icons.new(face, dir[1], C.Paper, 1.6)
			icon.frame.Size = UDim2.fromScale(0.42, 0.42)
			table.insert(ends, { icon = icon, last = dir[4] })
			local ring = Kit.gem(face)
			Kit.button(btn, function(on)
				ring(on)
				if on then
					point(i)
				end
			end, function()
				point(i)
				index = math.clamp(index + dir[2], 1, #s.choices)
				State.set(s.key, s.choices[index].value)
				refresh()
				-- the new value comes from the side that was pressed
				value.frame.Position = UDim2.new(0.5, 34 * dir[2], 0.5, 0)
				value.fade(1)
				value.fade(0, Theme.Tween.Fade)
				Kit.tween(value.frame, Theme.Tween.Settle, { Position = UDim2.fromScale(0.5, 0.5) })
			end, {
				round = true,
				works = function()
					return index ~= dir[4]
				end,
			})
		end
		refresh()
		row.MouseEnter:Connect(function()
			point(i)
		end)
	end
	point(1)
	Pages.opened.Settings = function()
		Kit.cascade(list, Vector2.new(0, 26), 0.18)
		Kit.cascade(side, Vector2.new(0, 26), 0.24)
	end
end

-- for pages that live in a module of their own (SkillPage)
Pages.tools = {
	block = block,
	blocks = blocks,
	onLeft = onLeft,
	rule = rule,
	small = small,
	FORMS = FORMS,
	ours = ours,
	nameOf = nameOf,
	worn = function(): number
		return worn
	end,
	onWorn = function(fn: () -> ())
		table.insert(wornChanged, fn)
	end,
}

--- After every page is built.
function Pages.start()
	watchWorn()
	Kit.onDevice(function(device)
		for _, k in keyLabels do
			k.label.Text = keyFor(k.keys)
			k.label.Visible = device ~= "Touch"
		end
	end)
end

return Pages
