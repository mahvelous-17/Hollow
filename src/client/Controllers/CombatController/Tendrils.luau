--!strict
--[[
	Marrow tendrils renderer (client only, purely visual).

	Each character with the server attribute MarrowOut = true (or an NPC that
	strikes) grows two tendrils from the shoulder blades.

	Design ("Living Tendril v3"): a wide, flared fleshy root splits into three
	strands that braid around each other, rejoin at a narrow neck and end in a
	black crescent hook. Dark matte flesh, near-black chitin claw.

	Motion: every tendril is a verlet spring chain. Each node is pulled toward an
	animation target (a Bezier from the anchor over the shoulder to the tip that
	MarrowLash move data drives) with a stiffness that is high at the root, loose
	in the middle and firm again at the tip while striking. Inertia between
	frames gives whip lag, overshoot on recovery and trailing when the owner
	runs. On top of that:
	  * a travelling wave keeps idle tendrils writhing, and the root breathes
	  * the braid spins faster the faster the tendril moves, then settles
	  * the hook opens (uncurls) on the wind-up and snaps shut after the hit
	  * pull-out, like a new wing (the beats of Myriad's): the back swells, then one
	    tendril after the other tears through and slides out hook first, raw, thin
	    and rolled up close to the back. Three heaves push it out while it unrolls,
	    then the braid unfurls and thickens from the root, and last the hook opens
	    and hardens to black. The spring chain always holds the finished pose;
	    growSpine() only shows less of it, so growing never bounces. Putting it
	    away runs the same way back, faster.
	Frames along the curve are parallel-transported from a root frame tied to the
	torso, so the braid and hook never flip or pop.

	Rendering: the sculpted, textured kit from Blender, posed by its bones (see
	MarrowKit). Only if its templates are missing: two EditableMeshes per tendril
	(flesh, claw) rewritten each frame, or, where the experience's Mesh/Image API
	setting is off, overlapping ellipsoid parts. Notes below on vertex shading,
	roughness and the hook's tint are about those two.

	Realism pass: per-vertex shading darkens grooves and lightens muscle crests,
	a pulse travels from the back to the hook (faster while striking), a wet
	roughness map gives the flesh a glossy sheen, and a swollen mound with
	pulsing veins sits where each root bursts out of the back.

	Round 3: the hook is vertex-tinted so it grows out of red flesh at its socket
	and hardens to a black point; blood drips from the hook, falls with gravity
	and flings off on fast swings; the root bunches up (anticipation) in the
	wind-up and stretches thin as the strike releases.

	Round 4: a trembling
	shudder through the whole tendril during hit-stop, and the in-play fallback
	hook uses the same flesh-to-black gradient as the mesh hook. (The idle muscle
	twitch from this round was removed on Dec 20: idle is continuous motion only.)
]]

local CollectionService = game:GetService("CollectionService")
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Block = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("Block"))
local MarrowLash = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MarrowLash"))
local MarrowKit = require(script.Parent:WaitForChild("MarrowKit"))
local TexGen = require(script.Parent:WaitForChild("TexGen"))
local TendrilV3Preview = require(script.Parent:WaitForChild("TendrilV3Preview"))

local Tendrils = {}

-- ------------------------------------------------------------------ tuning
local NODES = 14 -- physics chain
local SAMPLES = 40 -- spine samples (frames) per frame
local BOUND = 30 -- mesh-local bounds (studs); vertices are clamped inside
-- the pull-out, in seconds; finished within MarrowLash.DRAW_TIME
local SWELL_TIME = 0.24 -- the bulge before the first tendril breaks out
local SLIDE_TIME = 0.9 -- one tendril, wound to full length
local RIPEN_FROM = 0.3 -- how far out (0..1) it is when it starts to thicken
local RIPEN_TIME = 0.84
-- an NPC attacks from cold: out before the hit frame
local STRIKE_SWELL_TIME, STRIKE_GROW_TIME = 0.04, 0.11
local RETRACT_RIPEN_TIME, RETRACT_SLIDE_TIME, RETRACT_SWELL_TIME = 0.3, 0.5, 0.18
local HURRY = 1.8 -- how much faster it goes away for the other form
local FOLD = 0.85 -- how closely a new tendril follows BUD instead of its finished curve
local COIL = math.rad(225) -- how tightly it is rolled up, back and down behind the shoulders
-- the block (F): each tendril winds one and a half times round the body and ends in
-- front. The right ones spiral down; the left ones drop first and climb back up,
-- further out, so they cross into a cage. The two of a side run parallel, one above
-- the other. Nothing touches. Heights are from the root.
type Wrap = { radius: number, turn: number, from: number, to: number }

-- The four arms. The upper pair leaves the shoulder blades, rises and carries the
-- hooks. The lower pair leaves the small of the back, arches out past the hips and
-- carries the forked claws. Vectors are outward, up, back.
type Side = "R" | "L" | "LowR" | "LowL"
type Def = {
	sign: number, -- 1 right, -1 left
	low: boolean,
	hand: "R" | "L",
	from: Vector2, -- where it leaves the back, from the middle of the torso
	tearAt: number, -- seconds into the pull-out when it breaks the skin
	bud: Vector3, -- where it first points
	coil: number, -- which way it is rolled up while it grows
	lead: Vector3, -- first control point of its curve, from the root
	arch: number, -- how high the curve rises before it comes down to the hook
	wound: number, -- size of the torn mound
	wrap: Wrap,
}
local TURN = math.rad(545)
local UP_LEAD, LOW_LEAD = Vector3.new(1.1, 1.6, 2.0), Vector3.new(2.4, -0.5, 1.7)
local UP_BUD, LOW_BUD = Vector3.new(0.5, 0.62, 0.75), Vector3.new(0.85, -0.12, 0.6)
local ARMS: { [Side]: Def } = {
	R = { sign = 1, low = false, hand = "R", from = Vector2.new(0.42, 0.42), tearAt = 0.24, bud = UP_BUD, coil = 1, lead = UP_LEAD, arch = 1.2, wound = 1,
		wrap = { radius = 1.95, turn = TURN, from = 1.3, to = -0.4 } },
	L = { sign = -1, low = false, hand = "L", from = Vector2.new(0.42, 0.42), tearAt = 0.34, bud = UP_BUD, coil = 1, lead = UP_LEAD, arch = 1.2, wound = 1,
		wrap = { radius = 2.5, turn = TURN, from = -0.4, to = 1.4 } },
	LowR = { sign = 1, low = true, hand = "R", from = Vector2.new(0.46, -0.5), tearAt = 0.42, bud = LOW_BUD, coil = -0.8, lead = LOW_LEAD, arch = 1.9, wound = 0.85,
		wrap = { radius = 1.95, turn = TURN, from = -0.3, to = -2 } },
	LowL = { sign = -1, low = true, hand = "L", from = Vector2.new(0.46, -0.5), tearAt = 0.5, bud = LOW_BUD, coil = -0.8, lead = LOW_LEAD, arch = 1.9, wound = 0.85,
		wrap = { radius = 2.5, turn = TURN, from = -2, to = -0.2 } },
}
local ORDER: { Side } = { "R", "L", "LowR", "LowL" }
-- a strike's paths are written for the upper pair; the lower arm of the same side
-- follows it a moment later on a lower, wider line, so every swing lands twice
local LOW_LAG = 0.045
local LOW_SCALE, LOW_SHIFT = Vector3.new(1.15, 0.5, 0.94), Vector3.new(0, -1.1, 0)
local LOW_FLOOR = -2.2 -- the claws rake the ground, not the soil under it

--- The lower arm's version of a point on a strike path.
local function lowPath(p: Vector3): Vector3
	local q = p * LOW_SCALE + LOW_SHIFT
	return Vector3.new(q.X, math.max(q.Y, LOW_FLOOR), q.Z)
end
local DASH_DRAG, DASH_SINK = 5.5, 3.2 -- studs back and down that a dash pulls the hooks
local WRAP_SLIM = 0.5 -- the thick root stretches thin as it winds round
local WRAP_OVERLAP = 0.7 -- shorter links on the tight bends, or their ends stick out
local WRAP_CURL = 2.9 -- the hook closes up against the shell
local HITSTOP_CRAWL = 0.12
local HITSTOP_RAMP = 0.05
local CATCH_UP = 0.6 -- after a hit-stop a strike plays this much faster until it is back on the beat

--- Playback speed of a strike around a hit-stop that ends at `untilT`.
local function hitstopScale(clock: number, untilT: number): number
	if clock < untilT then
		return HITSTOP_CRAWL
	end
	local x = (clock - untilT) / HITSTOP_RAMP
	if x >= 1 then
		return 1
	end
	x = x * x * (3 - 2 * x)
	return HITSTOP_CRAWL + (1 - HITSTOP_CRAWL) * x
end

--- Move a strike's hit-stop on by dt. The time it loses is won back afterwards, so the next
--- attack of a chain starts from a finished swing and not from the middle of this one.
local function advanceHitstop(strike: { frozenFor: number, freezeUntil: number }, clock: number, dt: number)
	local scale = hitstopScale(clock, strike.freezeUntil)
	if scale < 1 then
		strike.frozenFor += dt * (1 - scale)
	else
		strike.frozenFor = math.max(strike.frozenFor - dt * CATCH_UP, 0)
	end
end
local TAU = math.pi * 2
-- how alive the arms are while nothing happens; strikes, growth and block ignore these
local IDLE_SWAY = 0.2 -- studs the hooks drift
local IDLE_WRITHE = 0.2 -- studs the middle of an arm waves
local IDLE_PACE = 0.55 -- speed of both

-- shape (t = 0 at the shoulder blade, 1 at the hook)
local ROOT_END = 0.3 -- flared root section
local BRAID_START, BRAID_END = 0.2, 0.86
local NECK_START = 0.8
local STRANDS = 3
local BRAID_TURNS = 1.7
local CLAW_LEN = 3.1
local CLAW_CURL_IDLE = 2.35 -- radians of hook curl at rest
local CLAW_CURL_OPEN = 1.35 -- uncurled while swinging

-- topology
local ROOT_RINGS, ROOT_SIDES = 18, 22
local STRAND_RINGS, STRAND_SIDES = 22, 10
local NECK_RINGS, NECK_SIDES = 8, 14
local CLAW_RINGS, CLAW_SIDES = 14, 8

-- wound where each root bursts out of the back (flat flesh lobes + veins)
local WOUND_LOBES = 2
local WOUND_FIBRES = 5
local FIBRE_SEGS = 4

-- blood drips (pooled parts per tendril)
local DROPS = 12
local DROP_GRAVITY = 40 -- studs/s^2 (real gravity at 1 stud = 0.35 m is ~28; a bit heavier reads better)
local DROP_LIFE = 0.9
local WISP_AURA = false
local BLOOD = Color3.fromRGB(74, 6, 12)

