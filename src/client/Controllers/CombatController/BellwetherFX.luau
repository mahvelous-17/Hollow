--!strict
--[[
	Bellwether's fire (client only): burning cuts, rings and pillars of fire, explosions, scorched
	road. Every flame in it was simulated for it (tools/ui_art/bellwether_flames.py):

	- `Flames`, eight frames of burning gas streaming off an edge and six of it burning out, worn by thin curved shells
	  (blender/bellwether_fx_kit.py): the cut a fist leaves, a ring, a pillar. A shell flicks through
	  the frames as it moves, and two are laid over each other so the fire has depth.
	- FIREBALL and LICK, flipbooks for particles: a burst that rolls over and goes out, one tongue.
	- Char, a burnt patch of road whose cracks glow and then cool.

	The shells and patch are in ReplicatedStorage.Hollow.Combat.BellwetherFxKit. Everything that moves
	is pooled and runs off `step`, once a frame.
]]

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BellwetherFX = {}

local FIREBALL = "rbxassetid://119835115887841" -- 8 x 8 frames, once through
local LICK = "rbxassetid://102263651031431" -- 8 x 8 frames, once through
local EMBER = "rbxasset://textures/particles/sparkles_main.dds"
BellwetherFX.LICK = LICK

local FRAMES, FRAME_RATE = 8, 22
local DYING = 6 -- more frames after those: the fire lifts off and burns out
local DIES_AT = 0.5 -- share of its life at which that starts
local FAR = 180 -- studs from the camera at which nothing is drawn
local MAX_LAMPS = 4
local MAX_SHELLS = 28 -- on screen at once, everybody's together

local PALE = Color3.fromRGB(255, 214, 130)
local ORANGE = Color3.fromRGB(255, 112, 20)
local RED = Color3.fromRGB(170, 26, 6)
local SOOT = Color3.fromRGB(26, 22, 22)

--[[ FxKit.json: the middle of each mesh from its own origin, and its size, at scale 1.
	Arc covers 150 degrees of a circle of radius 1 in the XZ plane, its head 75 to the right of -Z;
	Ring has a radius of 1 where it burns; Pillar is 1 at the foot and 1 tall; Char is 2 across. ]]
local KIT: { [string]: { Vector3 } } = {
	Arc = { Vector3.new(0, 0, -0.6294), Vector3.new(1.9319, 0.4908, 0.7412) },
	Ring = { Vector3.new(0, 0.23, 0), Vector3.new(3.2368, 0.46, 3.2368) },
	Pillar = { Vector3.new(0, 0.5, 0), Vector3.new(2.0981, 1, 2.0981) },
	Char = { Vector3.zero, Vector3.new(2, 0.01, 2) },
}

local folder: Folder
local host: Part -- sits at the origin, so an attachment's place in it is its place in the world
local kit: Instance? = nil
local eye = Vector3.zero

local function near(pos: Vector3): boolean
	return kit ~= nil and (pos - eye).Magnitude < FAR
end

local function rand(a: number, b: number): number
	return a + math.random() * (b - a)
end

local function out3(x: number): number
	return 1 - (1 - math.clamp(x, 0, 1)) ^ 3
end

