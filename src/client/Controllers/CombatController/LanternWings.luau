--!strict
--[[
	Lantern Moth renderer (client only, purely visual). Same interface as Tendrils and
	Myriad, so CombatController can use any of the three.

	Four moth wings of thin living skin on horn ribs, built by
	blender/lantern_kit.py. Templates: ReplicatedStorage.Hollow.Combat.LanternKit
	  Fore, Hind   skinned MeshParts for the right side; ForeL, HindL are their mirror
	  attributes   FlameStrip, FlameSheet: the two fire textures

	A wing is a fan round its hinge. Its bones sit on a polar grid: a hub, then one per
	rib and station. placeWing() puts every bone on that fan, which can be narrowed
	(spread), stretched (length) and curved (bend); every pose is made of those three
	numbers and two directions.

	The pull-out runs on one clock, `age` (0 = away, AGE_FULL = finished):
	  * fire catches on the shoulder blades and runs out along each rib, the leading one first
	  * the wing unrolls inside the fire, folded and glowing, and the fan eases open
	  * the fire thins out and the skin cools
	The curves overlap from start to end, so no stage has a visible beginning.
	Putting the wings away runs the same clock backward, faster: they burn up.

	Two kinds of strike:
	  * its own moves (shared Combat/LanternMoves) flies whole wings through keyed poses
	  * a move without a keyed flight: the wing folds into a lance whose tip follows its path

	Flying (T): the wings beat to CharacterController.FlightMotion, which also leans the body.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Block = require(Shared:WaitForChild("Block"))
local Kits = require(Shared:WaitForChild("Kits"))
local LanternMoves = require(Shared:WaitForChild("LanternMoves"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local LanternGusts = require(script.Parent:WaitForChild("LanternGusts")) :: any
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))
local FlightMotion = require(script.Parent.Parent:WaitForChild("CharacterController"):WaitForChild("FlightMotion"))
local Fx = require(script.Parent:WaitForChild("Fx")) :: any

local LanternWings = {}

type Side = "R" | "L"
type Spec = {
	ribs: { number }, -- degrees from the leading rib
	stations: { number }, -- bone radii, studs
	reach: { number }, -- how far each rib runs
	hinge: Vector3, -- all in body space for the right side: x out, y up, z back
	axis: Vector3,
	chord: Vector3,
	bend: number,
	guardAxis: Vector3, -- the block
	guardChord: Vector3,
	guardBend: number,
	hover: { Vector3 }, -- flying upright: middle of the stroke, and half its swing
	cruise: { Vector3 }, -- the same stretched out flat
	late: number, -- seconds behind the leading wing, growing and striking
}

-- ---- the contract with blender/lantern_kit.py: ribs, stations and reach
local FORE: Spec = {
	ribs = { 0, 14, 29, 45, 62 },
	stations = { 1.3, 2.6, 3.9, 5.2, 6.6 },
	reach = { 6.45, 5.75, 5.25, 4.5, 3.6 },
	hinge = Vector3.new(0.34, 0.42, 0.42),
	axis = Vector3.new(0.50, 0.80, 0.42),
	chord = Vector3.new(0.80, -0.50, 0.25),
	bend = 0.045,
	guardAxis = Vector3.new(1, 0.42, 0.12),
	guardChord = Vector3.new(0, -1, 0),
	guardBend = 0.43,
	hover = { Vector3.new(0.95, 0.34, 0.14), Vector3.new(-0.12, 0.62, 0.55) },
	cruise = { Vector3.new(1, 0.20, 0.16), Vector3.new(-0.10, 0.10, 0.85) },
	late = 0,
}
local HIND: Spec = {
	ribs = { -18, 0, 16, 40 },
	stations = { 1.2, 2.4, 3.6, 5.0, 6.6 },
	reach = { 3.35, 3.7, 6.4, 3.35 },
	hinge = Vector3.new(0.30, 0.02, 0.46),
	axis = Vector3.new(0.86, -0.10, 0.50),
	chord = Vector3.new(0.10, -1, 0.10),
	bend = 0.04,
	guardAxis = Vector3.new(1, -0.28, 0.2),
	guardChord = Vector3.new(0, -1, 0),
	guardBend = 0.38,
	hover = { Vector3.new(0.80, -0.62, 0.24), Vector3.new(0.10, 0.34, 0.42) },
	cruise = { Vector3.new(0.78, -0.62, 0.20), Vector3.new(0, 0.05, 0.55) },
	late = 0.09,
}
local LEAD = 6.45 -- the leading rib, hinge to tip

-- ---- tuning
local AGE_FULL = 1.55 -- finished within MarrowLash.DRAW_TIME
local AWAY_SPEED = 2.4
local HURRY = 2 -- further, when the other form takes over
local COLD_SPEED = 9 -- an NPC attacks from cold: out before the hit frame
local RECOVER_HOLD = 0.06
local LONG_AGO = -1000 -- not -math.huge: the sine of infinity is NaN, which would lock the wings
local STRIKE_IN = 0.09 -- a keyed strike takes over from the last pose in this time
local GLOW_DAY, GLOW_NIGHT, GLOW_HOT = 0.5, 1.2, 4.5
local PALE, GLOW, RIM = Color3.fromRGB(255, 150, 164), Color3.fromRGB(255, 34, 58), Color3.fromRGB(48, 62, 255)
-- fire is kept deep: bloom at night turns anything paler into a white blob
local FIRE_PALE, FIRE, FIRE_DEEP = Color3.fromRGB(255, 66, 74), Color3.fromRGB(214, 8, 28), Color3.fromRGB(104, 8, 84)
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

type Flame = { outer: Beam, core: Beam?, a: Attachment, b: Attachment }
type Site = { at: Attachment, licks: ParticleEmitter, rib: number, along: number }
type Wing = {
	spec: Spec,
	fore: boolean,
	part: MeshPart,
	skin: SurfaceAppearance?,
	bones: { Bone },
	rest: { CFrame }, -- inverse rest pose, in the part
	turn: { CFrame }, -- undoes the bone's own angle in the fan
	angle: { number },
	radius: { number },
	rib: { number }, -- which rib a bone is on; 0 = the hub
	flames: { Flame },
	host: Part,
	sites: { Site }, -- fixed points along the ribs that the fire streams from
	embers: ParticleEmitter,
	spot: Attachment,
	slash: Trail?, -- the sheet of fire behind a striking forewing
	slashTip: Attachment,
	slashRoot: Attachment,
	owed: number, -- fractions of an ember
	glow: number,
	clear: number, -- the part's transparency, as last set
	-- the pose as last drawn
	axis: Vector3?,
	chord: Vector3,
	length: number,
	spread: number,
	bend: number,
	from: From?,
}
type Strike = { move: MarrowLash.Move, flight: LanternMoves.Flight?, beat: number, start: number, frozenFor: number, freezeUntil: number }
-- a wing's pose in body space, as it was when a strike began
type From = { strike: Strike, axis: Vector3, chord: Vector3, length: number, spread: number, bend: number }
type Rig = {
	model: Model,
	folder: Model,
	wings: { [Side]: { Wing } },
	flare: PointLight,
	lamp: PointLight,
	core: Part,
	tips: { [Side]: Vector3 },
	isPlayer: boolean,
	wantOut: boolean,
	hurry: boolean,
	predictedUntil: number,
	age: number,
	stage: number, -- pull-out events already sent
	strike: Strike?,
	blocking: boolean,
	wrap: number,
	shudderAt: number,
	sweep: Vector3, -- how far a dash drags the wings back
	phase: number,
	beats: number, -- of the flight, as last heard
	launches: number,
}
type GrowCallback = (model: Model, event: string, pos: Vector3, quick: boolean) -> ()

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
local onGrow: GrowCallback? = nil
local missing = false
local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}

-- ------------------------------------------------------------------ helpers
local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--- Quick off the mark, long soft landing; speed and acceleration both start and end at 0.
local function unfurl(x: number): number
	x = math.clamp(x, 0, 1) ^ 0.7
	return x * x * x * (x * (x * 6 - 15) + 10)
end

local function unit(v: Vector3, fallback: Vector3): Vector3
	return if v.Magnitude > 1e-3 then v.Unit else fallback
end

--- Part-way from one direction to another. Never collapses when they are opposite.
local function aimTo(a: Vector3, b: Vector3, x: number, via: Vector3): Vector3
	local m = a:Lerp(b, x)
	if m.Magnitude < 0.25 then
		m += via * 0.5
	end
	return m.Unit
end

local function kit(): Instance?
	return Shared:FindFirstChild("LanternKit")
end

-- ------------------------------------------------------------------ building
local function ghost(name: string, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Parent = parent
	return p
end

local STEPS = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.7),
	NumberSequenceKeypoint.new(0.15, 0.45),
	NumberSequenceKeypoint.new(0.7, 0.6),
	NumberSequenceKeypoint.new(1, 1),
})

