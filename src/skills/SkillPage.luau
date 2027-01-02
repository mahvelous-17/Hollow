--!strict
--[[
	The Skills page of the menu: the tree of one weapon at a time, growing out of its sign. Three branches,
	each splitting into two paths that meet again in the branch's last skill. They hang in the night sky like
	constellations, each branch in its own colour; what is owned shines (Heavens). The words, the picture, the
	price and the button are on the left.
	Trees, prices and rules: shared Combat/SkillTrees. The server decides (ProgressService).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Kits = require(Hollow:WaitForChild("Combat"):WaitForChild("Kits"))
local Net = require(Hollow:WaitForChild("Net"))
local SkillTrees = require(Hollow:WaitForChild("Combat"):WaitForChild("SkillTrees"))
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Sound = require(Ui:WaitForChild("Sound"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))
local Heavens = require(script:WaitForChild("Heavens"))

local player = Players.LocalPlayer
local C, T = Theme.Color, Theme.Text
local WHITE = Color3.new(1, 1, 1)

local WIDE = 300 -- the words
local TREE = Vector2.new(860, 550)
local ROOT = Vector2.new(430, 496)
local COLUMN = { 150, 430, 710 }
-- by the number in a skill's id: how far from the middle of its branch, and how high
local SPOT = { Vector2.new(0, 378), Vector2.new(-68, 282), Vector2.new(-68, 186), Vector2.new(68, 282), Vector2.new(68, 186), Vector2.new(0, 92) }
local LINKS = { { 1, 2 }, { 2, 3 }, { 3, 6 }, { 1, 4 }, { 4, 5 }, { 5, 6 } }
local SIZE = { 72, 62, 62, 62, 62, 88 }
local BRUSH = Color3.fromRGB(116, 78, 214)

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

type Spot = { node: SkillTrees.Node, gem: Heavens.Gem, color: Color3, size: UIScale, name: TextLabel, at: Vector2, show: Kit.Fade }
type Vein = { stroke: Kit.Stroke, from: string?, to: string, wait: number, a: Vector2, b: Vector2 }

return function(Pages: any)
	Pages.build.Skills = function(page: Frame)
		local tools = Pages.tools
		local FORMS = tools.FORMS
		local left = tools.block("Detail", WIDE, 550, tools.onLeft, page)
		local web = Kit.box({ Name = "Tree", Size = UDim2.fromOffset(TREE.X, TREE.Y) }, page)
		local webScale = Kit.make("UIScale", {}, web)
		table.insert(tools.blocks, {
			frame = web,
			scale = webScale,
			high = TREE.Y,
			place = function(margin: number, w: number, s: number)
				local from = tools.onLeft(margin, w) + WIDE * s + 24
				local room = math.min(w - 20, w / 2 + Pages.REACH + 60) - from
				local k = math.min(s, room / TREE.X)
				webScale.Scale = k
				return from + (room - TREE.X * k) / 2
			end,
		})

		local form = "Marrow"
		local owned: SkillTrees.Owned = {}
		local spots: { [string]: Spot } = {}
		local veins: { Vein } = {}
		local chosen = "a1"
		local waiting = false -- for the server
		local tops: { Vector2 } = {}
		for b, x in COLUMN do
			tops[b] = Vector2.new(x, SPOT[6].Y)
		end
		local heavens = Heavens.new(page, web, ROOT, COLUMN, tops, function()
			return State.menuOpen and page.Visible
		end)
		local tree = Kit.box({ Name = "Grown", Size = UDim2.fromScale(1, 1) }, web)

		local function level(): number
			return (player:GetAttribute("Level") or 1) :: number
		end

		-- the weapons of this side, as their signs
		local row = Kit.box({ Name = "Weapons", Size = UDim2.fromOffset(WIDE, 38) }, left)
		local pickers: { { form: string, sign: ImageLabel, line: Frame, over: boolean } } = {}

		local name = Kit.letters("", 26, { Position = UDim2.fromOffset(0, 56), MaxWidth = 190 }, left)
		local points = Kit.letters("", 26, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(WIDE, 56), Color = Heavens.GOLD, MaxWidth = 60 }, left)
		local levelText = Kit.text("", { Position = UDim2.fromOffset(0, 92), TextSize = 15, TextColor3 = C.Mute }, left)
		local pointText = Kit.text("", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(WIDE, 92), TextSize = 15, TextColor3 = C.Mute }, left)
		local bar = Kit.bar(WIDE, 3, { Name = "Xp", Position = UDim2.fromOffset(0, 118) }, C.Bone, C.Paper, left)

		local owner = tools.small("", 0, 142, left)
		local title = Kit.letters("", 30, { Position = UDim2.fromOffset(0, 166), MaxWidth = WIDE - 84 }, left)
		local stone = Art.sprite("GemGlass", { Name = "Picture", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(WIDE - 34, 172), Size = UDim2.fromOffset(88, 88) }, left)
		local art = Art.sprite("Lash", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(46, 46) }, stone)
		tools.rule(210, WIDE, left)
		local text = Kit.text("", { Position = UDim2.fromOffset(0, 224), Size = UDim2.fromOffset(WIDE, 116), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = C.Bone }, left)
		local note = Kit.text("", { Position = UDim2.fromOffset(0, 346), Size = UDim2.fromOffset(WIDE, 40), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Bottom, TextSize = 15, TextColor3 = C.Mute }, left)

		-- take it
		local button = Kit.make("TextButton", { Name = "Take", Position = UDim2.fromOffset(0, 400), Size = UDim2.fromOffset(170, 46), BackgroundTransparency = 1, Text = "" }, left)
		local face = Kit.face(button)
		local plate = Kit.make("Frame", { Name = "Plate", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Ink, BackgroundTransparency = 0.3 }, face)
		local edge = Kit.make("UIStroke", { Color = C.Paper, Thickness = 1, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, plate)
		local paint = Kit.stroke("Brush", { AnchorPoint = Vector2.new(0.445, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(190, 46), ImageColor3 = BRUSH, ZIndex = 2 }, face)
		local word = Kit.letters("Unlock", 21, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 3 }, face)
		local overTake = false

		-- and give it all back
		local undo = Kit.make("TextButton", { Name = "Reset", Position = UDim2.fromOffset(0, 462), Size = UDim2.fromOffset(WIDE, 34), BackgroundTransparency = 1, Text = "" }, left)
		local undoWord = Kit.letters("Reset this tree", 17, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Color = C.Mute }, Kit.face(undo))
		local undoNote = Kit.text("Free. You get every point back.", { Position = UDim2.fromOffset(0, 496), TextSize = T.Small, TextColor3 = C.Mute }, left)
		local sure = 0 -- a reset asks twice; until when the second press counts

		local function may(id: string): (boolean, string?, boolean?)
			return SkillTrees.mayTake(form, owned, id, level(), SkillTrees.points(player))
		end

		local function paintSpot(id: string, over: boolean)
			local s = spots[id]
			local on, have = id == chosen, owned[id] == true
			local fits, _, shut = SkillTrees.fits(form, owned, id)
			local ready = not have and may(id)
			s.gem.set(have, fits and ready, shut == true, on, over)
			s.name.TextColor3 = if have or on then C.Paper elseif ready then C.Bone else C.Mute:Lerp(C.Bone, 0.5)
			s.name.TextTransparency = if shut and not on then 0.4 elseif have or on or ready then 0 else 0.1
			Kit.tween(s.size, Theme.Tween.Settle, { Scale = if on then 1.14 elseif over then 1.07 else 1 })
		end

		local function paintVeins()
			for _, v in veins do
				local have = owned[v.to] and (v.from == nil or owned[v.from])
				local _, _, shut = SkillTrees.fits(form, owned, v.to)
				local near = not have and (v.from == nil or owned[v.from]) and not shut
				local color = spots[v.to].color
				Kit.tween(v.stroke.frame, Theme.Tween.Fade, {
					ImageColor3 = if have then color:Lerp(WHITE, 0.45) elseif shut then C.Mute else color:Lerp(WHITE, 0.15),
					ImageTransparency = if have then 0 elseif near then 0.25 elseif shut then 0.84 else 0.58,
					Size = UDim2.fromOffset((v.b - v.a).Magnitude, if have then 46 else 24),
				})
				heavens.spark(v, have == true, v.a, v.b, color, tree)
			end
			for b, branch in SkillTrees.TREES[form] do
				local n = 0
				for _, node in branch.nodes do
					n += if owned[node.id] then 1 else 0
				end
				heavens.branch(b, n, owned[branch.nodes[6].id] == true)
			end
		end

		local function tell(failed: string?)
			local node = SkillTrees.find(form, chosen) :: SkillTrees.Node
			local branch = SkillTrees.TREES[form][node.branch]
			local left_ = SkillTrees.points(player)
			local lv, most = level(), SkillTrees.MAX_LEVEL
			name.set(tools.nameOf(form))
			points.set(tostring(left_))
			pointText.Text = if left_ == 1 then "skill point" else "skill points"
			local xp = (player:GetAttribute("Xp") or 0) :: number
			levelText.Text = if lv >= most then `Level {lv}` else `Level {lv}   {Kit.comma(xp)} / {Kit.comma(SkillTrees.need(lv))} XP`
			bar.set(if lv >= most then 1 else xp / SkillTrees.need(lv))

			owner.Text = branch.name .. (if node.n == 6 then ", last skill" elseif node.n == 1 then ", first skill" elseif node.n <= 3 then ", left path" else ", right path")
			title.set(node.name)
			local pic = artOf(form, node)
			Art.set(art, pic)
			art.ImageColor3 = Art.paint(pic)
			stone.ImageColor3 = Heavens.BRANCH[node.branch]:Lerp(WHITE, 0.2)
			text.Text = SkillTrees.describe(form, node)
			local have = owned[chosen] == true
			local ok, why = may(chosen)
			local unsaved = player:GetAttribute("Progress") == "Unsaved"
			note.Text = failed or (if have then "Yours, whenever you carry this weapon." elseif ok then `Costs {node.cost} {if node.cost == 1 then "point" else "points"}.{if node.n == 2 or node.n == 4 then " This closes the other path." elseif node.n == 6 then " You can only have one last skill." else ""}` else why or "")
			note.TextColor3 = if failed or (not ok and not have) then C.RedSoft else C.Mute
			word.set(if have then "Owned" else "Unlock")
			word.tint(if ok then C.Paper else C.Mute, Theme.Tween.Fade)
			paint.paint(overTake and ok)
			Kit.tween(edge, Theme.Tween.Fade, { Transparency = if ok then 0.3 else 0.85 })
			local any = next(owned) ~= nil
			undo.Visible = any
			undoWord.set(if os.clock() < sure then "Press again to reset" else "Reset this tree")
			undoNote.Visible = any or unsaved
			undoNote.Text = if unsaved then "Your progress can't be saved right now." else "Free. You get every point back."
		end

		local function refresh()
			owned = SkillTrees.owned(player, form)
			for id in spots do
				paintSpot(id, false)
			end
			paintVeins()
			tell()
			for _, p in pickers do
				local on = p.form == form
				p.line.Visible = on
				p.sign.ImageColor3 = if on then Theme.lightOf(p.form).accent:Lerp(WHITE, 0.55) elseif p.over then C.Paper else C.Mute
			end
		end

		local function choose(id: string)
			local old = chosen
			chosen = id
			if spots[old] then
				paintSpot(old, false)
			end
			paintSpot(id, false)
			heavens.point(spots[id].at, SIZE[spots[id].node.n], spots[id].color)
			tell()
			if old ~= id then
				for _, w in { title.frame, text } :: { GuiObject } do
					local y = w.Position.Y.Offset
					w.Position = UDim2.fromOffset(14, y)
					Kit.tween(w, Theme.Tween.Settle, { Position = UDim2.fromOffset(0, y) })
				end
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

		local core = Art.sprite("SignMarrow", { Name = "Core", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(ROOT.X, ROOT.Y), Size = UDim2.fromOffset(70, 70), ZIndex = 4 }, web)

		local function vein(from: string?, to: string, a: Vector2, b: Vector2, thick: number, wait: number)
			local way = b - a
			local stroke = Kit.stroke("Beam", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2), Size = UDim2.fromOffset(way.Magnitude, thick), Rotation = math.deg(math.atan2(way.Y, way.X)), ZIndex = 1 }, tree)
			table.insert(veins, { stroke = stroke, from = from, to = to, wait = wait, a = a, b = b })
		end

		local run = 0
		--- The veins run up from the weapon and the skills open one after the other.
		local function grow()
			run += 1
			local mine = run
			heavens.open()
			heavens.point(spots[chosen].at, SIZE[spots[chosen].node.n], spots[chosen].color)
			for _, v in veins do
				v.stroke.paint(false, 0)
				task.delay(0.05 + v.wait, function()
					if run == mine then
						v.stroke.paint(true, 0.6)
					end
				end)
			end
			for id, s in spots do
				s.show(false, true)
				task.delay(0.18 + (378 - s.at.Y) / 620, function()
					if run == mine then
						s.size.Scale = 0.6
						s.show(true)
						paintSpot(id, false)
					end
				end)
			end
		end

		local function plant(new: string)
			form = new
			sure = 0
			owned = SkillTrees.owned(player, form)
			tree:ClearAllChildren()
			table.clear(spots)
			table.clear(veins)
			heavens.colour(Theme.lightOf(form).accent)
			Art.set(core, "Sign" .. form)
			for b, branch in SkillTrees.TREES[form] do
				local function at(n: number): Vector2
					return Vector2.new(COLUMN[b] + SPOT[n].X, SPOT[n].Y)
				end
				local c = branch.nodes[1].id:sub(1, 1)
				local color = Heavens.BRANCH[b]
				Kit.letters(branch.name, 20, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(COLUMN[b], 4), MaxWidth = 250, Color = color:Lerp(WHITE, 0.45), ZIndex = 3 }, tree)
				vein(nil, c .. 1, ROOT, at(1), 24, 0)
				for _, link in LINKS do
					vein(c .. link[1], c .. link[2], at(link[1]), at(link[2]), 24, 0.15 + (378 - SPOT[link[1]].Y) / 620)
				end
				for n, node in branch.nodes do
					local id, size = node.id, SIZE[n]
					local press = Kit.make("TextButton", { Name = id, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at(n).X, at(n).Y), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Text = "", ZIndex = 3 }, tree)
					local scale = Kit.make("UIScale", {}, press)
					local gem = heavens.gem(size, color, Kit.face(press))
					local label = Kit.text(node.name, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, -4), Size = UDim2.fromOffset(136, 18), TextSize = T.Small, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.2, ZIndex = 6 }, press)
					spots[id] = { node = node, gem = gem, color = color, size = scale, name = label, at = at(n), show = Kit.fader(press, 0.3, 0.1) }
					Kit.button(press, function(on)
						paintSpot(id, on)
					end, function()
						choose(id)
					end, {
						sound = "Node",
						quiet = true,
						works = function()
							return id ~= chosen
						end,
					})
				end
			end
			chosen = next_()
			refresh()
		end

		local function fillRow()
			row:ClearAllChildren()
			table.clear(pickers)
			local list: { string } = {}
			for i, info in FORMS do
				if tools.ours(i) and SkillTrees.TREES[info.form] then
					table.insert(list, info.form)
				end
			end
			for i, f in list do
				local pick = Kit.make("TextButton", { Name = f, Position = UDim2.fromOffset((i - 1) * 37.5, 0), Size = UDim2.fromOffset(36, 38), BackgroundTransparency = 1, Text = "" }, row)
				local sign = Art.sprite("Sign" .. f, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(34, 34) }, Kit.face(pick))
				local line = Kit.make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(22, 2), BackgroundColor3 = Heavens.GOLD, Visible = false }, pick)
				local p = { form = f, sign = sign, line = line, over = false }
				table.insert(pickers, p)
				Kit.button(pick, function(on)
					p.over = on
					if p.form ~= form then
						sign.ImageColor3 = if on then C.Paper else C.Mute
					end
				end, function()
					plant(f)
					grow()
				end, {
					sound = "Page",
					quiet = true,
					works = function()
						return p.form ~= form
					end,
				})
			end
		end

		local function wornForm(): string
			local f = FORMS[tools.worn()].form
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
			paint.paint(on and may(chosen))
		end, function()
			local id, f = chosen, form
			if ask("Take", f, id) and form == f then
				Sound.play("Grow")
				for _, v in veins do
					if v.to == id and (v.from == nil or owned[v.from]) then
						v.stroke.paint(false, 0)
						v.stroke.paint(true, 0.5)
					end
				end
				spots[id].gem.flash()
				heavens.surge(spots[id].at, spots[id].node.n == 6, spots[id].color)
			end
		end, {
			sound = "Press",
			works = function()
				return not waiting and may(chosen)
			end,
		})
		Kit.button(undo, function(on)
			undoWord.tint(if on then C.RedSoft else C.Mute, Theme.Tween.Fast)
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
				Sound.play("Strike")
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
			fillRow()
			plant(wornForm())
		end)
		tools.onWorn(function()
			if not (State.menuOpen and page.Visible) then
				plant(wornForm())
			end
		end)
		Pages.opened.Skills = function()
			if wornForm() ~= form then
				plant(wornForm())
			end
			chosen = next_()
			refresh()
			grow()
			Sound.play("Grow")
		end
		fillRow()
		plant(wornForm())
	end
end
