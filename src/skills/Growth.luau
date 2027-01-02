--!strict
--[[
	A skill tree that is alive. The links are curves of light (Path2D) that sway and are wound out of two
	strands once they are owned, the skills are cut crystals in plain metal frames that the light moves over,
	and the night is a few stars that turn round the middle. Every skill is a body on a
	spring, so everything that happens (opening, a heartbeat, an unlock) moves through the whole tree.

	The tree grows out of its middle, each skill out of the one before it, and goes back the same way.
	All places are in points from the middle, y down. One loop moves everything; it runs only while the
	screen is up.
]]
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Theme = require(Ui:WaitForChild("Theme"))
local Realm = require(script.Parent:WaitForChild("Realm"))
local Light = require(script.Parent:WaitForChild("Light"))

local C = Theme.Color
local WHITE = Color3.new(1, 1, 1)
local NIGHT = Color3.fromRGB(5, 7, 17)
local PALE = Color3.fromRGB(214, 230, 255) -- the light of the tree
local BRANCH = { Color3.fromRGB(255, 104, 176), Color3.fromRGB(255, 196, 84), Color3.fromRGB(88, 190, 255) }
local DIM = Color3.fromRGB(92, 92, 124) -- a line without light in it
local MID = Vector2.new(0.5, 0.5)
local CENTER = UDim2.fromScale(0.5, 0.5)
local TAU = math.pi * 2
local STARS = 130
local CORE = 58 -- from the middle to the wreath of the heart
local SIGN = 56
local BOW = 15 -- how far a link bends

export type Skill = { id: string, n: number, branch: number, name: string, art: string, at: Vector2, after: { string } }
export type Look = { have: boolean, ready: boolean, shut: boolean, on: boolean, over: boolean }

-- by the number in a skill's id: what can be pressed, its frame and how big that is, the crystal and the
-- picture in it, how far from its middle a link ends, the ring round it, and how far under it the name is
export type Cut = { wide: number, frame: string, size: number, glass: number, art: number, rad: number, ring: number, name: number }
local STEP: Cut = { wide = 54, frame = "FrameStep", size = 78, glass = 76, art = 36, rad = 25, ring = 84, name = 9 }
local CUTS: { Cut } = {
	{ wide = 62, frame = "FrameStep", size = 93, glass = 90, art = 43, rad = 30, ring = 98, name = 12 },
	STEP, STEP, STEP, STEP,
	{ wide = 76, frame = "FrameFirst", size = 124, glass = 111, art = 52, rad = 38, ring = 122, name = 22 },
}
local STEEL = Color3.fromRGB(140, 161, 216) -- a strand that is not awake
local METAL = Color3.fromRGB(228, 238, 255) -- and one that is
local FADE = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
local OUT = TweenInfo.new(0.8, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

type Node = {
	skill: Skill, press: TextButton, scale: UIScale, color: Color3, cut: Cut, paint: Color3,
	p: Vector2, v: Vector2, g: number, gv: number, s: number, sv: number, -- place, growth and size, and their speeds
	up: boolean, from: number, look: Look,
	halo: ImageLabel, glass: ImageLabel, fire: ImageLabel, frame: ImageLabel, shine: UIGradient, orbit: Frame, orbitEdge: UIStroke, arc: UIGradient,
	pic: ImageLabel, name: TextLabel,
}
type Link = {
	a: Node?, b: Node, bow: number, seed: number, lit: number, want: number, hot: number,
	line: Path2D, glow: Path2D, one: Path2D, two: Path2D, comet: Path2D, head: ImageLabel,
}

local point = Path2DControlPoint.new
local function offset(v: Vector2): UDim2
	return UDim2.fromOffset(v.X, v.Y)
end

local function clearly(k: number): NumberSequence
	return NumberSequence.new(k)
end

--- A ring: a round frame with only an edge. Returns it, its edge and the gradient on the edge.
local function ring(size: number, thick: number, color: Color3, props: { [string]: any }, parent: Instance): (Frame, UIStroke, UIGradient)
	props.AnchorPoint = MID
	props.Position = props.Position or CENTER
	props.Size = UDim2.fromOffset(size, size)
	local f = Kit.box(props, parent)
	Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
	local edge = Kit.make("UIStroke", { Color = color, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
	return f, edge, Kit.make("UIGradient", {}, edge)
end

-- where the light is on an edge: one end of it, or both
local ONE = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.35, 0.55), NumberSequenceKeypoint.new(1, 1) })
local BOTH = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.24, 0.1), NumberSequenceKeypoint.new(0.34, 1), NumberSequenceKeypoint.new(0.66, 1), NumberSequenceKeypoint.new(0.76, 0.1), NumberSequenceKeypoint.new(1, 0) })
local SOFT = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.62) })

local Growth = { BRANCH = BRANCH, PALE = PALE, NIGHT = NIGHT, METAL = METAL, STEEL = STEEL }

--- Light in a frame: a brighter band over a picture of it. Turn it, and the light moves.
function Growth.shine(metal: ImageLabel): UIGradient
	return Kit.make("UIGradient", { Rotation = 30, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(226, 231, 244)), ColorSequenceKeypoint.new(0.38, Color3.fromRGB(230, 235, 246)), ColorSequenceKeypoint.new(0.5, WHITE), ColorSequenceKeypoint.new(0.62, Color3.fromRGB(230, 235, 246)), ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 221, 240)) }) }, metal)
end

