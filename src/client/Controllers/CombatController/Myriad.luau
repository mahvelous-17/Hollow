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

	Motion: each tail is a follow-the-leader Verlet chain. The spear tip is
	driven to its target (idle pose, or the move's R / L strike path, shared with
	the Marrow tendrils), the body is softly pulled toward the tail's coil curve
	and kept at constant segment spacing, and the body carries every chain so
	walking adds no lag. The blades ripple in a slow head-to-root wave; every
	rate is eased and nothing in the idle is random, so it never twitches.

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
local GROW_TIME = 0.5
local STRIKE_GROW_TIME = 0.16
local RETRACT_TIME = 0.45
local STRIKE_SCALE = 1.4
-- most a tail may turn at one joint: past this the gap on the outside of the
-- bend opens wide and the flesh core shows as a tube instead of a narrow line
local MAX_BEND = math.rad(36)
local COS_BEND, SIN_BEND = math.cos(MAX_BEND), math.sin(MAX_BEND)

-- blade ripple: a slow retrograde wave, one master phase per rig
local WAVE_LAG = 0.07

-- after each M1 the tails hold, then ease back to rest once (no rebound)
local RECOVER_TIME = 0.45
local RECOVER_DAMP = 0.5
local RECOVER_HOLD = 0.07 -- seconds the tail holds on contact before easing back
local WAVE_HZ_IDLE, WAVE_HZ_STRIKE = 0.45, 2.4
local WAVE_AMP_IDLE, WAVE_AMP_STRIKE = 0.1, 0.22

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
	c1, c2: Bezier controls relative to the anchor in the torso basis
	        (right, up, back), scaled by growth
	rest:   idle spear-tip position in HumanoidRootPart space (-z is forward)
	side:   which strike path of a move this tail follows (nil = never strikes)
	seed:   "arch" plates face the outside of a rearing arch, "up" for tails
	        that coil around the body
]]
type TailDef = {
	segs: number,
	spacing: number,
	width: number,
	anchor: Vector3,
	c1: Vector3,
	c2: Vector3,
	rest: Vector3,
	side: Side?,
	seed: "arch" | "up",
	sway: Vector3, -- idle sway amplitude of the tip (right, up, forward)
	phase: number,
}

local TAIL_DEFS: { TailDef } = {
	{ -- main tail: arches high over the right shoulder and comes down in
		-- front, the spearhead pointing at the ground beside the right knee
		segs = 7,
		spacing = 2.1,
		width = 2.6,
		anchor = Vector3.new(0.28, 0.15, 0.25),
		c1 = Vector3.new(1.2, 5.0, 4.2),
		c2 = Vector3.new(5.8, 8.8, -1.0),
		rest = Vector3.new(5.0, 2.4, -5.0),
		side = "R",
		seed = "arch",
		sway = Vector3.new(0.35, 0.25, 0.3),
		phase = 0,
	},
	{ -- second tail: sweeps out round the left side and curls up past the
		-- head, spear pointing at the sky
		segs = 7,
		spacing = 1.85,
		width = 2.2,
		anchor = Vector3.new(-0.28, 0.15, 0.25),
		c1 = Vector3.new(-3.6, 0.5, 3.4),
		c2 = Vector3.new(-6.8, 4.2, -3.2),
		rest = Vector3.new(-3.8, 7.2, -1.6),
		side = "L",
		seed = "up",
		sway = Vector3.new(0.3, 0.3, 0.25),
		phase = 2.1,
	},
	{ -- third tail: a low loop round the right leg that crosses in front of
		-- the shins, spear pointing left
		segs = 7,
		spacing = 1.95,
		width = 2.1,
		anchor = Vector3.new(0, -0.1, 0.3),
		c1 = Vector3.new(3.4, -1.6, 3.4),
		c2 = Vector3.new(6.0, -2.4, -5.0),
		rest = Vector3.new(-3.2, -1.6, -5.6),
		side = nil,
		seed = "up",
		sway = Vector3.new(0.3, 0.1, 0.25),
		phase = 4.4,
	},
}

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
	rpos: { Vector3 }, -- solved chain with the bend limit applied (drawn, never simulated)
	prev: { Vector3 },
	dorsal: { Vector3 },
	targets: { Vector3 },
	tangents: { Vector3 },
	lastAnchor: Vector3?,
	-- tip hand-off blend (same idea as the tendrils)
	path: { MarrowLash.Waypoint }?,
	pathSet: boolean,
	fromTip: Vector3,
	blendAt: number,
	blendDur: number,
	lastTipLocal: Vector3?,
	tipPos: Vector3,
	coil: number,
}