-- palette (from the design pass in Studio)
local SINEW = Color3.fromRGB(93, 18, 24)
local SINEW_DARK = Color3.fromRGB(46, 8, 13)
-- fallback renderer flesh: raw, wet muscle that stays dark but still reads as red
local FLESH_ROOT = Color3.fromRGB(62, 9, 15)
local FLESH_MID = Color3.fromRGB(112, 17, 28)
local FLESH_TIP = Color3.fromRGB(78, 11, 19)
local FLESH_HI = Color3.fromRGB(168, 40, 52)
local WET = 0.07
local DARK_BONE = Color3.fromRGB(28, 22, 21)
local CLAW_ROOT = Color3.fromRGB(92, 18, 24) -- flesh where the hook is socketed
local CLAW_MID = Color3.fromRGB(34, 26, 25) -- dark bone
local CLAW_TIP = Color3.fromRGB(12, 10, 10) -- near-black point
-- a new tendril is raw: brighter flesh, and a hook that is still soft and red
local RAW_CLAW = Color3.fromRGB(150, 30, 36)
local RAW_FLESH = Color3.fromRGB(178, 34, 40)
local SKIN_TINT, SKIN_RAW = Color3.fromRGB(150, 118, 118), Color3.fromRGB(255, 132, 128)
local GLOW_FILL, GLOW_FILL_RAW = 0.89, 0.68 -- transparency of the red under the skin

type Tube = {
	rings: number,
	sides: number,
	vids: { number },
	cids: { number }?,
}

type Arm = {
	side: Side,
	def: Def,
	pos: { Vector3 },
	prev: { Vector3 },
	live: boolean,
	kit: MarrowKit.Kit?, -- the sculpted parts; the renderers below are the fallback
	-- mesh renderer
	flesh: EditableMesh?,
	claw: EditableMesh?,
	fleshPart: MeshPart?,
	clawPart: MeshPart?,
	rootTube: Tube?,
	strandTubes: { Tube },
	neckTube: Tube?,
	clawTube: Tube?,
	-- part renderer (fallback)
	segs: { BasePart }?,
	clawColors: { Color3 }, -- of the hook's segments once hard
	skin: SurfaceAppearance?,
	-- the pull-out
	wait: number, -- seconds until this tendril breaks out
	out: number, -- 0..1: how far it has slid out of the wound
	ripe: number, -- 0..1: how far it has thickened, from the root to the hook
	tore: boolean,
	spread: boolean,
	nextGrowDrip: number,
	rawShown: number, -- the colours last written: 1 = raw, 0 = finished
	hardShown: number,
	-- shared
	lobes: { BasePart }, -- swollen flesh mound where the root exits the back
	fibres: { BasePart }, -- dark veins spreading across the skin from the wound
	tipHost: BasePart, -- invisible, at the hook point: trail, aura, tip()
	auraHosts: { BasePart },
	trail: Trail,
	auras: { ImageLabel },
	spin: number,
	spinRate: number,
	curl: number,
	tension: number, -- 0..1, bunches the root in the wind-up
	drops: { BasePart },
	dropVel: { Vector3 },
	dropLife: { number },
	nextDrip: number,
	wasFast: boolean,
	tipVel: Vector3,
	sweep: Vector3, -- how far a dash drags the hook behind the body, studs
	lastTip: Vector3?,
	lastNormal: Vector3?,
	-- hand-off blend: when a strike starts, changes or ends, the tip target eases
	-- from where it was instead of snapping to the new path's first point
	src: Strike?,
	srcSet: boolean,
	fromTip: Vector3,
	blendAt: number,
	blendDur: number,
	lastTipLocal: Vector3?,
}

type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number, freezeDur: number }

type Rig = {
	model: Model,
	folder: Model,
	arms: { Arm }, -- in the order of ORDER
	grow: number, -- 0..1: the swelling in the back; above 0 while any of it is out
	isPlayer: boolean,
	glow: Highlight,
	retracting: boolean,
	hurry: boolean, -- put away for the other form
	wantOut: boolean,
	predictedUntil: number,
	strike: Strike?,
	strikeBlend: number,
	blocking: boolean,
	wrap: number, -- 0..1: how far the block has closed
	shudderAt: number,
	recoverUntil: number, -- after a hit: heavy damping so the tendrils settle once, no rebound
	auraUntil: number,
	phase: number,
	textured: boolean,
}

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
--- Stages of the pull-out: "swell", "tear", "spread", "drip", "retract" (as Myriad's).
type GrowCallback = (model: Model, event: string, index: number, pos: Vector3, dir: Vector3, quick: boolean) -> ()
local onGrow: GrowCallback? = nil
local meshOk = true -- flips false once if EditableMesh fails, then parts are used

-- ------------------------------------------------------------------ helpers
-- after each M1 the tendrils hold, then ease back to rest once (no rebound)
local RECOVER_TIME = 0.4
local RECOVER_DAMP = 0.5
local RECOVER_HOLD = 0.06

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--- A swelling that travels from the back toward the hook. 1 = no swelling.
--- At rest it is a broad, gentle swell (no single segment pops); it tightens
--- into the sharp surge only while striking.
local function pulseAt(t: number, clock: number, phase: number, sb: number): number
	local head = ((clock * (0.35 + 1.5 * sb) + phase * 0.1) % 1.5) - 0.25
	local d = (t - head) / (0.26 - 0.185 * sb)
	return 1 + (0.035 + 0.075 * sb) * math.exp(-d * d)
end

-- Sphere meshes are sized through SpecialMesh.Scale on a 1-stud part: a Scale
-- write only touches rendering, so every frame can update it exactly (no stepped
-- sizes) without the physics cost of writing Part.Size on hundreds of parts.
local meshOf: { [BasePart]: SpecialMesh } = setmetatable({}, { __mode = "k" }) :: any

local function sphereMesh(p: BasePart): SpecialMesh
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Scale = p.Size
	p.Size = Vector3.one
	m.Parent = p
	meshOf[p] = m
	return m
end

local function setSize(p: BasePart, size: Vector3)
	local m = meshOf[p]
	if m then
		if (m.Scale - size).Magnitude > 1e-3 then
			m.Scale = size
		end
	elseif (p.Size - size).Magnitude > 0.02 then
		p.Size = size
	end
end

local function part(name: string, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Size = Vector3.new(0.4, 0.4, 0.4)
	return p
end

local function host(name: string, folder: Model): Part
	local p = part(name, SINEW, Enum.Material.SmoothPlastic)
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Parent = folder
	return p
end

local function clampBox(v: Vector3): Vector3
	local b = BOUND - 0.5
	return Vector3.new(math.clamp(v.X, -b, b), math.clamp(v.Y, -b, b), math.clamp(v.Z, -b, b))
end

-- ------------------------------------------------------------------ mesh building
--- Adds an open tube (rings x sides) to `em`. Positions are written each frame.
local function addTube(em: EditableMesh, rings: number, sides: number, vRepeat: number, v0: number, shaded: boolean?): Tube
	local vids = table.create(rings * sides)
	local nids = table.create(rings * sides)
	local cids: { number }? = if shaded then table.create(rings * sides) else nil
	for i = 1, rings * sides do
		vids[i] = em:AddVertex(Vector3.zero)
		nids[i] = em:AddNormal() -- auto-computed, smooth
		if cids then
			cids[i] = em:AddColor(Color3.new(1, 1, 1), 1)
		end
	end
	local uvs = table.create(rings * (sides + 1))
	for r = 1, rings do
		for j = 1, sides + 1 do
			uvs[(r - 1) * (sides + 1) + j] = em:AddUV(Vector2.new((j - 1) / sides, v0 + (r - 1) / (rings - 1) * vRepeat))
		end
	end
	local function vi(r: number, j: number): number
		return (r - 1) * sides + ((j - 1) % sides) + 1
	end
	local function ui(r: number, j: number): number
		return uvs[(r - 1) * (sides + 1) + j]
	end
	for r = 1, rings - 1 do
		for j = 1, sides do
			local a, b, c, d = vi(r, j), vi(r, j + 1), vi(r + 1, j + 1), vi(r + 1, j)
			local f1 = em:AddTriangle(vids[a], vids[c], vids[b])
			em:SetFaceUVs(f1, { ui(r, j), ui(r + 1, j + 1), ui(r, j + 1) })
			em:SetFaceNormals(f1, { nids[a], nids[c], nids[b] })
			if cids then
				em:SetFaceColors(f1, { cids[a], cids[c], cids[b] })
			end
			local f2 = em:AddTriangle(vids[a], vids[d], vids[c])
			em:SetFaceUVs(f2, { ui(r, j), ui(r + 1, j), ui(r + 1, j + 1) })
			em:SetFaceNormals(f2, { nids[a], nids[d], nids[c] })
			if cids then
				em:SetFaceColors(f2, { cids[a], cids[d], cids[c] })
			end
		end
	end
	return { rings = rings, sides = sides, vids = vids, cids = cids }
end

--- Two specks at opposite corners pin the bounds so the part never rescales.
local function pinBounds(em: EditableMesh)
	for _, s in { -1, 1 } do
		local o = Vector3.one * (BOUND * s)
		local v1 = em:AddVertex(o)
		local v2 = em:AddVertex(o + Vector3.new(0.01, 0, 0))
		local v3 = em:AddVertex(o + Vector3.new(0, 0.01, 0))
		em:AddTriangle(v1, v2, v3)
	end
end

local function meshPart(em: EditableMesh, name: string, color: Color3, material: Enum.Material, folder: Model): MeshPart
	local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
	})
	mp.Name = name
	mp.Anchored = true
	mp.CanCollide = false
	mp.CanQuery = false
	mp.CanTouch = false
	mp.CastShadow = true
	mp.Massless = true
	mp.Material = material
	mp.Color = color
	mp.Size = mp.MeshSize
	mp.Parent = folder
	return mp
end

