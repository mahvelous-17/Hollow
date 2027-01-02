--!strict
--[[
	The skill tree, a screen of its own (N, the Skills tab of the menu, or its button on touch). The sign of
	the weapon is in the middle and three branches grow out of it, a third of a turn apart. Each splits into
	two paths that meet again in the branch's last skill, so that together they reach in every direction.
	The tree itself, and everything about it that moves, is in Growth. Here are the words round it: on the
	left the weapon and the others to look at, on the right the chosen skill, its price and the button.
	Closing it goes back to where the player came from: the menu or the game.
]]
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Kits = require(Hollow:WaitForChild("Combat"):WaitForChild("Kits"))
local Net = require(Hollow:WaitForChild("Net"))
local SkillTrees = require(Hollow:WaitForChild("Combat"):WaitForChild("SkillTrees"))
local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Icons = require(Ui:WaitForChild("Icons"))
local Kit = require(Ui:WaitForChild("Kit"))
local Sound = require(Ui:WaitForChild("Sound"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))
local Growth = require(script:WaitForChild("Growth"))
local tools = require(script.Parent:WaitForChild("MenuController"):WaitForChild("Pages")).tools

local player = Players.LocalPlayer
local C, T = Theme.Color, Theme.Text
local WHITE = Color3.new(1, 1, 1)
local PALE, NIGHT = Growth.PALE, Growth.NIGHT

local WIDE, HIGH = 250, 500 -- the words at each side
local TREE = Vector2.new(676, 634) -- the tree with its names
local BRANCH_AT = { 150, -90, 30 } -- where each branch goes, in degrees: low left, up, low right
-- by the number in a skill's id: how far from the middle, and how far round from the middle of its branch
local SPOT = { { 118, 0 }, { 178, -42 }, { 256, -27 }, { 178, 42 }, { 256, 27 }, { 292, 0 } }
local AFTER: { { number } } = { {}, { 1 }, { 2 }, { 1 }, { 4 }, { 3, 5 } }
local SLIDE = TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

-- what stands for a trait; a move has its own painting
local TRAIT_ART: { [string]: string } = {
	keep = "Block", guard = "SignBreak", swift = "Dash", wind = "Dash", flight = "Wings", parryHeal = "SignParry", parryHaste = "SignParry",
	execute = "SignPunish", fresh = "SignPunish", winHeal = "SignDown", breakout = "SignFree", grit = "Skull", rawTime = "Molt",
	cutTime = "WoundCutHot", extraCut = "Puncture", charge = "Jolt", chargeTime = "Polarity", short = "Jolt", flipKeep = "Invert",
	plateTime = "CourseCuts", plateKeep = "CourseFinish", gearTime = "Notch", driveTooth = "Drive", braceTooth = "Brace", toothKeep = "Overwind",
}
local MOVE_ART: { [string]: string } = { Bristle = "Carapace", Riposte = "Palate", Repel = "Polarity", Attract = "Polarity", Slam = "Polarity", Shell = "Molt", All = "SignDevour" }

local function artOf(form: string, node: SkillTrees.Node): string
	local kit = (Kits :: any)[form]
	local own = Theme.lightOf(form).art
	local fx = node.fx[1]
	local art: string?
	if type(fx[2]) == "string" then
		local id = SkillTrees.movesOf(form, fx[2])[1]
		art = MOVE_ART[id] or id
	elseif fx[1] == "reset" or fx[1] == "pierce" then
		art = kit.Skewer
	elseif fx[1] == "ultTime" or fx[1] == "meter" then
		art = kit.Ultimate
	else
		art = TRAIT_ART[fx[1]]
	end
	return if art and Art.has(art) then art else own
end

--- Where a skill of a branch is, from the middle of the tree.
local function spotAt(branch: number, n: number): Vector2
	local r, turn = SPOT[n][1], math.rad(BRANCH_AT[branch] + SPOT[n][2])
	return Vector2.new(math.cos(turn), math.sin(turn)) * r
end