type Rig = {
	model: Model,
	folder: Model,
	tails: { Tail },
	light: PointLight,
	live: boolean,
	snapDorsal: boolean,
	grow: number,
	wantOut: boolean,
	predictedUntil: number,
	strike: Strike?,
	strikeBlend: number,
	recoverUntil: number, -- after a hit: heavy damping so the tails settle once, no rebound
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

local function bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local s = 1 - t
	return s * s * s * p0 + 3 * s * s * t * p1 + 3 * s * t * t * p2 + t * t * t * p3
end

--- Barrel width along the tail (u: 0 = root, 1 = spear): narrow where it leaves
--- the wound, heaviest through the first third, tapering toward the spear.
local function widthAt(u: number): number
	return 0.72 + 0.28 * smooth(u / 0.3) - 0.06 * smooth((u - 0.8) / 0.2)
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
		rpos = table.create(nodes, Vector3.zero),
		prev = table.create(nodes, Vector3.zero),
		dorsal = table.create(nodes, Vector3.yAxis),
		targets = table.create(nodes, Vector3.zero),
		tangents = table.create(nodes, Vector3.zAxis),
		lastAnchor = nil,
		path = nil,
		pathSet = false,
		fromTip = Vector3.zero,
		blendAt = -math.huge,
		blendDur = 1,
		lastTipLocal = nil,
		tipPos = Vector3.zero,
		coil = 0,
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
		snapDorsal = true,
		grow = 0,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		strikeBlend = 0,
		recoverUntil = 0,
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
local dtRatio = 1

local function updateTail(
	rig: Rig,
	tail: Tail,
	root: BasePart,
	lower: BasePart,
	tcf: CFrame,
	clock: number,
	dt: number
)
	local def = tail.def
	local nodes = tail.nodes
	local g = smooth(rig.grow)
	local back = -tcf.LookVector
	local up = tcf.UpVector
	local right = tcf.RightVector

	-- 1. tip target: this tail's strike path, or its idle pose -----------------
	local strike = rig.strike
	local path = if strike and def.side then strike.move.tendrils[def.side] else nil
	local tsb = if path then rig.strikeBlend else rig.strikeBlend * 0.3 -- idle tails still bristle
	local windup = false
	local tipLocal: Vector3
	local w = clock * 0.62 + rig.phase + def.phase
	local s = def.sway
	local idleTip = def.rest + Vector3.new(math.sin(w * 1.9) * s.X, math.sin(w * 1.3 + 0.7) * s.Y, math.cos(w * 1.1) * s.Z)
	if strike and path then
		local lt = clock - strike.start - strike.frozenFor
		-- the paths were drawn for the shorter tendrils: scale them out so the
		-- long tails wind up clear of the body instead of folding over it
		tipLocal = Tendrils.samplePath(path, lt) * STRIKE_SCALE
		windup = lt < strike.move.hitAt + 0.04
		-- recovery: after a short hold on contact the tail eases straight to its
		-- own rest pose in one move, instead of whipping back along the path and
		-- then travelling again to the rest pose (which read as a bounce)
		local mv = strike.move
		local holdEnd = mv.hitAt + RECOVER_HOLD
		local rt = math.clamp((lt - holdEnd) / math.max(mv.endAt - holdEnd, 0.05), 0, 1)
		if rt > 0 then
			tipLocal = tipLocal:Lerp(idleTip, smooth(rt))
			rig.recoverUntil = math.max(rig.recoverUntil, clock + RECOVER_TIME)
		end
	else
		tipLocal = idleTip
	end
	if not tail.pathSet or tail.path ~= path then
		tail.pathSet = true
		tail.path = path
		local last = tail.lastTipLocal
		if last then
			tail.fromTip = last
			tail.blendAt = clock
			tail.blendDur = if path then 0.1 else RECOVER_TIME
		end
	end
	local bt = (clock - tail.blendAt) / tail.blendDur
	if bt < 1 then
		tipLocal = tail.fromTip:Lerp(tipLocal, smooth(bt))
	end
	tail.lastTipLocal = tipLocal

	local anchor = (lower.CFrame * CFrame.new(def.anchor)).Position
	local headTarget = anchor:Lerp(root.CFrame:PointToWorldSpace(tipLocal), g)

	-- 2. coil curve the body is softly pulled toward ---------------------------
	local reach = (headTarget - anchor).Magnitude
	local c1 = anchor + (right * def.c1.X + up * def.c1.Y + back * def.c1.Z) * g
	local c2 = anchor + (right * def.c2.X + up * def.c2.Y + back * def.c2.Z) * g
	local fullLen = def.spacing * (nodes - 1)
	local lunge = math.clamp((reach - fullLen * 0.7) / (fullLen * 0.5), 0, 1)
	c2 = c2:Lerp(anchor:Lerp(headTarget, 0.66) + up * 1.0 * g, lunge)
	local swayW = clock * 1.6 + rig.phase + def.phase
	local targets = tail.targets
	for i = 1, nodes do
		local u = (i - 1) / (nodes - 1)
		local p = bezier(anchor, c1, c2, headTarget, u)
		if i > 1 and i < nodes then
			local amp = (0.16 * (1 - tsb) + 0.05 * tsb) * g * math.sin(math.pi * u)
			p += right * (math.sin(swayW + u * 3.6) * amp) + up * (math.sin(swayW * 0.8 + u * 2.9 + 1.3) * amp * 0.6)
		end
		targets[i] = p
	end

	-- 3. Verlet follow-the-leader chain ----------------------------------------
	local pos, prev = tail.pos, tail.prev
	if not rig.live or (pos[1] - anchor).Magnitude > 30 then
		for i = 1, nodes do
			pos[i] = targets[i]
			prev[i] = targets[i]
		end
		tail.lastAnchor = anchor
	end
	-- the body carries the tails: walking moves every chain with it, so inertia
	-- only comes from turning and from the strikes themselves
	local lastAnchor = tail.lastAnchor
	if lastAnchor then
		local carry = anchor - lastAnchor
		for i = 2, nodes do
			pos[i] += carry
			prev[i] += carry
		end
	end
	tail.lastAnchor = anchor
	local f60 = math.min(dt * 60, 3)
	-- recovering from a hit: near-critical damping, so the tail eases back to
	-- rest in one move instead of springing past it
	local damp = (if clock < rig.recoverUntil then RECOVER_DAMP else 0.9) ^ f60
	for i = 2, nodes do
		local u = (i - 1) / (nodes - 1)
		local p = pos[i]
		local vel = (p - prev[i]) * (damp * dtRatio)
		prev[i] = p
		p += vel
		local k = if i == nodes
			then math.min((if clock < rig.recoverUntil then 0.6 else 0.2) + 0.7 * tsb, 0.9)
			else (0.34 - 0.24 * math.sqrt(u)) * (1 - 0.5 * tsb) + 0.02
		pos[i] = p + (targets[i] - p) * (1 - (1 - k) ^ f60)
	end
	pos[1] = anchor
	prev[1] = anchor
	-- wind-up coils the tail a little, contact releases it a touch long (a whip)
	local coilTarget = if windup then 1 elseif path then -0.15 else 0
	tail.coil += (coilTarget - tail.coil) * ease(if windup then 10 else 7, dt)
	-- a strike path is shorter than the resting coil: the plates telescope
	-- (shorter spacing) rather than the chain folding up into kinks
	local tight = math.clamp(reach * 1.2 / (nodes - 1), def.spacing * 0.62, def.spacing)
	local natural = def.spacing + (tight - def.spacing) * tsb
	local spacing = math.max(natural * (1 - 0.1 * tail.coil), reach * 1.03 / (nodes - 1)) * (0.15 + 0.85 * g)
	for _ = 1, 4 do
		for i = 2, nodes do
			local a, b = pos[i - 1], pos[i]
			local d = b - a
			local m = d.Magnitude
			if m > 1e-4 then
				local corr = d * ((m - spacing) / m)
				if i == 2 then
					pos[i] = b - corr
				else
					pos[i - 1] = a + corr * 0.5
					pos[i] = b - corr * 0.5
				end
			end
		end
	end
	-- bend limit, applied to a render copy of the chain only: each link past the
	-- second joint is turned back toward the one before it, and the nodes after
	-- it are pulled along behind (follow-the-leader), so the rest of the tail
	-- keeps its coil instead of swinging out straight. Doing this inside the
	-- solver fed the correction back into the Verlet velocities and made the
	-- tails shake.
	local rpos = tail.rpos
	for i = 1, nodes do
		rpos[i] = pos[i]
	end
	for i = 4, nodes do
		local d1 = rpos[i - 1] - rpos[i - 2]
		local d2 = rpos[i] - rpos[i - 1]
		local m1, m2 = d1.Magnitude, d2.Magnitude
		if m1 > 1e-4 and m2 > 1e-4 then
			local u1, u2 = d1 / m1, d2 / m2
			local c = u1:Dot(u2)
			if c < COS_BEND then
				local ax = u1:Cross(u2)
				if ax.Magnitude > 1e-4 then
					ax = ax.Unit
					rpos[i] = rpos[i - 1] + (u1 * COS_BEND + ax:Cross(u1) * SIN_BEND) * m2
					for j = i + 1, nodes do
						local d = rpos[j] - rpos[j - 1]
						local m = d.Magnitude
						if m > 1e-4 then
							rpos[j] = rpos[j - 1] + d * ((pos[j] - pos[j - 1]).Magnitude / m)
						end
					end
				end
			end
		end
	end
	pos = rpos

	-- 4. frames: tangent + parallel-transported dorsal, eased so it never flips
	local tangents = tail.tangents
	for i = 1, nodes do
		local a = pos[math.max(i - 1, 1)]
		local b = pos[math.min(i + 1, nodes)]
		local t = b - a
		tangents[i] = if t.Magnitude > 1e-4 then t.Unit else up
	end
	local t1 = tangents[1]
	local seed = if def.seed == "arch" then right:Cross(t1) else up - t1 * up:Dot(t1)
	local dorsal = if seed.Magnitude > 1e-3 then seed.Unit else back
	local dk = if rig.snapDorsal then 1 else ease(18, dt)
	for i = 1, nodes do
		local t = tangents[i]
		if i > 1 then
			dorsal = transport(dorsal, tangents[i - 1], t)
		end
		dorsal = dorsal - t * dorsal:Dot(t)
		dorsal = if dorsal.Magnitude > 1e-4 then dorsal.Unit else tail.dorsal[i]
		local eased = tail.dorsal[i]:Lerp(dorsal, dk)
		eased = eased - t * eased:Dot(t)
		eased = if eased.Magnitude > 1e-4 then eased.Unit else dorsal
		tail.dorsal[i] = eased
		dorsal = eased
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
		-- the armour plate: a long sleeve with a raised centre ridge, long
		-- enough to overlap the next one so only a narrow gap of core shows
		putKit(seg.plate, P, B, T, Vector3.new(w, spacing * 1.0, w))

		-- a pair of chunky hooked talons out of the plate's flanks, each with
		-- its own fixed size and angle so the rows never read as legs. A left
		-- talon is the right one turned about T (it is symmetric through its
		-- thickness, so that is a true mirror).
		for side = 0, 1 do
			local blade = seg.blades[side + 1]
			local s = if side == 0 then 1 else -1
			local L = B * s
			local j = ((i * 7 + side * 3 + #tail.segs * 5) % 5) / 4 - 0.5 -- fixed -0.5..0.5
			local sb = w * (0.8 + 0.14 * j) -- big talons that stand well clear of the body
			local ph = (rig.wavePhase + WAVE_LAG * (nodes - n) + side * 0.5) * math.pi * 2
			local sw = math.sin(ph) * rig.waveAmp - 0.3 * tsb -- fold back in a lunge
			local base = P + L * (w * 0.4) + N * (w * (0.06 + 0.05 * j)) - T * (spacing * 0.05)
			local out = L + N * (0.3 + 0.25 * j) + T * (0.2 - 0.12 * j + sw)
			putKit(blade, base, out, T, Vector3.new(sb, sb, sb))
		end
		-- hooked dorsal spike on every other segment
		local spike = seg.spike
		if spike then
			local base = P + N * (w * 0.46) - T * (spacing * 0.05)
			local ss = 0.55 * w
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
		local w = W * widthAt(1)
		-- fang head, as wide as the body at its collar and two plates long; its
		-- collar seats against the front lip of the last plate (the core runs
		-- on inside it, so the collar is never an empty opening)
		local sx = w * 1.25
		local back = spacing * 0.62
		putKit(tail.spear, P - T * back, B, T, Vector3.new(sx, sx, sx))
		tail.tipPos = P + T * (2 * sx - back)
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
				local r = W * widthAt(u) * 0.3 * (0.75 + 0.25 * smooth(u / 0.12))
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
	put(tail.wound, anchor + back * 0.2, up, back, Vector3.new(0.75, 0.16, 0.8) * g)
end

local function update(rig: Rig, root: BasePart, torso: BasePart, lower: BasePart, clock: number, dt: number)
	local strike = rig.strike
	rig.waveHz += ((if strike then WAVE_HZ_STRIKE else WAVE_HZ_IDLE) - rig.waveHz) * ease(4, dt)
	rig.waveAmp += ((if strike then WAVE_AMP_STRIKE else WAVE_AMP_IDLE) - rig.waveAmp) * ease(4, dt)
	rig.wavePhase = (rig.wavePhase + rig.waveHz * dt) % 1
	local tcf = torso.CFrame
	for _, tail in rig.tails do
		updateTail(rig, tail, root, lower, tcf, clock, dt)
	end
	rig.live = true
	rig.snapDorsal = false
end

local lastClock = os.clock()
local lastDt = 1 / 60
local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	local ct = Lighting.ClockTime
	isNight = ct >= 18 or ct < 6.3
	lastClock = clock
	dtRatio = math.clamp(dt / lastDt, 0.8, 1.25)
	lastDt = dt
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
				rig.recoverUntil = clock + RECOVER_TIME
			end
		end
		rig.strikeBlend += ((if rig.strike then 1 else 0) - rig.strikeBlend) * ease(if rig.strike then 30 else 5, dt)
		local want = alive and (rig.wantOut or clock < rig.predictedUntil or rig.strike ~= nil)
		if want then
			rig.grow = math.min(1, rig.grow + dt / (if rig.strike then STRIKE_GROW_TIME else GROW_TIME))
		else
			rig.grow = math.max(0, rig.grow - dt / RETRACT_TIME)
		end
		if rig.grow > 0 and not rig.folder.Parent then
			rig.folder.Parent = fxFolder
			rig.live = false
			rig.snapDorsal = true
			for _, tail in rig.tails do
				tail.lastTipLocal = nil
				tail.blendAt = -math.huge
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
	rig.recoverUntil = 0 -- a chained hit comes out at full speed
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