local function flameBeam(name: string, host: Part, a: Attachment, b: Attachment, strip: string, colour: ColorSequence, z: number): Beam
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Attachment0, beam.Attachment1 = a, b
	beam.Texture = strip
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = 5
	beam.TextureSpeed = 1.7
	beam.Color = colour
	beam.Transparency = STEPS
	beam.LightEmission = 0.45
	beam.LightInfluence = 0
	beam.Brightness = 1
	beam.FaceCamera = true
	beam.Segments = 8
	beam.ZOffset = z
	beam.Enabled = false
	beam.Parent = host
	return beam
end

local OUTER = ColorSequence.new({
	ColorSequenceKeypoint.new(0, FIRE_PALE),
	ColorSequenceKeypoint.new(0.3, FIRE),
	ColorSequenceKeypoint.new(0.75, FIRE_DEEP),
	ColorSequenceKeypoint.new(1, RIM),
})
local CORE = ColorSequence.new(Color3.fromRGB(255, 70, 80), Color3.fromRGB(230, 16, 40))

local function buildWing(spec: Spec, fore: boolean, side: Side, folder: Model, source: Instance): Wing
	local name = if fore then "Fore" else "Hind"
	local mirrored = if side == "L" then source:FindFirstChild(name .. "L") else nil
	local part = ((mirrored or source:FindFirstChild(name)) :: MeshPart):Clone()
	part.Name = name .. side
	part.Transparency = 1
	local byName: { [string]: Bone } = {}
	for _, d in part:GetDescendants() do
		if d:IsA("Bone") then
			byName[d.Name] = d
		end
	end
	local bones: { Bone }, rest: { CFrame }, turn: { CFrame } = {}, {}, {}
	local angle: { number }, radius: { number }, rib: { number } = {}, {}, {}
	local function add(bone: Bone?, deg: number, r: number, i: number)
		if not bone then
			return -- past the paper's edge: nothing is weighted to it, so the import drops it
		end
		local cf = bone.CFrame
		local up = bone.Parent
		while up and up:IsA("Bone") do
			cf = up.CFrame * cf
			up = up.Parent
		end
		local a = math.rad(deg)
		local c, s = math.cos(a), math.sin(a)
		table.insert(bones, bone)
		table.insert(rest, cf:Inverse())
		table.insert(turn, CFrame.fromMatrix(Vector3.zero, Vector3.new(c, -s, 0), Vector3.new(s, c, 0)):Inverse())
		table.insert(angle, a)
		table.insert(radius, r)
		table.insert(rib, i)
	end
	add(byName.b00, 0, 0, 0)
	for i, deg in spec.ribs do
		for k, r in spec.stations do
			add(byName[`b{i}{k}`], deg, r, i)
		end
	end
	part.Parent = folder

	local host = ghost("Fire" .. name .. side, folder)
	local strip, sheet = source:GetAttribute("FlameStrip") :: string, source:GetAttribute("FlameSheet") :: string
	local flames: { Flame } = {}
	for i in spec.ribs do
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Parent, b.Parent = host, host
		flames[i] = {
			a = a,
			b = b,
			outer = flameBeam("Tongue", host, a, b, strip, OUTER, 0),
			core = if i % 2 == 1 then flameBeam("Core", host, a, b, strip, CORE, 0.1) else nil,
		}
	end
	local spot = Instance.new("Attachment")
	spot.Parent = host
	local sites: { Site } = {}
	for i in spec.ribs do
		for n, along in (if i % 2 == 1 then { 0.3, 0.62, 0.92 } else { 0.46, 0.8 }) do
			local at = Instance.new("Attachment")
			at.Parent = host
			local licks = Instance.new("ParticleEmitter")
			licks.Name = "Licks"
			licks.Texture = sheet
			licks.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
			licks.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
			licks.FlipbookStartRandom = false
			pcall(function()
				(licks :: any).FlipbookBlendFrames = true
			end)
			licks.Lifetime = NumberRange.new(0.4, 0.75)
			licks.Speed = NumberRange.new(0.4, 1.8)
			licks.SpreadAngle = Vector2.new(32, 32)
			licks.EmissionDirection = Enum.NormalId.Top
			licks.Acceleration = Vector3.new(0, 4, 0)
			licks.Drag = 1.2
			licks.Rotation = NumberRange.new(-24, 24)
			licks.RotSpeed = NumberRange.new(-40, 40)
			local big = 1.05 - 0.12 * n
			licks.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.9 * big, 0.2),
				NumberSequenceKeypoint.new(0.35, 2.3 * big, 0.6),
				NumberSequenceKeypoint.new(1, 2.7 * big, 0.5),
			})
			licks.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.2, 0.25),
				NumberSequenceKeypoint.new(0.6, 0.4),
				NumberSequenceKeypoint.new(1, 1),
			})
			licks.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, FIRE_PALE), ColorSequenceKeypoint.new(0.3, FIRE), ColorSequenceKeypoint.new(0.7, FIRE_DEEP), ColorSequenceKeypoint.new(1, RIM) })
			licks.LightEmission, licks.LightInfluence, licks.Brightness = 0.35, 0, 0.9
			licks.Rate = 0
			licks.Parent = at
			table.insert(sites, { at = at, licks = licks, rib = i, along = along })
		end
	end
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Texture = SPARK
	embers.Lifetime = NumberRange.new(0.6, 1.4)
	embers.Speed = NumberRange.new(1, 5)
	embers.SpreadAngle = Vector2.new(70, 70)
	embers.Acceleration = Vector3.new(0, 3, 0)
	embers.Drag = 1.5
	embers.Size = NumberSequence.new(0.16, 0)
	embers.Color = ColorSequence.new(PALE, GLOW)
	embers.LightEmission, embers.LightInfluence = 1, 0
	embers.Rate = 0
	embers.Parent = spot
	local slashTip, slashRoot = Instance.new("Attachment"), Instance.new("Attachment")
	slashTip.Parent, slashRoot.Parent = host, host
	local slash: Trail? = nil
	if fore then
		local trail = Instance.new("Trail")
		trail.Name = "Slash"
		trail.Attachment0, trail.Attachment1 = slashTip, slashRoot
		trail.Texture = strip
		trail.TextureMode = Enum.TextureMode.Wrap
		trail.TextureLength = 9
		trail.Color = OUTER
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.25), NumberSequenceKeypoint.new(1, 1) })
		trail.WidthScale = NumberSequence.new(1, 0.45)
		trail.Lifetime = 0.24
		trail.MinLength = 0.05
		trail.LightEmission, trail.LightInfluence, trail.Brightness = 0.4, 0, 1.2
		trail.Enabled = false
		trail.Parent = host
		slash = trail
	end
	return {
		spec = spec, fore = fore, part = part, skin = part:FindFirstChildOfClass("SurfaceAppearance"),
		bones = bones, rest = rest, turn = turn, angle = angle, radius = radius, rib = rib,
		flames = flames, host = host, sites = sites, embers = embers, spot = spot, slash = slash, slashTip = slashTip, slashRoot = slashRoot, owed = 0, glow = -1, clear = 1,
		axis = nil, chord = Vector3.yAxis, length = 1, spread = 1, bend = 0,
	}
