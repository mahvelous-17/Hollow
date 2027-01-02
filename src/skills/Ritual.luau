--!strict
--[[
	What moves behind a skill tree: a great wheel of signs and a flower turning against it, a seal round the
	weapon's own sign, mist, embers, and a moon in the heart of each branch. The moon is also the count: new
	with nothing owned, fuller with every skill, red and burning once the branch's last skill is taken.
	Pictures: tools/ui_art/occult.py. It only runs while its page can be seen.
]]
local RunService = game:GetService("RunService")
local Ui = script.Parent.Parent.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local Theme = require(Ui:WaitForChild("Theme"))

local C = Theme.Color
local WHITE = Color3.new(1, 1, 1)
local MID = Vector2.new(0.5, 0.5)
local EMBERS = 22
local MOON = 134
local MOON_Y = 236
local FADE = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)

type Moon = { face: ImageLabel, fire: ImageLabel, ring: ImageLabel, phase: number, done: boolean }
type Spark = { glow: ImageLabel, a: Vector2, b: Vector2, at: number, pace: number }
type Ember = { dot: ImageLabel, x: number, y: number, rise: number, life: number, at: number, sway: number, clear: number }

local function picture(name: string, at: Vector2, size: number, z: number, clear: number, parent: Instance): ImageLabel
	return Art.sprite(name, { AnchorPoint = MID, Position = UDim2.fromOffset(at.X, at.Y), Size = UDim2.fromOffset(size, size), ImageTransparency = clear, ZIndex = z }, parent)
end

