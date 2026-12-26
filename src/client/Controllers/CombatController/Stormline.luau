--!strict
--[[
	Stormline: a kagune worn on the arms and legs (client only, purely visual).

	A cage of burnt copper grips the back. Cords run from it down every limb to porcelain and
	copper cuffs and greaves, and out of those grow the blades: two on each forearm, a hooked
	one on each elbow and each calf. Their edges are glass, and lightning runs in the glass. Our
	own design; the parts are Blender meshes (blender/stormline_kit.py) with a sculpted surface
	baked to colour, normal, roughness, metal and glow maps (blender/stormline_surface.py). Their
	MeshParts live in ReplicatedStorage.Hollow.Combat.StormlineKit.

	Nothing here follows a path. Every piece is fixed to a limb (MOUNTS) and scaled to it, so the
	body poses (shared Combat/Poses) are the attacks, and the walk, run and roll carry the blades
	too. What moves by itself is the length of a blade: short at rest, shot out to full reach for
	the part of a move that cuts (StormlineMoves.BLADES), with a trail along its edge.

	The light it gives off (forked lightning, the slash of a swing, hits) is StormlineFX. Current
	crawls between the blades at rest, runs down a blade that cuts and jumps to whatever it hits.
	The electric stun comes later and can use StormlineFX too.

	Rendering: anchored MeshParts placed with one Workspace:BulkMoveTo per frame; sizes change
	only while a piece grows or a blade moves.

	API mirrors the other forms: init, setOut, hide, strike, freeze, deflect, block, shudder, tip.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local StormlineMoves = require(Shared:WaitForChild("StormlineMoves"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Fx = require(script.Parent:WaitForChild("Fx"))
local FX = require(script.Parent:WaitForChild("StormlineFX"))
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))

local Stormline = {}

-- ------------------------------------------------------------------ tuning
local SWELL_TIME = 0.14 -- the skin of the back rises before the cage breaks out
local GROW_TIME = 1.2 -- cage, cords, plates, blades, one after the other
local STRIKE_GROW_TIME = 0.14 -- attacking before it is out: all of it at once
local RETRACT_TIME = 0.5

local FANG_REST, HOOK_REST = 0.6, 0.72 -- length of a blade at rest, against its full size
local SHOOT, DRAW_IN = 48, 8 -- how fast a blade goes out and comes back (1/s)
local BLOCK_REACH = 1.05
local RECOIL_TIME = 0.28 -- parried: the blades stay shrunk this long

local IDLE_ARC = { 0.35, 1.1 } -- seconds between small arcs at rest
local CUT_ARC = 0.045 -- and along a blade that cuts
local FLASH_FADE = 7 -- how fast a flash of light dies (1/s)

local MINT = Color3.fromRGB(96, 255, 178)
Stormline.GLOW = MINT
local KIT_TINT = Color3.fromRGB(96, 74, 58) -- seen until the textures load

--[[ Blender kit (blender/stormline_kit.py, 1 unit = 1 stud). Each piece points along Blender
	+Y, its outside is +Z, right +X. Roblox imports it turned 180 degrees about Y, so a piece's
	MeshPart frame is (X = -right, Y = out, Z = forward).
	center: bounding-box centre relative to the Blender origin (MeshPart space)
	size:   bounding-box size at scale 1
	glow:   how hard its glass shines by day and by night (nil = it has none)
	edge:   where a trail runs, near the root and at the point (MeshPart space, from the origin) ]]
type KitDef = { center: Vector3, size: Vector3, glow: { number }?, edge: { Vector3 }? }
local KIT: { [string]: KitDef } = {
	Fang = { center = Vector3.new(-0.0069, 0.1132, 1.9266), size = Vector3.new(0.5370, 0.9476, 4.8428), glow = { 1.7, 4.5 }, edge = { Vector3.new(0, 0.4, 1.5), Vector3.new(0, -0.09, 4.3) } },
	Sickle = { center = Vector3.new(-0.0059, 1.2436, 0.9299), size = Vector3.new(0.5352, 3.2089, 2.8562), glow = { 1.7, 4.5 }, edge = { Vector3.new(0, 0.2, 1.5), Vector3.new(0, 2.8, 1.92) } },
	Cuff = { center = Vector3.new(0.0003, 0.1145, -0.1383), size = Vector3.new(1.3177, 1.5889, 1.8370), glow = { 1.5, 4 } },
	Greave = { center = Vector3.new(-0.0025, 0.0526, -0.2424), size = Vector3.new(1.4017, 1.5886, 2.2052), glow = { 1.5, 4 } },
	Cap = { center = Vector3.new(0.0012, 0.1965, -0.0850), size = Vector3.new(0.9574, 0.6730, 1.4956) },
	Spine = { center = Vector3.new(-0.0003, 0.2637, -0.0008), size = Vector3.new(1.6259, 0.9988, 2.5790), glow = { 1.8, 5 } },
	Sinew = { center = Vector3.new(-0.0250, 0.0250, 0), size = Vector3.one, glow = { 1.2, 3.5 } }, -- repeats end to end
}

-- The cuffs and greaves wrap a limb: they follow its length and its width separately, and stop
-- short of the hand and the foot. The rest grows only half as fast as a limb gets thicker, or
-- the square bodies would carry blades far bigger than the slim ones.
local SHELL = { Cuff = true, Greave = true }
local SHELL_WIDTH, SHELL_LENGTH = 0.92, 0.75

-- Limb sizes the mounts below were placed on. Other bodies scale from these.
local LIMB_SIZE: { [string]: Vector3 } = {
	UpperTorso = Vector3.new(1.4, 1.68, 0.85),
	UpperArm = Vector3.new(0.7, 1.23, 0.85),
	LowerArm = Vector3.new(0.7, 1.1, 0.85),
	UpperLeg = Vector3.new(0.7, 1.3, 0.85),
	LowerLeg = Vector3.new(0.7, 1.3, 0.85),
}

--[[ What sits where, for the right side; the left is its mirror image. In the space of the limb
	(+X right, +Y up the limb, -Z its front).
	fwd, out: where the piece's length and its outside point
	from:     when it starts to grow, as a share of GROW_TIME
	blade:    the name its length goes by in StormlineMoves.BLADES (without the side)
	share:    how much of that length a second blade under the same name takes ]]
type Mount = { kind: string, limb: string, pos: Vector3, fwd: Vector3, out: Vector3, scale: number, from: number, blade: string?, share: number?, single: boolean? }
local SIDE = Vector3.new(0.95, 0, -0.3).Unit -- outside of the forearm, a little to the front
local MOUNTS: { Mount } = {
	{ kind = "Spine", limb = "UpperTorso", pos = Vector3.new(0, -0.04, 0.4), fwd = Vector3.yAxis, out = Vector3.zAxis, scale = 1.1, from = 0, single = true },

	{ kind = "Cap", limb = "UpperArm", pos = Vector3.new(0.38, 0.25, 0.1), fwd = -Vector3.yAxis, out = Vector3.new(1, 0, 0.3), scale = 1, from = 0.3 },
	{ kind = "Cuff", limb = "LowerArm", pos = Vector3.new(0, -0.08, 0), fwd = -Vector3.yAxis, out = SIDE, scale = 1, from = 0.42 },
	{ kind = "Fang", limb = "LowerArm", pos = SIDE * 0.44 + Vector3.new(0, -0.5, 0), fwd = SIDE * 0.05 - Vector3.yAxis, out = SIDE, scale = 0.92, from = 0.7, blade = "F" },
	{ kind = "Fang", limb = "LowerArm", pos = SIDE * -0.44 + Vector3.new(0, -0.5, 0), fwd = SIDE * -0.06 - Vector3.yAxis, out = -SIDE, scale = 0.66, from = 0.75, blade = "F", share = 0.85 },
	{ kind = "Sickle", limb = "LowerArm", pos = SIDE * 0.42 + Vector3.new(0, 0.22, 0), fwd = SIDE * 0.25 + Vector3.yAxis, out = SIDE, scale = 0.8, from = 0.66, blade = "E" },

	{ kind = "Cap", limb = "UpperLeg", pos = Vector3.new(0.4, 0.1, 0), fwd = -Vector3.yAxis, out = Vector3.new(1, 0, 0.1), scale = 0.92, from = 0.34 },
	{ kind = "Greave", limb = "LowerLeg", pos = Vector3.zero, fwd = -Vector3.yAxis, out = -Vector3.zAxis, scale = 1, from = 0.46 },
	{ kind = "Sickle", limb = "LowerLeg", pos = Vector3.new(0, -0.45, 0.42), fwd = Vector3.new(0, -0.05, 1), out = Vector3.yAxis, scale = 0.95, from = 0.7, blade = "L" },
	{ kind = "Fang", limb = "LowerLeg", pos = Vector3.new(0, -0.38, 0.42), fwd = Vector3.new(0, 0.55, 1), out = -Vector3.yAxis, scale = 0.36, from = 0.78, blade = "L", share = 1 },
}

-- Cords: a curve from one limb to the next, two a limb. Places as in MOUNTS; the last point is
-- on the limb below.
type Cord = { upper: string, lower: string, points: { Vector3 } }
local CORDS: { Cord } = {}
local CORD_LINKS, CORD_WIDTH = 5, 0.17
for _, e in { -0.22, 0.22 } do
	table.insert(CORDS, { upper = "UpperArm", lower = "LowerArm", points = {
		Vector3.new(0.36, 0.2, 0.1 + e), Vector3.new(0.5, -0.12, 0.14 + e), Vector3.new(0.54, -0.49, 0.14 + e), Vector3.new(0.42, 0.4, 0.06 + e),
	} })
	table.insert(CORDS, { upper = "UpperLeg", lower = "LowerLeg", points = {
		Vector3.new(0.2, 0.62, 0.42), Vector3.new(e * 0.6, 0.26, 0.52), Vector3.new(e * 0.6, -0.3, 0.52), Vector3.new(e * 0.6, 0.45, 0.46),
	} })
end

-- ------------------------------------------------------------------ types
type Piece = {
	part: BasePart,
	def: KitDef,
	limb: string,
	pos: Vector3,
	rot: CFrame, -- limb space to MeshPart axes
	scale: number,
	from: number,
	blade: string?,
	share: number,
	shell: boolean, -- a cuff or a greave
	hook: boolean, -- a sickle grows evenly; a fang mostly in length
	size: Vector3, -- last scale written
	edge: { Attachment }?,
	trail: Trail?,
}
type Link = { part: BasePart, size: Vector3 }
type CordRig = { upper: string, lower: string, points: { Vector3 }, links: { Link } }
type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number }
type Limb = { part: BasePart, stretch: Vector3, girth: number }

export type GrowEvent = "swell" | "tear" | "spread" | "drip" | "retract"

type Rig = {
	model: Model,
	folder: Model,
	pieces: { Piece },
	cords: { CordRig },
	limbs: { [string]: Limb },
	blades: { [string]: number }, -- length of each blade now
	tips: { [string]: Vector3 },
	roots: { [string]: Vector3 },
	glowing: { { sa: SurfaceAppearance, day: number, night: number } },
	glowKey: number,
	light: PointLight, -- flashes with the lightning
	swell: number,
	grown: number,
	told: number, -- how many of the growth events have gone out
	rushed: boolean,
	hurry: boolean,
	retracting: boolean,
	wantOut: boolean,
	predictedUntil: number,
	strike: Strike?,
	blocking: boolean,
	recoilUntil: number,
	flash: number, -- 0..1
	nextArc: number,
	phase: number,
}

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
type GrowCallback = (model: Model, event: GrowEvent, tail: number, pos: Vector3, dir: Vector3, quick: boolean) -> ()
local onGrow: GrowCallback? = nil

local isNight = false
local eye = Vector3.zero
local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}

