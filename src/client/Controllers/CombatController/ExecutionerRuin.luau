--!strict
--!native
--[[
	What Executioner's blows do to the world: the solid half of its effects (client only, visual only).
	ExecutionerFX draws the cut in the air and calls these as the stinger lands.

	Its light is iron out of the forge: white at the edge, red a moment later, black when it is spent.
	  ray      a needle of that light, flung out and burnt up from behind
	  gash     the road torn open: a molten tear, burnt lips, and slabs of the road itself heaved up along it
	  scatter  hot iron and broken road. It bounces, lies there and goes dark
	  flare    red light on the street and on whoever stands in it
	  mark     a cut that stays open on whoever took it. The finisher sets off all of them at once (sentence)

	The road is only for Puncture: rocks and burnt lines on every M1 were too much (Aaron, Dec 31).

	Nothing here needs an uploaded mesh. Everything is pooled, capped, and run by `step` once a frame.
]]

local Workspace = game:GetService("Workspace")

local Ruin = {}

local FAR = 170 -- studs from the camera at which nothing is drawn
local MAX_RAYS = 110 -- on screen at once, everybody's together
local MAX_BITS = 70
local MAX_SLABS = 64
local MAX_LAMPS = 4
local GRAVITY = 88

local WHITE = Color3.fromRGB(255, 206, 178)
local HOT = Color3.fromRGB(255, 88, 44)
local RED = Color3.fromRGB(214, 8, 26)
local SPENT = Color3.fromRGB(44, 3, 9)
local BURNT = Color3.fromRGB(16, 8, 10)

local folder: Folder
local host: Part
local eye = Vector3.zero

local function near(pos: Vector3): boolean
	return folder ~= nil and (pos - eye).Magnitude < FAR
end
local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end
local function sat(x: number): number
	return math.clamp(x, 0, 1)
end
local function out3(x: number): number
	return 1 - (1 - sat(x)) ^ 3
end
--- Rises past 1 and settles back.
local function spring(x: number): number
	local t = sat(x) - 1
	return 1 + 2.6 * t * t * t + 1.6 * t * t
end
local function anyWay(): Vector3
	local y, a = rand(-1, 1), rand(0, 2 * math.pi)
	local r = math.sqrt(1 - y * y)
	return Vector3.new(r * math.cos(a), y, r * math.sin(a))
end
--- The colour of iron that has been cooling. x: 0 = just struck, 1 = cold.
local function cooling(x: number): Color3
	if x < 0.18 then
		return WHITE:Lerp(HOT, x / 0.18)
	elseif x < 0.6 then
		return HOT:Lerp(RED, (x - 0.18) / 0.42)
	end
	return RED:Lerp(SPENT, sat((x - 0.6) / 0.4))
end

-- ------------------------------------------------------------------ parts
type Kind = "Needle" | "Lip" | "Slab" | "Chip"
local spare: { [string]: { BasePart } } = { Needle = {}, Lip = {}, Slab = {}, Chip = {} }

local function make(kind: Kind): BasePart
	local p: BasePart = if kind == "Chip" or (kind == "Slab" and math.random() < 0.5) then Instance.new("WedgePart") else Instance.new("Part")
	p.Name = "Executioner" .. kind
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	if kind == "Needle" or kind == "Lip" then
		local round = Instance.new("SpecialMesh") -- a sphere drawn out long is a needle
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = p
	end
	p.Material = if kind == "Lip" then Enum.Material.SmoothPlastic else Enum.Material.Neon
	if kind == "Lip" then
		p.Color = BURNT
	end
	return p
end
local function take(kind: Kind): BasePart
	local p = table.remove(spare[kind]) or make(kind)
	p.Transparency = 0
	p.Parent = folder
	return p
end
local function give(kind: Kind, p: BasePart)
	p.Parent = nil
	table.insert(spare[kind], p)
end