local function numbers(...: number): NumberSequence
	local v = { ... }
	local keys = {}
	for i = 1, #v, 2 do
		keys[(i + 1) // 2] = NumberSequenceKeypoint.new(v[i], v[i + 1])
	end
	return NumberSequence.new(keys)
end

-- ------------------------------------------------------------------ things that live for a while
type Live = { start: number, life: number, draw: (number, number) -> (), done: () -> () }
local living: { Live } = {}

--- `draw(age, share of its life)`; `done` puts its parts back.
local function live(life: number, draw: (number, number) -> (), done: () -> ())
	table.insert(living, { start = os.clock(), life = life, draw = draw, done = done })
	draw(0, 0)
end

-- ------------------------------------------------------------------ shells
local spare: { [string]: { BasePart } } = {}

local function plain(p: BasePart)
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
end

--- `frame`: which of the flames it wears; 0 leaves it as it is in the kit.
local function take(shape: string, frame: number): BasePart?
	local key = shape .. frame
	local list = spare[key]
	local p = list and table.remove(list)
	if not p then
		local tpl = kit and kit:FindFirstChild(shape)
		if not tpl then
			return nil
		end
		local new = tpl:Clone() :: BasePart
		plain(new)
		new.Name = key
		if frame > 0 then
			local flames = (kit :: Instance):FindFirstChild("Flames")
			local skin = flames and flames:FindFirstChild("Flame" .. frame)
			if not skin then
				return nil
			end
			skin:Clone().Parent = new
		end
		p = new
	end
	local part = p :: BasePart
	part.Parent = folder
	return part
end

local function give(p: BasePart)
	local list = spare[p.Name]
	if not list then
		list = {}
		spare[p.Name] = list
	end
	p.Parent = nil
	table.insert(list, p)
end

local shells = 0
type Shell = { shape: string, first: number, frame: number, part: BasePart? }

local function shell(shape: string): Shell?
	if shells >= MAX_SHELLS then
		return nil
	end
	shells += 1
	return { shape = shape, first = math.random(FRAMES), frame = 0, part = nil }
end

local function put(p: BasePart, shape: string, cf: CFrame, scale: Vector3)
	local def = KIT[shape]
	p.Size = def[2] * scale
	p.CFrame = cf * CFrame.new(def[1] * scale)
end

--- Draw a shell for this frame, in whichever flame its age calls for. `x`: share of its life.
local function show(s: Shell, age: number, x: number, cf: CFrame, scale: Vector3, clear: number)
	local frame = (s.first + math.floor(age * FRAME_RATE)) % FRAMES + 1
	if x > DIES_AT then
		frame = FRAMES + math.min(math.floor((x - DIES_AT) / (1 - DIES_AT) * DYING), DYING - 1) + 1
	end
	if frame ~= s.frame then
		if s.part then
			give(s.part)
		end
		s.part, s.frame = take(s.shape, frame), frame
	end
	local p = s.part
	if p then
		put(p, s.shape, cf, scale)
		p.Transparency = math.clamp(clear, 0, 1)
	end
end

local function drop(s: Shell?)
	if s then
		shells -= 1
		if s.part then
			give(s.part)
			s.part = nil
		end
	end
end

-- ------------------------------------------------------------------ light
local lamps = 0
local spareLamps: { Attachment } = {}

local function attachment(cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.CFrame = cf
	a.Parent = host
	return a
end

--- Firelight on the street and on whoever stands there; it gutters, it does not flash.
local function lamp(pos: Vector3, bright: number, range: number, life: number)
	if lamps >= MAX_LAMPS then
		return
	end
	lamps += 1
	local a = table.remove(spareLamps)
	if not a then
		a = attachment(CFrame.new(pos))
		local l = Instance.new("PointLight")
		l.Color = ORANGE
		l.Shadows = true
		l.Parent = a
	end
	local at = a :: Attachment
	local light = at:FindFirstChildOfClass("PointLight") :: PointLight
	at.Position = pos
	light.Range = range
	light.Enabled = true
	local seed = rand(0, 10)
	live(life, function(age, x)
		light.Brightness = bright * (1 - x) ^ 1.4 * (1 + 0.25 * math.sin(age * 31 + seed) * math.sin(age * 17))
	end, function()
		light.Enabled = false
		lamps -= 1
		table.insert(spareLamps, at)
	end)
end

-- ------------------------------------------------------------------ particles
--- A place for one-off particles, facing `dir`, that clears itself up.
local function spot(pos: Vector3, dir: Vector3, life: number): Attachment
	local d = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.yAxis
	local a = attachment(CFrame.lookAlong(pos, d, if math.abs(d.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis))
	Debris:AddItem(a, life + 0.5)
	return a
end

local function flipbook(e: ParticleEmitter, sheet: string)
	e.Texture = sheet
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.LightInfluence = 0
end

local function emitter(at: Attachment): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.EmissionDirection = Enum.NormalId.Front
	e.Parent = at
	return e
end

--- Bits of burning stuff thrown out as streaks, that slow, drift up and wink out.
function BellwetherFX.embers(pos: Vector3, dir: Vector3, count: number, speed: number)
	if not near(pos) then
		return
	end
	local e = emitter(spot(pos, dir, 1.2))
	e.Texture = EMBER
	e.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, PALE), ColorSequenceKeypoint.new(0.3, ORANGE), ColorSequenceKeypoint.new(1, RED) })
	e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 3
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Size = numbers(0, 0.34, 0.5, 0.2, 1, 0)
	e.Squash = numbers(0, 1.6, 0.4, 0.6, 1, 0)
	e.Lifetime = NumberRange.new(0.35, 1.1)
	e.Speed = NumberRange.new(speed * 0.35, speed)
	e.SpreadAngle = Vector2.new(48, 48)
	e.Drag = 3.4
	e.Acceleration = Vector3.new(0, 4, 0)
	e:Emit(count)
