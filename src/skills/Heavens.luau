--!strict
--[[
	The night heavens that a skill tree hangs in: a river of stars, a star map that turns behind the tree, the
	lit edge of a planet, light from above and falling stars; and what the tree is made of: crystals in metal
	frames and links of wire with light in them. Each branch has its own colour. An owned skill is awake and
	framed in gold, one that can be taken breathes, one on a closed path has gone out. The sky leans a little
	after the mouse and after the chosen skill. Pictures: tools/ui_art/heavens.py. Runs only while its page is
	seen.
]]
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Ui = script.Parent.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Theme = require(Ui:WaitForChild("Theme"))

local C = Theme.Color
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 222, 158)
local BRANCH = { Color3.fromRGB(255, 122, 196), Color3.fromRGB(255, 204, 98), Color3.fromRGB(98, 204, 255) }
local NIGHT = Color3.fromRGB(7, 5, 22)
local MID = Vector2.new(0.5, 0.5)
local CENTER = UDim2.fromScale(0.5, 0.5)
local DUST, TWINKLES = 20, 12
local RING = 164 -- round the weapon's sign
local STEEL = Color3.fromRGB(146, 138, 186) -- metal that is not awake
local METAL = Color3.fromRGB(255, 216, 146) -- and that is

-- by the number in a skill's id: its frame, how big that is, and the crystal and the picture in it
type Cut = { frame: string, size: number, glass: number, art: number }
local STEP: Cut = { frame = "FrameStep", size = 74, glass = 74, art = 35 }
local CUTS: { Cut } = { { frame = "FrameFirst", size = 94, glass = 89, art = 41 }, STEP, STEP, STEP, STEP, { frame = "FrameLast", size = 130, glass = 96, art = 46 } }

-- the pictures of links: how far each reaches, and the pulls of its curve; the same as in heavens.py
type Way = { wire: string, light: string, reach: Vector2, p: { Vector2 } }
local WAYS: { [string]: Way } = {
	side = { wire = "WireSide", light = "LightSide", reach = Vector2.new(280, 118), p = { Vector2.new(280, 118), Vector2.new(150, 122), Vector2.new(120, 0), Vector2.zero } },
	up = { wire = "WireUp", light = "LightUp", reach = Vector2.new(0, 118), p = { Vector2.new(0, 118), Vector2.new(0, 80), Vector2.new(0, 40), Vector2.zero } },
	split = { wire = "WireSplit", light = "LightSplit", reach = Vector2.new(68, 96), p = { Vector2.new(68, 96), Vector2.new(66, 62), Vector2.new(0, 74), Vector2.zero } },
	step = { wire = "WireStep", light = "LightStep", reach = Vector2.new(0, 96), p = { Vector2.new(0, 96), Vector2.new(0, 64), Vector2.new(0, 32), Vector2.zero } },
}
local EDGE = 16 -- clear points round every link
local FADE = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local OUT = TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

export type Gem = { set: (have: boolean, ready: boolean, shut: boolean, on: boolean, over: boolean) -> (), flash: () -> () }
export type Link = { set: (have: boolean, near: boolean, shut: boolean) -> (), grow: (on: boolean, seconds: number) -> () }
type Spark = { glow: ImageLabel, on: boolean, along: (number) -> Vector2, at: number, pace: number }
type Mote = { dot: ImageLabel, x: number, y: number, fall: number, life: number, at: number, sway: number, clear: number }
type Breath = { light: ImageLabel, size: number, ready: boolean, have: boolean, seed: number }

local function picture(name: string, at: UDim2, size: number, z: number, clear: number, color: Color3, parent: Instance): ImageLabel
	return Art.sprite(name, { AnchorPoint = MID, Position = at, Size = UDim2.fromOffset(size, size), ImageTransparency = clear, ImageColor3 = color, ZIndex = z }, parent)
end

