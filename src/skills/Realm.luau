--!strict
--[[
	The place where the skill tree stands: an endless, silent plain of pale sand under a night full of stars,
	and on it one tree of light, so large that its crown is the sky. Its trunk is a bundle of strands that
	turn round each other, the crown divides again and again in every direction, and light runs along all of
	it to the middle, where the sign of the weapon is. The player stands at its foot, very small.

	Nothing here is a painted background. The tree is some two hundred curves (Path2D), each moved by the
	same slow wind, and the dunes are large discs with light on their edges. It grows out of the sand when
	the screen opens and goes back into it when the screen closes.
	Places are in points from the middle of the tree. A Path2D does not listen to UIScale: see `real`.
]]
local Players = game:GetService("Players")
local Ui = script.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))

local WHITE = Color3.new(1, 1, 1)
local LIGHT = Color3.fromRGB(198, 220, 255) -- the light of the tree
local FAR = Color3.fromRGB(44, 62, 108) -- the same, on the side that is turned away or far up
local MID = Vector2.new(0.5, 0.5)
local TAU = math.pi * 2
local STRANDS = 30 -- in the trunk
local LIMBS = 15 -- out of the middle; each divides twice
local RUNNERS = 12 -- lights on their way to the middle
local LEVELS = { 0, 0.05, 0.13, 0.26, 0.45, 0.7, 1 } -- where a strand of the trunk has its points, from the sand up
local point = Path2DControlPoint.new

type Limb = { path: Path2D, twin: Path2D?, apart: Vector2, glow: Path2D?, a: Vector2, c: Vector2, d: Vector2, b: Vector2, from: Limb?, deep: number, at: number, long: number, shade: number, leaf: ImageLabel?, seed: number }
type Strand = { path: Path2D, turn: number, thick: number, wide: number }

local Realm = {}

local function offset(v: Vector2): UDim2
	return UDim2.fromOffset(v.X, v.Y)
end