-- ------------------------------------------------------------------ helpers
local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--- 0 to 1 with a small overshoot, for things that snap open.
local function snap(x: number): number
	x = math.clamp(x, 0, 1) - 1
	return 1 + 2.4 * x * x * x + 1.4 * x * x
end

local function jitter(r: number): Vector3
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * (2 * r)
end

local AWAY = CFrame.new(0, -5000, 0)

-- ------------------------------------------------------------------ build
local kitWarned = false

--- A part showing one Blender kit piece: a clone of its textured MeshPart template.
local function kitPart(kind: string, name: string, parent: Instance): BasePart
	local folder = Shared:FindFirstChild("StormlineKit")
	local tpl = folder and folder:FindFirstChild(kind)
	local p: BasePart
	if tpl and tpl:IsA("MeshPart") then
		p = tpl:Clone()
	else
		if not kitWarned then
			kitWarned = true
			warn("[Stormline] StormlineKit templates missing; showing plain blocks")
		end
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
	end
	p.Color = KIT_TINT -- hidden by the textures; without it they show up white until loaded
	p.Name = name
	p.CFrame = AWAY
	p.Parent = parent
	return p
end

local function mirrored(v: Vector3, side: number): Vector3
	return Vector3.new(v.X * side, v.Y, v.Z)
