--!strict
--[[
	Myriad — the armoured, segmented kagune form (client only, purely visual).

	Three heavy segmented tails tear out of the lower back and coil around the
	body: the main tail rears behind the back and hangs its spear tip over the
	right shoulder, the second wraps around the left side to the front at waist
	height, the third sweeps low around the right leg. It is our own design in
	the game's blood-and-bone palette.

	Each tail segment:
	  * a thick barrel of glossy dark armour (a full sleeve, not just a top
	    plate) with a darker flared collar at its front edge;
	  * raw flesh between the barrels that glows red (Neon at night through the
	    HollowNeon tag), plus glowing vein cracks on some plates;
	  * a large curved, hooked blade on each side that sweeps back toward the
	    root, and a hooked dorsal spike on every other segment;
	The tip is a long smooth spearhead with two back-hooked barbs.

	Motion: each tail is a follow-the-leader Verlet chain. The spear tip is
	driven to its target (idle pose, or the move's R / L strike path, shared with
	the Marrow tendrils), the body is softly pulled toward the tail's coil curve
	and kept at constant segment spacing, and the body carries every chain so
	walking adds no lag. The blades ripple in a slow head-to-root wave; every
	rate is eased and nothing in the idle is random, so it never twitches.

	Rendering: anchored sphere-mesh parts sized through SpecialMesh.Scale and
	placed with one Workspace:BulkMoveTo per frame (no EditableMesh needed).

	API mirrors Tendrils: init, setOut, hide, strike, freeze, tip.
]]

local CollectionService = game:GetService("CollectionService")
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
local SPEAR_REACH = 1.7 -- the strike point sits this far ahead of the last node

-- blade ripple: a slow retrograde wave, one master phase per rig
local WAVE_LAG = 0.07
local WAVE_HZ_IDLE, WAVE_HZ_STRIKE = 0.45, 2.4
local WAVE_AMP_IDLE, WAVE_AMP_STRIKE = 0.1, 0.22

-- palette: dark wine-violet armour, black blades, glowing blood in every seam
local ARMOR = Color3.fromRGB(68, 14, 42)
local ARMOR_ALT = Color3.fromRGB(54, 11, 34)
local COLLAR = Color3.fromRGB(24, 5, 14)
local BLADE_ROOT = Color3.fromRGB(48, 11, 32)
local BLADE_TIP = Color3.fromRGB(12, 4, 8)
local SEAM = Color3.fromRGB(235, 28, 44)
local CRACK = Color3.fromRGB(255, 48, 60)
local SPEAR = Color3.fromRGB(62, 13, 40)
local GLOSS = 0.08 -- glossy but low: higher mirrors the blue sky
local BLADE_GLOSS = 0.06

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
	{ -- main tail: rears behind the back, spear hangs over the right shoulder
		segs = 7,
		spacing = 1.36,
		width = 1.45,
		anchor = Vector3.new(0.28, 0.15, 0.25),
		c1 = Vector3.new(0.3, 1.2, 3.2),
		c2 = Vector3.new(1.8, 8.0, 2.6),
		rest = Vector3.new(2.3, 7.2, -2.4),
		side = "R",
		seed = "arch",
		sway = Vector3.new(0.5, 0.28, 0.32),
		phase = 0,
	},
	{ -- second tail: wraps around the left side to the front at waist height
		segs = 6,
		spacing = 1.3,
		width = 1.3,
		anchor = Vector3.new(-0.28, 0.15, 0.25),
		c1 = Vector3.new(-2.0, 0.2, 3.2),
		c2 = Vector3.new(-5.0, 1.0, -0.5),
		rest = Vector3.new(-2.2, 2.0, -3.8),
		side = "L",
		seed = "up",
		sway = Vector3.new(0.3, 0.35, 0.25),
		phase = 2.1,
	},
	{ -- third tail: sweeps low around the right leg, spear near the ground
		segs = 6,
		spacing = 1.3,
		width = 1.2,
		anchor = Vector3.new(0, -0.1, 0.3),
		c1 = Vector3.new(1.5, -1.0, 3.2),
		c2 = Vector3.new(4.6, -2.6, 0.5),
		rest = Vector3.new(2.0, -2.5, -3.6),
		side = nil,
		seed = "up",
		sway = Vector3.new(0.35, 0.12, 0.3),
		phase = 4.4,
	},
}

-- ------------------------------------------------------------------ types
type Seg = {
	core: BasePart,
	barrel: BasePart,
	collar: BasePart,
	blades: { BasePart }, -- [side*3 + j]: root, mid, hook for right then left
	spike: { BasePart }?,
	crack: BasePart?,
}

type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number }