export type Stone = { halo: ImageLabel, glass: ImageLabel, fire: ImageLabel, pic: ImageLabel, frame: ImageLabel, shine: UIGradient, paint: Color3, cut: Cut }
--- The crystal of a skill in the middle of `parent`, `k` times its size in the tree.
function Growth.stone(n: number, color: Color3, art: string, k: number, parent: Instance): Stone
	local cut = CUTS[n]
	local function put(name: string, size: number, z: number, tint: Color3, clear: number): ImageLabel
		return Art.sprite(name, { AnchorPoint = MID, Position = CENTER, Size = UDim2.fromOffset(size * k, size * k), ImageColor3 = tint, ImageTransparency = clear, ZIndex = z }, parent)
	end
	local paint = Art.paint(art)
	local halo = put("Bloom", cut.glass * 1.7, 0, color, 1)
	local glass = put("GemDark", cut.glass, 1, color, 0)
	local fire = put("GemAwake", cut.glass, 2, color:Lerp(WHITE, 0.05), 1)
	local pic = put(art, cut.art, 3, paint, 0)
	local frame = put(cut.frame, cut.size, 4, STEEL, 0)
	return { halo = halo, glass = glass, fire = fire, pic = pic, frame = frame, shine = Growth.shine(frame), paint = paint, cut = cut }
end

--- A plate of dark glass with strands grown round it, filling `parent`.
function Growth.plate(parent: Instance, z: number): (ImageLabel, ImageLabel)
	local function layer(art: string, k: number): ImageLabel
		return Art.sprite(art, { AnchorPoint = MID, Position = CENTER, Size = UDim2.new(1.1, 8, 1.16, 10), ZIndex = z + k }, parent)
	end
	return layer("ButtonFill", 0), layer("ButtonFrame", 1)
end

--- How it looks: owned, ready to be taken, on a closed path, or under the pointer.
function Growth.cut(s: any, color: Color3, have: boolean, ready: boolean, shut: boolean, lit: boolean, info: TweenInfo)
	Kit.tween(s.halo, info, { ImageTransparency = if have then 0.66 elseif ready then 0.74 elseif lit then 0.84 else 1 })
	Kit.tween(s.glass, info, { ImageColor3 = if shut then C.Mute elseif ready or lit then color:Lerp(WHITE, 0.12) else color:Lerp(STEEL, 0.4), ImageTransparency = if shut and not lit then 0.45 else 0 })
	Kit.tween(s.fire, info, { ImageTransparency = if have then 0.16 elseif ready and lit then 0.7 else 1 })
	Kit.tween(s.pic, info, { ImageColor3 = if have or ready or lit then s.paint else s.paint:Lerp(NIGHT, 0.4), ImageTransparency = if have then 0 elseif shut and not lit then 0.72 elseif ready or lit then 0.05 else 0.3 })
	Kit.tween(s.frame, info, { ImageColor3 = if have then METAL:Lerp(color, 0.16) elseif shut then STEEL:Lerp(NIGHT, 0.35) elseif ready then STEEL:Lerp(METAL, if lit then 0.9 else 0.5) else STEEL:Lerp(WHITE, if lit then 0.3 else 0), ImageTransparency = if shut and not lit then 0.4 else 0 })
end

