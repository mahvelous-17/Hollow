--!strict
--[[
	Myriad — the armoured, segmented kagune form (client only, purely visual).

	Three heavy segmented tails tear out of the lower back and coil around the
	body: the main tail rears behind the back and hangs its spear tip over the
	right shoulder, the second wraps around the left side to the front at waist
	height, the third sweeps low around the right leg. It is our own design in
	the game's blood-and-bone palette.

	Each tail segment:
	  * a flat armoured body segment, twice as wide as tall like a centipede's:
	    an arched back plate over a set-back flank and a flat belly, its rear
	    lip raked into three points;
	  * wet muscle between the plates that glows from its clefts (an emissive
	    mask, turned up at night);
	  * rose light in the seams of the armour, the grooves and edges of the
	    blades and the veins of the spear. It runs from the wound to the spear in
	    slow pulses, and a wind-up fills the whole tail with it until the hit;
	  * a large hooked sickle blade on each side that sweeps back toward the
	    root, and a hooked dorsal spike on every other segment;
	The tip is a flat lance head.

	The plate, blade, spike and spear are Blender meshes (blender/myriad_kit.py)
	with a sculpted surface baked to colour, normal, roughness and metalness
	maps (blender/myriad_surface.py). Their MeshParts live in
	ReplicatedStorage.Hollow.Combat.MyriadKit; if that folder is missing the
	same meshes load as FileMesh parts with the colour map only.

	Motion: nothing here is a spring that can ring. A tail is a chain of fixed
	length links, and each link only stores which way it points relative to the
	body. A pose (the idle coil, or the move's R / L strike path shared with the
	Marrow tendrils) gives the directions, and the chain is laid out from the
	wound, so segments never stretch or buckle at rest. Weight comes from:
	  * turning: every link trails the body's heading through a critically damped
	    filter, slower toward the spear, so a turn drags the tail round once and
	    it stops without swinging past;
	  * attacks: the tip rides the strike path exactly (contact stays on the hit
	    frame), carries through a little, holds, then each link eases back to the
	    coil once, root first and spear last.
	Each plate's back is carried along with its link and lines up with the coil's
	bend, so the tail curls over its back or belly and never rolls or flips.
	The idle sway is a slow travelling wave; nothing in it is random.

	Rendering: anchored parts (kit MeshParts only) placed
	with one Workspace:BulkMoveTo per frame; sizes change only while growing.

	Pull-out: the back swells, each arm in turn tears through and slides out of
	the wound spear first along the curve it will rest in, folded and rolled up
	like a new wing, trailing strands of flesh. It heaves three times, uncurls,
	then its armour thickens and its blades swing open from root to spear. An
	attack hurries the arms it needs so they still arrive on the hit frame. The
	stages are reported through the callback given to init (see GrowEvent).

	API mirrors Tendrils: init, setOut, hide, strike, freeze, tip; plus erupt.
	The moves themselves are data in shared Combat/MyriadMoves; what they do to the
	air and the road (streaks, cuts, thorns, splashes) is MyriadFX.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Kits = require(Shared:WaitForChild("Kits"))
local Block = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("Block"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))
local Fx = require(script.Parent:WaitForChild("Fx"))
local Venom = require(script.Parent:WaitForChild("MyriadFX"))

local Myriad = {}
Myriad.GLOW = Venom.GLOW

type Side = "R" | "L" | "Low"

-- ------------------------------------------------------------------ tuning
-- Overall size of the whole kagune: 1 is the large build, smaller keeps the
-- screen clear in fights. Visual only; hit range, damage and timing never change.
local KAGUNE_SIZE = 0.72

-- The pull-out, in seconds. The back swells, then each arm in turn tears through
-- the skin, slides out in three heaves while it uncurls, and last its armour
-- thickens and its blades flick open from the root to the spear.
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
local W_COLLAR = 0.44 -- the muscle around the root, as a part of the arm's width
local LUMP_COLOR = Color3.fromRGB(58, 6, 12)

-- strikes shrink with the kagune, but always still reach the end of the hitbox
local STRIKE_SCALE = math.max(1.4 * KAGUNE_SIZE, 1)

-- turning: how fast each link catches up with the body's heading (rad/s of a
-- critically damped filter) at the root and at the spear, and the most it trails
local TURN_RATE_ROOT, TURN_RATE_TIP = 34, 15
local TURN_LAG_MAX = math.rad(42)

-- attacks
local STRIKE_BLEND = 0.1 -- seconds from the current pose onto the strike path
local CARRY_THROUGH = 0.06 -- seconds of path the tip still travels after contact, slowing to a stop
local WHIP_DELAY = 0.03 -- the middle of the tail trails the tip by this much
local RECOVER_HOLD, RECOVER_HOLD_HEAVY = 0.09, 0.2 -- from contact to the start of the return
local RECOVER_TIME, RECOVER_TIME_HEAVY = 0.5, 0.65 -- the return itself, per link
local RECOVER_STAGGER = 0.1 -- the spear starts back this much later than the root
local DASH_BEND = 1.1 -- how hard a dash bends the tips back, against a link's own direction of 1
local DEFLECT_CATCH, DEFLECT_TIME = 0.06, 0.28 -- a parried strike: held on the guard, then thrown back
local BRAID_RADIUS = 2.64 * KAGUNE_SIZE -- Auger: how far each tail sits from the middle of the drill
local BRAID_FROM = Vector3.new(5, 5, 0.5) -- where that line starts: over the right shoulder, in the player's view
local ROLL_RATE = 14 -- how fast a plate's back settles to its aligned direction

-- blade ripple: a slow retrograde wave, one master phase per rig
local WAVE_LAG = 0.07

local WAVE_HZ_IDLE, WAVE_HZ_STRIKE = 0.45, 0.8
local WAVE_AMP_IDLE, WAVE_AMP_STRIKE = 0.1, 0.06

local KIT_TINT = Color3.fromRGB(40, 20, 42) -- seen until the textures load, and in the FileMesh fallback

--[[ Blender kit (blender/myriad_kit.py, 1 unit = 1 stud). Each piece points
	along Blender +Y, dorsal +Z, right +X. Roblox imports it turned 180 degrees
	about Y, so a piece's MeshPart frame is (X = -right, Y = up, Z = forward).
	center: bounding-box centre relative to the Blender origin (MeshPart space)
	size:   bounding-box size at scale 1 ]]
