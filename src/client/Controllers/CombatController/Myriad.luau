--!strict
--[[
	Myriad — the armoured, segmented kagune form (client only, purely visual).

	Three heavy segmented tails tear out of the lower back and coil around the
	body: the main tail rears behind the back and hangs its spear tip over the
	right shoulder, the second wraps around the left side to the front at waist
	height, the third sweeps low around the right leg. It is our own design in
	the game's blood-and-bone palette.

	Each tail segment:
	  * a sculpted armour plate (a tapering sleeve whose rear edge flares into
	    a crown of swept-back flanges, with a dorsal keel);
	  * raw flesh between the plates that glows red (Neon at night through the
	    HollowNeon tag), plus glowing vein cracks on some plates;
	  * a large hooked sickle blade on each side that sweeps back toward the
	    root, and a hooked dorsal spike on every other segment;
	The tip is a leaf spearhead with two back-hooked barbs.

	The plate, blade, spike and spear are Blender meshes (blender/myriad_kit.py)
	with baked colour, normal and roughness maps. Their MeshParts live in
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

	Rendering: anchored parts (kit MeshParts plus sphere-mesh glow parts) placed
	with one Workspace:BulkMoveTo per frame; sizes change only while growing.

	API mirrors Tendrils: init, setOut, hide, strike, freeze, tip.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MarrowLash = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MarrowLash"))
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))

local Myriad = {}

type Side = "R" | "L"

-- ------------------------------------------------------------------ tuning
-- Overall size of the whole kagune: 1 is the large build, smaller keeps the
-- screen clear in fights. Visual only; hit range, damage and timing never change.
local KAGUNE_SIZE = 0.72
local GROW_TIME = 0.5
local STRIKE_GROW_TIME = 0.16
local RETRACT_TIME = 0.45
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
local ROLL_RATE = 14 -- how fast a plate's back settles to its aligned direction

-- blade ripple: a slow retrograde wave, one master phase per rig
local WAVE_LAG = 0.07

local WAVE_HZ_IDLE, WAVE_HZ_STRIKE = 0.45, 0.8
local WAVE_AMP_IDLE, WAVE_AMP_STRIKE = 0.1, 0.06

-- glowing blood in every seam (the armour colours are baked into the kit maps)
local SEAM = Color3.fromRGB(235, 28, 44)
local KIT_TINT = Color3.fromRGB(62, 13, 40) -- FileMesh fallback only

--[[ Blender kit (blender/myriad_kit.py, 1 unit = 1 stud). Each piece points
	along Blender +Y, dorsal +Z, right +X. Roblox imports it turned 180 degrees
	about Y, so a piece's MeshPart frame is (X = -right, Y = up, Z = forward).
	center: bounding-box centre relative to the Blender origin (MeshPart space)
	size:   bounding-box size at scale 1 ]]
type KitDef = { mesh: string, color: string, center: Vector3, size: Vector3 }
local KIT: { [string]: KitDef } = {
	Plate = {
		mesh = "rbxassetid://132885783799005",
		color = "rbxassetid://77269161095796",
		center = Vector3.new(0, 0.131, -0.19),
		size = Vector3.new(1.158, 1.358, 1.38),
	},
	PlateCracked = { -- same plate, denser dark-red cracking for the far lengths
		mesh = "rbxassetid://132885783799005",
		color = "rbxassetid://87347895130295",
		center = Vector3.new(0, 0.131, -0.19),
		size = Vector3.new(1.158, 1.358, 1.38),
	},
	Blade = {
		mesh = "rbxassetid://86895474937548",
		color = "rbxassetid://108721291486253",
		center = Vector3.new(-0.375, 0, -0.705),
		size = Vector3.new(1.05, 0.3967, 2.09),
	},
	Spike = {
		mesh = "rbxassetid://83490644075867",
		color = "rbxassetid://104094200926434",
		center = Vector3.new(-0.26, 0, -0.45),
		size = Vector3.new(0.72, 0.25889, 1.3),
	},
	Spear = {
		mesh = "rbxassetid://131683046961848",
		color = "rbxassetid://128550397407954",
		center = Vector3.new(0, 0.036, 0.85),
		size = Vector3.new(1.04, 0.8101, 2.3),
	},
	-- the plates' squashed hexagon as an open sleeve over each core link
	-- (no colour map: a see-through dark red shell around the bright core)
	CoreHex = {
		mesh = "rbxassetid://94238904275952",
		color = "",
		center = Vector3.zero,
		size = Vector3.new(1, 0.9469, 1),
	},
}