local function buildMeshes(arm: Arm, folder: Model): boolean
	if not meshOk then
		return false
	end
	local ok, err = pcall(function()
		local flesh = AssetService:CreateEditableMesh({})
		arm.rootTube = addTube(flesh, ROOT_RINGS, ROOT_SIDES, 1.2, 0, true)
		arm.strandTubes = {}
		for k = 1, STRANDS do
			arm.strandTubes[k] = addTube(flesh, STRAND_RINGS, STRAND_SIDES, 2.4, k * 0.31, true)
		end
		arm.neckTube = addTube(flesh, NECK_RINGS, NECK_SIDES, 0.6, 0.2, true)
		pinBounds(flesh)

		local claw = AssetService:CreateEditableMesh({})
		arm.clawTube = addTube(claw, CLAW_RINGS, CLAW_SIDES, 1, 0, true)
		pinBounds(claw)

		arm.fleshPart = meshPart(flesh, "Tendril" .. arm.side, SINEW, Enum.Material.Sandstone, folder)
		-- white part: the per-vertex tint carries the flesh-to-black gradient
		local cp = meshPart(claw, "Hook" .. arm.side, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, folder)
		cp.Reflectance = 0.06
		arm.clawPart = cp
		arm.flesh = flesh
		arm.claw = claw
	end)
	if not ok then
		warn("[Hollow] EditableMesh tendrils unavailable, using parts:", err)
		meshOk = false
		for _, mp in { arm.fleshPart, arm.clawPart } do
			mp:Destroy()
		end
		arm.fleshPart, arm.clawPart = nil, nil
		arm.flesh, arm.claw = nil, nil
	end
	return ok
end

local function fleshOf(folder: Model): Instance
	return folder:FindFirstChild("Flesh") or folder
end

-- fallback: overlapping smooth ellipsoids laid along the same geometry
-- one strand segment per braid ring: shorter pieces follow the twist instead of
-- poking out of the curve as leaf-shaped spikes
local SEG_ROOT, SEG_STRAND, SEG_NECK, SEG_CLAW = 12, STRAND_RINGS - 1, 4, 12
local function buildSegments(arm: Arm, folder: Model)
	local segs = {}
	local n = SEG_ROOT + STRANDS * SEG_STRAND + SEG_NECK + SEG_CLAW
	local rootEnd = SEG_ROOT
	local strandEnd = SEG_ROOT + STRANDS * SEG_STRAND
	for i = 1, n do
		local isClaw = i > n - SEG_CLAW
		local color
		if i <= rootEnd then
			-- root: deep, blood-dark where it leaves the body, warming as it lifts
			color = FLESH_ROOT:Lerp(FLESH_MID, smooth(i / rootEnd))
		elseif i <= strandEnd then
			-- braided cords: each strand slightly different, darker towards the tip
			local k = i - rootEnd - 1
			local strand = k // SEG_STRAND
			local u = (k % SEG_STRAND) / (SEG_STRAND - 1)
			color = FLESH_MID:Lerp(FLESH_TIP, u * 0.8)
			color = color:Lerp(Color3.new(0, 0, 0), 0.13 * strand)
		else
			color = FLESH_TIP:Lerp(FLESH_ROOT, 0.35)
		end
		-- muscle striation: alternate segments a touch lighter / darker
		if not isClaw then
			color = color:Lerp(if i % 2 == 0 then FLESH_HI else Color3.new(0, 0, 0), 0.025)
		end
		if isClaw then
			-- same flesh-socket to black-point gradient as the mesh hook
			local q = (i - (n - SEG_CLAW) - 1) / (SEG_CLAW - 1)
			color = if q < 0.22
				then CLAW_ROOT:Lerp(CLAW_MID, smooth(q / 0.22))
				else CLAW_MID:Lerp(CLAW_TIP, (q - 0.22) / 0.78)
		end
		local p = part("Seg" .. i, color, Enum.Material.SmoothPlastic)
		-- wet sheen on the flesh; the hook stays matte bone so it doesn't mirror the sky
		p.Reflectance = if isClaw then 0.015 else WET
		sphereMesh(p)
		p.CastShadow = true
		p.Parent = if isClaw then folder else fleshOf(folder)
		segs[i] = p
	end
	for i = 1, SEG_CLAW do
		arm.clawColors[i] = segs[n - SEG_CLAW + i].Color
	end
	arm.hardShown = 1
	arm.segs = segs
end

--- Muscle texture + fibre normal map on the flesh once TexGen has them.
local function applySkin(rig: Rig)
	local colour = TexGen.get("muscle")
	if not colour then
		return
	end
	local normal = TexGen.get("muscleN")
	for _, arm in rig.arms do
		local mp = arm.fleshPart
		if mp then
			local ok = pcall(function()
				local sa = Instance.new("SurfaceAppearance")
				sa.ColorMapContent = colour
				if normal then
					sa.NormalMapContent = normal
				end
				local rough = TexGen.get("muscleR")
				if rough then
					pcall(function()
						(sa :: any).RoughnessMapContent = rough
					end)
				end
				pcall(function()
					(sa :: any).Color = SKIN_TINT -- toward the near-black of the design
				end)
				sa.Parent = mp
				arm.skin = sa
				arm.rawShown = 0
			end)
			if not ok then
				pcall(function()
					mp.TextureContent = colour
				end)
			end
		end
	end
	rig.textured = true
end

local function buildAuras(arm: Arm)
	for i, h in arm.auraHosts do
		local bb = Instance.new("BillboardGui")
		bb.Name = "Wisp"
		bb.Size = UDim2.fromScale(if i == 1 then 1.7 else 1.15, if i == 1 then 1.7 else 1.15)
		bb.LightInfluence = 0.75
		bb.Brightness = 0.6
		bb.MaxDistance = 160
		bb.Adornee = h
		bb.Enabled = false
		bb.Parent = h
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(1, 1)
		img.ImageColor3 = Color3.fromRGB(96, 34, 40)
		img.ImageTransparency = 0.45
		img.Parent = bb
		table.insert(arm.auras, img)
	end
end

local function buildArm(side: Side, folder: Model): Arm
	local tipHost = host("Tip" .. side, folder)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0, 0.45)
	a0.Parent = tipHost
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0, -0.45)
	a1.Parent = tipHost
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.11
	trail.MinLength = 0.05
	trail.FaceCamera = false
	trail.LightEmission = 0.05
	trail.LightInfluence = 0.8
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(116, 30, 39)),
		ColorSequenceKeypoint.new(0.25, SINEW),
		ColorSequenceKeypoint.new(1, SINEW_DARK),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.5, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0.3)
	trail.Enabled = false
	trail.Parent = tipHost

	local kit = MarrowKit.build(side, fleshOf(folder))
	local lobes: { BasePart }, fibres: { BasePart } = {}, {}
	if kit then
		lobes[1] = kit.wound
	end
	for i = 1, if kit then 0 else WOUND_LOBES do
		local p = part("Lobe" .. side .. i, FLESH_ROOT:Lerp(FLESH_MID, 0.25 * ((i - 1) % 3)), Enum.Material.SmoothPlastic)
		p.Reflectance = WET
		sphereMesh(p)
		p.CastShadow = true
		p.Parent = fleshOf(folder)
		lobes[i] = p
	end
	for i = 1, if kit then 0 else WOUND_FIBRES * FIBRE_SEGS do
		local p = part("Fibre" .. side .. i, Color3.fromRGB(44, 6, 12), Enum.Material.SmoothPlastic)
		p.Reflectance = WET * 0.6
		sphereMesh(p)
		p.Parent = fleshOf(folder)
		fibres[i] = p
	end

	local drops = {}
	for i = 1, DROPS do
		local p = part("Drop" .. side .. i, BLOOD, Enum.Material.SmoothPlastic)
		p.Reflectance = 0.12
		p.Transparency = 1
		sphereMesh(p)
		p.Parent = folder
		drops[i] = p
	end

	local arm: Arm = {
		side = side,
		def = ARMS[side],
		pos = table.create(NODES, Vector3.zero),
		prev = table.create(NODES, Vector3.zero),
		live = false,
		kit = kit,
		flesh = nil,
		claw = nil,
		fleshPart = nil,
		clawPart = nil,
		rootTube = nil,
		strandTubes = {},
		neckTube = nil,
		clawTube = nil,
		segs = nil,
		clawColors = {},
		skin = nil,
		wait = 0,
		out = 0,
		ripe = 0,
		tore = false,
		spread = false,
		nextGrowDrip = 0,
		rawShown = 0,
		hardShown = 1,
		lobes = lobes,
		fibres = fibres,
		tipHost = tipHost,
		auraHosts = { tipHost, host("Aura1" .. side, folder), host("Aura2" .. side, folder) },
		trail = trail,
		auras = {},
		spin = math.random() * TAU,
		spinRate = 0.45,
		curl = CLAW_CURL_IDLE,
		tipVel = Vector3.zero,
		sweep = Vector3.zero,
		tension = 0,
		drops = drops,
		dropVel = table.create(DROPS, Vector3.zero),
		dropLife = table.create(DROPS, 0),
		nextDrip = os.clock() + math.random() * 1.5,
		wasFast = false,
		src = nil,
		srcSet = false,
		fromTip = Vector3.zero,
		blendAt = -math.huge,
		blendDur = 1,
		lastTipLocal = nil,
	}
	buildAuras(arm)
	return arm
end

local function getRig(model: Model): Rig
	local existing = rigs[model]
	if existing then
		return existing
	end
	local folder = Instance.new("Model")
	folder.Name = "Marrow_" .. model.Name
	-- living flesh sits in its own group so the subsurface tint skips the bone hooks
	local fleshGroup = Instance.new("Model")
	fleshGroup.Name = "Flesh"
	fleshGroup.Parent = folder
	local arms: { Arm } = {}
	for i, side in ORDER do
		if i <= MarrowKit.ARMS then
			arms[i] = buildArm(side, folder)
		end
	end
	-- blood under the skin: a faint unlit crimson fill so the dark flesh keeps its
	-- red at night and in shadow (Occluded, so it never shows through walls)
	local glow = Instance.new("Highlight")
	glow.Name = "Subsurface"
	glow.FillColor = Color3.fromRGB(150, 10, 26)
	glow.FillTransparency = GLOW_FILL
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Adornee = fleshGroup
	glow.Enabled = arms[1].kit == nil -- the kit's own glow map does this without flattening the texture
	glow.Parent = folder
	-- a low red bounce from the wound onto the back and the ground; night-only
	-- through HollowDayNight like every other self-lit light in the city
	for _, arm in arms do
		if arm.def.low then
			continue -- one light on each side is enough for both arms
		end
		local light = Instance.new("PointLight")
		light.Name = "WoundLight"
		light.Color = Color3.fromRGB(255, 40, 56)
		light.Range = 5.5
		light.Brightness = 0.35
		light.Shadows = false
		light.Parent = arm.lobes[1]
		CollectionService:AddTag(light, "HollowNightLight")
	end
	local rig: Rig = {
		model = model,
		folder = folder,
		arms = arms,
		grow = 0,
		isPlayer = Players:GetPlayerFromCharacter(model) ~= nil,
		glow = glow,
		retracting = false,
		hurry = false,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		strikeBlend = 0,
		blocking = false,
		wrap = 0,
		shudderAt = -math.huge,
		recoverUntil = 0,
		auraUntil = 0,
		phase = math.random() * 10,
		textured = false,
	}
	rigs[model] = rig
	task.spawn(function()
		for _, arm in arms do
			if not arm.kit and not buildMeshes(arm, folder) then
				buildSegments(arm, folder)
			end
		end
	end)
	model.Destroying:Once(function()
		folder:Destroy()
		rigs[model] = nil
	end)
	return rig