local function ground(pos: Vector3, far: number): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder :: Instance }
	for _ = 1, 5 do -- through whoever stands there, down to the road
		local hit = Workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -far - 2, 0), params)
		if not hit then
			return nil
		end
		local who = hit.Instance:FindFirstAncestorOfClass("Model")
		if not who or not who:FindFirstChildOfClass("Humanoid") then
			return hit
		end
		params:AddToFilter(who)
	end
	return nil
end
--- Makes `p` out of whatever the road is made of there.
local function paved(p: BasePart, top: RaycastResult)
	local hit = top
	local paint = top.Instance
	if paint:IsA("BasePart") and math.min(paint.Size.X, paint.Size.Y, paint.Size.Z) < 0.4 then -- a painted line: what lies under it
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { folder :: Instance, paint }
		hit = Workspace:Raycast(top.Position + Vector3.new(0, 0.5, 0), Vector3.new(0, -1.5, 0), params) or top
	end
	local on = hit.Instance
	p.Material = hit.Material
	if on:IsA("BasePart") and not on:IsA("Terrain") then
		p.Color, p.MaterialVariant = on.Color:Lerp(Color3.new(), 0.12), on.MaterialVariant
	else
		p.Color, p.MaterialVariant = Color3.fromRGB(58, 56, 60), ""
	end
end

-- ------------------------------------------------------------------ rays
type Ray = { p: BasePart, at: Vector3, dir: Vector3, long: number, wide: number, age: number, life: number }
local rays: { Ray } = {}

local function ray(at: Vector3, dir: Vector3, long: number, wide: number, life: number, wait: number?)
	if #rays >= MAX_RAYS then
		return
	end
	local p = take("Needle")
	p.Transparency = 1
	table.insert(rays, { p = p, at = at, dir = dir.Unit, long = long * 1.25, wide = wide * 0.62, age = -(wait or 0), life = life })
end