--- The letters of a word come up one after the other.
local function rise(word: Kit.Word, from: number, each: number)
	for _, o in word.frame:GetChildren() do
		if o:IsA("ImageLabel") and o.Visible then
			local rest = o.Position
			local info = TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, rest.X.Offset * each)
			o.Position, o.ImageTransparency = rest + UDim2.fromOffset(0, from), 1
			Kit.tween(o, info, { Position = rest, ImageTransparency = 0 })
		end
	end
end

--- A text writes itself.
local function write(label: TextLabel, text: string, seconds: number)
	label.Text, label.MaxVisibleGraphemes = text, 0
	local all = utf8.len(text) or #text
	Kit.tween(label, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { MaxVisibleGraphemes = all }).Completed:Once(function()
		if label.Text == text then
			label.MaxVisibleGraphemes = -1
		end
	end)
end

--- A hairline that can run out from its left end.
local function hairline(y: number, color: Color3, parent: Instance): (boolean) -> ()
	local line = Kit.make("Frame", { Name = "Rule", Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(WIDE, 1), BackgroundColor3 = color, BackgroundTransparency = 0.3 }, parent)
	Kit.make("UIGradient", { Transparency = NumberSequence.new(0, 1) }, line)
	local tip = Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(5, 5), Rotation = 45, BackgroundColor3 = color }, line)
	return function(far)
		line.Size = UDim2.fromOffset(0, 1)
		Kit.tween(line, TweenInfo.new(if far then 0.9 else 0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, if far then 0.25 else 0), { Size = UDim2.fromOffset(WIDE, 1) })
		tip.Rotation = -90
		Kit.tween(tip, SLIDE, { Rotation = 45 })
	end
end

local SkillController = {}

local gui: ScreenGui
local arrive: () -> () -- the words come to their places
local opened: () -> ()
local stepWeapon: (way: number) -> ()
local paintFoot: () -> ()
local focus: () -> GuiButton?
local back = "" -- the screen to go back to