end

--- Tongues of fire that stand where they are lit and lean along `dir`. `wide`: how far they scatter.
function BellwetherFX.licks(pos: Vector3, dir: Vector3, size: number, count: number, life: number, wide: number?)
	if not near(pos) then
		return
	end
	local w = wide or size * 0.5
	for _ = 1, count do
		local a = rand(0, 2 * math.pi)
		local r = w * math.sqrt(math.random())
		local e = emitter(spot(pos + Vector3.new(r * math.cos(a), size * rand(0.25, 0.45), r * math.sin(a)), dir, life))
		flipbook(e, LICK)
		e.LightEmission, e.Brightness = 0.4, 1.3
		local s = size * rand(0.7, 1.25)
		e.Size = numbers(0, s * 0.5, 0.25, s, 1, s * 0.8)
		e.Transparency = numbers(0, 0.4, 0.1, 0, 0.8, 0.15, 1, 1)
		e.Lifetime = NumberRange.new(life * 0.6, life)
		e.Speed = NumberRange.new(size * 0.3, size * 1.1)
		e.SpreadAngle = Vector2.new(12, 12)
		e.Drag = 3
		e.Rotation = NumberRange.new(-14, 14)
		e:Emit(1)
	end
end

--- Black smoke, rolled over by the same blast as the fireball.
local function soot(pos: Vector3, dir: Vector3, size: number, count: number)
	local e = emitter(spot(pos, dir, 1.6))
	flipbook(e, FIREBALL)
	e.LightInfluence = 1
	e.LightEmission = 0
	e.Color = ColorSequence.new(SOOT)
	e.Size = numbers(0, size * 0.6, 0.4, size * 1.2, 1, size * 1.7)
	e.Transparency = numbers(0, 1, 0.15, 0.5, 0.6, 0.65, 1, 1)
	e.Lifetime = NumberRange.new(0.8, 1.5)
	e.Speed = NumberRange.new(size * 0.4, size * 1.2)
	e.SpreadAngle = Vector2.new(50, 50)
	e.Acceleration = Vector3.new(0, 5, 0)
	e.Drag = 2.5
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-30, 30)
	e:Emit(count)
end

-- ------------------------------------------------------------------ the pieces
export type Cut = {
	radius: number, -- to the burning rim
	thick: number, -- how far the flames stand off its plane, 1 is as modelled
	from: number, -- degrees round the arc: 0 is straight ahead, 90 to the right
	to: number,
	sweep: number, -- seconds the head takes
	fade: number, -- and how long it goes on burning
}

--- The fire a fist drags behind it, along part of a circle. `plane` gives its middle: -Z ahead, +X to
--- the right, and the circle lies in its XZ plane. It is asked again while the head still moves, so
--- the fire stays with the body; then it is left hanging, and rises.
function BellwetherFX.cut(plane: () -> CFrame?, def: Cut)
	local first = plane()
	if not first or not near(first.Position) then
		return
	end
	local at: CFrame = first
	local a, b = shell("Arc"), shell("Arc")
	local way = math.sign(def.to - def.from)
	local function turned(deg: number): CFrame
		local cf = at * CFrame.Angles(0, -math.rad(deg - 75 * way), 0)
		return if way < 0 then cf * CFrame.Angles(0, 0, math.pi) else cf
	end
	local lit = 0
	live(def.sweep + def.fade, function(age, x)
		if age < def.sweep then
			at = plane() or at
		end
		local go = math.clamp(age / def.sweep, 0, 1)
		local head = def.from + (def.to - def.from) * (1 - (1 - go) ^ 1.7)
		local left = math.clamp((age - def.sweep) / def.fade, 0, 1)
		local clear = math.max(1 - math.clamp(go * 3, 0, 1), left ^ 5)
		local r = def.radius * (0.86 + 0.14 * go + 0.10 * left)
		local rise = CFrame.new(0, 1.5 * left * left, 0)
		if a then
			show(a, age, x, rise * turned(head), Vector3.new(r, r * def.thick * (0.7 + 0.5 * go + 0.8 * left), r), clear)
		end
		if b then
			local wide = r * 0.95
			show(b, age, x, rise * turned(head - way * (7 + 12 * left)), Vector3.new(wide, wide * def.thick * (1.1 + 1.2 * left), wide), 0.25 + 0.75 * clear)
		end
		-- it sets light to the air it has passed
		local step = math.floor(go * 4)
		if step > lit then
			lit = step
			local p = (at * CFrame.Angles(0, -math.rad(head), 0) * CFrame.new(0, 0, -def.radius * 0.92)).Position
			BellwetherFX.licks(p, Vector3.yAxis, def.radius * 0.30, 1, 0.42, 0.3)
			BellwetherFX.embers(p, Vector3.yAxis, 2, 14)
		end
	end, function()
		drop(a)
		drop(b)
	end)
