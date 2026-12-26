--!strict
--[[
	Bellwether: the Chimera kagune (client only, purely visual).

	Two kinds of limb grow from one back. A pair of heavy arms, ringed with bone over green
	muscle, each ends in a ram-horned battering head and hangs over a shoulder. Below them one
	long scaled serpent, crested and horned, coils round the right hip with its head raised.
	Our own design; the parts are Blender meshes (blender/bellwether_kit.py) with a sculpted
	surface baked to colour, normal, roughness and glow maps (blender/bellwether_surface.py).
	Their MeshParts live in ReplicatedStorage.Hollow.Combat.BellwetherKit.

	The motion is Myriad's chain of fixed links (see the notes there), tuned heavier: it trails
	a turn further, carries through longer and comes back slower. What is new here is the
	serpent's jaw, which opens for a bite (BellwetherMoves.BITES) and snaps shut on the hit, and
	the dust and cracked road of the rams.

	Rendering: anchored MeshParts placed with one Workspace:BulkMoveTo per frame; sizes change
	only while growing or reaching.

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
local Block = require(Shared:WaitForChild("Block"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Fx = require(script.Parent:WaitForChild("Fx"))
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))

local Bellwether = {}

type Side = "R" | "L" | "Low"

-- ------------------------------------------------------------------ tuning
-- Overall size of the whole kagune: 1 is the large build, smaller keeps the
-- screen clear in fights. Visual only; hit range, damage and timing never change.
local KAGUNE_SIZE = 0.8

-- The pull-out, in seconds. The back swells, then each arm in turn tears through
-- the skin, slides out in three heaves while it uncurls, and last its armour
-- thickens and its spurs swing open from the root to the head.
local SWELL_TIME = 0.24 -- the bulge before the first arm breaks out
local TEAR_AT = { 0.24, 0.38, 0.5 } -- when each arm breaks the skin
local SLIDE_TIME = 0.95 -- one arm, wound to full length
local ARMOUR_FROM = 0.3 -- how far out (0..1) an arm is when its armour starts to open
local ARMOUR_TIME = 0.8
-- attacking before it is out: a striking arm must reach full length by the hit
local STRIKE_SLIDE_TIME, STRIKE_ARMOUR_TIME = 0.15, 0.3
local RUSH = 1.8 -- how much faster the other arms finish once a fight has started
local RETRACT_ARMOUR_TIME, RETRACT_SLIDE_TIME = 0.3, 0.6
local CURL = math.rad(230) -- how tightly a new arm is rolled up toward its spear
local STRAND_SNAP = 3.2 -- studs a strand of flesh stretches before it lets go
local STRANDS, STRAND_LINKS = 3, 5 -- per arm
local LUMP_COLOR = Color3.fromRGB(40, 24, 22)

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

-- the serpent's jaw, in radians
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
	Ram = { center = Vector3.new(0.0003, 0.1910, 0.7201), size = Vector3.new(3.2552, 2.1312, 2.8366), glow = { 1.5, 5 } },
	Plate = { center = Vector3.new(0, 0.1242, -0.0600), size = Vector3.new(1.2353, 0.9911, 1.2187) },
	Spur = { center = Vector3.new(-0.3225, 0.0002, -0.4140), size = Vector3.new(1.3810, 0.5143, 1.4890) },
	Head = { center = Vector3.new(0.0010, 0.0584, 0.6219), size = Vector3.new(1.5968, 1.2749, 2.9151), glow = { 2, 6 } },
	Jaw = { center = Vector3.new(0.0002, 0.0039, 0.5871), size = Vector3.new(0.8301, 0.6143, 1.8540), glow = { 1, 3 } },
	Crest = { center = Vector3.new(-0.2194, 0.0002, -0.2262), size = Vector3.new(0.9896, 0.2541, 1.1120) },
	Root = { center = Vector3.new(-0.0011, 0.0631, 0.1973), size = Vector3.new(1.5917, 1.5483, 1.2288), glow = { 1.2, 5 } },
	-- one link of the muscle in an arm, and one ring of the serpent; both repeat end to end
	Flesh = { center = Vector3.zero, size = Vector3.new(1, 0.8934, 1), glow = { 1.2, 5 } },
	Scale = { center = Vector3.new(0, 0.0474, 0), size = Vector3.new(1, 0.9073, 1), glow = { 1, 4 } },
}

--[[ Tail layouts. Offsets:
	anchor: in LowerTorso space (x right, y up, z back)
	c1, c2: Bezier controls of the strike curve, relative to the anchor in
	        HumanoidRootPart space (-z is forward)
	rest:   the idle coil: the direction of each link from the wound to the
	        spear, in HumanoidRootPart space. Neighbours turn by at most 32
	        degrees, so the gaps between plates stay narrow
	side:   which strike path of a move this tail follows (nil = the move's `low`)
	head:   what sits on its end: a battering ram, or the serpent's skull and jaw
	seed:   "arch" plates face the outside of a rearing arch, "up" for tails
	        that coil around the body
]]
type TailDef = {
	segs: number,
	spacing: number,
	width: number, -- body width at its widest
	head: "Ram" | "Head",
	headSize: number,
	root: number, -- size of the torn collar it grows from
	anchor: Vector3,
	c1: Vector3,
	c2: Vector3,
	rest: { Vector3 },
	side: Side?,
	seed: "arch" | "up",
	sway: Vector3, -- idle sway of the links (right, up, back), in radians
	bud: Vector3?, -- where the arm first points as it breaks out, folded like a wing
	phase: number,
}

local TAIL_DEFS: { TailDef } = {
	{ -- right arm: out clear of the over-the-shoulder view, up, and forward with
		-- the ram hanging level beside the head
		segs = 5,
		spacing = 1.75,
		width = 2.1,
		head = "Ram",
		headSize = 1.65,
		root = 1.5,
		anchor = Vector3.new(0.42, 0.35, 0.25),
		c1 = Vector3.new(4.2, 2.2, 3.6),
		c2 = Vector3.new(7.0, 5.4, -1.2),
		rest = {
			Vector3.new(0.78, 0.12, 0.61),
			Vector3.new(0.83, 0.48, 0.28),
			Vector3.new(0.68, 0.71, -0.18),
			Vector3.new(0.40, 0.62, -0.67),
			Vector3.new(0.14, 0.24, -0.96),
		},
		side = "R",
		seed = "arch",
		sway = Vector3.new(0.035, 0.03, 0.03),
		phase = 0,
		bud = Vector3.new(0.42, 0.72, 0.55),
	},
	{ -- left arm: lower and wider, so the pair never reads as a mirror image
		segs = 5,
		spacing = 1.75,
		width = 2.0,
		head = "Ram",
		headSize = 1.55,
		root = 1.45,
		anchor = Vector3.new(-0.42, 0.35, 0.25),
		c1 = Vector3.new(-4.2, 1.4, 3.6),
		c2 = Vector3.new(-7.2, 4.4, -1.6),
		rest = {
			Vector3.new(-0.88, -0.04, 0.47),
			Vector3.new(-0.94, 0.30, 0.15),
			Vector3.new(-0.80, 0.55, -0.24),
			Vector3.new(-0.48, 0.55, -0.68),
			Vector3.new(-0.16, 0.20, -0.97),
		},
		side = "L",
		seed = "up",
		sway = Vector3.new(0.035, 0.035, 0.03),
		phase = 2.1,
		bud = Vector3.new(-0.55, 0.5, 0.67),
	},
	{ -- the serpent: low out of the small of the back, round the right hip, head raised
		segs = 12,
		spacing = 1.08,
		width = 1.35,
		head = "Head",
		headSize = 1.3,
		root = 1.05,
		anchor = Vector3.new(0, -0.15, 0.32),
		c1 = Vector3.new(3.4, -1.4, 4.2),
		c2 = Vector3.new(5.6, -1.6, -3.6),
		rest = {
			Vector3.new(0.35, -0.42, 0.84),
			Vector3.new(0.66, -0.42, 0.62),
			Vector3.new(0.88, -0.26, 0.38),
			Vector3.new(0.99, -0.08, 0.06),
			Vector3.new(0.95, -0.02, -0.30),
			Vector3.new(0.76, 0.02, -0.65),
			Vector3.new(0.48, 0.14, -0.87),
			Vector3.new(0.20, 0.38, -0.90),
			Vector3.new(0.00, 0.66, -0.75),
			Vector3.new(-0.08, 0.80, -0.60),
			Vector3.new(-0.06, 0.58, -0.81),
			Vector3.new(0.00, 0.10, -0.99),
		},
		side = nil,
		seed = "up",
		sway = Vector3.new(0.10, 0.06, 0.06),
		phase = 4.4,
		bud = Vector3.new(0.3, -0.25, 0.92),
	},
}

-- the layouts above are drawn at size 1
for _, def in TAIL_DEFS do
	def.spacing *= KAGUNE_SIZE
	def.width *= KAGUNE_SIZE
	def.headSize *= KAGUNE_SIZE
	def.root *= KAGUNE_SIZE
	def.c1 *= KAGUNE_SIZE
	def.c2 *= KAGUNE_SIZE
end

-- ------------------------------------------------------------------ types
-- one link of a limb: a bone ring and its two spurs, or a ring of scales and its crest
type Seg = { body: BasePart, trim: { BasePart } }

type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number }

type Tail = {
	def: TailDef,
	nodes: number,
	segs: { Seg },
	head: BasePart,
	jaw: BasePart?,
	-- one continuous muscle per tail: overlapping textured links along a smooth
	-- curve through the nodes, slimmer than the plates
	flesh: { BasePart },
	glowing: { { sa: SurfaceAppearance, day: number, night: number, flesh: boolean } },
	glowKey: number?,
	wound: BasePart,
	lump: BasePart?, -- the bulge in the back; the middle arm carries it for all three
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
	-- the pull-out
	wait: number, -- seconds until this arm breaks out
	out: number, -- 0..1: how far it has slid out of the wound
	armour: number, -- 0..1: how far its armour has opened
	tore: boolean,
	spread: boolean,
	nextDrip: number,
	girth: { number }, -- size of the body at each node, 1 when grown
	bloom: { number }, -- how far the blades at each node have opened, 1 when grown
	strands: { BasePart },
	strandsShown: boolean,
}

export type GrowEvent = "swell" | "tear" | "spread" | "drip" | "retract"

type Rig = {
	model: Model,
	folder: Model,
	tails: { Tail },
	light: PointLight,
	live: boolean,
	swell: number, -- 0..1: the bulge in the back; above 0 while any of it is out
	rushed: boolean, -- an attack interrupted the pull-out
	hurry: boolean, -- put away for the other form
	retracting: boolean,
	wantOut: boolean,
	predictedUntil: number,
	strike: Strike?,
	block: Strike?, -- the held shell: Carapace's wrap without an end until it is released
	shudderAt: number,
	lastYaw: number?,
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
local CORE_SUB = 3 -- muscle links per ring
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

--- Thickness along a limb (u: 0 = root, 1 = head). An arm grows heavier toward its ram;
--- the serpent is thickest a third of the way along and slim behind the skull.
local function widthAt(def: TailDef, u: number): number
	if def.head == "Ram" then
		return 0.80 + 0.22 * u
	end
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

--- Which way each plate's back faces in the idle coil: the outside of the bend,
--- so the coil curls over the back like a real centipede. Where a coil has no
--- clear bend the back carries over from its neighbour, so it never flips.
local function restFrames(def: TailDef): ({ Vector3 }, { Vector3 })
	local links = #def.rest
	local dirs = table.create(links, Vector3.zero)
	for i, d in def.rest do
		dirs[i] = d.Unit
	end
	local lines: { Vector3 } = {}
	nodeLines(dirs, lines)
	local seed = if def.seed == "arch" then Vector3.xAxis:Cross(lines[1]) else Vector3.yAxis
	local back = square(seed, lines[1], Vector3.zAxis)
	local backs: { Vector3 } = {}
	for i = 2, links do
		-- 0.1 (about a 6 degree bend) already outweighs the neighbour's back
		local outside = (dirs[i - 1] - dirs[i]) * 10
		local carried = if i == 2 then Vector3.zero else transport(back, lines[i - 1], lines[i])
		back = square(outside + carried * 0.6, lines[i], back)
		backs[i] = back
	end
	backs[1] = transport(backs[2], lines[2], lines[1])
	backs[links + 1] = transport(backs[links], lines[links], lines[links + 1])
	return lines, backs
end

-- ------------------------------------------------------------------ build
local function buildTail(def: TailDef, index: number, folder: Model): Tail
	local segs: { Seg } = {}
	for i = 1, def.segs do
		local tag = index .. "_" .. i
		segs[i] = if def.head == "Ram"
			then { body = kitPart("Plate" .. tag, "Plate", folder), trim = { kitPart("SpurR" .. tag, "Spur", folder), kitPart("SpurL" .. tag, "Spur", folder) } }
			else { body = kitPart("Scale" .. tag, "Scale", folder), trim = { kitPart("Crest" .. tag, "Crest", folder) } }
	end
	local nodes = def.segs + 1
	local flesh: { BasePart } = {}
	if def.head == "Ram" then -- the serpent's scales close all round, so nothing shows inside
		for k = 1, def.segs * CORE_SUB do
			flesh[k] = kitPart("Flesh" .. index .. "_" .. k, "Flesh", folder)
		end
	end
	-- at night a soft light above the middle of the back picks out its surface
	-- (HollowDayNight switches it)
	local lamp = Instance.new("Attachment")
	lamp.Name = "BackLight"
	lamp.Position = Vector3.new(0, 4.5 * KAGUNE_SIZE, 0)
	lamp.Parent = segs[math.ceil(def.segs * 0.6)].body
	local soft = Instance.new("PointLight")
	soft.Color = Color3.fromRGB(214, 206, 226)
	soft.Range = 11
	soft.Brightness = 0.7
	soft.Shadows = false
	soft.Enabled = false
	soft.Parent = lamp
	CollectionService:AddTag(soft, "HollowNightLight")
	local strands: { BasePart } = {}
	if def.bud then
		for k = 1, STRANDS * STRAND_LINKS do
			strands[k] = kitPart("Strand" .. index .. "_" .. k, "Flesh", folder)
		end
	end
	local lump: BasePart? = nil
	if def.bud and not def.side then
		local p = Instance.new("Part")
		p.Name = "Lump"
		p.Material = Enum.Material.SmoothPlastic
		p.Color = LUMP_COLOR
		p.Size = Vector3.one * 0.05
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		local ball = Instance.new("SpecialMesh")
		ball.MeshType = Enum.MeshType.Sphere
		ball.Parent = p
		p.Parent = folder
		lump = p
	end
	local restLines, restBacks = restFrames(def)
	local tail: Tail = {
		def = def,
		nodes = nodes,
		segs = segs,
		head = kitPart(def.head .. index, def.head, folder),
		jaw = if def.head == "Head" then kitPart("Jaw" .. index, "Jaw", folder) else nil,
		flesh = flesh,
		glowing = {},
		wound = kitPart("Root" .. index, "Root", folder),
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
		wait = 0,
		out = 0,
		armour = 0,
		tore = false,
		spread = false,
		nextDrip = 0,
		girth = table.create(nodes, 1),
		bloom = table.create(nodes, 1),
		strands = strands,
		strandsShown = true,
	}
	local function lit(p: BasePart?, kind: string)
		local glow, sa = KIT[kind].glow, p and p:FindFirstChildOfClass("SurfaceAppearance")
		if glow and sa then
			table.insert(tail.glowing, { sa = sa, day = glow[1], night = glow[2], flesh = kind == "Flesh" })
		end
	end
	for _, seg in segs do
		lit(seg.body, if def.head == "Ram" then "Plate" else "Scale")
	end
	for _, f in flesh do
		lit(f, "Flesh")
	end
	lit(tail.head, def.head)
	lit(tail.jaw, "Jaw")
	lit(tail.wound, "Root")
	return tail
end

local function buildRig(model: Model): Rig
	local folder = Instance.new("Model")
	folder.Name = "Bellwether_" .. model.Name
	local tails: { Tail } = {}
	for i, def in TAIL_DEFS do
		tails[i] = buildTail(def, i, folder)
	end

	local light = Instance.new("PointLight")
	light.Name = "WoundLight"
	light.Color = Color3.fromRGB(255, 150, 52)
	light.Range = 7
	light.Brightness = 0.5
	light.Shadows = false
	light.Parent = tails[1].wound
	CollectionService:AddTag(light, "HollowNightLight")

	local rig: Rig = {
		model = model,
		folder = folder,
		tails = tails,
		light = light,
		live = false,
		swell = 0,
		rushed = false,
		hurry = false,
		retracting = false,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		block = nil,
		shudderAt = -math.huge,
		lastYaw = nil,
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

--- The strike path this tail follows in a move, if it takes part.
local function pathFor(def: TailDef, move: MarrowLash.Move): { MarrowLash.Waypoint }?
	if def.side then
		return move.tendrils[def.side]
	end
	return move.low
end

--- The block: the arms come round from both sides until the two rams butt together in front,
--- and the serpent winds round the legs. Fills strikeDirs and strikeLens like strikePose.
--- `squeeze` scales it round the body.
local function wrapPose(def: TailDef, anchor: Vector3, links: number, squeeze: number)
	local turn = if def.side == "L" then -1 else 1
	local radius = squeeze * (if def.side then 3.1 else 2.5)
	local low = if def.side then 0.1 else -1.5
	local high = if def.side then 0.5 else -0.9
	local from = anchor
	for i = 1, links do
		local a = 0.4 + (i - 1) * def.spacing / radius
		local r = radius * (0.65 + 0.35 * smooth(i / 2))
		local p = Vector3.new(math.sin(a) * r * turn, low + (high - low) * i / links, math.cos(a) * r)
		local d = p - from
		strikeDirs[i] = d.Unit
		strikeLens[i] = math.clamp(d.Magnitude, def.spacing * 0.6, def.spacing)
		from += strikeDirs[i] * strikeLens[i]
	end
end

--- How far the serpent's jaw is open: a slow breath at rest, wide before a bite, shut on it.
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

--- Place every part of a tail along its nodes (pos, tangents, dorsal, lens).
--- girth and bloom say how grown each node is; striking: 0..1.
local function drawTail(rig: Rig, tail: Tail, striking: number, clock: number)
	local def, nodes = tail.def, tail.nodes
	local pos, tangents = tail.pos, tail.tangents
	local girth, bloom = tail.girth, tail.bloom

	-- links ------------------------------------------------------------------
	local W, arm = def.width, def.head == "Ram"
	local links = nodes - 1
	for i = 1, links do
		local seg = tail.segs[i]
		local a, b = pos[i], pos[i + 1]
		local d = b - a
		local len = d.Magnitude
		local T = if len > 1e-3 then d / len else tangents[i]
		local N = square(tail.dorsal[i] + tail.dorsal[i + 1], T, tail.dorsal[i])
		local B = T:Cross(N)
		local P = (a + b) * 0.5
		local gw, open = (girth[i] + girth[i + 1]) * 0.5, (bloom[i] + bloom[i + 1]) * 0.5
		local w = W * widthAt(def, (i - 0.5) / links) * gw
		if arm then
			-- a young ring is a short island of bone on the raw muscle; it closes up as it hardens
			putKit(seg.body, P, B, T, Vector3.new(w, math.max(len, 0.02) * (0.6 + 0.4 * open), w))
			for side = 0, 1 do
				local s = if side == 0 then 1 else -1
				local j = ((i * 7 + side * 3) % 5) / 4 - 0.5 -- fixed -0.5..0.5, so the rows are not a comb
				local size = w * (0.56 + 0.12 * j) * (0.3 + 0.7 * open)
				local out = B * (s * (0.25 + 0.75 * open)) + N * ((0.5 + 0.2 * j) * open) + T * ((0.1 - 0.12 * striking) * open - 1.1 * (1 - open))
				putKit(seg.trim[side + 1], P + B * (s * w * 0.44) + N * (w * 0.22), out, T, Vector3.new(size, size, size))
			end
		else
			-- each ring of scales runs on under the next, so no gap opens on a bend
			putKit(seg.body, P, B, T, Vector3.new(w, math.max(len, 0.02) * 1.36, w))
			local size = 0.92 * KAGUNE_SIZE * gw * (0.25 + 0.75 * open) * (1.1 - 0.35 * (i / links))
			putKit(seg.trim[1], P + N * (w * 0.44), N * (0.2 + 0.8 * open) - T * (0.9 * (1 - open)), T, Vector3.new(size, size, size))
		end
	end

	-- head -------------------------------------------------------------------
	do
		local P = pos[nodes]
		local T = pos[nodes] - pos[nodes - 1]
		T = if T.Magnitude > 1e-3 then T.Unit else tangents[nodes]
		local N = square(tail.dorsal[nodes], T, tail.dorsal[nodes - 1])
		local B = T:Cross(N)
		local size = def.headSize * girth[nodes]
		local v = Vector3.new(size, size, size)
		local jaw = tail.jaw
		if jaw then
			-- the skull lifts as the jaw drops, both about the hinge
			local gape = jawAngle(rig, clock)
			local lift = gape * 0.3
			local up = T * math.cos(lift) + N * math.sin(lift)
			local at = P + T * (0.2 * size)
			putKit(tail.head, at, B, up, v)
			local drop = gape - lift
			local skullUp = N * math.cos(lift) - T * math.sin(lift)
			putKit(jaw, at + up * (HINGE.Y * size) + skullUp * (HINGE.Z * size), B, T * math.cos(drop) - N * math.sin(drop), v)
		else
			putKit(tail.head, P, B, T, v)
		end
		tail.tipPos = P + T * (2 * size)
	end

	-- what glows: raw muscle shines hotter and cools as the bone closes over it
	do
		local raw = math.round((1 - tail.armour) * 6)
		local key = raw + (if isNight then 10 else 0)
		if tail.glowKey ~= key then
			tail.glowKey = key
			for _, g in tail.glowing do
				g.sa.EmissiveStrength = (if isNight then g.night else g.day) * (if g.flesh then 1 + raw / 6 * (if isNight then 0.6 else 1.6) else 1)
			end
		end
	end

	-- the muscle of an arm: a Catmull-Rom curve through every node, inside the rings
	local flesh = tail.flesh
	if #flesh > 0 then
		local pumping = tail.out > 0 and tail.out < 1
		local pump = (tail.out * 3) % 1 * 1.5 - 0.25
		local k = 0
		local prevQ = pos[1]
		for i = 1, links do
			local p0, p1, p2, p3 = pos[math.max(i - 1, 1)], pos[i], pos[i + 1], pos[math.min(i + 2, nodes)]
			for j = 1, CORE_SUB do
				local t = j / CORE_SUB
				local t2, t3 = t * t, t * t * t
				local q = 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t3)
				local u = (i - 1 + t) / links
				local young = math.max(girth[i] + (girth[i + 1] - girth[i]) * t, 0.42)
				local w = W * widthAt(def, u) * young * 0.8 * (0.8 + 0.2 * smooth(u / 0.12))
				if pumping then
					-- each heave pumps a swelling along the raw muscle, wound to head
					local at = (u - pump) / 0.13
					w *= 1 + 0.4 * (1 - tail.armour) * math.exp(-at * at)
				end
				k += 1
				local d = q - prevQ
				local len = d.Magnitude
				local x = if len > 1e-4 then d / len else tangents[i]
				local dn = tail.dorsal[i]:Lerp(tail.dorsal[i + 1], t)
				putKit(flesh[k], (q + prevQ) * 0.5, x:Cross(dn), x, Vector3.new(w, math.max(len, 0.01) * 1.25, w))
				prevQ = q
			end
		end
	end
end

--- How far out an arm is at time x (0..1) of its slide: three heaves, each
--- slowing almost to a stop but never slipping back.
local function heave(x: number): number
	local w = 3 * 2 * math.pi
	return x - 0.85 * math.sin(w * x) / w
end

local linkDirs: { Vector3 } = {}
local linkBacks: { Vector3 } = {}

--- Turn a finished pose into a half-grown one. The arm slides out along its own
--- curve, spear first, so nothing is squashed or stretched: segments still inside
--- wait in the wound. What is out is folded toward `bud` and rolled up at the
--- spear like a new fern, and opens as it lengthens.
local function growPose(tail: Tail, rot: CFrame, clock: number, still: number)
	local def, nodes = tail.def, tail.nodes
	local links = nodes - 1
	local pos, lens, girth, bloom = tail.pos, tail.lens, tail.girth, tail.bloom
	if tail.out >= 1 and tail.armour >= 1 then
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
	local len = total * heave(tail.out)
	local hidden = total - len
	local fold = (1 - smooth(tail.out / 0.92)) * (1 - still)
	local bud = rot:VectorToWorldSpace((def.bud or Vector3.zAxis).Unit)
	local along = -hidden -- distance of a node from the wound
	local at = pos[1]
	for i = 1, nodes do
		if i > 1 then
			local before = math.max(along, 0)
			along += lens[i - 1]
			local s = math.max(along, 0)
			if tail.out < 1 then
				-- the direction the finished arm has at this distance from the wound
				local x = math.clamp((s + before) * 0.5 / total * links + 0.5, 1, links)
				local k = math.min(math.floor(x), links - 1)
				local straight = turnTo(linkDirs[k], linkDirs[k + 1], x - k)
				local bx = math.clamp(s / total * links + 1, 1, nodes)
				local bk = math.min(math.floor(bx), nodes - 1)
				local back = square(linkBacks[bk]:Lerp(linkBacks[bk + 1], bx - bk), straight, linkBacks[bk])
				local dir = turnTo(straight, bud, fold * 0.8)
				back = square(transport(back, straight, dir), dir, back)
				if fold > 0 and s > 0 then
					-- rolled up toward the belly, tightest at the spear, and shaking with effort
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
		-- each part swells as it leaves the wound, then thickens root to spear
		local u = (i - 1) / links
		local free = math.max(smooth(along / (def.spacing * 1.1)), smooth((tail.out - 0.85) / 0.15))
		local ripe = smooth(tail.armour * 1.8 - u * 0.8)
		local open = math.clamp(tail.armour * 2.6 - u * 1.6, 0, 1)
		girth[i] = math.max(free * (0.55 + 0.45 * ripe), 0.02)
		bloom[i] = free * (1 - (1 - open) ^ 3)
	end
	-- the spear is a small thorn when it breaks the skin
	local thorn = if tail.out >= 1 then 1 else 0.22 + 0.78 * smooth(len / (def.spacing * 3))
	girth[nodes] = thorn * (0.7 + 0.3 * smooth(tail.armour * 1.8 - 0.8)) * math.max(smooth(tail.out / 0.03), 0.03)
end

--- Cords of muscle. Before an arm breaks out they strain across the bulge in the
--- back; once it has torn through they are strands hanging between the wound and
--- the arm, which sag, thin out as they stretch, and let go.
local function drawStrands(tail: Tail, index: number, swell: number, lower: BasePart, tcf: CFrame, clock: number)
	local show = swell > 0 and tail.out < 1
	if not show and not tail.strandsShown then
		return
	end
	tail.strandsShown = show
	local base = lower.CFrame
	local anchor = tail.pos[1]
	local reach = (tail.pos[tail.nodes] - anchor).Magnitude
	local torn = smooth(tail.out / 0.16)
	local side, up = tcf.RightVector, tcf.UpVector
	local size = KAGUNE_SIZE * swell
	for j = 1, STRANDS do
		-- its place across the bulge, -1 to 1, the three arms' cords interleaved
		local x = ((j - 1) * 3 + index - 5) / 4.4
		local bow = math.sqrt(1 - x * x) * (1 + 0.08 * math.sin(clock * 24 + j + index))
		local a = j / STRANDS * 2 * math.pi + tail.def.phase
		local lip = anchor - tcf.LookVector * 0.3 + (side * math.cos(a) + up * math.sin(a)) * 0.32
		-- each one holds on to a different place and gives way at a different length
		local snap = STRAND_SNAP * (0.55 + 0.45 * j / STRANDS)
		local node = tail.nodes - (j - 1)
		local hold = tail.pos[node] + tail.dorsal[node] * (if j % 2 == 0 then 0.2 else -0.2)
		local stretch = reach / snap
		local cord = (0.24 - 0.06 * math.abs(x)) * size
		local lean = if (j + index) % 2 == 0 then 0.3 else -0.24 -- they cross over each other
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

	-- 1. a new strike for this tail starts from whatever pose it is in ----------
	local current = rig.strike
	if current and current ~= tail.strike and (current.move.wrap or pathFor(def, current.move)) then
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
	local path = if strike then pathFor(def, strike.move) else nil
	local frame = root.CFrame
	if strike and (path or strike.move.wrap) then
		local move = strike.move
		lt = clock - strike.start - strike.frozenFor
		blendIn = smooth(lt / STRIKE_BLEND)
		if move.heavy then
			hold, recover = RECOVER_HOLD_HEAVY, RECOVER_TIME_HEAVY
		end
		local from = frame:PointToObjectSpace(anchor)
		if path then
			strikePose(def, path, move, lt, from, links)
		else
			wrapPose(def, from, links, if move.id == "Block" then Block.squeeze(clock, rig.shudderAt) else 1)
		end
	end
	-- faster than any run: the tails stream out behind the body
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

	drawTail(rig, tail, striking, clock)
	drawStrands(tail, table.find(rig.tails, tail) or 1, smooth(rig.swell), lower, tcf, clock)

	-- 5. the wound: a wet lump swells and throbs under the skin before an arm breaks
	-- through, then sinks back and leaves a collar of muscle tight around the root
	local back, up = -tcf.LookVector, tcf.UpVector
	local strain = 1 - smooth(tail.out / 0.5)
	local swell = smooth(rig.swell)
	local lump = tail.lump
	if lump then
		local size = swell * (0.3 + strain * (0.7 + 0.07 * math.sin(clock * 24)))
		lump.Size = Vector3.new(1.8, 1.5, 1.05) * KAGUNE_SIZE * math.max(size, 0.02)
		table.insert(bulkParts, lump)
		table.insert(bulkCFrames, CFrame.fromMatrix(anchor + up * 0.2 + back * 0.12, up:Cross(back), up, back))
	end
	local collar = def.root * math.max(swell * smooth(tail.out / 0.25), 0.02)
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
	if not want then
		if not rig.retracting then
			rig.retracting = true
			tell("retract", 0, home, back)
		end
		local pace = if rig.hurry then 1.8 else 1
		local inside = true
		for _, tail in rig.tails do
			tail.armour = math.max(0, tail.armour - pace * dt / RETRACT_ARMOUR_TIME)
			if tail.armour < 0.6 then
				tail.out = math.max(0, tail.out - pace * dt / RETRACT_SLIDE_TIME)
			end
			inside = inside and tail.out <= 0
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
		for i, tail in rig.tails do
			tail.wait = TEAR_AT[i]
			tail.tore, tail.spread = false, false
			tail.out, tail.armour = 0, 0
			tail.nextDrip = 0
		end
		tell("swell", 0, home, back)
	end
	rig.swell = math.min(1, rig.swell + dt / (if strike then 0.05 else SWELL_TIME))
	local pace = if rig.rushed then RUSH else 1
	for i, tail in rig.tails do
		local slide, open = SLIDE_TIME / pace, ARMOUR_TIME / pace
		if strike and (strike.move.wrap or pathFor(tail.def, strike.move)) then
			tail.wait = 0
			slide, open = STRIKE_SLIDE_TIME, STRIKE_ARMOUR_TIME
		end
		tail.wait -= dt * pace
		if tail.wait > 0 then
			continue
		end
		tail.out = math.min(1, tail.out + dt / slide)
		if not tail.tore then
			tail.tore = true
			tell("tear", i, (lower.CFrame * CFrame.new(tail.def.anchor + Vector3.new(0, 0, 0.35))).Position, back)
		end
		if tail.out > ARMOUR_FROM then
			tail.armour = math.min(1, tail.armour + dt / open)
			if not tail.spread then
				tail.spread = true
				tell("spread", i, tail.pos[tail.nodes // 2], back)
			end
		end
		if tail.out < 1 and rig.live and clock > tail.nextDrip then
			tail.nextDrip = clock + 0.06
			tell("drip", i, tail.pos[math.random(tail.nodes // 2, tail.nodes)], tail.tangents[tail.nodes])
		end
	end
end

local function update(rig: Rig, root: BasePart, torso: BasePart, lower: BasePart, clock: number, dt: number)
	local tcf = torso.CFrame
	-- how far the body turned since the last frame (skipped if it is lying down)
	local look = root.CFrame.LookVector
	local turned = 0
	if math.abs(look.Y) < 0.9 then
		local yaw = math.atan2(-look.X, -look.Z)
		if rig.lastYaw and rig.live then
			turned = (yaw - rig.lastYaw + math.pi) % (2 * math.pi) - math.pi
		end
		rig.lastYaw = yaw
	end
	for _, tail in rig.tails do
		updateTail(rig, tail, root, lower, tcf, clock, dt, turned)
	end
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
			for _, tail in rig.tails do
				tail.tipPos = lower.Position
			end
		end
		if want and rig.rushed and not rig.strike then
			local done = true
			for _, tail in rig.tails do
				done = done and tail.armour >= 1
			end
			rig.rushed = not done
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

local function release(rig: Rig)
	local held = rig.block
	if held then
		rig.block = nil
		-- from here it opens again
		local lt = os.clock() - held.start - held.frozenFor
		held.move.settleAt = lt - RECOVER_HOLD
		held.move.endAt = lt + RECOVER_STAGGER + RECOVER_TIME
	end
end

--- The held block (F): the tails close round the body and stay until it is dropped.
function Bellwether.block(model: Model, on: boolean)
	if not on then
		local rig = rigs[model]
		if rig then
			release(rig)
		end
		return
	end
	local rig = getRig(model)
	release(rig)
	local move = table.clone(Kits.find("Carapace") :: MarrowLash.Move)
	move.id = "Block"
	move.settleAt, move.endAt = math.huge, math.huge
	local held: Strike = { move = move, start = os.clock(), frozenFor = 0, freezeUntil = 0 }
	rig.strike, rig.block = held, held
	rig.shudderAt = -math.huge
end

--- A hit landed on the closed shell.
function Bellwether.shudder(model: Model)
	local rig = rigs[model]
	if rig then
		rig.shudderAt = os.clock()
	end
end

function Bellwether.setOut(model: Model, out: boolean)
	if out or rigs[model] then
		local rig = getRig(model)
		rig.wantOut = out
		if not out then
			release(rig)
			rig.predictedUntil = 0
			rig.strike = nil
		end
	end
end

--- Put this form away at once (the character switched to the other form).
function Bellwether.hide(model: Model)
	local rig = rigs[model]
	if rig then
		release(rig)
		rig.wantOut = false
		rig.predictedUntil = 0
		rig.strike = nil
		rig.hurry = true
	end
end

--- Dust, cracked road and shaken air where the rams come down.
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
	local mine = model == Players.LocalPlayer.Character
	local hitAt = strike.move.hitAt
	if id == "Toll" or id == "Peal" then
		at(hitAt - 0.02, function(root, aim)
			Fx.airRing(root.Position + aim * 9 + Vector3.new(0, 1, 0), aim, 1, 4.5, 5, 0.2)
		end)
	elseif id == "Knell" then
		at(hitAt, function(root, aim)
			for _, side in { -1, 1 } do
				Fx.slam(root.Position + aim * 9 + root.CFrame.RightVector * (2.2 * side) - Vector3.new(0, 2.5, 0), side == 1)
			end
			Fx.crater(root.Position + aim * 9, 5, 12)
			Fx.shockRing(root.Position + aim * 9 - Vector3.new(0, 2.4, 0), Vector3.yAxis, 2, 13, 0.3)
			if mine then
				Fx.shake(0.6, 0.4)
			end
		end)
	elseif id == "Stampede" then
		at(hitAt - 0.34, function(root, aim)
			Fx.slam(root.Position - aim * 1.5 - Vector3.new(0, 2.5, 0), true) -- it pushes off
			if mine then
				Fx.speedLines(0.4)
				Fx.punchFov(9, 0.45)
			end
		end)
		for k = 0, 2 do
			at(hitAt - 0.28 + 0.08 * k, function(root, aim)
				Fx.airRing(root.Position + aim * 5 + Vector3.new(0, 0.6, 0), aim, 2.5, 6, -8, 0.22)
			end)
		end
		at(hitAt - 0.03, function(root, aim)
			Fx.wake(root.Position, aim) -- the road splits ahead of the rams
			Fx.shockRing(root.Position + aim * 9, aim, 2, 9, 0.22)
			if mine then
				Fx.shake(0.5, 0.35)
			end
		end)
	elseif id == "Devour" then
		at(hitAt - 0.06, function(root, aim)
			Fx.shockRing(root.Position + aim * 6 + Vector3.new(0, 0.6, 0), aim, 0.8, 4, 0.16)
		end)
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

--- The strike was parried: each striking tail catches on the guard, then goes back to rest.
function Bellwether.deflect(model: Model)
	local rig = rigs[model]
	if not rig or rig.block then
		return
	end
	rig.strike = nil
	for _, tail in rig.tails do
		if tail.strike then
			tail.strike = nil
			tail.deflectAt = os.clock()
			for i = 1, tail.nodes - 1 do
				tail.fromDirs[i] = tail.dirs[i]
				tail.fromLens[i] = tail.lens[i]
			end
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

--- World position of the front of the head that strikes on this side.
function Bellwether.tip(model: Model, side: Side): Vector3?
	local rig = rigs[model]
	if not rig or rig.swell <= 0 then
		return nil
	end
	for _, tail in rig.tails do
		if (tail.def.side or "Low") == side then
			return tail.tipPos
		end
	end
	return nil
end

return Bellwether
