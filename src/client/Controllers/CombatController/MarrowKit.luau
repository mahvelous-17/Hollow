--!strict
--[[
	The Marrow tendril's sculpted parts (client only, used by Tendrils).

	Built by blender/marrow_kit.py; the textured templates are in
	ReplicatedStorage.Hollow.Combat.MarrowKit:
	  Root    the muscle that leaves the back, ending in a torn sheath
	  Strand  one braided cord (used three times)
	  Hook    neck and hook, so the horn grows out of the flesh (upper pair)
	  Fork    neck and two parting claws, on the same bones (lower pair)
	  Wound   the torn mound on the back (no bones)

	Root, Strand, Hook and Fork are skinned meshes, straight along Y with their bones on
	the axis and weights linear between neighbouring bones. So:
	  * a tendril is posed by putting every bone on its curve; it bends and
	    stretches as one surface, with no seams between segments
	  * Roblox bones cannot scale, but no bone leaves the axis, so MeshPart.Size.X/Z
	    thickens a part
	  * the root has two bones per station (a, b): pulled apart, they widen it at
	    that station. That is the pulse.
	The numbers under "the contract" must match blender/marrow_kit.py.
]]

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MarrowKit = {}
local USE_BUTTERFLY_WINGS = false
local Wings = if USE_BUTTERFLY_WINGS then require(script.Parent.ButterflyWings) else nil
MarrowKit.ARMS = if Wings then 2 else 4 -- the wings take the place of the lower pair

local TAU = math.pi * 2

-- ---- the contract
local ROOT_STATIONS, ROOT_TO = 10, 0.32 -- where along the tendril (0..1) each part lies
local STRAND_STATIONS, STRAND_FROM, STRAND_TO = 15, 0.2, 0.86
local NECK_STATIONS, NECK_FROM, NECK_TO = 5, 0.74, 0.97
local HOOK_AT = { 0.06, 0.13, 0.22, 0.32, 0.43, 0.55, 0.68, 0.82, 1 }
local BRAID_TURNS = 1.7
local ROOT_HALF_WIDTH = 0.963 -- printed by the build

-- ---- look
local USE_MARROW_ROOT_TAPER = true
local USE_MARROW_TIGHT_BRAID = true
local CORD_OFFSET = 0.3 -- how far the cords run from the braid's axis
local HOOK_LEN = 3.3
local HOOK_BEND = 1.25 -- above 1 the curl tightens toward the point
local HOOK_ROLL = 0.35
local GLOW_DAY, GLOW_NIGHT, GLOW_RAW = 0.6, 1.5, 5 -- light in the clefts; raw while it grows
local HOOK_RAW = 7 -- a new hook glows like living flesh until it hardens
local HOOK_NIGHT = 3 -- an ember in the horn, or it is lost against a black sky
local HOOK_BUD = 0.42 -- size of the hook when it breaks the skin

type Piece = {
	part: MeshPart,
	bones: { Bone },
	rest: { CFrame }, -- inverse rest pose of each bone, in the part
	size: Vector3,
	scale: number,
	skin: SurfaceAppearance?,
	glow: number,
}

export type Kit = {
	side: string,
	sign: number, -- 1 right, -1 left
	root: Piece,
	cords: { Piece },
	hook: Piece,
	wound: MeshPart,
	woundSize: Vector3,
	woundCentre: Vector3,
	woundScale: Vector3,
	woundSkin: SurfaceAppearance?,
	woundGlow: number,
	parts: { BasePart },
	twist: number,
	wing: any?,
}

--- Spine frame at t: position, tangent, normal, binormal.
export type FrameAt = (t: number) -> (Vector3, Vector3, Vector3, Vector3)

export type Pose = {
	clock: number,
	dt: number,
	phase: number,
	speed: number, -- of the hook, studs/s
	striking: number, -- 0..1
	girth: (t: number) -> number, -- against the finished thickness
	unfurl: (t: number) -> number, -- 0..1: how far the braid has opened
	swell: (t: number) -> number, -- the passing pulse, 1 = none
	breathe: number,
	bunch: number,
	hookOpen: number, -- 0..1: how far the hook has grown
	hookOut: number, -- 0..1: the point breaking the skin
	curl: number, -- radians
	raw: number, -- 1 = new flesh, 0 = finished
	hard: number, -- 0..1: the hook has hardened
	hookNormal: Vector3?, -- set: turn the hook this way instead (block)
}