end

-- ------------------------------------------------------------------ math
local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

--- Velocity (studs/s) through waypoint i. Time-weighted so a 0.04 s whip next to
--- a 0.12 s wind-up doesn't make the speed jump at the waypoint, and capped at
--- the slower neighbouring chord so the curve never overshoots. Ends are at rest.
local function pathVel(path: { MarrowLash.Waypoint }, i: number): Vector3
	local a, b = path[i - 1], path[i + 1]
	if not a or not b then
		return Vector3.zero
	end
	local w = path[i]
	local v = (b.pos - a.pos) / math.max(b.t - a.t, 1e-4)
	local s1 = (w.pos - a.pos).Magnitude / math.max(w.t - a.t, 1e-4)
	local s2 = (b.pos - w.pos).Magnitude / math.max(b.t - w.t, 1e-4)
	local cap = math.min(s1, s2)
	local m = v.Magnitude
	if m > cap and m > 1e-4 then
		v *= cap / m
	end
	return v
end

--- Time-parameterised cubic Hermite through the waypoints: position and speed
--- are both continuous, so the strike flows instead of kinking at every key.
local function samplePath(path: { MarrowLash.Waypoint }, t: number): Vector3
	local n = #path
	if t <= path[1].t then
		return path[1].pos
	end
	if t >= path[n].t then
		return path[n].pos
	end
	for i = 1, n - 1 do
		local a, b = path[i], path[i + 1]
		if t <= b.t then
			local h = math.max(b.t - a.t, 1e-4)
			local u = (t - a.t) / h
			local u2, u3 = u * u, u * u * u
			local m0, m1 = pathVel(path, i) * h, pathVel(path, i + 1) * h
			return a.pos * (2 * u3 - 3 * u2 + 1) + m0 * (u3 - 2 * u2 + u) + b.pos * (-2 * u3 + 3 * u2) + m1 * (u3 - u2)
		end
	end
	return path[n].pos
end

local function bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local u = 1 - t
	return u * u * u * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t * p3
end

local function restTip(side: Side, phase: number, t: number): Vector3
	local def = ARMS[side]
	if def.low then
		phase += 2.4 -- the pairs do not sway together
	end
	t *= IDLE_PACE
	local sway = Vector3.new(math.sin(t * 1.3 + phase), math.sin(t * 1.9 + phase * 2) * 0.9, math.cos(t * 1.1 + phase) * 0.9) * IDLE_SWAY
	local rt = if def.low then MarrowLash.REST_TIP_LOW else MarrowLash.REST_TIP
	return Vector3.new(rt.X * def.sign, rt.Y, rt.Z) + sway
end

-- ------------------------------------------------------------------ per-frame state
local bulkParts: { BasePart } = {}
local dtRatio = 1
local bulkCFrames: { CFrame } = {}
local targets: { Vector3 } = table.create(NODES, Vector3.zero)
local rest: { number } = table.create(NODES, 0)
-- spine samples: position, tangent, normal, binormal
local SP: { Vector3 } = table.create(SAMPLES, Vector3.zero)
local ST: { Vector3 } = table.create(SAMPLES, Vector3.zero)
local SN: { Vector3 } = table.create(SAMPLES, Vector3.zero)
local SB: { Vector3 } = table.create(SAMPLES, Vector3.zero)

--- Spine frame at t (0..1), interpolated between samples.
local function frameAt(t: number): (Vector3, Vector3, Vector3, Vector3)
	local f = math.clamp(t, 0, 1) * (SAMPLES - 1)
	local i = math.min(math.floor(f), SAMPLES - 2) + 1
	local a = f - (i - 1)
	local p = SP[i]:Lerp(SP[i + 1], a)
	local tan = ST[i]:Lerp(ST[i + 1], a).Unit
	local n = SN[i]:Lerp(SN[i + 1], a)
	n = (n - tan * n:Dot(tan)).Unit
	return p, tan, n, tan:Cross(n)
end

-- vertex tints (multiplied with the part colour, which is white for the hook)
local FLESH_TINT = Color3.new(1, 0.93, 0.93)

-- per-ring geometry passed to writers (reused buffers)
-- lump/lumpPh: slow asymmetric muscle bellies; fib: fine fibre grooves
type Ring = { c: Vector3, n: Vector3, b: Vector3, rx: number, ry: number, twist: number, lump: number, lumpPh: number, fib: number, tone: number, tint: Color3 }
local ringBuf: { Ring } = {}
for i = 1, 32 do
	ringBuf[i] = { c = Vector3.zero, n = Vector3.zero, b = Vector3.zero, rx = 0, ry = 0, twist = 0, lump = 0, lumpPh = 0, fib = 0, tone = 1, tint = FLESH_TINT }
end

local function writeTube(em: EditableMesh, tube: Tube, origin: Vector3, ripple: number)
	local sides = tube.sides
	local vids = tube.vids
	local cids = tube.cids
	for r = 1, tube.rings do
		local ring = ringBuf[r]
		local base = (r - 1) * sides
		for j = 1, sides do
			local ang = (j - 1) / sides * TAU
			local ca, sa = math.cos(ang), math.sin(ang)
			local k = 1
				+ ripple * math.cos(3 * ang + ring.twist)
				+ ring.lump * math.cos(2 * ang + ring.lumpPh)
				+ ring.fib * math.cos(11 * ang + ring.twist * 1.7)
			local off = ring.n * (ca * ring.rx * k) + ring.b * (sa * ring.ry * k)
			em:SetPosition(vids[base + j], clampBox(ring.c + off - origin))
			if cids then
				-- fake cavity shading: grooves go dark, swollen crests stay lit
				local sh = math.clamp(0.8 + (k - 1) * 2.4, 0.4, 1) * ring.tone
				local tint = ring.tint
				em:SetColor(cids[base + j], Color3.new(tint.R * sh, tint.G * sh, tint.B * sh))
			end
		end
	end
end

local wrapped = 0 -- how far the block of the tendril being drawn has closed
local overlap = 1

--- Fallback flesh: overlapping stretched ellipsoids read as one smooth, rounded
--- cord (no flat cylinder caps or hard edges). thX/thY: width across / along `up`.
local function segment(p: BasePart, a: Vector3, b: Vector3, thX: number, thY: number?, up: Vector3?, stretch: number?)
	local len = (b - a).Magnitude
	if len < 1e-3 then
		-- still inside the wound
		setSize(p, Vector3.one * 0.01)
		table.insert(bulkParts, p)
		table.insert(bulkCFrames, CFrame.new(a))
		return
	end
	local ty = thY or thX
	-- 2.75x overlap keeps the waist between neighbours at ~94% of the radius,
	-- so the cord reads as one smooth muscle instead of a string of beads
	local size = Vector3.new(thX, ty, len * (stretch or 2.75) * overlap + math.max(thX, ty) * 0.3)
	setSize(p, size)
	table.insert(bulkParts, p)
	local mid = (a + b) * 0.5
	local ok, cf = pcall(CFrame.lookAt, mid, b, up or Vector3.yAxis)
	table.insert(bulkCFrames, if ok then cf else CFrame.new(mid))
end

--- Starts a pooled blood droplet; silently skipped when all are in flight.
local function spawnDrop(arm: Arm, at: Vector3, vel: Vector3)
	for i = 1, DROPS do
		if arm.dropLife[i] <= 0 then
			arm.dropLife[i] = DROP_LIFE * (0.8 + 0.4 * math.random())
			arm.dropVel[i] = vel
			arm.drops[i].Position = at
			arm.drops[i].Transparency = 0
			return
		end
	end
end

-- ------------------------------------------------------------------ growing
--- How far out a tendril is at time x (0..1) of its slide: three heaves, each
--- slowing almost to a stop but never slipping back.
local function heave(x: number): number
	local w = 3 * TAU
	return x - 0.85 * math.sin(w * x) / w
end

--- Unit direction part-way from a to b along the arc. Nearly opposite directions
--- turn about `axis`, so the path never flips.
local function turnTo(a: Vector3, b: Vector3, x: number, axis: Vector3): Vector3
	local ang = math.acos(math.clamp(a:Dot(b), -1, 1))
	if x <= 0 or ang < 1e-3 then
		return a
	end
	local c = a:Cross(b)
	return CFrame.fromAxisAngle(if c.Magnitude > 0.05 then c.Unit else axis, ang * x) * a
end

-- the tendril being drawn, while it is still growing (set by growSpine)
local young = false
local hiddenT, totalLen = 0, 0 -- the part of it (0..1) still inside, and its full length
local youngOut, youngRipe, heaveT = 1, 1, 2

--- Thickness of the flesh at t, against the finished tendril.
local function girthAt(t: number): number
	if not young then
		return 1 - WRAP_SLIM * wrapped * (1 - smooth((t - 0.12) / 0.3))
	end
	-- it swells as it leaves the wound, then thickens from the root to the hook
	local free = math.max(smooth(((t - hiddenT) * totalLen + 0.15) / 0.9), smooth((youngOut - 0.85) / 0.15))
	local ripe = smooth(youngRipe * 1.8 - t * 0.8)
	-- each heave pumps a swelling along the raw flesh
	local d = (t - heaveT) / 0.09
	return free * (0.42 + 0.58 * ripe) * (1 + 0.6 * (1 - youngRipe) * math.exp(-d * d))
end

--- How far the braid has unfurled at t.
local function unfurlAt(t: number): number
	return if young then smooth(youngRipe * 1.8 - t * 0.8) else 1
end

local spineDir: { Vector3 } = table.create(SAMPLES, Vector3.zero)
local spineAt: { number } = table.create(SAMPLES, 0)