type KitDef = { mesh: string, color: string, center: Vector3, size: Vector3 }
local KIT: { [string]: KitDef } = {
	Plate = {
		mesh = "rbxassetid://132459528846075",
		color = "rbxassetid://140105748747131",
		center = Vector3.new(0, 0.1815, -0.19),
		size = Vector3.new(1.2217, 0.817, 1.38),
	},
	Blade = {
		mesh = "rbxassetid://75692346725431",
		color = "rbxassetid://105815001742959",
		center = Vector3.new(-0.375, 0, -0.705),
		size = Vector3.new(1.05, 0.402, 2.09),
	},
	Spike = {
		mesh = "rbxassetid://94372256826607",
		color = "rbxassetid://103903024302397",
		center = Vector3.new(-0.26, 0, -0.45),
		size = Vector3.new(0.72, 0.262, 1.3),
	},
	Spear = {
		mesh = "rbxassetid://94827068338558",
		color = "rbxassetid://98324409105087",
		center = Vector3.new(0, 0.03, 0.85),
		size = Vector3.new(1.04, 0.5458, 2.3),
	},
	-- one link of the muscle inside the tail; its texture repeats end to end
	Flesh = {
		mesh = "rbxassetid://105668737178211",
		color = "rbxassetid://135753366820502",
		center = Vector3.zero,
		size = Vector3.new(1, 0.42, 1),
	},
}