local missing = false

local function folder(): Instance?
	local hollow = ReplicatedStorage:FindFirstChild("Hollow")
	local combat = hollow and hollow:FindFirstChild("Combat")
	return combat and combat:FindFirstChild("MarrowKit")
end

local function piece(template: Instance, name: string, parent: Instance): Piece
	local part = (template :: MeshPart):Clone()
	part.Name = name
	local bones: { Bone }, rest: { CFrame } = {}, {}
	for _, d in part:GetDescendants() do
		if d:IsA("Bone") and d.Name ~= "Base" then
			table.insert(bones, d)
		end
	end
	table.sort(bones, function(a: Bone, b: Bone): boolean
		return a.Name < b.Name
	end)
	for i, b in bones do
		local cf = b.CFrame
		local up = b.Parent
		while up and up:IsA("Bone") do
			cf = up.CFrame * cf
			up = up.Parent
		end
		rest[i] = cf:Inverse()
	end
	part.Parent = parent
	return {
		part = part,
		bones = bones,
		rest = rest,
		size = part.Size,
		scale = 1,
		skin = part:FindFirstChildOfClass("SurfaceAppearance"),
		glow = -1,
	}
end

--- Clones one tendril's parts (side "R", "L", "LowR" or "LowL") into `parent`, or nil if the templates are missing.
function MarrowKit.build(side: string, parent: Instance): Kit?
	local source = folder()
	local root = source and source:FindFirstChild("Root")
	local strand = source and source:FindFirstChild("Strand")
	local low = side:sub(1, 3) == "Low"
	local hook = source and ((if low then source:FindFirstChild("Fork") else nil) or source:FindFirstChild("Hook"))
	local wound = source and source:FindFirstChild("Wound")
	if not (root and strand and hook and wound) then
		if not missing then
			missing = true
			warn("[Hollow] MarrowKit templates missing; the tendrils use plain parts")
		end
		return nil
	end
	local w = (wound :: MeshPart):Clone()
	w.Name = "Wound" .. side
	w.Parent = parent
	local kit: Kit = {
		side = side,
		sign = if side:sub(-1) == "R" then 1 else -1,
		root = piece(root, "Root" .. side, parent),
		cords = {},
		hook = piece(hook, "Hook" .. side, parent),
		wound = w,
		woundSize = w.Size,
		woundCentre = (w:GetAttribute("Center") :: Vector3?) or Vector3.zero,
		woundScale = Vector3.one,
		woundSkin = w:FindFirstChildOfClass("SurfaceAppearance"),
		woundGlow = -1,
		parts = {},
		twist = 0,
	}
	for k = 1, 3 do
		kit.cords[k] = piece(strand, "Cord" .. side .. k, parent)
	end
	kit.parts = { kit.root.part, kit.cords[1].part, kit.cords[2].part, kit.cords[3].part, kit.hook.part, w }
	if Wings then kit.wing = Wings.build(kit) end
	return kit
end

--- Load meshes and textures ahead of the first pull-out.
function MarrowKit.preload()
	local source = folder()
	if source then
		task.spawn(function()
			ContentProvider:PreloadAsync({ source })
		end)
	end
end

local function thicken(p: Piece, scale: number)
	scale = math.clamp(scale, 0.05, 2)
	-- writing Size every frame is not free; steps under 1.5 % do not show
	if math.abs(p.scale - scale) > 0.015 * p.scale or (scale == 1 and p.scale ~= 1) then
		p.scale = scale
		p.part.Size = p.size * Vector3.new(scale, 1, scale)
	end
end

--- Emission in steps, so a steady glow writes nothing.
local function glowStep(x: number): number
	return math.round(x * 10) / 10
end