local function build()
	gui = Kit.gui("HollowSkills", 31, { IgnoreGuiInset = true, ClipToDeviceSafeArea = false, Enabled = false })
	local root = Kit.root(gui, 0.8, false)
	-- also over the strips beside a notch; Active, so that no click reaches the game
	local behind = Kit.box({ Name = "Behind", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 400, 1, 400), Active = true, ZIndex = 1 }, root)
	local stage = Kit.box({ Name = "Stage", Size = UDim2.fromScale(1, 1), ZIndex = 2 }, root)

	local form = "Marrow"
	local owned: SkillTrees.Owned = {}
	local chosen = "a1"
	local hovered = ""
	local waiting = false -- for the server
	local onItsWay = "" -- the skill that is paid for, while the light still runs to it
	local choose: (string, boolean?) -> ()
	local paint: (string, boolean?) -> ()

	local tree = Growth.new(behind, stage, function(id)
		choose(id)
	end, function(id, on)
		if on then
			hovered = id
		elseif hovered == id then
			hovered = ""
		end
		paint(id)
	end)

	local function level(): number
		return (player:GetAttribute("Level") or 1) :: number
	end

	-- on the left: the weapon whose tree this is, the points, and the other weapons
	local left = Kit.box({ Name = "Weapon", Size = UDim2.fromOffset(WIDE, HIGH), ZIndex = 2 }, stage)
	local right = Kit.box({ Name = "Skill", AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(WIDE, HIGH), ZIndex = 2 }, stage)
	local leftScale, rightScale = Kit.make("UIScale", {}, left), Kit.make("UIScale", {}, right)
	local showLeft, showRight = Kit.fader(left, 0.45, 0.16), Kit.fader(right, 0.45, 0.16)
	local name = Kit.letters("", 29, { MaxWidth = WIDE }, left)
	local levelText = Kit.text("", { Position = UDim2.fromOffset(0, 40), TextSize = 15, TextColor3 = C.Mute }, left)
	local bar = Kit.bar(WIDE - 40, 2, { Name = "Xp", Position = UDim2.fromOffset(0, 66) }, PALE, C.Paper, left)
	local points = Kit.letters("", 46, { Position = UDim2.fromOffset(0, 88), Color = PALE, MaxWidth = 90 }, left)
	local pointText = Kit.text("", { Position = UDim2.fromOffset(40, 110), TextSize = 15, TextColor3 = C.Bone }, left)
	local leftRule = hairline(154, PALE, left)
	local list = Kit.box({ Name = "Weapons", Position = UDim2.fromOffset(0, 170), Size = UDim2.fromOffset(WIDE, 272), ZIndex = 3 }, left)
	local mark = Kit.make("Frame", { Name = "Mark", Position = UDim2.fromOffset(0, 170), Size = UDim2.fromOffset(WIDE - 20, 32), BackgroundTransparency = 1, ZIndex = 2 }, left)
	local markPlate, markRim = Growth.plate(mark, 0)
	markPlate.ImageColor3, markRim.ImageColor3 = Color3.fromRGB(92, 120, 188), Growth.METAL
	Kit.tween(Growth.shine(markRim), TweenInfo.new(16, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 390 })
	type Picker = { form: string, sign: ImageLabel, word: Kit.Word, count: TextLabel, row: TextButton, plate: ImageLabel, rim: ImageLabel, over: boolean }
	local pickers: { Picker } = {}

	-- give every point back
	local undo = Kit.make("TextButton", { Name = "Reset", Position = UDim2.fromOffset(0, 450), Size = UDim2.fromOffset(190, 32), BackgroundTransparency = 1, Text = "" }, left)
	local undoPlate, undoRim = Growth.plate(Kit.face(undo), 0)
	undoPlate.ImageColor3, undoRim.ImageColor3 = Color3.fromRGB(34, 44, 78), Growth.STEEL:Lerp(NIGHT, 0.2)
	local undoWord = Kit.letters("Reset this tree", 13, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Color = C.Bone, ZIndex = 3 }, undoPlate.Parent)
	local undoNote = Kit.text("", { Position = UDim2.fromOffset(0, 484), Size = UDim2.fromOffset(WIDE, 16), TextSize = T.Small, TextColor3 = C.Bone }, left)
	local sure = 0 -- a reset asks twice; until when the second press counts

	-- on the right: the chosen skill
	local picture = Kit.box({ Name = "Picture", Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(100, 100) }, right)
	local stone: Growth.Stone? = nil
	local owner = Kit.text("", { Position = UDim2.fromOffset(0, 112), TextSize = 15 }, right)
	local title = Kit.letters("", 29, { Position = UDim2.fromOffset(0, 136), MaxWidth = WIDE }, right)
	local rightRule = hairline(184, WHITE, right)
	local text = Kit.text("", { Position = UDim2.fromOffset(0, 204), Size = UDim2.fromOffset(WIDE, 122), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 18, LineHeight = 1.15, TextColor3 = C.Paper }, right)
	local pips = Kit.box({ Name = "Cost", Position = UDim2.fromOffset(4, 352), Size = UDim2.fromOffset(WIDE, 12) }, right)
	local pip: { Frame } = {}
	for i = 1, 3 do
		pip[i] = Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(5 + (i - 1) * 20, 6), Size = UDim2.fromOffset(9, 9), Rotation = 45, BackgroundColor3 = PALE }, pips)
		Kit.make("UIStroke", { Color = PALE, Thickness = 1.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pip[i])
	end
	local costText = Kit.text("", { Position = UDim2.fromOffset(20, -3), TextSize = 15, TextColor3 = C.Bone }, pips)
	local note = Kit.text("", { Position = UDim2.fromOffset(0, 374), Size = UDim2.fromOffset(WIDE, 38), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 15, TextColor3 = C.Mute }, right)

	-- take it
	local button = Kit.make("TextButton", { Name = "Take", Position = UDim2.fromOffset(0, 424), Size = UDim2.fromOffset(WIDE, 54), BackgroundTransparency = 1, Text = "" }, right)
	local face = Kit.face(button)
	local function layer(art: string, z: number): ImageLabel
		return Art.sprite(art, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset((WIDE + 12) * 1.1, (WIDE + 12) * 1.1 * 224 / 1024), ZIndex = z }, face)
	end
	local plate, rim = layer("ButtonFill", 1), layer("ButtonFrame", 3)
	local gleam = layer("ButtonFill", 2) -- a slow light over it while it can be pressed
	local sweep = Kit.make("UIGradient", { Rotation = 20, Offset = Vector2.new(-1, 0), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.5, 0.72), NumberSequenceKeypoint.new(0.6, 1), NumberSequenceKeypoint.new(1, 1) }) }, gleam)
	Kit.tween(sweep, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 2.6), { Offset = Vector2.new(1, 0) })
	Kit.tween(Growth.shine(rim), TweenInfo.new(16, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 390 })
	local word = Kit.letters("Unlock", 21, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 4 }, face)
	local overTake = false

	local function may(id: string): (boolean, string?, boolean?)
		return SkillTrees.mayTake(form, owned, id, level(), SkillTrees.points(player))
	end

	function paint(id: string, instant: boolean?)
		if not tree.button(id) then
			return
		end
		local have = owned[id] == true and id ~= onItsWay
		local fits, _, shut = SkillTrees.fits(form, owned, id)
		tree.look(id, { have = have, ready = not have and id ~= onItsWay and fits and may(id), shut = shut == true, on = id == chosen, over = id == hovered }, instant)
	end

	local shownPoints = -1
	local function tell(failed: string?)
		local node = SkillTrees.find(form, chosen) :: SkillTrees.Node
		local branch = SkillTrees.TREES[form][node.branch]
		local left_ = SkillTrees.points(player)
		local lv, most = level(), SkillTrees.MAX_LEVEL
		if shownPoints ~= left_ then
			points.set(tostring(left_))
			if shownPoints >= 0 then
				points.slam(2.2)
			end
			shownPoints = left_
		end
		pointText.Position = UDim2.fromOffset(points.width() + 12, 112)
		pointText.Text = if left_ == 1 then "skill point" else "skill points"
		local xp = (player:GetAttribute("Xp") or 0) :: number
		levelText.Text = if lv >= most then `Level {lv}` else `Level {lv}   {Kit.comma(xp)} / {Kit.comma(SkillTrees.need(lv))} XP`
		bar.set(if lv >= most then 1 else xp / SkillTrees.need(lv))

		local color = Growth.BRANCH[node.branch]
		local have = owned[chosen] == true and chosen ~= onItsWay
		local ok, why = may(chosen)
		ok = ok and chosen ~= onItsWay
		local unsaved = player:GetAttribute("Progress") == "Unsaved"
		owner.Text = branch.name .. (if node.n == 6 then ", last skill" elseif node.n == 1 then ", first skill" elseif spotAt(node.branch, node.n).X < spotAt(node.branch, node.n + (if node.n <= 3 then 2 else -2)).X then ", left path" else ", right path")
		owner.TextColor3 = color:Lerp(WHITE, 0.25)
		local look = artOf(form, node) .. node.branch .. node.n
		if picture:GetAttribute("Look") ~= look then
			picture:SetAttribute("Look", look)
			picture:ClearAllChildren()
			local new = Growth.stone(node.n, color, artOf(form, node), (if node.n == 6 then 0.98 elseif node.n == 1 then 1.16 else 1.36), picture)
			Kit.tween(new.shine, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 390 })
			stone = new
		end
		if stone then
			Growth.cut(stone, color, have, ok, false, true, Theme.Tween.Fade)
		end
		for i, p in pip do
			p.Visible = i <= node.cost
			Kit.tween(p, Theme.Tween.Fade, { BackgroundTransparency = if have or ok then 0 else 1 })
		end
		costText.Position = UDim2.fromOffset(node.cost * 20 + 4, -3)
		costText.Text = if have then "Paid" else `{node.cost} {if node.cost == 1 then "point" else "points"}`
		note.Text = failed or (if have then "Yours, whenever you carry this weapon." elseif ok then (if node.n == 2 or node.n == 4 then "This closes the other path." elseif node.n == 6 then "You can only have one last skill." else "") elseif chosen == onItsWay then "" else why or "")
		note.TextColor3 = if failed or (not ok and not have) then C.RedSoft else C.Mute
		word.set(if have or chosen == onItsWay then "Owned" else "Unlock")
		word.tint(if ok then C.Paper else C.Mute, Theme.Tween.Fast)
		Kit.tween(plate, Theme.Tween.Fast, { ImageColor3 = if ok then color:Lerp(NIGHT, if overTake then 0.3 else 0.5) else Color3.fromRGB(34, 44, 78), ImageTransparency = if ok then 0 else 0.4 })
		Kit.tween(rim, Theme.Tween.Fast, { ImageColor3 = if ok then Growth.METAL elseif have then Growth.METAL:Lerp(NIGHT, 0.4) else Growth.STEEL:Lerp(NIGHT, 0.35) })
		gleam.Visible = ok
		local any = next(owned) ~= nil
		undo.Visible = any
		undoWord.set(if os.clock() < sure then "Press again to reset" else "Reset this tree")
		undoNote.Visible = any or unsaved
		undoNote.Text = if unsaved then "Your progress can't be saved right now." else "Free. You get every point back."
	end

	local function refresh(instant: boolean?)
		owned = SkillTrees.owned(player, form)
		for _, branch in SkillTrees.TREES[form] do
			for _, node in branch.nodes do
				paint(node.id, instant)
			end
		end
		tell()
		for _, p in pickers do
			local on = p.form == form
			local n = 0
			for _ in if on then owned else SkillTrees.owned(player, p.form) do
				n += 1
			end
			p.count.Text = if n > 0 then tostring(n) else ""
			local quiet = C.Mute:Lerp(C.Bone, 0.3)
			Kit.tween(p.plate, SLIDE, { ImageTransparency = if on then 1 else 0.35 }) -- the bright one is under it
			Kit.tween(p.rim, SLIDE, { ImageTransparency = if on then 1 else 0.5 })
			Kit.tween(p.sign, Theme.Tween.Fade, { ImageColor3 = if on then Theme.lightOf(p.form).accent:Lerp(WHITE, 0.6) elseif p.over then C.Paper else quiet })
			p.word.tint(if on or p.over then C.Paper else quiet, Theme.Tween.Fast)
			Kit.tween(p.word.frame, SLIDE, { Position = UDim2.new(0, if on then 50 else 46, 0.5, 0) })
			if on then
				Kit.tween(mark, SLIDE, { Position = UDim2.fromOffset(0, 170 + p.row.Position.Y.Offset), Size = UDim2.fromOffset(WIDE - 20, p.row.Size.Y.Offset) })
			end
		end
	end

	--- The words about a skill come in again.
	local function announce()
		local node = SkillTrees.find(form, chosen) :: SkillTrees.Node
		title.set(node.name)
		rise(title, 16, 0.0011)
		write(text, SkillTrees.describe(form, node), 0.45)
		rightRule(false)
		owner.Position = UDim2.fromOffset(18, 112)
		Kit.tween(owner, SLIDE, { Position = UDim2.fromOffset(0, 112) })
		picture.Position = UDim2.fromOffset(28, 0)
		Kit.tween(picture, SLIDE, { Position = UDim2.fromOffset(0, 0) })
		for i, p in pip do
			p.Rotation = -135
			Kit.tween(p, TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.08 * i), { Rotation = 45 })
		end
	end

	function choose(id: string, quiet: boolean?)
		local old = chosen
		chosen = id
		paint(old)
		paint(id)
		tree.choose(id)
		tell()
		if old ~= id or quiet then
			announce()
		end
	end

	--- The first one that could be taken now, or else the first.
	local function next_(): string
		for _, branch in SkillTrees.TREES[form] do
			for _, node in branch.nodes do
				if may(node.id) then
					return node.id
				end
			end
		end
		return "a1"
	end

	local function plant()
		sure, hovered, onItsWay = 0, "", ""
		owned = SkillTrees.owned(player, form)
		local skills: { Growth.Skill } = {}
		local names: { string } = {}
		for b, branch in SkillTrees.TREES[form] do
			names[b] = branch.name
			for n, node in branch.nodes do
				local after: { string } = {}
				for _, k in AFTER[n] do
					table.insert(after, branch.nodes[k].id)
				end
				table.insert(skills, { id = node.id, n = n, branch = b, name = node.name, art = artOf(form, node), at = spotAt(b, n), after = after })
			end
		end
		tree.plant("Sign" .. form, Theme.lightOf(form).accent, skills, names)
		chosen = next_()
		refresh(true)
		tree.choose(chosen)
	end

	local function pick(f: string)
		form = f
		name.set(tools.nameOf(f))
		rise(name, 18, 0.001)
		for _, p in pickers do -- the mark goes ahead
			if p.form == f then
				Kit.tween(mark, SLIDE, { Position = UDim2.fromOffset(0, 170 + p.row.Position.Y.Offset) })
			end
		end
		tree.swap(function()
			plant()
			announce()
			Sound.play("Swap")
			if Kit.device() == "Gamepad" then
				GuiService.SelectedObject = focus()
			end
		end)
	end

	local function fillList()
		list:ClearAllChildren()
		table.clear(pickers)
		local all: { string } = {}
		for i, info in tools.FORMS do
			if tools.ours(i) and SkillTrees.TREES[info.form] then
				table.insert(all, info.form)
			end
		end
		local each = math.min(272 / #all, 36)
		for i, f in all do
			local row = Kit.make("TextButton", { Name = f, Position = UDim2.fromOffset(0, (i - 1) * each), Size = UDim2.fromOffset(WIDE - 20, each - 2), BackgroundTransparency = 1, Text = "" }, list)
			local inner = Kit.face(row)
			local rowPlate, rowRim = Growth.plate(inner, -2)
			rowPlate.ImageColor3, rowPlate.ImageTransparency = Color3.fromRGB(30, 38, 70), 1
			rowRim.ImageColor3, rowRim.ImageTransparency = Growth.STEEL:Lerp(NIGHT, 0.15), 1
			local p: Picker = {
				form = f,
				row = row,
				plate = rowPlate,
				rim = rowRim,
				over = false,
				sign = Art.sprite("Sign" .. f, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 28, 0.5, 0), Size = UDim2.fromOffset(23, 23) }, inner),
				word = Kit.letters(tools.nameOf(f), 16, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 46, 0.5, 0), MaxWidth = 136 }, inner),
				count = Kit.text("", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), TextSize = 15, TextColor3 = PALE }, inner),
			}
			table.insert(pickers, p)
			Kit.button(row, function(on)
				p.over = on
				if p.form ~= form then
					local c = if on then C.Paper else C.Mute:Lerp(C.Bone, 0.3)
					Kit.tween(p.sign, Theme.Tween.Fast, { ImageColor3 = c })
					Kit.tween(p.rim, Theme.Tween.Fast, { ImageColor3 = if on then Growth.METAL:Lerp(NIGHT, 0.2) else Growth.STEEL:Lerp(NIGHT, 0.15) })
					p.word.tint(c, Theme.Tween.Fast)
					Kit.tween(p.word.frame, SLIDE, { Position = UDim2.new(0, if on then 50 else 46, 0.5, 0) })
				end
			end, function()
				pick(f)
			end, {
				sound = "Page",
				quiet = true,
				works = function()
					return p.form ~= form
				end,
			})
		end
	end

	function stepWeapon(way: number)
		for i, p in pickers do
			if p.form == form and #pickers > 1 then
				Sound.play("Page")
				pick(pickers[(i - 1 + way) % #pickers + 1].form)
				return
			end
		end
	end

	local function wornForm(): string
		local f = tools.FORMS[tools.worn()].form
		return if SkillTrees.ours(player, f) then f elseif pickers[1] then pickers[1].form else f
	end

	--- Ask the server. Its answer is the attributes; only a refusal needs words.
	local function ask(what: string, ...: any): boolean
		if waiting then
			return false
		end
		waiting = true
		local args = table.pack(...)
		local sent, ok, why = pcall(function()
			return Net.func("Progress", what):InvokeServer(table.unpack(args))
		end)
		waiting = false
		if not sent or not ok then
			Sound.play("Fail", 0.7)
			tell(if sent then why else "That did not get through. Try again.")
			return false
		end
		return true
	end

	Kit.button(button, function(on)
		overTake = on
		tell()
	end, function()
		local id, f = chosen, form
		onItsWay = id -- it only lights up when the light gets there
		if ask("Take", f, id) then
			if form ~= f then
				return
			end
			Sound.play("Charge")
			tree.strike(id, function()
				Sound.play(if (SkillTrees.find(f, id) :: SkillTrees.Node).n == 6 then "UnlockLast" else "Unlock")
				onItsWay = ""
				refresh()
				word.slam(1.8)
			end)
		else
			onItsWay = ""
			paint(id)
		end
	end, {
		sound = "Press",
		works = function()
			return not waiting and onItsWay == "" and may(chosen)
		end,
	})
	Kit.button(undo, function(on)
		undoWord.tint(if on then C.RedSoft else C.Bone, Theme.Tween.Fast)
	end, function()
		if os.clock() > sure then
			sure = os.clock() + 4
			tell()
			task.delay(4.1, function()
				if os.clock() > sure then
					tell()
				end
			end)
			return
		end
		sure = 0
		if ask("Reset", form) then
			Sound.play("Reset")
		end
	end)

	local queued = false
	local function changed()
		if queued then
			return
		end
		queued = true
		task.defer(function() -- several attributes at once
			queued = false
			refresh()
		end)
	end
	for _, key in { "Level", "Xp", "Progress" } do
		player:GetAttributeChangedSignal(key):Connect(changed)
	end
	for f in SkillTrees.TREES do
		player:GetAttributeChangedSignal(SkillTrees.attribute(f)):Connect(changed)
	end
	player:GetAttributeChangedSignal("Side"):Connect(function()
		fillList()
		form = wornForm()
		plant()
	end)
	function opened()
		form = wornForm()
		name.set(tools.nameOf(form))
		plant()
		tree.open()
		task.delay(0.3, function()
			rise(name, 22, 0.0014)
			announce()
		end)
	end
	function focus()
		return tree.button(chosen)
	end

	-- the top: what this is, and the way out
	local top = Kit.box({ Name = "Top", Size = UDim2.new(1, 0, 0, 80), ZIndex = 3 }, stage)
	local showTop = Kit.fader(top, 0.4, 0.14)
	local heading = Kit.letters("Skill tree", 19, { AnchorPoint = Vector2.new(0, 0.5), Color = C.Mute }, top)
	local close = Kit.make("TextButton", { Name = "Close", AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Text = "" }, top)
	local closeFace = Kit.face(close)
	Icons.new(closeFace, "Close", C.Paper, 1.4).frame.Size = UDim2.fromScale(0.4, 0.4)
	Kit.button(close, Kit.gem(closeFace), SkillController.close, { round = true })
	-- and which keys work here
	local foot = Kit.box({ Name = "Foot", AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(400, 22) }, top)
	function paintFoot()
		foot:ClearAllChildren()
		local device = Kit.device()
		if device == "Touch" then
			return
		end
		Kit.row(foot, 8, { HorizontalAlignment = Enum.HorizontalAlignment.Right })
		local pad = device == "Gamepad"
		local hints = { { if pad then "L1" else "Q" }, { if pad then "R1" else "E", "Weapon" }, { if pad then "B" else "N", if back == "Menu" then "Back" else "Close" } }
		for i, h in hints do
			Kit.key(h[1], { LayoutOrder = i * 2 }, foot)
			if h[2] then
				local label = Kit.text(h[2], { LayoutOrder = i * 2 + 1, TextSize = T.Small, TextColor3 = C.Mute }, foot)
				Kit.make("UIPadding", { PaddingRight = UDim.new(0, if i < #hints then 14 else 0) }, label)
			end
		end
	end
	Kit.onDevice(function()
		paintFoot()
	end)

	local leftAt, rightAt = UDim2.new(), UDim2.new()
	local came = 0
	local function relayout()
		local s = 1 / math.max(root.Size.X.Scale, 0.01)
		local w, h = gui.AbsoluteSize.X / s, gui.AbsoluteSize.Y / s
		local tall = h > 620
		local m = math.max(if w > 1150 then 48 else 22, w / 2 - 640)
		local y, head = if tall then 46 else 30, if tall then 92 else 56
		local k = math.clamp((h - head - 12) / HIGH, 0.6, 1)
		leftScale.Scale, rightScale.Scale = k, k
		local at = head + math.max(0, h - head - 30 - HIGH * k) * 0.4
		leftAt, rightAt = UDim2.fromOffset(m, at), UDim2.new(1, -m, 0, at)
		heading.frame.Position = UDim2.fromOffset(m, y)
		close.Position = UDim2.new(1, -m + 8, 0, y)
		foot.Position = UDim2.new(1, -m - 42, 0, y)
		local zoom = math.clamp(math.min((h - 20) / TREE.Y, (w - 2 * (m + WIDE * k + 4)) / TREE.X), 0.5, 1.3)
		tree.layout(Vector2.new(0, 42 * zoom), zoom, Vector2.new(w, h), s)
		if os.clock() - came < 0.3 then
			arrive() -- its size is only known once it is there
		else
			left.Position, right.Position = leftAt, rightAt
		end
	end
	function arrive()
		local info = TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, 0.22)
		left.Position, right.Position = leftAt - UDim2.fromOffset(70, 0), rightAt + UDim2.fromOffset(70, 0)
		Kit.tween(left, info, { Position = leftAt })
		Kit.tween(right, info, { Position = rightAt })
	end
	root:GetPropertyChangedSignal("Size"):Connect(relayout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)

	for _, show in { showLeft, showRight, showTop } do
		show(false, true)
	end
	local function enter(from: string)
		back = from
		came = os.clock()
		Sound.play("TreeOpen")
		Sound.place(true)
		gui.Enabled = true
		stage.Interactable, behind.Active = true, true
		paintFoot()
		relayout()
		opened()
		leftRule(true)
		task.delay(0.2, function()
			if State.screen == "Skills" then
				showLeft(true)
				showRight(true)
				showTop(true)
			end
		end)
	end
	local function leave(to: string)
		if to == "" then
			GuiService.SelectedObject = nil
			Sound.play("TreeClose")
		end
		Sound.place(false)
		stage.Interactable, behind.Active = false, false
		showLeft(false)
		showRight(false)
		showTop(false)
		local out = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Kit.tween(left, out, { Position = leftAt - UDim2.fromOffset(50, 0) })
		Kit.tween(right, out, { Position = rightAt + UDim2.fromOffset(50, 0) })
		tree.close(function()
			gui.Enabled = false
		end)
	end

	fillList()
	form = wornForm()
	plant()
	relayout()

	local SINK = "Hollow_SkillsSink"
	State.screenChanged:Connect(function(new, old)
		if new == "Skills" then
			enter(old)
			if Kit.device() == "Gamepad" then
				GuiService.SelectedObject = focus()
			end
			-- fight keys do nothing here; B goes back and the bumpers change the weapon
			ContextActionService:BindActionAtPriority(SINK, function(_, state, input)
				if state == Enum.UserInputState.Begin then
					if input.KeyCode == Enum.KeyCode.ButtonB then
						SkillController.close()
					elseif input.KeyCode == Enum.KeyCode.ButtonL1 or input.KeyCode == Enum.KeyCode.Q then
						stepWeapon(-1)
					elseif input.KeyCode == Enum.KeyCode.ButtonR1 or input.KeyCode == Enum.KeyCode.E then
						stepWeapon(1)
					end
				end
				return Enum.ContextActionResult.Sink
			end, false, 3000, Enum.KeyCode.One, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.R, Enum.KeyCode.F, Enum.KeyCode.G, Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.V, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.ButtonL2, Enum.KeyCode.ButtonR2)
		elseif old == "Skills" then
			ContextActionService:UnbindAction(SINK)
			leave(new)
		end
	end)
end

function SkillController.open()
	-- never over the wake-up cutscene, which owns the screen
	if player:GetAttribute("PrologueStage") ~= "Intro" then
		State.setScreen("Skills")
	end
end

--- Back to where the player came from.
function SkillController.close()
	if State.screen == "Skills" then
		State.setScreen(if back == "Menu" then "Menu" else "")
	end
end

function SkillController.init()
	build()
end

function SkillController.start()
	ContextActionService:BindAction("Hollow_Skills", function(_, state)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		if State.screen == "Skills" then
			SkillController.close()
		else
			SkillController.open()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.N)
	player:GetAttributeChangedSignal("PrologueStage"):Connect(function()
		if player:GetAttribute("PrologueStage") == "Intro" and State.screen == "Skills" then
			State.setScreen("")
		end
	end)
end

return SkillController