end

--- A ring of fire that rolls outward from `pos`, square to `normal`, from radius `r0` to `r1`, and
--- rides `push` studs along the normal.
function BellwetherFX.ring(pos: Vector3, normal: Vector3, r0: number, r1: number, life: number, push: number?)
	if not near(pos) then
		return
	end
	local a, b = shell("Ring"), shell("Ring")
	local up = normal.Unit
	local side = up:Cross(if math.abs(up.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis).Unit
	local face = CFrame.fromMatrix(Vector3.zero, side, up) * CFrame.Angles(0, rand(0, 6), 0)
	live(life, function(age, x)
		local go = out3(x)
		local r = r0 + (r1 / 1.45 - r0) * go -- the flames reach half as far again as the ring itself
		local cf = CFrame.new(pos + up * ((push or 0) * go)) * face
		local tall = r1 * (0.75 - 0.25 * go)
		local clear = math.clamp((x - 0.7) / 0.3, 0, 1) ^ 2
		if a then
			show(a, age, x, cf * CFrame.Angles(0, 0.5 * go, 0), Vector3.new(r, tall, r), clear)
		end
		if b then
			show(b, age, x, cf * CFrame.Angles(0, 2.1 - 0.7 * go, 0), Vector3.new(r * 0.86, tall * 1.4, r * 0.86), 0.2 + 0.8 * clear)
		end
	end, function()
		drop(a)
		drop(b)
	end)
end

--- A pillar of fire that jumps out of the ground, twists and lets go.
function BellwetherFX.pillar(foot: Vector3, radius: number, height: number, life: number)
	if not near(foot) then
		return
	end
	local a, b = shell("Pillar"), shell("Pillar")
	local turn = rand(0, 6)
	live(life, function(age, x)
		local up = out3(x * 2.4)
		local clear = math.clamp((x - 0.7) / 0.3, 0, 1) ^ 2
		local r = radius * (0.55 + 0.45 * up)
		local base = CFrame.new(foot + Vector3.new(0, height * 0.2 * x ^ 3, 0))
		if a then
			show(a, age, x, base * CFrame.Angles(0, turn + 3.2 * x, 0), Vector3.new(r, height * (0.15 + 0.85 * up), r), clear)
		end
		if b then
			show(b, age, x, base * CFrame.Angles(0, turn + 2 + 4.6 * x, 0), Vector3.new(r * 0.72, height * (0.1 + 1.1 * up), r * 0.72), 0.1 + 0.9 * clear)
		end
	end, function()
		drop(a)
		drop(b)
	end)
end

--- An explosion that goes off along `dir`. `size` is about how far it reaches.
function BellwetherFX.burst(pos: Vector3, dir: Vector3, size: number)
	if not near(pos) then
		return
	end
	local function balls(count: number, scale: number, speed: number, spread: number, life: number)
		local e = emitter(spot(pos, dir, life))
		flipbook(e, FIREBALL)
		e.LightEmission, e.Brightness = 0.35, 1.2
		local s = size * scale
		e.Size = numbers(0, s * 0.75, 0.2, s, 1, s * 1.15)
		e.Lifetime = NumberRange.new(life * 0.75, life)
		e.Speed = NumberRange.new(speed * 0.4, speed)
		e.SpreadAngle = Vector2.new(spread, spread)
		e.Drag = 5
		e.Acceleration = Vector3.new(0, 7, 0)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-40, 40)
		e.ZOffset = 0.5
		e:Emit(count)
	end
	balls(1, 0.85, 1, 0, 0.5)
	balls(math.round(3 + size * 0.25), 0.40, size * 3.8, 66, 0.55)
	BellwetherFX.licks(pos - Vector3.new(0, size * 0.12, 0), dir + Vector3.yAxis, size * 0.36, 3, 0.5, size * 0.28)
	BellwetherFX.embers(pos, dir, math.round(8 + size * 1.4), 24 + size * 3)
	soot(pos, Vector3.yAxis, size * 0.42, math.round(2 + size * 0.2))
	lamp(pos + dir.Unit * 0.5, 2.2 + size * 0.2, 9 + size, 0.4 + size * 0.02)