type Tail = {
	def: TailDef,
	nodes: number,
	segs: { Seg },
	spear: { BasePart }, -- seam, base, blade, needle, barb R, barb L
	wound: BasePart,
	pos: { Vector3 },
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

--- Place a cylinder-mesh part (its axis is the part's X): centre, axis, up,
--- length along the axis, diameter along up, diameter across.
local function putCyl(p: BasePart, at: Vector3, axis: Vector3, up: Vector3, length: number, dUp: number, dAcross: number)
	local m = meshOf[p]
	local size = Vector3.new(length, dUp, dAcross)
	if m and (m.Scale - size).Magnitude > 1e-3 then
		m.Scale = size
	end
	local y = up - axis * up:Dot(axis)
	y = if y.Magnitude > 1e-4 then y.Unit else axis:Cross(Vector3.xAxis).Unit
	table.insert(bulkParts, p)
	table.insert(bulkCFrames, CFrame.fromMatrix(at, axis, y, axis:Cross(y)))
end

--- An ellipsoid stretched between two points (a blade or spike section).
--- `thick` is measured along `up`; `flat` > 1 widens it across, so with `up`
--- normal to the blade's plane it reads as a broad flat blade, not a rod.
local function bone(p: BasePart, a: Vector3, b: Vector3, thick: number, up: Vector3, flat: number?)
	local d = b - a
	local len = d.Magnitude
	if len < 1e-4 then
		put(p, a, Vector3.zAxis, up, Vector3.new(0.01, 0.01, 0.01))
		return
	end
	put(p, (a + b) * 0.5, d / len, up, Vector3.new(thick * (flat or 1), thick, len * 1.16 + thick * 0.25))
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
	return 0.6 + 0.4 * smooth(u / 0.22) - 0.3 * smooth((u - 0.45) / 0.55)
end

-- ------------------------------------------------------------------ build
local function buildTail(def: TailDef, index: number, folder: Model): Tail
	local segs: { Seg } = {}
	for i = 1, def.segs do
		local tag = index .. "_" .. i
		local armor = if i % 2 == 0 then ARMOR_ALT else ARMOR
		local seg: Seg = {
			core = glow("Seam" .. tag, SEAM, folder),
			barrel = blob("Barrel" .. tag, armor, folder, GLOSS, false, Enum.MeshType.Cylinder),
			collar = blob("Collar" .. tag, COLLAR, folder, GLOSS * 0.6, true, Enum.MeshType.Cylinder),
			blades = {},
			spike = nil,
			crack = nil,
		}
		for side = 0, 1 do
			seg.blades[side * 3 + 1] = blob("BladeRoot" .. tag .. side, BLADE_ROOT, folder, BLADE_GLOSS, true)
			seg.blades[side * 3 + 2] = blob("BladeMid" .. tag .. side, BLADE_ROOT:Lerp(BLADE_TIP, 0.55), folder, BLADE_GLOSS, true)
			seg.blades[side * 3 + 3] = blob("BladeHook" .. tag .. side, BLADE_TIP, folder, BLADE_GLOSS, true)
		end
		if i % 2 == 1 then
			seg.spike = {
				blob("SpikeBase" .. tag, BLADE_ROOT, folder, BLADE_GLOSS, true),
				blob("SpikeHook" .. tag, BLADE_TIP, folder, BLADE_GLOSS, true),
			}
		end
		if i % 2 == 0 then
			seg.crack = glow("Crack" .. tag, CRACK, folder)
		end
		segs[i] = seg
	end
	local spear = {
		glow("SpearSeam" .. index, SEAM, folder),
		blob("SpearBase" .. index, SPEAR, folder, GLOSS * 1.3),
		blob("SpearBlade" .. index, SPEAR:Lerp(BLADE_TIP, 0.4), folder, GLOSS * 1.5),
		blob("SpearNeedle" .. index, BLADE_TIP, folder, GLOSS, true),
		blob("SpearBarbR" .. index, BLADE_TIP, folder, BLADE_GLOSS, true),
		blob("SpearBarbL" .. index, BLADE_TIP, folder, BLADE_GLOSS, true),
	}
	local nodes = def.segs + 2
	return {
		def = def,
		nodes = nodes,
		segs = segs,
		spear = spear :: { BasePart },
		wound = glow("Wound" .. index, SEAM, folder),
		pos = table.create(nodes, Vector3.zero),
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
	if strike and path then
		local lt = clock - strike.start - strike.frozenFor
		tipLocal = Tendrils.samplePath(path, lt)
		windup = lt < strike.move.hitAt + 0.04
	else
		local w = clock * 0.62 + rig.phase + def.phase
		local s = def.sway
		tipLocal = def.rest + Vector3.new(math.sin(w * 1.9) * s.X, math.sin(w * 1.3 + 0.7) * s.Y, math.cos(w * 1.1) * s.Z)
	end
	if not tail.pathSet or tail.path ~= path then
		tail.pathSet = true
		tail.path = path
		local last = tail.lastTipLocal
		if last then
			tail.fromTip = last
			tail.blendAt = clock
			tail.blendDur = if path then 0.1 else 0.3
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
	local damp = 0.9 ^ f60
	for i = 2, nodes do
		local u = (i - 1) / (nodes - 1)
		local p = pos[i]
		local vel = (p - prev[i]) * (damp * dtRatio)
		prev[i] = p
		p += vel
		local k = if i == nodes
			then 0.2 + 0.7 * tsb
			else (0.34 - 0.24 * math.sqrt(u)) * (1 - 0.5 * tsb) + 0.02
		pos[i] = p + (targets[i] - p) * (1 - (1 - k) ^ f60)
	end
	pos[1] = anchor
	prev[1] = anchor
	-- wind-up coils the tail a little, contact releases it a touch long (a whip)
	local coilTarget = if windup then 1 elseif path then -0.6 else 0
	tail.coil += (coilTarget - tail.coil) * ease(if windup then 10 else 7, dt)
	local spacing = math.max(def.spacing * (1 - 0.1 * tail.coil), reach * 1.03 / (nodes - 1)) * (0.15 + 0.85 * g)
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
		-- glowing flesh tube, only visible in the seams between barrels
		put(seg.core, P, T, N, Vector3.new(w * 0.74, w * 0.7, spacing * 1.15))
		-- the barrel: a heavy armour sleeve (a cylinder, slightly flattened), with
		-- a gap of glowing flesh before the next one
		putCyl(seg.barrel, P - T * (spacing * 0.02), T, N, spacing * 0.74, w * 0.9, w)
		-- darker flared band on the barrel's front edge
		putCyl(seg.collar, P + T * (spacing * 0.33), T, N, spacing * 0.12, w * 0.98, w * 1.08)
		if seg.crack then
			-- a glowing vein crack running diagonally over the plate
			local dir = (T + B * 0.55).Unit
			put(seg.crack, P + N * (w * 0.45) + B * (w * 0.08), dir, N, Vector3.new(0.09 * gw, 0.06 * gw, spacing * 0.7))
		end

		-- hooked blades, one each side, raked back toward the root and rippling
		local bs = W * (0.7 + 0.5 * math.sin(math.pi * math.clamp(u * 1.15, 0, 1))) -- biggest mid-tail
		for side = 0, 1 do
			local s = if side == 0 then 1 else -1
			local L = B * s
			local ph = (rig.wavePhase + WAVE_LAG * (nodes - n) + side * 0.5) * math.pi * 2
			local sw = math.sin(ph) * rig.waveAmp - 0.3 * tsb -- fold back in a lunge
			local base = P + L * (w * 0.4) + N * (w * 0.06)
			local d1 = (L * 0.92 - T * (0.18 - sw) + N * 0.22).Unit
			local m1 = base + d1 * (0.7 * bs)
			local d2 = (L * 0.45 - T * (0.8 - sw * 0.6) + N * 0.1).Unit
			local m2 = m1 + d2 * (0.8 * bs)
			local d3 = (-L * 0.15 - T * 0.8 - N * 0.25).Unit -- hook curls back and in
			local tip = m2 + d3 * (0.65 * bs)
			-- the blade's plane holds L and T, so N is its thin axis
			local bn = (N - d2 * N:Dot(d2)).Unit
			bone(seg.blades[side * 3 + 1], base, m1, 0.12 * bs, bn, 3.2)
			bone(seg.blades[side * 3 + 2], m1, m2, 0.09 * bs, bn, 3.0)
			bone(seg.blades[side * 3 + 3], m2, tip, 0.05 * bs, bn, 2.6)
		end
		-- hooked dorsal spike on every other segment
		local spike = seg.spike
		if spike then
			local base = P + N * (w * 0.4) - T * (spacing * 0.05)
			local m1 = base + (N * 0.85 - T * 0.5).Unit * (0.6 * bs)
			local tip = m1 + (N * 0.1 - T).Unit * (0.55 * bs)
			bone(spike[1], base, m1, 0.1 * bs, B, 2.6)
			bone(spike[2], m1, tip, 0.05 * bs, B, 2.2)
		end
	end

	-- 6. spearhead --------------------------------------------------------------
	do
		local P, T, N = pos[nodes], tangents[nodes], tail.dorsal[nodes]
		local B = T:Cross(N)
		local w = W * widthAt(1)
		local sp = tail.spear
		put(sp[1], P - T * (spacing * 0.15), T, N, Vector3.new(w * 0.82, w * 0.78, spacing * 0.7))
		put(sp[2], P + T * (0.45 * gw), T, N, Vector3.new(w * 1.05, w * 0.82, 1.5 * gw))
		put(sp[3], P + T * (1.25 * gw), T, N, Vector3.new(w * 0.62, w * 0.36, 1.7 * gw))
		put(sp[4], P + T * (1.95 * gw), T, N, Vector3.new(0.16 * gw, 0.12 * gw, 1.1 * gw))
		for side = 0, 1 do
			local s = if side == 0 then 1 else -1
			local a = P + T * (0.5 * gw) + B * (s * w * 0.42)
			local b = a + (B * s * 0.55 - T * 0.85 + N * 0.1).Unit * (0.7 * gw)
			bone(sp[5 + side], a, b, 0.07 * gw, N, 2.4)
		end
		tail.tipPos = P + T * (SPEAR_REACH * gw)
	end

	-- 7. the wound this tail tears out of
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