--[[ Tail layouts. Offsets:
	anchor: in LowerTorso space (x right, y up, z back)
	c1, c2: Bezier controls of the strike curve, relative to the anchor in
	        HumanoidRootPart space (-z is forward)
	rest:   the idle coil: the direction of each link from the wound to the
	        spear, in HumanoidRootPart space. Neighbours turn by at most 32
	        degrees, so the gaps between plates stay narrow
	side:   which strike path of a move this tail follows (nil = its own `paths`)
	paths:  strike paths of a tail that has no side, by move id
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
	paths: { [string]: { MarrowLash.Waypoint } }?,
	seed: "arch" | "up",
	sway: Vector3, -- idle sway of the links (right, up, back), in radians
	phase: number,
}

local function at(t: number, x: number, y: number, z: number): MarrowLash.Waypoint
	return { t = t, pos = Vector3.new(x, y, z) }
end

-- The third tail's part in the M1 chain, on the same beats as the other two
-- (contact on each move's hitAt). It works below them, at shin height, so it
-- adds to every hit without crossing the player's view.
local LOW_PATHS: { [string]: { MarrowLash.Waypoint } } = {
	-- cuts the legs left to right, against the right tail's sweep
	Lash1 = {
		at(0.00, -2.5, -1.6, -4.5),
		at(0.10, -6.5, -1.2, -2.5),
		at(0.15, -5.0, -1.8, -7.5),
		at(0.19, 0.0, -1.7, -10.0),
		at(0.25, 6.5, -1.5, -6.5),
		at(0.46, 5.0, -1.5, -4.0),
	},
	-- and back again, against the left tail's sweep
	Lash2 = {
		at(0.00, 5.0, -1.5, -5.0),
		at(0.10, 7.5, -1.2, -2.0),
		at(0.15, 5.5, -1.8, -7.5),
		at(0.19, 0.0, -1.7, -10.0),
		at(0.25, -6.5, -1.5, -6.5),
		at(0.46, -5.0, -1.5, -4.0),
	},
	-- swings out to the open left side and stabs in through the cross slash,
	-- so the player sees it past their own body
	Lash3 = {
		at(0.00, -4.0, -1.5, -4.0),
		at(0.11, -7.0, -1.2, -1.5),
		at(0.16, -6.0, -1.0, -6.5),
		at(0.20, -2.5, -0.4, -10.5),
		at(0.27, -1.5, -0.2, -11.0),
		at(0.50, -3.5, -1.5, -5.5),
	},
	-- hooks up from the low left as the other two slam down, like a jaw closing
	Lash4 = {
		at(0.00, -3.5, -1.5, -5.0),
		at(0.20, -7.5, -1.6, -1.0),
		at(0.28, -7.0, -1.8, -5.5),
		at(0.34, -4.0, -1.6, -9.5),
		at(0.38, -2.5, -0.4, -10.5),
		at(0.44, -2.0, 1.4, -9.5),
		at(0.80, -4.0, -1.5, -5.0),
	},
}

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
		paths = LOW_PATHS,
		seed = "up",
		sway = Vector3.new(0.045, 0.015, 0.04),
		phase = 4.4,
	},
}

-- the layouts above are drawn at size 1
for _, def in TAIL_DEFS do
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
}

type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number }

type Tail = {
	def: TailDef,
	nodes: number,
	segs: { Seg },
	spear: BasePart,
	-- one continuous flesh core per tail: cylinders between ball joints along
	-- a smooth curve through the nodes, slimmer than the plates, so every gap
	-- shows the same bending red tube and never the end of a separate piece
	coreLinks: { Part },
	coreBalls: { Part },
	coreShells: { BasePart },
	coreNight: boolean?,
	wound: BasePart,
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
	fromDirs: { Vector3 },
	fromLens: { number },
	-- heading lag of each link (radians behind the body) and its world yaw speed
	lag: { number },
	lagVel: { number },
	tipPos: Vector3,
}

type Rig = {
	model: Model,
	folder: Model,
	tails: { Tail },
	light: PointLight,
	live: boolean,
	grow: number,
	wantOut: boolean,
	predictedUntil: number,
	strike: Strike?,
	lastYaw: number?,
	phase: number,
	wavePhase: number,
	waveHz: number,
	waveAmp: number,
}

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
local onEmerge: ((Model, { Vector3 }) -> ())? = nil

-- ------------------------------------------------------------------ helpers
local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function ease(rate: number, dt: number): number
	return 1 - math.exp(-dt * rate)
end

local meshOf: { [BasePart]: SpecialMesh } = setmetatable({}, { __mode = "k" }) :: any

