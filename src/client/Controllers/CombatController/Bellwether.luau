--!strict
--[[
	Bellwether: the Chimera kagune (client only, purely visual).

	Two kinds of limb grow from one back. A pair of huge horned gauntlets is worn on the user's own
	arms: plates of black glass and gold over molten cracks, a bone fist, and a ram's horn coiled on each side. A thin
	stem of muscle joins each one to its shoulder blade. Below them hangs one long scaled serpent,
	crested and horned, which is simply a tail until Devour throws it forward.
	Our own design; the parts are Blender meshes (blender/bellwether_kit.py) with a sculpted
	surface baked to colour, normal, roughness and glow maps (blender/bellwether_surface.py).
	Their MeshParts live in ReplicatedStorage.Hollow.Combat.BellwetherKit.

	It burns: molten light is pumped down the stems into the fists and along the tail, fire licks off
	the points of the horns, and a wind-up heats the whole gauntlet until the hit lets it go. The
	burning cuts, rings, pillars, explosions and scorched road are BellwetherFX.

	The gauntlets are fixed to the forearms, so the body poses (shared Combat/Poses) are the attacks,
	and the stance held here (Poses.stance) keeps the arms bent under the weight. The tail is Myriad's
	chain of fixed links (see the notes there), tuned heavier: it trails a turn further and swings
	against the turn of the chest in a punch. Its jaw opens for a bite (BellwetherMoves.BITES).

	Rendering: anchored MeshParts placed with one Workspace:BulkMoveTo per frame; sizes change
	only while growing, reaching or hitting.

	API mirrors the other forms: init, setOut, hide, strike, freeze, deflect, block, shudder, tip.
	The moves themselves are data in shared Combat/BellwetherMoves.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local BellwetherMoves = require(Shared:WaitForChild("BellwetherMoves"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Poses = require(Shared:WaitForChild("Poses"))
local Fx = require(script.Parent:WaitForChild("Fx"))
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))
local Fire = require(script.Parent:WaitForChild("BellwetherFX"))

local Bellwether = {}

type Side = "R" | "L" | "Low"

-- ------------------------------------------------------------------ tuning
-- Overall size of the whole kagune: 1 is the large build, smaller keeps the
-- screen clear in fights. Visual only; hit range, damage and timing never change.
local KAGUNE_SIZE = 0.8

-- The pull-out, in seconds. The back swells, then each limb in turn tears through the skin. A stem
-- runs down to its arm and the gauntlet closes over it from the elbow to the fist; the tail slides
-- out in three heaves while it uncurls, and its crest opens last.
local SWELL_TIME = 0.24 -- the bulge before the first one breaks out
local TEAR_AT = { 0.24, 0.38, 0.5 } -- when each breaks the skin: right arm, left arm, tail
local STEM_TIME, TAIL_TIME = 0.4, 0.95 -- wound to full length
local STEM_ARMOUR_FROM, TAIL_ARMOUR_FROM = 0.8, 0.3 -- how far out (0..1) it is when its armour starts
local ARMOUR_TIME = 0.8
-- attacking before it is out: a striking limb must be whole by the hit
local STRIKE_SLIDE_TIME, STRIKE_ARMOUR_TIME = 0.12, 0.2
local RUSH = 1.8 -- how much faster the others finish once a fight has started
local RETRACT_ARMOUR_TIME, RETRACT_SLIDE_TIME = 0.3, 0.6
local CURL = math.rad(230) -- how tightly a new arm is rolled up toward its spear
local STRAND_SNAP = 3.2 -- studs a strand of flesh stretches before it lets go
local STRANDS, STRAND_LINKS = 3, 5 -- per arm
local LUMP_COLOR = Color3.fromRGB(40, 24, 22)

-- the gauntlets. Sizes are for the slim R15 forearm and grow with a thicker one
local GAUNT_WIDTH, GAUNT_LENGTH = 0.94, 0.83
local GAUNT_LIFT = 0.12 -- studs its wrist sits above the user's own, along the forearm
local CUFF_END = 1.36 -- from its wrist back to the rim of the cuff (Blender units)
local KNUCKLES = Vector3.new(0, 1.62, 0.1) -- what hits (Blender axes)
local SOCKET = Vector3.new(0.34, -0.98, 0.62) -- where the stem goes in, behind the elbow (right arm)
local FOREARM = Vector3.new(0.7, 1.1, 0.85) -- the limb all this was fitted on
local PUNCH_SWELL = 0.13 -- how much bigger a fist looks for the moment it lands
local STEM_LINKS, STEM_WIDTH = 9, 0.38
local STEM_RINGS = { 0.3, 0.52, 0.74 } -- where a ring of bone sits along it

-- the fire
local MOLTEN = {
	hot = Color3.fromRGB(255, 146, 44),
	lit = Color3.fromRGB(255, 104, 14),
	deep = Color3.fromRGB(150, 26, 6),
}
Bellwether.GLOW = MOLTEN.lit
-- what burns on a gauntlet: the points of both horns and of the elbow spike (Blender axes, right arm)
local BURNS = { Vector3.new(1.22, 0.16, 0.05), Vector3.new(-1.22, 0.16, 0.05), Vector3.new(0, -2.2, 0.96) }
local HEAT_UP, HEAT_DOWN = 9, 3.2 -- how fast a wind-up heats a fist and how fast it cools (1/s)
local FIRE_RANGE = 130 -- studs from the camera at which it stops burning
local GLOW_STEP = 0.2 -- light changes in steps this big, so few surfaces change in one frame

local TAIL_COUNTER = 0.9 -- how much of the chest's turn the tail swings against

-- turning: how fast each link catches up with the body's heading (rad/s of a
-- critically damped filter) at the root and at the spear, and the most it trails
local TURN_RATE_ROOT, TURN_RATE_TIP = 28, 10
local TURN_LAG_MAX = math.rad(48)

-- attacks
local STRIKE_BLEND = 0.1 -- seconds from the current pose onto the strike path
local CARRY_THROUGH = 0.08 -- seconds of path the tip still travels after contact, slowing to a stop
local WHIP_DELAY = 0.03 -- the middle of the tail trails the tip by this much
local RECOVER_HOLD, RECOVER_HOLD_HEAVY = 0.1, 0.24 -- from contact to the start of the return
local RECOVER_TIME, RECOVER_TIME_HEAVY = 0.6, 0.8 -- the return itself, per link
local RECOVER_STAGGER = 0.1 -- the spear starts back this much later than the root
local DASH_BEND = 1.1 -- how hard a dash bends the tips back, against a link's own direction of 1
local DEFLECT_CATCH, DEFLECT_TIME = 0.06, 0.28 -- a parried strike: held on the guard, then thrown back
local ROLL_RATE = 14 -- how fast a plate's back settles to its aligned direction

-- the tail's jaw, in radians
local JAW_REST, JAW_BREATH, JAW_WIDE = math.rad(7), math.rad(5), math.rad(58)
local JAW_SNAP = 0.045 -- seconds it takes to shut

local KIT_TINT = Color3.fromRGB(74, 70, 58) -- seen until the textures load

--[[ Blender kit (blender/bellwether_kit.py, 1 unit = 1 stud). Each piece points along
	Blender +Y, dorsal +Z, right +X. Roblox imports it turned 180 degrees about Y, so a
	piece's MeshPart frame is (X = -right, Y = up, Z = forward).
	center: bounding-box centre relative to the Blender origin (MeshPart space)
	size:   bounding-box size at scale 1
	glow:   how hard its glowing parts shine by day and by night (nil = it has none) ]]
type KitDef = { center: Vector3, size: Vector3, glow: { number }? }
local KIT: { [string]: KitDef } = {
	GauntR = { center = Vector3.new(-0.0007, 0.0832, -0.1686), size = Vector3.new(2.5185, 2.0991, 4.3191), glow = { 1.6, 3 } },
	GauntL = { center = Vector3.new(0.0007, 0.0832, -0.1686), size = Vector3.new(2.5185, 2.0991, 4.3191), glow = { 1.6, 3 } }, -- the right one mirrored
	Plate = { center = Vector3.new(0, 0.1242, -0.0600), size = Vector3.new(1.2353, 0.9911, 1.2187), glow = { 1.5, 3 } },
	Head = { center = Vector3.new(0.0010, 0.0584, 0.6219), size = Vector3.new(1.5968, 1.2749, 2.9151), glow = { 1.8, 3.5 } },
	Jaw = { center = Vector3.new(0.0002, 0.0039, 0.5871), size = Vector3.new(0.8301, 0.6143, 1.8540), glow = { 1, 3 } },
	Crest = { center = Vector3.new(-0.2194, 0.0002, -0.2262), size = Vector3.new(0.9896, 0.2541, 1.1120), glow = { 1.6, 3 } },
	Root = { center = Vector3.new(-0.0011, 0.0631, 0.1973), size = Vector3.new(1.5917, 1.5483, 1.2288), glow = { 1.5, 3.5 } },
	-- one link of the muscle in a stem, and one ring of the tail; both repeat end to end
	Flesh = { center = Vector3.zero, size = Vector3.new(1, 0.8934, 1), glow = { 1.5, 3.5 } },
	Scale = { center = Vector3.new(0, 0.0474, 0), size = Vector3.new(1, 0.9073, 1), glow = { 1.5, 3.5 } },
}

--[[ The tail's layout. Offsets:
	anchor: in LowerTorso space (x right, y up, z back)
	c1, c2: Bezier controls of the strike curve, relative to the anchor in
	        HumanoidRootPart space (-z is forward)
	rest:   how it hangs: the direction of each link from the wound to the head, in
	        HumanoidRootPart space. Neighbours turn by at most 32 degrees, so no gap opens ]]
type TailDef = {
	segs: number,
	spacing: number,
	width: number, -- body width at its widest
	headSize: number,
	root: number, -- size of the torn collar it grows from
	anchor: Vector3,
	c1: Vector3,
	c2: Vector3,
	rest: { Vector3 },
	sway: Vector3, -- idle sway of the links (right, up, back), in radians
	bud: Vector3, -- where it first points as it breaks out, folded like a wing
	phase: number,
}

-- out of the small of the back, down, and away behind in an S with the head carried low
local TAIL: TailDef = {
	segs = 12,
	spacing = 0.82 * KAGUNE_SIZE,
	width = 1.18 * KAGUNE_SIZE,
	headSize = 1.0 * KAGUNE_SIZE,
	root = 1.0 * KAGUNE_SIZE,
	anchor = Vector3.new(0, -0.05, 0.32),
	c1 = Vector3.new(3.4, -1.4, 4.2) * KAGUNE_SIZE,
	c2 = Vector3.new(5.6, -1.6, -3.6) * KAGUNE_SIZE,
	rest = {
		Vector3.new(0.12, -0.42, 0.90),
		Vector3.new(0.34, -0.55, 0.76),
		Vector3.new(0.56, -0.52, 0.64),
		Vector3.new(0.68, -0.34, 0.65),
		Vector3.new(0.60, -0.16, 0.78),
		Vector3.new(0.32, -0.04, 0.95),
		Vector3.new(-0.04, 0.02, 1.00),
		Vector3.new(-0.40, 0.08, 0.91),
		Vector3.new(-0.62, 0.20, 0.76),
		Vector3.new(-0.58, 0.38, 0.72),
		Vector3.new(-0.34, 0.46, 0.82),
		Vector3.new(-0.06, 0.30, 0.95),
	},
	sway = Vector3.new(0.20, 0.08, 0.08),
	bud = Vector3.new(0.3, -0.25, 0.92),
	phase = 4.4,
}

-- ------------------------------------------------------------------ types
type Seg = { body: BasePart, crest: BasePart } -- one ring of the tail

-- how far a limb has come out of the back
type Growth = {
	wait: number, -- seconds until it breaks out
	out: number, -- 0..1: how far it has slid out of the wound
	armour: number, -- 0..1: how far its armour has opened
	tore: boolean,
	spread: boolean,
	nextDrip: number,
}

type Glow = { sa: SurfaceAppearance, day: number, night: number, shown: number, along: number }

-- a gauntlet on one arm, and the stem that feeds it
type Arm = {
	side: number, -- 1 right, -1 left
	limb: string,
	growth: Growth,
	gaunt: BasePart,
	stem: { BasePart },
	rings: { BasePart },
	wound: BasePart, -- the torn collar on the back
	socket: BasePart, -- and the one on the cuff
	glowing: { Glow }, -- the gauntlet and its collars
	pumped: { Glow }, -- the stem, link by link
	heat: number, -- 0 at rest, 1 wound up, above it for the moment of a hit
	burns: { ParticleEmitter },
	embers: ParticleEmitter,
	lamp: PointLight,
	from: Vector3, -- where the stem leaves the back
	tipPos: Vector3,
}

type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number }