end

--- The road burns where something came down on it: a scorched patch whose cracks glow and cool, and
--- small fires standing round it.
function BellwetherFX.scorch(pos: Vector3, size: number, ignore: { Instance }?)
	if not near(pos) then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or { folder :: Instance }
	local hit = Workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0), params)
	if not hit then
		return
	end
	local patch = take("Char", 0)
	if patch then
		local glow = patch:FindFirstChildOfClass("SurfaceAppearance")
		local n = hit.Normal
		local side = n:Cross(if math.abs(n.Z) > 0.9 then Vector3.xAxis else Vector3.zAxis).Unit
		-- each a hair higher than the last, or two that overlap would flicker through each other
		local cf = CFrame.fromMatrix(hit.Position + n * rand(0.03, 0.07), side, n) * CFrame.Angles(0, rand(0, 6), 0)
		put(patch, "Char", cf, Vector3.new(size * 0.5, 1, size * 0.5))
		local shown = -1
		live(4.5, function(age, x)
			patch.Transparency = math.clamp((x - 0.6) / 0.4, 0, 1)
			local heat = math.round(math.max(0, 1 - age / 2.6) ^ 1.5 * 12) / 12
			if glow and heat ~= shown then
				shown = heat
				glow.EmissiveStrength = 5 * heat
			end
		end, function()
			give(patch)
		end)
	end
	BellwetherFX.licks(hit.Position, Vector3.yAxis, size * 0.17, math.round(3 + size * 0.35), 0.75, size * 0.42)
	task.delay(0.35, BellwetherFX.licks, hit.Position, Vector3.yAxis, size * 0.11, math.round(2 + size * 0.25), 0.9, size * 0.38)
	soot(hit.Position + Vector3.yAxis, Vector3.yAxis, size * 0.25, 3)
end

--- Fire left standing on the road by something that ran over it.
function BellwetherFX.wake(pos: Vector3, dir: Vector3)
	BellwetherFX.licks(pos, Vector3.yAxis - dir * 0.6, 2.3, 3, 0.7, 1.3)
	BellwetherFX.embers(pos, Vector3.yAxis - dir, 5, 22)
end

-- ------------------------------------------------------------------ running it
function BellwetherFX.step(now: number, camera: Vector3)
	eye = camera
	for i = #living, 1, -1 do
		local l = living[i]
		local age = now - l.start
		if age >= l.life then
			table.remove(living, i)
			l.done()
		else
			l.draw(math.max(age, 0), math.clamp(age / l.life, 0, 1))
		end
	end
end

function BellwetherFX.init(parent: Folder)
	folder = parent
	host = Instance.new("Part")
	plain(host)
	host.Name = "BellwetherFire"
	host.Transparency = 1
	host.Size = Vector3.one * 0.05
	host.CFrame = CFrame.identity
	host.Parent = parent
	task.spawn(function()
		local shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
		local found = shared:WaitForChild("BellwetherFxKit", 20)
		if not found then
			return
		end
		local list: { any } = found:GetDescendants()
		table.insert(list, FIREBALL)
		table.insert(list, LICK)
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
		kit = found
		-- one shell in each flame, drawn once, too small and faint to see: the first cut would otherwise be bare
		local warm = {}
		for frame = 1, FRAMES + DYING do
			for _, shape in { "Arc", "Ring", "Pillar" } do
				local p = take(shape, frame)
				if p then
					p.Transparency = 0.98
					local cam = Workspace.CurrentCamera -- in view, or the textures are not sent to the screen
					put(p, shape, if cam then cam.CFrame * CFrame.new(0, 0, -20) else CFrame.identity, Vector3.one * 0.05)
					table.insert(warm, p)
				end
			end
		end
		task.wait(1)
		for _, p in warm do
			give(p)
		end
	end)
end

return BellwetherFX