local function stepRays(dt: number)
	for i = #rays, 1, -1 do
		local r = rays[i]
		r.age += dt
		if r.age >= r.life then
			give("Needle", r.p)
			rays[i] = rays[#rays]
			rays[#rays] = nil
		elseif r.age > 0 then
			local x = r.age / r.life
			-- the point is out in the first instants; then the back burns up toward it
			local front, back = r.long * out3(x * 2.2 + 0.25), r.long * x ^ 1.7
			local w = r.wide * (1 - x) ^ 0.7
			r.p.Transparency = 0
			r.p.Color = cooling(0.07 + x * 0.65)
			r.p.Size = Vector3.new(w, w, math.max(front - back, 0.05))
			r.p.CFrame = CFrame.lookAlong(r.at + r.dir * ((front + back) / 2), r.dir, if math.abs(r.dir.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis)
		end
	end
end

--- Needles thrown out round `dir`. spread: 0 = all one way, 1 = about 45 degrees.
function Ruin.fan(pos: Vector3, dir: Vector3, count: number, long: number, spread: number, wide: number?)
	if not near(pos) or dir.Magnitude < 1e-3 then
		return
	end
	local way = dir.Unit
	for k = 1, count do
		local lead = k <= math.ceil(count * 0.3) -- a few long ones carry the direction, the rest fill it
		local go = way + anyWay() * spread * (if lead then 0.35 else 1)
		ray(pos + go * 0.4, go, long * (if lead then rand(0.85, 1.15) else rand(0.35, 0.75)), (wide or 0.34) * (if lead then 1.25 else rand(0.5, 1)), rand(0.16, 0.3), rand(0, 0.02))
	end
end

--- Needles standing out all round a line, raked back like barbs. `cf`: -Z the way the blow went.
function Ruin.crown(cf: CFrame, count: number, long: number, wait: number?)
	if not near(cf.Position) then
		return
	end
	local turn = rand(0, 1)
	for k = 1, count do
		local a = (k + turn) / count * 2 * math.pi
		local side = cf:VectorToWorldSpace(Vector3.new(math.cos(a), math.sin(a), 0))
		ray(cf.Position + side * 0.7, side + cf.LookVector * 0.55, long * (if k % 2 == 0 then rand(0.55, 0.7) else rand(0.9, 1.1)), 0.32, rand(0.2, 0.28), wait)
	end
end

-- ------------------------------------------------------------------ hot iron and rubble
type Bit = { p: BasePart, kind: Kind, at: Vector3, v: Vector3, turn: CFrame, spin: Vector3, floor: number, age: number, life: number, size: Vector3, hot: boolean }
local bits: { Bit } = {}

--- iron: hot chips. rubble: pieces of the road, when there is a road.
function Ruin.scatter(pos: Vector3, dir: Vector3, iron: number, rubble: number, speed: number, size: number, known: RaycastResult?)
	if not near(pos) then
		return
	end
	local hit = known or ground(pos, 24)
	local floor = if hit then hit.Position.Y else pos.Y - 24
	local way = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis
	for k = 1, iron + (if hit then rubble else 0) do
		if #bits >= MAX_BITS then
			return
		end
		local hot = k <= iron
		local kind: Kind = if hot then "Chip" else "Slab"
		local p = take(kind)
		if not hot and hit then
			paved(p, hit)
		end
		local s = size * rand(0.5, 1.2)
		table.insert(bits, {
			p = p, kind = kind, at = pos + anyWay() * 0.4,
			v = (way + anyWay() * 0.75 + Vector3.new(0, 0.45, 0)) * speed * rand(0.35, 1),
			turn = CFrame.Angles(rand(0, 6), rand(0, 6), rand(0, 6)), spin = anyWay() * rand(8, 24), floor = floor,
			age = 0, life = if hot then rand(0.6, 1.3) else rand(0.8, 1.5),
			size = if hot then Vector3.new(0.12, s * 0.45, s * 1.5) else Vector3.new(s, s * rand(0.5, 0.8), s * rand(0.7, 1.2)), hot = hot,
		})
	end
end

local function stepBits(dt: number)
	for i = #bits, 1, -1 do
		local b = bits[i]
		b.age += dt
		if b.age >= b.life then
			give(b.kind, b.p)
			bits[i] = bits[#bits]
			bits[#bits] = nil
			continue
		end
		b.v -= Vector3.new(0, GRAVITY * dt, 0)
		b.at += b.v * dt
		if b.at.Y < b.floor + 0.1 and b.v.Y < 0 then
			b.at = Vector3.new(b.at.X, b.floor + 0.1, b.at.Z)
			b.v = Vector3.new(b.v.X * 0.5, if b.v.Y < -8 then -b.v.Y * 0.36 else 0, b.v.Z * 0.5)
			b.spin *= 0.4
		end
		local s, x = b.spin * dt, b.age / b.life
		b.turn = CFrame.Angles(s.X, s.Y, s.Z) * b.turn
		b.p.Size = b.size * math.min(1, (1 - x) * 4)
		b.p.CFrame = CFrame.new(b.at) * b.turn
		if b.hot then
			b.p.Color = cooling(x * 1.1)
		end
	end
end

-- ------------------------------------------------------------------ light
type Lamp = { at: Attachment, o: PointLight, age: number, life: number, bright: number }
local lamps: { Lamp } = {}

function Ruin.flare(pos: Vector3, bright: number, range: number, life: number)
	if not near(pos) then
		return
	end
	local lamp: Lamp? = nil
	for _, l in lamps do
		if l.age >= l.life then
			lamp = l
			break
		end
	end
	if not lamp then
		if #lamps >= MAX_LAMPS then
			return
		end
		local at = Instance.new("Attachment")
		at.Parent = host
		local o = Instance.new("PointLight")
		o.Color, o.Shadows = Color3.fromRGB(255, 44, 34), false
		o.Parent = at
		lamp = { at = at, o = o, age = 0, life = 0, bright = 0 }
		table.insert(lamps, lamp :: Lamp)
	end
	local l = lamp :: Lamp
	l.at.Position = pos
	l.age, l.life, l.bright = 0, life, bright * 0.55
	l.o.Range, l.o.Brightness, l.o.Enabled = range * 1.3, l.bright, true
end

-- ------------------------------------------------------------------ the road
type Tear = { core: BasePart, lip: BasePart, at: CFrame, long: number, wide: number, start: number }
type Slab = { p: BasePart, foot: CFrame, size: Vector3, tilt: number, start: number }
type Gash = { tears: { Tear }, slabs: { Slab }, age: number, hold: number, deep: number }
local gashes: { Gash } = {}
local slabsNow = 0

export type Tearing = {
	wide: number, -- of the tear at its widest
	time: number, -- it takes to run from one end to the other
	hold: number, -- before it closes
	slab: number, -- size of the slabs; 0 for none
}

--- The road torn open along `line` (any height; it is dropped onto the road). Returns false over nothing.
function Ruin.gash(line: { Vector3 }, def: Tearing, far: number?): boolean
	if #line < 2 or not near(line[1]) or #gashes >= 8 then
		return false
	end
	local first = ground(line[1], far or 8)
	if not first then
		return false
	end
	local long = 0
	for i = 2, #line do
		long += ((line[i] - line[i - 1]) * Vector3.new(1, 0, 1)).Magnitude
	end
	local n = math.clamp(math.round(long / 1.9), 3, 14)
	-- even steps along the line, thrown a little to either side: a tear is never straight
	local spots: { Vector3 }, seg, left = {}, 1, 0
	for i = 0, n do
		local want = long * i / n
		while seg < #line - 1 do
			local d = ((line[seg + 1] - line[seg]) * Vector3.new(1, 0, 1)).Magnitude
			if left + d >= want then
				break
			end
			left += d
			seg += 1
		end
		local a, b = line[seg], line[seg + 1]
		local d = (b - a) * Vector3.new(1, 0, 1)
		local dir = if d.Magnitude > 1e-3 then d.Unit else Vector3.zAxis
		spots[i + 1] = a:Lerp(b, sat((want - left) / math.max(d.Magnitude, 1e-3))) + dir:Cross(Vector3.yAxis) * (if i % 2 == 0 then 1 else -1) * rand(0.1, 0.32) * math.min(def.wide, 1.6)
	end
	local g: Gash = { tears = {}, slabs = {}, age = 0, hold = def.hold, deep = def.slab }
	local hits: { RaycastResult? } = {}
	for i, p in spots do
		hits[i] = ground(Vector3.new(p.X, line[1].Y, p.Z), far or 8)
	end
	for i = 1, n do
		local ha, hb = hits[i], hits[i + 1]
		if not ha or not hb or math.abs(ha.Position.Y - hb.Position.Y) > 1.5 then
			continue -- a kerb or an edge: the tear starts again beyond it
		end
		local a, b = ha.Position, hb.Position
		local go = b - a
		if go.Magnitude < 0.05 then
			continue
		end
		local x = (i - 0.5) / n
		local body = math.sin(math.pi * (0.12 + 0.8 * x)) ^ 0.7 -- narrow at both ends
		local cf = CFrame.lookAlong((a + b) / 2, go, ha.Normal)
		local start = def.time * (i - 1) / n
		table.insert(g.tears, { core = take("Needle"), lip = take("Lip"), at = cf, long = go.Magnitude * 1.75, wide = def.wide * body * rand(0.8, 1.15), start = start })
		if def.slab > 0 then
			for s = -1, 1, 2 do
				if slabsNow < MAX_SLABS and math.random() < 0.86 then
					slabsNow += 1
					local p = take("Slab")
					paved(p, ha)
					local size = def.slab * (0.6 + 0.4 * body) * rand(0.75, 1.2)
					-- hinged on its far edge, so the edge by the tear is the one that is driven up
					local foot = cf * CFrame.new(s * (def.wide * body * 0.42 + size * 0.95), 0, rand(-0.5, 0.5)) * CFrame.Angles(0, rand(-0.35, 0.35), 0)
					table.insert(g.slabs, { p = p, foot = if s > 0 then foot else foot * CFrame.Angles(0, math.pi, 0), size = Vector3.new(size, size * 0.34, size * rand(0.9, 1.5)), tilt = math.rad(rand(22, 52)), start = start + 0.015 })
				end
			end
		end
	end
	for _, t in g.tears do
		t.core.Transparency, t.lip.Transparency = 1, 1
	end
	for _, s in g.slabs do
		s.p.Transparency = 1
	end
	table.insert(gashes, g)
	return true
end

local function drawGash(g: Gash): boolean
	local close = sat((g.age - g.hold) / 0.4)
	for k, t in g.tears do
		local a = g.age - t.start
		if a <= 0 then
			continue
		end
		local open = spring(a / 0.09)
		local cool = sat(a / (g.hold * 0.95 + 0.25))
		local w = t.wide * open * (1 - 0.55 * cool) * (1 - close)
		local lift = 0.05 + (k % 3) * 0.008 -- neighbours overlap; none may share a plane
		t.core.Transparency, t.lip.Transparency = 0, close ^ 2
		t.core.Color = cooling(cool * 0.86)
		t.core.Size = Vector3.new(math.max(w, 0.02), 0.09, t.long * math.min(open, 1))
		t.core.CFrame = t.at * CFrame.new(0, lift + 0.03, 0)
		local l = t.wide * math.min(open, 1)
		t.lip.Size = Vector3.new(l * 1.7 + 0.35, 0.05, t.long * 1.12)
		t.lip.CFrame = t.at * CFrame.new(0, lift - 0.02, 0)
	end
	for _, s in g.slabs do
		local a = g.age - s.start
		if a <= 0 then
			continue
		end
		local up = spring(a / 0.13)
		local down = close * close
		s.p.Transparency = 0
		s.p.Size = s.size
		-- the foot stays in the road; at the end the slab sinks back through it
		s.p.CFrame = s.foot * CFrame.new(0, -s.size.X * 0.9 * down - 0.12 * (1 - up), 0) * CFrame.Angles(0, 0, -s.tilt * up) * CFrame.new(-s.size.X * 0.5, 0, 0)
	end
	return close >= 1
end

-- ------------------------------------------------------------------ cuts that stay on the target
type Mark = {
	core: BasePart, rim: BasePart, owner: Model, body: BasePart, off: Vector3, dir: Vector3, back: Vector3,
	long: number, wide: number, age: number, keep: number,
	fire: number?, -- age at which it goes off
	fired: boolean,
}
local marks: { Mark } = {}
local MAX_MARKS = 28
local MARK_KEEP = 1.7 -- seconds; longer than any gap inside a chain
local MARK_OUT = 0.24 -- it takes to go off

--- A cut left open on `body`. dir: along it. back: toward whoever made it, so the target does not hide it.
function Ruin.mark(owner: Model, body: BasePart, dir: Vector3, back: Vector3, long: number, wide: number, fire: number?)
	if not near(body.Position) or #marks >= MAX_MARKS then
		return
	end
	local core, rim = take("Needle"), take("Needle")
	core.Transparency, rim.Transparency = 1, 1
	table.insert(marks, {
		core = core, rim = rim, owner = owner, body = body, dir = dir.Unit, back = back.Unit,
		off = back.Unit * 1.5 + Vector3.new(0, rand(-0.5, 0.7), 0), long = long, wide = wide, age = 0, keep = MARK_KEEP, fire = fire, fired = false,
	})
end

--- Every cut `owner` left on `body` goes off, one close behind the other, after `wait` seconds.
function Ruin.sentence(owner: Model, body: BasePart, wait: number): number
	local n = 0
	for _, m in marks do
		if m.owner == owner and m.body == body and not m.fire then
			m.fire = m.age + wait + 0.035 * n
			n += 1
		end
	end
	return n
end

--- Returns true when nothing is left of it.
local function drawMark(m: Mark): boolean
	if not m.body.Parent then
		return true
	end
	local at = m.body.Position + m.off
	local long, wide, color = m.long * spring(m.age / 0.08), m.wide, HOT
	local fire = m.fire
	if fire and m.age >= fire then
		local x = (m.age - fire) / MARK_OUT
		if not m.fired then
			m.fired = true
			for s = -1, 1, 2 do -- it tears out past both of its ends
				for _ = 1, 3 do
					ray(at + m.dir * s * m.long * 0.3, m.dir * s + anyWay() * 0.16, m.long * rand(0.6, 1.1), 0.5, rand(0.18, 0.3))
				end
			end
			for _ = 1, 3 do
				ray(at, anyWay() - m.back * 0.6, m.long * rand(0.4, 0.8), 0.36, rand(0.16, 0.26))
			end
		end
		if x >= 1 then
			return true
		end
		long *= 1 + 0.7 * out3(x * 2)
		wide *= 3.4 * (1 - x) ^ 1.4
		color = cooling(x * 0.5)
	elseif fire then
		-- held breath: it whitens just before it goes
		color = HOT:Lerp(WHITE, sat(1 - (fire - m.age) / 0.1))
		wide *= 1.25
	else
		local shut = sat((m.age - m.keep) / 0.3)
		if shut >= 1 then
			return true
		end
		color = WHITE:Lerp(HOT, 0.45 * sat(m.age / 0.12) * (1 + 0.6 * math.sin(m.age * 18)))
		wide *= (1 + 1.8 * (1 - sat(m.age / 0.12))) * (1 - shut)
		long *= 1 - 0.6 * shut
	end
	local cf = CFrame.lookAlong(at, m.dir, m.back)
	m.core.Transparency, m.rim.Transparency = 0, 0.6
	m.core.Color = color
	m.core.Size = Vector3.new(wide, wide * 0.6, long)
	m.core.CFrame = cf
	-- a thin white line in a red one: a cut, not a stick
	m.rim.Color = RED
	m.rim.Size = Vector3.new(wide * 2.6 + 0.1, wide * 1.2, long * 1.06)
	m.rim.CFrame = cf
	return false
end

-- ------------------------------------------------------------------ running it
Ruin.stats = { rays = 0, bits = 0, gashes = 0, slabs = 0 }

function Ruin.step(dt: number)
	local cam = Workspace.CurrentCamera
	if cam then
		eye = cam.CFrame.Position
	end
	local now = math.min(dt, 1 / 20)
	if #rays > 0 then
		stepRays(now)
	end
	if #bits > 0 then
		stepBits(now)
	end
	for i = #marks, 1, -1 do
		local m = marks[i]
		m.age += now
		if drawMark(m) then
			give("Needle", m.core)
			give("Needle", m.rim)
			table.remove(marks, i)
		end
	end
	for i = #gashes, 1, -1 do
		local g = gashes[i]
		g.age += now
		if drawGash(g) then
			for _, t in g.tears do
				give("Needle", t.core)
				give("Lip", t.lip)
			end
			for _, s in g.slabs do
				give("Slab", s.p)
			end
			slabsNow -= #g.slabs
			table.remove(gashes, i)
		end
	end
	for _, l in lamps do
		if l.age < l.life then
			l.age += now
			l.o.Brightness = l.bright * (1 - sat(l.age / l.life)) ^ 1.6
			l.o.Enabled = l.age < l.life
		end
	end
	local s = Ruin.stats
	s.rays, s.bits, s.gashes, s.slabs = #rays, #bits, #gashes, slabsNow
end

function Ruin.init(parent: Folder)
	folder = parent
	host = Instance.new("Part")
	host.Name = "ExecutionerLight"
	host.Anchored, host.CanCollide, host.CanQuery, host.CanTouch, host.CastShadow = true, false, false, false, false
	host.Transparency, host.Size, host.CFrame = 1, Vector3.one * 0.05, CFrame.identity
	host.Parent = parent
	-- made ahead of time: the first blow of a fight should not be the slow one
	for kind, count in { Needle = 60, Lip = 24, Slab = 40, Chip = 30 } :: { [string]: number } do
		for _ = 1, count do
			table.insert(spare[kind], make(kind :: Kind))
		end
	end
end

return Ruin