type Tail = {
	def: TailDef,
	nodes: number,
	segs: { Seg },
	head: BasePart,
	jaw: BasePart,
	glowing: { Glow },
	breath: ParticleEmitter, -- fire between its teeth
	wound: BasePart,
	lump: BasePart, -- the bulge in the back
	pos: { Vector3 },
	dorsal: { Vector3 },
	tangents: { Vector3 },
	-- the pose, in HumanoidRootPart space before the turning lag: link i runs
	-- from node i to node i + 1; backs and lines belong to nodes
	dirs: { Vector3 },
	lens: { number },
	lines: { Vector3 },
	backs: { Vector3 },
	restLines: { Vector3 },
	restBacks: { Vector3 },
	-- the strike being played or recovered from, and the pose it started in
	strike: Strike?,
	deflectAt: number?, -- when a parry stopped its strike, until it is back at rest
	fromDirs: { Vector3 },
	fromLens: { number },
	-- heading lag of each link (radians behind the body) and its world yaw speed
	lag: { number },
	lagVel: { number },
	sweep: Vector3, -- how a dash bends it back, in HumanoidRootPart space
	tipPos: Vector3,
	growth: Growth,
	girth: { number }, -- size of the body at each node, 1 when grown
	bloom: { number }, -- how far the crest at each node has opened, 1 when grown
	strands: { BasePart },
	strandsShown: boolean,
}

export type GrowEvent = "swell" | "tear" | "spread" | "drip" | "retract"

type Rig = {
	model: Model,
	folder: Model,
	arms: { Arm },
	tail: Tail,
	light: PointLight,
	live: boolean,
	swell: number, -- 0..1: the bulge in the back; above 0 while any of it is out
	rushed: boolean, -- an attack interrupted the pull-out
	hurry: boolean, -- put away for the other form
	retracting: boolean,
	wantOut: boolean,
	predictedUntil: number,
	strike: Strike?,
	blocking: boolean,
	shudderAt: number,
	lastYaw: number?,
	lastTwist: number,
	phase: number,
}

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
type GrowCallback = (model: Model, event: GrowEvent, tail: number, pos: Vector3, dir: Vector3, quick: boolean) -> ()
local onGrow: GrowCallback? = nil

-- ------------------------------------------------------------------ helpers
local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function ease(rate: number, dt: number): number
	return 1 - math.exp(-dt * rate)
end

type KitState = { center: Vector3, size: Vector3, scale: Vector3 }
local kitState: { [BasePart]: KitState } = setmetatable({}, { __mode = "k" }) :: any
local kitWarned = false

--- A part showing one Blender kit piece: a clone of its textured MeshPart template.
local function kitPart(name: string, kind: string, parent: Instance): BasePart
	local def = KIT[kind]
	local folder = Shared:FindFirstChild("BellwetherKit")
	local tpl = folder and folder:FindFirstChild(kind)
	local p: BasePart
	if tpl and tpl:IsA("MeshPart") then
		p = tpl:Clone()
	else
		if not kitWarned then
			kitWarned = true
			warn("[Bellwether] BellwetherKit templates missing; showing plain blocks")
		end
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
	end
	p.Color = KIT_TINT -- hidden by the textures; without it they show up white until loaded
	p.Name = name
	kitState[p] = { center = def.center, size = def.size, scale = Vector3.zero }
	p.Parent = parent
	return p
end

local isNight = false
local HINGE = Vector3.new(0, 0.34, -0.06) -- where the jaw hangs in the skull (Blender axes)

local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}

--- Place a kit piece by its Blender origin. `right` is where the piece's +X
--- goes, `fwd` where its +Y goes (made orthogonal to right); `scale` is per
--- Blender axis (x = right, y = forward/length, z = up/thickness).
local function putKit(p: BasePart, origin: Vector3, right: Vector3, fwd: Vector3, scale: Vector3)
	local st = kitState[p]
	local rx = right.Unit
	local fy = fwd - rx * fwd:Dot(rx)
	fy = if fy.Magnitude > 1e-4 then fy.Unit else rx:Cross(Vector3.yAxis).Unit
	local up = rx:Cross(fy)
	local s = Vector3.new(scale.X, scale.Z, scale.Y) -- into MeshPart axes
	if (st.scale - s).Magnitude > 1e-3 then
		st.scale = s
		p.Size = st.size * s
	end
	local rot = CFrame.fromMatrix(Vector3.zero, -rx, up) -- Z comes out as fy
	table.insert(bulkParts, p)
	table.insert(bulkCFrames, rot + (origin + rot:VectorToWorldSpace(st.center * s)))
end

--- Rotate v by the rotation that takes unit vector a onto unit vector b
--- (parallel transport of a frame between neighbouring tangents; never flips).
local function transport(v: Vector3, a: Vector3, b: Vector3): Vector3
	local ax = a:Cross(b)
	local s = ax.Magnitude
	if s < 1e-6 then
		return v
	end
	local k = ax / s
	local c = a:Dot(b)
	return v * c + k:Cross(v) * s + k * k:Dot(v) * (1 - c)
end

--- Unit direction part-way from a to b along the shortest arc. Nearly opposite
--- directions go over the top, so the path is always defined.
local function turnTo(a: Vector3, b: Vector3, x: number): Vector3
	if x <= 0 then
		return a
	elseif x >= 1 then
		return b
	end
	local c = a:Dot(b)
	if c > 0.9999 then
		return b
	end
	if c < -0.98 then
		local side = Vector3.yAxis - a * a.Y
		side = if side.Magnitude > 0.05 then side.Unit else Vector3.xAxis
		local mid = (side - b * side:Dot(b)).Unit
		return if x < 0.5 then turnTo(a, mid, x * 2) else turnTo(mid, b, x * 2 - 1)
	end
	local ang = math.acos(c)
	return ((a * math.sin((1 - x) * ang) + b * math.sin(x * ang)) / math.sin(ang)).Unit
end

--- n with its part along t removed, or `fallback` when nothing is left.
local function square(n: Vector3, t: Vector3, fallback: Vector3): Vector3
	local p = n - t * n:Dot(t)
	return if p.Magnitude > 1e-3 then p.Unit else fallback
end

local function bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local s = 1 - t
	return s * s * s * p0 + 3 * s * s * t * p1 + 3 * s * t * t * p2 + t * t * t * p3
end

--- Thickness along the tail (u: 0 = root, 1 = head): thickest a third of the way along and slim
--- behind the skull.
local function widthAt(u: number): number
	return 0.84 + 0.16 * smooth(u / 0.3) - 0.14 * smooth((u - 0.45) / 0.55)
end