--- `web`: the frame the tree stands in. `root`: where it grows from. `columns`: the middle of each branch.
--- `tops`: where each branch's last skill is. `seen` says whether the page can be seen right now.
return function(web: Frame, root: Vector2, columns: { number }, tops: { Vector2 }, seen: () -> boolean)
	local back = Kit.box({ Name = "Ritual", Size = UDim2.fromScale(1, 1), ZIndex = 0 }, web)
	local heart = Vector2.new(columns[2], MOON_Y + 38)
	local glow = picture("Glow", heart, 900, 1, 0.9, back)
	local wheel = picture("RiteWheel", heart, 650, 2, 0.66, back)
	local flower = picture("RiteFlower", heart, 408, 2, 0.84, back)
	local seal = picture("RiteSeal", root, 196, 4, 0.25, back)
	local mists: { ImageLabel } = {}
	for i = 1, 2 do
		mists[i] = Art.sprite("Mist", { AnchorPoint = MID, Position = UDim2.fromOffset(430, 470), Size = UDim2.fromOffset(1050, 330), ImageTransparency = 0.62, ZIndex = 5 }, back)
	end
	Art.mirror(mists[2])

	local moons: { Moon } = {}
	for i, x in columns do
		local at = Vector2.new(x, MOON_Y)
		moons[i] = {
			fire = picture("Corona", at, MOON * 1.15, 6, 1, back),
			face = picture("Moon0", at, MOON, 7, 0.35, back),
			ring = picture("RiteHalo", tops[i], 142, 6, 0.72, back),
			phase = 0,
			done = false,
		}
	end
	local cursor = picture("RiteHalo", root, 110, 8, 1, back)

	local embers: { Ember } = {}
	local function light(e: Ember)
		e.x, e.y = math.random(-40, 900), math.random(250, 560)
		e.rise, e.life, e.at = math.random(14, 36), math.random(50, 110) / 10, 0
		e.sway, e.clear = math.random() * 6.28, math.random(10, 55) / 100
		local s = math.random(5, 13)
		e.dot.Size = UDim2.fromOffset(s, s)
	end
	for i = 1, EMBERS do
		local e: Ember = { dot = picture("Ember", root, 8, 9, 1, back), x = 0, y = 0, rise = 0, life = 1, at = 0, sway = 0, clear = 0 }
		light(e)
		e.at = math.random() * e.life
		embers[i] = e
	end

	local sparks: { [any]: Spark } = {}
	local accent = C.Red
	local clock, boost = 0, 0
	local running: RBXScriptConnection? = nil

	local function step(dt: number)
		if not seen() then
			if running then
				running:Disconnect()
				running = nil
			end
			return
		end
		clock += dt
		boost *= math.exp(-dt * 2.2)
		wheel.Rotation = (wheel.Rotation + dt * (1.5 + boost * 95)) % 360
		flower.Rotation = (flower.Rotation - dt * (2.6 + boost * 130)) % 360
		seal.Rotation = (seal.Rotation - dt * (6 + boost * 160)) % 360
		cursor.Rotation = (cursor.Rotation + dt * 26) % 360
		for i, m in moons do
			m.ring.Rotation = (m.ring.Rotation + dt * (if m.done then 18 else 5)) % 360
			if m.done then
				m.fire.Rotation = (m.fire.Rotation + dt * 4) % 360
				local s = MOON * (1.15 + 0.035 * math.sin(clock * 1.7 + i))
				m.fire.Size = UDim2.fromOffset(s, s)
			end
		end
		for i, mist in mists do
			local way = if i == 1 then 1 else -1
			mist.Position = UDim2.fromOffset(430 + way * 90 * math.sin(clock * 0.11 + i), 474 + 10 * math.sin(clock * 0.23 + i * 2))
		end
		for _, e in embers do
			e.at += dt * (1 + boost * 2)
			if e.at > e.life then
				light(e)
			end
			local k = e.at / e.life
			e.dot.Position = UDim2.fromOffset(e.x + 14 * math.sin(e.at * 0.9 + e.sway), e.y - e.rise * e.at)
			e.dot.ImageTransparency = 1 - (1 - e.clear) * math.sin(k * math.pi) * (0.8 + 0.2 * math.sin(clock * 9 + e.sway * 7))
		end
		for _, s in sparks do
			s.at = (s.at + dt * s.pace * (1 + boost * 2)) % 1.5 -- and a rest in between
			local k = math.min(s.at, 1)
			local p = s.a:Lerp(s.b, k)
			s.glow.Position = UDim2.fromOffset(p.X, p.Y)
			s.glow.ImageTransparency = 1 - math.sin(k * math.pi) * 0.9
		end
	end

	local ritual = {}

	function ritual.start()
		if not running then
			running = RunService.RenderStepped:Connect(step)
		end
	end

	--- Everything gathers itself: another weapon, or the page opens.
	function ritual.open()
		ritual.start()
		boost = 0.55
		for _, p in { { wheel, 650, 0.66 }, { flower, 408, 0.84 }, { seal, 196, 0.25 } } :: { { any } } do
			p[1].Size, p[1].ImageTransparency = UDim2.fromOffset(p[2] * 0.8, p[2] * 0.8), 1
			Kit.tween(p[1], TweenInfo.new(1.1, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(p[2], p[2]) })
			Kit.tween(p[1], FADE, { ImageTransparency = p[3] })
		end
	end

	function ritual.colour(new: Color3)
		accent = new
		wheel.ImageColor3, flower.ImageColor3 = new:Lerp(WHITE, 0.3), new:Lerp(WHITE, 0.3)
		seal.ImageColor3, glow.ImageColor3 = new:Lerp(WHITE, 0.14), new
		cursor.ImageColor3 = new:Lerp(WHITE, 0.45)
		for _, mist in mists do
			mist.ImageColor3 = new:Lerp(C.Ink, 0.45)
		end
		for _, e in embers do
			e.dot.ImageColor3 = new:Lerp(WHITE, 0.25)
		end
		table.clear(sparks) -- their veins are gone
	end

	--- `owned` of a branch's skills, out of the four that one player can have; `done`: with the last.
	function ritual.moon(branch: number, owned: number, done: boolean)
		local m = moons[branch]
		local phase = math.clamp(owned, 0, 4)
		if phase ~= m.phase then
			m.phase = phase
			Art.set(m.face, "Moon" .. phase)
			m.face.ImageTransparency = 0.9
			m.face.Size = UDim2.fromOffset(MOON * 0.9, MOON * 0.9)
			Kit.tween(m.face, FADE, { Size = UDim2.fromOffset(MOON, MOON) })
		end
		m.done = done
		m.face.ImageColor3 = if done then C.Red:Lerp(WHITE, 0.22) else C.Paper
		m.fire.ImageColor3, m.ring.ImageColor3 = accent:Lerp(WHITE, 0.1), if done then accent:Lerp(WHITE, 0.2) else C.Paper
		Kit.tween(m.face, FADE, { ImageTransparency = if done then 0.1 elseif phase > 0 then 0.34 else 0.45 })
		Kit.tween(m.fire, FADE, { ImageTransparency = if done then 0.12 else 1 })
		Kit.tween(m.ring, FADE, { ImageTransparency = if done then 0.15 else 0.78 })
	end

	--- The ring round the chosen skill.
	function ritual.point(at: Vector2, size: number)
		cursor.Position = UDim2.fromOffset(at.X, at.Y)
		cursor.Size, cursor.ImageTransparency = UDim2.fromOffset(size * 2.7, size * 2.7), 1
		Kit.tween(cursor, TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(size * 1.95, size * 1.95), ImageTransparency = 0.3 })
	end

	--- Light runs along a vein that is owned. `key` is the vein.
	function ritual.spark(key: any, on: boolean, a: Vector2, b: Vector2, parent: Instance)
		local s = sparks[key]
		if on and not s then
			local dot = picture("Glow", a, 26, 2, 1, parent)
			dot.ImageColor3 = accent:Lerp(WHITE, 0.55)
			sparks[key] = { glow = dot, a = a, b = b, at = math.random() * 1.5, pace = 62 / math.max((b - a).Magnitude, 40) }
		elseif s and not on then
			s.glow:Destroy()
			sparks[key] = nil
		end
	end

	--- A skill was taken: the wheels spin up and a ring flies off it.
	function ritual.surge(at: Vector2, last: boolean)
		boost = if last then 1.6 else 1
		for i = 1, if last then 3 else 2 do
			task.delay((i - 1) * 0.11, function()
				local ring = picture("RiteHalo", at, 60, 10, 0.05, back)
				ring.ImageColor3, ring.Rotation = accent:Lerp(WHITE, 0.35), i * 22
				local wide = (if last then 420 else 270) - i * 40
				Kit.tween(ring, TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(wide, wide), Rotation = i * 22 + 70 })
				Kit.tween(ring, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { ImageTransparency = 1 }).Completed:Once(function()
					ring:Destroy()
				end)
			end)
		end
		for _, p in { { wheel, 0.66 }, { flower, 0.84 } } :: { { any } } do
			p[1].ImageTransparency = p[2] - 0.4
			Kit.tween(p[1], TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { ImageTransparency = p[2] })
		end
	end

	return ritual
end
