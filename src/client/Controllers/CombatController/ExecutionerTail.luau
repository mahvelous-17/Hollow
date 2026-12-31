--!nonstrict
--[[
	Executioner: one armoured scorpion tail and the light carapace that grows with it.
	Client only, for every character in this form. Same calls as LanternWings.

	The spine is 11 points in the space of the tail's root on the back. Each state (High Guard, a
	strike, the block) says where they are, and the plates are laid along a curve through them:
	14 plates to point 8, then the stinger to point 11.

	Meshes: ReplicatedStorage.Hollow.Combat.ExecutionerKit. The armour meshes are optional; a plate
	whose mesh is not there is left out.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Block = require(Shared:WaitForChild("Block"))
local ExecutionerMoves = require(Shared:WaitForChild("ExecutionerMoves"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Poses = require(Shared:WaitForChild("Poses"))
local ExecutionerFX = require(script.Parent:WaitForChild("ExecutionerFX"))
local Tendrils = require(script.Parent:WaitForChild("Tendrils"))

local Executioner = {}

local V = Vector3.new
local COUNT = 14
local BLADE = 7 -- samples along the stinger
local ORDER = { "Nape", "Carina", "Scythe", "Mantle", "Scythe", "Mantle", "Carina", "Mantle", "Scythe", "Mantle", "Scythe", "Carina", "Carina", "Nape" }
local BASIS = CFrame.Angles(0, math.pi, 0) -- the imported meshes point along +Z

local AGE_FULL = MarrowLash.DRAW_TIME
local AWAY_SPEED = 1.7
local HURRY = 3 -- switching to another form
local COLD_SPEED = 6 -- an NPC that attacks before its tail is out

-- A strike, after Myriad: it starts from wherever the tail is, runs down it like a whip, carries through
-- past the target, and comes home in its own time, the root first. The next strike may cut in anywhere.
local STRIKE_BLEND = 0.1 -- seconds from the pose on screen onto the path
local CARRY_THROUGH = 0.06 -- seconds of path the point still travels after settleAt, slowing to a stop
local WHIP = 0.05 -- the root of the tail goes this long before the stinger
local HOLD, HOLD_THRUST, HOLD_HEAVY = 0.06, 0.12, 0.2 -- how long it stays out
local RECOVER, RECOVER_HEAVY = 0.46, 0.62 -- the way home, per point
local RECOVER_STAGGER = 0.14 -- the stinger leaves this much later than the root
local RECOVER_RISE = 1.6 -- studs it lifts on the way, over the shoulder and not through it
-- turning: how fast each point catches up with the body's heading (rad/s), at the root and at the stinger
local TURN_RATE_ROOT, TURN_RATE_TIP = 30, 13
local TURN_LAG_MAX = math.rad(40)
local TORSO_SHARE = 0.35 -- how much of the chest's twist and lean the raised tail follows

-- High Guard: a tall arch, the stinger in profile above the shoulder.
local GUARD = {
	V(0, 0, 0), V(0.75, -0.35, 0.75), V(2.2, -0.35, 1.15), V(3.5, 0.55, 1.05),
	V(4.25, 2.2, 0.75), V(4.35, 4.35, 0.45), V(3.75, 6.25, 0.2), V(2.55, 7.35, 0),
	V(1, 7.55, -0.25), V(-0.45, 6.85, -0.7), V(-1.25, 5.35, -1.5),
}

-- Without a texture, flat plastic turns grey under a lamp. These built-in grains stay dark there.
local SKIN = {
	Plate = { Enum.Material.Leather, Color3.fromRGB(34, 28, 31) },
	Spike = { Enum.Material.Leather, Color3.fromRGB(30, 23, 26) },
	Sting = { Enum.Material.Wood, Color3.fromRGB(32, 25, 28) },
	Joint = { Enum.Material.Sandstone, Color3.fromRGB(46, 5, 11) },
	Rim = { Enum.Material.Sandstone, Color3.fromRGB(70, 5, 14) },
}
-- { day, night } tint over the painted maps, by surface or by part. The blade is lifted most, so its red leads.
local rgb = Color3.fromRGB
local TEXTURED = {
	Plate = { rgb(200, 199, 202), rgb(250, 249, 252) },
	Spike = { rgb(178, 174, 176), rgb(214, 208, 210) },
	Sting = { rgb(200, 196, 198), rgb(236, 230, 232) },
	BarbR = { rgb(190, 186, 188), rgb(224, 218, 220) },
	BarbL = { rgb(190, 186, 188), rgb(224, 218, 220) },
	Joint = { rgb(214, 200, 200), rgb(255, 240, 240) },
	Pauldron = { rgb(196, 195, 198), rgb(226, 224, 228) },
	Tasset = { rgb(196, 195, 198), rgb(226, 224, 228) },
	Vambrace = { rgb(196, 195, 198), rgb(226, 224, 228) },
	Vertebra = { rgb(168, 164, 166), rgb(190, 186, 188) },
	Rib = { rgb(168, 164, 166), rgb(190, 186, 188) },
	Shard = { rgb(168, 164, 166), rgb(190, 186, 188) },
}
-- the spinal parts wear the horn surface, whose veins are drawn brighter
local QUIET = { Vertebra = 0.5, Rib = 0.5, Shard = 0.5 }
-- no two plates grew alike: a small step in value and warmth, the same for every player
local function pigment(tone, n)
	local k = 0.9 + 0.1 * math.sin(n * 2.4)
	local w = 0.03 * math.sin(n * 4.1 + 1)
	local out = {}
	for i, c in TEXTURED[tone] do
		out[i] = Color3.new(c.R * k, c.G * (k - w), c.B * (k - w))
	end
	return out
end
local SEAM = Color3.fromRGB(84, 3, 12) -- the stinger's edge, still and in a strike
local SEAM_HOT = Color3.fromRGB(160, 11, 21)
-- strength of the seams painted into the plates' own glow map
local ENERGY = { still = 20, pulse = 22, strike = 60, spike = 9, sting = 22, flesh = 14, body = 18, edge = 34 }

-- Armour: mesh, limb, place on the limb, turn in degrees, size. They come out in this order.
local LIMB_SIZE = {
	UpperTorso = V(1.4, 1.68, 0.85),
	LowerTorso = V(1.4, 0.42, 0.85),
	RightUpperArm = V(0.7, 1.23, 0.85),
	LeftUpperArm = V(0.7, 1.23, 0.85),
	RightLowerArm = V(0.7, 1.1, 0.85),
	LeftLowerArm = V(0.7, 1.1, 0.85),
}
local ARMOR = {
	{ "Vertebra", "UpperTorso", V(0, 0.8, 0.5), V(0, 0, 0), 1 },
	{ "Vertebra", "UpperTorso", V(0, 0.5, 0.5), V(0, 0, 0), 1 },
	{ "Vertebra", "UpperTorso", V(0, 0.12, 0.5), V(0, 0, 0), 0.92 },
	{ "Vertebra", "UpperTorso", V(0, -0.24, 0.5), V(0, 0, 0), 0.84 },
	{ "Rib", "UpperTorso", V(0.04, 0.5, 0), V(0, 0, -15), 1 },
	{ "Rib", "UpperTorso", V(-0.04, 0.45, 0), V(0, 0, 195), 1 },
	{ "Rib", "UpperTorso", V(0.04, 0.16, 0), V(0, 0, -13), 0.98 },
	{ "Rib", "UpperTorso", V(-0.04, 0.11, 0), V(0, 0, 193), 0.98 },
	{ "Rib", "UpperTorso", V(0.04, -0.18, 0), V(0, 0, -11), 0.95 },
	{ "Pauldron", "RightUpperArm", V(-0.16, 0.8, 0), V(0, 90, 0), 1 },
	{ "Pauldron", "LeftUpperArm", V(0.12, 0.76, 0), V(0, -90, 0), 0.92 },
	{ "Pauldron", "RightUpperArm", V(-0.08, 0.5, 0), V(0, 90, 0), 0.9 },
	{ "Tasset", "UpperTorso", V(0.5, 0.74, -0.52), V(0, 180, -38), 0.86 },
	{ "Tasset", "UpperTorso", V(-0.48, 0.72, -0.52), V(0, 180, 36), 0.74 },
	{ "Vertebra", "UpperTorso", V(0.02, 0.4, -0.49), V(0, 180, 0), 0.72 },
	{ "Vertebra", "UpperTorso", V(0.02, 0.12, -0.48), V(0, 180, 0), 0.6 },
	{ "Shard", "UpperTorso", V(0.46, 0.1, -0.47), V(0, 180, -30), 0.95 },
	{ "Shard", "UpperTorso", V(-0.44, 0.14, -0.47), V(0, 180, 28), 0.72 },
	{ "Tasset", "LowerTorso", V(0.76, 0.26, 0.05), V(0, 82, 0), 1 },
	{ "Tasset", "LowerTorso", V(-0.76, 0.24, 0.05), V(0, -82, 0), 0.9 },
	{ "Vambrace", "RightLowerArm", V(0.56, 0.54, 0), V(0, 90, 0), 1 },
	{ "Vambrace", "LeftLowerArm", V(-0.54, 0.48, 0), V(0, -90, 0), 0.9 },
}
-- from the root of each mesh to its middle
local PIVOT = {
	Pauldron = V(0, -0.4118, 0.4046),
	Vertebra = V(0, -0.3336, 0.0345),
	Vambrace = V(0, -0.5013, -0.0805),
	Tasset = V(0, -0.4794, 0.0671),
	Shard = V(0, -0.3248, 0.0273),
	Rib = V(0.435, 0, 0.0507),
}
-- Until an armour mesh is in the kit, a tail plate stands in for it: hung point down, back outward.
local STAND_IN = { Pauldron = "Mantle", Vertebra = "Nape", Vambrace = "Scythe", Tasset = "Scythe", Shard = "Carina", Rib = "Fang" }
local HANG = CFrame.fromMatrix(Vector3.zero, V(1, 0, 0), V(0, 0, 1), V(0, -1, 0))
local TURNED = CFrame.Angles(0, math.pi, 0) -- the importer turned the armour meshes half way round
local WRAP = CFrame.fromMatrix(Vector3.zero, V(-1, 0, 0), V(0, 1, 0), V(0, 0, -1))
local ARMOR_SIZE = {
	Pauldron = V(1.3143, 1.0029, 0.8092),
	Vertebra = V(0.66, 0.6713, 0.299),
	Vambrace = V(0.9, 1.0514, 0.3784),
	Tasset = V(0.76, 0.9939, 0.2865),
	Shard = V(0.38, 0.6641, 0.1914),
	Rib = V(0.8311, 0.332, 1.1087),
}
local PLATE_FIRST, PLATE_STEP, PLATE_TIME = 0.35, 0.045, 0.28

local rigs = {}
local fxFolder
local onGrow
local warned = false
local bulkParts, bulkCFrames = {}, {}

local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--- Out past its size and back: a plate snapping into place.
local function snap(x)
	x = math.clamp(x, 0, 1) - 1
	return 1 + 2.4 * x ^ 3 + 1.4 * x ^ 2
end

local function nightness()
	local hour = Lighting.ClockTime
	return math.clamp(math.max((hour - 17) / 1.5, (6.5 - hour) / 1.5), 0, 1)
end

-- ------------------------------------------------------------------ building
local function getRig(model)
	if rigs[model] then
		return rigs[model]
	end
	local kit = Shared:FindFirstChild("ExecutionerKit")
	if not kit or not kit:FindFirstChild("Fang") or not kit:FindFirstChild("Sinew") or not kit:FindFirstChild("Mantle") then
		if not warned then
			warned = true
			warn("[Hollow] ExecutionerKit meshes missing; Executioner has no tail to show")
		end
		return nil
	end
	local folder = Instance.new("Model")
	folder.Name = "Executioner_" .. model.Name
	local rig = {
		folder = folder, toned = {}, shade = -1, sizes = {}, plates = {}, armor = {}, limbs = {},
		isPlayer = Players:GetPlayerFromCharacter(model) ~= nil,
		wantOut = false, predictedUntil = 0, hurry = false, age = 0, stage = 0,
		blocking = false, wrap = 0, shudderAt = -math.huge,
		strike = nil, grip = 0, lag = table.create(11, 0), lagVel = table.create(11, 0), shown = nil, from = nil, fromAt = 0, fromTime = 0.1,
		drag = Vector3.zero, heat = 0, phase = math.random() * 10, tip = nil,
	}
	local grown = 0
	local membrane = kit.Sinew:FindFirstChildOfClass("SurfaceAppearance")
	local function clone(kind, name, tone)
		grown += 1
		local o = kit:FindFirstChild(kind):Clone()
		o.Name = name
		local surface = o:FindFirstChildOfClass("SurfaceAppearance")
		if not tone then
			o:ClearAllChildren()
			o.Material = Enum.Material.Neon
			o.Color = SEAM
		elseif tone == "Rim" then
			o:ClearAllChildren()
			o.Material, o.Color = SKIN.Rim[1], SKIN.Rim[2]
			if membrane then
				surface = membrane:Clone()
				surface.EmissiveStrength = 0
				surface.Parent = o
				rig.toned[surface] = pigment("Joint", grown)
			end
		elseif surface then
			local part = name:match("^%a+")
			rig.toned[surface] = pigment(if TEXTURED[part] then part else tone, grown)
			surface.EmissiveStrength = if tone == "Joint" then ENERGY.flesh elseif tone == "Plate" then ENERGY.still elseif tone == "Sting" then ENERGY.sting else ENERGY.spike
		else
			o.Material, o.Color = SKIN[tone][1], SKIN[tone][2]
		end
		o.Transparency = 1
		o.Parent = folder
		return o
	end
	for i = 1, COUNT do
		local set = { joint = clone("Sinew", "Joint" .. i, "Joint"), ember = clone("Sinew", "Ember" .. i, "Rim"), scute = clone(ORDER[i], "Scute" .. i, "Plate"), rim = clone(ORDER[i], "Rim" .. i, "Rim") }
		-- a crest on every other plate, flank spikes between
		if i > 1 and i % 2 == 0 then
			set.crest = clone("Fang", "Crest" .. i, "Spike")
		elseif i > 1 then
			set.right = clone("Fang", "ThornR" .. i, "Spike")
			set.left = clone("Fang", "ThornL" .. i, "Spike")
		end
		set.skin = set.scute:FindFirstChildOfClass("SurfaceAppearance")
		for _, o in { set.crest or false, set.right or false, set.left or false } do
			local skin = o and o:FindFirstChildOfClass("SurfaceAppearance")
			if skin then
				skin.EmissiveStrength = ENERGY.spike
			end
		end
		rig.plates[i] = set
	end
	rig.fang = clone("Fang", "Stinger", "Sting")
	rig.fangSkin = rig.fang:FindFirstChildOfClass("SurfaceAppearance")
	rig.edge = clone("Fang", "StingerEdge")
	local horn = kit.Fang:FindFirstChildOfClass("SurfaceAppearance")
	if horn then
		rig.edgeSkin = horn:Clone()
		rig.edgeSkin.EmissiveStrength = ENERGY.edge
		rig.toned[rig.edgeSkin] = { rgb(228, 220, 220), rgb(240, 232, 232) }
	end
	rig.barbs = { clone("Fang", "BarbR", "Sting"), clone("Fang", "BarbL", "Sting") }
	local lamp = Instance.new("PointLight")
	lamp.Name = "Glow"
	lamp.Color = Color3.fromRGB(170, 24, 20)
	lamp.Range = 11
	lamp.Brightness = 0
	lamp.Parent = rig.fang
	rig.lamp = lamp
	for i, a in ARMOR do
		local kind = a[1]
		if kit:FindFirstChild(kind) then
			local o = clone(kind, kind .. i, "Plate")
			rig.armor[i] = { part = o, size = o.Size, basis = TURNED, glow = QUIET[kind] }
		else
			local s = ARMOR_SIZE[kind]
			local rib = kind == "Rib"
			rig.armor[i] = {
				part = clone(STAND_IN[kind], kind .. i, "Plate"),
				rim = clone(STAND_IN[kind], kind .. "Rim" .. i, "Rim"),
				basis = if rib then WRAP else HANG,
				size = if rib then s else V(s.X, s.Z * 1.25, s.Y * 1.15),
			}
		end
	end
	rigs[model] = rig
	return rig
end

-- ------------------------------------------------------------------ the spine
--- `n` even steps along a Catmull-Rom curve through nodes[first..last].
local function arc(nodes, first, last, n, out)
	local p, dist = { nodes[first] }, { 0 }
	for i = first, last - 1 do
		local a, b, c, d = nodes[math.max(1, i - 1)], nodes[i], nodes[i + 1], nodes[math.min(#nodes, i + 2)]
		local e, f, g = c - a, 2 * a - 5 * b + 4 * c - d, 3 * b - a - 3 * c + d
		for j = 1, 8 do
			local u = j / 8
			local v = b + (0.5 * u) * (e + u * (f + u * g))
			dist[#dist + 1] = dist[#dist] + (v - p[#p]).Magnitude
			p[#p + 1] = v
		end
	end
	local k = 2
	if #out == 0 then
		out[1] = p[1]
	end
	for i = 1, n do
		local at = dist[#dist] * i / n
		while k < #p and dist[k] < at do
			k += 1
		end
		out[#out + 1] = p[k - 1]:Lerp(p[k], (at - dist[k - 1]) / math.max(1e-5, dist[k] - dist[k - 1]))
	end
end

local function guardNodes(rig, clock, scale, grow, drag)
	local t = clock + rig.phase
	local breath = math.sin(t * 1.59)
	local lean = 0.5 + 0.5 * math.sin(t * 0.89 + 0.55 * math.sin(t * 0.83))
	local reach = 0.08 + 0.92 * grow
	local nodes = {}
	for i, v in GUARD do
		local w = (i - 1) / 10
		local drift = V(0.14 * math.sin(t * 1.59 - w * 2.4), 0.13 * breath - 0.27 * w ^ 3 * lean ^ 4, -0.49 * w ^ 3 * lean ^ 4) * w
		local p = (v + drift) * scale + drag * w * w
		nodes[i] = (p + V(0, -0.25 * (1 - grow) * p.Y, 0.42 * (1 - grow) * p.Y)) * reach
	end
	return nodes
end

--- The block: one and a half turns round the body, the stinger poised in front.
local function blockNodes(rig, base, root, clock)
	local squeeze = Block.squeeze(clock, rig.shudderAt)
	local nodes = { Vector3.zero }
	for i = 2, 11 do
		local u = (i - 1) / 10
		local a = u * math.pi * 3
		local r = (2.35 + 0.5 * math.max(u - 0.8, 0) * 5) * squeeze
		local p = V(math.sin(a) * r, -1.5 + 3.6 * u, math.cos(a) * r)
		nodes[i] = base:PointToObjectSpace(root.CFrame * p)
	end
	return nodes
end

--- Time along the path: real time up to settleAt, then slowing to a stop CARRY_THROUGH further on.
local function pathTime(move, lt)
	local settle = move.settleAt or move.hitAt
	local past = lt - settle
	return if past <= 0 then lt else settle + CARRY_THROUGH * (1 - math.exp(-past / CARRY_THROUGH))
end

--- Where the tail is `lt` seconds into a move: over one shoulder, then out to the point's path.
local function strikeShape(strike, lt, base, root, scale)
	local move, path = strike.move, strike.path
	local function at(t)
		return base:PointToObjectSpace(root.CFrame * Tendrils.samplePath(path, pathTime(move, t)))
	end
	local tip, contact = at(lt), at(move.hitAt)
	local side = strike.side
	local gate = V(1.75 * side, 1.55, -0.1) * scale
	local out = tip - gate
	local far = math.max(out.Magnitude, 0.1)

	-- drawn back it aims at the spot it will hit, then it points the way it flies
	local dir = out / far
	local toward = contact - tip
	local x = smooth(lt / move.hitAt) ^ 2
	if lt < move.hitAt and toward.Magnitude > 0.5 then
		-- a thrust stays on its line: its point passes close by the shoulder, where `dir` would flip over
		dir = if strike.thrust then toward.Unit else (toward.Unit * (1 - x) + dir * x).Unit
	end
	-- it leans into its flight, and out of that again once it has landed: never in one frame
	local fly = at(lt + 0.012) - at(lt - 0.012)
	x *= 1 - smooth((lt - move.hitAt) / 0.12)
	dir = (dir + fly * (0.45 * x / math.max(fly.Magnitude, 0.4))).Unit

	local slack = math.clamp(1 - far / 19, 0, 1)
	local blade = if strike.thrust then 5 * scale else math.min(5 * scale, 1.5 + far * 0.5)
	local neck = tip - dir * blade
	local front = smooth(-tip.Z / 4)
	local lift = if strike.low then -2.5 else 3
	local c1 = gate + (neck - gate) * 0.3 + V(if strike.low then 2.5 * slack * side else 0, lift * slack, -2.5 * front * slack)
	local c2 = neck - dir * far * 0.22
	local nodes = { Vector3.zero, V(1 * side, 0.25, 0.85) * scale, V(1.7 * side, 1.05, 0.55) * scale, gate }
	for i = 1, 3 do
		local u = i / 4
		local k = 1 - u
		nodes[4 + i] = k ^ 3 * gate + 3 * k * k * u * c1 + 3 * k * u * u * c2 + u ^ 3 * neck
	end
	nodes[8] = neck
	nodes[9] = neck:Lerp(tip, 1 / 3)
	nodes[10] = neck:Lerp(tip, 2 / 3)
	nodes[11] = tip
	return nodes
end

--- The same with the blow running down it: the middle of the tail is ahead of the stinger in time.
local function strikeNodes(strike, lt, base, root, scale)
	local nodes = strikeShape(strike, lt, base, root, scale)
	for i = 5, 7 do
		nodes[i] = strikeShape(strike, lt + WHIP * (8 - i) / 4, base, root, scale)[i]
	end
	return nodes
end

--- Seconds a move stays out, and seconds each point takes to come home.
local function recovery(strike)
	local move = strike.move
	if move.heavy then
		return HOLD_HEAVY, RECOVER_HEAVY
	end
	return if strike.thrust then HOLD_THRUST else HOLD, RECOVER
end

--- How far point `i` is on its way home. The stinger (8 to 11) is one piece.
local function homeAt(strike, lt, i)
	local hold, recover = recovery(strike)
	local u = math.min(i - 1, 7) / 7
	return smooth((lt - (strike.move.settleAt or strike.move.hitAt) - hold - RECOVER_STAGGER * u) / recover)
end

--- Halfway between two poses the stinger has turned, not shrunk. Changes `nodes`, which lie x of the way from a to b.
local function swingBlade(nodes, a, b, x)
	local from, to = a[11] - a[8], b[11] - b[8]
	local way = from.Unit:Lerp(to.Unit, x)
	if x > 0 and x < 1 and way.Magnitude > 0.05 then
		local fix = nodes[8] + way.Unit * (from.Magnitude + (to.Magnitude - from.Magnitude) * x) - nodes[11]
		for i = 9, 11 do
			nodes[i] += fix * (i - 8) / 3
		end
	end
	return nodes
end

--- From the strike back to the guard, root first, the stinger swinging round whole.
local function bringHome(strike, lt, out, guard)
	local nodes = {}
	for i = 1, 11 do
		local x = homeAt(strike, lt, i)
		nodes[i] = out[i]:Lerp(guard[i], x) + V(0, RECOVER_RISE * math.min(i - 1, 7) / 7 * math.sin(math.pi * x), 0)
	end
	return swingBlade(nodes, out, guard, homeAt(strike, lt, 8))
end

local function blend(a, b, x)
	if x <= 0 then
		return a
	elseif x >= 1 then
		return b
	end
	local out = {}
	for i, p in a do
		out[i] = p:Lerp(b[i], x)
	end
	return swingBlade(out, a, b, x)
end

--- Leave the pose on screen over `duration`, so nothing snaps.
local function handOff(rig, duration)
	if rig.shown then
		rig.from, rig.fromAt, rig.fromTime = rig.shown, os.clock(), duration
	end
end

-- ------------------------------------------------------------------ drawing
local function put(rig, o, cf, size, appear)
	local hidden = appear <= 0.025
	local transparency = if hidden then 1 else 1 - smooth(appear * 2)
	if o.Transparency ~= transparency then
		o.Transparency = transparency
	end
	if hidden then
		return
	end
	local last = rig.sizes[o]
	if not last or (last - size).Magnitude > 0.012 * last.Magnitude then
		rig.sizes[o] = size
		o.Size = size:Max(V(0.01, 0.01, 0.01))
	end
	bulkParts[#bulkParts + 1] = o
	bulkCFrames[#bulkCFrames + 1] = cf
end

local function drawTail(rig, nodes, base, scale, clock, coil)
	local phase = math.clamp((rig.age - 0.25) / 1.1, 0, 1)
	local path = {}
	arc(nodes, 1, 8, COUNT, path)
	arc(nodes, 8, 11, BLADE, path)
	if coil > 0 then -- the low coil before Puncture: a spring that straightens out
		for i = 2, COUNT do
			local u = (i - 1) / COUNT
			local r = 1.25 * coil * math.sin(math.pi * u)
			local a = u * math.pi * 4
			path[i] += V(math.cos(a) * r, math.sin(a) * r, 0)
		end
	end
	local axis, side = Vector3.zAxis, Vector3.xAxis
	local span = #path - 2
	for i = 1, COUNT do
		local a, b = path[i], path[i + 1]
		local d = b - a
		local l = math.max(d.Magnitude, 0.01)
		local t = if d.Magnitude > 1e-3 then d.Unit else -Vector3.zAxis
		local across = t:Cross(axis)
		side = if across.Magnitude > 1e-3 then across.Unit else side
		axis = side:Cross(t).Unit
		local roll = 0.095 * math.sin(i * 0.75 + clock * 0.81)
		local frame = base * CFrame.fromMatrix(a, side, axis, -t) * CFrame.Angles(0, 0, roll)
		local appear = smooth((phase - 0.54 * (i - 1) / span) / 0.46)
		local r = (0.3 + 0.27 * math.sin(math.pi * ((i - 1) / COUNT) ^ 0.78) ^ 0.88) * scale * appear
		local function place(o, x, y, h, size, tilt)
			local cf = frame * CFrame.new(x, y, -h * l)
			put(rig, o, (if tilt then cf * tilt else cf) * BASIS, size, appear)
		end
		local p = rig.plates[i]
		place(p.joint, 0, 0, 0.49, V(1.66 * r, 1.56 * r, l * 1.66))
		place(p.ember, 0, 0, 0.07, V(1.94 * r, 1.84 * r, l * 0.105), CFrame.Angles(0, 0.16, 0))
		place(p.scute, 0, 0, 0.54, V(2.53 * r, 2.24 * r, l * 1.62))
		-- a wider, thinner twin: a glowing line round the plate's edge
		place(p.rim, 0, 0, 0.55, V(2.555 * r, 0.95 * r, l * 1.62))
		local long = (if i % 4 < 2 then 1.2 else 0.92) * (1 + 0.25 * i / COUNT)
		if p.crest then
			place(p.crest, 0, 1.5 * r, 0.8, V(1.35 * r, 0.9 * r, 3.5 * r * long), CFrame.Angles(0.62, 0, 0))
		elseif p.right then
			place(p.right, 1.4 * r, 0.15 * r, 0.8, V(1.1 * r, 0.75 * r, 2.9 * r * long), CFrame.Angles(0, -0.52, 0))
			place(p.left, -1.3 * r, 0.15 * r, 0.8, V(0.95 * r, 0.7 * r, 2.1 * r * long), CFrame.Angles(0, 0.52, 0))
		end
	end

	-- the stinger: one rigid blade between point 8 and the tip
	local start, tip = path[COUNT + 1], path[#path]
	local aim = tip - start
	aim = if aim.Magnitude > 1e-3 then aim.Unit else -Vector3.zAxis
	local across = aim:Cross(axis)
	across = if across.Magnitude > 1e-3 then across.Unit else side
	local growth = smooth((phase - 0.54 * COUNT / span) / (1 - 0.54 * COUNT / span))
	local finish = start:Lerp(tip, growth)
	local radius = scale * growth
	local frame = base * CFrame.fromMatrix((start + finish) * 0.5 + across * 0.3 * radius, across, across:Cross(aim).Unit, -aim) * CFrame.Angles(0, -0.09, 0) * BASIS
	local length = (finish - start).Magnitude
	put(rig, rig.fang, frame, V(2.75 * radius, 1.7 * radius, length * 1.2), growth)
	-- a thinner, wider twin: only its crimson edge shows past the blade
	put(rig, rig.edge, frame, V(2.83 * radius, 0.6 * radius, length * 1.215), growth)
	local root = base * CFrame.fromMatrix(start, across, across:Cross(aim).Unit, -aim)
	for k, barb in rig.barbs do
		local s = if k == 1 then 1 else -1
		put(rig, barb, root * CFrame.Angles(0, -0.62 * s, 0) * CFrame.new(0.5 * s * radius, 0, -length * 0.2) * CFrame.Angles(0, 0, if k == 1 then 0 else math.pi) * BASIS, V(1.1 * radius, 0.85 * radius, length * 0.55), growth)
	end
	rig.tip = base * finish
	rig.spine, rig.base = path, base
end

local function drawArmor(rig, model)
	for i, plate in rig.armor do
		local kind, limbName, pos, turn, size = table.unpack(ARMOR[i])
		local limb = rig.limbs[limbName]
		if not limb or limb.Parent ~= model then
			limb = model:FindFirstChild(limbName)
			rig.limbs[limbName] = limb
		end
		local x = (rig.age - PLATE_FIRST - (i - 1) * PLATE_STEP) / PLATE_TIME
		if not limb or x <= 0 then
			put(rig, plate.part, CFrame.identity, plate.size, 0)
			if plate.rim then
				put(rig, plate.rim, CFrame.identity, plate.size, 0)
			end
			continue
		end
		local ratio = limb.Size / LIMB_SIZE[limbName]
		local fit = size * (ratio.X + ratio.Y + ratio.Z) / 3 * snap(x)
		local cf = limb.CFrame * CFrame.new(pos * ratio) * CFrame.fromEulerAnglesYXZ(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z)) * CFrame.new(PIVOT[kind] * fit)
		cf *= plate.basis
		if plate.rim then
			put(rig, plate.rim, cf, plate.size * V(1, 0.3, 0.99) * math.max(fit, 0.02), math.min(x * 4, 1))
		end
		put(rig, plate.part, cf, plate.size * math.max(fit, 0.02), math.min(x * 4, 1))
	end
end

-- ------------------------------------------------------------------ every frame
local lastClock = os.clock()
local function updateRig(model, rig, clock, dt, night)
	local root = model:FindFirstChild("HumanoidRootPart")
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	local hum = model:FindFirstChildOfClass("Humanoid")
	local strike = rig.strike
	local lt = 0
	if strike then
		Tendrils.advanceHitstop(strike, clock, dt)
		lt = clock - strike.start - strike.frozenFor
		rig.lt = lt
		if lt > strike.move.hitAt and homeAt(strike, lt, 11) >= 1 then
			rig.strike, strike = nil, nil
		end
	end

	local want = hum ~= nil and hum.Health > 0 and (rig.wantOut or clock < rig.predictedUntil)
	-- As in Aristocrat: worn every frame, cleared once, so the form that comes after can set its own.
	if want then
		Poses.stance(model, "Loom")
		rig.posed = true
	elseif rig.posed then
		rig.posed = false
		Poses.stance(model, nil)
	end
	if not root or not torso then
		rig.age = 0
	else
		local back = -torso.CFrame.LookVector
		local mouth = torso.Position + back * torso.Size.Z * 0.45
		if want then
			rig.hurry = false
			local quick = strike ~= nil and not rig.isPlayer
			rig.age = math.min(rig.age + dt * (if quick then COLD_SPEED else 1), AGE_FULL)
			for i, beat in { { 0, "swell" }, { 0.25, "tear" }, { 0.7, "spread" } } do
				if rig.stage < i and rig.age >= beat[1] then
					rig.stage = i
					onGrow(model, beat[2], 1, mouth, back, quick)
				end
			end
		elseif rig.age > 0 then
			if rig.stage > 0 then
				rig.stage = 0
				onGrow(model, "retract", 0, mouth, back, false)
			end
			rig.age = math.max(rig.age - dt * AWAY_SPEED * (if rig.hurry then HURRY else 1), 0)
		end
	end
	if rig.age <= 0 or not root or not torso then
		rig.folder.Parent = nil
		rig.shown, rig.from, rig.tip, rig.spine, rig.yaw = nil, nil, nil, nil, nil
		return
	end
	if not rig.folder.Parent then
		rig.folder.Parent = fxFolder
	end

	if math.abs(night - rig.shade) > 0.01 then
		rig.shade = night
		for o, pair in rig.toned do
			o.Color = pair[1]:Lerp(pair[2], night)
		end
	end
	local heat = if strike then smooth(lt / 0.1) * (1 - smooth((lt - strike.move.hitAt) / 0.25)) else 0
	-- energy travels in the painted seams: a slow pulse at rest, and in a strike one surge that reaches
	-- the stinger as it lands
	rig.heat += (heat - rig.heat) * (1 - math.exp(-dt * 30))
	local surge = if strike then lt / strike.move.hitAt * 1.1 else -1
	-- brighter toward the stinger
	local function energy(u)
		local wave = math.max(0, math.cos((clock * 0.35 + rig.phase - u * 0.6) * math.pi * 2)) ^ 4
		local d = u - surge
		local band = if not strike then 0 elseif d > 0 then math.exp(-(d * 7) ^ 2) else math.exp(-(d * 2.6) ^ 2)
		return ENERGY.still * (0.6 + 0.9 * u) + ENERGY.pulse * wave * (1 - rig.heat) + ENERGY.strike * rig.heat * band, math.max(0.35 * wave, rig.heat * band)
	end
	for i, p in rig.plates do
		local e = math.floor(energy(i / 18) + 0.5)
		if p.skin and p.lit ~= e then
			p.lit = e
			p.skin.EmissiveStrength = e
		end
	end
	-- the body armour breathes with the root of the tail
	local breath = math.floor((ENERGY.body + 0.5 * (energy(0) - 0.6 * ENERGY.still)) * 2 + 0.5) / 2
	if rig.bodyLit ~= breath then
		rig.bodyLit = breath
		for _, plate in rig.armor do
			local skin = plate.part:FindFirstChildOfClass("SurfaceAppearance")
			if skin then
				skin.EmissiveStrength = breath * (plate.glow or 1)
			end
		end
	end
	local _, tipHeat = energy(1)
	local sting = math.floor(ENERGY.sting * (1 + 1.2 * tipHeat) + 0.5)
	if rig.fangSkin and rig.stingLit ~= sting then
		rig.stingLit = sting
		rig.fangSkin.EmissiveStrength = sting
	end
	-- the outer edge turns to solid light while a strike's surge is in it
	local hot = rig.heat > 0.05 and tipHeat > 0.4
	if rig.edgeSkin and rig.edgeHot ~= hot then
		rig.edgeHot = hot
		rig.edgeSkin.Parent = if hot then nil else rig.edge
	end
	rig.edge.Color = SEAM:Lerp(SEAM_HOT, tipHeat)
	rig.lamp.Brightness = smooth(rig.age - 0.6) * (0.12 + 0.2 * night) * (1 + 0.8 * rig.heat)

	local scale = math.clamp(torso.Size.X / 2, 0.88, 1.16)
	local base = torso.CFrame * CFrame.new(0, -0.06 * torso.Size.Y, 0.42 * torso.Size.Z)
	local speed = root.AssemblyLinearVelocity
	local pull = if speed.Magnitude > 4 then -speed.Unit * math.min(speed.Magnitude * 0.045, 2.4) else Vector3.zero
	rig.drag = rig.drag:Lerp(pull, 1 - math.exp(-dt * 7))

	local held = rig.blocking and not strike
	rig.wrap = math.clamp(rig.wrap + dt * (if held then 1 / Block.CLOSE_TIME else -1 / (if strike then 0.1 else Block.OPEN_TIME)), 0, 1)
	-- raised, the tail hangs on the hips and only leans with the chest: a twist of the body does not throw it
	local calm = CFrame.new(base.Position) * root.CFrame.Rotation:Lerp(torso.CFrame.Rotation, TORSO_SHARE)
	local nodes = guardNodes(rig, clock, scale, smooth((rig.age - 0.25) / 1.1), calm:VectorToObjectSpace(rig.drag))
	local settle = base:ToObjectSpace(calm)
	for i, p in nodes do
		nodes[i] = p:Lerp(settle * p, math.min((i - 1) / 4, 1))
	end
	if rig.wrap > 0 then
		nodes = blend(nodes, blockNodes(rig, base, root, clock), smooth(rig.wrap))
	end
	local coil = 0
	if strike and strike.path then
		nodes = bringHome(strike, lt, strikeNodes(strike, lt, base, root, scale), nodes)
		if strike.low then
			coil = smooth(lt / 0.13) * (1 - smooth((lt - 0.17) / 0.09))
		end
	end
	if rig.from then
		local x = (clock - rig.fromAt) / rig.fromTime
		if x >= 1 then
			rig.from = nil
		else
			nodes = blend(rig.from, nodes, smooth(x))
		end
	end
	rig.shown = nodes
	-- turning: each point trails the body's heading, further out the later. A striking tail stays on target
	local look = root.CFrame.LookVector
	local turned = 0
	if math.abs(look.Y) < 0.9 then
		local yaw = math.atan2(-look.X, -look.Z)
		turned = if rig.yaw then (yaw - rig.yaw + math.pi) % (2 * math.pi) - math.pi else 0
		rig.yaw = yaw
	end
	local grip = if strike then smooth(lt / STRIKE_BLEND) * (1 - homeAt(strike, lt, 5)) else rig.wrap
	rig.grip += (grip - rig.grip) * (1 - math.exp(-dt * 25))
	local up = base:VectorToObjectSpace(Vector3.yAxis)
	local laid = { nodes[1] }
	for i = 2, 11 do
		-- an exact critically damped step: the same at any frame rate, and it cannot ring
		local rate = TURN_RATE_ROOT + (TURN_RATE_TIP - TURN_RATE_ROOT) * math.min(i - 2, 6) / 6
		local x, v = rig.lag[i] - turned, rig.lagVel[i]
		local k = (v + rate * x) * dt
		local decay = math.exp(-rate * dt)
		x = (x + k) * decay
		rig.lag[i], rig.lagVel[i] = x, (v - rate * k) * decay
		local back = TURN_LAG_MAX * math.tanh(x / TURN_LAG_MAX) * (1 - rig.grip)
		laid[i] = if math.abs(back) > 1e-3 then CFrame.fromAxisAngle(up, back) * nodes[i] else nodes[i]
	end
	nodes = laid
	drawTail(rig, nodes, base, scale, clock, coil)
	drawArmor(rig, model)
end

local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	lastClock = clock
	if not next(rigs) then
		return
	end
	local night = nightness()
	table.clear(bulkParts)
	table.clear(bulkCFrames)
	for model, rig in rigs do
		if model.Parent then
			updateRig(model, rig, clock, dt, night)
		else
			rig.folder:Destroy()
			rigs[model] = nil
		end
	end
	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- ------------------------------------------------------------------ API
function Executioner.init(folder, growCallback)
	fxFolder = folder
	onGrow = growCallback
	RunService:BindToRenderStep("HollowExecutioner", Enum.RenderPriority.Character.Value + 4, step)
	ExecutionerFX.init(folder)
	task.spawn(ExecutionerFX.prepare)
	task.spawn(function()
		local kit = Shared:WaitForChild("ExecutionerKit", 20)
		if kit then
			pcall(function()
				game:GetService("ContentProvider"):PreloadAsync(kit:GetDescendants())
			end)
		end
	end)
end

--- Server state (attribute MarrowOut) for any character in this form.
function Executioner.setOut(model, out)
	local rig = if out then getRig(model) else rigs[model]
	if rig then
		rig.wantOut = out
		if not out then
			if rig.strike then
				handOff(rig, 0.2)
			end
			rig.blocking, rig.predictedUntil, rig.strike = false, 0, nil
		end
	end
end

--- Put it away fast (the character switched to another form).
function Executioner.hide(model)
	local rig = rigs[model]
	if rig then
		Executioner.setOut(model, false)
		rig.hurry = true
	end
end

function Executioner.block(model, on)
	local rig = if on then getRig(model) else rigs[model]
	if rig then
		rig.blocking = on
		if on then
			if rig.strike then
				handOff(rig, 0.12)
			end
			rig.strike = nil
			rig.shudderAt = -math.huge
		end
	end
end

--- A hit landed on the closed coil.
function Executioner.shudder(model)
	local rig = rigs[model]
	if rig then
		rig.shudderAt = os.clock()
	end
end

--- What ExecutionerFX needs to hang flesh on the tail.
local function tissueSource(model, rig, strike)
	return {
		model = model,
		live = function()
			return rig.strike == strike
		end,
		-- the strike's own time, which a hit-stop holds, and where the point is meant to be then
		time = function()
			return if strike and rig.strike == strike then rig.lt else nil
		end,
		plan = function(t)
			return Tendrils.samplePath(strike.path, pathTime(strike.move, t))
		end,
		point = function(u)
			local path = rig.spine
			if not path then
				return nil
			end
			local x = u * (#path - 1)
			local i = math.min(math.floor(x) + 1, #path - 1)
			return rig.base * path[i]:Lerp(path[i + 1], x - i + 1)
		end,
	}
end

function Executioner.strike(model, moveId)
	local move = Kits.find(moveId)
	local rig = if move then getRig(model) else nil
	if not rig then
		return
	end
	local now = os.clock()
	handOff(rig, STRIKE_BLEND)
	-- from where the point is now, so one blow of a chain flows into the next
	local path = table.clone(move.tendrils.R or move.tendrils.L)
	local root = model:FindFirstChild("HumanoidRootPart")
	if rig.tip and root and rig.age >= AGE_FULL then
		path[1] = { t = path[1].t, pos = root.CFrame:PointToObjectSpace(rig.tip) }
	end
	rig.lt = 0
	rig.strike = {
		move = move,
		path = path,
		thrust = moveId == "Impale" or moveId == "Puncture",
		side = if moveId == "Reave" then -1 else 1,
		low = moveId == "Puncture",
		start = now,
		frozenFor = 0,
		freezeUntil = 0,
	}
	if not rig.isPlayer then
		rig.predictedUntil = now + MarrowLash.MARROW_LINGER
	end
	if move.harmless then
		return -- devouring: no cut to draw
	end
	ExecutionerFX.swing(tissueSource(model, rig, rig.strike), move)
end

--- A blow that reached flesh. CombatController calls it for the local player's own hit the moment it is
--- predicted, so the wound opens as the stinger lands and not once the server has answered.
function Executioner.hit(attacker, victim, pos, aim, moveId)
	local move, rig = ExecutionerMoves.Moves[moveId], rigs[attacker]
	if move and rig then
		ExecutionerFX.contact(tissueSource(attacker, rig), victim, pos, aim, move)
	end
end

--- Parried, or its owner was hit: the tail eases back from where it is.
function Executioner.deflect(model)
	local rig = rigs[model]
	if rig and rig.strike then
		handOff(rig, 0.28)
		rig.strike = nil
	end
end

function Executioner.freeze(model, duration)
	local rig = rigs[model]
	local strike = rig and rig.strike
	if strike then
		strike.freezeUntil = math.max(strike.freezeUntil, os.clock() + duration)
	end
end

--- World position of the stinger's point, for the swing trails.
function Executioner.tip(model, _side)
	local rig = rigs[model]
	return if rig and rig.age > 0 then rig.tip else nil
end

return Executioner