local function blob(
	name: string,
	color: Color3,
	parent: Instance,
	reflect: number?,
	noShadow: boolean?,
	meshType: Enum.MeshType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = not noShadow
	p.Material = Enum.Material.SmoothPlastic
	p.Reflectance = reflect or 0
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = Vector3.one
	local m = Instance.new("SpecialMesh")
	m.MeshType = meshType or Enum.MeshType.Sphere
	m.Scale = Vector3.new(0.01, 0.01, 0.01)
	m.Parent = p
	meshOf[p] = m
	p.Parent = parent
	return p
end

--- A self-lit part: bright red by day, Neon at night (HollowDayNight swaps it).
local function glow(name: string, color: Color3, parent: Instance): Part
	local p = blob(name, color, parent, 0, true)
	CollectionService:AddTag(p, "HollowNeon")
	return p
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

--- One piece of the flesh core: red by day (shaded by the plate rims, so a
--- gap is brightest in its middle), Neon at night via HollowDayNight.
-- The gap glows from the middle out: a thin hot core inside a see-through
-- dark red hexagonal shell, so each gap is bright down its centre and falls
-- off to dark red at its edges (the shell is thickest seen edge-on).
local CORE = Color3.fromRGB(255, 92, 70) -- hot centre by day
-- Neon blooms with brightness: a darker centre at night keeps each gap crisp
local CORE_NIGHT = Color3.fromRGB(170, 18, 26)
local SHELL = Color3.fromRGB(150, 10, 26)
local SHELL_ALPHA = 0.55
local CORE_THIN = 0.55 -- hot core radius as a share of the shell's
local isNight = false
local CORE_SUB = 3 -- core pieces per node interval
local function corePart(name: string, shape: Enum.PartType, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = CORE
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = Vector3.new(0.05, 0.05, 0.05)
	CollectionService:AddTag(p, "HollowNeon")
	p.Parent = parent
	return p
end

local function setSize(p: BasePart, size: Vector3)
	if (p.Size - size).Magnitude > 1e-3 then
		p.Size = size
	end
end

local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}

--- Place an ellipsoid: centre, forward axis (its length), up axis, and size
--- (x = across, y = along up, z = along forward).
local function put(p: BasePart, at: Vector3, fwd: Vector3, up: Vector3, size: Vector3)
	local m = meshOf[p]
	if m and (m.Scale - size).Magnitude > 1e-3 then
		m.Scale = size
	end
	local z = -fwd
	local x = up:Cross(z)
	if x.Magnitude < 1e-4 then
		x = Vector3.xAxis:Cross(z)
		if x.Magnitude < 1e-4 then
			x = Vector3.yAxis:Cross(z)
		end
	end
	x = x.Unit
	local y = z:Cross(x)
	table.insert(bulkParts, p)
	table.insert(bulkCFrames, CFrame.fromMatrix(at, x, y, z))
end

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
			-- clean glossy plates near the root, cracked ones on the far lengths
			plate = kitPart("Plate" .. tag, if i > def.segs * 0.7 then "PlateCracked" else "Plate", folder),
			blades = { kitPart("BladeR" .. tag, "Blade", folder), kitPart("BladeL" .. tag, "Blade", folder) },
			spike = if i % 2 == 1 then kitPart("Spike" .. tag, "Spike", folder) else nil,
		}
		segs[i] = seg
	end
	local nodes = def.segs + 2
	local links: { Part } = {}
	local balls: { Part } = {}
	local shells: { BasePart } = {}
	local samples = (nodes - 1) * CORE_SUB + 1
	for k = 1, samples do
		balls[k] = corePart("CoreJoint" .. index .. "_" .. k, Enum.PartType.Ball, folder)
		if k < samples then
			links[k] = corePart("Core" .. index .. "_" .. k, Enum.PartType.Cylinder, folder)
			local sh = kitPart("CoreShell" .. index .. "_" .. k, "CoreHex", folder)
			sh.Color = SHELL
			sh.Material = Enum.Material.SmoothPlastic
			sh.Transparency = SHELL_ALPHA
			sh.CastShadow = false
			shells[k] = sh
		end
	end
	local restLines, restBacks = restFrames(def)
	return {
		def = def,
		nodes = nodes,
		segs = segs,
		spear = kitPart("Spear" .. index, "Spear", folder),
		coreLinks = links,
		coreBalls = balls,
		coreShells = shells,
		coreNight = nil,
		wound = glow("Wound" .. index, SEAM, folder),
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
		tipPos = Vector3.zero,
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
		grow = 0,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		lastYaw = nil,
		phase = math.random() * 10,
		wavePhase = 0,
		waveHz = WAVE_HZ_IDLE,
		waveAmp = WAVE_AMP_IDLE,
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
	local past = lt - move.hitAt
	return if past <= 0 then lt else move.hitAt + CARRY_THROUGH * (1 - math.exp(-past / CARRY_THROUGH))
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
	return if def.paths then def.paths[move.id] else nil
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
	local g = smooth(rig.grow)
	local anchor = (lower.CFrame * CFrame.new(def.anchor)).Position
	local dirs, lens = tail.dirs, tail.lens

	-- 1. a new strike for this tail starts from whatever pose it is in ----------
	local current = rig.strike
	if current and current ~= tail.strike and pathFor(def, current.move) then
		tail.strike = current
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
	if strike and path then
		local move = strike.move
		lt = clock - strike.start - strike.frozenFor
		blendIn = smooth(lt / STRIKE_BLEND)
		if move.heavy then
			hold, recover = RECOVER_HOLD_HEAVY, RECOVER_TIME_HEAVY
		end
		strikePose(def, path, move, lt, root.CFrame:PointToObjectSpace(anchor), links)
	end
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
		).Unit
		local len = def.spacing
		if strike then
			local back = smooth((lt - strike.move.hitAt - hold - RECOVER_STAGGER * u) / recover)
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
	local rot = root.CFrame.Rotation
	local pos, tangents = tail.pos, tail.tangents
	local lag, lagVel = tail.lag, tail.lagVel
	local gl = 0.15 + 0.85 * g -- growing: the links extend out of the wound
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
		pos[i + 1] = pos[i] + turn:VectorToWorldSpace(dirs[i]) * (lens[i] * gl)
		tail.dorsal[i + 1] = turn:VectorToWorldSpace(backs[i + 1])
		if i == 1 then
			tail.dorsal[1] = turn:VectorToWorldSpace(backs[1])
		end
	end
	for i = 1, nodes do
		local t = pos[math.min(i + 1, nodes)] - pos[math.max(i - 1, 1)]
		tangents[i] = if t.Magnitude > 1e-4 then t.Unit else rot.LookVector
		tail.dorsal[i] = square(tail.dorsal[i], tangents[i], tail.dorsal[i])
	end

	-- 5. segments ---------------------------------------------------------------
	local gw = 0.25 + 0.75 * g
	local W = def.width * gw
	for i = 1, def.segs do
		local n = i + 1
		local seg = tail.segs[i]
		local P, T, N = pos[n], tangents[n], tail.dorsal[n]
		local B = T:Cross(N)
		local u = (n - 1) / (nodes - 1)
		local w = W * widthAt(u)
		local spacing = (lens[n - 1] + lens[math.min(n, nodes - 1)]) * 0.5 * gl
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
			local sb = def.blade * gw * bladeAt(u) * (1 + 0.175 * j) -- big talons that stand well clear of the body
			local ph = (rig.wavePhase + WAVE_LAG * (nodes - n) + side * 0.5) * math.pi * 2
			local sw = math.sin(ph) * rig.waveAmp - 0.2 * striking -- fold back in a lunge
			local base = P + L * (w * 0.36) + N * (w * (0.06 + 0.05 * j)) - T * (spacing * 0.05)
			local out = L + N * (0.3 + 0.25 * j) + T * (0.2 - 0.12 * j + sw)
			putKit(blade, base, out, T, Vector3.new(sb, sb, sb))
		end
		-- hooked dorsal spike on every other segment
		local spike = seg.spike
		if spike then
			local base = P + N * (w * 0.4) - T * (spacing * 0.05)
			local ss = def.spike * gw * bladeAt(u)
			putKit(spike, base, N * 0.9 - T * 0.2, T, Vector3.new(ss, ss, ss))
		end
	end

	-- 6. spearhead --------------------------------------------------------------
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
		local size = def.spear * gw
		local back = lens[nodes - 1] * gl * 0.62
		putKit(tail.spear, P - T * back, B, T, size)
		tail.tipPos = P + T * (2 * size.Y - back)
	end

	-- 7. the flesh core: a Catmull-Rom curve through every node, from inside
	-- the wound to just inside the spear collar
	do
		local links, balls, shells = tail.coreLinks, tail.coreBalls, tail.coreShells
		if tail.coreNight ~= isNight then
			tail.coreNight = isNight
			local c = if isNight then CORE_NIGHT else CORE
			for _, b in balls do
				b.Color = c
			end
			for _, l in links do
				l.Color = c
			end
		end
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
				local r = W * widthAt(u) * 0.27 * (0.75 + 0.25 * smooth(u / 0.12))
				k += 1
				local ball = balls[k]
				setSize(ball, Vector3.one * (2 * r * CORE_THIN))
				table.insert(bulkParts, ball)
				table.insert(bulkCFrames, CFrame.new(q))
				if prevQ then
					local link = links[k - 1]
					local d = q - prevQ
					local len = d.Magnitude
					local rr = math.min(r, prevR)
					setSize(link, Vector3.new(math.max(len, 0.01), 2 * rr * CORE_THIN, 2 * rr * CORE_THIN))
					local x = if len > 1e-4 then d / len else Vector3.xAxis
					local y = x:Cross(Vector3.yAxis)
					y = if y.Magnitude > 1e-3 then y.Unit else x:Cross(Vector3.zAxis).Unit
					table.insert(bulkParts, link)
					table.insert(bulkCFrames, CFrame.fromMatrix((q + prevQ) * 0.5, x, y))
					-- the hexagonal shell, rolled with the plates (dorsal corner up)
					-- and a little long so neighbouring shells close up on a bend
					local dn = tail.dorsal[i]:Lerp(tail.dorsal[i + 1], t)
					putKit(shells[k - 1], (q + prevQ) * 0.5, x:Cross(dn), x, Vector3.new(2 * rr, math.max(len, 0.01) * 1.06, 2 * rr))
				end
				prevQ = q
				prevR = r
			end
		end
	end

	-- 8. the wound this tail tears out of
	local back, up = -tcf.LookVector, tcf.UpVector
	put(tail.wound, anchor + back * 0.2, up, back, Vector3.new(0.75, 0.16, 0.8) * g)