--- Turn the finished spine (SP) into a half-grown one. The tendril slides out along
--- its own curve, hook first, so nothing is squashed; samples still inside wait at
--- the wound. What is out is folded toward `bud` and rolled up like a new fern.
local function growSpine(arm: Arm, bud: Vector3, axis: Vector3, still: number, clock: number, phase: number)
	young = arm.out < 1 or arm.ripe < 1
	if not young then
		return
	end
	youngOut, youngRipe = arm.out, arm.ripe
	local total = 0
	spineAt[1] = 0
	for k = 1, SAMPLES - 1 do
		local d = SP[k + 1] - SP[k]
		local len = d.Magnitude
		spineDir[k] = if len > 1e-4 then d / len elseif k > 1 then spineDir[k - 1] else bud
		total += len
		spineAt[k + 1] = total
	end
	total = math.max(total, 0.01)
	local len = total * heave(arm.out)
	local hidden = total - len
	totalLen, hiddenT = total, hidden / total
	heaveT = if arm.out < 1 then hiddenT + (1 - hiddenT) * ((arm.out * 3) % 1 * 1.5 - 0.25) else 2
	if arm.out >= 1 then
		return
	end
	local fold = (1 - smooth(arm.out / 0.95)) * (1 - still)
	local short = math.min(len / (total * 0.45), 1) -- a bud is too short to roll up
	local at, before, seg = SP[1], 0, 1
	for k = 2, SAMPLES do
		local s = math.max(spineAt[k] - hidden, 0)
		if s > before then
			-- the direction the finished tendril has at this distance from the wound
			local mid = (s + before) * 0.5
			while seg < SAMPLES - 1 and spineAt[seg + 1] < mid do
				seg += 1
			end
			local x = (mid - spineAt[seg]) / math.max(spineAt[seg + 1] - spineAt[seg], 1e-4) - 0.5
			local other = spineDir[math.clamp(if x > 0 then seg + 1 else seg - 1, 1, SAMPLES - 1)]
			local dir = spineDir[seg]:Lerp(other, math.min(math.abs(x), 1)).Unit
			if fold > 0 then
				dir = turnTo(dir, bud, fold * FOLD, axis)
				-- tightest at the hook, and shaking with effort
				local v = s / math.max(len, 1e-3)
				local roll = arm.def.coil * COIL * fold * short * v * v + math.noise(clock * 7, k * 0.12, phase) * 0.14 * fold
				dir = CFrame.fromAxisAngle(axis, roll) * dir
			end
			at += dir * (s - before)
			before = s
		end
		SP[k] = at
	end
end

--- Move the pull-out (or the way back in) on by dt.
local function advanceGrowth(rig: Rig, want: boolean, torso: BasePart, dt: number)
	local back = -torso.CFrame.LookVector
	local strike = rig.strike ~= nil
	-- NPCs only pull it out to attack: no build-up
	local quick = strike or not rig.isPlayer
	local function tell(event: string, index: number, at: Vector3)
		if onGrow then
			onGrow(rig.model, event, index, at, back, quick)
		end
	end
	local home = (torso.CFrame * CFrame.new(0, 0.35, 0.5)).Position
	if not want then
		if not rig.retracting then
			rig.retracting = true
			tell("retract", 0, home)
		end
		local pace = if rig.hurry then HURRY else 1
		local inside = true
		for _, arm in rig.arms do
			arm.ripe = math.max(0, arm.ripe - pace * dt / RETRACT_RIPEN_TIME)
			if arm.ripe < 0.6 then
				arm.out = math.max(0, arm.out - pace * dt / RETRACT_SLIDE_TIME)
			end
			inside = inside and arm.out <= 0
		end
		if inside then
			rig.grow = math.max(0, rig.grow - pace * dt / RETRACT_SWELL_TIME)
		end
		return
	end

	rig.retracting = false
	rig.hurry = false
	if rig.grow <= 0 then
		for _, arm in rig.arms do
			arm.wait = arm.def.tearAt
			arm.out, arm.ripe = 0, 0
			arm.tore, arm.spread = false, false
		end
		tell("swell", 0, home)
	end
	rig.grow = math.min(1, rig.grow + dt / (if strike then STRIKE_SWELL_TIME else SWELL_TIME))
	for index, arm in rig.arms do
		arm.wait = if strike then 0 else arm.wait - dt
		if arm.wait > 0 then
			continue
		end
		arm.out = math.min(1, arm.out + dt / (if strike then STRIKE_GROW_TIME else SLIDE_TIME))
		if not arm.tore then
			arm.tore = true
			tell("tear", index, (torso.CFrame * CFrame.new(arm.def.from.X * arm.def.sign, arm.def.from.Y, 0.5)).Position)
		end
		if strike or arm.out > RIPEN_FROM then
			arm.ripe = math.min(1, arm.ripe + dt / (if strike then STRIKE_GROW_TIME else RIPEN_TIME))
			if not arm.spread then
				arm.spread = true
				tell("spread", index, arm.tipHost.Position)
			end
		end
	end
end

--- Block: bend the target curve round the body. It turns about the body's axis, so
--- on the way in and out the tendril swings round the body and never through it.
local function wrapTargets(arm: Arm, root: BasePart, clock: number, x: number, shudderAt: number)
	local def = arm.def.wrap
	local s = arm.def.sign
	local cf = root.CFrame
	local squeeze = Block.squeeze(clock, shudderAt)
	local p1Y = cf:PointToObjectSpace(targets[1]).Y
	for i = 2, NODES do
		local t = (i - 1) / (NODES - 1)
		t = t * (1.5 - 0.5 * t) -- the few links near the hook get less of the way round
		local p = cf:PointToObjectSpace(targets[i])
		-- 0 is straight behind, growing toward the front on the tendril's own side
		local a = math.atan2(p.X * s, p.Z)
		if a < -math.pi / 2 then
			a += TAU
		end
		local r = math.sqrt(p.X * p.X + p.Z * p.Z)
		local wrapR = def.radius * squeeze * (0.5 + 0.5 * smooth(t / 0.2)) * (1 - 0.1 * smooth((t - 0.75) / 0.25))
		a += (0.2 + (def.turn - 0.2) * t - a) * x
		r += (wrapR - r) * x
		local level = def.from + (def.to - def.from) * t
		level = p1Y + (level - p1Y) * smooth(t / 0.14) -- eased out of the wound
		local y = p.Y + (level - p.Y) * x
		targets[i] = cf * Vector3.new(math.sin(a) * r * s, y, math.cos(a) * r)
		rest[i] = (targets[i] - targets[i - 1]).Magnitude
	end
end

--- Block: the hook turns toward the body, `x` of the way.
local function tuckedHook(tipP: Vector3, tipT: Vector3, hn: Vector3, body: Vector3, x: number): Vector3
	local inward = body - tipP
	inward -= tipT * inward:Dot(tipT)
	if inward.Magnitude > 1e-3 then
		hn = turnTo(hn, inward.Unit, x, tipT)
		hn = (hn - tipT * hn:Dot(tipT)).Unit
	end
	return hn
end

type Plain = {
	skin: Vector3, up: Vector3, back: Vector3, right: Vector3, skinR: Vector3, side: number,
	anchor: Vector3, breathe: number, bunch: number, thorn: number, gClaw: number, hard: number,
}

