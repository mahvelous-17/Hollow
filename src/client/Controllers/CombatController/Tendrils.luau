--!strict
--[[
	Marrow tendrils renderer (client only, purely visual).

	Each character with the server attribute MarrowOut = true (or a locally
	predicted strike) gets two tendrils rooted at the shoulder blades. A tendril is
	a cubic Bezier from the anchor, arching over the shoulder, to a tip whose path
	comes from MarrowLash move data (Catmull-Rom through the waypoints). Segments
	are anchored, non-colliding, non-queryable parts moved with BulkMoveTo.

	Look: dark crimson sinew, ivory vertebra ridges, a bone blade tip, a crimson
	outline (Highlight) so it reads at night and against busy signage by day, and
	a ribbon trail on the blade only while striking.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MarrowLash = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MarrowLash"))

local Tendrils = {}

local SEGMENTS = 13
local GROW_TIME = 0.2
local RETRACT_TIME = 0.32
local COLORS = MarrowLash.Colors

type Side = "R" | "L"

type Arm = {
	side: Side,
	sinew: { BasePart },
	ridges: { BasePart },
	blade: BasePart,
	trail: Trail,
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
	phase: number,
	parts: { BasePart },
}

local rigs: { [Model]: Rig } = {}
local fxFolder: Folder
local onEmerge: ((Model, { Vector3 }) -> ())? = nil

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

local function buildArm(side: Side, folder: Model, all: { BasePart }): Arm
	local sinew = {}
	for i = 1, SEGMENTS do
		local p = part("Sinew" .. i, COLORS.sinew, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		p.CastShadow = i < SEGMENTS - 3
		p.Parent = folder
		sinew[i] = p
		table.insert(all, p)
	end
	local ridges = {}
	for i = 1, SEGMENTS - 2, 2 do
		local r = part("Ridge" .. i, COLORS.bone, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		r.Parent = folder
		table.insert(ridges, r)
		table.insert(all, r)
	end
	-- bone spike: a stretched ellipsoid reads as a claw from every angle
	local blade = part("Blade", COLORS.bone, Enum.Material.SmoothPlastic)
	blade.Size = Vector3.new(0.42, 0.6, 3.0)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = blade
	blade.Parent = folder
	table.insert(all, blade)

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

	return { side = side, sinew = sinew, ridges = ridges, blade = blade, trail = trail, tipVel = Vector3.zero }
end

local function getRig(model: Model): Rig
	local rig = rigs[model]
	if rig then
		return rig
	end
	local folder = Instance.new("Model")
	folder.Name = "Marrow_" .. model.Name
	local all: { BasePart } = {}
	local arms = {
		R = buildArm("R", folder, all),
		L = buildArm("L", folder, all),
	}
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = COLORS.glow
	hl.OutlineTransparency = 0.15
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = folder
	hl.Parent = folder
	rig = {
		model = model,
		folder = folder,
		arms = arms,
		grow = 0,
		wantOut = false,
		predictedUntil = 0,
		strike = nil,
		phase = math.random() * 10,
		parts = all,
	}
	rigs[model] = rig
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
	local sway = Vector3.new(math.sin(t * 1.7 + phase) * 0.35, math.sin(t * 2.3 + phase * 2) * 0.3, math.cos(t * 1.3 + phase) * 0.3)
	local rt = MarrowLash.REST_TIP
	return Vector3.new(rt.X * s, rt.Y, rt.Z) + sway
end

-- --------------------------------------------------------------- update
local bulkParts: { BasePart } = {}
local bulkCFrames: { CFrame } = {}

local function setSize(p: BasePart, size: Vector3)
	if (p.Size - size).Magnitude > 0.02 then
		p.Size = size
	end
end

local function updateArm(rig: Rig, arm: Arm, root: BasePart, torso: BasePart, clock: number, dt: number)
	local s = if arm.side == "R" then 1 else -1
	local g = rig.grow

	local rootCF = root.CFrame
	local tipLocal: Vector3
	local striking = false
	local strike = rig.strike
	if strike then
		local path = strike.move.tendrils[arm.side]
		if path then
			local lt = clock - strike.start - strike.frozenFor
			tipLocal = samplePath(path, lt)
			striking = lt > 0.08 and lt < strike.move.hitAt + 0.12
		else
			tipLocal = restTip(arm.side, rig.phase, clock)
		end
	else
		tipLocal = restTip(arm.side, rig.phase, clock)
	end

	local anchor = (torso.CFrame * CFrame.new(0.42 * s, 0.35, 0.5)).Position
	local tip = rootCF:PointToWorldSpace(tipLocal)
	tip = anchor:Lerp(tip, g)

	local back = torso.CFrame.LookVector * -1
	local up = torso.CFrame.UpVector
	local right = torso.CFrame.RightVector * s
	local p1 = anchor + (back * 2.0 + up * 1.6 + right * 1.1) * g
	local toTip = tip - anchor
	local p2 = anchor + toTip * 0.62 + up * (1.2 + toTip.Magnitude * 0.08) * g

	local prev = anchor
	local thick0, thick1 = 0.95 * (0.4 + 0.6 * g), 0.3
	local ridgeIdx = 1
	for i = 1, SEGMENTS do
		local t = i / SEGMENTS
		local pt = bezier(anchor, p1, p2, tip, t)
		local seg = pt - prev
		local len = seg.Magnitude
		local p = arm.sinew[i]
		if len > 1e-3 then
			local th = thick0 + (thick1 - thick0) * ((i - 1) / (SEGMENTS - 1))
			setSize(p, Vector3.new(len + th * 0.6, th, th))
			local mid = (prev + pt) * 0.5
			local cf = CFrame.lookAt(mid, pt, up) * CFrame.Angles(0, math.pi / 2, 0)
			table.insert(bulkParts, p)
			table.insert(bulkCFrames, cf)
			if i % 2 == 1 and i <= SEGMENTS - 2 then
				local r = arm.ridges[ridgeIdx]
				ridgeIdx += 1
				if r then
					local rs = th * 0.7
					setSize(r, Vector3.new(rs, rs, rs))
					local outward = CFrame.lookAt(mid, pt, up).UpVector
					table.insert(bulkParts, r)
					table.insert(bulkCFrames, CFrame.new(pt + outward * th * 0.42))
				end
			end
		end
		if i == SEGMENTS then
			local dir = if len > 1e-3 then seg.Unit else root.CFrame.LookVector
			-- spike: long axis (Z) along the tendril, base overlapping the last segment
			local bcf = CFrame.lookAt(pt + dir * 1.2, pt + dir * 3, up)
			setSize(arm.blade, Vector3.new(0.42, 0.6 * (0.5 + 0.5 * g), 3.0 * g + 0.01))
			table.insert(bulkParts, arm.blade)
			table.insert(bulkCFrames, bcf)
		end
		prev = pt
	end

	arm.trail.Enabled = striking and g > 0.9
	if arm.lastTip then
		arm.tipVel = (tip - arm.lastTip) / math.max(dt, 1e-3)
	end
	arm.lastTip = tip
end

local lastClock = os.clock()
local function step()
	local clock = os.clock()
	local dt = clock - lastClock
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
		local want = alive and (rig.wantOut or clock < rig.predictedUntil or rig.strike ~= nil)
		if want then
			rig.grow = math.min(1, rig.grow + dt / GROW_TIME)
		else
			rig.grow = math.max(0, rig.grow - dt / RETRACT_TIME)
		end
		if rig.grow > 0 and not rig.folder.Parent then
			rig.folder.Parent = fxFolder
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
	rig.strike = { move = move, start = os.clock(), frozenFor = 0, freezeUntil = 0 }
	rig.predictedUntil = os.clock() + MarrowLash.MARROW_LINGER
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