function Realm.new(back: Frame, under: Frame)
	local rng = Random.new(5)
	local real = 1
	local force, since = 0, 9 -- of the last light that went through the tree, and how long ago that was
	local grown, want = 0, 0 -- how far it has grown: up to 1 the trunk, up to 2 the crown
	local screen = Vector2.new(1280, 720)
	local odd, lit = false, 0

	-- far away
	local sky = Kit.box({ Name = "Realm", AnchorPoint = MID, Position = UDim2.fromScale(0.5, 0.5), ZIndex = 4 }, back)
	local haze = Art.sprite("Bloom", { Name = "Haze", AnchorPoint = MID, ImageColor3 = Color3.fromRGB(92, 132, 214), ImageTransparency = 1, ZIndex = 1 }, sky)
	type Dune = { disc: Frame, x: number, top: number, wide: number, lean: number }
	local dunes: { Dune } = {}
	-- a hill of sand: the top of a very large disc. `soft`: how far down the light on its edge goes
	local function dune(x: number, top: number, wide: number, lean: number, soft: number, crest: Color3, body: Color3, z: number)
		local disc = Kit.make("Frame", { Name = "Dune", AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = WHITE, BackgroundTransparency = 1, ZIndex = z }, sky)
		Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
		Kit.make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, crest), ColorSequenceKeypoint.new(soft * 0.25, crest:Lerp(body, 0.4)), ColorSequenceKeypoint.new(soft, body), ColorSequenceKeypoint.new(1, body) }) }, disc)
		table.insert(dunes, { disc = disc, x = x, top = top, wide = wide, lean = lean })
	end
	local function c(r: number, g: number, b: number): Color3
		return Color3.fromRGB(r, g, b)
	end
	-- x and width by the width of the screen, top by its height, all from the middle
	dune(0.05, 0.27, 9, 8, 0.006, c(92, 112, 158), c(34, 45, 78), 2)
	dune(-0.62, 0.285, 2.6, 14, 0.022, c(100, 119, 164), c(30, 39, 70), 3)
	dune(0.7, 0.3, 2.2, 20, 0.028, c(110, 128, 170), c(28, 36, 64), 4)
	dune(-0.3, 0.352, 4.2, 30, 0.016, c(112, 129, 170), c(25, 32, 56), 5)
	dune(0.42, 0.395, 3.4, 42, 0.02, c(122, 138, 174), c(21, 27, 48), 6)

	-- stars that stand still, and a pale cloud of more of them across the sky
	local deep = Kit.box({ Name = "Deep", ZIndex = 1 }, sky)
	local cloud: { ImageLabel } = {}
	for i = 1, 6 do
		cloud[i] = Art.sprite("Bloom", { Name = "Cloud", AnchorPoint = MID, Rotation = -24, ImageColor3 = c(96, 130, 220):Lerp(c(150, 130, 220), (i % 3) / 3), ImageTransparency = 1 }, deep)
	end
	local far: { { dot: Frame, x: number, y: number } } = {}
	for i = 1, 260 do
		local x, y = rng:NextNumber(-0.52, 0.52), rng:NextNumber(-0.52, 0.3)
		if i % 2 == 0 then -- most of them in the cloud
			y = math.clamp(-0.12 - x * 0.55 + (rng:NextNumber() + rng:NextNumber() - 1) * 0.3, -0.52, 0.28)
		end
		local big = rng:NextNumber() ^ 4
		local wide = 1 + 1.6 * big
		local dot = Kit.make("Frame", { AnchorPoint = MID, Size = UDim2.fromOffset(wide, wide), BackgroundColor3 = WHITE:Lerp(c(150, 185, 255), rng:NextNumber()), Visible = false, BackgroundTransparency = 0.62 - 0.55 * big }, deep)
		Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, dot)
		far[i] = { dot = dot, x = x, y = y }
	end
	local pool = Art.sprite("Bloom", { Name = "LightOnSand", AnchorPoint = MID, ImageColor3 = LIGHT, ImageTransparency = 1, ZIndex = 7 }, sky) -- under the tree
	local grains: { { dot: Frame, x: number, y: number, seed: number } } = {}
	for i = 1, 46 do
		local dot = Kit.make("Frame", { Name = "Grain", AnchorPoint = MID, Size = UDim2.fromOffset(1.6, 1.6), BackgroundColor3 = LIGHT, BackgroundTransparency = 1, ZIndex = 7 }, sky)
		grains[i] = { dot = dot, x = rng:NextNumber(-0.5, 0.5), y = rng:NextNumber(0.385, 0.5), seed = rng:NextNumber(0, TAU) }
	end

	-- the player, from behind, looking up
	local figure = Kit.make("ViewportFrame", { Name = "Figure", AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, ImageTransparency = 1, Ambient = c(26, 34, 62), LightColor = c(170, 200, 255), LightDirection = Vector3.new(0, -1, 0.35), ZIndex = 8 }, sky)
	local shade = Art.sprite("Bloom", { Name = "Shade", AnchorPoint = MID, ImageColor3 = Color3.new(0, 0, 0), ImageTransparency = 1, ZIndex = 7 }, sky)
	local function stand()
		figure:ClearAllChildren()
		local character = Players.LocalPlayer.Character
		if not character then
			return
		end
		local was = character.Archivable
		character.Archivable = true
		local copy = character:Clone()
		character.Archivable = was
		if not copy then
			return
		end
		for _, d in copy:GetDescendants() do
			if d:IsA("LuaSourceContainer") or d:IsA("ParticleEmitter") or d:IsA("Sound") or d:IsA("BillboardGui") or d:IsA("Highlight") or d:IsA("Light") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		copy:PivotTo(CFrame.new())
		local world = Instance.new("WorldModel")
		world.Parent = figure
		copy.Parent = world
		local camera = Instance.new("Camera")
		camera.FieldOfView = 20
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.2, 21), Vector3.new(0, 0.1, 0))
		camera.Parent = figure
		figure.CurrentCamera = camera
	end

	-- the tree
	local crown = Kit.box({ Name = "Crown", ZIndex = 1 }, under)
	local shaft = Art.sprite("Bloom", { Name = "Shaft", AnchorPoint = Vector2.new(0.5, 0), ImageColor3 = c(140, 180, 255), ImageTransparency = 1, ZIndex = 1 }, under)
	local trunk = Kit.box({ Name = "Trunk", ZIndex = 2 }, under)
	local function curve(parent: Instance, thick: number, color: Color3, z: number, clear: (number | NumberSequence)?): Path2D
		local p = Kit.make("Path2D", { Color3 = color, Thickness = thick, ZIndex = z, Visible = false }, parent)
		if clear then
			Kit.make("UIGradient", { Rotation = 90, Transparency = if type(clear) == "number" then NumberSequence.new(clear) else clear }, p)
		end
		return p
	end
	local strands: { Strand } = {}
	-- the roots go into the sand
	local rooted = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(0.9, 0.5), NumberSequenceKeypoint.new(1, 1) })
	for i = 1, STRANDS do
		strands[i] = { path = curve(trunk, 1, LIGHT, 2, rooted), turn = (i + rng:NextNumber(-0.3, 0.3)) / STRANDS * TAU, thick = rng:NextNumber(0.9, 2.6), wide = rng:NextNumber(0.45, 1.1) }
	end

	local limbs: { Limb } = {}
	local function limb(i: number, from: Limb?, a: Vector2, way: Vector2, far: number, deep: number, at: number): Limb
		local pull = if from then (from.b - from.d).Unit else way -- it goes on from where the one before it went
		local l = limbs[i]
		if not l then
			local clear = if deep == 1 then 0.3 elseif deep == 2 then 0.5 else 0.66
			l = { path = curve(crown, 1, LIGHT, 2, clear), twin = if deep < 3 then curve(crown, 1, LIGHT, 2, clear + 0.12) else nil, glow = if deep == 1 then curve(crown, 1, c(120, 164, 255), 1, 0.95) else nil } :: any
			if deep == 3 then
				l.leaf = Art.sprite("FxMote", { AnchorPoint = MID, ImageColor3 = LIGHT, Visible = false, ZIndex = 3 }, crown)
			end
			limbs[i] = l
		end
		-- it leaves in its direction and is then drawn up, as if it grew to the stars
		local side = Vector2.new(-way.Y, way.X)
		local b = a + way * far + side * far * rng:NextNumber(-0.22, 0.22) + Vector2.new(0, -far * 0.16)
		l.from, l.a, l.b, l.deep, l.at, l.long = from, a, b, deep, at, 0.34
		l.apart = side * rng:NextNumber(0.07, 0.13) * far * (if rng:NextNumber() < 0.5 then -1 else 1)
		l.c = a + pull * far * 0.4
		l.d = b - (way + Vector2.new(0, -0.35) + side * rng:NextNumber(-0.5, 0.5)).Unit * far * 0.3
		l.shade, l.seed = math.clamp(rng:NextNumber(0, 0.45) + (math.abs(b.X) - 260) / 260, 0, 0.9), rng:NextNumber(0, TAU)
		return l
	end
	--- Another crown, as every weapon has its own.
	local function branch(seed: number)
		rng = Random.new(seed)
		local i = 0
		local function turned(v: Vector2, by: number): Vector2
			return Vector2.new(v.X * math.cos(by) - v.Y * math.sin(by), v.X * math.sin(by) + v.Y * math.cos(by))
		end
		for k = 1, LIMBS do
			-- all round, but for the gap below where the trunk is
			local a = math.pi * 0.5 + 0.5 + (k - 0.5 + rng:NextNumber(-0.28, 0.28)) / LIMBS * (TAU - 1)
			local way = Vector2.new(math.cos(a), math.sin(a))
			i += 1
			local one = limb(i, nil, way * 46, way, rng:NextNumber(190, 300), 1, 1)
			for s = -1, 1, 2 do
				i += 1
				local w2 = turned((one.b - one.d).Unit, s * rng:NextNumber(0.25, 0.6))
				local two = limb(i, one, one.b, w2, rng:NextNumber(150, 260), 2, 1.2)
				for t = 1, 3 do
					i += 1
					limb(i, two, two.b, turned((two.b - two.d).Unit, (t - 2) * 0.5 + rng:NextNumber(-0.2, 0.2)), rng:NextNumber(110, 270), 3, 1.42)
				end
			end
		end
	end
	branch(1)

	type Runner = { dot: ImageLabel, on: Limb?, t: number, fast: number }
	local runners: { Runner } = {}
	for i = 1, RUNNERS do
		runners[i] = { dot = Art.sprite("FxMote", { AnchorPoint = MID, ImageColor3 = LIGHT:Lerp(WHITE, 0.5), ImageTransparency = 0.1, Visible = false, ZIndex = 4 }, crown), on = nil, t = -rng:NextNumber(0, 3), fast = 1 }
	end

	-- the wind: how far anything is moved by it. It only asks where a thing is, so what is joined stays joined
	local function blown(p: Vector2, clock: number): Vector2
		local far = p.Magnitude / 300
		local k = math.min(far * far, 4) * 5
		return p + Vector2.new(math.sin(clock * 0.55 + p.Y * 0.006) * k, math.sin(clock * 0.42 + p.X * 0.007 + 1.3) * k * 0.7)
	end

	local realm = {}

	function realm.layout(screen_: Vector2)
		screen = screen_
		local w, h = screen.X, screen.Y
		for _, d in dunes do
			d.disc.Size = UDim2.fromOffset(w * d.wide, w * d.wide)
		end
		haze.Position, haze.Size = UDim2.fromOffset(0, h * 0.2), UDim2.fromOffset(w * 1.5, h * 1.1)
		for i, b in cloud do
			local x = (i - 3.5) * 0.2
			b.Position, b.Size = UDim2.fromOffset(x * w, (-0.12 - x * 0.55) * h), UDim2.fromOffset(w * 0.55, h * 0.6)
		end
		for _, f in far do
			f.dot.Position = UDim2.fromOffset(f.x * w, f.y * h)
		end
		pool.Position = UDim2.fromOffset(0, h * 0.415)
		local high = h * 0.105
		figure.Size = UDim2.fromOffset(high, high)
		figure.Position = UDim2.fromOffset(0, h * 0.492)
		shade.Size, shade.Position = UDim2.fromOffset(high * 1.1, high * 0.3), UDim2.fromOffset(0, h * 0.484)
	end

	local function show(on: boolean, seconds: number, wait: number)
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 0, false, wait)
		for _, d in dunes do
			Kit.tween(d.disc, info, { BackgroundTransparency = if on then 0 else 1 })
		end
		for i, b in cloud do
			Kit.tween(b, info, { ImageTransparency = if on then 0.84 + 0.03 * (i % 3) else 1 })
		end
		Kit.tween(haze, info, { ImageTransparency = if on then 0.72 else 1 })
		Kit.tween(pool, info, { ImageTransparency = if on then 0.5 else 1 })
		Kit.tween(figure, info, { ImageTransparency = if on then 0 else 1 })
		Kit.tween(shade, info, { ImageTransparency = if on then 0.35 else 1 })
	end

	function realm.open()
		grown, want = 0, 2
		stand()
		show(true, 0.5, 0.12)
	end

	function realm.close()
		want = 0
		show(false, 0.22, 0.08)
	end

	--- The crown goes in, and comes out as another one.
	function realm.swap(seed: number)
		if grown > 1 then
			grown = 1
		end
		branch(seed)
	end

	--- Light goes through the whole tree.
	function realm.surge(power: number)
		force, since = power, 0
	end

	--- `at` and `scale`: where the middle of the tree is on the screen, from the middle of that, and its size.
	function realm.step(dt: number, clock: number, lean: Vector2, at: Vector2, scale: number, real_: number)
		real = real_
		since += dt
		local function wave(late: number): number -- it goes up through the trunk and out to the ends
			local t = since - late
			return if t < 0 then 0 else force * math.min(t / 0.07, 1) * math.exp(-t * 2.7)
		end
		local surge = wave(0)
		local waves = { wave(0.1), wave(0.24), wave(0.38) }
		if want > grown then
			grown = math.min(grown + dt * (if grown < 1 then 2.9 else 1.15), want)
		else
			grown = math.max(grown - dt * 6, want)
		end
		local w, h = screen.X, screen.Y
		for _, d in dunes do
			d.disc.Position = UDim2.fromOffset(w * d.x - lean.X * d.lean, h * d.top - lean.Y * d.lean * 0.5)
		end
		if grown ~= lit then -- the stars come out one after the other
			lit = grown
			for i, f in far do
				f.dot.Visible = i < grown * #far
			end
		end
		deep.Position = UDim2.fromOffset(-lean.X * 14, -lean.Y * 10)
		local wide = 1 + 0.9 * surge -- it lights the sand as well
		pool.Size = UDim2.fromOffset(w * 0.62 * wide, h * 0.26 * wide)
		local shown = math.clamp(grown, 0, 1)
		for _, g in grains do
			g.dot.Position = UDim2.fromOffset(g.x * w - lean.X * 44, g.y * h - lean.Y * 20)
			g.dot.BackgroundTransparency = 1 - shown * math.min(0.75 * math.max(math.sin(clock * 0.9 + g.seed), 0) ^ 3 + surge, 1)
		end

		-- the trunk, from the sand up to the middle
		local foot = (Vector2.new(-lean.X * 34, h * 0.43 - lean.Y * 16) - at) / scale
		local top = Vector2.new(0, 34)
		local up = math.clamp(grown, 0, 1)
		up = 1 - (1 - up) ^ 2
		shaft.Position = offset(foot:Lerp(top, up) - Vector2.new(0, 90))
		shaft.Size = UDim2.fromOffset(340 + 60 * surge, (foot.Y - top.Y) * up + 210)
		shaft.ImageTransparency = 1 - (0.55 + 0.25 * math.min(surge, 1)) * up
		for _, s in strands do
			if up < 0.03 then
				s.path.Visible = false
				continue
			end
			local pts: { Vector2 } = {}
			local near = 0
			for i, v0 in LEVELS do
				local v = v0 * up
				local r = (23 + 300 * (1 - v) ^ 11 + 62 * (1 - v) ^ 3.4 + 18 * v ^ 5) * s.wide
				local a = s.turn + v * 3.1 + clock * 0.16
				local deep = math.sin(a)
				pts[i] = (foot:Lerp(top, v) + Vector2.new(math.cos(a) * r, deep * r * 0.13 * (1 - v)) + Vector2.new(math.sin(clock * 0.6 + v * 5) * 3 * v * (1 - v) * 4, 0)) * real
				if i == 5 then
					near = deep
				end
			end
			local out: { Path2DControlPoint } = {}
			for i, p in pts do
				local pull = ((pts[i + 1] or p) - (pts[i - 1] or p)) / 6
				out[i] = point(offset(p), offset(-pull), offset(pull))
			end
			s.path:SetControlPoints(out)
			s.path.Visible = true
			s.path.Thickness = s.thick * (0.75 + 0.35 * near) * (1 + surge * 0.8) * real
			s.path.Color3 = FAR:Lerp(LIGHT, 0.8 + 0.2 * near):Lerp(WHITE, math.min(surge * 0.7, 1))
		end

		-- the crown: half of it in each picture, it moves slowly enough for that
		odd = not odd
		local moving = grown < 2 or want < 2
		for i, l in limbs do
			if not moving and (i % 2 == 0) ~= odd then
				continue
			end
			local t = math.clamp((grown - l.at) / l.long, 0, 1)
			t = 1 - (1 - t) ^ 2
			local visible = t > 0.02
			l.path.Visible = visible
			if l.twin then
				l.twin.Visible = visible
			end
			if l.glow then
				l.glow.Visible = visible
			end
			if l.leaf then
				l.leaf.Visible = t > 0.9
			end
			if not visible then
				continue
			end
			local a, c_, d, b = blown(l.a, clock), blown(l.c, clock), blown(l.d, clock), blown(l.b, clock)
			if t < 1 then -- the first part of the curve only
				local p1, p2, p3 = a:Lerp(c_, t), c_:Lerp(d, t), d:Lerp(b, t)
				local q1, q2 = p1:Lerp(p2, t), p2:Lerp(p3, t)
				c_, d, b = p1, q1, q1:Lerp(q2, t)
			end
			local points = { point(offset(a * real), UDim2.new(), offset((c_ - a) * real)), point(offset(b * real), offset((d - b) * real), UDim2.new()) }
			l.path:SetControlPoints(points)
			local bright = waves[l.deep] * (1 - 0.8 * l.shade)
			local thick = if l.deep == 1 then 2.6 elseif l.deep == 2 then 1.5 else 0.9
			l.path.Thickness = thick * (1 + bright * 0.7) * real
			l.path.Color3 = LIGHT:Lerp(FAR, l.shade):Lerp(WHITE, math.min(bright, 1) * 0.8)
			if l.twin then -- a second strand that winds round the first
				local by = l.apart * t * math.sin(clock * 0.35 + l.seed)
				l.twin:SetControlPoints({ point(offset(a * real), UDim2.new(), offset((c_ - a + by * 1.4) * real)), point(offset(b * real), offset((d - b - by * 1.4) * real), UDim2.new()) })
				l.twin.Thickness, l.twin.Color3 = l.path.Thickness * 0.6, l.path.Color3
			end
			if l.glow then
				l.glow:SetControlPoints(points)
				l.glow.Thickness = (9 + 3 * bright) * real
			end
			if l.leaf then
				local s = 9 + 6 * math.sin(clock * 1.1 + l.seed) + 14 * waves[3]
				l.leaf.Position, l.leaf.Size = offset(b), UDim2.fromOffset(s, s)
			end
		end

		-- lights that run from the ends of the crown to the middle
		for _, r in runners do
			r.t += dt * r.fast
			local on = r.on
			if not on then
				r.dot.Visible = false
				if r.t > 0 and grown >= 2 then
					local l = limbs[math.random(#limbs)]
					if l.deep == 3 then
						r.on, r.t, r.fast = l, 0, 0.7 + math.random() * 0.5
					end
				end
				continue
			end
			if r.t >= 1 then
				r.on, r.t = on.from, 0
				if not r.on then
					r.t = -math.random() * 2.5
				end
				continue
			end
			local t = 1 - r.t
			local u = 1 - t
			local p = blown(on.a, clock) * (u * u * u) + blown(on.c, clock) * (3 * t * u * u) + blown(on.d, clock) * (3 * t * t * u) + blown(on.b, clock) * (t * t * t)
			local s = 26 - on.deep * 4
			r.dot.Visible = grown > 1.9
			r.dot.Position, r.dot.Size = offset(p), UDim2.fromOffset(s, s)
		end
	end

	return realm
end

return Realm