--- `back`: the full screen behind everything. `stage`: what the tree stands in, in the middle. `press(id)`
--- is called for a pressed skill, `over(id, on)` when the pointer comes and goes.
function Growth.new(back: Frame, stage: Frame, press: (string) -> (), over: (string, boolean) -> ())
	-- the night: a disc that opens from the middle until it is the whole screen, with light on its edge
	local night = Kit.make("Frame", { Name = "Night", AnchorPoint = MID, Position = CENTER, Size = UDim2.new(), BackgroundColor3 = WHITE, ZIndex = 1 }, back)
	Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, night)
	-- dark above, and a light behind the edge of the sand
	Kit.make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, NIGHT), ColorSequenceKeypoint.new(0.38, Color3.fromRGB(6, 9, 23)), ColorSequenceKeypoint.new(0.53, Color3.fromRGB(13, 21, 48)), ColorSequenceKeypoint.new(0.62, Color3.fromRGB(52, 78, 134)), ColorSequenceKeypoint.new(1, Color3.fromRGB(52, 78, 134)) }) }, night)
	local rim = Kit.make("UIStroke", { Color = WHITE, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, night)
	local dawn = Art.sprite("Bloom", { Name = "Dawn", AnchorPoint = MID, Position = CENTER, Size = UDim2.fromOffset(1500, 1500), ImageTransparency = 1, ZIndex = 2 }, back)
	local field = Kit.box({ Name = "Stars", AnchorPoint = MID, Position = CENTER, ZIndex = 3 }, back)
	type Star = { dot: Frame, a: number, r: number, deep: number, size: number, seed: number }
	local stars: { Star } = {}
	local rng = Random.new(11)
	for i = 1, STARS do
		local deep = rng:NextNumber(0.25, 1)
		local size = 0.9 + deep * deep * 1.9
		local dot = Kit.make("Frame", { AnchorPoint = MID, Size = UDim2.fromOffset(size, size), BackgroundColor3 = WHITE:Lerp(BRANCH[i % 3 + 1], 0.3) }, field)
		Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, dot)
		stars[i] = { dot = dot, a = rng:NextNumber(0, TAU), r = 90 + 900 * math.sqrt(rng:NextNumber()), deep = deep, size = size, seed = rng:NextNumber(0, TAU) }
	end

	local web = Kit.box({ Name = "Tree", AnchorPoint = MID, Position = CENTER }, stage)
	local webScale = Kit.make("UIScale", {}, web)
	local function layer(name: string, z: number): Frame
		return Kit.box({ Name = name, ZIndex = z }, web)
	end
	local under, wires, behind, leaves, heart, aloft = layer("Realm", 1), layer("Links", 2), layer("Glow", 3), layer("Skills", 4), layer("Core", 5), layer("Sparks", 6)
	local fx = Light.new(behind, aloft)

	-- the sand, and the great tree that the skills hang in
	local realm = Realm.new(back, under)

	-- the heart of the tree: a ball of dark glass in a wreath of strands. Fibres of light run into it from its
	-- edge, in two layers that turn against each other, and in the dark that they leave is the sign
	local coreGlow = Art.sprite("Bloom", { AnchorPoint = MID, Size = UDim2.fromOffset(300, 300), ImageTransparency = 0.5, ZIndex = 1 }, heart)
	local core = Kit.box({ Name = "Heart", AnchorPoint = MID, Size = UDim2.fromOffset(CORE * 2, CORE * 2), ZIndex = 2 }, heart)
	local coreScale = Kit.make("UIScale", { Scale = 0 }, core)
	local function part(name: string, size: number, z: number, clear: number): ImageLabel
		return Art.sprite(name, { AnchorPoint = MID, Position = CENTER, Size = UDim2.fromOffset(size, size), ImageTransparency = clear, ZIndex = z }, core)
	end
	local orb = part("HeartOrb", CORE * 2.1, 2, 0)
	local deepIris, iris = part("HeartIris", CORE * 2, 3, 0.55), part("HeartIris", CORE * 2.1, 4, 0.08)
	local dusk = part("Bloom", CORE * 2, 5, 0.25) -- behind the sign, so that it can be read
	dusk.ImageColor3 = NIGHT
	local sign = Art.sprite("SignMarrow", { Name = "Sign", AnchorPoint = MID, Position = CENTER, Size = UDim2.fromOffset(SIGN, SIGN), ZIndex = 7 }, core)
	local signGlow = part("Bloom", SIGN * 1.5, 6, 0.7)
	local gloss = part("HeartGloss", CORE * 2.1, 8, 0.15)
	local wreath = part("HeartWreath", CORE * 3.02, 9, 0)
	local wreathShine = Growth.shine(wreath)

	-- round the chosen skill
	local mark, _, markArc = ring(80, 1, WHITE, { Name = "Mark", Position = UDim2.new() }, aloft)
	markArc.Transparency = BOTH
	local markScale = Kit.make("UIScale", {}, mark)
	local swirl = Art.sprite("FxSwirl", { AnchorPoint = MID, Position = CENTER, Size = UDim2.fromScale(1.22, 1.22), ImageTransparency = 0.12 }, mark)
	local bolt = Kit.make("Path2D", { Color3 = WHITE, Thickness = 2.6, ZIndex = 3, Visible = false }, aloft)
	local fork = Kit.make("Path2D", { Color3 = WHITE, Thickness = 1.5, ZIndex = 3, Visible = false }, aloft)
	local boltGlow = Kit.make("Path2D", { Color3 = WHITE, Thickness = 12, ZIndex = 2, Visible = false }, aloft)
	Kit.make("UIGradient", { Transparency = clearly(0.72) }, boltGlow)
	local boltHead = Art.sprite("FxMote", { AnchorPoint = MID, Size = UDim2.fromOffset(70, 70), Visible = false, ZIndex = 5 }, aloft)

	local nodes: { [string]: Node } = {}
	local order: { Node } = {}
	local links: { Link } = {}
	local clock, up, warp, size, punch, punchV = 0, false, 0, 1, 0, 0
	local lean, aim, drift, spin, spinV = Vector2.zero, Vector2.zero, Vector2.zero, 0, 0
	local beat, nextBeat = -1, 1.6 -- how far the heartbeat has come, and when the next one starts
	local markP, markV, markS, chosen = Vector2.zero, Vector2.zero, 80, nil :: Node?
	local coreG, coreV, turnS = 0, 0, 1
	local strike: { chain: { Link }, at: number, jag: number, past: number, done: () -> () }? = nil
	local nextMote, accent, pale = 0, WHITE, WHITE -- the colour of the weapon, and of the tree with a little of it
	local running: RBXScriptConnection? = nil
	local screen, zoom = Vector2.new(1280, 720), 1
	local leant = 0 -- where the pointer was a moment ago
	local middle = Vector2.zero -- where the tree stands on the screen, from its middle

	-- the part of a link that can be seen: from edge to edge of what it joins. Its two ends and the pulls there
	type Curve = { a: Vector2, c: Vector2, d: Vector2, b: Vector2 }
	local function along(q: Curve, t: number): Vector2
		local u = 1 - t
		return q.a * (u * u * u) + q.c * (3 * t * u * u) + q.d * (3 * t * t * u) + q.b * (t * t * t)
	end
	local function speed(q: Curve, t: number): Vector2
		local u = 1 - t
		return (q.c - q.a) * (3 * u * u) + (q.d - q.c) * (6 * u * t) + (q.b - q.d) * (3 * t * t)
	end
	-- a Path2D does not listen to UIScale, so its points and its width are scaled here
	local real = 1
	local widths: { [Path2D]: number } = { [bolt] = 2.6, [fork] = 1.5, [boltGlow] = 12 }
	local function piece(path: Path2D, q: Curve, from: number, to: number)
		if to - from < 0.01 then
			path.Visible = false
			return
		end
		local k = (to - from) / 3 * real
		path:SetControlPoints({ point(offset(along(q, from) * real), UDim2.new(), offset(speed(q, from) * k)), point(offset(along(q, to) * real), offset(speed(q, to) * -k), UDim2.new()) })
		path.Visible = true
	end
	--- One strand of a wound link.
	local function strand(path: Path2D, q: Curve, from: number, to: number, long: number, phase: number)
		if to - from < 0.03 then
			path.Visible = false
			return
		end
		local n = math.clamp(math.ceil(long * (to - from) / 7), 3, 18)
		local pts: { Vector2 } = table.create(n + 1)
		for i = 0, n do
			local t = from + (to - from) * i / n
			local d = speed(q, t).Unit
			pts[i + 1] = along(q, t) + Vector2.new(-d.Y, d.X) * (math.sin(t * long * 0.085 + phase) * 2.9 * math.sin(math.clamp((t - from) / math.max(1 - from * 2, 0.1), 0, 1) * math.pi) ^ 0.6)
			pts[i + 1] *= real
		end
		local out: { Path2DControlPoint } = table.create(n + 1)
		for i, p in pts do
			local pull = ((pts[i + 1] or p) - (pts[i - 1] or p)) / 6
			out[i] = point(offset(p), offset(-pull), offset(pull))
		end
		path:SetControlPoints(out)
		path.Visible = true
	end

	--- Lightning along a link: every corner of it jumps to another place each time this is called.
	local function jag(path: Path2D, q: Curve, from: number, to: number, long: number, far: number)
		if to - from < 0.03 then
			path.Visible = false
			return
		end
		local n = math.clamp(math.ceil(long * (to - from) / 9), 3, 16)
		local out: { Path2DControlPoint } = table.create(n + 1)
		for i = 0, n do
			local t = from + (to - from) * i / n
			local d = speed(q, t).Unit
			local off = if i == 0 or i == n then 0 else (math.random() * 2 - 1) * far
			out[i + 1] = point(offset((along(q, t) + Vector2.new(-d.Y, d.X) * off) * real))
		end
		path:SetControlPoints(out)
		path.Visible = true
	end

	local function unstrike()
		strike = nil
		bolt.Visible, fork.Visible, boltGlow.Visible, boltHead.Visible = false, false, false, false
	end

	local function stepStars(dt: number)
		local goal = if up then 1 else 0
		local was = warp
		warp += (goal - warp) * (1 - math.exp(-dt * (if up then 2.3 else 9)))
		local rush = math.abs(warp - was) / math.max(dt, 0.001)
		for _, s in stars do
			s.a += dt * 0.006 * (0.4 + s.deep) * (1 + rush * 4)
			local r = s.r * (0.08 + 0.92 * warp)
			local x, y = math.cos(s.a), math.sin(s.a)
			s.dot.Position = UDim2.fromOffset(x * r * 1.15 - lean.X * 60 * s.deep, y * r * 0.72 - lean.Y * 60 * s.deep)
			local streak = math.min(rush * s.r * s.deep * 0.035, 50)
			s.dot.Size = UDim2.fromOffset(s.size + streak, s.size)
			s.dot.Rotation = if streak > 0.5 then math.deg(math.atan2(y * 0.72, x * 1.15)) else 0
			s.dot.BackgroundTransparency = 1 - math.clamp(warp * 1.4, 0, 1) * (0.25 + 0.6 * s.deep) * (0.7 + 0.3 * math.sin(clock * (0.5 + s.deep) + s.seed))
		end
	end

	local function stepNodes(dt: number, mouse: Vector2?)
		local cos, sin = math.cos(spin), math.sin(spin)
		local was = beat
		if beat >= 0 then
			beat += dt * 250
			if beat > 360 then
				beat = -1
			end
		end
		for _, n in order do
			local grown = if n.up and clock > n.from then 1 else 0
			local k, c = if n.up then 90 else 260, if n.up then 15 else 32
			n.gv += ((grown - n.g) * k - n.gv * c) * dt
			n.g += n.gv * dt
			-- it comes out of what it follows
			local from, count = Vector2.zero, 0
			for _, id in n.skill.after do
				from += nodes[id].p
				count += 1
			end
			if count > 0 then
				from /= count
			end
			local at = n.skill.at
			local home = Vector2.new(at.X * cos - at.Y * sin, at.X * sin + at.Y * cos)
			local goal = from:Lerp(home, math.max(n.g, 0))
			if mouse and up then -- and leans a little to the pointer
				local to = mouse - home
				goal += to * (0.07 * math.exp(-(to.Magnitude / 90) ^ 2))
			end
			local far = at.Magnitude
			if was >= 0 and was < far and beat >= far then
				n.v += home.Unit * 34
				n.sv += 0.5
			end
			n.v += ((goal - n.p) * 320 - n.v * 30) * dt
			n.p += n.v * dt
			local want = (if n.look.on then 1.12 elseif n.look.over then 1.08 else 1) * math.clamp(n.g, 0, 1)
			n.sv += ((want - n.s) * 300 - n.sv * 26) * dt
			n.s += n.sv * dt
			n.press.Position = offset(n.p)
			n.scale.Scale = math.max(n.s, 0)
			n.press.Visible = n.s > 0.03
			local fast = if n.look.over or n.look.on then 2.4 else 1
			n.shine.Rotation = (n.shine.Rotation + dt * 20 * fast + (lean.X - leant) * 70) % 360
			n.arc.Rotation = (n.arc.Rotation - dt * 34 * fast) % 360
			if n.look.ready then
				local b = 0.5 + 0.5 * math.sin(clock * 2.6 + far)
				n.orbit.Size = UDim2.fromOffset(n.cut.ring - 6 + 9 * b, n.cut.ring - 6 + 9 * b)
				n.orbitEdge.Transparency = 0.5 + 0.5 * b
			end
		end
	end

	local function curveOf(l: Link): (Curve, number, number, number)
		local a = if l.a then l.a.p else Vector2.zero
		local b = l.b.p
		local way = b - a
		local long = math.max(way.Magnitude, 0.01)
		local side = Vector2.new(way.Y, -way.X) / long * l.bow
		local bend = BOW * 1.33 * math.min(long / 110, 1) + 3.4 * math.sin(clock * 1.15 + l.seed)
		local ra = if l.a then l.a.cut.rad * l.a.s else (CORE - 4) * coreG
		local rb = l.b.cut.rad * l.b.s
		return { a = a, c = a + way * 0.32 + side * bend, d = a + way * 0.68 + side * bend, b = b }, math.clamp(ra / long * 0.96, 0, 1), math.clamp(1 - rb / long * 0.96, 0, 1), long
	end

	local function stepLinks(dt: number)
		for _, l in links do
			l.lit += (l.want - l.lit) * (1 - math.exp(-dt * 7))
			local q, t0, t1, long = curveOf(l)
			if l.b.g < 0.02 or t1 <= t0 then
				for _, p in { l.line, l.glow, l.one, l.two, l.comet } do
					p.Visible = false
				end
				l.head.Visible = false
				continue
			end
			piece(l.line, q, t0, t1)
			local to = t0 + (t1 - t0) * math.clamp(l.lit, 0, 1)
			if l.lit > 0.02 then
				piece(l.glow, q, t0, to)
				strand(l.one, q, t0, to, long, clock * -2.1 + l.seed)
				strand(l.two, q, t0, to, long, clock * -2.1 + l.seed + math.pi)
				local head = (clock * 62 / long + l.seed) % 2.2 -- and a rest in between
				piece(l.comet, q, math.clamp(head - 0.2, t0, to), math.clamp(head, t0, to))
				l.head.Visible = head > t0 and head < to
				l.head.Position = offset(along(q, math.min(head, 1)))
			else
				l.glow.Visible, l.one.Visible, l.two.Visible, l.comet.Visible, l.head.Visible = false, false, false, false, false
			end
		end
	end

	local function stepStrike(dt: number)
		local s = strike
		if not s then
			return
		end
		s.at += dt / 0.15
		local i = math.floor(s.at) + 1
		if i > s.past then -- it went through a skill
			s.past = i
			local was = s.chain[i - 1].b
			if s.chain[i] then
				was.sv += 2.4
				fx.glint(was.p, 90, was.color, 0.4, 0.15)
				fx.sparks(was.p, 5, was.color, 300, was.cut.rad)
			end
		end
		local l = s.chain[i]
		if not l then
			local done = s.done
			unstrike()
			done()
			return
		end
		local q, t0, t1, long = curveOf(l)
		local k = s.at % 1
		local head, tail = t0 + (t1 - t0) * math.min(k * 1.15, 1), t0 + (t1 - t0) * math.max(k * 1.4 - 0.6, 0)
		if clock > s.jag then
			s.jag = clock + 0.028
			jag(bolt, q, tail, head, long, 5)
			jag(fork, q, tail, head, long, 11)
			fx.sparks(along(q, head), 2, l.b.color, 260, 0, -speed(q, head))
		end
		piece(boltGlow, q, tail, head)
		boltHead.Visible, boltHead.Position = true, offset(along(q, head))
	end

	--- What is always in the air: embers from owned skills, and motes that the sign draws in.
	local function stepAir()
		if not up or clock < nextMote then
			return
		end
		nextMote = clock + 0.1 + math.random() * 0.1
		local a = math.random() * TAU
		local d = Vector2.new(math.cos(a), math.sin(a))
		if math.random() < 0.4 then -- sand that rises in the light of the trunk
			fx.mote(Vector2.new((math.random() - 0.5) * 190, 130 + 200 * math.random()), Vector2.new(d.X * 8, -34 - 30 * math.random()), Color3.fromRGB(190, 214, 255), 7 + 8 * math.random(), 2.4 + 1.6 * math.random())
			return
		end
		if math.random() < 0.45 and coreG > 0.8 then
			fx.mote(d * (CORE + 46 + 40 * math.random()), Vector2.new(-d.Y, d.X) * 46, accent:Lerp(PALE, math.random()), 11 + 7 * math.random(), 1.5, d * CORE * 0.9)
			return
		end
		local n = order[math.random(1, math.max(#order, 1))]
		if n and n.look.have and n.g > 0.9 then
			fx.mote(n.p + d * n.cut.rad * (0.8 + 0.3 * math.random()), d * 9, n.color:Lerp(WHITE, 0.25 * math.random()), 11 + 8 * math.random(), 1.6 + 1.4 * math.random())
		end
	end

	local function step(dt: number)
		dt = math.min(dt, 1 / 30)
		clock += dt
		local mouse: Vector2? = nil
		local want = Vector2.zero
		if UserInputService.MouseEnabled then
			local m = UserInputService:GetMouseLocation()
			local screen = back.AbsoluteSize
			want = Vector2.new(math.clamp(m.X / math.max(screen.X, 1) - 0.5, -0.5, 0.5), math.clamp(m.Y / math.max(screen.Y, 1) - 0.5, -0.5, 0.5))
			mouse = (m - GuiService:GetGuiInset() - web.AbsolutePosition) / (webScale.Scale * zoom)
		end
		leant = lean.X
		lean = lean:Lerp(want, 1 - math.exp(-dt * 3.2))
		drift = drift:Lerp(aim, 1 - math.exp(-dt * 4))
		punchV += (-punch * 210 - punchV * 17) * dt
		punch += punchV * dt
		local grow = if up then 1 else 0
		coreV += ((grow - coreG) * (if up then 110 else 240) - coreV * (if up then 15 else 30)) * dt
		coreG += coreV * dt
		spinV += (-spin * 34 - spinV * 9.5) * dt
		spin += spinV * dt
		web.Position = UDim2.new(0.5, middle.X - lean.X * 22 - drift.X, 0.5, middle.Y - lean.Y * 22 - drift.Y)
		webScale.Scale = size * (1 + punch)

		if up and clock > nextBeat then
			nextBeat, beat = clock + 4.2, CORE
			coreV += 1.6
			fx.ring(Vector2.zero, CORE * 2.2, 700, 2.1, pale, 0.84)
		end
		stepStars(dt)
		stepNodes(dt, mouse)
		local now = webScale.Scale * zoom
		if math.abs(now - real) > 0.004 then
			real = now
			for path, wide in widths do
				path.Thickness = wide * real
			end
		end
		realm.step(dt, clock, lean, Vector2.new(middle.X - lean.X * 22 - drift.X, middle.Y - lean.Y * 22 - drift.Y), webScale.Scale, real)
		stepLinks(dt)
		stepStrike(dt)
		stepAir()
		fx.step(dt)

		coreScale.Scale = math.max(coreG, 0)
		local quick = 1 + 26 * math.abs(1 - turnS) + 5 * math.abs(coreG - 1)
		iris.Rotation = (iris.Rotation + dt * 9 * quick) % 360
		deepIris.Rotation = (deepIris.Rotation - dt * 14 * quick) % 360
		wreath.Rotation = (wreath.Rotation - dt * 2.5) % 360
		wreathShine.Rotation = (wreathShine.Rotation + dt * 32) % 360
		local breath = 0.5 + 0.5 * math.sin(clock * 1.5)
		iris.ImageTransparency = 0.22 - 0.2 * breath
		deepIris.Size = UDim2.fromOffset(CORE * (1.94 + 0.12 * breath), CORE * (1.94 + 0.12 * breath)) -- it opens and closes, as an eye does
		signGlow.ImageTransparency = 0.78 - 0.16 * breath
		local look = UDim2.new(0.5, lean.X * 7, 0.5, lean.Y * 7) -- what is deep in the glass leans after the pointer
		deepIris.Position, dusk.Position = UDim2.new(0.5, lean.X * 4, 0.5, lean.Y * 4), look
		gloss.Position = UDim2.new(0.5, -lean.X * 3, 0.5, -lean.Y * 3)
		local glow = (290 + 24 * math.sin(clock * 1.5)) * math.clamp(coreG, 0, 1.3)
		coreGlow.Size = UDim2.fromOffset(glow, glow)
		sign.Size = UDim2.fromOffset(SIGN * math.abs(turnS), SIGN)
		turnS = math.min(turnS + dt * 5.5, 1)

		local on = chosen
		if on then
			markV += ((on.p - markP) * 210 - markV * 25) * dt
			markP += markV * dt
			markS += ((on.cut.ring * on.s + 10) - markS) * (1 - math.exp(-dt * 11))
			mark.Position, mark.Size = offset(markP), UDim2.fromOffset(markS, markS)
			markScale.Scale = math.clamp(on.g, 0, 1)
			swirl.Rotation = (swirl.Rotation + dt * (58 + markV.Magnitude * 0.9)) % 360
		end
	end

	local tree = { web = web }

	--- `at`: where the middle of the tree is, from the middle of the screen. `screen_`: how big that is in
	--- points, and `zoom_` how many pixels a point has.
	function tree.layout(at: Vector2, scale: number, screen_: Vector2, zoom_: number)
		middle, size, screen, zoom = at, scale, screen_, zoom_
		realm.layout(screen)
		if up then
			Kit.tween(night, TweenInfo.new(0.5, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut), { Size = UDim2.fromOffset(screen.Magnitude + 300, screen.Magnitude + 300) })
		end
	end

	local function grow(first: number)
		for _, n in order do
			n.up, n.from = true, clock + first + (if n.skill.n == 1 then 0 elseif n.skill.n == 6 then 0.44 elseif n.skill.n % 2 == 0 then 0.16 else 0.3)
		end
		spin, spinV = -1.1, 0
		nextBeat = clock + 1.9
	end

	--- The night opens from the middle and the tree grows in it.
	function tree.open()
		if not running then
			running = RunService.RenderStepped:Connect(step)
		end
		up, warp, beat = true, 0, -1
		realm.open()
		local all = screen.Magnitude + 300
		night.Size, rim.Transparency = UDim2.fromOffset(40, 40), 0
		Kit.tween(night, TweenInfo.new(0.62, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut), { Size = UDim2.fromOffset(all, all) })
		Kit.tween(dawn, TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { ImageTransparency = 0.78 })
		grow(0.12)
		fx.burst(Vector2.zero, 560, pale, 1.1, 0.55)
		fx.ring(Vector2.zero, 90, 1150, 1.6, pale, 0.55, 0.05)
		fx.embers(Vector2.zero, 26, pale, 420, CORE)
	end

	--- Everything goes back into the middle and the night closes over it. `done`: nothing is left of it.
	function tree.close(done: () -> ())
		up = false
		unstrike()
		realm.close()
		fx.gather(Vector2.zero, 24, accent, 300, 0.4)
		for _, n in order do
			n.up = false
		end
		spinV = 5
		Kit.tween(dawn, TweenInfo.new(0.3), { ImageTransparency = 1 })
		rim.Transparency = 0
		Kit.tween(night, TweenInfo.new(0.42, Enum.EasingStyle.Cubic, Enum.EasingDirection.InOut), { Size = UDim2.new() }).Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and not up then
				if running then
					running:Disconnect()
					running = nil
					fx.clear()
				end
				done()
			end
		end)
	end

	local turn = 0
	--- Another weapon: this tree goes back into the sign, the sign turns over, and the next one grows.
	function tree.swap(plant: () -> ())
		turn += 1
		local mine = turn
		for _, n in order do
			n.up = false
		end
		spinV = 4
		fx.gather(Vector2.zero, 18, accent, 230, 0.24)
		task.delay(0.2, function()
			if mine == turn then
				turnS = -1
				coreV += 2.2
				plant()
				if up then
					fx.burst(Vector2.zero, 430, pale, 0.9, 0.5)
					fx.ring(Vector2.zero, CORE * 2, 520, 1.1, pale, 0.4)
					fx.embers(Vector2.zero, 16, pale, 330, CORE)
					grow(0.06)
				end
			end
		end)
	end

	--- Puts up the skills of a weapon, all still inside the sign.
	function tree.plant(art: string, light: Color3, skills: { Skill }, names: { string })
		table.clear(nodes)
		table.clear(order)
		table.clear(links)
		wires:ClearAllChildren()
		table.clear(widths)
		widths[bolt], widths[fork], widths[boltGlow] = 2.6, 1.5, 12
		leaves:ClearAllChildren()
		chosen = nil
		unstrike()
		local h, s = light:ToHSV()
		local clean = Color3.fromHSV(h, math.min(s, 0.7), 1)
		Art.set(sign, art)
		accent, pale = clean, Color3.fromRGB(190, 214, 255):Lerp(clean, 0.15)
		sign.ImageColor3 = clean:Lerp(WHITE, 0.8)
		orb.ImageColor3, signGlow.ImageColor3 = clean, clean
		iris.ImageColor3, deepIris.ImageColor3 = clean:Lerp(WHITE, 0.55), clean:Lerp(PALE, 0.35)
		wreath.ImageColor3 = METAL:Lerp(clean, 0.08)
		dawn.ImageColor3, coreGlow.ImageColor3 = clean:Lerp(Color3.fromRGB(150, 185, 255), 0.75), clean:Lerp(Color3.fromRGB(170, 200, 255), 0.5)
		rim.Color = clean:Lerp(WHITE, 0.5)
		local seed = 0
		for i = 1, #art do
			seed = seed * 31 % 65521 + art:byte(i)
		end
		realm.swap(seed)
		for _, skill in skills do
			local cut, color, last = CUTS[skill.n], BRANCH[skill.branch], skill.n == 6
			local b = Kit.make("TextButton", { Name = skill.id, AnchorPoint = MID, Size = UDim2.fromOffset(cut.wide, cut.wide), BackgroundTransparency = 1, Text = "", ZIndex = 2, Visible = false }, leaves)
			local scale = Kit.make("UIScale", { Scale = 0 }, b)
			local face = Kit.face(b)
			local stone = Growth.stone(skill.n, color, skill.art, 1, face)
			local orbit, orbitEdge, arc = ring(cut.ring, 1.2, color:Lerp(WHITE, 0.4), { Name = "Orbit" }, face)
			orbitEdge.Transparency = 1
			arc.Transparency = ONE
			local above = skill.n == 1 and skill.at.Y < -60 -- under it is the sign
			local name = Kit.text(skill.name, { AnchorPoint = Vector2.new(0.5, if above then 1 else 0), Position = if above then UDim2.new(0.5, 0, 0, -cut.name - 1) else UDim2.new(0.5, 0, 1, cut.name), Size = UDim2.fromOffset(150, 18), TextSize = Theme.Text.Small, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeColor3 = NIGHT, TextStrokeTransparency = 0.1, ZIndex = 4 }, b)
			if last then
				Kit.letters(names[skill.branch], 19, { Name = "Branch", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, math.sign(math.round(skill.at.X)) * 14, 1, cut.name + 20), MaxWidth = 170, Color = color:Lerp(WHITE, 0.35), ZIndex = 4 }, b)
			end
			local n: Node = {
				skill = skill, press = b, scale = scale, color = color, cut = cut, paint = stone.paint,
				p = Vector2.zero, v = Vector2.zero, g = 0, gv = 0, s = 0, sv = 0, up = false, from = 0,
				look = { have = false, ready = false, shut = false, on = false, over = false },
				halo = stone.halo, glass = stone.glass, fire = stone.fire, frame = stone.frame, pic = stone.pic, shine = stone.shine, orbit = orbit, orbitEdge = orbitEdge, arc = arc, name = name,
			}
			nodes[skill.id] = n
			table.insert(order, n)
			Kit.button(b, function(on)
				if nodes[skill.id] == n then
					over(skill.id, on)
				end
			end, function()
				press(skill.id)
			end, { sound = "Node", quiet = true, works = function()
				return chosen ~= n
			end })
			for _, id in (if #skill.after == 0 then { "" } else skill.after) :: { string } do
				local a = nodes[id]
				-- both sides of a branch bow outwards, like a leaf
				local left = skill.n == 2 or skill.n == 3 or (skill.n == 6 and a and a.skill.n == 3)
				local function path(color_: Color3, thick: number, z: number, clear: number): Path2D
					local p = Kit.make("Path2D", { Color3 = color_, Thickness = thick * real, ZIndex = z, Visible = false }, wires)
					widths[p] = thick
					if clear > 0 then
						Kit.make("UIGradient", { Transparency = clearly(clear) }, p)
					end
					return p
				end
				table.insert(links, {
					a = a, b = n, bow = if left then 1 else -1, seed = #links * 0.77, lit = 0, want = 0, hot = 0,
					line = path(DIM, 1.6, 1, 0), glow = path(color, 9, 1, 0.88),
					one = path(color:Lerp(WHITE, 0.25), 2.2, 2, 0), two = path(color:Lerp(WHITE, 0.7), 1.5, 3, 0), comet = path(WHITE, 2.6, 4, 0),
					head = Art.sprite("FxMote", { AnchorPoint = MID, Size = UDim2.fromOffset(26, 26), ImageColor3 = color:Lerp(WHITE, 0.55), Visible = false, ZIndex = 5 }, wires),
				})
			end
		end
	end

	--- How a skill stands. Its links follow from it and from the skills before it.
	function tree.look(id: string, look: Look, instant: boolean?)
		local n = nodes[id]
		local was = n.look
		n.look = look
		local info = if instant then TweenInfo.new(0) else FADE
		local lit = look.on or look.over
		if look.have ~= was.have or instant then
			if look.have and not instant then -- it fills from the middle
				n.fire.Size = UDim2.new()
				Kit.tween(n.fire, OUT, { Size = UDim2.fromOffset(n.cut.glass, n.cut.glass) })
			end
			Kit.tween(n.orbit, info, { Size = UDim2.fromOffset(n.cut.ring, n.cut.ring) })
		end
		Growth.cut(n, n.color, look.have, look.ready, look.shut, lit, info)
		if not look.ready then
			Kit.tween(n.orbitEdge, info, { Transparency = if look.have then 0.78 elseif lit and not look.shut then 0.6 else 1 })
		end
		Kit.tween(n.name, info, { TextColor3 = if look.have or lit then C.Paper elseif look.ready then C.Bone else C.Mute:Lerp(C.Bone, 0.65), TextTransparency = if look.shut and not lit then 0.45 else 0 })
		for _, l in links do
			if l.b == n or l.a == n then
				local a, b = l.a, l.b
				local from = a == nil or a.look.have
				l.want = if from and b.look.have then 1 else 0
				Kit.tween(l.line, info, { Color3 = if b.look.shut then NIGHT:Lerp(DIM, 0.35) elseif from then DIM:Lerp(b.color, 0.75) else DIM:Lerp(NIGHT, 0.25) })
			end
		end
	end

	--- The chosen skill: the ring of light flies to it and the view leans its way.
	function tree.choose(id: string)
		local n = nodes[id]
		if chosen and chosen ~= n and up then
			fx.glint(n.p + Vector2.new(-0.36, -0.72) * n.cut.rad, 70, n.color, 0.5, 0.1)
			fx.embers(n.p, 6, n.color, 120, n.cut.rad)
		end
		chosen = n
		Kit.tween(swirl, FADE, { ImageColor3 = n.color:Lerp(WHITE, 0.45) })
		aim = nodes[id].skill.at * 0.07
	end

	--- A skill is taken: light runs to it from the middle along what is owned. `arrive` is when it gets there.
	function tree.strike(id: string, arrive: () -> ())
		local n = nodes[id]
		local chain: { Link } = {}
		local at: Node? = n
		while at do
			local before: Node? = nil
			for _, l in links do
				if l.b == at and (l.a == nil or l.a.look.have) then
					table.insert(chain, 1, l)
					before = l.a
					break
				end
			end
			at = before
		end
		bolt.Color3, fork.Color3, boltGlow.Color3 = n.color:Lerp(WHITE, 0.85), n.color:Lerp(WHITE, 0.4), n.color
		boltHead.ImageColor3 = n.color:Lerp(WHITE, 0.6)
		-- while the light is on its way, the crystal draws everything near it in
		local long = #chain * 0.15
		fx.gather(n.p, 18, n.color, 105, long)
		fx.glow("FxSwirl", n.p, n.cut.ring * 2.1, n.cut.ring * 0.7, long + 0.06, n.color, 0.1, 620)
		fx.glint(Vector2.zero, 190, accent, 0.5)
		coreV += 3
		strike = {
			chain = chain,
			at = 0,
			jag = 0,
			past = 1,
			done = function()
				local last = n.skill.n == 6
				local power = if last then 1.7 else 1
				arrive()
				realm.surge(power)
				n.sv += 5 * power
				punchV += 0.5 * power
				for _, other in order do -- the blow runs through the tree
					local way = other.p - n.p
					if other ~= n and way.Magnitude > 1 then
						other.v += way.Unit * (430 * power / (1 + way.Magnitude / 90))
					end
				end
				local big = n.cut.wide
				-- the crystal is white for a moment, then it is there
				local flash = Art.sprite("GemAwake", { AnchorPoint = MID, Position = CENTER, Size = UDim2.fromOffset(n.cut.glass, n.cut.glass), ImageColor3 = WHITE, ZIndex = 6 }, n.pic.Parent)
				Kit.tween(flash, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { ImageTransparency = 1 }).Completed:Once(function()
					flash:Destroy()
				end)
				fx.glow("Bloom", n.p, big * 2, big * 6 * power, 0.7, n.color, 0.35)
				fx.burst(n.p, big * (if last then 7.4 else 5.4), n.color, if last then 1.15 else 0.85, 0.45)
				fx.ring(n.p, big, big * (if last then 8.6 else 5.2), if last then 1.1 else 0.8, n.color:Lerp(WHITE, 0.3), 0.12)
				fx.glint(n.p, big * (if last then 5.4 else 3.6), n.color, 0.6)
				fx.sparks(n.p, if last then 34 else 20, n.color, 900 * power ^ 0.5, big * 0.5)
				fx.shards(n.p, if last then 11 else 6, n.color, 480 * power ^ 0.5, big * 0.45)
				fx.embers(n.p, if last then 30 else 16, n.color, 320 * power ^ 0.5, big * 0.5)
				if last then -- and once more, for the end of a branch
					fx.glow("Rays", n.p, 300, 520, 2.2, n.color, 0.5, 14)
					fx.ring(n.p, big, 980, 1.7, PALE, 0.35, 0.16)
					fx.burst(Vector2.zero, 380, pale, 0.9, 0.6)
				end
			end,
		}
	end

	function tree.button(id: string): GuiButton?
		local n = nodes[id]
		return if n then n.press else nil
	end

	return tree
end

return Growth
