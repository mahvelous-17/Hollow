--!strict
--[[
	Myriad — the segmented kagune form (client only, purely visual).

	One long armoured tail bursts from the lower back, climbs behind the spine and
	arches over the right shoulder so its head hangs forward, watching. It is our
	own design: a myriapod-like body built from the same crimson sinew and black
	bone as the Marrow tendrils, so both forms read as one ghoul's biology.

	Anatomy (numbers from Scolopendra references, see the design note):
	  * 22 trunk segments + head. Each segment is a wet flesh core under an
	    overlapping glossy tergite plate with a darker rear rim; plates alternate
	    long / short like the real animal.
	  * one leg pair per segment, three parts each (femur, tibia, claw), driven by
	    a retrograde metachronal wave: one master phase, each leg ~0.06 cycle
	    behind the one in front, left and right legs in antiphase.
	  * head with a glossy cephalic plate, two forcipule pincers that open in the
	    wind-up and snap shut on contact, and two antennae that sweep slowly.
	  * a glowing spiracle on alternate segments (Neon at night via HollowNeon).

	Motion: a follow-the-leader Verlet chain. The head is driven to its target
	(rest pose or the move's strike path), the body is pulled softly toward a rest
	curve and kept at constant segment spacing, so the trunk trails the head's
	path with real weight. Every rate (leg frequency, pincer opening, segment
	roll) is eased; nothing in the idle is random, so it never twitches.

	Rendering: anchored sphere-mesh parts sized through SpecialMesh.Scale and
	placed with one Workspace:BulkMoveTo per frame (no EditableMesh needed).

	API mirrors Tendrils: init, setOut, strike, freeze, tip.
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
local TRUNK = 22 -- leg-bearing trunk segments
local NODES = TRUNK + 2 -- 1 = anchor in the back, 2..TRUNK+1 = trunk, last = head
local HEAD = NODES
local SPACING = 0.6 -- studs between segment centres at rest
local WIDTH = 1.05 -- trunk width at its widest
local GROW_TIME = 0.5
local STRIKE_GROW_TIME = 0.16
local RETRACT_TIME = 0.45

-- head rest pose in HumanoidRootPart space: over the right shoulder, hanging forward
local REST_HEAD = Vector3.new(1.7, 7.4, -1.9)

-- legs: retrograde metachronal wave (Diaz et al. 2023: ~0.06 cycle lag per leg)
local LEG_LAG = 0.06
local LEG_HZ_IDLE, LEG_HZ_STRIKE = 0.55, 3.2
local LEG_SWING_IDLE, LEG_SWING_STRIKE = 0.32, 0.55

-- palette: same blood and bone as the Marrow tendrils
local CHITIN = Color3.fromRGB(96, 14, 23)
local CHITIN_BAND = Color3.fromRGB(70, 10, 17)
local CHITIN_HEAD = Color3.fromRGB(40, 6, 11)
local RIM = Color3.fromRGB(12, 3, 5)
local MEMBRANE = Color3.fromRGB(168, 26, 38) -- raw flesh showing between the plates
local FLESH = Color3.fromRGB(116, 19, 30)
local FLESH_DEEP = Color3.fromRGB(70, 10, 17)
local LEG_ROOT = Color3.fromRGB(92, 20, 27)
local LEG_MID = Color3.fromRGB(40, 22, 22)
local LEG_TIP = Color3.fromRGB(14, 11, 11)
local SPIRACLE = Color3.fromRGB(255, 52, 64)
local WET = 0.05
local GLOSS = 0.045 -- low: high reflectance mirrors the blue sky and reads purple

-- ------------------------------------------------------------------ types
type Seg = {
	core: BasePart,
	plate: BasePart,
	rim: BasePart,
	legs: { BasePart }, -- [side*3 + j]: femur, tibia, claw for R then L
	spiracle: BasePart?,
	keel: BasePart,
}

type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number }

type Rig = {
	model: Model,
	folder: Model,
	segs: { Seg },
	head: { BasePart }, -- core, plate, pincers (4), antennae (6)
	wound: { BasePart },
	light: PointLight,
	pos: { Vector3 },
	prev: { Vector3 },
	dorsal: { Vector3 },
	live: boolean,
	snapDorsal: boolean,
	lastAnchor: Vector3?,
	grow: number,
	wantOut: boolean,
	predictedUntil: number,
	strike: Strike?,
	strikeBlend: number,
	phase: number,
	legPhase: number,
	legHz: number,
	legSwing: number,
	jaw: number, -- 0 closed .. 1 open
	coil: number, -- 0..1 body compression in the wind-up, released at contact
	-- tip hand-off blend (same idea as the tendrils)
	src: Strike?,
	srcSet: boolean,
	fromTip: Vector3,
	blendAt: number,
	blendDur: number,
	lastTipLocal: Vector3?,
	headPos: Vector3,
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

local function blob(name: string, color: Color3, parent: Instance, reflect: number?, noShadow: boolean?): Part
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
	m.MeshType = Enum.MeshType.Sphere
	m.Scale = Vector3.new(0.01, 0.01, 0.01)
	m.Parent = p
	meshOf[p] = m
	p.Parent = parent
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

--- An ellipsoid stretched between two points (a limb bone).
local function bone(p: BasePart, a: Vector3, b: Vector3, thick: number, up: Vector3)
	local d = b - a
	local len = d.Magnitude
	if len < 1e-4 then
		put(p, a, Vector3.zAxis, up, Vector3.new(0.01, 0.01, 0.01))
		return
	end
	put(p, (a + b) * 0.5, d / len, up, Vector3.new(thick, thick, len * 1.18 + thick * 0.3))
end

--- Trunk width at chain position u (0 = root, 1 = head): narrow where it leaves
--- the wound, full through the body, a touch narrower behind the head.
local function widthAt(u: number): number
	return WIDTH * (0.62 + 0.38 * smooth(u / 0.3) - 0.06 * smooth((u - 0.85) / 0.15))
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

-- ------------------------------------------------------------------ build
local function buildRig(model: Model): Rig
	local folder = Instance.new("Model")
	folder.Name = "Myriad_" .. model.Name
	local flesh = Instance.new("Model")
	flesh.Name = "Flesh"
	flesh.Parent = folder

	local segs: { Seg } = {}
	for i = 1, TRUNK do
		local u = i / (TRUNK + 1)
		local band = i % 2 == 0
		local plateCol = (if band then CHITIN_BAND else CHITIN):Lerp(CHITIN_HEAD, smooth((u - 0.6) / 0.4) * 0.6)
		local seg: Seg = {
			core = blob("Core" .. i, FLESH_DEEP:Lerp(MEMBRANE, smooth(u / 0.35)), flesh, WET),
			plate = blob("Plate" .. i, plateCol, folder, GLOSS),
			rim = blob("Rim" .. i, RIM, folder, GLOSS * 0.5, true),
			legs = {},
			spiracle = nil,
			keel = blob("Keel" .. i, RIM:Lerp(plateCol, 0.5), folder, GLOSS, true),
		}
		for side = 0, 1 do
			seg.legs[side * 3 + 1] = blob("Femur" .. i .. side, LEG_ROOT, folder, 0.04, true)
			seg.legs[side * 3 + 2] = blob("Tibia" .. i .. side, LEG_MID, folder, 0.04, true)
			seg.legs[side * 3 + 3] = blob("Claw" .. i .. side, LEG_TIP, folder, 0.02, true)
		end
		if i % 2 == 1 then
			local sp = blob("Spiracle" .. i, SPIRACLE, folder, 0)
			sp.CastShadow = false
			CollectionService:AddTag(sp, "HollowNeon")
			seg.spiracle = sp
		end
		segs[i] = seg
	end

	local head: { BasePart } = {
		blob("HeadCore", FLESH_DEEP, flesh, WET),
		blob("HeadPlate", CHITIN_HEAD, folder, GLOSS * 1.3),
		blob("PincerBaseR", LEG_ROOT, folder, 0.04),
		blob("PincerFangR", LEG_TIP, folder, 0.03),
		blob("PincerBaseL", LEG_ROOT, folder, 0.04),
		blob("PincerFangL", LEG_TIP, folder, 0.03),
	}
	for side = 0, 1 do
		for j = 1, 3 do
			table.insert(head, blob("Antenna" .. side .. j, LEG_ROOT:Lerp(LEG_TIP, j / 3), folder, 0.03, true))
		end
	end
	-- [13], [14]: a small glossy eye cluster each side; [15]: the glint in the mouth
	for side = 0, 1 do
		table.insert(head, blob("Eye" .. side, Color3.fromRGB(8, 2, 3), folder, 0.25, true))
	end
	local maw = blob("Maw", SPIRACLE, folder, 0, true)
	CollectionService:AddTag(maw, "HollowNeon")
	table.insert(head, maw)

	local wound: { BasePart } = {
		blob("WoundA", FLESH_DEEP, flesh, WET),
		blob("WoundB", FLESH, flesh, WET),
	}

	-- same subsurface trick as the tendrils: flesh keeps its red in shadow and at night
	local glow = Instance.new("Highlight")
	glow.Name = "Subsurface"
	glow.FillColor = Color3.fromRGB(150, 10, 26)
	glow.FillTransparency = 0.89
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Adornee = flesh
	glow.Parent = folder

	local light = Instance.new("PointLight")
	light.Name = "WoundLight"
	light.Color = Color3.fromRGB(255, 40, 56)
	light.Range = 6
	light.Brightness = 0.4
	light.Shadows = false
	light.Parent = wound[1]
	CollectionService:AddTag(light, "HollowNightLight")

	local rig: Rig = {
		model = model,
		folder = folder,
		segs = segs,
		head = head,
		wound = wound,
		light = light,
		pos = table.create(NODES, Vector3.zero),
		prev = table.create(NODES, Vector3.zero),
		dorsal = table.create(NODES, Vector3.yAxis),
		live = false,
		snapDorsal = true,
		lastAnchor = nil,
		grow = 0,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		strikeBlend = 0,
		phase = math.random() * 10,
		legPhase = 0,
		legHz = LEG_HZ_IDLE,
		legSwing = LEG_SWING_IDLE,
		jaw = 0,
		coil = 0,
		src = nil,
		srcSet = false,
		fromTip = Vector3.zero,
		blendAt = -math.huge,
		blendDur = 1,
		lastTipLocal = nil,
		headPos = Vector3.zero,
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
local targets: { Vector3 } = table.create(NODES, Vector3.zero)
local tangents: { Vector3 } = table.create(NODES, Vector3.zAxis)
local dtRatio = 1

local function update(rig: Rig, root: BasePart, torso: BasePart, lower: BasePart, clock: number, dt: number)
	local g = smooth(rig.grow)
	local sb = rig.strikeBlend
	local tcf = torso.CFrame
	local back = -tcf.LookVector
	local up = tcf.UpVector
	local right = tcf.RightVector

	-- 1. head target --------------------------------------------------------
	local strike = rig.strike
	local windup = false
	local tipLocal: Vector3
	local path = strike and (strike.move.tendrils.R or strike.move.tendrils.L)
	if strike and path then
		local lt = clock - strike.start - strike.frozenFor
		tipLocal = Tendrils.samplePath(path, lt)
		windup = lt < strike.move.hitAt + 0.04
	else
		-- alert idle: slow head yaw and bob (~0.3 Hz), never random
		local w = clock + rig.phase
		tipLocal = REST_HEAD
			+ Vector3.new(math.sin(w * 1.9) * 0.55, math.sin(w * 1.3 + 0.7) * 0.3, math.cos(w * 1.1) * 0.35)
	end
	if not rig.srcSet or rig.src ~= strike then
		rig.srcSet = true
		rig.src = strike
		local last = rig.lastTipLocal
		if last then
			rig.fromTip = last
			rig.blendAt = clock
			rig.blendDur = if strike then 0.1 else 0.3
		end
	end
	local bt = (clock - rig.blendAt) / rig.blendDur
	if bt < 1 then
		tipLocal = rig.fromTip:Lerp(tipLocal, smooth(bt))
	end
	rig.lastTipLocal = tipLocal

	-- the tail bursts from the lower spine and climbs behind the back
	local anchor = (lower.CFrame * CFrame.new(0, 0.15, 0.25)).Position
	local skin = (lower.CFrame * CFrame.new(0, 0.15, 0.55)).Position
	local headTarget = anchor:Lerp(root.CFrame:PointToWorldSpace(tipLocal), g)

	-- 2. rest curve the body is softly pulled toward -------------------------
	local reach = (headTarget - anchor).Magnitude
	-- leaves the back almost horizontally, rears up well behind the body, then
	-- hooks forward over the right shoulder (an S, never a straight pole)
	local c1 = anchor + (back * 3.4 + up * 0.9) * g
	local c2 = anchor + (back * 3.0 + up * 8.6 + right * 1.3) * g
	-- when the head lunges far, straighten the guide toward it
	local lunge = math.clamp((reach - 9) / 8, 0, 1)
	c2 = c2:Lerp(anchor:Lerp(headTarget, 0.66) + up * 1.2 * g, lunge)
	local swayW = clock * 2.1 + rig.phase -- slow travelling sway, head to tail
	for i = 1, NODES do
		local u = (i - 1) / (NODES - 1)
		local p = bezier(anchor, c1, c2, headTarget, u)
		if i > 1 and i < NODES then
			local amp = (0.18 * (1 - sb) + 0.06 * sb) * g * math.sin(math.pi * u)
			p += right * (math.sin(swayW + u * 4.2) * amp)
		end
		targets[i] = p
	end

	-- 3. Verlet follow-the-leader chain -------------------------------------
	local pos, prev = rig.pos, rig.prev
	if not rig.live or (pos[1] - anchor).Magnitude > 30 then
		for i = 1, NODES do
			pos[i] = targets[i]
			prev[i] = targets[i]
		end
		rig.live = true
		rig.lastAnchor = anchor
	end
	-- the body carries the tail: walking or sprinting moves the whole chain with
	-- it, so inertia only comes from turning and from the strikes themselves
	local lastAnchor = rig.lastAnchor
	if lastAnchor then
		local carry = anchor - lastAnchor
		for i = 2, NODES do
			pos[i] += carry
			prev[i] += carry
		end
	end
	rig.lastAnchor = anchor
	local f60 = math.min(dt * 60, 3)
	local damp = 0.9 ^ f60
	for i = 2, NODES do
		local u = (i - 1) / (NODES - 1)
		local p = pos[i]
		local vel = (p - prev[i]) * (damp * dtRatio)
		prev[i] = p
		p += vel
		-- stiff near the root, loose through the body, the head is steered
		local k = if i == HEAD
			then 0.22 + 0.68 * sb
			else (0.32 - 0.24 * math.sqrt(u)) * (1 - 0.5 * sb) + 0.02
		pos[i] = p + (targets[i] - p) * (1 - (1 - k) ^ f60)
	end
	pos[1] = anchor
	prev[1] = anchor
	-- constant segment spacing; stretches only as far as the head must reach
	-- wind-up coils the body a little, contact releases it a touch long (a whip)
	local coilTarget = if windup then 1 elseif strike then -0.6 else 0
	rig.coil += (coilTarget - rig.coil) * ease(if windup then 10 else 7, dt)
	local spacing = math.max(SPACING * (1 - 0.1 * rig.coil), reach * 1.03 / (NODES - 1)) * (0.15 + 0.85 * g)
	for _ = 1, 4 do
		for i = 2, NODES do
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
	rig.headPos = pos[HEAD]

	-- 4. frames: tangent + parallel-transported dorsal, eased so it never flips
	for i = 1, NODES do
		local a = pos[math.max(i - 1, 1)]
		local b = pos[math.min(i + 1, NODES)]
		local t = b - a
		tangents[i] = if t.Magnitude > 1e-4 then t.Unit else up
	end
	-- seed: the outside of the arch (right x tangent is never parallel to the
	-- tangent, unlike "back", which the root tangent points along)
	local seed = right:Cross(tangents[1])
	local dorsal = if seed.Magnitude > 1e-3 then seed.Unit else back
	local dk = if rig.snapDorsal then 1 else ease(18, dt)
	rig.snapDorsal = false
	for i = 1, NODES do
		local t = tangents[i]
		if i > 1 then
			dorsal = transport(dorsal, tangents[i - 1], t)
		end
		dorsal = dorsal - t * dorsal:Dot(t)
		dorsal = if dorsal.Magnitude > 1e-4 then dorsal.Unit else rig.dorsal[i]
		local eased = rig.dorsal[i]:Lerp(dorsal, dk)
		eased = eased - t * eased:Dot(t)
		eased = if eased.Magnitude > 1e-4 then eased.Unit else dorsal
		rig.dorsal[i] = eased
		dorsal = eased -- transport the eased frame so the whole chain stays coherent
	end

	-- 5. secondary state, all eased ------------------------------------------
	rig.legHz += ((if strike then LEG_HZ_STRIKE else LEG_HZ_IDLE) - rig.legHz) * ease(4, dt)
	rig.legSwing += ((if strike then LEG_SWING_STRIKE else LEG_SWING_IDLE) - rig.legSwing) * ease(4, dt)
	rig.legPhase = (rig.legPhase + rig.legHz * dt) % 1
	rig.jaw += ((if windup then 1 else 0) - rig.jaw) * ease(if windup then 14 else 30, dt)

	-- 6. trunk segments -------------------------------------------------------
	local gw = 0.25 + 0.75 * g
	for i = 1, TRUNK do
		local n = i + 1
		local seg = rig.segs[i]
		local P, T, N = pos[n], tangents[n], rig.dorsal[n]
		local B = T:Cross(N)
		local u = (n - 1) / (NODES - 1)
		local w = widthAt(u) * gw
		local h = w * 0.46
		local long = if i % 2 == 0 then 0.86 else 1 -- alternating tergite lengths
		put(seg.core, P - N * (h * 0.1), T, N, Vector3.new(w * 0.84, h * 0.86, spacing * 1.9))
		-- tergite tilted slightly tail-up so each plate overlaps the next like armour
		local plateUp = (N + T * 0.12).Unit
		-- plates are wider than long (tergite length:width ~0.6) and stop short of
		-- the next one so a line of red membrane shows at every joint
		put(seg.plate, P + N * (h * 0.3) + T * (spacing * 0.06), T, plateUp, Vector3.new(w * 1.14, h * 0.62, spacing * 1.2 * long))
		put(seg.rim, P + N * (h * 0.36) - T * (spacing * 0.42 * long), T, plateUp, Vector3.new(w * 1.08, h * 0.3, spacing * 0.3))
		-- a thin median keel down each plate sharpens the silhouette
		put(seg.keel, P + N * (h * 0.58) + T * (spacing * 0.02), T, plateUp, Vector3.new(w * 0.13, h * 0.26, spacing * 1.0 * long))
		if seg.spiracle then
			local sideOff = if i % 4 == 1 then 1 else -1
			put(seg.spiracle, P + B * (w * 0.47 * sideOff) + N * (h * 0.05), T, N, Vector3.new(0.09, 0.09, 0.12) * gw)
		end

		-- legs: retrograde wave travels from the head toward the root
		local legScale = (0.75 + 0.25 * smooth(u / 0.35)) * gw
		for side = 0, 1 do
			local s = if side == 0 then 1 else -1
			local ph = (rig.legPhase + LEG_LAG * (NODES - n) + side * 0.5) * math.pi * 2
			-- legs rake back toward the root and fold along the body in a lunge
			local swing = math.sin(ph) * rig.legSwing - 0.25 * (1 - u) - 0.5 * sb
			local c = 0.5 + 0.5 * math.cos(ph) -- smooth lift, no kink at the bottom of the stroke
			local lift = c * c * 0.3 * rig.legSwing / LEG_SWING_IDLE
			local L = B * s
			local hip = P + L * (w * 0.42) - N * (h * 0.12)
			local d1 = (L * 0.82 + T * swing - N * (0.32 - lift * 0.6)).Unit
			local knee = hip + d1 * (0.5 * legScale)
			local d2 = (L * 0.38 + T * (swing * 0.55) - N * (0.95 - lift * 0.3)).Unit
			local ankle = knee + d2 * (0.5 * legScale)
			local d3 = (L * 0.1 + T * (swing * 0.3) - N).Unit
			local claw = ankle + d3 * (0.2 * legScale)
			bone(seg.legs[side * 3 + 1], hip, knee, 0.13 * legScale, N)
			bone(seg.legs[side * 3 + 2], knee, ankle, 0.1 * legScale, N)
			bone(seg.legs[side * 3 + 3], ankle, claw, 0.06 * legScale, N)
		end
	end

	-- 7. head: plate, forcipules, antennae ------------------------------------
	do
		local P, T, N = pos[HEAD], tangents[HEAD], rig.dorsal[HEAD]
		local B = T:Cross(N)
		local w = WIDTH * 1.04 * gw
		local h = w * 0.45
		local hp = rig.head
		put(hp[1], P + T * 0.1, T, N, Vector3.new(w * 0.85, h * 0.9, 1.0 * gw))
		put(hp[2], P + N * (h * 0.25) + T * 0.12, T, (N + T * 0.08).Unit, Vector3.new(w * 1.1, h * 0.55, 1.05 * gw))
		-- forcipules: crossed under the head at rest, opened ~50 degrees in the wind-up
		local open = smooth(rig.jaw)
		for side = 0, 1 do
			local s = if side == 0 then 1 else -1
			local L = B * s
			local base = P + T * (0.35 * gw) - N * (h * 0.35) + L * (w * 0.22)
			local outA = 0.25 + 0.85 * open
			local d1 = (T * math.cos(outA) + L * math.sin(outA) - N * 0.25).Unit
			local mid = base + d1 * (0.42 * gw)
			local inA = 1.25 - 0.7 * open -- fang curls back across the mouth
			local d2 = (T * math.cos(inA) - L * math.sin(inA) - N * 0.15).Unit
			local fang = mid + d2 * (0.45 * gw)
			bone(hp[3 + side * 2], base, mid, 0.17 * gw, N)
			bone(hp[4 + side * 2], mid, fang, 0.09 * gw, N)
		end
		-- eyes, and a red glint inside the mouth that shows when the pincers open
		for side = 0, 1 do
			local s = if side == 0 then 1 else -1
			put(hp[13 + side], P + T * (0.42 * gw) + N * (h * 0.32) + B * (s * w * 0.36), T, N, Vector3.new(0.16, 0.12, 0.16) * gw)
		end
		put(hp[15], P + T * (0.45 * gw) - N * (h * 0.2), T, N, Vector3.new(0.3, 0.12, 0.22) * gw * (0.2 + 0.8 * open))
		-- antennae: slow alternating sweep (~0.35 Hz), tips lag the base
		for side = 0, 1 do
			local s = if side == 0 then 1 else -1
			local L = B * s
			local a = P + T * (0.5 * gw) + N * (h * 0.2) + L * (w * 0.25)
			for j = 1, 3 do
				local sweep = math.sin(clock * 2.2 + rig.phase + side * math.pi - j * 0.45) * 0.45
				local d = (T * 0.9 + L * (0.35 + sweep) + N * (0.25 - 0.08 * j)).Unit
				local b = a + d * (0.55 * gw)
				bone(hp[6 + side * 3 + j], a, b, (0.085 - 0.02 * j) * gw, N)
				a = b
			end
		end
	end

	-- 8. the wound the tail tears out of
	do
		local Tn = tangents[2]
		put(rig.wound[1], skin, up, back, Vector3.new(1.15, 0.22, 1.25) * g)
		put(rig.wound[2], skin + back * 0.05 + Tn * 0.1, up, back, Vector3.new(0.85, 0.28, 0.9) * g)
	end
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
			rig.lastTipLocal = nil
			rig.blendAt = -math.huge
			rig.headPos = if lower then lower.Position else model:GetPivot().Position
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

--- World position of the head (both sides map to it: there is one head).
function Myriad.tip(model: Model, _side: Side): Vector3?
	local rig = rigs[model]
	if not rig or rig.grow <= 0 then
		return nil
	end
	return rig.headPos
end

return Myriad
