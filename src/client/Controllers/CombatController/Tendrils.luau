--!strict
--[[
	Marrow tendrils renderer (client only, purely visual).

	Each character with the server attribute MarrowOut = true (or a locally
	predicted strike) grows two tendrils from the shoulder blades.

	Motion: every tendril is a verlet spring chain. Each node is pulled toward an
	animation target (a Bezier from the anchor over the shoulder to the tip that
	MarrowLash move data drives) with a stiffness that is high at the root, loose
	in the middle and firm again at the tip while striking. Inertia between
	frames gives whip lag, overshoot on recovery and trailing when the owner runs.
	A travelling wave along the targets keeps idle tendrils writhing, and a
	peristaltic swell runs down the flesh.

	Look: one smooth EditableMesh tube per tendril (12 sides x 30 rings) skinned
	every frame along a Catmull-Rom curve through the chain, with parallel-
	transport frames, a twisted rope-muscle cross-section and bellies along its
	length. It wears the procedural muscle texture and normal map from TexGen.
	Ivory bone spurs run down the spine and a bone claw caps the tip. A crimson
	outline (Highlight) keeps it readable at night and against busy signage, and
	cel-flame wisps flicker around the bone while striking.

	If EditableMesh is unavailable the same chain drives plain cylinder segments.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MarrowLash = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MarrowLash"))
local TexGen = require(script.Parent:WaitForChild("TexGen"))

local Tendrils = {}

local NODES = 14 -- physics chain
local RINGS = 30 -- render rings
local SIDES = 12
local V_REPEAT = 3.2 -- texture repeats along the tendril
local BOUND = 30 -- mesh-local bounds (studs); vertices are clamped inside
local SPURS = { 0.28, 0.42, 0.56, 0.7 }
local GROW_TIME = 0.2
local RETRACT_TIME = 0.32
local COLORS = MarrowLash.Colors
local TAU = math.pi * 2

type Side = "R" | "L"

type Arm = {
	side: Side,
	pos: { Vector3 },
	prev: { Vector3 },
	live: boolean,
	mesh: EditableMesh?,
	meshPart: MeshPart?,
	vids: { number },
	segs: { BasePart }?,
	spurs: { BasePart },
	blade: BasePart,
	trail: Trail,
	auras: { ImageLabel },
	tipVel: Vector3,
	lastTip: Vector3?,
}

type Strike = { move: MarrowLash.Move, start: number, frozenFor: number, freezeUntil: number }

type Rig = {
	model: Model,
	folder: Model,
	arms: { [Side]: Arm },
	grow: number, -- 0..1
	wantOut: boolean,
	predictedUntil: number,
	strike: Strike?,
	strikeBlend: number,
	auraUntil: number,
	phase: number,
	textured: boolean,
}

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
local onEmerge: ((Model, { Vector3 }) -> ())? = nil
local meshOk = true -- flips false once if EditableMesh fails, then segments are used

-- precomputed ring angles
local cosT, sinT = table.create(SIDES), table.create(SIDES)
for j = 1, SIDES do
	local a = (j - 1) / SIDES * TAU
	cosT[j], sinT[j] = math.cos(a), math.sin(a)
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

local function ellipsoid(name: string, color: Color3, size: Vector3): Part
	local p = part(name, color, Enum.Material.SmoothPlastic)
	p.Size = size
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- --------------------------------------------------------------- mesh
--- Builds the tube topology once; positions are written every frame.
local function buildTube(arm: Arm, folder: Model)
	local ok, err = false, "disabled"
	if meshOk then
		ok, err = pcall(function()
			local em = AssetService:CreateEditableMesh({})
			local vids = table.create(RINGS * SIDES)
			local nids = table.create(RINGS * SIDES)
			for r = 1, RINGS do
				for j = 1, SIDES do
					local vid = em:AddVertex(Vector3.zero)
					vids[(r - 1) * SIDES + j] = vid
					nids[(r - 1) * SIDES + j] = em:AddNormal() -- auto-computed, smooth
				end
			end
			local uvs = table.create(RINGS * (SIDES + 1))
			for r = 1, RINGS do
				for j = 1, SIDES + 1 do
					uvs[(r - 1) * (SIDES + 1) + j] = em:AddUV(Vector2.new((j - 1) / SIDES, (r - 1) / (RINGS - 1) * V_REPEAT))
				end
			end
			local function vi(r: number, j: number): number
				return (r - 1) * SIDES + ((j - 1) % SIDES) + 1
			end
			local function ui(r: number, j: number): number
				return uvs[(r - 1) * (SIDES + 1) + j]
			end
			for r = 1, RINGS - 1 do
				for j = 1, SIDES do
					local a, b, c, d = vi(r, j), vi(r, j + 1), vi(r + 1, j + 1), vi(r + 1, j)
					local f1 = em:AddTriangle(vids[a], vids[c], vids[b])
					em:SetFaceUVs(f1, { ui(r, j), ui(r + 1, j + 1), ui(r, j + 1) })
					em:SetFaceNormals(f1, { nids[a], nids[c], nids[b] })
					local f2 = em:AddTriangle(vids[a], vids[d], vids[c])
					em:SetFaceUVs(f2, { ui(r, j), ui(r + 1, j), ui(r + 1, j + 1) })
					em:SetFaceNormals(f2, { nids[a], nids[d], nids[c] })
				end
			end
			-- two specks at opposite corners pin the bounds so the part never rescales
			for _, s in { -1, 1 } do
				local o = Vector3.one * (BOUND * s)
				local v1 = em:AddVertex(o)
				local v2 = em:AddVertex(o + Vector3.new(0.01, 0, 0))
				local v3 = em:AddVertex(o + Vector3.new(0, 0.01, 0))
				em:AddTriangle(v1, v2, v3)
			end
			local mp = AssetService:CreateMeshPartAsync(Content.fromObject(em), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
			mp.Name = "Tendril" .. arm.side
			mp.Anchored = true
			mp.CanCollide = false
			mp.CanQuery = false
			mp.CanTouch = false
			mp.CastShadow = true
			mp.Massless = true
			mp.Material = Enum.Material.SmoothPlastic
			mp.Color = COLORS.sinew
			mp.Size = mp.MeshSize
			mp.Parent = folder
			arm.mesh = em
			arm.meshPart = mp
			arm.vids = vids
		end)
	end
	if not ok then
		if meshOk then
			warn("[Hollow] EditableMesh tendrils unavailable, using segments:", err)
		end
		meshOk = false
		local segs = {}
		for i = 1, NODES - 1 do
			local p = part("Sinew" .. i, COLORS.sinew, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
			p.Parent = folder
			segs[i] = p
		end
		arm.segs = segs
	end
end

--- Muscle texture + fibre normal map once TexGen has them.
local function applySkin(rig: Rig)
	local colour = TexGen.get("muscle")
	if not colour then
		return
	end
	local normal = TexGen.get("muscleN")
	for _, arm in rig.arms do
		local mp = arm.meshPart
		if mp then
			local ok = pcall(function()
				local sa = Instance.new("SurfaceAppearance")
				sa.ColorMapContent = colour
				if normal then
					sa.NormalMapContent = normal
				end
				sa.Parent = mp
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
	local hosts = { arm.blade, arm.spurs[2], arm.spurs[4] }
	for i, host in hosts do
		local bb = Instance.new("BillboardGui")
		bb.Name = "Wisp"
		bb.Size = UDim2.fromScale(if i == 1 then 3.2 else 2.2, if i == 1 then 3.2 else 2.2)
		bb.LightInfluence = 0
		bb.Brightness = 1.8
		bb.MaxDistance = 160
		bb.Adornee = host
		bb.Enabled = false
		bb.Parent = host
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.Size = UDim2.fromScale(1, 1)
		img.ImageTransparency = 0.15
		img.Parent = bb
		table.insert(arm.auras, img)
	end
end

local function buildArm(side: Side, folder: Model): Arm
	local spurs = {}
	for i = 1, #SPURS do
		local sp = ellipsoid("Spur" .. i, COLORS.bone, Vector3.new(0.22, 0.22, 1))
		sp.Parent = folder
		spurs[i] = sp
	end
	-- bone claw: a long ellipsoid reads as a hooked spike from every angle
	local blade = ellipsoid("Blade", COLORS.bone, Vector3.new(0.42, 0.6, 3.0))
	blade.Parent = folder

	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0, 1.1)
	a0.Parent = blade
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0, -1.3)
	a1.Parent = blade
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.16
	trail.MinLength = 0.05
	trail.FaceCamera = false
	trail.LightEmission = 0.7
	trail.LightInfluence = 0.2
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLORS.hot),
		ColorSequenceKeypoint.new(0.25, COLORS.glow),
		ColorSequenceKeypoint.new(1, COLORS.sinew),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.6, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0.3)
	trail.Enabled = false
	trail.Parent = blade

	local arm: Arm = {
		side = side,
		pos = table.create(NODES, Vector3.zero),
		prev = table.create(NODES, Vector3.zero),
		live = false,
		mesh = nil,
		meshPart = nil,
		vids = {},
		segs = nil,
		spurs = spurs,
		blade = blade,
		trail = trail,
		auras = {},
		tipVel = Vector3.zero,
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
	local arms = {
		R = buildArm("R", folder),
		L = buildArm("L", folder),
	}
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = COLORS.glow
	hl.OutlineTransparency = 0.2
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = folder
	hl.Parent = folder
	local rig: Rig = {
		model = model,
		folder = folder,
		arms = arms,
		grow = 0,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		strikeBlend = 0,
		auraUntil = 0,
		phase = math.random() * 10,
		textured = false,
	}
	rigs[model] = rig
	task.spawn(function()
		buildTube(arms.R, folder)
		buildTube(arms.L, folder)
	end)
	model.Destroying:Once(function()
		folder:Destroy()
		rigs[model] = nil
	end)
	return rig
end

-- --------------------------------------------------------------- math
local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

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
			local u = (t - a.t) / math.max(b.t - a.t, 1e-4)
			local p0 = (path[i - 1] or a).pos
			local p3 = (path[i + 2] or b).pos
			return catmull(p0, a.pos, b.pos, p3, u)
		end
	end
	return path[n].pos
end

local function bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local u = 1 - t
	return u * u * u * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t * p3
end

local function restTip(side: Side, phase: number, t: number): Vector3
	local s = if side == "R" then 1 else -1
	local sway = Vector3.new(math.sin(t * 1.7 + phase) * 0.45, math.sin(t * 2.3 + phase * 2) * 0.4, math.cos(t * 1.3 + phase) * 0.4)
	local rt = MarrowLash.REST_TIP
	return Vector3.new(rt.X * s, rt.Y, rt.Z) + sway
end

local function clampBox(v: Vector3): Vector3
	local b = BOUND - 0.5
	return Vector3.new(math.clamp(v.X, -b, b), math.clamp(v.Y, -b, b), math.clamp(v.Z, -b, b))
end

-- --------------------------------------------------------------- update
local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}
local targets: { Vector3 } = table.create(NODES, Vector3.zero)
local rest: { number } = table.create(NODES, 0)
local ringP: { Vector3 } = table.create(RINGS, Vector3.zero)

local function setSize(p: BasePart, size: Vector3)
	if (p.Size - size).Magnitude > 0.02 then
		p.Size = size
	end
end

local function updateArm(rig: Rig, arm: Arm, root: BasePart, torso: BasePart, clock: number, dt: number)
	local s = if arm.side == "R" then 1 else -1
	local g = rig.grow
	local sb = rig.strikeBlend

	-- 1. animation target curve -----------------------------------------
	local tipLocal: Vector3
	local striking = false
	local strike = rig.strike
	local path = strike and strike.move.tendrils[arm.side]
	if strike and path then
		local lt = clock - strike.start - strike.frozenFor
		tipLocal = samplePath(path, lt)
		striking = lt > 0.08 and lt < strike.move.hitAt + 0.12
	else
		tipLocal = restTip(arm.side, rig.phase, clock)
	end

	local tcf = torso.CFrame
	local anchor = (tcf * CFrame.new(0.42 * s, 0.35, 0.5)).Position
	local tip = anchor:Lerp(root.CFrame:PointToWorldSpace(tipLocal), g)
	local back = -tcf.LookVector
	local up = tcf.UpVector
	local right = tcf.RightVector * s
	local p1 = anchor + (back * 2.0 + up * 1.6 + right * 1.1) * g
	local toTip = tip - anchor
	local p2 = anchor + toTip * 0.62 + up * (1.2 + toTip.Magnitude * 0.08) * g

	local amp = (0.5 * (1 - sb) + 0.12 * sb) * g
	local w = clock * 3.4 + rig.phase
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
				pt += (n1 * math.sin(w - t * 7.5) + n2 * math.cos(w * 0.8 - t * 5.5 + 1.3) * 0.7) * amp * env
			end
		end
		targets[i] = pt
		rest[i] = if i == 1 then 0 else (pt - targets[i - 1]).Magnitude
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
	local damp = 0.86 ^ f60
	local grav = Vector3.new(0, -9 * dt * dt * (1 - sb), 0)
	for i = 2, NODES do
		local t = (i - 1) / (NODES - 1)
		local idleK = 0.6 - 0.5 * math.sqrt(t) + 0.12 * t ^ 4 -- stiff root, loose middle
		local hitK = 0.75 - 0.35 * t + 0.55 * t ^ 5 -- the claw must land on the beat
		local k = idleK + (hitK - idleK) * sb
		local a = 1 - (1 - math.clamp(k, 0.02, 0.98)) ^ f60
		local p = pos[i]
		local vel = (p - prev[i]) * damp
		prev[i] = p
		p += vel + grav
		pos[i] = p + (targets[i] - p) * a
	end
	pos[1] = anchor
	prev[1] = anchor
	for _ = 1, 3 do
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

	-- 3. render ------------------------------------------------------------
	for r = 1, RINGS do
		local u = (r - 1) / (RINGS - 1) * (NODES - 1)
		local i = math.min(math.floor(u), NODES - 2) + 1
		local f = u - (i - 1)
		ringP[r] = catmull(pos[math.max(i - 1, 1)], pos[i], pos[i + 1], pos[math.min(i + 2, NODES)], f)
	end

	local baseR = 0.62 * (0.35 + 0.65 * g)
	local tipR = 0.14
	local normal = up
	local em, vids = arm.mesh, arm.vids
	local spurIdx = 1
	local lastT = root.CFrame.LookVector
	for r = 1, RINGS do
		local c = ringP[r]
		local tan = (ringP[math.min(r + 1, RINGS)] - ringP[math.max(r - 1, 1)])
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
		local bin = tan:Cross(normal)
		local t = (r - 1) / (RINGS - 1)
		local rad = baseR + (tipR - baseR) * t ^ 0.75
		if t < 0.08 then
			rad += 0.16 * (1 - t / 0.08) * g
		end
		rad *= 1 + 0.12 * math.sin(t * math.pi * 6 + 0.5) + 0.06 * math.sin(clock * 6.5 - t * 13 + rig.phase)
		if em then
			local base = (r - 1) * SIDES
			local twist = t * 5.5 + clock * 0.4
			for j = 1, SIDES do
				local ct, st = cosT[j], sinT[j]
				local ang = (j - 1) / SIDES * TAU
				local rope = 1 + 0.1 * math.cos(3 * (ang + twist)) + 0.04 * math.cos(7 * ang - t * 9)
				local off = (normal * ct + bin * st) * (rad * rope)
				em:SetPosition(vids[base + j], clampBox(c + off - anchor))
			end
		end
		local sp = SPURS[spurIdx]
		if sp and t >= sp then
			local spur = arm.spurs[spurIdx]
			local len = 1.05 * (1 - t * 0.55) * g
			local dir = (normal * 0.75 - tan * 0.65).Unit
			local at = c + normal * rad * 0.8 + dir * len * 0.4
			setSize(spur, Vector3.new(0.24 * (1 - t * 0.4), 0.2, len + 0.01))
			table.insert(bulkParts, spur)
			table.insert(bulkCFrames, CFrame.lookAt(at, at + dir, tan))
			spurIdx += 1
		end
	end
	if em and arm.meshPart then
		table.insert(bulkParts, arm.meshPart)
		table.insert(bulkCFrames, CFrame.new(anchor))
	end
	local segs = arm.segs
	if segs then
		for i = 1, NODES - 1 do
			local a, b = pos[i], pos[i + 1]
			local len = (b - a).Magnitude
			if len > 1e-3 then
				local th = (baseR + (tipR - baseR) * ((i - 1) / (NODES - 2)) ^ 0.75) * 2
				setSize(segs[i], Vector3.new(len + th * 0.6, th, th))
				table.insert(bulkParts, segs[i])
				table.insert(bulkCFrames, CFrame.lookAt((a + b) * 0.5, b, up) * CFrame.Angles(0, math.pi / 2, 0))
			end
		end
	end

	local tipPos = ringP[RINGS]
	local bcf = CFrame.lookAt(tipPos + lastT * 1.15, tipPos + lastT * 3, normal)
	setSize(arm.blade, Vector3.new(0.42, 0.6 * (0.5 + 0.5 * g), 3.0 * g + 0.01))
	table.insert(bulkParts, arm.blade)
	table.insert(bulkCFrames, bcf)

	arm.trail.Enabled = striking and g > 0.9
	if arm.lastTip then
		arm.tipVel = (tipPos - arm.lastTip) / math.max(dt, 1e-3)
	end
	arm.lastTip = tipPos

	-- 4. cel-flame aura, flickering on twos like hand-drawn fire ---------------
	local auraOn = clock < rig.auraUntil and g > 0.8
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
			img.ImageTransparency = math.clamp((rig.auraUntil - clock) < 0.15 and 1 - (rig.auraUntil - clock) / 0.15 or 0.1, 0, 1)
		end
	end
end

local lastClock = os.clock()
local function step()
	local clock = os.clock()
	local dt = math.clamp(clock - lastClock, 1 / 240, 1 / 15)
	lastClock = clock
	table.clear(bulkParts)
	table.clear(bulkCFrames)

	for model, rig in rigs do
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local torso = model:FindFirstChild("UpperTorso") :: BasePart?
		local hum = model:FindFirstChildOfClass("Humanoid")
		local alive = hum ~= nil and hum.Health > 0
		local strike = rig.strike
		if strike then
			if strike.freezeUntil > clock then
				strike.frozenFor += dt
			end
			if clock - strike.start - strike.frozenFor > strike.move.endAt then
				rig.strike = nil
			end
		end
		local target = if rig.strike then 1 else 0
		rig.strikeBlend += (target - rig.strikeBlend) * (1 - math.exp(-dt * (if target > 0 then 30 else 5)))
		local want = alive and (rig.wantOut or clock < rig.predictedUntil or rig.strike ~= nil)
		if want then
			rig.grow = math.min(1, rig.grow + dt / GROW_TIME)
		else
			rig.grow = math.max(0, rig.grow - dt / RETRACT_TIME)
		end
		if rig.grow > 0 and not rig.folder.Parent then
			rig.folder.Parent = fxFolder
			for _, arm in rig.arms do
				arm.live = false
			end
			if onEmerge and torso then
				local cb = onEmerge
				cb(model, {
					(torso.CFrame * CFrame.new(0.42, 0.35, 0.5)).Position,
					(torso.CFrame * CFrame.new(-0.42, 0.35, 0.5)).Position,
				})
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
		updateArm(rig, rig.arms.R, root, torso, clock, dt)
		updateArm(rig, rig.arms.L, root, torso, clock, dt)
	end

	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- --------------------------------------------------------------- API
function Tendrils.init(folder: Folder, emergeCallback: (Model, { Vector3 }) -> ())
	fxFolder = folder
	onEmerge = emergeCallback
	RunService:BindToRenderStep("HollowMarrowTendrils", Enum.RenderPriority.Character.Value + 2, step)
end

--- Server state (attribute MarrowOut) for any character.
function Tendrils.setOut(model: Model, out: boolean)
	getRig(model).wantOut = out
end

--- Play a strike path now. predicted=true keeps them out even before the server says so.
function Tendrils.strike(model: Model, moveId: string)
	local move = MarrowLash.Moves[moveId]
	if not move then
		return
	end
	local rig = getRig(model)
	local now = os.clock()
	rig.strike = { move = move, start = now, frozenFor = 0, freezeUntil = 0 }
	rig.predictedUntil = now + MarrowLash.MARROW_LINGER
	rig.auraUntil = now + move.endAt + 0.25
	if rig.grow < 0.6 then
		rig.grow = 0.6 -- burst out fast when attacking from rest
	end
end

function Tendrils.freeze(model: Model, duration: number)
	local rig = rigs[model]
	local strike = rig and rig.strike
	if strike then
		strike.freezeUntil = math.max(strike.freezeUntil, os.clock() + duration)
	end
end

--- World position of a tendril tip (for impact VFX placement).
function Tendrils.tip(model: Model, side: Side): Vector3?
	local rig = rigs[model]
	if not rig or rig.grow <= 0 then
		return nil
	end
	return rig.arms[side].blade.Position
end

return Tendrils