local function light(p: Piece, strength: number)
	strength = glowStep(strength)
	if p.glow ~= strength and p.skin then
		p.glow = strength
		p.skin.EmissiveStrength = strength
	end
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--- Bone frame: +Y along `along`, +X toward `out`. Those are the axes the model is
--- built in. (The importer turns the mesh half round inside its part, but it turns
--- the bones with it, so a bone's own axes stay the builder's.)
local function frame(at: Vector3, out: Vector3, along: Vector3): CFrame
	local x = out - along * out:Dot(along)
	x = if x.Magnitude > 1e-4 then x.Unit else along:Cross(if math.abs(along.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	return CFrame.fromMatrix(at, x, along)
end

local function setBone(p: Piece, i: number, origin: Vector3, cf: CFrame)
	p.bones[i].Transform = p.rest[i] * (cf - origin)
end

local cordAt: { Vector3 } = table.create(STRAND_STATIONS, Vector3.zero)
local cordOut: { Vector3 } = table.create(STRAND_STATIONS, Vector3.zero)

--- Poses one tendril. Its parts and their CFrames are added to `parts`/`cframes`
--- (for BulkMoveTo). Returns the hook's root, its point and the way it curls.
function MarrowKit.pose(kit: Kit, frameAt: FrameAt, o: Pose, parts: { BasePart }, cframes: { CFrame }): (Vector3, Vector3, Vector3)
	-- every part sits at the middle of the tendril and its bones do the rest
	local origin = frameAt(0.5)
	local here = CFrame.new(origin)
	local function put(p: Piece)
		table.insert(parts, p.part)
		table.insert(cframes, here)
	end

	-- root
	local base = math.max(o.girth(ROOT_TO * 0.5), o.girth(ROOT_TO), 0.05)
	thicken(kit.root, base)
	for i = 0, ROOT_STATIONS - 1 do
		local q = i / (ROOT_STATIONS - 1)
		local t = q * ROOT_TO
		local at, tan, n, b = frameAt(t)
		local wide = o.girth(t) / base * (1 + 2 * (o.swell(t) - 1)) * o.breathe * (1 + (o.bunch - 1) * (1 - q * 0.5))
		-- Narrow paired bones equally about the existing centerline.
		-- Hold the reduction through the socket, then ease out at the braid.
		local width = math.clamp(wide, 0.5, 1.6)
		if USE_MARROW_ROOT_TAPER then
			width *= 0.89 + 0.11 * smooth((q - 0.18) / 0.82)
		end
		local push = b * (ROOT_HALF_WIDTH * base * (width - 1))
		local cf = frame(at, n, tan)
		setBone(kit.root, i * 2 + 1, origin, cf + push)
		setBone(kit.root, i * 2 + 2, origin, cf - push)
	end
	put(kit.root)

	-- cords: they are held by the root and the neck, so they wring against each
	-- other in between instead of turning on the spot
	local sign = kit.sign
	local wring = 0.12 * math.sin(o.clock * 0.5 + o.phase) + sign * 1.5 * o.striking * math.min(o.speed / 80, 1)
	kit.twist += (wring - kit.twist) * (1 - math.exp(-o.dt * (if o.striking > 0.5 then 9 else 3)))
	-- while it grows, only the hook end is out: take the thickest part, and make up
	-- for three cords lying on one line until the braid opens
	local cordScale = math.max(o.girth(0.5), o.girth(STRAND_TO)) * (1.7 - 0.7 * o.unfurl(0.5))
	for k, cord in kit.cords do
		thicken(cord, cordScale)
		for i = 1, STRAND_STATIONS do
			local q = (i - 1) / (STRAND_STATIONS - 1)
			local t = STRAND_FROM + q * (STRAND_TO - STRAND_FROM)
			local at, _, n, b = frameAt(t)
			local free = smooth((q - 0.1) / 0.25) * smooth((0.9 - q) / 0.25)
			local ang = (k - 1) / 3 * TAU + q * BRAID_TURNS * TAU + kit.twist * free
			local out = n * math.cos(ang) + b * math.sin(ang)
			-- Ease back to the original spacing at the sheath and hook.
			local radius = if USE_MARROW_TIGHT_BRAID then CORD_OFFSET + (0.275 - CORD_OFFSET) * free else CORD_OFFSET
			local off = radius * math.max(math.sin(math.pi * q), 0) ^ 0.65 * o.unfurl(t) * o.girth(t)
			off *= 1 + free * (0.035 * math.sin(o.clock * 1.1 + k * 2.1 + q * 5) + 2.5 * (o.swell(t) - 1))
			cordAt[i], cordOut[i] = at + out * off, out
		end
		for i = 1, STRAND_STATIONS do
			local along = cordAt[math.min(i + 1, STRAND_STATIONS)] - cordAt[math.max(i - 1, 1)]
			if along.Magnitude > 1e-3 then
				along = along.Unit
			else
				local _, tan = frameAt(STRAND_FROM + (i - 1) / (STRAND_STATIONS - 1) * (STRAND_TO - STRAND_FROM))
				along = tan
			end
			setBone(cord, i, origin, frame(cordAt[i], cordOut[i], along))
		end
		put(cord)
	end

	-- neck and hook
	local tipP, tipT, tipN, tipB = frameAt(1)
	local roll = sign * HOOK_ROLL
	local hn = tipN * math.cos(roll) + tipB * math.sin(roll)
	local held = o.hookNormal
	if held then
		hn = held
		roll = math.atan2(hn:Dot(tipB), hn:Dot(tipN))
	end
	local grown = (HOOK_BUD + (1 - HOOK_BUD) * o.hookOpen) * o.hookOut
	thicken(kit.hook, grown * o.bunch)
	for i = 1, NECK_STATIONS - 1 do
		local q = (i - 1) / (NECK_STATIONS - 1)
		local at, tan, n, b = frameAt(NECK_FROM + (NECK_TO - NECK_FROM) * q)
		-- the turn of the hook runs out along the neck
		setBone(kit.hook, i, origin, frame(at, n * math.cos(roll * q) + b * math.sin(roll * q), tan))
	end
	local at = frameAt(NECK_TO)
	setBone(kit.hook, NECK_STATIONS, origin, frame(at, hn, tipT))
	local len = HOOK_LEN * grown
	local prev = 0
	for i, q in HOOK_AT do
		local m = o.curl * ((prev + q) * 0.5) ^ HOOK_BEND
		at += (tipT * math.cos(m) + hn * math.sin(m)) * (len * (q - prev))
		prev = q
		local phi = o.curl * q ^ HOOK_BEND
		local c, s = math.cos(phi), math.sin(phi)
		setBone(kit.hook, NECK_STATIONS + i, origin, frame(at, hn * c - tipT * s, tipT * c + hn * s))
	end
	put(kit.hook)

	-- light in the clefts
	local clock = Lighting.ClockTime
	local night = clock >= 18 or clock < 6.3
	local glow = if night then GLOW_NIGHT else GLOW_DAY
	glow += (GLOW_RAW - glow) * o.raw
	light(kit.root, glow)
	for _, cord in kit.cords do
		light(cord, glow)
	end
	light(kit.hook, math.max(HOOK_RAW * (1 - o.hard), if night then HOOK_NIGHT else 0))
	local w = glowStep(glow)
	if w ~= kit.woundGlow and kit.woundSkin then
		kit.woundGlow = w
		kit.woundSkin.EmissiveStrength = w
	end
	if Wings and kit.wing then
		Wings.sample(kit.wing, origin, (frameAt(0.21)), (tipP + at) * 0.5 + hn * 0.4, o)
	end
	return tipP, at, hn
end

--- The torn mound. `skin` is the point where the root leaves the back, facing out
--- along `back`; `size` 1 = as built; `grown` 0..1, `strain` 0..1 while the flesh bulges before it tears.
function MarrowKit.poseWound(kit: Kit, skin: Vector3, right: Vector3, up: Vector3, back: Vector3, grown: number, strain: number,
	clock: number, phase: number, size: number, parts: { BasePart }, cframes: { CFrame })
	if Wings and kit.wing then Wings.pose(kit.wing, right, up, back) end
	local throb = 1 + 0.035 * math.sin(clock * 2.2 + phase)
	local bulge = strain * (1 + 0.12 * math.sin(clock * 24 + phase))
	local flat = math.max(grown * (0.75 + 0.25 * (1 - strain)), 0.05)
	local scale = Vector3.new(flat * (1 - 0.35 * strain), math.max(grown * throb * (1 + 0.9 * bulge), 0.05), flat) * size
	if (scale - kit.woundScale).Magnitude > 0.012 then
		kit.woundScale = scale
		kit.wound.Size = kit.woundSize * scale
	end
	-- part axes: Y out of the back, Z up. The long vessels run down and a little outward; under strain the ridge follows the shoulder blade
	local lean = kit.sign
	local cf = CFrame.fromMatrix(skin, -right, back) * CFrame.Angles(0, lean * (0.18 + 0.2 * strain), 0)
	table.insert(parts, kit.wound)
	table.insert(cframes, cf * CFrame.new(kit.woundCentre * kit.woundScale))
end

return MarrowKit