end

local function getRig(model: Model): Rig?
	local existing = rigs[model]
	if existing then
		return existing
	end
	local source = kit()
	if not source or not source:FindFirstChild("Fore") or not source:FindFirstChild("Hind") then
		if not missing then
			missing = true
			warn("[Hollow] LanternKit templates missing; the Lantern Moth has no wings to show")
		end
		return nil
	end
	local folder = Instance.new("Model")
	folder.Name = "Lantern_" .. model.Name
	local core = ghost("Core", folder)
	local flare = Instance.new("PointLight") -- the fire itself, by day too
	flare.Name = "Flare"
	flare.Color = GLOW
	flare.Range = 16
	flare.Brightness = 0
	flare.Enabled = false
	flare.Parent = core
	local lamp = Instance.new("PointLight") -- paper lit from inside; night only, through HollowDayNight
	lamp.Name = "Lamp"
	lamp.Color = Color3.fromRGB(226, 70, 96)
	lamp.Range = 11
	lamp.Brightness = 0
	lamp.Parent = core
	CollectionService:AddTag(lamp, "HollowNightLight")
	local rig: Rig = {
		model = model,
		folder = folder,
		wings = {
			R = { buildWing(FORE, true, "R", folder, source), buildWing(HIND, false, "R", folder, source) },
			L = { buildWing(FORE, true, "L", folder, source), buildWing(HIND, false, "L", folder, source) },
		},
		flare = flare, lamp = lamp, core = core, tips = {},
		isPlayer = Players:GetPlayerFromCharacter(model) ~= nil,
		wantOut = false, hurry = false, predictedUntil = 0, age = 0, stage = 0,
		strike = nil, blocking = false, wrap = 0, shudderAt = LONG_AGO, sweep = Vector3.zero,
		phase = math.random() * 10,
		beats = 0, launches = 0,
	}
	rigs[model] = rig
	model.Destroying:Once(function()
		folder:Destroy()
		rigs[model] = nil
	end)
	return rig