end

--- MeshPart axes (X = -right, Y = out, Z = forward) from where the piece points.
local function axes(fwd: Vector3, out: Vector3): CFrame
	local f = fwd.Unit
	local o = (out - f * out:Dot(f)).Unit
	return CFrame.fromMatrix(Vector3.zero, o:Cross(f), o, f)
end

local function buildPiece(mount: Mount, side: number, folder: Model): Piece
	local letter = if side > 0 then "Right" else "Left"
	local def = KIT[mount.kind]
	local part = kitPart(mount.kind, mount.kind .. (if mount.single then "" else letter), folder)
	local piece: Piece = {
		part = part,
		def = def,
		limb = if mount.single then mount.limb else letter .. mount.limb,
		pos = mirrored(mount.pos, side),
		rot = axes(mirrored(mount.fwd, side), mirrored(mount.out, side)),
		scale = mount.scale,
		from = mount.from,
		blade = if mount.blade then (if side > 0 then "R" else "L") .. mount.blade else nil,
		share = mount.share or 1,
		shell = SHELL[mount.kind] == true,
		hook = mount.kind == "Sickle",
		size = Vector3.zero,
		edge = nil,
		trail = nil,
	}
	local edge = def.edge
	if edge and not mount.share then
		local a, b = Instance.new("Attachment"), Instance.new("Attachment")
		a.Parent, b.Parent = part, part
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a, b
		trail.Lifetime = 0.16
		trail.MinLength = 0.05
		trail.Texture = FX.SLASH
		trail.TextureMode = Enum.TextureMode.Stretch
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.Brightness = 0.8
		trail.Color = ColorSequence.new(Color3.new(0.6, 1, 0.9))
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.25, 0.3), NumberSequenceKeypoint.new(1, 1) })
		trail.Enabled = false
		trail.Parent = part
		piece.edge, piece.trail = { a, b }, trail
	end
	return piece