--- Fallback renderers (EditableMesh or plain parts). Returns the hook's point and
--- the way it curls.
local function drawPlain(rig: Rig, arm: Arm, root: BasePart, clock: number, sb: number, o: Plain): (Vector3, Vector3)
	local skin, up, back, right, anchor = o.skin, o.up, o.back, o.right, o.anchor
	local breathe, bunch, thorn, gClaw, hard = o.breathe, o.bunch, o.thorn, o.gClaw, o.hard
	local flesh, claw = arm.flesh, arm.claw
	local segs = arm.segs
	local segI = 0
	local function nextSeg(): BasePart?
		segI += 1
		return if segs then segs[segI] else nil
	end

	-- root: wide, flattened, flared membrane
	do
		local rings = ROOT_RINGS
		for r = 1, rings do
			local t = (r - 1) / (rings - 1) * ROOT_END
			local c, _, n, b = frameAt(t)
			local q = t / ROOT_END
			-- organic profile: leaves the skin narrow, swells into a muscle belly,
			-- then necks down where the braid splits off
			local taper = 0.45 - 0.07 * q
			local belly = 0.2 * math.sin(math.pi * q ^ 0.8)
			local pul = pulseAt(t, clock, rig.phase, sb)
			local rad = (taper + belly) * girthAt(t) * breathe * pul * (1 + (bunch - 1) * (1 - q * 0.5))
			local flat = 1.28 - 0.3 * q
			local ring = ringBuf[r]
			ring.c, ring.n, ring.b = c, n, b
			ring.rx, ring.ry = rad * (1 / flat), rad * flat
			ring.twist = q * 2.2 + clock * 0.25
			ring.lump = 0.1 * math.sin(q * 5.5 + clock * 0.9 + rig.phase) * (1 - q * 0.4)
			ring.lumpPh = q * 3 + rig.phase
			ring.fib = 0.035 * (0.5 + 0.5 * q)
			-- blood-dark where it leaves the body, flushed where the pulse passes
			ring.tone = (0.62 + 0.38 * smooth(q * 2.5)) * (1 + (pul - 1) * 1.6)
			ring.tint = FLESH_TINT
		end
		if flesh and arm.rootTube then
			writeTube(flesh, arm.rootTube, anchor, 0.06)
		elseif segs then
			for k = 1, SEG_ROOT do
				local r0 = math.floor((k - 1) / SEG_ROOT * (rings - 1)) + 1
				local r1 = math.floor(k / SEG_ROOT * (rings - 1)) + 1
				local sp = nextSeg()
				if sp then
					local rg = ringBuf[r0]
					segment(sp, rg.c, ringBuf[r1].c, rg.ry * 2, rg.rx * 2, rg.n)
				end
			end
		end
	end

	-- wound: a swollen mound of flesh hugging the back where the root bursts
	-- out, with dark veins spreading under the skin. Shared by both renderers.
	do
		local gw = smooth(rig.grow)
		-- before it breaks out the flesh strains in a lumpy ridge along the shoulder blade
		local strain = gw * (1 - smooth(arm.out / 0.5))
		local ridge = (up + right * 0.3).Unit
		local seed = if arm.def.sign > 0 then 0.6 else 2.1
		local skinR = o.skinR
		for i, lp in arm.lobes do
			local a = seed + (i - 1) / WOUND_LOBES * TAU + 0.3 * math.sin(i * 2.3)
			local radial = skinR * math.cos(a) + up * math.sin(a)
			local sz = (0.9 + 0.1 * math.sin(i * 1.7)) * gw
			local throb = 1 + 0.06 * math.sin(clock * 2.2 + rig.phase + i * 0.7)
			local bulge = strain * (1 + 0.14 * math.sin(clock * 24 + o.side + i * 2)) * (if i % 2 == 0 then 0.75 else 1)
			radial = radial:Lerp(if radial:Dot(ridge) < 0 then -ridge else ridge, strain).Unit
			local pos = skin + radial * (0.08 * sz + 0.2 * strain) + back * 0.01
			local size = Vector3.new(
				math.max(1.0 * sz * throb, 0.05),
				math.max(0.1 * sz * throb + 0.42 * bulge, 0.04),
				math.max(0.8 * sz - 0.36 * strain, 0.05)
			)
			setSize(lp, size)
			table.insert(bulkParts, lp)
			-- X along the skin, Y out of the body: each lobe lies flat, together a low mound
			table.insert(bulkCFrames, CFrame.fromMatrix(pos, radial, back))
		end
		local fi = 0
		for f = 1, WOUND_FIBRES do
			-- veins spread down and outward across the back, never up past the shoulders
			local a = -math.pi * (0.08 + 0.84 * (f - 1) / (WOUND_FIBRES - 1)) + 0.15 * math.sin(f * 4.1)
			if arm.def.sign < 0 then
				a = -math.pi - a
			end
			local radial = skinR * math.cos(a) + up * math.sin(a)
			local side = radial:Cross(back)
			local flen = (0.5 + 0.12 * math.sin(f * 3.1)) * gw
			local wig = math.sin(clock * 0.9 + f * 1.9 + rig.phase) * 0.04
			local prevP = skin + radial * 0.32 * gw + back * 0.03
			for m = 1, FIBRE_SEGS do
				local u = m / FIBRE_SEGS
				local p = skin
					+ radial * (0.32 + flen * u) * gw
					+ back * (0.03 - 0.02 * u) * gw
					+ side * (math.sin(u * 5 + f) * 0.08 + wig * u) * gw
				fi += 1
				local fp = arm.fibres[fi]
				-- veins swell as the heartbeat passes outward
				local beat = 1 + 0.12 * (0.5 + 0.5 * math.sin(clock * 2.2 + rig.phase - u * 3))
				local th = (0.06 * (1 - u * 0.75) + 0.012) * gw * beat
				if th > 0.005 then
					segment(fp, prevP, p, th)
				else
					table.insert(bulkParts, fp)
					table.insert(bulkCFrames, CFrame.new(anchor))
				end
				prevP = p
			end
		end
	end

	-- strands: three cords braided around the spine
	local braidSpan = BRAID_END - BRAID_START
	for k = 1, STRANDS do
		local rings = STRAND_RINGS
		local base = (k - 1) / STRANDS * TAU
		for r = 1, rings do
			local q = (r - 1) / (rings - 1)
			local t = BRAID_START + q * braidSpan
			local c, _, n, b = frameAt(t)
			local env = math.sin(math.pi * q) ^ 0.65
			local open = unfurlAt(t) -- the cords leave the wound as one
			local off = 0.3 * env * open * (1 + 0.08 * math.sin(clock * 3 + k * 2.1 + q * 5))
			local ang = base + q * BRAID_TURNS * TAU + arm.spin
			local knot = 1 + 0.16 * math.max(0, math.sin(q * math.pi * 7 + k)) ^ 3
			local pul = pulseAt(t, clock, rig.phase, sb)
			local rad = (0.21 - 0.08 * q) * knot * (1.6 - 0.6 * open) * girthAt(t) * pul
			local ring = ringBuf[r]
			ring.c = c + (n * math.cos(ang) + b * math.sin(ang)) * off
			ring.n, ring.b = n, b
			ring.rx, ring.ry = rad, rad
			ring.twist = ang * 2
			ring.lump = 0.07 * math.sin(q * 9 + k * 1.7 + clock * 1.3)
			ring.lumpPh = q * 4 + k
			ring.fib = 0.04
			ring.tone = (0.92 - 0.12 * q) * (1 + (pul - 1) * 1.6)
			ring.tint = FLESH_TINT
		end
		local tube = arm.strandTubes[k]
		if flesh and tube then
			writeTube(flesh, tube, anchor, 0.04)
		elseif segs then
			for m = 1, SEG_STRAND do
				local r0 = math.floor((m - 1) / SEG_STRAND * (rings - 1)) + 1
				local r1 = math.floor(m / SEG_STRAND * (rings - 1)) + 1
				local sp = nextSeg()
				if sp then
					segment(sp, ringBuf[r0].c, ringBuf[r1].c, ringBuf[r0].rx * 2, nil, ringBuf[r0].n, 2.35)
				end
			end
		end
	end
	-- aura hosts ride the braid
	do
		local p1a = frameAt(0.5)
		local p2a = frameAt(0.72)
		table.insert(bulkParts, arm.auraHosts[2])
		table.insert(bulkCFrames, CFrame.new(p1a))
		table.insert(bulkParts, arm.auraHosts[3])
		table.insert(bulkCFrames, CFrame.new(p2a))
	end

	-- neck: the cords rejoin and swell into the hook's socket
	do
		local rings = NECK_RINGS
		for r = 1, rings do
			local q = (r - 1) / (rings - 1)
			local t = NECK_START + q * (1 - NECK_START)
			local c, _, n, b = frameAt(t)
			local rad = (0.24 + 0.1 * smooth(q)) * girthAt(t) * pulseAt(t, clock, rig.phase, sb) * bunch
			local ring = ringBuf[r]
			ring.c, ring.n, ring.b = c, n, b
			ring.rx, ring.ry = rad * 1.1, rad * 0.9
			ring.twist = q * 2 + arm.spin
			ring.lump = 0.08 * math.sin(q * 4 + clock)
			ring.lumpPh = q * 2
			ring.fib = 0.03
			ring.tone = 0.8 - 0.25 * q -- darkens into the hook socket
			ring.tint = FLESH_TINT
		end
		if flesh and arm.neckTube then
			writeTube(flesh, arm.neckTube, anchor, 0.08)
		elseif segs then
			for m = 1, SEG_NECK do
				local r0 = math.floor((m - 1) / SEG_NECK * (rings - 1)) + 1
				local r1 = math.floor(m / SEG_NECK * (rings - 1)) + 1
				local sp = nextSeg()
				if sp then
					segment(sp, ringBuf[r0].c, ringBuf[r1].c, ringBuf[r0].rx * 2)
				end
			end
		end
	end

	-- hook: a crescent that sweeps forward and curls back over itself
	local tipP, tipT, tipN, tipB = frameAt(1)
	-- roll the hook plane so it curls over the outside of the swing
	local roll = 0.35 * arm.def.sign
	local hn = tipN * math.cos(roll) + tipB * math.sin(roll)
	if rig.wrap > 0 then
		hn = tuckedHook(tipP, tipT, hn, root.Position, smooth(rig.wrap))
	end
	local hb = tipT:Cross(hn)
	local clawLen = CLAW_LEN * (0.25 + 0.75 * gClaw) * thorn
	local curl = arm.curl + 1.2 * (1 - gClaw)
	local hookTip = tipP
	do
		local rings = CLAW_RINGS
		local Rc = clawLen / math.max(curl, 0.2)
		for r = 1, rings do
			local q = (r - 1) / (rings - 1)
			-- curl tightens toward the point
			local phi = curl * (q ^ 1.35)
			local along = Rc * math.sin(phi)
			local side = Rc * (1 - math.cos(phi))
			local c = tipP - tipT * 0.25 + tipT * along + hn * side
			local nn = -tipT * math.sin(phi) + hn * math.cos(phi) -- inner edge direction
			local w = (0.36 * (1 - q) ^ 0.85 + 0.008) * (0.4 + 0.6 * gClaw) * thorn
			local ring = ringBuf[r]
			ring.c, ring.n, ring.b = c, nn, hb
			ring.rx = w -- broad in the curl plane: a blade, not a cone
			ring.ry = w * (0.42 - 0.12 * q)
			ring.twist = 0
			ring.lump, ring.lumpPh, ring.fib = 0, 0, 0
			-- grows out of red flesh at the socket, hardens to black bone at the point
			ring.tone = 1.25
			ring.tint = if q < 0.22
				then CLAW_ROOT:Lerp(CLAW_MID, smooth(q / 0.22))
				else CLAW_MID:Lerp(CLAW_TIP, (q - 0.22) / 0.78)
			if hard < 1 then
				ring.tint = RAW_CLAW:Lerp(ring.tint, hard)
			end
			if r == rings then
				hookTip = c
			end
		end
		if claw and arm.clawTube then
			writeTube(claw, arm.clawTube, anchor, 0)
		elseif segs then
			for m = 1, SEG_CLAW do
				local r0 = math.floor((m - 1) / SEG_CLAW * (rings - 1)) + 1
				local r1 = math.floor(m / SEG_CLAW * (rings - 1)) + 1
				local sp = nextSeg()
				if sp then
					local rg = ringBuf[r0]
					segment(sp, rg.c, ringBuf[r1].c, math.max(rg.ry * 2, 0.05), math.max(rg.rx * 2, 0.06), rg.n, 2.1)
				end
			end
		end
	end

	-- colours that are not in the vertices: raw flesh darkens, the hook hardens
	local raw = if young then math.ceil((1 - arm.ripe) * 12) / 12 else 0
	if raw ~= arm.rawShown then
		arm.rawShown = raw
		if arm.fleshPart then
			arm.fleshPart.Color = SINEW:Lerp(RAW_FLESH, raw)
		end
		if arm.skin then
			(arm.skin :: any).Color = SKIN_TINT:Lerp(SKIN_RAW, raw)
		end
	end
	local hardStep = math.floor(hard * 12) / 12
	if segs and hardStep ~= arm.hardShown then
		arm.hardShown = hardStep
		for i, color in arm.clawColors do
			segs[#segs - SEG_CLAW + i].Color = RAW_CLAW:Lerp(color, hardStep)
		end
	end

	if flesh and arm.fleshPart and arm.clawPart then
		local cf = CFrame.new(anchor)
		table.insert(bulkParts, arm.fleshPart)
		table.insert(bulkCFrames, cf)
		table.insert(bulkParts, arm.clawPart)
		table.insert(bulkCFrames, cf)
	end
	return hookTip, hn
end

-- ------------------------------------------------------------------ update
local function updateArm(rig: Rig, arm: Arm, root: BasePart, torso: BasePart, clock: number, dt: number)
	local def = arm.def
	local s = def.sign
	local sb = rig.strikeBlend

	-- 1. animation target curve -----------------------------------------
	local tipLocal: Vector3
	local windup = false
	local strike = rig.strike
	local path = strike and not (def.low and strike.move.single) and strike.move.tendrils[def.hand]
	local restPose = restTip(arm.side, rig.phase, clock)
	if strike and path then
		local lt = clock - strike.start - strike.frozenFor
		if def.low then
			lt = math.max(lt - LOW_LAG, 0)
		end
		tipLocal = samplePath(path, lt)
		if def.low then
			tipLocal = lowPath(tipLocal)
		end
		windup = lt < strike.move.hitAt + 0.04
		-- recovery: hold briefly on contact, then ease straight to rest in one
		-- move instead of whipping back along the path (which read as a bounce)
		local mv = strike.move
		local holdEnd = mv.hitAt + RECOVER_HOLD
		local rt = math.clamp((lt - holdEnd) / math.max(mv.endAt - (if def.low then LOW_LAG else 0) - holdEnd, 0.05), 0, 1)
		if rt > 0 then
			tipLocal = tipLocal:Lerp(restPose, smooth(rt))
			rig.recoverUntil = math.max(rig.recoverUntil, clock + RECOVER_TIME)
		end
	else
		tipLocal = restPose
	end
	if not arm.srcSet or arm.src ~= strike then
		arm.srcSet = true
		arm.src = strike
		local last = arm.lastTipLocal
		if last then
			arm.fromTip = last
			arm.blendAt = clock
			-- quick into a strike so the hit stays on the beat, slower settling back
			arm.blendDur = if strike then 0.09 else 0.24
		end
	end
	local bt = (clock - arm.blendAt) / arm.blendDur
	if bt < 1 then
		tipLocal = arm.fromTip:Lerp(tipLocal, smooth(bt))
	end
	arm.lastTipLocal = tipLocal

	local tcf = torso.CFrame
	-- the root starts buried just under the skin, so it visibly bursts out of the back
	local anchor = (tcf * CFrame.new(def.from.X * s, def.from.Y, 0.22)).Position
	local skin = (tcf * CFrame.new(def.from.X * s, def.from.Y, 0.5)).Position
	local tip = root.CFrame:PointToWorldSpace(tipLocal)
	-- faster than any run: the tendrils stream out behind, then swing back up
	local flat = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local rush = math.clamp((flat.Magnitude - 28) / 35, 0, 1) * (1 - sb) * (1 - rig.wrap)
	local drag = if rush > 0 then -flat.Unit * (DASH_DRAG * rush) - Vector3.new(0, DASH_SINK * rush, 0) else Vector3.zero
	arm.sweep = arm.sweep:Lerp(drag, 1 - math.exp(-dt * (if rush > 0 then 24 else 5)))
	tip += arm.sweep
	local back = -tcf.LookVector
	local up = tcf.UpVector
	local right = tcf.RightVector * s
	local p1 = anchor + right * def.lead.X + up * def.lead.Y + back * def.lead.Z
	local toTip = tip - anchor
	local p2 = anchor + toTip * 0.62 + up * (def.arch * (1 - sb) + 1.2 * sb + toTip.Magnitude * 0.08)

	-- idle writhe: two travelling waves on perpendicular planes, quieter while striking
	local amp = IDLE_WRITHE * (1 - sb) + 0.1 * sb
	local w = clock * 2.6 * IDLE_PACE + rig.phase + (if def.low then 1.9 else 0)
	for i = 1, NODES do
		local t = (i - 1) / (NODES - 1)
		local pt = bezier(anchor, p1, p2, tip, t)
		if i > 1 and i < NODES then
			local tan = bezier(anchor, p1, p2, tip, math.min(t + 0.02, 1)) - pt
			local n1 = tan:Cross(up)
			if n1.Magnitude > 1e-4 and tan.Magnitude > 1e-4 then
				n1 = n1.Unit
				local n2 = n1:Cross(tan.Unit)
				local env = math.sin(math.pi * t) * (0.4 + 0.6 * t)
				pt += (n1 * math.sin(w - t * 6.5) + n2 * math.cos(w * 0.77 - t * 4.8 + 1.3) * 0.7) * amp * env
			end
		end
		targets[i] = pt
		rest[i] = if i == 1 then 0 else (pt - targets[i - 1]).Magnitude
	end

	-- hit-stop shudder: while the strike is frozen on contact the whole tendril
	-- trembles (stronger toward the hook), like muscle straining against the hit
	local frozen = strike ~= nil and strike.freezeUntil > clock
	if frozen and strike then
		-- smooth noise (not per-frame random) that dies away over the last 40 ms
		local fade = math.clamp((strike.freezeUntil - clock) / 0.04, 0, 1)
		local nt = clock * 24
		for i = 3, NODES do
			local t = (i - 1) / (NODES - 1)
			local off = Vector3.new(math.noise(nt, i * 0.37, 1.7), math.noise(nt, i * 0.37, 8.3), math.noise(nt, i * 0.37, 15.1))
			targets[i] += off * (2 * (0.06 + 0.16 * t) * fade)
		end
	end

	wrapped = smooth(rig.wrap)
	overlap = 1 - (1 - WRAP_OVERLAP) * wrapped
	if rig.wrap > 0 then
		wrapTargets(arm, root, clock, smooth(rig.wrap), rig.shudderAt)
	end

	-- 2. verlet spring chain --------------------------------------------
	local pos, prev = arm.pos, arm.prev
	if not arm.live or (pos[1] - anchor).Magnitude > 25 then
		for i = 1, NODES do
			pos[i] = targets[i]
			prev[i] = targets[i]
		end
		arm.live = true
	end
	local f60 = math.min(dt * 60, 3)
	local damp = (if clock < rig.recoverUntil then RECOVER_DAMP else 0.88 - 0.1 * (1 - sb)) ^ f60
	local grav = Vector3.new(0, -9 * dt * dt * (1 - sb), 0)
	for i = 2, NODES do
		local t = (i - 1) / (NODES - 1)
		local idleK = 0.6 - 0.4 * math.sqrt(t) + 0.1 * t ^ 4 -- stiff root, looser middle
		local hitK = 0.75 - 0.35 * t + 0.55 * t ^ 5 -- the hook must land on the beat
		local k = idleK + (hitK - idleK) * sb
		local a = 1 - (1 - math.clamp(k, 0.02, 0.98)) ^ f60
		local p = pos[i]
		local vel = (p - prev[i]) * (damp * dtRatio)
		prev[i] = p
		p += vel + grav
		pos[i] = p + (targets[i] - p) * a
	end
	pos[1] = anchor
	prev[1] = anchor

	for _ = 1, 4 do
		for i = 2, NODES do
			local d = pos[i] - pos[i - 1]
			local len = d.Magnitude
			if len > 1e-4 then
				local diff = (len - rest[i]) / len
				if i == 2 then
					pos[i] -= d * diff
				else
					pos[i - 1] += d * (diff * 0.25)
					pos[i] -= d * (diff * 0.75)
				end
			end
		end
	end

	-- 3. spine samples with parallel-transported frames ------------------
	for k = 1, SAMPLES do
		local u = (k - 1) / (SAMPLES - 1) * (NODES - 1)
		local i = math.min(math.floor(u), NODES - 2) + 1
		local f = u - (i - 1)
		SP[k] = catmull(pos[math.max(i - 1, 1)], pos[i], pos[i + 1], pos[math.min(i + 2, NODES)], f)
	end
	local bud = tcf:VectorToWorldSpace(Vector3.new(def.bud.X * s, def.bud.Y, def.bud.Z).Unit)
	growSpine(arm, bud, up:Cross(back), sb, clock, rig.phase + s)
	if young and not rig.retracting and arm.out > 0 and arm.out < 1 and clock > arm.nextGrowDrip then
		arm.nextGrowDrip = clock + 0.06
		if onGrow then
			onGrow(rig.model, "drip", 0, SP[math.random(SAMPLES // 2, SAMPLES)], -up, false)
		end
	end
	local lastT = (SP[2] - SP[1])
	lastT = if lastT.Magnitude > 1e-4 then lastT.Unit else up
	-- root frame tied to the torso: the outward side, so it never flips
	local normal = right - lastT * right:Dot(lastT)
	if normal.Magnitude < 1e-3 then
		normal = back - lastT * back:Dot(lastT)
	end
	normal = normal.Unit
	for k = 1, SAMPLES do
		local tan = SP[math.min(k + 1, SAMPLES)] - SP[math.max(k - 1, 1)]
		if tan.Magnitude > 1e-4 then
			tan = tan.Unit
			lastT = tan
		else
			tan = lastT
		end
		normal = normal - tan * normal:Dot(tan)
		if normal.Magnitude < 1e-4 then
			normal = tan:Cross(right)
		end
		normal = normal.Unit
		ST[k], SN[k], SB[k] = tan, normal, tan:Cross(normal)
	end

	-- 4. secondary motion: braid spin follows speed, hook curl follows the swing
	local tipNow = SP[SAMPLES]
	if arm.lastTip then
		arm.tipVel = arm.tipVel:Lerp((tipNow - arm.lastTip) / math.max(dt, 1e-3), 1 - math.exp(-dt * 18))
	end
	arm.lastTip = tipNow
	local speed = arm.tipVel.Magnitude
	-- at rest the braid turns at a steady rate (walking or turning must not make the
	-- cords stutter); during strikes it winds up with the swing speed. The rate
	-- itself is eased so it never jumps.
	local spinTarget = 0.45 + math.min(speed, 80) * 0.05 * sb
	arm.spinRate += (spinTarget - arm.spinRate) * (1 - math.exp(-dt * 3))
	arm.spin += dt * arm.spinRate * s
	local curlTarget = if windup then CLAW_CURL_OPEN elseif rig.blocking then WRAP_CURL else CLAW_CURL_IDLE + 0.05 * math.sin(clock * 0.9 + rig.phase)
	arm.curl += (curlTarget - arm.curl) * (1 - math.exp(-dt * (if windup then 22 else 9)))

	-- anticipation: the root bunches up in the wind-up, then stretches as it releases
	arm.tension += ((if windup then 1 else 0) - arm.tension) * (1 - math.exp(-dt * (if windup then 10 else 6)))
	local bunch = 1 + 0.14 * arm.tension - 0.07 * sb * (1 - arm.tension)

	local breathe = 1 + 0.045 * math.sin(clock * 2.2 + rig.phase)
	-- the hook comes last: it breaks the skin as a thorn, then opens, then hardens
	local thorn = if young then smooth(arm.out / 0.08) else 1
	local gClaw = if young then smooth((arm.ripe - 0.4) / 0.5) else 1
	local hard = if young then smooth((arm.ripe - 0.6) / 0.4) else 1

	-- 5. geometry ------------------------------------------------------------
	local kit = arm.kit
	local tipP, tipT, tipN, tipB = frameAt(1)
	local hookTip, hn = tipP, tipN
	if kit then
		local held: Vector3? = nil
		if rig.wrap > 0 then
			held = tuckedHook(tipP, tipT, tipN * math.cos(0.35) + tipB * (math.sin(0.35) * s), root.Position, smooth(rig.wrap))
		end
		_, hookTip, hn = MarrowKit.pose(kit, frameAt, {
			clock = clock,
			dt = dt,
			phase = rig.phase,
			speed = speed,
			striking = sb,
			girth = girthAt,
			unfurl = unfurlAt,
			swell = function(t: number): number
				return pulseAt(t, clock, rig.phase, sb)
			end,
			breathe = breathe,
			bunch = bunch,
			hookOpen = gClaw,
			hookOut = thorn,
			curl = arm.curl + 1.2 * (1 - gClaw),
			raw = if young then 1 - arm.ripe else 0,
			hard = hard,
			hookNormal = held,
		}, bulkParts, bulkCFrames)
		local gw = smooth(rig.grow)
		MarrowKit.poseWound(kit, skin, tcf.RightVector, up, back, gw, gw * (1 - smooth(arm.out / 0.5)), clock, rig.phase + s, def.wound, bulkParts, bulkCFrames)
		table.insert(bulkParts, arm.auraHosts[2])
		table.insert(bulkCFrames, CFrame.new((frameAt(0.5))))
		table.insert(bulkParts, arm.auraHosts[3])
		table.insert(bulkCFrames, CFrame.new((frameAt(0.72))))
	else
		hookTip, hn = drawPlain(rig, arm, root, clock, sb, {
			skin = skin, up = up, back = back, right = right, skinR = tcf.RightVector, side = s,
			anchor = anchor, breathe = breathe, bunch = bunch, thorn = thorn, gClaw = gClaw, hard = hard,
		})
	end
	-- invisible tip host: trail, aura and tip() follow the hook's cutting edge
	local mid = (tipP + hookTip) * 0.5 + hn * 0.4
	table.insert(bulkParts, arm.tipHost)
	table.insert(bulkCFrames, CFrame.lookAt(mid, mid + (hookTip - tipP + tipT * 0.01), hn))
	-- the flesh trail is superseded by Fx.swoosh (speed-weighted beam smear);
	-- left off because at swing speed it bunched into red blobs at the hook
	arm.trail.Enabled = false

	-- blood: slow drips from the hook socket at rest, flung droplets on fast swings
	do
		local out = not young
		if out and clock >= arm.nextDrip then
			arm.nextDrip = clock + 2.5 + math.random() * 2
			local at = tipP + tipT * (0.3 + math.random() * 0.8)
			spawnDrop(arm, at, Vector3.new(0, -2, 0))
		end
		local fast = out and sb > 0.5 and speed > 45
		if fast and not arm.wasFast then
			for _ = 1, 3 do
				local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 8
				spawnDrop(arm, hookTip:Lerp(tipP, math.random()), arm.tipVel * 0.22 + jitter)
			end
		end
		arm.wasFast = fast
		for i = 1, DROPS do
			local life = arm.dropLife[i]
			local dp = arm.drops[i]
			if life > 0 then
				life -= dt
				arm.dropLife[i] = life
				local v = arm.dropVel[i] + Vector3.new(0, -DROP_GRAVITY * dt, 0)
				arm.dropVel[i] = v
				local pos = dp.Position + v * dt
				local d = 0.11 * math.clamp(life / 0.3, 0.3, 1)
				-- stretched along its fall: a teardrop, not a ball
				local size = Vector3.new(d, d, d * (1 + math.min(v.Magnitude * 0.04, 1.8)))
				setSize(dp, size)
				dp.Transparency = 1 - math.clamp(life / 0.2, 0, 1) -- fade, don't blink out
				table.insert(bulkParts, dp)
				table.insert(bulkCFrames, if v.Magnitude > 0.1 then CFrame.lookAt(pos, pos + v) else CFrame.new(pos))
				if life <= 0 then
					dp.Transparency = 1
				end
			end
		end
	end

	if not def.low then
		TendrilV3Preview.update(
			rig.folder,
			def.hand,
			TendrilV3Preview.isEnabled(rig.model, def.hand),
			SP,
			SN,
			ST,
			anchor,
			if young then (0.4 + 0.6 * arm.ripe) * smooth(arm.out / 0.1) else 1,
			arm.fleshPart,
			arm.clawPart,
			if kit then kit.parts else arm.segs
		)
	end

	-- 6. muted flame aura, flickering on twos like hand-drawn fire ----------
	-- (retired: the stepped billboard read as red blobs on the hooks and as the
	-- "image popping" the M1 should not have; WISP_AURA re-enables it)
	local auraOn = WISP_AURA and clock < rig.auraUntil and not young
	local wisp = TexGen.get("wisp")
	for i, img in arm.auras do
		local bb = img.Parent :: BillboardGui
		local on = auraOn and wisp ~= nil
		if bb.Enabled ~= on then
			bb.Enabled = on
		end
		if on then
			if img.ImageContent ~= wisp then
				img.ImageContent = wisp :: Content
			end
			local frame = math.floor(clock * 12 + i * 3)
			local rnd = Random.new(frame)
			img.Rotation = rnd:NextNumber(-18, 18)
			img.Size = UDim2.fromScale(rnd:NextNumber(0.8, 1.1), rnd:NextNumber(0.9, 1.25))
			local left = rig.auraUntil - clock
			img.ImageTransparency = if left < 0.15 then 1 - left / 0.15 * 0.55 else 0.45
		end
	end
end

local lastClock = os.clock()
local lastDt = 1 / 60
local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	lastClock = clock
	-- verlet stores displacement per frame; rescale it when the frame time changes
	-- so a hitch doesn't inject a jerk into the chain
	dtRatio = math.clamp(dt / lastDt, 0.8, 1.25)
	lastDt = dt
	table.clear(bulkParts)
	table.clear(bulkCFrames)

	for model, rig in rigs do
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local torso = model:FindFirstChild("UpperTorso") :: BasePart?
		local hum = model:FindFirstChildOfClass("Humanoid")
		local alive = hum ~= nil and hum.Health > 0
		local strike = rig.strike
		if strike then
			-- soft hit-stop: the strike crawls at HITSTOP_CRAWL speed instead of stopping
			-- dead, then eases back to full speed so the follow-through doesn't lurch
			advanceHitstop(strike, clock, dt)
			if clock - strike.start - strike.frozenFor > strike.move.endAt then
				rig.strike = nil
			end
		end
		local held = rig.blocking and not strike
		if held or rig.wrap > 0 then
			local pace = if held then 1 / Block.CLOSE_TIME else -1 / (if strike then 0.1 else Block.OPEN_TIME)
			rig.wrap = math.clamp(rig.wrap + pace * dt, 0, 1)
			rig.recoverUntil = math.max(rig.recoverUntil, clock + 0.15) -- heavy damping: no rebound
		end
		local target = if rig.strike or held then 1 else 0
		rig.strikeBlend += (target - rig.strikeBlend) * (1 - math.exp(-dt * (if target > 0 then 30 else 5)))
		local want = alive and (rig.wantOut or clock < rig.predictedUntil)
		if not root or not torso then
			rig.grow = 0
		elseif want or rig.grow > 0 then
			advanceGrowth(rig, want, torso, dt)
			-- dark while it is under the skin, raw as it breaks out, then it settles
			local raw = 0
			for _, arm in rig.arms do
				raw += smooth(arm.out / 0.25) * (1 - arm.ripe) / #rig.arms
			end
			local fill = GLOW_FILL + (GLOW_FILL_RAW - GLOW_FILL) * raw
			if math.abs(rig.glow.FillTransparency - fill) > 1e-3 then
				rig.glow.FillTransparency = fill
			end
		end
		if rig.grow > 0 and not rig.folder.Parent then
			rig.folder.Parent = fxFolder
			for _, arm in rig.arms do
				arm.live = false
				arm.lastTip = nil
				arm.tipVel = Vector3.zero
				arm.curl = CLAW_CURL_IDLE
				arm.lastTipLocal = nil
				arm.blendAt = -math.huge
			end
		end
		if rig.grow <= 0 then
			if rig.folder.Parent then
				rig.folder.Parent = nil
			end
			continue
		end
		if not root or not torso then
			continue
		end
		if not rig.textured then
			applySkin(rig)
		end
		for _, arm in rig.arms do
			updateArm(rig, arm, root, torso, clock, dt)
		end
	end

	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ------------------------------------------------------------------ API
function Tendrils.init(folder: Folder, growCallback: GrowCallback)
	fxFolder = folder
	onGrow = growCallback
	MarrowKit.preload()
	RunService:BindToRenderStep("HollowMarrowTendrils", Enum.RenderPriority.Character.Value + 2, step)
end

--- Server state (attribute MarrowOut) for any character.
function Tendrils.setOut(model: Model, out: boolean)
	local rig = getRig(model)
	rig.wantOut = out
	if not out then
		rig.blocking = false
		rig.predictedUntil = 0
		rig.strike = nil
	end
end

--- Put the tendrils away at once (the character switched to the other form).
function Tendrils.hide(model: Model)
	local rig = rigs[model]
	if rig then
		rig.wantOut = false
		rig.predictedUntil = 0
		rig.strike = nil
		rig.blocking = false
		rig.hurry = true
	end
end

--- The held block (F): the tendrils close round the body and stay until it is dropped.
function Tendrils.block(model: Model, on: boolean)
	local rig = if on then getRig(model) else rigs[model]
	if rig then
		rig.blocking = on
		if on then
			rig.strike = nil
			rig.shudderAt = -math.huge
		end
	end
end

--- A hit landed on the closed block.
function Tendrils.shudder(model: Model)
	local rig = rigs[model]
	if rig then
		rig.shudderAt = os.clock()
	end
end

--- Play a strike path now. An NPC's strike also pulls the tendrils out; a player's
--- are only out while the server says so (1).
function Tendrils.strike(model: Model, moveId: string)
	local move = MarrowLash.Moves[moveId]
	if not move then
		return
	end
	local rig = getRig(model)
	local now = os.clock()
	rig.strike = { move = move, start = now, frozenFor = 0, freezeUntil = 0, freezeDur = 0 }
	rig.recoverUntil = 0 -- a chained hit comes out at full speed
	if not rig.isPlayer then
		rig.predictedUntil = now + MarrowLash.MARROW_LINGER
	end
	rig.auraUntil = now + move.endAt + 0.25
end

--- The strike was stopped (parried, or its owner was hit): it ends here, and the tendril springs
--- back instead of following through.
function Tendrils.deflect(model: Model)
	local rig = rigs[model]
	if rig and rig.strike then
		rig.strike = nil
		rig.recoverUntil = 0
	end
end

function Tendrils.freeze(model: Model, duration: number)
	local rig = rigs[model]
	local strike = rig and rig.strike
	if strike then
		strike.freezeUntil = math.max(strike.freezeUntil, os.clock() + duration)
		strike.freezeDur = math.max(strike.freezeDur, duration)
	end
end

-- shared with the Myriad form so both kagune move on the same curves and timing
Tendrils.samplePath = samplePath
Tendrils.advanceHitstop = advanceHitstop

--- World position of an upper arm's hook (for impact VFX placement).
function Tendrils.tip(model: Model, side: "R" | "L"): Vector3?
	local rig = rigs[model]
	if not rig or rig.grow <= 0 then
		return nil
	end
	return rig.arms[if side == "R" then 1 else 2].tipHost.Position
end

return Tendrils