end

-- ------------------------------------------------------------------ posing
local grown: { number } = {} -- 0..1 per rib, for the wing being drawn
local burnt: { number } = {} -- how far the fire reaches along each rib

--- A point of the fan: position from the hinge, the direction outward and across there.
local function fanPoint(w: Wing, axis: Vector3, chord: Vector3, normal: Vector3, a: number, r: number): (Vector3, Vector3, Vector3)
	local th = a * w.spread
	local c, s = math.cos(th), math.sin(th)
	local d = axis * c + chord * s
	local across = chord * c - axis * s
	local phi = w.bend * r
	if math.abs(phi) < 1e-4 then
		return d * r, d, across
	end
	local cp, sp = math.cos(phi), math.sin(phi)
	return d * (sp / w.bend) + normal * ((1 - cp) / w.bend), d * cp + normal * sp, across
end

local function light(w: Wing, strength: number)
	strength = math.round(strength * 25) / 25
	if w.glow ~= strength and w.skin then
		w.glow = strength
		w.skin.EmissiveStrength = strength
	end
end

local function drawFlames(w: Wing, axis: Vector3, chord: Vector3, normal: Vector3, heat: number, edge: number, clock: number, dt: number)
	-- heat: the pull-out's fire; edge: fire on the leading ribs of a striking wing
	for i, f in w.flames do
		local power = math.max(heat, if i <= 2 then edge else edge * 0.35)
		local on = power > 0.03 and burnt[i] > 0.02
		if f.outer.Enabled ~= on then
			f.outer.Enabled = on
			if f.core then
				f.core.Enabled = on
			end
		end
		if on then
			local flick = 1 + 0.22 * math.noise(clock * 9, i * 3.7, w.part.Size.X)
			local len = w.spec.reach[i] * burnt[i] * w.length * flick
			local a = math.rad(w.spec.ribs[i])
			local p0, d0 = fanPoint(w, axis, chord, normal, a, 0.15)
			local p1, d1 = fanPoint(w, axis, chord, normal, a, math.max(len, 0.2))
			f.a.CFrame = CFrame.fromMatrix(p0, d0, normal)
			f.b.CFrame = CFrame.fromMatrix(p1, d1, normal)
			f.outer.CurveSize0, f.outer.CurveSize1 = len / 3, len / 3
			f.outer.Width0 = 0.5 * power
			f.outer.Width1 = (1.1 + 0.32 * len) * power * flick
			if f.core then
				f.core.CurveSize0, f.core.CurveSize1 = len / 3, len / 3
				f.core.Width0 = 0.3 * power
				f.core.Width1 = (0.35 + 0.12 * len) * power
			end
		end
	end
	-- the fire streams from points that ride out along the ribs with the burning front
	for _, site in w.sites do
		local i = site.rib
		local power = math.max(heat, edge * (if i <= 2 then 0.45 else 0.12)) -- thin on strikes, so the target stays visible
		local front = burnt[i]
		local rate = if power > 0.02 and front > 0.04 then 22 * power * math.min(front * 1.6, 1) else 0
		site.licks.Rate = rate
		if rate > 0 then
			site.at.Position = fanPoint(w, axis, chord, normal, math.rad(w.spec.ribs[i]), w.spec.reach[i] * w.length * front * site.along)
		end
	end
	w.owed = math.min(w.owed + (34 * heat + 14 * edge + (if heat < 0.02 then 1.2 else 0)) * dt, 1.5)
	if w.owed >= 1 then
		w.owed -= 1
		local i = math.random(#w.flames)
		if burnt[i] > 0.05 then
			w.spot.Position = fanPoint(w, axis, chord, normal, math.rad(w.spec.ribs[i]), w.spec.reach[i] * w.length * burnt[i] * (0.35 + 0.65 * math.random()))
			w.embers:Emit(1)
		end
	end
end

--- Puts every bone of a wing on its fan and draws its fire.
local function placeWing(w: Wing, hinge: Vector3, forward: Vector3, hand: number?, solid: number, heat: number, edge: number, glow: number, clock: number, dt: number)
	local axis = w.axis :: Vector3
	local chord = unit(w.chord - axis * w.chord:Dot(axis), axis:Cross(forward))
	local normal = axis:Cross(chord)
	if hand then
		normal *= hand -- in a keyed strike a wing keeps its own front, wherever it turns
	elseif normal:Dot(forward) < 0 then
		normal = -normal -- a wing always curves toward the front
	end
	-- the part sits at mid-wing so it is never culled while its tips are in view
	local origin = hinge + axis * 2.5
	table.insert(bulkParts, w.part)
	table.insert(bulkCFrames, CFrame.new(origin))
	table.insert(bulkParts, w.host)
	table.insert(bulkCFrames, CFrame.new(hinge))
	local offset = hinge - origin
	local any = false
	for n, bone in w.bones do
		local i = w.rib[n]
		-- the root of a rib leads and its tip trails, so it unrolls instead of scaling up
		local out = if i == 0 then 1 else grown[i] ^ (0.75 + 0.5 * w.radius[n] / LEAD)
		any = any or (i > 0 and out > 0.02)
		local p, along, across = fanPoint(w, axis, chord, normal, w.angle[n], w.radius[n] * w.length * out)
		bone.Transform = w.rest[n] * (CFrame.fromMatrix(p + offset, across, along) * w.turn[n])
	end
	local clear = if any then math.round((1 - solid) * 50) / 50 else 1
	if w.clear ~= clear then
		w.clear = clear
		w.part.Transparency = clear
	end
	light(w, glow)
	drawFlames(w, axis, chord, normal, heat, edge, clock, dt)
	local slash = w.slash
	if slash then
		w.slashTip.Position = fanPoint(w, axis, chord, normal, 0, LEAD * w.length)
		w.slashRoot.Position = fanPoint(w, axis, chord, normal, 0, LEAD * w.length * 0.45)
		slash.Enabled = edge > 0.35
	end
end

--- Where a strike holds the leading rib: tip in root space, and how much it counts (0..1).
local function strikeAt(strike: Strike, side: Side, late: number, clock: number): (Vector3?, Vector3, number)
	local path = strike.move.tendrils[side]
	if not path then
		return nil, Vector3.zero, 0
	end
	local lt = clock - strike.start - strike.frozenFor - late
	local tip = Tendrils.samplePath(path, lt)
	local before = Tendrils.samplePath(path, lt - 0.025)
	local move = strike.move
	local holdEnd = move.hitAt + RECOVER_HOLD
	local back = smooth((lt - holdEnd) / math.max(move.endAt - late - holdEnd, 0.05))
	return tip, tip - before, smooth(lt / 0.08) * (1 - back)
end

--- A keyed strike: moves the wing from where it was through its keys, then home.
--- Returns the pose to draw and how much the edge burns.
local function fly(w: Wing, strike: Strike, flight: LanternMoves.Flight, side: Side, tcf: CFrame, clock: number, axis: Vector3, chord: Vector3, length: number, spread: number, bend: number): (Vector3, Vector3, number, number, number, number)
	local s = if side == "R" then 1 else -1
	local track = if w.fore then flight.fore else flight.hind
	if side == "L" then
		track = (if w.fore then flight.foreL else flight.hindL) or track
	end
	local lt = clock - strike.start - strike.frozenFor
	local from = w.from
	if not from or from.strike ~= strike then
		from = {
			strike = strike,
			axis = tcf:VectorToObjectSpace(w.axis or axis),
			chord = tcf:VectorToObjectSpace(w.chord),
			length = w.length, spread = w.spread, bend = w.bend,
		}
		w.from = from
	end
	local start = from :: From
	local mirror = Vector3.new(s, 1, 1)
	local shape = Tendrils.samplePath(track.shape, lt)
	local x = smooth(lt / STRIKE_IN)
	local back = smooth((lt - flight.backAt) / math.max(strike.move.endAt - flight.backAt, 0.05))
	local up = tcf.UpVector
	local function mix(first: Vector3, path: { MarrowLash.Waypoint }, home: Vector3): Vector3
		local key = (Tendrils.samplePath(path, lt) * mirror).Unit
		return aimTo(tcf:VectorToWorldSpace(aimTo(first.Unit, key, x, Vector3.yAxis)), home.Unit, back, up)
	end
	local function blend(first: number, key: number, home: number): number
		local v = first + (key - first) * x
		return v + (home - v) * back
	end
	return mix(start.axis, track.axis, axis), mix(start.chord, track.chord, chord),
		blend(start.length, shape.X, length), blend(start.spread, shape.Y, spread), blend(start.bend, shape.Z, bend),
		math.clamp(Tendrils.samplePath(track.fire, lt).X, 0, 1) * x * (1 - back)
end

local function updateWing(rig: Rig, w: Wing, side: Side, root: BasePart, torso: BasePart, air: FlightMotion.Motion?, clock: number, dt: number, night: boolean)
	local s = if side == "R" then 1 else -1
	local spec = w.spec
	local tcf = torso.CFrame
	local function body(v: Vector3): Vector3
		return tcf:VectorToWorldSpace(Vector3.new(v.X * s, v.Y, v.Z))
	end
	local forward, up = tcf.LookVector, tcf.UpVector
	local hinge = tcf:PointToWorldSpace(Vector3.new(spec.hinge.X * s, spec.hinge.Y, spec.hinge.Z))
	local age = rig.age - spec.late

	-- 1. rest: a slow beat, the two sides a little out of step, with a shiver now and then
	local t = clock * 1.6 + rig.phase + s * 0.35 - spec.late * 6
	local beat = math.sin(t + 0.35 * math.sin(t * 0.7))
	local shiver = math.max(0, math.sin(clock * 0.43 + rig.phase)) ^ 24 * math.sin(clock * 38) * 0.05
	local swing = 0.15 * beat + shiver
	local axis = unit(body(spec.axis + Vector3.new(-0.35 * swing, 0.1 * swing, swing)) + rig.sweep, up)
	local chord = body(spec.chord + Vector3.new(0, 0, 0.9 * swing))
	local length, spread = 1, 1 + 0.025 * beat
	local bend = spec.bend - 0.035 * math.cos(t)

	-- flying: whole wings beat round the body. The leading rib goes first and the rest of the wing
	-- trails it, tips last, so each stroke rolls through like cloth pushing air
	local edge = 0
	if air then
		local angle = air.angle - spec.late * 6
		local at, push = math.cos(angle), math.sin(angle) -- 1 wings up; above 0 on the way down
		local flatOut = math.clamp(air.pitch / 68, 0, 1)
		local middle = spec.hover[1]:Lerp(spec.cruise[1], flatOut)
		local reach = spec.hover[2]:Lerp(spec.cruise[2], flatOut)
		middle += Vector3.new(0, 0, 0.22 * air.glide + 0.012 * math.sin(clock * 17 + s) * air.glide) -- held in a V
		local x = smooth(air.w)
		axis = aimTo(axis, unit(body(middle + reach * at * air.power), up), x, body(Vector3.xAxis))
		chord = chord:Lerp(body(Vector3.new(0.05, -1, 0.10) + reach * 0.6 * push * air.power), x)
		length += (1.12 - length) * x
		spread += (1.08 + 0.10 * push * air.power - spread) * x -- wide to push, narrower coming back
		bend += (0.015 - 0.075 * push * air.power - bend) * x
		edge = x * (0.08 + 0.24 * math.max(push, 0) * air.power + 0.3 * air.rush) -- the tips burn as they push
	end

	-- 2. the block: both pairs close round the body like shutters
	if rig.wrap > 0 then
		local x = smooth(rig.wrap)
		local jolt = math.exp(-(clock - rig.shudderAt) * 9) * math.sin((clock - rig.shudderAt) * 60) * 0.06
		axis = aimTo(axis, unit(body(spec.guardAxis), up), x, body(Vector3.xAxis))
		chord = chord:Lerp(body(spec.guardChord), x)
		length += ((if w.fore then 0.92 else 0.8) - length) * x
		bend += (spec.guardBend + jolt - bend) * x
	end

	-- 3. a strike: keyed flight, or else the wing folds into a blade, edge first
	local strike = rig.strike
	local flight = strike and strike.flight
	if strike and flight then
		-- turns with the body but does not lean with it
		local level = CFrame.lookAlong(Vector3.zero, unit(forward * Vector3.new(1, 0, 1), root.CFrame.LookVector))
		axis, chord, length, spread, bend, edge = fly(w, strike, flight, side, level, clock, axis, chord, length, spread, bend)
	elseif strike then
		local tip, vel, weight = strikeAt(strike, side, if w.fore then 0 else 0.035, clock)
		if tip and weight > 0 then
			local pin = strike.move.pull ~= nil
			local to = root.CFrame:PointToWorldSpace(tip) - hinge
			local share = if w.fore then weight else weight * 0.85
			local aim = unit(to, axis)
			axis = aimTo(axis, aim, share, body(Vector3.xAxis))
			local trail = -root.CFrame:VectorToWorldSpace(vel)
			trail -= aim * trail:Dot(aim)
			if trail.Magnitude > 0.05 and not pin then
				chord = chord.Unit:Lerp(trail.Unit, share)
			end
			length += (to.Magnitude / LEAD * (if w.fore then 1 else 0.82) - length) * share
			spread += ((if pin then 0.12 else 0.5) - spread) * share
			bend *= 1 - share
			edge = math.max(edge, share)
		end
	end

	-- 4. growing: folded and pointing up out of the back at first, then the fan opens
	-- every curve overlaps the next, so there is no moment where one stage ends and another starts
	local open = unfurl((age - 0.22) / 1.2)
	if open < 1 then
		local bud = unit(body(if w.fore then Vector3.new(0.22, 0.75, 0.62) else Vector3.new(0.45, 0.1, 0.9)), up)
		local x = math.max(open, edge)
		axis = aimTo(bud, axis, x, up)
		spread *= 0.22 + 0.78 * x
		bend += 0.20 * (1 - x) -- curled forward like a new leaf
	end
	for i in spec.ribs do
		local start = (i - 1) * 0.045
		burnt[i] = unfurl((age - start) / 0.95) * (1 + 0.06 * (1 - open))
		grown[i] = unfurl((age - 0.06 - start) / 1.02)
	end
	local solid = smooth((age - 0.1) / 0.3)
	local heat = smooth(age / 0.3) * (1 - smooth((age - 0.7) / 0.75))
	local hot = 1 - smooth((age - 0.35) / 1.05)

	-- 5. ease toward it all, so chained moves and hand-offs never snap
	local last = w.axis
	if last and not flight then -- a keyed strike already starts from the last pose
		local k = 1 - math.exp(-dt * (if edge > 0 then 60 else 14))
		w.axis = aimTo(last, axis, k, up)
		w.chord = w.chord:Lerp(chord.Unit, k)
		w.length += (length - w.length) * k
		w.spread += (spread - w.spread) * k
		w.bend += (bend - w.bend) * k
	else
		w.axis, w.chord, w.length, w.spread, w.bend = axis, chord.Unit, length, spread, bend
	end
	local glow = (if night then GLOW_NIGHT else GLOW_DAY) * (1 + 0.12 * beat) + 1.4 * edge
	placeWing(w, hinge, forward, if flight then s else nil, solid, heat, edge, glow + (GLOW_HOT - glow) * hot, clock, dt)
	if w.fore then
		rig.tips[side] = hinge + (w.axis :: Vector3) * (LEAD * w.length * grown[1])
	end
end

--- The sound and sparks of each downstroke, and the blast of a take-off.
local function flightBeat(rig: Rig, root: BasePart, air: FlightMotion.Motion)
	if rig.launches ~= air.launches then
		rig.launches = air.launches
		local source = kit()
		local sheet = source and source:GetAttribute("FlameSheet")
		if type(sheet) == "string" then
			LanternGusts.launch(root.Position, sheet)
		end
	end
	if rig.beats ~= air.beats then
		rig.beats = air.beats
		Fx.sound("wingbeat", root, 0.7 + 0.5 * math.max(air.power - 0.8, 0))
		for _, pair in rig.wings do
			for _, w in pair do
				w.spot.Position = (w.axis or Vector3.yAxis) * (LEAD * w.length * 0.8)
				w.embers:Emit(2)
			end
		end
	end
end

-- ------------------------------------------------------------------ every frame
local lastClock = os.clock()
local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	lastClock = clock
	local ct = Lighting.ClockTime
	local night = ct >= 18 or ct < 6.3
	table.clear(bulkParts)
	table.clear(bulkCFrames)
	for model, rig in rigs do
		if not model.Parent then
			rig.folder:Destroy()
			rigs[model] = nil
			continue
		end
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local torso = (model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")) :: BasePart?
		local hum = model:FindFirstChildOfClass("Humanoid")
		local strike = rig.strike
		if strike then
			Tendrils.advanceHitstop(strike, clock, dt)
			local lt = clock - strike.start - strike.frozenFor
			local beat = strike.flight and strike.flight.beats[strike.beat]
			if beat and lt >= beat.at and root then
				strike.beat += 1
				local source = kit()
				local sheet = source and source:GetAttribute("FlameSheet")
				if type(sheet) == "string" then
					LanternGusts[beat.kind](root.CFrame, sheet)
				end
			end
			if lt > strike.move.endAt then
				rig.strike = nil
			end
		end
		local want = hum ~= nil and hum.Health > 0 and (rig.wantOut or clock < rig.predictedUntil)
		if not root or not torso then
			rig.age = 0
		elseif want then
			rig.hurry = false
			local quick = rig.strike ~= nil and not rig.isPlayer
			rig.age = math.min(rig.age + dt * (if quick then COLD_SPEED else 1), AGE_FULL)
			for i, beat in { { 0, "swell" }, { 0.24, "tear" }, { 0.62, "spread" } } :: { any } do
				if rig.stage < i and rig.age >= beat[1] then
					rig.stage = i
					if onGrow then
						onGrow(model, beat[2], torso.Position - torso.CFrame.LookVector * 0.6, quick)
					end
				end
			end
		elseif rig.age > 0 then
			if rig.stage > 0 then
				rig.stage = 0
				if onGrow then
					onGrow(model, "retract", torso.Position - torso.CFrame.LookVector * 0.6, false)
				end
			end
			rig.age = math.max(rig.age - dt * AWAY_SPEED * (if rig.hurry then HURRY else 1), 0)
		end
		if rig.age <= 0 or not root or not torso then
			if rig.folder.Parent then
				rig.folder.Parent = nil
				for _, pair in rig.wings do
					for _, w in pair do
						w.axis = nil -- start afresh next time
					end
				end
			end
			continue
		end
		if not rig.folder.Parent then
			rig.folder.Parent = fxFolder
		end
		local held = rig.blocking and not rig.strike
		rig.wrap = math.clamp(rig.wrap + dt * (if held then 1 / Block.CLOSE_TIME else -1 / (if rig.strike then 0.1 else Block.OPEN_TIME)), 0, 1)
		local flat = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		local rush = math.clamp((flat.Magnitude - 14) / 45, 0, 1)
		local air = FlightMotion.of(model, root)
		if air then
			rush *= 1 - air.w -- the beat already leans into the speed
			flightBeat(rig, root, air)
		end
		local drag = if rush > 0 then -flat.Unit * rush * 1.3 else Vector3.zero
		rig.sweep = rig.sweep:Lerp(drag, 1 - math.exp(-dt * (if rush > 0 then 16 else 5)))
		for side, pair in rig.wings do
			for _, w in pair do
				updateWing(rig, w, side, root, torso, air, clock, dt, night)
			end
		end
		local fire = smooth(rig.age / 0.35) * (1 - smooth((rig.age - 0.75) / 0.75)) + (if rig.strike then 0.35 else 0)
		rig.flare.Enabled = fire > 0.02
		rig.flare.Brightness = 1.3 * fire * (1 + 0.25 * math.noise(clock * 11, rig.phase))
		rig.lamp.Brightness = 0.9 * smooth((rig.age - 0.6) / 0.8)
		table.insert(bulkParts, rig.core)
		table.insert(bulkCFrames, torso.CFrame * CFrame.new(0, 0.8, 1.6))
	end
	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ------------------------------------------------------------------ API
--- A texture is only uploaded to the GPU when something on screen first uses it, and
--- until then a beam draws as a flat wedge. Two specks in front of the camera do that
--- early; they stay, so the textures are never dropped again.
local function warmUp(source: Instance)
	local host = ghost("Warm", fxFolder)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	b.Position = Vector3.new(0.05, 0, 0)
	a.Parent, b.Parent = host, host
	for _, name in { "FlameStrip", "FlameSheet" } do
		local beam = flameBeam(name, host, a, b, source:GetAttribute(name) :: string, CORE, 0)
		beam.Width0, beam.Width1 = 0.02, 0.02
		beam.Transparency = NumberSequence.new(0.9)
		beam.Enabled = true
	end
	for _ = 1, 120 do
		local camera = Workspace.CurrentCamera
		if camera then
			host.CFrame = camera.CFrame * CFrame.new(0, 0, -12)
		end
		RunService.RenderStepped:Wait()
	end
end

function LanternWings.init(folder: Folder, growCallback: GrowCallback)
	fxFolder = folder
	onGrow = growCallback
	RunService:BindToRenderStep("HollowLanternWings", Enum.RenderPriority.Character.Value + 4, step)
	task.spawn(function()
		local source = Shared:WaitForChild("LanternKit", 20)
		if source then
			local load: { any } = source:GetDescendants()
			table.insert(load, source:GetAttribute("FlameStrip"))
			table.insert(load, source:GetAttribute("FlameSheet"))
			pcall(function()
				ContentProvider:PreloadAsync(load)
			end)
			warmUp(source)
		end
	end)
end

--- Server state (attribute MarrowOut) for any character in this form.
function LanternWings.setOut(model: Model, out: boolean)
	local rig = if out then getRig(model) else rigs[model]
	if rig then
		rig.wantOut = out
		if not out then
			rig.blocking = false
			rig.predictedUntil = 0
			rig.strike = nil
		end
	end
end

--- Put the wings away at once (the character switched to another form).
function LanternWings.hide(model: Model)
	local rig = rigs[model]
	if rig then
		LanternWings.setOut(model, false)
		rig.hurry = true
	end
end

--- The held block (F).
function LanternWings.block(model: Model, on: boolean)
	local rig = if on then getRig(model) else rigs[model]
	if rig then
		rig.blocking = on
		if on then
			rig.strike = nil
			rig.shudderAt = LONG_AGO
		end
	end
end

--- A hit landed on the closed wings.
function LanternWings.shudder(model: Model)
	local rig = rigs[model]
	if rig then
		rig.shudderAt = os.clock()
	end
end

function LanternWings.strike(model: Model, moveId: string)
	local move = Kits.find(moveId)
	local rig = if move then getRig(model) else nil
	if not rig then
		return
	end
	local now = os.clock()
	rig.strike = { move = move, flight = LanternMoves.Flight[moveId], beat = 1, start = now, frozenFor = 0, freezeUntil = 0 }
	if not rig.isPlayer then
		rig.predictedUntil = now + MarrowLash.MARROW_LINGER
	end
end

--- Parried, or its owner was hit: the wings ease back from where they are.
function LanternWings.deflect(model: Model)
	local rig = rigs[model]
	if rig then
		rig.strike = nil
	end
end

function LanternWings.freeze(model: Model, duration: number)
	local rig = rigs[model]
	local strike = rig and rig.strike
	if strike then
		strike.freezeUntil = math.max(strike.freezeUntil, os.clock() + duration)
	end
end

--- World position of the leading tip, for the swing trails.
function LanternWings.tip(model: Model, side: Side): Vector3?
	local rig = rigs[model]
	return if rig and rig.age > 0 then rig.tips[side] else nil
end

return LanternWings