end

local function buildRig(model: Model): Rig
	local folder = Instance.new("Model")
	folder.Name = "Stormline_" .. model.Name
	local pieces: { Piece } = {}
	local blades: { [string]: number } = {}
	for _, mount in MOUNTS do
		for _, side in if mount.single then { 1 } else { 1, -1 } do
			local piece = buildPiece(mount, side, folder)
			table.insert(pieces, piece)
			if piece.blade then
				blades[piece.blade] = if piece.hook then HOOK_REST else FANG_REST
			end
		end
	end
	local cords: { CordRig } = {}
	for _, cord in CORDS do
		for _, side in { 1, -1 } do
			local letter = if side > 0 then "Right" else "Left"
			local points: { Vector3 } = {}
			for i, p in cord.points do
				points[i] = mirrored(p, side)
			end
			local links: { Link } = {}
			for i = 1, CORD_LINKS do
				links[i] = { part = kitPart("Sinew", "Sinew" .. letter, folder), size = Vector3.zero }
			end
			table.insert(cords, { upper = letter .. cord.upper, lower = letter .. cord.lower, points = points, links = links })
		end
	end

	local glowing: { { sa: SurfaceAppearance, day: number, night: number } } = {}
	for _, p in folder:GetChildren() do
		local kind = string.gsub(string.gsub(p.Name, "Right", ""), "Left", "")
		local def = KIT[kind]
		local sa = p:FindFirstChildOfClass("SurfaceAppearance")
		if def and def.glow and sa then
			table.insert(glowing, { sa = sa, day = def.glow[1], night = def.glow[2] })
		end
	end

	local host = pieces[1].part -- the cage on the back
	local light = Instance.new("PointLight")
	light.Name = "ArcLight"
	light.Color = MINT
	light.Range = 12
	light.Brightness = 0
	light.Shadows = false
	light.Parent = host
	-- at night a steady light as well, so the copper reads (HollowDayNight switches it)
	local soft = Instance.new("PointLight")
	soft.Name = "BackLight"
	soft.Color = Color3.fromRGB(168, 236, 208)
	soft.Range = 10
	soft.Brightness = 0.7
	soft.Shadows = false
	soft.Enabled = false
	soft.Parent = host
	CollectionService:AddTag(soft, "HollowNightLight")

	local rig: Rig = {
		model = model,
		folder = folder,
		pieces = pieces,
		cords = cords,
		limbs = {},
		blades = blades,
		tips = {},
		roots = {},
		glowing = glowing,
		glowKey = -1,
		light = light,
		swell = 0,
		grown = 0,
		told = 0,
		rushed = false,
		hurry = false,
		retracting = false,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		blocking = false,
		recoilUntil = 0,
		flash = 0,
		nextArc = 0,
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

--- The limb of this name, and how it compares with the one the mounts were placed on.
local function limbOf(rig: Rig, name: string): Limb?
	local known = rig.limbs[name]
	if known and known.part.Parent == rig.model then
		return known
	end
	local part = rig.model:FindFirstChild(name)
	if not part or not part:IsA("BasePart") then
		return nil
	end
	local base = LIMB_SIZE[string.gsub(string.gsub(name, "^Right", ""), "^Left", "")]
	local stretch = part.Size / base
	local limb: Limb = { part = part, stretch = stretch, girth = math.clamp((stretch.X + stretch.Z) / 2, 0.85, 1.5) }
	rig.limbs[name] = limb
	return limb
end

-- ------------------------------------------------------------------ per frame
--- Is this blade cutting at the moment, and how far out should it be?
local function reachOf(rig: Rig, blade: string, hook: boolean, clock: number): (number, boolean)
	local rest = if hook then HOOK_REST else FANG_REST
	if clock < rig.recoilUntil then
		return rest * 0.7, false
	end
	local strike = rig.strike
	if strike then
		local lt = clock - strike.start - strike.frozenFor
		for _, cut in StormlineMoves.BLADES[strike.move.id] or {} do
			if cut.blade == blade and lt >= cut.from and lt <= cut.to then
				return cut.reach, true
			end
		end
	end
	return if rig.blocking then BLOCK_REACH else rest, false
end

local function drawPieces(rig: Rig, clock: number, dt: number)
	for blade, len in rig.blades do
		local hook = string.sub(blade, 2, 2) ~= "F"
		local want = reachOf(rig, blade, hook, clock)
		rig.blades[blade] = len + (want - len) * (1 - math.exp(-dt * (if want > len then SHOOT else DRAW_IN)))
	end
	for _, piece in rig.pieces do
		local limb = limbOf(rig, piece.limb)
		if not limb then
			continue
		end
		local open = snap((rig.grown - piece.from) / 0.25)
		local s: Vector3
		local size = piece.scale * (1 + limb.girth) / 2 * math.max(open, 0.01)
		local blade = piece.blade
		local cutting = false
		if blade then
			local len = rig.blades[blade] * (1 + 0.02 * math.sin(clock * 2.1 + rig.phase + piece.from * 40))
			len = 1 + (len - 1) * piece.share
			local thick = if piece.hook then len else 0.72 + 0.28 * math.min(len, 1)
			s = Vector3.new(thick, thick, len) * size
			_, cutting = reachOf(rig, blade, piece.hook, clock)
		elseif piece.shell then
			local grown = piece.scale * math.max(open, 0.01)
			local width = limb.girth * SHELL_WIDTH
			s = Vector3.new(width, width, limb.stretch.Y * SHELL_LENGTH) * grown
		else
			s = Vector3.one * size
		end
		local part, def = piece.part, piece.def
		local edge = piece.edge
		if (piece.size - s).Magnitude > 2e-3 then
			piece.size = s
			part.Size = def.size * s
			if edge and def.edge then
				edge[1].Position = (def.edge[1] - def.center) * s
				edge[2].Position = (def.edge[2] - def.center) * s
			end
		end
		local cf = limb.part.CFrame * CFrame.new(piece.pos * limb.stretch) * piece.rot * CFrame.new(def.center * s)
		table.insert(bulkParts, part)
		table.insert(bulkCFrames, cf)
		if piece.trail then
			piece.trail.Enabled = cutting and rig.grown >= 1
		end
		if edge and def.edge and blade then
			rig.roots[blade] = cf * ((def.edge[1] - def.center) * s)
			rig.tips[blade] = cf * ((def.edge[2] - def.center) * s)
		end
	end
end

local function drawCords(rig: Rig)
	for _, cord in rig.cords do
		local upper, lower = limbOf(rig, cord.upper), limbOf(rig, cord.lower)
		if not upper or not lower then
			continue
		end
		local p = cord.points
		local ucf, us = upper.part.CFrame, upper.stretch
		local a, b, c = ucf * (p[1] * us), ucf * (p[2] * us), ucf * (p[3] * us)
		local d = lower.part.CFrame * (p[4] * lower.stretch)
		local side = ucf.RightVector
		local prev = a
		for i, link in cord.links do
			local t = i / CORD_LINKS
			local r = 1 - t
			local q = a * (r * r * r) + b * (3 * r * r * t) + c * (3 * r * t * t) + d * (t * t * t)
			-- they run down the limb, link by link
			local open = smooth((rig.grown - 0.12 - 0.3 * t) / 0.15)
			local span = q - prev
			local len = math.max(span.Magnitude, 0.01)
			local w = CORD_WIDTH * (1 + upper.girth) / 2 * math.max(open, 0.02)
			local size = Vector3.new(w, w, len * 1.12)
			if (link.size - size).Magnitude > 2e-3 then
				link.size = size
				link.part.Size = size
			end
			table.insert(bulkParts, link.part)
			table.insert(bulkCFrames, axes(span, side:Cross(span) + side * 1e-3) + (q + prev) / 2)
			prev = q
		end
	end
end

--- Lightning at rest, along a cutting blade, and between the blades of a block.
local function drawArcs(rig: Rig, clock: number)
	if rig.grown < 0.7 or clock < rig.nextArc then
		return
	end
	local strike = rig.strike
	if strike then
		local lt = clock - strike.start - strike.frozenFor
		for _, cut in StormlineMoves.BLADES[strike.move.id] or {} do
			local tip, base = rig.tips[cut.blade], rig.roots[cut.blade]
			if tip and base and lt >= cut.from and lt <= cut.to then
				FX.bolt(base + jitter(0.25), tip + (tip - base).Unit * 0.8 + jitter(0.5), 1.05, 0.09, 0.25)
				rig.flash = math.max(rig.flash, 0.45)
			end
		end
		rig.nextArc = clock + CUT_ARC
		return
	end
	if rig.blocking then
		local a, b = rig.tips.RF, rig.tips.LF
		if a and b then
			FX.bolt(a, b, 0.9, 0.12, 0.35)
		end
		rig.nextArc = clock + 0.12
		return
	end
	-- one limb at a time: from the point of a blade to the root of another
	local limbs = { { "RF", "RE" }, { "LF", "LE" }, { "RL", "RL" }, { "LL", "LL" } }
	local pair = limbs[math.random(#limbs)]
	local a, b = rig.tips[pair[1]], rig.roots[pair[2]]
	if a and b then
		FX.bolt(a, b, 0.6, 0.14, 0.4)
		rig.flash = math.max(rig.flash, 0.2)
	end
	rig.nextArc = clock + IDLE_ARC[1] + math.random() * (IDLE_ARC[2] - IDLE_ARC[1])
end

local function tell(rig: Rig, event: GrowEvent, index: number, pos: Vector3, dir: Vector3)
	local cb = onGrow
	if cb then
		cb(rig.model, event, index, pos, dir, rig.rushed)
	end
end

-- Growth, as shares of GROW_TIME: the cage tears out, the plates come, the blades shoot.
local TOLD: { { at: number, event: GrowEvent } } = {
	{ at = 0.02, event = "tear" },
	{ at = 0.42, event = "tear" },
	{ at = 0.68, event = "spread" },
}

--- Move the pull-out (or the way back in) on by dt.
local function advanceGrowth(rig: Rig, want: boolean, torso: BasePart, dt: number)
	local back = -torso.CFrame.LookVector
	local home = torso.Position + back * 0.5
	if not want then
		if not rig.retracting then
			rig.retracting = true
			tell(rig, "retract", 0, home, back)
		end
		local pace = if rig.hurry then 1.8 else 1
		rig.grown = math.max(0, rig.grown - pace * dt / RETRACT_TIME)
		if rig.grown <= 0 then
			rig.swell = 0
		end
		return
	end
	rig.retracting, rig.hurry = false, false
	if rig.strike and rig.grown < 1 then
		rig.rushed = true
	end
	if rig.swell <= 0 then
		rig.told = 0
		tell(rig, "swell", 0, home, back)
	end
	rig.swell = math.min(1, rig.swell + dt / (if rig.rushed then 0.02 else SWELL_TIME))
	if rig.swell < 1 or rig.grown >= 1 then
		return
	end
	rig.grown = math.min(1, rig.grown + dt / (if rig.rushed then STRIKE_GROW_TIME else GROW_TIME))
	local next = TOLD[rig.told + 1]
	if next and rig.grown >= next.at then
		rig.told += 1
		tell(rig, next.event, rig.told, home, back)
		-- the charge runs from the cage out to every limb
		for _, name in { "RightLowerArm", "LeftLowerArm", "RightLowerLeg", "LeftLowerLeg" } do
			local limb = limbOf(rig, name)
			if limb then
				FX.bolt(home, limb.part.Position, 1, 0.2, 0.4)
			end
		end
		rig.flash = 1
	end
	if rig.grown >= 1 then
		rig.rushed = false
	end
end

local lastClock = os.clock()
local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	lastClock = clock
	local ct = Lighting.ClockTime
	isNight = ct >= 18 or ct < 6.3
	local cam = Workspace.CurrentCamera
	eye = if cam then cam.CFrame.Position else eye
	FX.step(clock, eye)
	table.clear(bulkParts)
	table.clear(bulkCFrames)

	for model, rig in rigs do
		if not model.Parent then
			-- old character unparented (respawn without Destroy): drop its rig
			rig.folder:Destroy()
			rigs[model] = nil
			continue
		end
		local torso = model:FindFirstChild("UpperTorso") :: BasePart?
		local hum = model:FindFirstChildOfClass("Humanoid")
		local strike = rig.strike
		if strike then
			Tendrils.advanceHitstop(strike, clock, dt)
			if clock - strike.start - strike.frozenFor > strike.move.endAt then
				rig.strike = nil
			end
		end
		local want = hum ~= nil and hum.Health > 0 and (rig.wantOut or clock < rig.predictedUntil)
		if not torso then
			rig.folder.Parent = nil
			rig.swell, rig.grown = 0, 0
			continue
		end
		if want or rig.swell > 0 then
			advanceGrowth(rig, want, torso, dt)
		end
		if rig.grown <= 0 then
			if rig.folder.Parent then
				rig.folder.Parent = nil
			end
			continue
		end
		if not rig.folder.Parent then
			rig.folder.Parent = fxFolder
		end
		drawPieces(rig, clock, dt)
		drawCords(rig)
		drawArcs(rig, clock)

		rig.flash *= math.exp(-dt * FLASH_FADE)
		rig.light.Brightness = rig.flash * (if isNight then 1.1 else 1.5)
		local key = math.round(rig.flash * 6) + (if isNight then 10 else 0)
		if rig.glowKey ~= key then
			rig.glowKey = key
			for _, g in rig.glowing do
				g.sa.EmissiveStrength = (if isNight then g.night else g.day) * (1 + math.round(rig.flash * 6) / 6)
			end
		end
	end

	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

--- The first time a kit piece is drawn the engine builds its material, which freezes a few
--- frames. Draw each piece once after joining instead, about a pixel wide in front of the camera.
local function warmUp(kit: Instance)
	local pieces: { BasePart } = {}
	for _, tpl in kit:GetChildren() do
		if tpl:IsA("MeshPart") then
			local p = tpl:Clone()
			p.Size = tpl.Size * 0.004
			p.Color = KIT_TINT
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
function Stormline.init(folder: Folder, growCallback: GrowCallback)
	fxFolder = folder
	FX.init(folder)
	onGrow = growCallback
	RunService:BindToRenderStep("HollowStormline", Enum.RenderPriority.Character.Value + 5, step)
	-- fetch the kit early, or the first attack shows bare white meshes
	task.spawn(function()
		local kit = Shared:WaitForChild("StormlineKit", 20)
		if kit then
			pcall(function()
				ContentProvider:PreloadAsync(kit:GetDescendants())
			end)
			warmUp(kit)
		end
	end)
end

function Stormline.setOut(model: Model, out: boolean)
	if out or rigs[model] then
		local rig = getRig(model)
		rig.wantOut = out
		if not out then
			rig.predictedUntil = 0
			rig.strike = nil
			rig.blocking = false
		end
	end
end

--- Put this form away at once (the character switched to another form).
function Stormline.hide(model: Model)
	local rig = rigs[model]
	if rig then
		Stormline.setOut(model, false)
		rig.hurry = true
	end
end

--- The held block (F): the arms cross in front (Poses) and the blades stay out, live.
function Stormline.block(model: Model, on: boolean)
	if on or rigs[model] then
		local rig = getRig(model)
		rig.blocking = on
		if on then
			rig.strike = nil
		end
	end
end

--- A hit landed on the crossed blades.
function Stormline.shudder(model: Model)
	local rig = rigs[model]
	if rig then
		rig.flash = 1
		local a, b = rig.roots.RF, rig.roots.LF
		if a and b then
			for _ = 1, 3 do
				FX.bolt(a + jitter(0.4), b + jitter(0.4), 1.2, 0.14, 0.5)
			end
			FX.sparks((a + b) / 2, a - b, 10, 30)
		end
	end
end

--- What a move does to the air and the road, on top of the blades.
local function stage(model: Model, rig: Rig, strike: Strike)
	local function at(t: number, fn: (root: BasePart, aim: Vector3) -> ())
		task.delay(t, function()
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and model.Parent and rig.strike == strike then
				fn(root, root.CFrame.LookVector)
			end
		end)
	end
	-- a cut along a circle round the chest. tilt: degrees it rolls (90 stands it up, right side
	-- on top); up, ahead: where its middle is. A flat cut is lifted at the front and a standing
	-- one turned a little, or a camera behind the player would see them edge on
	local function cut(t: number, tilt: number, def: FX.Slash, up: number?, ahead: number?, side: number?)
		local face = if math.abs(tilt) < 45 then CFrame.Angles(math.rad(18), 0, 0) else CFrame.Angles(0, math.rad(if tilt > 90 then -32 else 32), 0)
		local place = CFrame.new(side or 0, up or 0.4, -(ahead or 0)) * face * CFrame.Angles(0, 0, math.rad(tilt))
		at(t, function(root)
			FX.slash(function()
				return if root.Parent then root.CFrame * place else nil
			end, def)
		end)
	end
	local mine = model == Players.LocalPlayer.Character
	local move = strike.move
	local id = move.id
	if id == "Jolt" then
		cut(0.08, -18, { radius = 7.5, width = 3.4, from = 75, to = -30, sweep = 0.08, fade = 0.14 }, 0.9, 0.5)
		at(move.hitAt - 0.05, function(root, aim)
			local fist = root.Position + aim * 2.6 + Vector3.new(0, 0.7, 0)
			FX.bolt(fist, fist + aim * 7, 1.25, 0.13, 0.12)
			FX.sparks(fist + aim * 3, aim, 6, 34)
		end)
	elseif id == "Rake" then
		cut(0.07, 14, { radius = 7, width = 3.8, from = -115, to = 65, sweep = 0.1, fade = 0.16 }, 0.8, 0.3)
	elseif id == "Cyclone" then
		cut(0.1, 7, { radius = 7.6, width = 4.2, from = 130, to = -175, sweep = 0.2, fade = 0.17 }, 0)
		cut(0.13, -5, { radius = 6, width = 2.4, from = 120, to = -140, sweep = 0.2, fade = 0.14 }, 0.8)
	elseif id == "Skyhook" then
		cut(0.09, 84, { radius = 8, width = 4.4, from = -75, to = 125, sweep = 0.14, fade = 0.2 }, 0.8, 0.4)
	elseif id == "Thunderclap" or id == "Groundstrike" then
		if id == "Thunderclap" then
			cut(0.2, 86, { radius = 8.6, width = 4.8, from = 150, to = -42, sweep = 0.12, fade = 0.2 }, 0.6, 0.6)
		else
			cut(0.12, 80, { radius = 7.6, width = 3.8, from = 120, to = -50, sweep = 0.11, fade = 0.18 }, 0.4, 0.4, 0.9)
			cut(0.12, 100, { radius = 7.6, width = 3.8, from = 120, to = -50, sweep = 0.11, fade = 0.18 }, 0.4, 0.4, -0.9)
		end
		at(move.hitAt, function(root, aim)
			local ground = root.Position + aim * 5.5 - Vector3.new(0, 2, 0)
			FX.ground(ground, if id == "Thunderclap" then 19 else 16, 0.55, { model, fxFolder })
			FX.burst(ground - Vector3.new(0, 0.2, 0), Vector3.yAxis, 9)
			for k = 1, 4 do
				local a = (k + math.random() * 0.6) / 4 * math.pi * 2
				local far = ground + Vector3.new(math.cos(a), 0, math.sin(a)) * (4 + math.random() * 3)
				FX.bolt(ground, far + Vector3.new(0, 0.6 + math.random() * 2.2, 0), 1, 0.24, 0.6)
			end
			rig.flash = 1
			if id == "Thunderclap" then
				Fx.slam(ground - Vector3.new(0, 0.5, 0), true)
				if mine then
					Fx.shake(0.4, 0.3)
				end
			end
		end)
	elseif id == "Surge" then
		at(0.05, function(root, aim)
			FX.ground(root.Position - Vector3.new(0, 1.5, 0), 10, 0.4, { model, fxFolder })
			FX.sparks(root.Position - Vector3.new(0, 1.8, 0), -aim + Vector3.new(0, 0.5, 0), 12, 40)
			if mine then
				Fx.punchFov(8, 0.35)
			end
		end)
		-- it leaves its own light behind on the way
		local last: Vector3? = nil
		for k = 0, 6 do
			at(0.07 + 0.04 * k, function(root)
				local here = root.Position + jitter(0.5) - Vector3.new(0, 1.2, 0)
				local before = last
				if before then
					FX.bolt(before, here, 1.35, 0.26, 0.35)
				end
				last = here
				rig.flash = 0.8
				if k % 2 == 0 then
					Fx.afterimage(model, 0.24, MINT)
				end
			end)
		end
		cut(0.27, 38, { radius = 8, width = 4.2, from = 95, to = -80, sweep = 0.09, fade = 0.2 }, 0.2, 0.8)
		cut(0.29, -38, { radius = 8, width = 4.2, from = -95, to = 80, sweep = 0.09, fade = 0.2 }, 0.2, 0.8)
	elseif id == "Tempest" then
		-- both heels, two and a half times round
		cut(0.1, 4, { radius = 8.2, width = 4, from = 90, to = 820, sweep = 0.5, fade = 0.2, span = 150 }, 0.8)
		cut(0.1, -4, { radius = 8.2, width = 4, from = -90, to = 640, sweep = 0.5, fade = 0.2, span = 150 }, 0.8)
		for k = 0, 3 do
			at(0.2 + 0.133 * k, function(root)
				local a = math.random() * math.pi * 2
				local rim = root.Position + Vector3.new(math.cos(a) * 7.5, 0.6, math.sin(a) * 7.5)
				FX.bolt(root.Position, rim, 1.1, 0.13, 0.4)
				FX.sparks(rim, Vector3.new(-math.sin(a), 0.3, math.cos(a)), 6, 36)
			end)
		end
		at(0.2, function(root)
			FX.ground(root.Position - Vector3.new(0, 1.5, 0), 17, 0.5, { model, fxFolder })
		end)
	end
end

function Stormline.strike(model: Model, moveId: string)
	local move = Kits.find(moveId)
	if not move then
		return
	end
	local rig = getRig(model)
	local now = os.clock()
	local strike: Strike = { move = move, start = now, frozenFor = 0, freezeUntil = 0 }
	rig.strike = strike
	rig.recoilUntil = 0
	rig.nextArc = 0
	stage(model, rig, strike)
	-- an NPC's attack pulls it out; a player's is only out while the server says so (1)
	if not Players:GetPlayerFromCharacter(model) then
		rig.predictedUntil = now + MarrowLash.MARROW_LINGER
	end
end

--- The strike was parried: the blades jump back into their sheaths.
function Stormline.deflect(model: Model)
	local rig = rigs[model]
	if rig and not rig.blocking then
		rig.strike = nil
		rig.recoilUntil = os.clock() + RECOIL_TIME
		rig.flash = 1
	end
end

--- A strike landed: hold it for the hitstop, and the charge jumps across.
function Stormline.freeze(model: Model, duration: number)
	local rig = rigs[model]
	local strike = rig and rig.strike
	if not rig or not strike then
		return
	end
	strike.freezeUntil = math.max(strike.freezeUntil, os.clock() + duration)
	rig.flash = 1
end

--- A strike landed on `victim`: the charge jumps from the blades into them and crawls over them.
function Stormline.hit(model: Model, victim: Model, pos: Vector3, aim: Vector3, heavy: boolean)
	local rig = rigs[model]
	local strike = rig and rig.strike
	local id = if strike then strike.move.id else ""
	local many = id == "Tempest" -- four hits in half a second: smaller ones
	FX.burst(pos, aim + Vector3.new(0, 0.25, 0), if heavy then 12 elseif many then 6.5 else 8.5)
	if rig and strike then
		for _, cut in StormlineMoves.BLADES[id] or {} do
			local base = rig.roots[cut.blade]
			if base then
				FX.bolt(base, pos + jitter(0.8), if heavy then 1.6 else 1.2, 0.16, 0.35)
			end
		end
	end
	local body = victim:FindFirstChild("UpperTorso") or victim:FindFirstChild("HumanoidRootPart")
	if body and body:IsA("BasePart") then
		FX.crawl(body, if heavy then 6.5 else 5, if heavy then 0.6 else 0.28)
	end
end

--- World position of the point of a blade (StormlineMoves.BLADES).
function Stormline.tip(model: Model, side: string): Vector3?
	local rig = rigs[model]
	return if rig and rig.grown > 0 then rig.tips[side] else nil
end

return Stormline