--[[ Tail layouts. Offsets:
	anchor: in LowerTorso space (x right, y up, z back)
	c1, c2: Bezier controls of the strike curve, relative to the anchor in
	        HumanoidRootPart space (-z is forward)
	rest:   the idle coil: the direction of each link from the wound to the
	        spear, in HumanoidRootPart space. Neighbours turn by at most 32
	        degrees, so the gaps between plates stay narrow
	side:   which strike path of a move this tail follows (nil = the move's `low`)
	seed:   "arch" plates face the outside of a rearing arch, "up" for tails
	        that coil around the body
]]
type TailDef = {
	segs: number,
	spacing: number,
	width: number, -- body width at its widest
	blade: number, -- blade, spike and spear sizes are their own, so slimming
	spike: number, -- the body never shrinks the sharp parts
	spear: Vector3, -- width, length, height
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

-- Burrow: three short tails come up round the spot, lean out, then close over it
local JAW_DEF: TailDef = {
	segs = 5,
	spacing = 1.8,
	width = 1.6,
	blade = 1.7,
	spike = 1.2,
	spear = Vector3.new(2.1, 2.7, 2.1),
	anchor = Vector3.zero,
	c1 = Vector3.zero,
	c2 = Vector3.zero,
	rest = table.create(6, Vector3.yAxis),
	side = nil,
	seed = "up",
	sway = Vector3.zero,
	phase = 0,
}
local JAW_RADIUS = 3.4 -- how far from the spot each one breaks the ground
local JAW_LEAN_OUT, JAW_LEAN_IN = math.rad(32), math.rad(-85) -- tilt at the ground and at the spear
local JAW_RISE, JAW_HOLD, JAW_SINK = 0.14, 0.42, 0.4

local TAIL_DEFS: { TailDef } = {
	{ -- main tail: sweeps out to the right, clear of the over-the-shoulder
		-- view, then arches up and forward with the spearhead coming down
		segs = 7,
		spacing = 2.1,
		width = 2.0,
		blade = 2.0,
		spike = 1.4,
		spear = Vector3.new(2.45, 3.05, 2.45),
		anchor = Vector3.new(0.28, 0.15, 0.25),
		c1 = Vector3.new(3.8, 1.8, 3.8),
		c2 = Vector3.new(8.2, 6.2, -1.0),
		rest = {
			Vector3.new(0.817, 0.087, 0.570),
			Vector3.new(0.915, 0.289, 0.281),
			Vector3.new(0.886, 0.462, -0.045),
			Vector3.new(0.718, 0.580, -0.383),
			Vector3.new(0.439, 0.572, -0.693),
			Vector3.new(0.119, 0.388, -0.914),
			Vector3.new(-0.164, 0.067, -0.984),
			Vector3.new(-0.387, -0.298, -0.873),
		},
		side = "R",
		seed = "arch",
		sway = Vector3.new(0.05, 0.035, 0.045),
		phase = 0,
		bud = Vector3.new(0.42, 0.72, 0.55),
	},
	{ -- second tail: sweeps out round the left side and curls up and
		-- forward, spear raised
		segs = 7,
		spacing = 1.85,
		width = 1.7,
		blade = 1.7,
		spike = 1.2,
		spear = Vector3.new(2.05, 2.6, 2.05),
		anchor = Vector3.new(-0.28, 0.15, 0.25),
		c1 = Vector3.new(-3.6, 0.5, 3.4),
		c2 = Vector3.new(-6.8, 4.2, -3.2),
		rest = {
			Vector3.new(-0.934, -0.157, 0.321),
			Vector3.new(-0.970, 0.215, 0.116),
			Vector3.new(-0.835, 0.540, -0.100),
			Vector3.new(-0.571, 0.763, -0.304),
			Vector3.new(-0.260, 0.838, -0.480),
			Vector3.new(0.013, 0.779, -0.627),
			Vector3.new(0.219, 0.634, -0.742),
			Vector3.new(0.379, 0.440, -0.814),
		},
		side = "L",
		seed = "up",
		sway = Vector3.new(0.05, 0.045, 0.04),
		phase = 2.1,
		bud = Vector3.new(-0.55, 0.5, 0.67),
	},
	{ -- third tail: a low loop round the right leg that crosses in front of
		-- the shins, spear pointing left
		segs = 7,
		spacing = 1.95,
		width = 1.65,
		blade = 1.65,
		spike = 1.15,
		spear = Vector3.new(2.0, 2.5, 2.0),
		anchor = Vector3.new(0, -0.1, 0.3),
		c1 = Vector3.new(3.4, -1.6, 3.4),
		c2 = Vector3.new(6.0, -2.4, -5.0),
		rest = {
			Vector3.new(0.931, -0.173, 0.322),
			Vector3.new(0.954, -0.205, -0.217),
			Vector3.new(0.686, -0.196, -0.700),
			Vector3.new(0.203, -0.139, -0.969),
			Vector3.new(-0.340, -0.056, -0.939),
			Vector3.new(-0.775, 0.005, -0.631),
			Vector3.new(-0.987, 0.047, -0.154),
			Vector3.new(-0.928, 0.096, 0.359),
		},
		side = nil,
		seed = "up",
		sway = Vector3.new(0.045, 0.015, 0.04),
		phase = 4.4,
		bud = Vector3.new(0.3, -0.25, 0.92),
	},
}

-- the layouts above are drawn at size 1
for _, def in { TAIL_DEFS[1], TAIL_DEFS[2], TAIL_DEFS[3], JAW_DEF } do
	def.spacing *= KAGUNE_SIZE
	def.width *= KAGUNE_SIZE
	def.blade *= KAGUNE_SIZE
	def.spike *= KAGUNE_SIZE
	def.spear *= KAGUNE_SIZE
	def.c1 *= KAGUNE_SIZE
	def.c2 *= KAGUNE_SIZE
end

-- ------------------------------------------------------------------ types
type Seg = {
	plate: BasePart,
	blades: { BasePart }, -- [1] right, [2] left
	spike: BasePart?,
	lights: { SurfaceAppearance }, -- of all of these
	lit: number, -- how brightly they are glowing
}

type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number }

type Tail = {
	def: TailDef,
	nodes: number,
	segs: { Seg },
	spear: BasePart,
	spearLight: SurfaceAppearance?,
	spearLit: number,
	mist: ParticleEmitter?, -- off the spear, thicker as the tail winds up
	lamp: PointLight?,
	-- one continuous muscle per tail: overlapping textured links along a smooth
	-- curve through the nodes, slimmer than the plates
	flesh: { BasePart },
	fleshGlow: number?,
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

type Jaw = { folder: Model, tails: { Tail }, cf: CFrame, hitAt: number }

type Rig = {
	jaw: Jaw?, -- built the first time this character uses Burrow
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
	heat: number, -- 0 at rest, 1 wound up, above it for the moment of a hit
	lastYaw: number?,
	phase: number,
	wavePhase: number,
	waveHz: number,
	waveAmp: number,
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

type KitState = { center: Vector3, size: Vector3, mesh: SpecialMesh?, scale: Vector3 }
local kitState: { [BasePart]: KitState } = setmetatable({}, { __mode = "k" }) :: any
local kitFolder: Instance? = nil
local kitWarned = false

--- A part showing one Blender kit piece. Clones the textured MeshPart template
--- when it is there, otherwise falls back to a FileMesh with the colour map.
local function kitPart(name: string, kind: string, parent: Instance): BasePart
	local def = KIT[kind]
	local folder = kitFolder
	if not folder then
		local combat = ReplicatedStorage:FindFirstChild("Hollow")
		combat = combat and combat:FindFirstChild("Combat")
		folder = combat and combat:FindFirstChild("MyriadKit")
		kitFolder = folder
	end
	local tpl = folder and folder:FindFirstChild(kind)
	local p: BasePart
	local mesh: SpecialMesh? = nil
	if tpl and tpl:IsA("MeshPart") then
		p = tpl:Clone()
		p.Color = KIT_TINT -- hidden by the textures; without it they show up white until loaded
	else
		if not kitWarned then
			kitWarned = true
			warn("[Myriad] MyriadKit templates missing; using FileMesh fallback")
		end
		local q = Instance.new("Part")
		q.Material = Enum.Material.SmoothPlastic
		q.Color = KIT_TINT
		q.Size = Vector3.one
		q.Anchored = true
		q.CanCollide = false
		q.CanQuery = false
		q.CanTouch = false
		q.Massless = true
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.FileMesh
		m.MeshId = def.mesh
		m.TextureId = def.color
		m.Scale = Vector3.new(0.01, 0.01, 0.01)
		m.Parent = q
		mesh = m
		p = q
	end
	p.Name = name
	kitState[p] = { center = def.center, size = def.size, mesh = mesh, scale = Vector3.zero }
	p.Parent = parent
	return p
end

-- how hard the clefts in the muscle glow (SurfaceAppearance.EmissiveStrength)
local GLOW_DAY, GLOW_NIGHT = 1.2, 9
local isNight = false
local CORE_SUB = 3 -- muscle links per node interval

-- the light in the armour, from its darkest to the crest of a pulse
local ARMOUR_DAY, ARMOUR_NIGHT = Vector2.new(1.0, 3.6), Vector2.new(0.7, 3.4)
local PULSE_HZ = 0.55
local HEAT_UP, HEAT_DOWN = 14, 4.5 -- how fast a wind-up fills the tails with light, and how fast it drains
local GLOW_STEP = 0.25 -- brightness moves in steps, so a part that barely changed is left alone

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
		local m = st.mesh
		if m then
			m.Scale = s
		else
			p.Size = st.size * s
		end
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

--- Barrel width along the tail (u: 0 = root, 1 = spear): narrow where it leaves
--- the wound, heaviest through the first third, tapering toward the spear.
local function widthAt(u: number): number
	return 0.76 + 0.24 * smooth(u / 0.35) - 0.16 * smooth((u - 0.5) / 0.5)
end

--- Blade and spike size along the tail: smaller at the wound, full by a third.
local function bladeAt(u: number): number
	return 0.8 + 0.2 * smooth(u / 0.3) - 0.08 * smooth((u - 0.6) / 0.4)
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
		local seg: Seg = {
			plate = kitPart("Plate" .. tag, "Plate", folder),
			blades = { kitPart("BladeR" .. tag, "Blade", folder), kitPart("BladeL" .. tag, "Blade", folder) },
			spike = if i % 2 == 1 then kitPart("Spike" .. tag, "Spike", folder) else nil,
			lights = {},
			lit = -1,
		}
		for _, p in { seg.plate, seg.blades[1], seg.blades[2], seg.spike :: any } do
			local sa = p:FindFirstChildOfClass("SurfaceAppearance")
			if sa then
				table.insert(seg.lights, sa)
			end
		end
		segs[i] = seg
	end
	local nodes = def.segs + 2
	local flesh: { BasePart } = {}
	for k = 1, (nodes - 1) * CORE_SUB do
		flesh[k] = kitPart("Flesh" .. index .. "_" .. k, "Flesh", folder)
	end
	-- the armour is near black, so at night a soft light above the middle of the
	-- back picks out its surface (HollowDayNight switches it)
	local lamp = Instance.new("Attachment")
	lamp.Name = "BackLight"
	lamp.Position = Vector3.new(0, 4.5 * KAGUNE_SIZE, 0)
	lamp.Parent = segs[math.ceil(def.segs * 0.55)].plate
	local soft = Instance.new("PointLight")
	soft.Color = Color3.fromRGB(205, 192, 240)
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
	local spear = kitPart("Spear" .. index, "Spear", folder)
	local mist: ParticleEmitter? = nil
	local glow: PointLight? = nil
	if def.bud then
		local at = Instance.new("Attachment")
		at.Name = "Venom"
		at.Parent = spear
		local e = Instance.new("ParticleEmitter")
		e.Texture = Venom.MIST
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Color = ColorSequence.new(Color3.fromRGB(196, 30, 128), Color3.fromRGB(60, 16, 72))
		e.LightEmission, e.LightInfluence = 0.25, 0.3
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.9) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(0.5, 0.65), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.6, 1.1)
		e.Speed = NumberRange.new(0.3, 1.2)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-40, 40)
		e.Acceleration = Vector3.new(0, 1.5, 0)
		e.Rate = 0
		e.Parent = at
		mist = e
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 50, 150)
		l.Range = 10
		l.Brightness = 0
		l.Shadows = false
		l.Parent = at
		glow = l
	end
	return {
		def = def,
		nodes = nodes,
		segs = segs,
		spear = spear,
		spearLight = spear:FindFirstChildOfClass("SurfaceAppearance"),
		spearLit = -1,
		mist = mist,
		lamp = glow,
		flesh = flesh,
		fleshGlow = nil,
		wound = kitPart("Wound" .. index, "Flesh", folder),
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
end

local function buildRig(model: Model): Rig
	local folder = Instance.new("Model")
	folder.Name = "Myriad_" .. model.Name
	local tails: { Tail } = {}
	for i, def in TAIL_DEFS do
		tails[i] = buildTail(def, i, folder)
	end

	local light = Instance.new("PointLight")
	light.Name = "WoundLight"
	light.Color = Color3.fromRGB(255, 40, 56)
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
		heat = 0,
		lastYaw = nil,
		phase = math.random() * 10,
		wavePhase = 0,
		waveHz = WAVE_HZ_IDLE,
		waveAmp = WAVE_AMP_IDLE,
	}
	model.Destroying:Once(function()
		folder:Destroy()
		if rig.jaw then
			rig.jaw.folder:Destroy()
		end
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
	-- the paths were drawn for the shorter tendrils: scale them out so the
	-- long tails wind up clear of the body instead of folding over it
	local tip = Tendrils.samplePath(path, pathTime(move, lt)) * STRIKE_SCALE
	local late = Tendrils.samplePath(path, pathTime(move, lt - WHIP_DELAY)) * STRIKE_SCALE
	local fullLen = def.spacing * links
	local lunge = smooth(((tip - anchor).Magnitude - fullLen * 0.6) / (fullLen * 0.6))
	local c1 = anchor + def.c1
	-- wound up behind the back: swing the bow of the curve back with the tip, so
	-- the tail draws a loop rather than doubling over itself
	local behind = math.max(tip.Z - anchor.Z, 0)
	local c2 = (anchor + def.c2 + Vector3.new(0, behind * 0.3, behind * 1.3)):Lerp(anchor:Lerp(late, 0.66) + Vector3.yAxis, lunge)
	local braid = move.braid
	local wound, drill, phase, axis, axisLen = 0, 0, 0, CFrame.identity, 0
	if braid then
		wound = smooth((lt - braid.from) / (braid.to - braid.from))
		drill = 0.4 * smooth((lt - braid.to) / 0.3) -- keeps boring in through the hit
		phase = math.rad(if def.side == "R" then 90 elseif def.side == "L" then 210 else 330)
		axis = CFrame.lookAt(BRAID_FROM, tip)
		axisLen = (tip - BRAID_FROM).Magnitude
	end
	curvePts[1] = anchor
	local total = 0
	for k = 1, CURVE_STEPS do
		local p = bezier(anchor, c1, c2, tip, k / CURVE_STEPS)
		if braid then
			-- wound round the line to the shared point: apart at the wound, tightest at the tip
			local u = k / CURVE_STEPS
			local a = phase + (braid.turns * u + drill) * wound * 2 * math.pi
			local r = BRAID_RADIUS * (1 - 0.85 * u)
			local on = axis * Vector3.new(math.cos(a) * r, math.sin(a) * r, -u * axisLen)
			p = p:Lerp(on, wound * smooth((u - 0.12) / 0.3))
		end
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

--- Carapace: wind the tail round the body from the wound, close enough to read as
--- a shell. Each tail has its own direction, radius and height, so they weave
--- past each other. Fills strikeDirs and strikeLens like strikePose. `squeeze`
--- scales it round the body.
local function wrapPose(def: TailDef, anchor: Vector3, links: number, squeeze: number)
	local turn = if def.side == "L" then -1 else 1
	local radius = squeeze * (if def.side == "R" then 2.3 elseif def.side == "L" then 3 else 2.7)
	local low = if def.side then -0.9 else -1.9
	local high = if def.side == "R" then 2.3 elseif def.side == "L" then 1.3 else -1.7
	local from = anchor
	for i = 1, links do
		local a = 0.45 + (i - 1) * def.spacing / radius
		local r = radius * (0.7 + 0.3 * smooth(i / 2))
		local p = Vector3.new(math.sin(a) * r * turn, low + (high - low) * i / links, math.cos(a) * r)
		local d = p - from
		strikeDirs[i] = d.Unit
		strikeLens[i] = math.clamp(d.Magnitude, def.spacing * 0.6, def.spacing)
		from += strikeDirs[i] * strikeLens[i]
	end
end

--- Place every part of a tail along its nodes (pos, tangents, dorsal, lens).
--- girth and bloom say how grown each node is; striking: 0..1.
local function drawTail(rig: Rig, tail: Tail, striking: number)
	local def, nodes = tail.def, tail.nodes
	local pos, tangents, lens = tail.pos, tail.tangents, tail.lens
	local girth, bloom = tail.girth, tail.bloom

	-- the light in the armour: two pulses on their way to the spear, over a wind-up's glow
	local clock = os.clock()
	local span = if isNight then ARMOUR_NIGHT else ARMOUR_DAY
	local heat = if def.bud then rig.heat else 1
	local function shine(u: number): number
		local ph = (u * 1.15 - clock * (PULSE_HZ + 0.9 * math.min(heat, 1)) + def.phase * 0.16) % 1
		local pulse = math.exp(-((ph - 0.5) / 0.13) ^ 2)
		local v = span.X + (span.Y - span.X) * math.max(pulse, math.min(heat, 1) * (0.55 + 0.45 * u)) + 3 * math.max(heat - 1, 0)
		return math.round(v / GLOW_STEP) * GLOW_STEP
	end
	do
		local v = shine(1) * 1.15
		if tail.spearLit ~= v then
			tail.spearLit = v
			if tail.spearLight then
				tail.spearLight.EmissiveStrength = v
			end
		end
		local grown = if def.bud then tail.armour else 0
		if tail.mist then
			tail.mist.Rate = grown * (3 + 22 * math.min(heat, 1.3))
		end
		if tail.lamp then
			tail.lamp.Brightness = grown * ((if isNight then 0.35 else 0.15) + 1.1 * heat)
		end
	end

	-- segments ---------------------------------------------------------------
	local W = def.width
	for i = 1, def.segs do
		local n = i + 1
		local seg = tail.segs[i]
		local P, T, N = pos[n], tangents[n], tail.dorsal[n]
		local B = T:Cross(N)
		local u = (n - 1) / (nodes - 1)
		local v = shine(u)
		if seg.lit ~= v then
			seg.lit = v
			for _, sa in seg.lights do
				sa.EmissiveStrength = v
			end
		end
		local gw, open = girth[n], bloom[n]
		local w = W * widthAt(u) * gw
		-- young plates are short islands on the raw muscle; they close up as they harden
		local spacing = (lens[n - 1] + lens[math.min(n, nodes - 1)]) * 0.5 * gw * (0.7 + 0.3 * open)
		-- the armour plate: a long sleeve with a raised centre ridge, long
		-- enough to overlap the next one so only a narrow gap of core shows
		putKit(seg.plate, P, B, T, Vector3.new(w, spacing, w))

		-- a pair of chunky hooked talons out of the plate's flanks, each with
		-- its own fixed size and angle so the rows never read as legs. A left
		-- talon is the right one turned about T (it is symmetric through its
		-- thickness, so that is a true mirror).
		for side = 0, 1 do
			local blade = seg.blades[side + 1]
			local s = if side == 0 then 1 else -1
			local L = B * s
			local j = ((i * 7 + side * 3 + #tail.segs * 5) % 5) / 4 - 0.5 -- fixed -0.5..0.5
			local sb = def.blade * gw * (0.3 + 0.7 * open) * bladeAt(u) * (1 + 0.175 * j) -- big talons that stand well clear of the body
			local ph = (rig.wavePhase + WAVE_LAG * (nodes - n) + side * 0.5) * math.pi * 2
			local sw = math.sin(ph) * rig.waveAmp - 0.2 * striking -- fold back in a lunge
			-- rooted on the sharp side edge
			local base = P + L * (w * 0.42) + N * (w * (0.02 + 0.03 * j)) - T * (spacing * 0.05)
			-- new blades lie flat along the body, pointing back at the wound, and swing out
			local out = L * (0.25 + 0.75 * open) + N * (0.3 + 0.25 * j) * open + T * ((0.2 - 0.12 * j + sw) * open - 1.2 * (1 - open))
			putKit(blade, base, out, T, Vector3.new(sb, sb, sb))
		end
		-- hooked dorsal spike on every other segment
		local spike = seg.spike
		if spike then
			local base = P + N * (w * 0.2) - T * (spacing * 0.05)
			local ss = def.spike * gw * (0.3 + 0.7 * open) * bladeAt(u)
			putKit(spike, base, N * (0.2 + 0.7 * open) - T * (0.2 + 0.8 * (1 - open)), T, Vector3.new(ss, ss, ss))
		end
	end

	-- spearhead --------------------------------------------------------------
	do
		-- the head follows the last plate's line halfway, so the collar joint
		-- never gapes open on a tight bend
		local P, N = pos[nodes], tail.dorsal[nodes]
		local T = (tangents[nodes] + tangents[nodes - 1]).Unit
		N = (N - T * N:Dot(T)).Unit
		local B = T:Cross(N)
		-- fang head, as wide as the body at its collar and two plates long; its
		-- collar seats against the front lip of the last plate (the core runs
		-- on inside it, so the collar is never an empty opening)
		local size = def.spear * girth[nodes]
		local back = lens[nodes - 1] * girth[nodes] * 0.62
		putKit(tail.spear, P - T * back, B, T, size)
		tail.tipPos = P + T * (2 * size.Y - back)
	end

	-- the flesh core: a Catmull-Rom curve through every node, from inside
	-- the wound to just inside the spear collar
	do
		local flesh = tail.flesh
		-- raw muscle glows hotter, and cools as the armour closes over it
		local raw = if def.bud then math.round((1 - tail.armour) * 6) / 6 else 0
		local strength = (if isNight then GLOW_NIGHT else GLOW_DAY) * (1 + (if isNight then 0.6 else 1.6) * raw)
		if tail.fleshGlow ~= strength then
			tail.fleshGlow = strength
			for _, f in flesh do
				local sa = f:FindFirstChildOfClass("SurfaceAppearance")
				if sa then
					sa.EmissiveStrength = strength
				end
			end
		end
		local pumping = def.bud ~= nil and tail.out > 0 and tail.out < 1
		local pump = (tail.out * 3) % 1 * 1.5 - 0.25
		local k = 0
		local prevQ: Vector3? = nil
		local prevR = 0
		for i = 1, nodes - 1 do
			local p0 = pos[math.max(i - 1, 1)]
			local p1 = pos[i]
			local p2 = pos[i + 1]
			local p3 = pos[math.min(i + 2, nodes)]
			local last = if i == nodes - 1 then CORE_SUB else CORE_SUB - 1
			for j = 0, last do
				-- the last interval stops inside the spear's capped collar
				local t = j / CORE_SUB * (if i == nodes - 1 then 0.75 else 1)
				local t2, t3 = t * t, t * t * t
				local q = 0.5
					* (
						2 * p1
						+ (p2 - p0) * t
						+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
						+ (3 * p1 - p0 - 3 * p2 + p3) * t3
					)
				local u = (i - 1 + t) / (nodes - 1)
				-- slimmer than the plate's inner wall, thinnest where it leaves the wound
				local young = math.max(girth[i] + (girth[i + 1] - girth[i]) * t, 0.42)
				local r = W * widthAt(u) * young * 0.38 * (0.75 + 0.25 * smooth(u / 0.12))
				if pumping then
					-- each heave pumps a swelling along the raw muscle, wound to spear
					local at = (u - pump) / 0.13
					r *= 1 + 0.45 * (1 - tail.armour) * math.exp(-at * at)
				end
				if prevQ then
					k += 1
					local d = q - prevQ
					local len = d.Magnitude
					local rr = math.min(r, prevR)
					local x = if len > 1e-4 then d / len else Vector3.xAxis
					-- rolled with the plates, and long enough that neighbours close up on a bend
					local dn = tail.dorsal[i]:Lerp(tail.dorsal[i + 1], t)
					putKit(flesh[k], (q + prevQ) * 0.5, x:Cross(dn), x, Vector3.new(2 * rr, math.max(len, 0.01) * 1.25, 2 * rr))
				end
				prevQ = q
				prevR = r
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
				local w = math.max(thick * ((1.3 - 1.6 * mid) * (1 - torn) + (0.6 + 0.8 * mid) * torn), 0.002)
				local across = square(side, dir, square(up, dir, tcf.LookVector))
				local len = if thick > 0.004 then d.Magnitude * 1.25 else 0.002
				putKit(tail.strands[(j - 1) * STRAND_LINKS + k], (p + prev) * 0.5, across, dir, Vector3.new(w, len, w * 2))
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

	drawTail(rig, tail, striking)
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
	local collar = W_COLLAR * def.width * math.max(swell * smooth(tail.out / 0.25), 0.02)
	local root1 = tangents[1]
	putKit(tail.wound, anchor + back * 0.12 + root1 * 0.3, root1:Cross(tail.dorsal[1]), root1, Vector3.new(collar, 0.75 * KAGUNE_SIZE, collar * 1.6))
end

--- Move the pull-out (or the way back in) on by dt.
local function advanceGrowth(rig: Rig, want: boolean, lower: BasePart, tcf: CFrame, clock: number, dt: number)
	local function tell(event: GrowEvent, index: number, pos: Vector3, dir: Vector3)
		local cb = onGrow
		if cb then
			cb(rig.model, event, index, pos, dir, rig.rushed)
		end
		-- each arm comes out in a splash of what it is made of, and lights up as it opens
		if event == "tear" then
			Venom.splash(pos, dir + Vector3.new(0, 0.5, 0), if rig.rushed then 1.6 else 2.3)
			Venom.mist(pos, dir, 1.4, 2)
		elseif event == "spread" then
			rig.heat = math.max(rig.heat, 1.35)
			Venom.glints(pos, Vector3.yAxis, 8, 16)
		elseif event == "retract" then
			Venom.mist(pos, dir, 1.6, 4)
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
	local strike = rig.strike
	rig.waveHz += ((if strike then WAVE_HZ_STRIKE else WAVE_HZ_IDLE) - rig.waveHz) * ease(4, dt)
	rig.waveAmp += ((if strike then WAVE_AMP_STRIKE else WAVE_AMP_IDLE) - rig.waveAmp) * ease(4, dt)
	rig.wavePhase = (rig.wavePhase + rig.waveHz * dt) % 1
	-- light gathers through the wind-up and is let go with the last hit
	local want = 0
	if strike then
		local move = strike.move
		local lt = clock - strike.start - strike.frozenFor
		if move.wrap then
			want = 0.55
		elseif lt < (move.settleAt or move.hitAt) + 0.04 then
			want = 1
		end
	end
	rig.heat += (want - rig.heat) * ease(if want > rig.heat then HEAT_UP else HEAT_DOWN, dt)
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

--- The tails of Burrow, sliding out of the ground along a fixed curve and back
--- down the same way. Runs on its own clock, apart from the body's tails.
local function updateJaw(rig: Rig, jaw: Jaw, clock: number)
	local t = clock - jaw.hitAt + JAW_RISE / 2 -- halfway out on the damage frame
	local def = JAW_DEF
	local full = def.spacing * def.segs
	local out: number
	if t < JAW_RISE + JAW_HOLD then
		out = 1 - (1 - math.clamp(t / JAW_RISE, 0, 1)) ^ 2
	else
		out = 1 - smooth((t - JAW_RISE - JAW_HOLD) / JAW_SINK)
	end
	if t < 0 or t > JAW_RISE + JAW_HOLD + JAW_SINK then
		if jaw.folder.Parent then
			jaw.folder.Parent = nil
		end
		return
	end
	jaw.folder.Parent = fxFolder
	-- arc length of the last node; -3 hides the spear as well
	local head = -3 + (full + 3) * out
	for k, tail in jaw.tails do
		local dir = jaw.cf:VectorToWorldSpace(Vector3.new(math.sin(k * math.pi * 2 / 3), 0, -math.cos(k * math.pi * 2 / 3)))
		for i = 1, tail.nodes do
			local along = head - (tail.nodes - i) * def.spacing
			local p = jaw.cf.Position + dir * JAW_RADIUS
			local lean = JAW_LEAN_OUT
			if along <= 0 then
				p += (Vector3.yAxis * math.cos(lean) + dir * math.sin(lean)) * along
			else
				local steps = 8
				for j = 1, steps do
					local s = along * (j - 0.5) / steps
					lean = JAW_LEAN_OUT + (JAW_LEAN_IN - JAW_LEAN_OUT) * s / full
					p += (Vector3.yAxis * math.cos(lean) + dir * math.sin(lean)) * (along / steps)
				end
				lean = JAW_LEAN_OUT + (JAW_LEAN_IN - JAW_LEAN_OUT) * along / full
			end
			tail.pos[i] = p
			tail.tangents[i] = Vector3.yAxis * math.cos(lean) + dir * math.sin(lean)
			tail.dorsal[i] = dir * math.cos(lean) - Vector3.yAxis * math.sin(lean)
		end
		drawTail(rig, tail, 0)
	end
end

local lastClock = os.clock()
local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	local ct = Lighting.ClockTime
	isNight = ct >= 18 or ct < 6.3
	lastClock = clock
	local camera = Workspace.CurrentCamera
	if camera then
		Venom.step(clock, camera.CFrame)
	end
	table.clear(bulkParts)
	table.clear(bulkCFrames)

	for model, rig in rigs do
		if not model.Parent then
			-- old character unparented (respawn without Destroy): drop its rig
			rig.folder:Destroy()
			if rig.jaw then
				rig.jaw.folder:Destroy()
			end
			rigs[model] = nil
			continue
		end
		if rig.jaw then
			updateJaw(rig, rig.jaw, clock)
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
function Myriad.init(folder: Folder, growCallback: GrowCallback)
	fxFolder = folder
	onGrow = growCallback
	Venom.init(folder)
	RunService:BindToRenderStep("HollowMyriad", Enum.RenderPriority.Character.Value + 3, step)
	-- fetch the kit early, or the first attack shows bare white meshes
	task.spawn(function()
		local kit = Shared:WaitForChild("MyriadKit", 20)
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
		-- from here it opens like Carapace does at its end
		local lt = os.clock() - held.start - held.frozenFor
		held.move.settleAt = lt - RECOVER_HOLD
		held.move.endAt = lt + RECOVER_STAGGER + RECOVER_TIME
	end
end

--- The held block (F): the tails close round the body and stay until it is dropped.
function Myriad.block(model: Model, on: boolean)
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
function Myriad.shudder(model: Model)
	local rig = rigs[model]
	if rig then
		rig.shudderAt = os.clock()
		rig.heat = 1.6
		local at = model:GetPivot()
		local mid = at.Position + at.LookVector * 2.6 + Vector3.yAxis * 0.4
		Venom.shards(mid, at.LookVector, 6, 22, 0.55)
		Venom.glints(mid, at.LookVector, 14, 34)
		Venom.splash(mid, at.LookVector, 1.8, 0.3)
	end
end

--- What a move does to the air and the road.
local function perform(model: Model, rig: Rig, strike: Strike)
	local move = strike.move
	local id, hitAt = move.id, move.hitAt
	local up = Vector3.yAxis
	local function going(): boolean
		return model.Parent ~= nil and rig.strike == strike
	end
	local function at(t: number, fn: (root: BasePart, aim: Vector3) -> ())
		task.delay(math.max(t, 0), function()
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and going() then
				fn(root, root.CFrame.LookVector)
			end
		end)
	end
	-- light and splinters after each spear; only Burrow lets the ghost of the centipede out
	for _, smear in move.smears or {} do
		at(smear.from, function()
			local function tip(): Vector3?
				return if going() then Myriad.tip(model, smear.side) else nil
			end
			if id == "Burrow" then
				Venom.trail(tip, smear.to - smear.from, 0.85, 0.12)
			else
				Venom.streak(tip, smear.to - smear.from, if move.heavy then 2.1 else 1.7)
			end
		end)
	end
	-- a sweep round the body. tilt: degrees it rolls (90 stands it up)
	local function cut(t: number, tilt: number, def: Venom.Cut, high: number, side: number?)
		local place = CFrame.new(side or 0, high, -0.5) * CFrame.Angles(0, 0, math.rad(tilt))
		at(t, function(root)
			Venom.cut(function()
				return if root.Parent then root.CFrame * place else nil
			end, def)
		end)
	end
	local mine = model == Players.LocalPlayer.Character

	if id == "Shear" then
		cut(hitAt - 0.1, -9, { radius = 9, from = 105, to = -22, sweep = 0.12, fade = 0.26 }, 0.9)
		cut(hitAt - 0.1, 9, { radius = 8.4, from = -105, to = 22, sweep = 0.12, fade = 0.26 }, 1.3)
	elseif id == "Undertow" then
		cut(hitAt - 0.11, 3, { radius = 9.6, from = -110, to = 42, sweep = 0.13, fade = 0.3 }, -1.7)
		for k = 0, 2 do -- it rakes the road up as it passes
			at(hitAt - 0.05 + 0.035 * k, function(root)
				local a = math.rad(-48 + 38 * k)
				Venom.thorns(root.CFrame * Vector3.new(math.sin(a) * 8.6, -1, -math.cos(a) * 8.6), 1.5, 0.3, root.CFrame.RightVector * 0.7, k ~= 1)
			end)
		end
	elseif id == "Drumbeat" then
		for k, t in { hitAt, move.hits[1].at, move.hits[2].at } do
			at(t - 0.05, function(root)
				local side = ({ 1.1, -1.1, 0 })[k]
				local place = CFrame.new(side, ({ 1.4, 0.9, -0.4 })[k], -8)
				Venom.drill(function()
					return if root.Parent then root.CFrame * place else nil
				end, 1.25, 8, 0.2)
			end)
			at(t, function(root, aim)
				Venom.glints(root.Position + aim * 11 + up * 0.5, aim, 8, 34)
			end)
		end
	elseif id == "Auger" then
		at(0.1, function(root, aim) -- it winds up over the shoulder
			Venom.mist(root.Position - aim * 2 + up * 4, up, 2, 3)
		end)
		at(hitAt - 0.12, function(root)
			local began = os.clock()
			Venom.drill(function()
				local go = math.clamp((os.clock() - began) / 0.14, 0, 1)
				return if root.Parent then root.CFrame * CFrame.new(0.4 * (1 - go), 1.6 - 0.8 * go, -2 - 6.5 * go) else nil
			end, 3.3, 11, 0.42)
		end)
		at(hitAt - 0.02, function(root, aim)
			local side = root.CFrame.RightVector
			for _, s in { -1, 1 } do -- the road splits into thorns on both sides of it
				Venom.row(root.Position + aim * 4 + side * s * 2.2, root.Position + aim * 17 + side * s * 4.2, 5, 2.1, 0.16, 0.5)
			end
			local front = root.Position + aim * 13 + up * 0.8
			Venom.burst(front, aim + up * 0.2, 8.5)
			Venom.splash(front, aim, 6.5, 0.5)
			if mine then
				Fx.shake(0.5, 0.35)
			end
		end)
	elseif id == "Breach" then
		cut(hitAt - 0.09, 84, { radius = 8.6, from = -95, to = 78, sweep = 0.14, fade = 0.28 }, 0.6, 1.6)
		cut(hitAt - 0.09, 96, { radius = 8.6, from = -95, to = 78, sweep = 0.14, fade = 0.28 }, 0.6, -1.6)
		at(hitAt - 0.02, function(root, aim)
			local foot = root.Position + aim * 8.5
			Venom.thorns(foot, 3.4, 0.55)
			Venom.splash(foot - up * 2.6, up, 6, 0.55)
			Venom.glints(foot - up * 2, up, 16, 48)
		end)
	elseif id == "Collapse" then
		cut(hitAt - 0.1, 84, { radius = 9, from = 110, to = -48, sweep = 0.12, fade = 0.26 }, 0.8, 1.2)
		cut(hitAt - 0.1, 96, { radius = 9, from = 110, to = -48, sweep = 0.12, fade = 0.26 }, 0.8, -1.2)
		at(hitAt + 0.03, function(root, aim)
			local foot = root.Position + aim * 8.5
			Venom.burst(foot - up * 1.5, up, 7)
			Venom.thorns(foot, 5, 0.7)
			for k = 0, 5 do
				local a = k / 6 * 2 * math.pi
				Venom.thorns(foot + Vector3.new(math.cos(a), 0, math.sin(a)) * 6, 2.2, 0.55, Vector3.new(math.cos(a), 0, math.sin(a)) * 0.6, true)
			end
		end)
	elseif id == "Burrow" then
		at(0.29, function(root)
			for _, s in { -1, 1 } do -- where the tails go in
				local hole = root.CFrame * Vector3.new(2.6 * s, -2.8, -6.5)
				Venom.splash(hole, up, 3, 0.45)
				Venom.thorns(hole, 1.6, 0.35, nil, true)
				Venom.mist(hole, up, 1.6, 2)
			end
		end)
	elseif id == "Carapace" then
		at(0.06, function(root)
			for k = 0, 1 do -- two streaks wind round the body the other way
				local began = os.clock()
				Venom.streak(function()
					local t = os.clock() - began
					local a = (if k == 0 then 1 else -1) * t * 11 + k * math.pi
					return if going() and root.Parent then root.CFrame * Vector3.new(math.sin(a) * 4.2, -2.4 + 5.2 * t / 0.7, math.cos(a) * 4.2) else nil
				end, 0.7, 1.5)
			end
			Venom.flare(root.Position, 2.4, 14, 0.7)
		end)
	elseif id == "Bristle" then
		at(hitAt - 0.05, function(root)
			local mid = root.Position
			for k = 0, 9 do
				local a = k / 10 * 2 * math.pi
				local out = Vector3.new(math.cos(a), 0, math.sin(a))
				Venom.thorns(mid + out * 5, 2.4, 0.6, out * 0.9, k % 2 == 0)
				task.delay(0.06, Venom.thorns, mid + out * 9, 3, 0.5, out * 0.7, true)
			end
			Venom.splash(mid - up * 2, up, 9, 0.55)
			Venom.burst(mid + up, up, 9)
		end)
		for s = -1, 1, 2 do
			cut(hitAt - 0.06, 4 * s, { radius = 10, from = 150 * s, to = -150 * s, sweep = 0.2, fade = 0.3 }, 0.6 * s)
		end
	end
end

--- A strike landed: it goes off in crystal and liquid where it hit.
function Myriad.hit(model: Model, pos: Vector3, aim: Vector3, heavy: boolean)
	local rig = rigs[model]
	if rig then
		rig.heat = 1.9
	end
	Venom.burst(pos, aim + Vector3.new(0, 0.35, 0), if heavy then 7.5 else 4.6)
	-- and spikes come up under whoever it hit
	Venom.thorns(pos, if heavy then 3 else 2.4, 0.34, aim * 0.5, not heavy)
end

--- Burrow: the road breaks open over the tails as they dig toward `spot`.
function Myriad.tunnel(from: Vector3, spot: Vector3, delay: number)
	Venom.row(from, spot, math.clamp(math.round((spot - from).Magnitude / 2.4), 2, 9), 1.15, math.max(delay - 0.1, 0.05), 0.22)
end

function Myriad.setOut(model: Model, out: boolean)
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
function Myriad.hide(model: Model)
	local rig = rigs[model]
	if rig then
		release(rig)
		rig.wantOut = false
		rig.predictedUntil = 0
		rig.strike = nil
		rig.hurry = true
	end
end

function Myriad.strike(model: Model, moveId: string)
	local move = Kits.find(moveId)
	if not move then
		return
	end
	local rig = getRig(model)
	local now = os.clock()
	local strike: Strike = { move = move, start = now, frozenFor = 0, freezeUntil = 0 }
	rig.strike = strike
	perform(model, rig, strike)
	-- an NPC's attack pulls it out; a player's is only out while the server says so (1)
	if not Players:GetPlayerFromCharacter(model) then
		rig.predictedUntil = now + MarrowLash.MARROW_LINGER
	end
end

--- Burrow: bring the jaw up around `spot` (on the ground), closed `delay` seconds from now.
function Myriad.erupt(model: Model, spot: Vector3, facing: Vector3, delay: number)
	local rig = getRig(model)
	local jaw = rig.jaw
	if not jaw then
		local folder = Instance.new("Model")
		folder.Name = "MyriadJaw_" .. model.Name
		local tails: { Tail } = {}
		for i = 1, 3 do
			tails[i] = buildTail(JAW_DEF, i, folder)
			tails[i].wound.Parent = nil
		end
		jaw = { folder = folder, tails = tails, cf = CFrame.identity, hitAt = 0 }
		rig.jaw = jaw
	end
	jaw.cf = CFrame.lookAlong(spot, facing)
	jaw.hitAt = os.clock() + delay
	rig.heat = 1.6
	task.delay(math.max(delay - 0.02, 0), function()
		Venom.thorns(spot + Vector3.yAxis, 5.2, 0.6)
		Venom.splash(spot, Vector3.yAxis, 8, 0.6)
		Venom.burst(spot + Vector3.yAxis * 2.5, Vector3.yAxis, 7)
		for k = 0, 6 do
			local a = k / 7 * 2 * math.pi
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			Venom.thorns(spot + out * 6.2 + Vector3.yAxis, 2, 0.5, out * 0.8, true)
		end
	end)
end

--- The strike was parried: each striking tail catches on the guard, then goes back to rest.
function Myriad.deflect(model: Model)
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

function Myriad.freeze(model: Model, duration: number)
	local rig = rigs[model]
	local strike = rig and rig.strike
	if strike then
		strike.freezeUntil = math.max(strike.freezeUntil, os.clock() + duration)
	end
end

--- World position of the spear point of the tail that strikes on this side.
function Myriad.tip(model: Model, side: Side): Vector3?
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

return Myriad