--- Direction of the tail at each node: halfway between the links either side.
local function nodeLines(dirs: { Vector3 }, out: { Vector3 })
	local links = #dirs
	for i = 1, links + 1 do
		local sum = dirs[math.max(i - 1, 1)] + dirs[math.min(i, links)]
		out[i] = if sum.Magnitude > 1e-3 then sum.Unit else dirs[math.min(i, links)]
	end
end

--- Which way each ring's back faces at rest: up, carried along the curve so it never flips.
local function restFrames(def: TailDef): ({ Vector3 }, { Vector3 })
	local links = #def.rest
	local dirs = table.create(links, Vector3.zero)
	for i, d in def.rest do
		dirs[i] = d.Unit
	end
	local lines: { Vector3 } = {}
	nodeLines(dirs, lines)
	local back = square(Vector3.yAxis, lines[1], Vector3.zAxis)
	local backs: { Vector3 } = {}
	for i = 2, links do
		local carried = if i == 2 then back else transport(back, lines[i - 1], lines[i])
		back = square(Vector3.yAxis + carried * 0.4, lines[i], back)
		backs[i] = back
	end
	backs[1] = transport(backs[2], lines[2], lines[1])
	backs[links + 1] = transport(backs[links], lines[links], lines[links + 1])
	return lines, backs
end

-- ------------------------------------------------------------------ build
local function newGrowth(): Growth
	return { wait = 0, out = 0, armour = 0, tore = false, spread = false, nextDrip = 0 }
end

--- `along`: how far down its limb the part is, 0..1, for the light that is pumped along it.
local function lit(list: { Glow }, p: BasePart, kind: string, along: number?)
	local glow, sa = KIT[kind].glow, p:FindFirstChildOfClass("SurfaceAppearance")
	if glow and sa then
		table.insert(list, { sa = sa, day = glow[1], night = glow[2], shown = -1, along = along or 1 })
	end
end

--- At night a soft light over a part picks out its surface (HollowDayNight switches it).
local function softLight(part: BasePart, offset: Vector3, range: number)
	local lamp = Instance.new("Attachment")
	lamp.Name = "BackLight"
	lamp.Position = offset
	lamp.Parent = part
	local soft = Instance.new("PointLight")
	soft.Color = Color3.fromRGB(214, 206, 226)
	soft.Range = range
	soft.Brightness = 0.7
	soft.Shadows = false
	soft.Enabled = false
	soft.Parent = lamp
	CollectionService:AddTag(soft, "HollowNightLight")
end