local function shade(parent: Instance, size: UDim2, at: UDim2, anchor: Vector2, turn: number, dark: number)
	local f = Kit.make("Frame", { Name = "Shade", AnchorPoint = anchor, Position = at, Size = size, BackgroundColor3 = NIGHT, BorderSizePixel = 0, ZIndex = 5 }, parent)
	Kit.make("UIGradient", { Rotation = turn, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, dark), NumberSequenceKeypoint.new(0.45, dark + (1 - dark) * 0.35), NumberSequenceKeypoint.new(1, 1) }) }, f)
end

local Heavens = { BRANCH = BRANCH, GOLD = GOLD, METAL = METAL, STEEL = STEEL }

--- `page`: what the sky fills (with the bars above and below it). `web`: the frame the tree stands in.
--- `root`: where it grows from. `columns`: the middle of each branch. `tops`: where each branch's last
--- skill is. `seen` says whether the page can be seen right now.
function Heavens.new(page: Frame, web: Frame, root: Vector2, columns: { number }, tops: { Vector2 }, seen: () -> boolean)
	-- the sky, as wide as the screen; the page starts 104 under the top and ends 66 over the bottom
	local sky = Kit.box({ Name = "Sky", AnchorPoint = MID, Position = UDim2.new(0.5, 0, 0.5, -19), Size = UDim2.new(1, 0, 1, 190), ZIndex = -2, ClipsDescendants = true }, page)
	sky:SetAttribute("Still", true)
	local night = Kit.box({ Name = "Night", AnchorPoint = MID, Position = CENTER, Size = UDim2.new(1, 90, 1, 90), ZIndex = 1 }, sky)
	local function fit() -- the sky is twice as wide as high and fills any screen
		local wide = sky.AbsoluteSize.X > sky.AbsoluteSize.Y * 2
		night.SizeConstraint = if wide then Enum.SizeConstraint.RelativeXX else Enum.SizeConstraint.RelativeYY
		night.Size = if wide then UDim2.new(1, 90, 0.5, 45) else UDim2.new(2, 180, 1, 90)
	end
	sky:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	local gas: { ImageLabel } = {}
	for i = 1, 2 do
		gas[i] = Art.sprite("NightSky" .. i, { Position = UDim2.new((i - 1) * 0.5, if i == 2 then -1 else 0, 0, 0), Size = UDim2.new(0.5, 1, 1, 0) }, night)
	end
	local function starField(tile: number, clear: number, z: number): ImageLabel
		return Kit.make("ImageLabel", { Name = "Stars", AnchorPoint = MID, Position = CENTER, Size = UDim2.new(1, 180, 1, 180), BackgroundTransparency = 1, Image = Art.STARS, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(tile, tile), ImageTransparency = clear, ZIndex = z }, sky)
	end
	local far, near = starField(560, 0.5, 2), starField(900, 0.15, 3)
	local twinkles: { { star: ImageLabel, seed: number, size: number } } = {}
	local rng = Random.new(5)
	for i = 1, TWINKLES do
		local s = rng:NextInteger(18, 44)
		local tint = WHITE:Lerp(BRANCH[i % 3 + 1], 0.35)
		twinkles[i] = { star = picture("Flare", UDim2.fromScale(rng:NextNumber(0.02, 0.98), rng:NextNumber(0.04, 0.94)), s, 4, 1, tint, near), seed = rng:NextNumber(0, 6.28), size = s }
	end
	local meteor = Art.sprite("Meteor", { AnchorPoint = MID, Size = UDim2.fromOffset(300, 20), ImageTransparency = 1, ZIndex = 4 }, sky)
	shade(sky, UDim2.fromScale(0.45, 1), UDim2.fromScale(0, 0), Vector2.zero, 0, 0.35) -- under the words
	shade(sky, UDim2.new(1, 0, 0, 150), UDim2.fromScale(0, 0), Vector2.zero, 90, 0.3)
	shade(sky, UDim2.new(1, 0, 0, 120), UDim2.fromScale(0, 1), Vector2.new(0, 1), 270, 0.4)

	-- and what hangs with the tree
	local back = Kit.box({ Name = "Heavens", Size = UDim2.fromScale(1, 1), ZIndex = 0 }, web)
	local rays = Art.sprite("Rays", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(columns[2], -120), Size = UDim2.fromOffset(980, 660), ImageTransparency = 0.8, ImageColor3 = GOLD, ZIndex = 1 }, back)
	local middle = UDim2.fromOffset(root.X, root.Y)
	local map = picture("StarMap", middle, 1130, 1, 0.8, GOLD:Lerp(WHITE, 0.2), back)
	local planet = Art.sprite("Planet", { AnchorPoint = Vector2.new(0.5, 72 / 224), Position = UDim2.fromOffset(root.X, root.Y + 34), Size = UDim2.fromOffset(1760, 385), ImageTransparency = 0.12, ZIndex = 2 }, back)
	local foot = Kit.make("Frame", { Name = "PlanetFoot", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(root.X, root.Y + 34 + 261), Size = UDim2.fromOffset(1760, 420), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.12, BorderSizePixel = 0, ZIndex = 2 }, back) -- for tall screens
	Kit.make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.21, 0), NumberSequenceKeypoint.new(0.79, 0), NumberSequenceKeypoint.new(1, 1) }) }, foot)
	local hearts: { ImageLabel } = {}
	local halos: { { ring: ImageLabel, done: boolean } } = {}
	for i, x in columns do
		hearts[i] = picture("Bloom", UDim2.fromOffset(x, 230), 430, 1, 0.9, BRANCH[i], back)
		halos[i] = { ring = picture("Halo", UDim2.fromOffset(tops[i].X, tops[i].Y), 176, 2, 1, GOLD, back), done = false }
	end
	local coreLight = picture("Bloom", middle, 330, 3, 0.25, WHITE, back)
	local coreFlare = picture("Flare", middle, 290, 3, 0.15, WHITE, back)
	-- over the links: a dark disc that they run under, and the ring of the sign
	local front = Kit.box({ Name = "Front", Size = UDim2.fromScale(1, 1), ZIndex = 3 }, web)
	local disc = Kit.make("Frame", { Name = "Disc", AnchorPoint = MID, Position = middle, Size = UDim2.fromOffset(RING * 0.63, RING * 0.63), BackgroundColor3 = NIGHT, BorderSizePixel = 0, ZIndex = 1 }, front)
	Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
	local orb = picture("Bloom", middle, RING * 0.8, 2, 0.3, WHITE, front)
	local ring = picture("FrameSign", middle, RING, 3, 0, METAL, front)
	local cursor = picture("Halo", middle, 110, 5, 1, WHITE, back)

	local motes: { Mote } = {}
	local function light(m: Mote)
		m.x, m.y = math.random(-40, 900), math.random(-60, 400)
		m.fall, m.life, m.at = math.random(8, 24), math.random(60, 130) / 10, 0
		m.sway, m.clear = math.random() * 6.28, math.random(0, 45) / 100
		local s = math.random(6, 15)
		m.dot.Size = UDim2.fromOffset(s, s)
	end
	for i = 1, DUST do
		local m: Mote = { dot = picture("Bloom", middle, 8, 6, 1, GOLD:Lerp(WHITE, 0.3), back), x = 0, y = 0, fall = 0, life = 1, at = 0, sway = 0, clear = 0 }
		light(m)
		m.at = math.random() * m.life
		motes[i] = m
	end

	local sparks: { Spark } = {}
	local breaths: { Breath } = {}
	local clock, boost, nextMeteor = 0, 0, 2.5
	local lean, aim = Vector2.zero, Vector2.zero
	local running: RBXScriptConnection? = nil

	local function fall()
		nextMeteor = clock + math.random(40, 90) / 10
		local x, y, turn = math.random(35, 80) / 100, math.random(8, 35) / 100, math.random(155, 168)
		local way = Vector2.new(math.cos(math.rad(turn)), math.sin(math.rad(turn))) * 460
		meteor.Rotation, meteor.Position, meteor.ImageTransparency = turn, UDim2.fromScale(x, y), 0.15
		local run = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		Kit.tween(meteor, run, { Position = UDim2.new(x, way.X, y, way.Y) })
		Kit.tween(meteor, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { ImageTransparency = 1 })
	end

	local function step(dt: number)
		if not seen() then
			if running then
				running:Disconnect()
				running = nil
			end
			return
		end
		clock += dt
		boost *= math.exp(-dt * 1.9)

		local want = aim
		if UserInputService.MouseEnabled then
			local screen = sky.AbsoluteSize
			local mouse = UserInputService:GetMouseLocation()
			want += Vector2.new(math.clamp(mouse.X / math.max(screen.X, 1) - 0.5, -0.5, 0.5), math.clamp(mouse.Y / math.max(screen.Y, 1) - 0.5, -0.5, 0.5))
		end
		lean = lean:Lerp(want, 1 - math.exp(-dt * 2.6))
		local function shift(o: GuiObject, by: number)
			o.Position = UDim2.new(0.5, -lean.X * by, 0.5, -lean.Y * by)
		end
		shift(night, 30)
		shift(far, 46)
		shift(near, 86)
		near.ImageTransparency = 0.15 - 0.15 * math.min(boost, 1)
		for _, t in twinkles do
			local k = math.max(math.sin(clock * 0.9 + t.seed * 3), 0) ^ 3
			t.star.ImageTransparency = 1 - k * 0.95
			local s = t.size * (0.6 + 0.4 * k)
			t.star.Size = UDim2.fromOffset(s, s)
		end
		if clock > nextMeteor then
			fall()
		end

		rays.Rotation = 1.6 * math.sin(clock * 0.17)
		rays.ImageTransparency = math.clamp(0.8 + 0.045 * math.sin(clock * 0.5) - boost * 0.35, 0.3, 1)
		ring.Rotation = (ring.Rotation + dt * (3 + boost * 110)) % 360
		map.Rotation = (map.Rotation - dt * (0.9 + boost * 16)) % 360
		map.ImageTransparency = 0.8 - 0.3 * math.min(boost, 1)
		cursor.Rotation = (cursor.Rotation - dt * 18) % 360
		local glow = 330 + 14 * math.sin(clock * 1.3) + boost * 120
		coreLight.Size = UDim2.fromOffset(glow, glow)
		for i, h in halos do
			h.ring.Rotation = (h.ring.Rotation + dt * (if h.done then 14 else 3) * (if i == 2 then -1 else 1)) % 360
		end
		for _, b in breaths do
			if b.have or b.ready then
				local s = b.size * (if b.ready then 1 + 0.24 * math.sin(clock * 2.6) else 1 + 0.06 * math.sin(clock * 1.4 + b.seed))
				b.light.Size = UDim2.fromOffset(s, s)
			end
		end
		for _, m in motes do
			m.at += dt * (1 + boost * 1.5)
			if m.at > m.life then
				light(m)
			end
			m.dot.Position = UDim2.fromOffset(m.x + 20 * math.sin(m.at * 0.6 + m.sway), m.y + m.fall * m.at)
			m.dot.ImageTransparency = 1 - (1 - m.clear) * math.sin(m.at / m.life * math.pi) * (0.75 + 0.25 * math.sin(clock * 5 + m.sway * 7))
		end
		for _, s in sparks do
			if s.on then
				s.at = (s.at + dt * s.pace * (1 + boost * 2)) % 1.7 -- and a rest in between
				local k = math.min(s.at, 1)
				local p = s.along(k)
				s.glow.Position = UDim2.fromOffset(p.X, p.Y)
				s.glow.ImageTransparency = 1 - math.sin(k * math.pi)
			end
		end
	end

	local heavens = {}

	--- Everything gathers itself: another weapon, or the page opens.
	function heavens.open()
		if not running then
			running = RunService.RenderStepped:Connect(step)
		end
		boost = 0.6
		ring.Size, ring.ImageTransparency = UDim2.fromOffset(RING * 0.6, RING * 0.6), 1
		Kit.tween(ring, OUT, { Size = UDim2.fromOffset(RING, RING), ImageTransparency = 0 })
		coreFlare.Size = UDim2.fromOffset(60, 60)
		Kit.tween(coreFlare, OUT, { Size = UDim2.fromOffset(290, 290) })
	end

	--- Another weapon: its colour is in the sky and in the light it stands in.
	function heavens.colour(accent: Color3)
		local h, s = accent:ToHSV()
		local clean = Color3.fromHSV(h, math.min(s, 0.62), 1)
		for _, g in gas do
			g.ImageColor3 = WHITE:Lerp(clean, 0.2)
		end
		planet.ImageColor3 = clean:Lerp(Color3.fromRGB(150, 130, 220), 0.45)
		orb.ImageColor3 = clean
		coreLight.ImageColor3, coreFlare.ImageColor3 = clean, clean:Lerp(WHITE, 0.6)
		table.clear(sparks) -- what they ran on is gone
		table.clear(breaths)
	end

	--- How full a branch is: `owned` out of the four that one player can have; `done`: with the last.
	function heavens.branch(i: number, owned: number, done: boolean)
		halos[i].done = done
		Kit.tween(hearts[i], FADE, { ImageTransparency = 0.93 - 0.075 * math.clamp(owned, 0, 4) })
		Kit.tween(halos[i].ring, FADE, { ImageTransparency = if done then 0.15 else 1 })
	end

	--- The ring round the chosen skill. The sky leans towards it.
	function heavens.point(at: Vector2, n: number, color: Color3)
		local size = CUTS[n].glass
		aim = Vector2.new((at.X - columns[2]) / 860, (at.Y - 300) / 1100)
		cursor.Position, cursor.ImageColor3 = UDim2.fromOffset(at.X, at.Y), color:Lerp(WHITE, 0.6)
		cursor.Size, cursor.ImageTransparency = UDim2.fromOffset(size * 2.4, size * 2.4), 1
		Kit.tween(cursor, TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(size * 1.5, size * 1.5), ImageTransparency = 0.05 })
	end

	--- A link of wire from `a` up to `b`, with light in it once it is owned.
	function heavens.link(kind: string, a: Vector2, b: Vector2, color: Color3, parent: Instance): Link
		local way = WAYS[kind]
		local gap = Vector2.new(math.abs(a.X - b.X), a.Y - b.Y)
		local grow = Vector2.new(if way.reach.X == 0 then 1 else gap.X / way.reach.X, gap.Y / way.reach.Y)
		local flip = a.X < b.X
		local size = (way.reach + Vector2.one * EDGE * 2) * grow
		local function lay(name: string, z: number, clear: number): (ImageLabel, UIGradient)
			local o = Art.sprite(name, { AnchorPoint = MID, Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2), Size = UDim2.fromOffset(size.X, size.Y), ImageTransparency = clear, ZIndex = z }, parent)
			if flip then
				Art.mirror(o)
			end
			-- it is drawn from its foot upwards
			local tip = Kit.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 0) }) }, o)
			return o, tip
		end
		local wire, wireTip = lay(way.wire, 1, 0)
		local shine, shineTip = lay(way.light, 2, 1)
		local dot = picture("Bloom", UDim2.fromOffset(a.X, a.Y), 30, 3, 1, color:Lerp(WHITE, 0.6), parent)
		local spark: Spark = {
			glow = dot,
			on = false,
			at = math.random() * 1.7,
			pace = 70 / math.max((b - a).Magnitude, 40),
			along = function(t)
				local u = 1 - t
				local p = way.p[1] * (u * u * u) + way.p[2] * (3 * t * u * u) + way.p[3] * (3 * t * t * u) + way.p[4] * (t * t * t)
				return b + Vector2.new(if flip then -p.X else p.X, p.Y) * grow
			end,
		}
		table.insert(sparks, spark)
		return {
			set = function(have, near, shut)
				if spark.on and not have then
					dot.ImageTransparency = 1
				end
				spark.on = have
				Kit.tween(wire, FADE, { ImageColor3 = if have then METAL elseif near then STEEL:Lerp(METAL, 0.5) else STEEL, ImageTransparency = if shut then 0.7 elseif have or near then 0 else 0.25 })
				Kit.tween(shine, FADE, { ImageColor3 = color:Lerp(WHITE, if have then 0.35 else 0), ImageTransparency = if have then 0 elseif near then 0.72 else 1 })
			end,
			grow = function(on, seconds)
				for _, tip in { wireTip, shineTip } do
					local goal = Vector2.new(0, if on then -0.52 else 0.6)
					if seconds == 0 then
						tip.Offset = goal
					else
						Kit.tween(tip, TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Offset = goal })
					end
				end
			end,
		}
	end

	--- The crystal of a skill in the middle of `parent`. `n`: the number in its id. `art`: the picture in it.
	function heavens.gem(n: number, color: Color3, art: string, parent: Instance): Gem
		local cut = CUTS[n]
		local size = cut.glass
		local paint = Art.paint(art)
		local glow = picture("Bloom", CENTER, size * 2, -1, 1, color, parent)
		local glass = picture("GemDark", CENTER, size, 1, 0, color, parent)
		local awake = picture("GemAwake", CENTER, size, 2, 1, color:Lerp(WHITE, 0.12), parent)
		local bed = picture("Bloom", CENTER, size * 0.86, 3, 1, NIGHT, parent)
		local pic = picture(art, CENTER, cut.art, 4, 0, paint, parent)
		local frame = picture(cut.frame, CENTER, cut.size, 5, 0, STEEL, parent)
		local breath: Breath = { light = glow, size = size * 2, ready = false, have = false, seed = math.random() * 6 }
		table.insert(breaths, breath)
		glow.Destroying:Once(function()
			local i = table.find(breaths, breath)
			if i then
				table.remove(breaths, i)
			end
		end)
		return {
			set = function(have, ready, shut, on, over)
				breath.have, breath.ready, breath.size = have, ready, size * (if have then 2.5 else 1.9)
				if not (have or ready) then
					glow.Size = UDim2.fromOffset(size * 1.9, size * 1.9)
				end
				local lit = over or on
				Kit.tween(glow, FADE, { ImageTransparency = if have then 0.1 elseif ready then 0.35 elseif lit then 0.55 else 1 })
				Kit.tween(awake, FADE, { ImageTransparency = if have then 0 elseif ready and lit then 0.55 else 1 })
				Kit.tween(bed, FADE, { ImageTransparency = if have then 0.2 else 1 })
				Kit.tween(glass, FADE, { ImageColor3 = if shut then C.Mute elseif ready or lit then color:Lerp(WHITE, 0.25) else color:Lerp(STEEL, 0.25), ImageTransparency = if shut then 0.35 else 0 })
				Kit.tween(pic, FADE, { ImageColor3 = if have or ready or lit then paint else paint:Lerp(NIGHT, 0.35), ImageTransparency = if have then 0 elseif shut and not lit then 0.72 elseif ready or lit then 0.05 else 0.3 })
				Kit.tween(frame, FADE, { ImageColor3 = if have then METAL elseif shut then STEEL:Lerp(NIGHT, 0.35) elseif ready then STEEL:Lerp(METAL, if lit then 1 else 0.65) else STEEL:Lerp(METAL, if lit then 0.5 else 0), ImageTransparency = if shut and not lit then 0.35 else 0 })
			end,
			flash = function()
				local star = picture("Flare", CENTER, size, 6, 0, WHITE, parent)
				Kit.tween(star, OUT, { Size = UDim2.fromOffset(size * 5, size * 5), Rotation = 30 })
				Kit.tween(star, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { ImageTransparency = 1 }).Completed:Once(function()
					star:Destroy()
				end)
			end,
		}
	end

	--- A framed card of dark glass, `w` by `h`. Put what is on it in the same parent, above its ZIndex.
	function heavens.card(w: number, h: number, props: { [string]: any }, parent: Instance): Frame
		props.Name, props.Size = "Card", UDim2.fromOffset(w, h)
		local card = Kit.box(props, parent)
		local glass = Kit.make("Frame", { Name = "Glass", Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(w - 12, h - 12), BackgroundColor3 = WHITE, BackgroundTransparency = 0.2, BorderSizePixel = 0, ZIndex = 1 }, card)
		Kit.make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 22, 66)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(11, 8, 30)), ColorSequenceKeypoint.new(1, Color3.fromRGB(17, 12, 42)) }) }, glass)
		local K = 92
		for i = 0, 3 do
			local right, low = i % 2 == 1, i > 1
			local o = Art.sprite("CardCorner", { Position = UDim2.fromOffset(if right then w - K else 0, if low then h - K else 0), Size = UDim2.fromOffset(K, K), ImageColor3 = METAL, ZIndex = 4 }, card)
			if right then
				Art.mirror(o)
			end
			if low then
				o.ImageRectOffset += Vector2.new(0, o.ImageRectSize.Y)
				o.ImageRectSize *= Vector2.new(1, -1)
			end
		end
		local at, inner = 16 / 256 * K, 25 / 256 * K
		local function rail(x: number, y: number, rw: number, rh: number, clear: number)
			Kit.make("Frame", { Name = "Rail", AnchorPoint = MID, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(rw, rh), BackgroundColor3 = METAL:Lerp(NIGHT, 0.35), BackgroundTransparency = clear, BorderSizePixel = 0, ZIndex = 3 }, card)
		end
		for _, side in { at, h - at } do
			rail(w / 2, side, w - K * 0.84, 1.6, 0)
		end
		for _, side in { at, w - at } do
			rail(side, h / 2, 1.6, h - K * 0.84, 0)
		end
		for _, side in { inner, h - inner } do
			rail(w / 2, side, w - K * 0.84, 1, 0.6)
		end
		for _, side in { inner, w - inner } do
			rail(side, h / 2, 1, h - K * 0.84, 0.6)
		end
		return card
	end

	--- A line of metal with a stone in its middle, between two parts of a card.
	function heavens.rule(y: number, w: number, x: number, parent: Instance)
		Art.sprite("CardLine", { AnchorPoint = MID, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, w / 8), ImageColor3 = METAL, ZIndex = 4 }, parent)
	end

	--- A skill was taken: light pours down, rings fly off it and dust is thrown out.
	function heavens.surge(at: Vector2, last: boolean, color: Color3)
		boost = if last then 1.6 else 1
		local here = UDim2.fromOffset(at.X, at.Y)
		local function gone(o: ImageLabel, seconds: number, goal: { [string]: any })
			Kit.tween(o, TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), goal)
			Kit.tween(o, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { ImageTransparency = 1 }).Completed:Once(function()
				o:Destroy()
			end)
		end
		local wide = if last then 620 else 360
		gone(picture("Bloom", here, 80, 7, 0.1, color:Lerp(WHITE, 0.35), back), 0.9, { Size = UDim2.fromOffset(wide, wide) })
		for i = 1, if last then 3 else 2 do
			task.delay((i - 1) * 0.12, function()
				local w = wide * 0.85 - i * 50
				gone(picture("Halo", here, 50, 7, 0, if i == 1 then GOLD else color:Lerp(WHITE, 0.4), back), 1, { Size = UDim2.fromOffset(w, w), Rotation = 60 })
			end)
		end
		for i = 1, if last then 18 else 10 do
			local way = i / (if last then 18 else 10) * 6.28 + math.random() * 0.5
			local long = math.random(50, if last then 220 else 130)
			gone(picture("Flare", here, math.random(16, 34), 7, 0, color:Lerp(WHITE, 0.5), back), math.random(7, 12) / 10, { Position = here + UDim2.fromOffset(math.cos(way) * long, math.sin(way) * long) })
		end
		fall()
	end

	return heavens
end

return Heavens