end

local function update(rig: Rig, root: BasePart, torso: BasePart, lower: BasePart, clock: number, dt: number)
	local strike = rig.strike
	rig.waveHz += ((if strike then WAVE_HZ_STRIKE else WAVE_HZ_IDLE) - rig.waveHz) * ease(4, dt)
	rig.waveAmp += ((if strike then WAVE_AMP_STRIKE else WAVE_AMP_IDLE) - rig.waveAmp) * ease(4, dt)
	rig.wavePhase = (rig.wavePhase + rig.waveHz * dt) % 1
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
			strike.frozenFor += dt * (1 - Tendrils.hitstopScale(clock, strike.freezeUntil))
			if clock - strike.start - strike.frozenFor > strike.move.endAt then
				rig.strike = nil
			end
		end
		local want = alive and (rig.wantOut or clock < rig.predictedUntil or rig.strike ~= nil)
		if want then
			rig.grow = math.min(1, rig.grow + dt / (if rig.strike then STRIKE_GROW_TIME else GROW_TIME))
		else
			rig.grow = math.max(0, rig.grow - dt / RETRACT_TIME)
		end
		if rig.grow > 0 and not rig.folder.Parent then
			rig.folder.Parent = fxFolder
			rig.live = false
			for _, tail in rig.tails do
				tail.tipPos = if lower then lower.Position else model:GetPivot().Position
			end
			if onEmerge and lower then
				local cb = onEmerge
				cb(model, { (lower.CFrame * CFrame.new(0, 0.15, 0.55)).Position })
			end
		end
		if rig.grow <= 0 then
			if rig.folder.Parent then
				rig.folder.Parent = nil
			end
			continue
		end
		if not root or not torso or not lower then
			continue
		end
		update(rig, root, torso, lower, clock, dt)
	end

	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ------------------------------------------------------------------ API
function Myriad.init(folder: Folder, emergeCallback: (Model, { Vector3 }) -> ())
	fxFolder = folder
	onEmerge = emergeCallback
	RunService:BindToRenderStep("HollowMyriad", Enum.RenderPriority.Character.Value + 3, step)
end

function Myriad.setOut(model: Model, out: boolean)
	if out or rigs[model] then
		getRig(model).wantOut = out
	end
end

--- Put this form away at once (the character switched to the other form).
function Myriad.hide(model: Model)
	local rig = rigs[model]
	if rig then
		rig.wantOut = false
		rig.predictedUntil = 0
		rig.strike = nil
	end
end

function Myriad.strike(model: Model, moveId: string)
	local move = MarrowLash.Moves[moveId]
	if not move then
		return
	end
	local rig = getRig(model)
	local now = os.clock()
	rig.strike = { move = move, start = now, frozenFor = 0, freezeUntil = 0 }
	rig.predictedUntil = now + MarrowLash.MARROW_LINGER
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
	if not rig or rig.grow <= 0 then
		return nil
	end
	for _, tail in rig.tails do
		if tail.def.side == side then
			return tail.tipPos
		end
	end
	return nil
end

return Myriad