local function point(part: BasePart, at: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Position = at
	a.Parent = part
	return a
end

local function numbers(...: number): NumberSequence
	local v = { ... }
	local keys = {}
	for i = 1, #v, 2 do
		keys[(i + 1) // 2] = NumberSequenceKeypoint.new(v[i], v[i + 1])
	end
	return NumberSequence.new(keys)
end

--- Fire that clings to a point and licks upward. Its rate is set as the limb heats.
local function fireAt(at: Attachment, size: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Fire"
	e.Texture = Fire.LICK
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.LightEmission, e.LightInfluence, e.Brightness = 0.6, 0, 1.5
	e.Size = numbers(0, size * 0.45, 0.4, size, 1, size * 0.6)
	e.Transparency = numbers(0, 1, 0.15, 0.25, 0.6, 0.5, 1, 1)
	e.Lifetime = NumberRange.new(0.3, 0.55)
	e.Speed = NumberRange.new(0.4, 1.4)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(25, 25)
	e.Acceleration = Vector3.new(0, 5, 0)
	e.Rotation = NumberRange.new(-20, 20)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.VelocityInheritance = 0.25
	e.Rate = 0
	e.Parent = at
	return e
end

local function embersAt(at: Attachment): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "Embers"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(MOLTEN.hot, MOLTEN.lit)
	e.LightEmission, e.LightInfluence, e.Brightness = 1, 0, 2
	e.Size = numbers(0, 0.16, 0.6, 0.11, 1, 0)
	e.Lifetime = NumberRange.new(0.6, 1.3)
	e.Speed = NumberRange.new(0.6, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 3.2, 0)
	e.Drag = 1.2
	e.Rate = 0
	e.Parent = at
	return e
end

local function buildArm(side: number, folder: Model): Arm
	local letter = if side > 0 then "R" else "L"
	local kind = "Gaunt" .. letter
	local gaunt = kitPart(kind, kind, folder)
	-- a point given in the right gauntlet's Blender axes, on this one
	local def, size = KIT[kind], Vector3.new(GAUNT_WIDTH, GAUNT_WIDTH, GAUNT_LENGTH)
	local function on(p: Vector3): Attachment
		return point(gaunt, (Vector3.new(-p.X * side, p.Z, p.Y) - def.center) * size)
	end
	local burns = {}
	for i, at in BURNS do
		burns[i] = fireAt(on(at), if i == 3 then 0.75 else 0.95)
	end
	local lamp = Instance.new("PointLight")
	lamp.Name = "FistLight"
	lamp.Color = MOLTEN.lit
	lamp.Range = 9
	lamp.Shadows = false
	lamp.Parent = on(Vector3.new(0, 1.2, 1.4))
	local arm: Arm = {
		side = side,
		limb = if side > 0 then "Right" else "Left",
		growth = newGrowth(),
		gaunt = gaunt,
		stem = {},
		rings = {},
		wound = kitPart("Root" .. letter, "Root", folder),
		socket = kitPart("Socket" .. letter, "Root", folder),
		glowing = {},
		pumped = {},
		heat = 0,
		burns = burns,
		embers = embersAt(on(Vector3.new(0, 1.1, 0.2))),
		lamp = lamp,
		from = Vector3.zero,
		tipPos = Vector3.zero,
	}
	for k = 1, STEM_LINKS do
		arm.stem[k] = kitPart("Stem" .. letter .. k, "Flesh", folder)
		lit(arm.pumped, arm.stem[k], "Flesh", k / STEM_LINKS)
	end
	for k = 1, #STEM_RINGS do
		arm.rings[k] = kitPart("Ring" .. letter .. k, "Plate", folder)
		lit(arm.pumped, arm.rings[k], "Plate", STEM_RINGS[k])
	end
	lit(arm.glowing, arm.gaunt, kind)
	lit(arm.glowing, arm.wound, "Root")
	lit(arm.glowing, arm.socket, "Root")
	softLight(arm.gaunt, Vector3.new(0, 3, 0), 8)
	return arm
end

local function buildTail(def: TailDef, folder: Model): Tail
	local segs: { Seg } = {}
	for i = 1, def.segs do
		segs[i] = { body = kitPart("Scale" .. i, "Scale", folder), crest = kitPart("Crest" .. i, "Crest", folder) }
	end
	local nodes = def.segs + 1
	softLight(segs[math.ceil(def.segs * 0.6)].body, Vector3.new(0, 4.5 * KAGUNE_SIZE, 0), 11)
	local strands: { BasePart } = {}
	for k = 1, STRANDS * STRAND_LINKS do
		strands[k] = kitPart("Strand" .. k, "Flesh", folder)
	end
	local lump = Instance.new("Part")
	lump.Name = "Lump"
	lump.Material = Enum.Material.SmoothPlastic
	lump.Color = LUMP_COLOR
	lump.Size = Vector3.one * 0.05
	lump.Anchored = true
	lump.CanCollide = false
	lump.CanQuery = false
	lump.CanTouch = false
	lump.CastShadow = false
	local ball = Instance.new("SpecialMesh")
	ball.MeshType = Enum.MeshType.Sphere
	ball.Parent = lump
	lump.Parent = folder
	local restLines, restBacks = restFrames(def)
	local head = kitPart("Head", "Head", folder)
	local tail: Tail = {
		def = def,
		nodes = nodes,
		segs = segs,
		head = head,
		jaw = kitPart("Jaw", "Jaw", folder),
		glowing = {},
		breath = fireAt(point(head, Vector3.new(0, -0.35, 0.8) * def.headSize), 0.6),
		wound = kitPart("RootTail", "Root", folder),
		lump = lump,
		pos = table.create(nodes, Vector3.zero),
		dorsal = table.create(nodes, Vector3.yAxis),
		tangents = table.create(nodes, Vector3.zAxis),
		dirs = table.clone(def.rest),
		lens = table.create(nodes - 1, def.spacing),
		lines = table.clone(restLines),
		backs = table.clone(restBacks),
		restLines = restLines,
		restBacks = restBacks,
		strike = nil,
		fromDirs = table.clone(def.rest),
		fromLens = table.create(nodes - 1, def.spacing),
		lag = table.create(nodes - 1, 0),
		lagVel = table.create(nodes - 1, 0),
		sweep = Vector3.zero,
		tipPos = Vector3.zero,
		growth = newGrowth(),
		girth = table.create(nodes, 1),
		bloom = table.create(nodes, 1),
		strands = strands,
		strandsShown = true,
	}
	tail.breath.LockedToPart = true -- it whips about too fast for fire to be left behind
	for i, seg in segs do
		lit(tail.glowing, seg.body, "Scale", i / def.segs)
		lit(tail.glowing, seg.crest, "Crest", i / def.segs)
	end
	lit(tail.glowing, tail.head, "Head")
	lit(tail.glowing, tail.jaw, "Jaw")
	lit(tail.glowing, tail.wound, "Root", 0)
	return tail
end

local function buildRig(model: Model): Rig
	local folder = Instance.new("Model")
	folder.Name = "Bellwether_" .. model.Name
	local arms = { buildArm(1, folder), buildArm(-1, folder) }
	local tail = buildTail(TAIL, folder)

	local light = Instance.new("PointLight")
	light.Name = "WoundLight"
	light.Color = MOLTEN.lit
	light.Range = 7
	light.Brightness = 0.5
	light.Shadows = false
	light.Parent = tail.wound
	CollectionService:AddTag(light, "HollowNightLight")

	local rig: Rig = {
		model = model,
		folder = folder,
		arms = arms,
		tail = tail,
		light = light,
		live = false,
		swell = 0,
		rushed = false,
		hurry = false,
		retracting = false,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		blocking = false,
		shudderAt = -math.huge,
		lastYaw = nil,
		lastTwist = 0,
		phase = math.random() * 10,
	}
	model.Destroying:Once(function()
		folder:Destroy()
		rigs[model] = nil
	end)
	return rig
end

local function getRig(model: Model): Rig
	local rig = rigs[model]
	if not rig then
		rig = buildRig(model)
		rigs[model] = rig
	end
	return rig
end

-- ------------------------------------------------------------------ per frame
local CURVE_STEPS = 24
local CORNER_PASSES = 4
local curvePts: { Vector3 } = table.create(CURVE_STEPS + 1, Vector3.zero)
local curveAt: { number } = table.create(CURVE_STEPS + 1, 0)
local strikeDirs: { Vector3 } = {}
local strikeLens: { number } = {}

--- Time along the strike path: real time up to contact, then slowing to a stop
--- CARRY_THROUGH further on, so the tip follows through instead of freezing.
local function pathTime(move: MarrowLash.Move, lt: number): number
	local settle = move.settleAt or move.hitAt
	local past = lt - settle
	return if past <= 0 then lt else settle + CARRY_THROUGH * (1 - math.exp(-past / CARRY_THROUGH))
end

--- Lay the tail along its strike curve at time lt: fills strikeDirs with evenly
--- spaced links ending on the path, and strikeLens with their lengths.
local function strikePose(def: TailDef, path: { MarrowLash.Waypoint }, move: MarrowLash.Move, lt: number, anchor: Vector3, links: number)
	local tip = Tendrils.samplePath(path, pathTime(move, lt))
	local late = Tendrils.samplePath(path, pathTime(move, lt - WHIP_DELAY))
	local fullLen = def.spacing * links
	local lunge = smooth(((tip - anchor).Magnitude - fullLen * 0.6) / (fullLen * 0.6))
	local c1 = anchor + def.c1
	-- wound up behind the back: swing the bow of the curve back with the tip, so
	-- the tail draws a loop rather than doubling over itself
	local behind = math.max(tip.Z - anchor.Z, 0)
	local c2 = (anchor + def.c2 + Vector3.new(0, behind * 0.3, behind * 1.3)):Lerp(anchor:Lerp(late, 0.66) + Vector3.yAxis, lunge)
	curvePts[1] = anchor
	local total = 0
	for k = 1, CURVE_STEPS do
		local p = bezier(anchor, c1, c2, tip, k / CURVE_STEPS)
		total += (p - curvePts[k]).Magnitude
		curvePts[k + 1] = p
		curveAt[k + 1] = total
	end
	local seg = 1
	local from = anchor
	for i = 1, links do
		local want = total * i / links
		while seg < CURVE_STEPS and curveAt[seg + 1] < want do
			seg += 1
		end
		local span = curveAt[seg + 1] - curveAt[seg]
		local at = curvePts[seg]:Lerp(curvePts[seg + 1], if span > 1e-5 then math.min((want - curveAt[seg]) / span, 1) else 1)
		strikeDirs[i] = at - from
		from = at
	end
	-- round off tight corners: each link shares with its neighbours, which
	-- leaves the sum (and so the tip's place on the path) untouched
	for _ = 1, CORNER_PASSES do
		local prev = strikeDirs[1]
		for i = 1, links do
			local d = strikeDirs[i]
			local after = strikeDirs[math.min(i + 1, links)]
			strikeDirs[i] = d + (prev - d + after - d) * 0.3
			prev = d
		end
	end
	for i = 1, links do
		local d = strikeDirs[i]
		local len = d.Magnitude
		strikeLens[i] = math.max(len, def.spacing * 0.6)
		strikeDirs[i] = if len > 1e-3 then d / len else def.rest[i]
	end
end

--- How far the tail's jaw is open: a slow breath at rest, wide before a bite, shut on it.
local function jawAngle(rig: Rig, clock: number): number
	local rest = JAW_REST + JAW_BREATH * math.sin(clock * 1.3 + rig.phase)
	local strike = rig.strike
	local bite = strike and BellwetherMoves.BITES[strike.move.id]
	if not strike or not bite then
		return rest
	end
	local lt = clock - strike.start - strike.frozenFor
	if lt < bite.shut then
		return rest + (JAW_WIDE - rest) * smooth((lt - bite.open) / (bite.shut - bite.open) * 1.6)
	end
	local shut = smooth((lt - bite.shut) / JAW_SNAP)
	return JAW_WIDE * (1 - shut) + rest * smooth((lt - bite.shut - 0.3) / 0.4)
end

--- Place every part of the tail along its nodes (pos, tangents, dorsal, lens).
--- girth and bloom say how grown each node is.
local function drawTail(rig: Rig, tail: Tail, clock: number)
	local def, nodes = tail.def, tail.nodes
	local pos, tangents = tail.pos, tail.tangents
	local girth, bloom = tail.girth, tail.bloom
	local links = nodes - 1
	for i = 1, links do
		local seg = tail.segs[i]
		local a, b = pos[i], pos[i + 1]
		local d = b - a
		local len = d.Magnitude
		local T = if len > 1e-3 then d / len else tangents[i]
		local N = square(tail.dorsal[i] + tail.dorsal[i + 1], T, tail.dorsal[i])
		local P = (a + b) * 0.5
		local gw, open = (girth[i] + girth[i + 1]) * 0.5, (bloom[i] + bloom[i + 1]) * 0.5
		local w = def.width * widthAt((i - 0.5) / links) * gw
		-- each ring of scales runs on under the next, so no gap opens on a bend
		putKit(seg.body, P, T:Cross(N), T, Vector3.new(w, math.max(len, 0.02) * 1.36, w))
		local size = 0.8 * KAGUNE_SIZE * gw * (0.25 + 0.75 * open) * (1.1 - 0.35 * (i / links))
		putKit(seg.crest, P + N * (w * 0.44), N * (0.2 + 0.8 * open) - T * (0.9 * (1 - open)), T, Vector3.new(size, size, size))
	end

	local P = pos[nodes]
	local T = pos[nodes] - pos[nodes - 1]
	T = if T.Magnitude > 1e-3 then T.Unit else tangents[nodes]
	local N = square(tail.dorsal[nodes], T, tail.dorsal[nodes - 1])
	local B = T:Cross(N)
	local size = def.headSize * girth[nodes]
	local v = Vector3.new(size, size, size)
	-- the skull lifts as the jaw drops, both about the hinge
	local gape = jawAngle(rig, clock)
	local lift = gape * 0.3
	local up = T * math.cos(lift) + N * math.sin(lift)
	local at = P + T * (0.2 * size)
	putKit(tail.head, at, B, up, v)
	local drop = gape - lift
	local skullUp = N * math.cos(lift) - T * math.sin(lift)
	putKit(tail.jaw, at + up * (HINGE.Y * size) + skullUp * (HINGE.Z * size), B, T * math.cos(drop) - N * math.sin(drop), v)
	tail.tipPos = P + T * (2 * size)
end

--- 0 to 1 with a small overshoot, for armour that snaps shut.
local function snap(x: number): number
	x = math.clamp(x, 0, 1) - 1
	return 1 + 2.4 * x * x * x + 1.4 * x * x
end

--- One gauntlet over the user's forearm and fist, and the stem from the back to its cuff.
local function drawArm(rig: Rig, arm: Arm, torso: BasePart, clock: number)
	local lower = rig.model:FindFirstChild(arm.limb .. "LowerArm") :: BasePart?
	if not lower then
		return
	end
	local growth, side = arm.growth, arm.side
	local cf = lower.CFrame
	local fwd, dorsal = -cf.UpVector, cf.RightVector * side
	local right = fwd:Cross(dorsal)
	local stretch = lower.Size / FOREARM
	local girth = math.clamp((stretch.X + stretch.Z) / 2, 0.85, 1.5)

	-- it closes over the arm from the elbow down, and swells for an instant as a punch lands
	local open = math.max(growth.armour, 0.001)
	local width = GAUNT_WIDTH * (0.35 + 0.65 * girth) * (0.62 + 0.38 * snap(open * 1.4))
	local length = GAUNT_LENGTH * (0.4 + 0.6 * stretch.Y) * snap(open * 1.7)
	local strike = rig.strike
	if strike and strike.move.id ~= "Devour" then
		local late = (clock - strike.start - strike.frozenFor - strike.move.hitAt) / 0.07
		local hit = PUNCH_SWELL * math.exp(-late * late)
		width *= 1 + hit
		length *= 1 + hit * 0.6
	end
	local jolt = math.exp(-(clock - rig.shudderAt) * 14)
	if jolt > 0.01 then
		width *= 1 + 0.08 * jolt * math.sin(clock * 70)
	end
	local seat = GAUNT_LENGTH * (0.4 + 0.6 * stretch.Y) -- its full length: the cuff stays where it is
	local wrist = cf.Position + fwd * (lower.Size.Y / 2 - GAUNT_LIFT)
	local origin = wrist - fwd * (CUFF_END * (seat - length))
	local scale = Vector3.new(width, math.max(length, 0.01), width)
	putKit(arm.gaunt, origin, right, fwd, if growth.armour > 0 then scale else Vector3.one * 0.01)
	arm.tipPos = origin + fwd * (KNUCKLES.Y * length) + dorsal * (KNUCKLES.Z * width)

	-- the stem: off the shoulder blade, out round the shoulder and into the back of the cuff
	local tcf, ts = torso.CFrame, torso.Size
	local out, up, back = tcf.RightVector * side, tcf.UpVector, -tcf.LookVector
	local a = tcf.Position + out * (ts.X * 0.27) + up * (ts.Y * 0.2) + back * (ts.Z * 0.46)
	local d = wrist + right * (SOCKET.X * width * side) + fwd * (SOCKET.Y * seat) + dorsal * (SOCKET.Z * width)
	local sway = math.sin(clock * 1.6 + rig.phase + side) * 0.06
	local b = a + back * 0.85 + out * (0.55 + sway) + up * 0.1
	local c = d - fwd * 0.75 + dorsal * 0.45 + back * 0.35 - Vector3.yAxis * (0.12 + sway)
	arm.from = a
	local reach = smooth(growth.out)
	local ripe = 0.55 + 0.45 * smooth(growth.armour)
	local prev = a
	local ring = 1
	for k = 1, STEM_LINKS do
		local t = k / STEM_LINKS * reach
		local q = bezier(a, b, c, d, t)
		local span = q - prev
		local len = span.Magnitude
		local dir = if len > 1e-3 then span / len else back
		local across = square(up:Cross(dir) + out * 0.01, dir, out)
		-- thick where it leaves the back, thinner to the middle, with a swelling pumped along it
		local u = (k - 0.5) / STEM_LINKS
		local pump = (u - (clock * 0.55 + side * 0.25) % 1.4 + 0.2) / 0.12
		local w = STEM_WIDTH * ripe * (1.25 - 0.9 * u + 0.75 * u * u) * (1 + 0.14 * math.exp(-pump * pump))
		putKit(arm.stem[k], (q + prev) * 0.5, across, dir, Vector3.new(w, math.max(len, 0.01) * 1.3, w))
		if ring <= #STEM_RINGS and u >= STEM_RINGS[ring] - 0.5 / STEM_LINKS then
			local shut = smooth(growth.armour * 2 - ring * 0.25)
			local rw = math.max(w * 1.28 * shut, 0.01)
			putKit(arm.rings[ring], q, across, dir, Vector3.new(rw, math.max(0.46 * shut, 0.01), rw))
			ring += 1
		end
		prev = q
	end
	local collar = math.max(0.62 * KAGUNE_SIZE * smooth(growth.out / 0.25), 0.01)
	putKit(arm.wound, a, out, back + out * 0.3, Vector3.one * collar)
	local grip = math.max(0.42 * smooth(growth.armour * 2), 0.01)
	putKit(arm.socket, d, dorsal:Cross(c - d), c - d, Vector3.one * grip)
end

--- How far out the tail is at time x (0..1) of its slide: three heaves, each
--- slowing almost to a stop but never slipping back.
local function heave(x: number): number
	local w = 3 * 2 * math.pi
	return x - 0.85 * math.sin(w * x) / w
end

local linkDirs: { Vector3 } = {}
local linkBacks: { Vector3 } = {}

--- Turn a finished pose into a half-grown one. The tail slides out along its own
--- curve, head first, so nothing is squashed or stretched: segments still inside
--- wait in the wound. What is out is folded toward `bud` and rolled up at the
--- spear like a new fern, and opens as it lengthens.
local function growPose(tail: Tail, rot: CFrame, clock: number, still: number)
	local def, nodes = tail.def, tail.nodes
	local links = nodes - 1
	local pos, lens, girth, bloom = tail.pos, tail.lens, tail.girth, tail.bloom
	if tail.growth.out >= 1 and tail.growth.armour >= 1 then
		for i = 1, nodes do
			girth[i], bloom[i] = 1, 1
		end
		return
	end
	local total = 0
	for i = 1, links do
		linkDirs[i] = (pos[i + 1] - pos[i]).Unit
		linkBacks[i] = tail.dorsal[i]
		total += lens[i]
	end
	linkBacks[nodes] = tail.dorsal[nodes]
	local len = total * heave(tail.growth.out)
	local hidden = total - len
	local fold = (1 - smooth(tail.growth.out / 0.92)) * (1 - still)
	local bud = rot:VectorToWorldSpace(def.bud.Unit)
	local along = -hidden -- distance of a node from the wound
	local at = pos[1]
	for i = 1, nodes do
		if i > 1 then
			local before = math.max(along, 0)
			along += lens[i - 1]
			local s = math.max(along, 0)
			if tail.growth.out < 1 then
				-- the direction the finished tail has at this distance from the wound
				local x = math.clamp((s + before) * 0.5 / total * links + 0.5, 1, links)
				local k = math.min(math.floor(x), links - 1)
				local straight = turnTo(linkDirs[k], linkDirs[k + 1], x - k)
				local bx = math.clamp(s / total * links + 1, 1, nodes)
				local bk = math.min(math.floor(bx), nodes - 1)
				local back = square(linkBacks[bk]:Lerp(linkBacks[bk + 1], bx - bk), straight, linkBacks[bk])
				local dir = turnTo(straight, bud, fold * 0.8)
				back = square(transport(back, straight, dir), dir, back)
				if fold > 0 and s > 0 then
					-- rolled up toward the belly, tightest at the head, and shaking with effort
					local v = s / math.max(len, 1e-3)
					local short = math.min(len / (total * 0.45), 1) -- a bud is too short to roll up
					local roll = CURL * fold * short * v * v + math.noise(clock * 7, i * 0.35, def.phase) * 0.16 * fold
					local turn = CFrame.fromAxisAngle(dir:Cross(back), -roll)
					dir, back = turn * dir, turn * back
				end
				at += dir * (s - before)
				pos[i] = at
				tail.dorsal[i] = back
			end
		end
		-- each part swells as it leaves the wound, then thickens root to head
		local u = (i - 1) / links
		local free = math.max(smooth(along / (def.spacing * 1.1)), smooth((tail.growth.out - 0.85) / 0.15))
		local ripe = smooth(tail.growth.armour * 1.8 - u * 0.8)
		local open = math.clamp(tail.growth.armour * 2.6 - u * 1.6, 0, 1)
		girth[i] = math.max(free * (0.55 + 0.45 * ripe), 0.02)
		bloom[i] = free * (1 - (1 - open) ^ 3)
	end
	-- the head is a small thorn when it breaks the skin
	local thorn = if tail.growth.out >= 1 then 1 else 0.22 + 0.78 * smooth(len / (def.spacing * 3))
	girth[nodes] = thorn * (0.7 + 0.3 * smooth(tail.growth.armour * 1.8 - 0.8)) * math.max(smooth(tail.growth.out / 0.03), 0.03)
end

--- Cords of muscle. Before the tail breaks out they strain across the bulge in the
--- back; once it has torn through they are strands hanging between the wound and
--- the tail, which sag, thin out as they stretch, and let go.
local function drawStrands(tail: Tail, swell: number, lower: BasePart, tcf: CFrame, clock: number)
	local show = swell > 0 and tail.growth.out < 1
	if not show and not tail.strandsShown then
		return
	end
	tail.strandsShown = show
	local base = lower.CFrame
	local anchor = tail.pos[1]
	local reach = (tail.pos[tail.nodes] - anchor).Magnitude
	local torn = smooth(tail.growth.out / 0.16)
	local side, up = tcf.RightVector, tcf.UpVector
	local size = KAGUNE_SIZE * swell
	for j = 1, STRANDS do
		-- its place across the bulge, -1 to 1
		local x = (j - 2) * 0.68
		local bow = math.sqrt(1 - x * x) * (1 + 0.08 * math.sin(clock * 24 + j))
		local a = j / STRANDS * 2 * math.pi + tail.def.phase
		local lip = anchor - tcf.LookVector * 0.3 + (side * math.cos(a) + up * math.sin(a)) * 0.32
		-- each one holds on to a different place and gives way at a different length
		local snap = STRAND_SNAP * (0.55 + 0.45 * j / STRANDS)
		local node = tail.nodes - (j - 1)
		local hold = tail.pos[node] + tail.dorsal[node] * (if j % 2 == 0 then 0.2 else -0.2)
		local stretch = reach / snap
		local cord = (0.24 - 0.06 * math.abs(x)) * size
		local lean = if j % 2 == 0 then 0.3 else -0.24 -- they cross over each other
		local thick = if show then cord * (1 - torn) + 0.13 * math.max(1 - stretch ^ 3, 0) * torn else 0
		local prev = Vector3.zero
		for k = 0, STRAND_LINKS do
			local v = k / STRAND_LINKS
			local rise = math.rad(-80 + 160 * v + (if k > 0 and k < STRAND_LINKS then lean * 45 else 0))
			local p = base * Vector3.new(
				(x * (0.2 + 0.74 * math.cos(rise)) + lean * math.sin(rise)) * size,
				0.1 + math.sin(rise) * 0.88 * size,
				0.32 + math.cos(rise) * 0.62 * bow * size
			)
			if torn > 0 then
				local q = lip:Lerp(hold, v) - Vector3.yAxis * (0.5 * 4 * v * (1 - v) * math.min(stretch, 1))
				p = p:Lerp(q, torn)
			end
			if k > 0 then
				local d = p - prev
				local dir = if d.Magnitude > 1e-3 then d.Unit else up
				-- a strand is thinnest in the middle, a cord thickest
				local mid = math.abs((k - 0.5) / STRAND_LINKS - 0.5)
				local w = math.max(1.3 * thick * ((1.3 - 1.6 * mid) * (1 - torn) + (0.6 + 0.8 * mid) * torn), 0.002)
				local across = square(side, dir, square(up, dir, tcf.LookVector))
				local len = if thick > 0.004 then d.Magnitude * 1.25 else 0.002
				putKit(tail.strands[(j - 1) * STRAND_LINKS + k], (p + prev) * 0.5, across, dir, Vector3.new(w, len, w))
			end
			prev = p
		end
	end
end

local function updateTail(
	rig: Rig,
	tail: Tail,
	root: BasePart,
	lower: BasePart,
	tcf: CFrame,
	clock: number,
	dt: number,
	turned: number
)
	local def = tail.def
	local nodes = tail.nodes
	local links = nodes - 1
	local anchor = (lower.CFrame * CFrame.new(def.anchor)).Position
	local dirs, lens = tail.dirs, tail.lens

	-- 1. a new strike starts from whatever pose it is in ----------
	local current = rig.strike
	if current and current ~= tail.strike and current.move.low then
		tail.strike = current
		tail.deflectAt = nil
		for i = 1, links do
			tail.fromDirs[i] = dirs[i]
			tail.fromLens[i] = lens[i]
		end
	end

	-- 2. pose: each link's direction and length in root space -------------------
	local strike = tail.strike
	local lt, blendIn = 0, 0
	local hold, recover = RECOVER_HOLD, RECOVER_TIME
	local path = if strike then strike.move.low else nil
	local frame = root.CFrame
	if strike and path then
		local move = strike.move
		lt = clock - strike.start - strike.frozenFor
		blendIn = smooth(lt / STRIKE_BLEND)
		if move.heavy then
			hold, recover = RECOVER_HOLD_HEAVY, RECOVER_TIME_HEAVY
		end
		strikePose(def, path, move, lt, frame:PointToObjectSpace(anchor), links)
	end
	-- faster than any run: the tail streams out behind the body
	local flat = frame:VectorToObjectSpace(root.AssemblyLinearVelocity * Vector3.new(1, 0, 1))
	local rush = math.clamp((flat.Magnitude - 28) / 35, 0, 1)
	local drag = if rush > 0 then (-flat.Unit - Vector3.new(0, 0.35, 0)) * (DASH_BEND * rush) else Vector3.zero
	tail.sweep = tail.sweep:Lerp(drag, 1 - math.exp(-dt * (if rush > 0 then 20 else 5)))
	local swayW = clock * 1.1 + rig.phase + def.phase
	local striking = 0 -- how much of the tail's middle belongs to the strike
	for i = 1, links do
		local u = i / links
		local sway = def.sway * u
		local dir = (
			def.rest[i]
			+ Vector3.new(
				math.sin(swayW - u * 2.4) * sway.X,
				math.sin(swayW * 0.77 - u * 2.1 + 0.7) * sway.Y,
				math.cos(swayW * 0.63 - u * 2.2) * sway.Z
			)
			+ tail.sweep * u
		).Unit
		local len = def.spacing
		if tail.deflectAt then
			-- parried: from where the guard caught it, straight back to rest
			local back = smooth((clock - tail.deflectAt - DEFLECT_CATCH) / DEFLECT_TIME)
			dir = turnTo(tail.fromDirs[i], dir, back)
			len = tail.fromLens[i] + (def.spacing - tail.fromLens[i]) * back
			if i == links and back >= 1 then
				tail.deflectAt = nil
			end
		elseif strike then
			local back = smooth((lt - (strike.move.settleAt or strike.move.hitAt) - hold - RECOVER_STAGGER * u) / recover)
			dir = turnTo(turnTo(tail.fromDirs[i], strikeDirs[i], blendIn), dir, back)
			local fromLen = tail.fromLens[i]
			local out = fromLen + (strikeLens[i] - fromLen) * blendIn
			len = out + (def.spacing - out) * back
			if i == links // 2 then
				striking = blendIn * (1 - back)
			end
			if i == links and back >= 1 then
				tail.strike = nil
			end
		end
		dirs[i] = dir
		lens[i] = len
	end

	-- 3. plate backs: carried along with the links, then eased to their aligned
	-- direction (the outside of the coil, or along the strike without a twist)
	local lines, backs = tail.lines, tail.backs
	local roll = if rig.live then ease(ROLL_RATE, dt) else 1
	local chainLine, chainBack = tail.restLines[1], tail.restBacks[1]
	for i = 1, nodes do
		local sum = dirs[math.max(i - 1, 1)] + dirs[math.min(i, links)]
		local line = if sum.Magnitude > 1e-3 then sum.Unit else dirs[math.min(i, links)]
		local aligned = transport(tail.restBacks[i], tail.restLines[i], line)
		chainBack = square(transport(chainBack, chainLine, line), line, aligned)
		chainLine = line
		if striking > 0 then
			aligned = aligned:Lerp(chainBack, striking)
		end
		local carried = square(transport(backs[i], lines[i], line), line, tail.restBacks[i])
		local back = square(carried:Lerp(aligned, roll), line, carried)
		lines[i] = line
		backs[i] = back
	end

	-- 4. lay the chain out in the world, each link trailing the body's heading --
	local rot = frame.Rotation
	local pos, tangents = tail.pos, tail.tangents
	local lag, lagVel = tail.lag, tail.lagVel
	pos[1] = anchor
	for i = 1, links do
		local rate = TURN_RATE_ROOT + (TURN_RATE_TIP - TURN_RATE_ROOT) * ((i - 1) / (links - 1))
		-- exact critically damped step toward the body's heading, so the result
		-- is the same at any frame rate and cannot ring
		local x = if rig.live then lag[i] - turned else 0
		local v = if rig.live then lagVel[i] else 0
		local k = (v + rate * x) * dt
		local decay = math.exp(-rate * dt)
		x = (x + k) * decay
		lag[i] = x
		lagVel[i] = (v - rate * k) * decay
		-- a striking tail points where the body faces, so it lands on target
		local yaw = TURN_LAG_MAX * math.tanh(x / TURN_LAG_MAX) * (1 - striking)
		local turn = rot * CFrame.Angles(0, yaw, 0)
		pos[i + 1] = pos[i] + turn:VectorToWorldSpace(dirs[i]) * lens[i]
		tail.dorsal[i + 1] = turn:VectorToWorldSpace(backs[i + 1])
		if i == 1 then
			tail.dorsal[1] = turn:VectorToWorldSpace(backs[1])
		end
	end
	growPose(tail, rot, clock, striking)
	for i = 1, nodes do
		local t = pos[math.min(i + 1, nodes)] - pos[math.max(i - 1, 1)]
		tangents[i] = if t.Magnitude > 1e-3 then t.Unit else -rot.LookVector
		tail.dorsal[i] = square(tail.dorsal[i], tangents[i], tail.dorsal[i])
	end

	drawTail(rig, tail, clock)
	drawStrands(tail, smooth(rig.swell), lower, tcf, clock)

	-- 5. the wound: a wet lump swells and throbs under the skin before the tail breaks
	-- through, then sinks back and leaves a collar of muscle tight around the root
	local back, up = -tcf.LookVector, tcf.UpVector
	local strain = 1 - smooth(tail.growth.out / 0.5)
	local swell = smooth(rig.swell)
	local size = swell * (0.3 + strain * (0.7 + 0.07 * math.sin(clock * 24)))
	tail.lump.Size = Vector3.new(1.8, 1.5, 1.05) * KAGUNE_SIZE * math.max(size, 0.02)
	table.insert(bulkParts, tail.lump)
	table.insert(bulkCFrames, CFrame.fromMatrix(anchor + up * 0.2 + back * 0.12, up:Cross(back), up, back))
	local collar = def.root * math.max(swell * smooth(tail.growth.out / 0.25), 0.02)
	local root1 = tangents[1]
	putKit(tail.wound, anchor + back * 0.1 + root1 * 0.15, root1:Cross(tail.dorsal[1]), root1, Vector3.new(collar, collar, collar))
end

--- Move the pull-out (or the way back in) on by dt.
local function advanceGrowth(rig: Rig, want: boolean, lower: BasePart, tcf: CFrame, clock: number, dt: number)
	local function tell(event: GrowEvent, index: number, pos: Vector3, dir: Vector3)
		local cb = onGrow
		if cb then
			cb(rig.model, event, index, pos, dir, rig.rushed)
		end
	end
	local back = -tcf.LookVector
	local home = (lower.CFrame * CFrame.new(0, 0.15, 0.55)).Position
	local tail = rig.tail
	local limbs = { rig.arms[1].growth, rig.arms[2].growth, tail.growth }
	if not want then
		if not rig.retracting then
			rig.retracting = true
			tell("retract", 0, home, back)
		end
		local pace = if rig.hurry then 1.8 else 1
		local inside = true
		for _, limb in limbs do
			limb.armour = math.max(0, limb.armour - pace * dt / RETRACT_ARMOUR_TIME)
			if limb.armour < 0.6 then
				limb.out = math.max(0, limb.out - pace * dt / RETRACT_SLIDE_TIME)
			end
			inside = inside and limb.out <= 0
		end
		if inside then
			rig.swell = math.max(0, rig.swell - pace * dt / 0.2)
		end
		return
	end

	rig.retracting = false
	rig.hurry = false
	local strike = rig.strike
	if strike then
		rig.rushed = true
	end
	if rig.swell <= 0 then
		for i, limb in limbs do
			limb.wait = TEAR_AT[i]
			limb.tore, limb.spread = false, false
			limb.out, limb.armour = 0, 0
			limb.nextDrip = 0
		end
		tell("swell", 0, home, back)
	end
	rig.swell = math.min(1, rig.swell + dt / (if strike then 0.05 else SWELL_TIME))
	local pace = if rig.rushed then RUSH else 1
	for i, limb in limbs do
		local arm = rig.arms[i]
		local slide, open = (if arm then STEM_TIME else TAIL_TIME) / pace, ARMOUR_TIME / pace
		if strike and (if arm then strike.move.id ~= "Devour" else strike.move.low ~= nil) then
			limb.wait = 0
			slide, open = STRIKE_SLIDE_TIME, STRIKE_ARMOUR_TIME
		end
		limb.wait -= dt * pace
		if limb.wait > 0 then
			continue
		end
		limb.out = math.min(1, limb.out + dt / slide)
		if not limb.tore then
			limb.tore = true
			tell("tear", i, if arm then (tcf * CFrame.new(0.4 * arm.side, 0.35, 0.6)).Position else home, back)
		end
		if limb.out > (if arm then STEM_ARMOUR_FROM else TAIL_ARMOUR_FROM) then
			limb.armour = math.min(1, limb.armour + dt / open)
			if not limb.spread then
				limb.spread = true
				tell("spread", i, if arm then arm.tipPos else tail.pos[tail.nodes // 2], back)
			end
		end
		if limb.out < 1 and rig.live and clock > limb.nextDrip then
			limb.nextDrip = clock + 0.06
			if arm then
				tell("drip", i, arm.from, back)
			else
				tell("drip", i, tail.pos[math.random(tail.nodes // 2, tail.nodes)], tail.tangents[tail.nodes])
			end
		end
	end
end

--- How brightly a part shines, as a share of its usual light for this time of day.
local function shine(g: Glow, share: number)
	local key = math.round(share / GLOW_STEP) * GLOW_STEP * (if isNight then g.night else g.day)
	if g.shown ~= key then
		g.shown = key
		g.sa.EmissiveStrength = key
	end
end

--- A swell of light travelling along a limb: 1 at its crest, 0 away from it.
local function pumped(along: number, clock: number, rate: number, offset: number): number
	local x = (along - (clock * rate + offset) % 1.5 + 0.25) / 0.16
	return math.exp(-x * x)
end

--- The fire and the light: pumped from the back into the fists and along the tail, hotter through a
--- wind-up, let go by the hit, and hottest while raw muscle still shows.
local function burn(rig: Rig, clock: number, dt: number)
	local strike = rig.strike
	local lt = if strike then clock - strike.start - strike.frozenFor else 0
	local devour = strike ~= nil and strike.move.id == "Devour"
	local cam = Workspace.CurrentCamera
	local seen = cam ~= nil and (cam.CFrame.Position - rig.arms[1].tipPos).Magnitude < FIRE_RANGE
	for _, arm in rig.arms do
		local grown = arm.growth.armour
		local want = if rig.blocking then 0.6 else 0
		if strike and not devour then
			local id, hitAt = strike.move.id, strike.move.hitAt
			-- a hook heats one fist; everything else heats both
			if not ((id == "Toll" and arm.side < 0) or (id == "Peal" and arm.side > 0)) then
				want = if lt < hitAt then 1 elseif lt < hitAt + 0.08 then 1.8 else 0
			end
		end
		arm.heat += (want - arm.heat) * (1 - math.exp(-dt * (if want > arm.heat then HEAT_UP else HEAT_DOWN)))
		local heat = arm.heat
		local flicker = 1 + 0.10 * math.sin(clock * 9 + arm.side * 2) + 0.07 * math.sin(clock * 23)
		local raw = 1 - grown
		for _, g in arm.glowing do
			shine(g, (0.85 + 0.75 * heat + 1.0 * raw) * flicker)
		end
		for _, g in arm.pumped do
			shine(g, 0.6 + (1.5 + 0.6 * heat) * pumped(g.along, clock, 0.55 + 0.5 * heat, arm.side * 0.25) + 0.4 * heat + raw)
		end
		local out = seen and grown >= 0.8
		for _, e in arm.burns do
			e.Rate = if out then 9 + 26 * math.min(heat, 1.2) else 0
		end
		arm.embers.Rate = if out then 5 + 30 * math.min(heat, 1.2) else 0
		arm.lamp.Enabled = seen and grown > 0.3
		arm.lamp.Brightness = (if isNight then 0.5 else 0.35) * flicker * grown * (1 + 1.2 * heat)
	end
	local tail = rig.tail
	local bite = if devour then 1.2 else 0
	for _, g in tail.glowing do
		shine(g, 0.65 + (1.3 + bite) * pumped(g.along, clock, if devour then 1.6 else 0.4, 0) + bite * 0.7 + 1 - tail.growth.armour)
	end
	tail.breath.Rate = if seen and tail.growth.armour >= 1 then (if devour then 40 else 7) else 0
end

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

local function angleBetween(a: number, b: number): number
	return (a - b + math.pi) % (2 * math.pi) - math.pi
end

local function update(rig: Rig, root: BasePart, torso: BasePart, lower: BasePart, clock: number, dt: number)
	local tcf = torso.CFrame
	-- how far the body turned since the last frame (skipped if it is lying down)
	local look = root.CFrame.LookVector
	local turned = 0
	if math.abs(look.Y) < 0.9 and math.abs(tcf.LookVector.Y) < 0.9 then
		local yaw = yawOf(look)
		-- the tail swings the other way from the chest, as a counterweight to each punch
		local twist = angleBetween(yawOf(tcf.LookVector), yaw)
		if rig.lastYaw and rig.live then
			turned = angleBetween(yaw, rig.lastYaw) + angleBetween(twist, rig.lastTwist) * TAIL_COUNTER
		end
		rig.lastYaw, rig.lastTwist = yaw, twist
	end
	updateTail(rig, rig.tail, root, lower, tcf, clock, dt, turned)
	for _, arm in rig.arms do
		drawArm(rig, arm, torso, clock)
	end
	burn(rig, clock, dt)
	rig.live = true
end

local lastClock = os.clock()
local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	local ct = Lighting.ClockTime
	isNight = ct >= 18 or ct < 6.3
	lastClock = clock
	table.clear(bulkParts)
	table.clear(bulkCFrames)
	local camera = Workspace.CurrentCamera
	Fire.step(clock, if camera then camera.CFrame.Position else Vector3.zero)

	for model, rig in rigs do
		if not model.Parent then
			-- old character unparented (respawn without Destroy): drop its rig
			rig.folder:Destroy()
			rigs[model] = nil
			continue
		end
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local torso = (model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")) :: BasePart?
		local lower = (model:FindFirstChild("LowerTorso") or torso) :: BasePart?
		local hum = model:FindFirstChildOfClass("Humanoid")
		local alive = hum ~= nil and hum.Health > 0
		local strike = rig.strike
		if strike then
			Tendrils.advanceHitstop(strike, clock, dt)
			if clock - strike.start - strike.frozenFor > strike.move.endAt then
				rig.strike = nil
			end
		end
		local want = alive and (rig.wantOut or clock < rig.predictedUntil)
		if not root or not torso or not lower then
			rig.folder.Parent = nil
			rig.swell = 0
			continue
		end
		-- the weight of them keeps the arms bent and off the hips
		Poses.stance(model, if want and rig.arms[1].growth.armour > 0 then "Laden" else nil)
		if want or rig.swell > 0 then
			advanceGrowth(rig, want, lower, torso.CFrame, clock, dt)
		end
		if rig.swell <= 0 then
			if rig.folder.Parent then
				rig.folder.Parent = nil
			end
			rig.rushed = false
			continue
		end
		if not rig.folder.Parent then
			rig.folder.Parent = fxFolder
			rig.live = false
			rig.tail.tipPos = lower.Position
			for _, arm in rig.arms do
				arm.tipPos = lower.Position
			end
		end
		if want and rig.rushed and not rig.strike then
			rig.rushed = not (rig.arms[1].growth.armour >= 1 and rig.arms[2].growth.armour >= 1 and rig.tail.growth.armour >= 1)
		end
		update(rig, root, torso, lower, clock, dt)
	end

	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

--- The first time a kit piece is drawn the engine builds its material, which
--- froze the first pull-out for a few frames. Draw each piece once after joining
--- instead, about a pixel wide in front of the camera.
local function warmUp(kit: Instance)
	local pieces: { BasePart } = {}
	for _, tpl in kit:GetChildren() do
		if tpl:IsA("MeshPart") then
			local p = tpl:Clone()
			p.Size = tpl.Size * 0.004
			p.Color = KIT_TINT
			p.CastShadow = false
			p.Parent = fxFolder
			table.insert(pieces, p)
		end
	end
	local untilT = os.clock() + 3
	while os.clock() < untilT do
		local cam = Workspace.CurrentCamera
		if cam then
			for i, p in pieces do
				p.CFrame = cam.CFrame * CFrame.new((i - #pieces / 2) * 0.05, 0, -3)
			end
		end
		RunService.RenderStepped:Wait()
	end
	for _, p in pieces do
		p:Destroy()
	end
end

-- ------------------------------------------------------------------ API
function Bellwether.init(folder: Folder, growCallback: GrowCallback)
	fxFolder = folder
	onGrow = growCallback
	Fire.init(folder)
	RunService:BindToRenderStep("HollowBellwether", Enum.RenderPriority.Character.Value + 5, step)
	-- fetch the kit early, or the first attack shows bare white meshes
	task.spawn(function()
		local kit = Shared:WaitForChild("BellwetherKit", 20)
		if kit then
			pcall(function()
				ContentProvider:PreloadAsync(kit:GetDescendants())
			end)
			warmUp(kit)
		end
	end)
end

--- The held block (F): the gauntlets close in front of the face (Poses) and stay until it is dropped.
function Bellwether.block(model: Model, on: boolean)
	if on or rigs[model] then
		local rig = getRig(model)
		rig.blocking = on
		if on then
			rig.strike = nil
			rig.shudderAt = -math.huge
		end
	end
end

--- A hit landed on the raised gauntlets.
function Bellwether.shudder(model: Model)
	local rig = rigs[model]
	if rig then
		rig.shudderAt = os.clock()
		local a, b = rig.arms[1], rig.arms[2]
		a.heat, b.heat = 1.6, 1.6
		local aim = model:GetPivot().LookVector
		local mid = (a.tipPos + b.tipPos) / 2 + aim * 0.8
		Fire.ring(mid, aim, 0.8, 4.4, 0.35)
		Fire.embers(mid, aim, 14, 34)
	end
end

function Bellwether.setOut(model: Model, out: boolean)
	if out or rigs[model] then
		local rig = getRig(model)
		rig.wantOut = out
		if not out then
			rig.blocking = false
			rig.predictedUntil = 0
			rig.strike = nil
		end
	end
end

--- Put this form away at once (the character switched to the other form).
function Bellwether.hide(model: Model)
	local rig = rigs[model]
	if rig then
		rig.blocking = false
		rig.wantOut = false
		rig.predictedUntil = 0
		rig.strike = nil
		rig.hurry = true
	end
end

--- What a move does to the air and the road: fire dragged behind the fists, a ring of it where
--- they land, a pillar and burning road under a slam.
local function impactAt(model: Model, rig: Rig, strike: Strike)
	local id = strike.move.id
	local function at(t: number, fn: (root: BasePart, aim: Vector3) -> ())
		task.delay(t, function()
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and model.Parent and rig.strike == strike then
				fn(root, root.CFrame.LookVector)
			end
		end)
	end
	-- fire dragged along a circle round the chest. tilt: degrees it rolls (90 stands it up)
	local function cut(t: number, tilt: number, def: Fire.Cut, up: number, ahead: number, side: number?)
		local face = if math.abs(tilt) < 45 then CFrame.Angles(math.rad(16), 0, 0) else CFrame.Angles(0, math.rad(if tilt > 90 then -28 else 28), 0)
		local place = CFrame.new(side or 0, up, -ahead) * face * CFrame.Angles(0, 0, math.rad(tilt))
		at(t, function(root)
			Fire.cut(function()
				return if root.Parent then root.CFrame * place else nil
			end, def)
		end)
	end
	local up = Vector3.yAxis
	local mine = model == Players.LocalPlayer.Character
	local hitAt = strike.move.hitAt
	if id == "Toll" or id == "Peal" then
		local s = if id == "Toll" then 1 else -1
		cut(hitAt - 0.12, -8 * s, { radius = 5.6, thick = 0.8, from = 100 * s, to = -38 * s, sweep = 0.12, fade = 0.3 }, 0.7, 0.4)
		at(hitAt - 0.02, function(root, aim)
			local fist = root.Position + aim * 5 + up * 0.8
			Fire.ring(fist, aim, 0.8, 4.8, 0.36, 2.5)
			Fx.airRing(fist, aim, 1, 4.5, 5, 0.2)
		end)
	elseif id == "Maw" then
		cut(hitAt - 0.11, -6, { radius = 5.4, thick = 0.8, from = 105, to = -8, sweep = 0.11, fade = 0.28 }, 0.7, 0.4)
		cut(hitAt - 0.11, 6, { radius = 5.4, thick = 0.8, from = -105, to = 8, sweep = 0.11, fade = 0.28 }, 0.7, 0.4)
		at(hitAt - 0.01, function(root, aim) -- the two fists ring together
			local clap = root.Position + aim * 4.6 + up * 0.8
			Fire.ring(clap, root.CFrame.RightVector, 0.6, 6, 0.42)
			Fire.burst(clap, up, 5)
			Fire.embers(clap, up, 14, 34)
			Fx.shockRing(clap, aim, 0.8, 5, 0.18)
		end)
	elseif id == "Knell" then
		for _, side in { -1, 1 } do
			cut(hitAt - 0.13, 90 + 9 * side, { radius = 6.6, thick = 0.8, from = 135, to = -48, sweep = 0.13, fade = 0.32 }, 0.5, 0.5, 1.1 * side)
		end
		at(hitAt, function(root, aim)
			local ground = root.Position + aim * 6 - up * 2
			for _, side in { -1, 1 } do
				Fx.slam(ground + root.CFrame.RightVector * (1.6 * side) - up * 0.5, side == 1)
			end
			Fire.scorch(ground, 15, { model, fxFolder })
			Fire.pillar(ground - up * 0.8, 3.4, 11, 0.7)
			Fire.burst(ground + up, up, 9)
			Fire.ring(ground - up * 0.6, up, 1.5, 14, 0.6)
			if mine then
				Fx.shake(0.6, 0.4)
			end
		end)
	elseif id == "Upheave" then
		for _, side in { -1, 1 } do
			cut(hitAt - 0.13, 90 + 8 * side, { radius = 6.2, thick = 0.8, from = -80, to = 110, sweep = 0.14, fade = 0.32 }, 0.6, 0.4, 1.1 * side)
		end
		at(hitAt - 0.01, function(root, aim)
			Fire.pillar(root.Position + aim * 4.5 - up * 2.8, 2, 9, 0.5)
			Fire.ring(root.Position + aim * 4.5 - up * 2.4, up, 1, 5.5, 0.4)
			Fire.embers(root.Position + aim * 4.5, up, 12, 40)
		end)
	elseif id == "Felling" then
		for _, side in { -1, 1 } do
			cut(hitAt - 0.12, 90 + 8 * side, { radius = 6.2, thick = 0.8, from = 125, to = -55, sweep = 0.12, fade = 0.3 }, 0.4, 0.4, 1.1 * side)
		end
		at(hitAt, function(root, aim)
			Fire.ring(root.Position + aim * 4.5 - up * 1.5, up, 1, 7, 0.4, -5)
		end)
	elseif id == "Stampede" then
		at(hitAt - 0.34, function(root, aim)
			local ground = root.Position - aim * 1.5 - up * 2
			Fx.slam(ground - up * 0.5, true) -- it pushes off
			Fire.ring(ground - up * 0.6, up, 1, 7, 0.45)
			Fire.scorch(ground, 7, { model, fxFolder })
			Fire.embers(ground + up * 0.6, up - aim, 14, 40)
			if mine then
				Fx.speedLines(0.4)
				Fx.punchFov(9, 0.45)
			end
		end)
		for k = 0, 3 do
			at(hitAt - 0.28 + 0.07 * k, function(root, aim)
				Fire.ring(root.Position + aim * 3.5 + up * 0.4, -aim, 1.2, 4.6, 0.36, 4)
				Fire.wake(root.Position - up * 2.9, aim) -- it leaves the road burning
				if k % 2 == 0 then
					Fx.afterimage(model, 0.24, MOLTEN.lit)
				end
			end)
		end
		at(hitAt - 0.03, function(root, aim)
			Fx.wake(root.Position, aim) -- the road splits ahead of the fists
			local front = root.Position + aim * 6 + up * 0.5
			Fire.burst(front, aim, 10)
			Fire.ring(front, aim, 1.5, 8.5, 0.5, 3)
			Fire.scorch(front - up * 2, 12, { model, fxFolder })
			if mine then
				Fx.shake(0.5, 0.35)
			end
		end)
	elseif id == "Devour" then
		at(hitAt - 0.08, function(root, aim)
			local from = root.Position + aim * 4 + up * 0.5
			Fire.ring(from, aim, 0.8, 4.4, 0.36, 5)
			Fire.embers(from, aim, 10, 46)
		end)
		at(hitAt, function()
			Fire.burst(rig.tail.tipPos, up, 6)
		end)
	end
end

--- A strike landed: it bursts into fire where it hit.
function Bellwether.hit(model: Model, pos: Vector3, aim: Vector3, heavy: boolean)
	local rig = rigs[model]
	Fire.burst(pos, aim + Vector3.new(0, 0.3, 0), if heavy then 8 else 5.5)
	if heavy or not rig then
		return
	end
	for _, arm in rig.arms do
		if arm.heat > 0.7 then
			arm.embers:Emit(10)
		end
	end
end

function Bellwether.strike(model: Model, moveId: string)
	local move = Kits.find(moveId)
	if not move then
		return
	end
	local rig = getRig(model)
	local now = os.clock()
	rig.strike = { move = move, start = now, frozenFor = 0, freezeUntil = 0 }
	impactAt(model, rig, rig.strike :: Strike)
	-- an NPC's attack pulls it out; a player's is only out while the server says so (1)
	if not Players:GetPlayerFromCharacter(model) then
		rig.predictedUntil = now + MarrowLash.MARROW_LINGER
	end
end

--- The strike was parried. The body reels (Poses); a biting tail catches on the guard, then goes
--- back to rest.
function Bellwether.deflect(model: Model)
	local rig = rigs[model]
	if not rig or rig.blocking then
		return
	end
	rig.strike = nil
	local tail = rig.tail
	if tail.strike then
		tail.strike = nil
		tail.deflectAt = os.clock()
		for i = 1, tail.nodes - 1 do
			tail.fromDirs[i] = tail.dirs[i]
			tail.fromLens[i] = tail.lens[i]
		end
	end
end

function Bellwether.freeze(model: Model, duration: number)
	local rig = rigs[model]
	local strike = rig and rig.strike
	if strike then
		strike.freezeUntil = math.max(strike.freezeUntil, os.clock() + duration)
	end
end

--- World position of the knuckles on this side, or of the tail's teeth.
function Bellwether.tip(model: Model, side: Side): Vector3?
	local rig = rigs[model]
	if not rig or rig.swell <= 0 then
		return nil
	end
	return if side == "R" then rig.arms[1].tipPos elseif side == "L" then rig.arms[2].tipPos else rig.tail.tipPos
end

return Bellwether
