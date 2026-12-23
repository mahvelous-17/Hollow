--!strict
--[[
	Procedural full-body movement animation for player characters (client only).

	Layers, bottom to top: recorded human motion (Motion) for the whole body; feet corrected so they
	lock to the ground; springs that make the chest and arms trail the hips; then rolls,
	air and guard poses.

	Why feet are procedural: Roblox's stock walk and run play at a fixed stride, so feet slide and the body
	never reacts. Here the feet are placed first. A planted foot moves back at exactly the ground
	speed, a two-bone solver bends hip and knee to reach it, and the body leans with the real
	acceleration and turn rate. No animation uploads are needed, and it fits any R15 avatar.

	Config.Movement.Gait picks what is shown. "Roblox" (now): the player's own animations, with lean and
	trailing chest and arms added by overStock; only dodges use the poses below. "Mocap": all of it.

	Runs from Poses.before (PreSimulation, after the Animator), so attack poses stack on top.
	Every client animates every player from replicated motion plus the Dodge* attributes.

	Conventions: root space, -Z forward, +X right. Shoulder and hip +X rotation swings the limb
	forward, knee -X bends it, waist and root -X lean forward.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Config = require(Hollow:WaitForChild("Config"))
local Motion = require(script.Parent:WaitForChild("Motion"))

local DODGES = Config.Dodges
local STOCK = Config.Movement.Gait == "Roblox"
local VIEW_RANGE = 140 -- studs from the camera; further away the stock animation is fine
local TAU = math.pi * 2
local ID = CFrame.identity
local rad, sin, cos, clamp, exp = math.rad, math.sin, math.cos, math.clamp, math.exp

type Joint = { inst: any, c0: CFrame, c1: CFrame, r0: CFrame, r1: CFrame }
type Leg = {
	hip: Joint, knee: Joint, ankle: Joint,
	side: number, -- 1 right, -1 left
	phase: number, -- offset in the stride cycle
	l1: number, l2: number,
	rest: Vector3, -- ankle at rest, root space
	ground: number, -- smoothed ground height under the foot, relative to flat
	normal: Vector3,
	slide: Vector3, last: Vector3?, -- keeps a planted foot still while a recording plays
}
type Rig = {
	model: Model, root: BasePart, hum: Humanoid,
	joints: { [string]: Joint },
	legs: { Leg },
	hipHeight: number,
	stand: number, -- root centre to the ground
	legLen: number,
	pelvis0: CFrame,
	params: RaycastParams,
	phase: number, vel: Vector3, acc: Vector3, yaw: number, yawRate: number,
	air: number, fallSpeed: number, grounded: boolean,
	dip: number, dipVel: number, drop: number,
	bendF: number, bendFVel: number, bendS: number, bendSVel: number, -- the chest trailing the hips
	seed: number,
	guard: number, weight: number,
	dodge: { kind: string, start: number }?,
	conns: { RBXScriptConnection },
	base: { [string]: CFrame }, wrote: { [string]: CFrame }, -- the stock animation's pose, and what we made of it
	cover: number, kick: number, side: number, lean: number, -- how much a dodge hides the stock pose; forces on it
}

local Locomotion = {}
--- Local player only: true while locked on, for the ready stance.
Locomotion.ready = false
--- Called for each step of the local player: how hard (0 to 1) and which side (1 right, -1 left).
Locomotion.onStep = nil :: ((weight: number, side: number) -> ())?

local rigs: { [Model]: Rig } = {}
local JOINTS = {
	"Root", "Waist", "Neck",
	"RightShoulder", "RightElbow", "RightWrist", "LeftShoulder", "LeftElbow", "LeftWrist",
	"RightHip", "RightKnee", "RightAnkle", "LeftHip", "LeftKnee", "LeftAnkle",
}

local function smooth(x: number): number
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
end
local function deg(x: number, y: number, z: number): CFrame
	return CFrame.Angles(rad(x), rad(y), rad(z))
end

-- ------------------------------------------------------------------ rig
local function readJoint(d: any): Joint?
	local c0, c1
	if d:IsA("Motor6D") then
		c0, c1 = d.C0, d.C1
	elseif d:IsA("AnimationConstraint") and d.Attachment0 and d.Attachment1 then
		c0, c1 = d.Attachment0.CFrame, d.Attachment1.CFrame
	else
		return nil
	end
	return { inst = d, c0 = c0, c1 = c1, r0 = c0.Rotation, r1 = c1.Rotation }
end

local function build(model: Model): Rig?
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.RigType ~= Enum.HumanoidRigType.R15 then
		return nil
	end
	local joints: { [string]: Joint } = {}
	for _, d in model:GetDescendants() do
		if (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and not d:FindFirstAncestorWhichIsA("Accessory") then
			local j = readJoint(d)
			if j then
				joints[d.Name] = j
			end
		end
	end
	for _, name in JOINTS do
		if not joints[name] then
			return nil -- still loading, or not a standard body
		end
	end
	local pelvis0 = joints.Root.c0 * joints.Root.c1:Inverse()
	local legs: { Leg } = {}
	for i, side in { "Right", "Left" } do
		local hip, knee, ankle = joints[side .. "Hip"], joints[side .. "Knee"], joints[side .. "Ankle"]
		local thigh = pelvis0 * hip.c0 * hip.c1:Inverse()
		local shin = thigh * knee.c0 * knee.c1:Inverse()
		legs[i] = {
			hip = hip, knee = knee, ankle = ankle,
			side = if i == 1 then 1 else -1,
			phase = (i - 1) * 0.5,
			l1 = (knee.c0.Position - hip.c1.Position).Magnitude,
			l2 = (ankle.c0.Position - knee.c1.Position).Magnitude,
			rest = (shin * ankle.c0).Position,
			ground = 0,
			normal = Vector3.yAxis,
			slide = Vector3.zero, last = nil,
		}
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local _, yaw = root.CFrame:ToOrientation()
	return {
		model = model, root = root, hum = hum, joints = joints, legs = legs,
		hipHeight = hum.HipHeight,
		stand = hum.HipHeight + root.Size.Y / 2,
		legLen = legs[1].l1 + legs[1].l2,
		pelvis0 = pelvis0, params = params,
		phase = 0, vel = Vector3.zero, acc = Vector3.zero, yaw = yaw, yawRate = 0,
		air = 0, fallSpeed = 0, grounded = true,
		dip = 0, dipVel = 0, drop = 0,
		bendF = 0, bendFVel = 0, bendS = 0, bendSVel = 0, seed = math.random() * 100, guard = 0, weight = 0,
		dodge = nil, conns = {}, base = {}, wrote = {}, cover = 0, kick = 0, side = 0, lean = 0,
	}
end

-- ------------------------------------------------------------------ dust
local dust: ParticleEmitter? = nil
--- A small puff off the ground: skids, rolls and hard landings.
function Locomotion.puff(position: Vector3, count: number)
	local e = dust
	if not e or not e.Parent then
		local att = Instance.new("Attachment")
		att.Name = "HollowDust"
		att.Parent = workspace.Terrain
		e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Enabled = false
		e.Color = ColorSequence.new(Color3.fromRGB(150, 146, 142))
		e.LightInfluence = 1
		e.Lifetime = NumberRange.new(0.35, 0.7)
		e.Speed = NumberRange.new(2, 5)
		e.Drag = 5
		e.SpreadAngle = Vector2.new(75, 75)
		e.Rotation = NumberRange.new(0, 360)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 2) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.82), NumberSequenceKeypoint.new(1, 1) })
		e.Parent = att
		dust = e
	end
	(e.Parent :: Attachment).WorldPosition = position
	e:Emit(count)
end

-- ------------------------------------------------------------------ events
--- Start the roll or backstep animation. The local player calls it when the key is pressed.
function Locomotion.dodge(model: Model, kind: string)
	local rig = rigs[model]
	if rig and DODGES[kind] then
		rig.dodge = { kind = kind, start = os.clock() }
		if kind == "Roll" then
			task.delay(DODGES.Roll.Duration * 0.3, function()
				if rig.root.Parent and rig.grounded then
					Locomotion.puff(rig.root.Position - Vector3.new(0, rig.stand, 0), 5)
				end
			end)
		end
	end
end

local function track(model: Model, isLocal: boolean)
	task.spawn(function()
		local hum = model:WaitForChild("Humanoid", 10)
		if not hum then
			return
		end
		local rig: Rig? = nil
		-- a streamed-in or freshly spawned body gets its joints over a few frames
		for _ = 1, 100 do
			if not model.Parent then
				return
			end
			rig = build(model)
			if rig then
				break
			end
			if (hum :: Humanoid).RigType ~= Enum.HumanoidRigType.R15 then
				return
			end
			task.wait(0.1)
		end
		if not rig then
			return
		end
		rigs[model] = rig
		if not isLocal then
			table.insert(rig.conns, model:GetAttributeChangedSignal("DodgeStart"):Connect(function()
				local kind = model:GetAttribute("DodgeKind")
				if type(kind) == "string" then
					Locomotion.dodge(model, kind)
				end
			end))
		end
		table.insert(rig.conns, model.AncestryChanged:Connect(function(_, parent)
			if not parent then
				local r = rigs[model]
				rigs[model] = nil
				if r then
					for _, c in r.conns do
						c:Disconnect()
					end
				end
			end
		end))
	end)
end

-- ------------------------------------------------------------------ solver
-- Bend hip and knee so the ankle lands on `target`, and set the foot to `foot` (both root space).
local function solveLeg(out: { [string]: CFrame }, side: string, leg: Leg, pelvis: CFrame, target: Vector3, foot: CFrame, pole: Vector3)
	local hipFrame = pelvis * leg.hip.c0
	local to = target - hipFrame.Position
	local l1, l2 = leg.l1, leg.l2
	local dist = clamp(to.Magnitude, math.abs(l1 - l2) + 0.05, (l1 + l2) * 0.997)
	local d = if to.Magnitude > 1e-3 then to.Unit else -Vector3.yAxis
	local bend = pole - d * d:Dot(pole)
	bend = if bend.Magnitude > 1e-3 then bend.Unit else Vector3.new(0, 0, -1)
	local a = math.acos(clamp((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist), -1, 1))
	local thighDir = d * cos(a) + bend * sin(a)
	local shinDir = ((d * dist - thighDir * l1) / l2).Unit
	local x = d:Cross(bend)
	local thigh = CFrame.fromMatrix(Vector3.zero, x, -thighDir)
	local shin = CFrame.fromMatrix(Vector3.zero, x, -shinDir)
	out[side .. "Hip"] = hipFrame.Rotation:Inverse() * thigh * leg.hip.r1
	out[side .. "Knee"] = (thigh * leg.knee.r0):Inverse() * shin * leg.knee.r1
	out[side .. "Ankle"] = (shin * leg.ankle.r0):Inverse() * foot * leg.ankle.r1
end

-- The foot's path through the air, one row per moment of the swing:
-- time, forward (leg lengths), height (leg lengths), foot pitch (degrees, negative = heel up).
-- The first and last rows are filled in from the stance so the foot leaves and meets the ground
-- at ground speed; everything between is a smooth curve through the rows.
type Row = { number }
local WALK: { Row } = { { 0.3, -0.3, 0.17, -34 }, { 0.58, 0.1, 0.12, -8 }, { 0.84, 0.42, 0.08, 12 } }
local JOG: { Row } = { { 0.29, -0.78, 0.5, -84 }, { 0.55, -0.1, 0.48, -46 }, { 0.82, 0.55, 0.24, 0 } }
local SPRINT: { Row } = { { 0.3, -0.7, 0.66, -100 }, { 0.56, -0.1, 0.54, -50 }, { 0.82, 0.8, 0.3, -4 } }

local keys: { Row } = { { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 1, 0, 0, 0 } }
local function curve(s: number, c: number, first: number, last: number): number
	local i = 1
	while i < 4 and s > keys[i + 1][1] do
		i += 1
	end
	local a, b = keys[i], keys[i + 1]
	local h = b[1] - a[1]
	local ta = if i == 1 then first else (b[c] - keys[i - 1][c]) / (b[1] - keys[i - 1][1])
	local tb = if i == 4 then last else (keys[i + 2][c] - a[c]) / (keys[i + 2][1] - a[1])
	local t = clamp((s - a[1]) / h, 0, 1)
	local t2, t3 = t * t, t * t * t
	return (2 * t3 - 3 * t2 + 1) * a[c] + (t3 - 2 * t2 + t) * h * ta + (3 * t2 - 2 * t3) * b[c] + (t3 - t2) * h * tb
end

-- the tucked body for a roll, blended in per joint
local TUCK: { [string]: CFrame } = {
	Waist = deg(-48, 0, 0), Neck = deg(-52, 0, 0),
	RightShoulder = deg(78, 0, -12), LeftShoulder = deg(78, 0, 12),
	RightElbow = deg(92, 0, 0), LeftElbow = deg(92, 0, 0),
	RightWrist = ID, LeftWrist = ID,
	RightHip = deg(112, 0, 6), LeftHip = deg(98, 0, -6),
	RightKnee = deg(-128, 0, 0), LeftKnee = deg(-112, 0, 0),
	RightAnkle = deg(-18, 0, 0), LeftAnkle = deg(-18, 0, 0),
}
-- arms reach for the ground as the roll starts
local REACH: { [string]: CFrame } = {
	RightShoulder = deg(128, 0, 6), LeftShoulder = deg(112, 0, -6),
	RightElbow = deg(28, 0, 0), LeftElbow = deg(36, 0, 0),
}

-- ------------------------------------------------------------------ per frame
-- When something else owns the body (sitting, climbing, swimming, emotes, death), let it.
local FREE = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Freefall] = true,
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.None] = true,
}
local function wanted(rig: Rig): boolean
	local hum = rig.hum
	if hum.Health <= 0 or hum.PlatformStand or hum.Sit or not FREE[hum:GetState()] then
		return false
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, t in (animator :: Animator):GetPlayingAnimationTracks() do
			-- stock movement plays at Core; authored gestures and emotes sit higher
			if t.Priority.Value >= Enum.AnimationPriority.Action.Value and t.Priority ~= Enum.AnimationPriority.Core and t.WeightCurrent > 0.05 then
				return false
			end
		end
	end
	return true
end

-- One step: scuff and thud, dust when sprinting, and a nudge for the local camera.
local SCUFFS = { 9118598469, 9118598279, 9118598729, 9118597462 } -- Pro Sound Effects, free on the Creator Store
local function stepSound(rig: Rig): Sound
	local pick = math.random(#SCUFFS)
	local found = rig.root:FindFirstChild("HollowStep" .. pick)
	if found then
		return found :: Sound
	end
	for i, id in SCUFFS do
		local s = Instance.new("Sound")
		s.Name = "HollowStep" .. i
		s.SoundId = "rbxassetid://" .. id
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 8
		s.RollOffMaxDistance = 90
		local dull = Instance.new("EqualizerSoundEffect")
		dull.HighGain, dull.MidGain, dull.LowGain = -16, -5, 5
		dull.Parent = s
		s.Parent = rig.root
	end
	return rig.root:FindFirstChild("HollowStep" .. pick) :: Sound
end
local function footfall(rig: Rig, leg: Leg, speed: number, sprint: number)
	local stock = rig.root:FindFirstChild("Running")
	if stock and stock:IsA("Sound") then
		stock.Volume = 0 -- the stock loop ignores the feet
	end
	local weight = clamp(speed / 24, 0.2, 1)
	local s = stepSound(rig)
	s.Volume = 0.1 + 0.3 * weight
	s.PlaybackSpeed = mix(0.95, 0.72, weight) * (0.94 + math.random() * 0.12)
	s.TimePosition = 0
	s:Play()
	if sprint > 0.4 then
		local at = rig.root.CFrame * Vector3.new(leg.rest.X, -rig.stand, 0)
		Locomotion.puff(at, 2)
	end
	if rig.model == Players.LocalPlayer.Character and Locomotion.onStep then
		Locomotion.onStep(weight, leg.side)
	end
end

local out: { [string]: CFrame } = {}
local moved: Motion.Pose, rested: Motion.Pose = {}, {}
local GAITS, REST = { Motion.Walk, Motion.Run, Motion.Dash }, { Motion.Idle }
local gaitWeights, restWeights = { 0, 0, 0 }, { 1 }

local function animate(rig: Rig, dt: number, now: number)
	local root = rig.root
	local rootCF = root.CFrame
	local L = rig.legLen
	local up = Vector3.yAxis

	-- ---- motion, relative to whatever we stand on (trains move)
	local hit = workspace:Raycast(rootCF.Position, Vector3.new(0, -(rig.stand + 1.1), 0), rig.params)
	local v = root.AssemblyLinearVelocity
	local vy = v.Y
	local grounded = hit ~= nil and vy < 12
	if grounded and hit and hit.Instance:IsA("BasePart") then
		v -= (hit.Instance :: BasePart):GetVelocityAtPosition(hit.Position)
	end
	local flat = Vector3.new(v.X, 0, v.Z)
	local before = rig.vel
	rig.vel = before:Lerp(flat, 1 - exp(-22 * dt))
	rig.acc = rig.acc:Lerp((rig.vel - before) / math.max(dt, 1e-3), 1 - exp(-11 * dt))
	local _, yaw = rootCF:ToOrientation()
	local dYaw = (yaw - rig.yaw + math.pi) % TAU - math.pi
	rig.yaw = yaw
	rig.yawRate = mix(rig.yawRate, clamp(dYaw / math.max(dt, 1e-3), -14, 14), 1 - exp(-10 * dt))

	local vel = rootCF:VectorToObjectSpace(rig.vel)
	local acc = rootCF:VectorToObjectSpace(rig.acc)
	local speed = vel.Magnitude
	local moving = smooth((speed - 0.3) / 2.2)
	local run = smooth((speed - 5) / 6)
	local sprint = smooth((speed - 13) / 6)
	local dir = if speed > 0.2 then vel / speed else Vector3.new(0, 0, -1)

	-- ---- landing
	if not grounded then
		rig.fallSpeed = math.max(rig.fallSpeed, -vy)
	elseif not rig.grounded then
		local impact = clamp(rig.fallSpeed, 0, 110)
		if impact > 12 then
			rig.dipVel -= impact * 0.17 * L / 2
		end
		if impact > Config.Movement.LandSpeed then
			Locomotion.puff(rootCF.Position - up * rig.stand, if impact > Config.Movement.LandHeavySpeed then 12 else 6)
		end
		rig.fallSpeed = 0
	end
	rig.grounded = grounded
	-- the knees are a damped spring
	local steps = math.max(1, math.ceil(dt / 0.01))
	local h = dt / steps
	for _ = 1, steps do
		rig.dipVel += (-150 * rig.dip - 19 * rig.dipVel) * h
		rig.dip += rig.dipVel * h
	end
	rig.dip = clamp(rig.dip, -0.5 * L, 0.08 * L)
	local dip = rig.dip
	rig.air = mix(rig.air, if grounded then 0 else 1, 1 - exp(-(if grounded then 24 else 13) * dt))
	local air = rig.air

	local ready = rig.model:GetAttribute("MarrowOut") == true or (Locomotion.ready and rig.model == Players.LocalPlayer.Character)
	rig.guard = mix(rig.guard, if ready then 1 else 0, 1 - exp(-6 * dt))
	local guard = rig.guard

	-- ---- stride: cadence rises with speed, and a foot is down only as long as the leg can reach
	local turning = smooth((math.abs(rig.yawRate) - 1.2) / 3) * (1 - moving) -- small steps while turning on the spot
	-- the pace the recorded people ran at, quickening gently with speed
	local cadence = (0.75 + 0.0625 * speed) * math.max(moving, turning * 0.9) -- strides per second
	rig.phase = (rig.phase + cadence * dt) % 1
	local phase = rig.phase
	-- a foot lands when its half of the cycle wraps round
	if not STOCK and grounded and moving > 0.6 and dt < 0.05 then
		for _, leg in rig.legs do
			if (phase + leg.phase) % 1 < cadence * dt then
				footfall(rig, leg, speed, sprint)
			end
		end
	end
	local ahead = clamp(-dir.Z, 0, 1) -- 1 running forward, 0 for sidesteps and backpedalling
	local gallop = run * ahead
	-- a runner lands almost under the body and pushes off far behind it
	local reach = L * mix(0.4, mix(0.34, 0.42, sprint), gallop) * mix(1, 0.75, math.abs(dir.X))
	local push = L * mix(0.42, mix(0.66, 0.8, sprint), gallop) * mix(1, 0.75, math.abs(dir.X))
	local duty = if cadence > 0.1 then clamp((reach + push) * cadence / math.max(speed, 0.1), 0.15, 0.62) else 0.62
	local span = if cadence > 0.1 then math.min(speed * duty / cadence / (reach + push), 1.12) else 0
	reach *= span
	push *= span
	local heelUp = mix(0.09, mix(0.2, 0.27, sprint), gallop) * L -- ankle height at toe-off
	local toePitch = mix(-26, mix(-46, -54, sprint), gallop)
	for i = 1, 3 do
		local row = keys[i + 1]
		for c = 1, 4 do
			row[c] = mix(WALK[i][c], mix(JOG[i][c], SPRINT[i][c], sprint), gallop)
		end
		row[2] *= L * math.min(span, 1)
		row[3] *= L * mix(1, 1.6, run * (1 - ahead))
	end
	keys[1][2], keys[1][3], keys[1][4] = -push, heelUp, toePitch
	keys[5][2], keys[5][3], keys[5][4] = reach, 0, mix(10, 3, gallop)
	local drag = -math.min(speed * (1 - duty) / math.max(cadence, 0.1), 3 * L) -- ground speed per swing

	-- ---- pelvis
	local bob = cos(2 * TAU * (phase - duty / 2)) -- 1 when a leg is under the body
	local swing = cos(TAU * phase) -- 1 when the right leg is in front
	local y = -L * (0.025 + 0.035 * run + 0.015 * sprint + 0.05 * guard * (1 - run))
	y += moving * mix(0.022, -0.05 - 0.01 * sprint, run) * L * bob
	local forward = clamp(-acc.Z, -75, 75)
	local kick = forward * (if forward > 0 then 0.17 else 0.24) + 4 * guard - dip / L * 40 -- reaction to forces
	local leanF = 9 * gallop + 11 * sprint * ahead + kick
	local leanS = clamp(rig.yawRate * speed * 0.16, -15, 15) - clamp(acc.X, -60, 60) * 0.09
	leanF *= 1 - air * 0.6
	leanS *= 1 - air
	-- The chest hangs on a soft spring behind the hips, so starts, stops, turns and landings ripple up
	-- the body and settle instead of every part arriving on the same frame.
	for _ = 1, steps do
		rig.bendFVel += (120 * (kick - rig.bendF) - 13 * rig.bendFVel) * h
		rig.bendF += rig.bendFVel * h
		rig.bendSVel += (120 * (leanS - rig.bendS) - 13 * rig.bendSVel) * h
		rig.bendS += rig.bendSVel * h
	end
	-- hips turn toward the travel direction while the chest keeps facing ahead
	local travel = math.atan2(-dir.X, if dir.Z <= 0.25 then -dir.Z else dir.Z)
	if dir.Z > 0.25 then
		travel = -travel -- walking backwards the hips open the other way
	end
	local hipYaw = clamp(math.deg(travel), -65, 65) * 0.55 * moving

	local breath = sin(now * 1.75)
	local sway = sin(now * 0.62) * (1 - moving) * (1 - guard * 0.5)
	local pelvisSwing = swing * (4 + 2 * run + 2 * sprint) * moving

	rig.drop = mix(rig.drop, clamp(math.min(rig.legs[1].ground, rig.legs[2].ground), -0.45 * L, 0), 1 - exp(-12 * dt))
	local pelvis = rig.pelvis0
		+ Vector3.new(sway * 0.05 * L, y + dip + rig.drop * (1 - air) + breath * 0.008, 0)
	pelvis *= CFrame.Angles(0, rad(hipYaw + pelvisSwing), 0)
		* deg(-leanF * 0.45, 0, leanS * 0.6 + sway * 1.6 + sin(TAU * phase) * mix(2.2, 1.2, run) * moving)

	-- ---- human motion: clips blended by speed and played on the same stride phase as the feet
	local wander = math.noise(now * 0.55, rig.seed) -- no two strides are quite the same
	gaitWeights[1] = 1 - run
	gaitWeights[2] = run * (1 - sprint)
	gaitWeights[3] = run * sprint
	-- Faster than the recording: hurry the planted foot and hang longer in the air, then lengthen the
	-- stride for whatever is left.
	local need = speed / math.max(cadence * mix(1.97, mix(3.4, 3.47, sprint), run) * L, 0.1)
	local hurry = clamp(need / 1.1 - 1, 0, 0.35) * run
	local footScale = clamp(need / (1 + hurry), 0.4, 1.3)
	local motionPhase = phase + 0.06 + hurry * (sin(2 * TAU * (phase - 0.14)) + sin(2 * TAU * 0.14)) / (2 * TAU)
	local offset = Motion.sample(moved, GAITS, gaitWeights, motionPhase, 1 + 0.12 * wander)
	local restOffset = Motion.sample(rested, REST, restWeights, now / 5.6 + rig.seed, 1)
	for name, cf in moved do
		moved[name] = (rested[name] or ID):Lerp(cf, moving)
	end
	offset = restOffset:Lerp(offset, moving)
	local human = (1 - air) * mix(1 - 0.8 * guard, ahead, moving)
	local force = deg(-kick * 0.4, 0, leanS * 0.6)
	local humanPelvis = rig.pelvis0 + Vector3.new(offset.X * L, offset.Y * L + dip + rig.drop, offset.Z * L)
	humanPelvis *= force * moved.Root
	pelvis = pelvis:Lerp(humanPelvis, human)

	local legW = human * moving -- how much of the recorded legs to use

	-- ---- dodge progress
	local dodge = rig.dodge
	local rollW, stepW, k = 0, 0, 0
	if dodge then
		k = (now - dodge.start) / DODGES[dodge.kind].Duration
		if k >= 1 then
			rig.dodge = nil
		elseif dodge.kind == "Roll" then
			rollW = smooth(k / 0.13) * (1 - smooth((k - 0.62) / 0.3))
		else
			stepW = sin(math.pi * clamp(k, 0, 1)) ^ 0.7
			pelvis = pelvis + Vector3.new(0, -0.1 * L * stepW, 0)
			pelvis *= deg(-13 * stepW, 0, 0)
		end
	end

	-- ---- legs
	local planted = (1 - air) * (1 - rollW)
	for i, leg in rig.legs do
		local side = if i == 1 then "Right" else "Left"
		local p = (phase + leg.phase) % 1
		local along, raise, pitch
		if p < duty then
			local u = p / duty
			along = mix(reach, -push, u)
			local heel = clamp((u - 0.4) / 0.6, 0, 1) ^ 1.8 -- roll onto the toes before leaving the ground
			pitch = mix(keys[5][4] * (1 - smooth(u / 0.3)), toePitch, heel)
			raise = heel * heelUp
		else
			local s = (p - duty) / (1 - duty)
			along = curve(s, 2, drag, drag)
			raise = math.max(curve(s, 3, L * mix(0.4, 1.3, gallop), -L * 0.25), 0)
			pitch = curve(s, 4, -120 * gallop, 0)
		end
		-- walking backwards or sideways the foot stays flatter
		pitch *= clamp(-dir.Z, 0.15, 1)
		local gait = math.max(moving, turning)
		raise *= if moving > 0.01 then gait else turning * 0.8
		pitch *= moving

		local rest = leg.rest
		local stance = (1 - moving) * (1 - 0.35 * turning)
		-- idle: feet a little apart, one slightly ahead; ready stance: wider and staggered
		local x = rest.X * mix(1.12, 0.94, moving) + leg.side * 0.1 * guard * stance * L
		local z = rest.Z - leg.side * stance * L * mix(0.04, -0.2, guard)
		local target = Vector3.new(x, rest.Y + raise, z) + dir * along * moving

		local footRot, kneeRot = ID, ID
		if legW > 0.001 then
			local thigh = pelvis * leg.hip.c0 * moved[side .. "Hip"] * leg.hip.c1:Inverse()
			local shin = thigh * leg.knee.c0 * moved[side .. "Knee"] * leg.knee.c1:Inverse()
			local at = (shin * leg.ankle.c0).Position - up * rig.drop
			kneeRot = thigh.Rotation
			footRot = shin.Rotation * moved[side .. "Ankle"]
			local spot = Vector3.new(at.X, math.max(at.Y, rest.Y), at.Z * footScale)
			local last = leg.last
			if last and at.Y < rest.Y + 0.14 * L and spot.Z > last.Z then
				-- planted: go back exactly as fast as the ground, whatever the recording does
				local slide = leg.slide - vel * dt - (spot - last) * Vector3.new(1, 0, 1)
				leg.slide = if slide.Magnitude > 0.45 * L then slide.Unit * 0.45 * L else slide
			else
				leg.slide *= exp(-12 * dt)
			end
			leg.last = spot
			target = target:Lerp(spot + leg.slide, legW)
		else
			leg.slide, leg.last = Vector3.zero, nil
		end

		-- ground under this foot: stairs, kerbs, slopes
		if planted > 0.05 then
			local from = rootCF * Vector3.new(target.X, 0, target.Z)
			local g = workspace:Raycast(from, Vector3.new(0, -(rig.stand + 1.2), 0), rig.params)
			local goal, normal = 0, up
			if g then
				goal = clamp(rig.stand - g.Distance, -1, 1.1)
				normal = rootCF:VectorToObjectSpace(g.Normal)
			end
			leg.ground = mix(leg.ground, goal, 1 - exp(-(if p < duty or moving < 0.1 then 24 else 14) * dt))
			leg.normal = leg.normal:Lerp(normal, 1 - exp(-14 * dt))
		end
		target += Vector3.new(0, leg.ground * planted, 0)

		if air > 0.01 then
			-- one knee drives the jump, then both legs reach for the ground
			local rise = smooth((vy + 18) / 40)
			local lead = leg.side == 1
			local jump = if lead then Vector3.new(x, rest.Y + 0.46 * L, -0.42 * L) else Vector3.new(x, rest.Y + 0.2 * L, 0.42 * L)
			local fall = if lead then Vector3.new(x * 1.2, rest.Y + 0.13 * L, -0.2 * L) else Vector3.new(x * 1.2, rest.Y + 0.24 * L, 0.1 * L)
			target = target:Lerp(fall:Lerp(jump, rise), air)
			pitch = mix(pitch, if lead then -14 else -32, air)
		end
		if stepW > 0 then
			-- backstep: push off, feet trail in front of the retreating body
			local hop = sin(math.pi * clamp(k / 0.75, 0, 1))
			target += Vector3.new(0, 0.1 * L * hop, -(if leg.side == 1 then 0.42 else 0.12) * L * stepW)
		end

		local tilt = ID
		local n = leg.normal.Unit
		local axis = up:Cross(n)
		if axis.Magnitude > 0.02 and n.Y > 0.6 then
			tilt = CFrame.fromAxisAngle(axis.Unit, math.asin(clamp(axis.Magnitude, 0, 1)) * planted * (1 - run * 0.5))
		end
		local footYaw = hipYaw * 0.8 - leg.side * mix(7, 1, moving) - leg.side * 8 * guard * stance
		local foot = tilt * CFrame.Angles(0, rad(footYaw), 0) * deg(pitch, 0, 0)
		local pole = (CFrame.Angles(0, rad(footYaw), 0) * Vector3.new(0, 0, -1))
		if legW > 0.001 then
			foot = foot:Lerp(tilt * footRot, legW * (1 - air))
			pole = pole:Lerp(kneeRot * Vector3.new(0, 0, -1), legW) -- the recorded knee direction
			-- ease into a straight leg instead of snapping it
			local hip = (pelvis * leg.hip.c0).Position
			local far, soft = (target - hip).Magnitude, 0.9 * L
			if far > soft then
				local eased = soft + 0.095 * L * (1 - exp(-(far - soft) / (0.095 * L)))
				target = target:Lerp(hip + (target - hip) * (eased / far), legW)
			end
		end
		solveLeg(out, side, leg, pelvis, target, foot, pole)
	end

	-- ---- spine and head
	-- Chest and head are aimed in root space, then turned into joint angles. Twisting them about the
	-- upright axis keeps the shoulders level; twisting about the leaning spine makes them rock.
	local pelvisRot = pelvis.Rotation
	local chestYaw = -swing * (5 + 4 * run + 3 * sprint) * moving - 9 * guard * (1 - moving)
	local chest = CFrame.Angles(0, rad(chestYaw), 0)
		* deg(-leanF - 3 * guard + breath * 1.1 * (1 - run) - air * 7 - 13 * stepW, 0, leanS - sway * 0.2)
	local waist, neck = rig.joints.Waist, rig.joints.Neck
	-- same chest from the clip, thrown around by the spring
	local trail = deg(-rig.bendF - 13 * stepW, 2 * wander * moving, rig.bendS)
	local humanChest = trail * moved.Root * moved.Waist
	chest = chest:Lerp(humanChest, human)
	out.Waist = (pelvisRot * waist.r0):Inverse() * chest * waist.r1
	-- the head stays level and looks into the turn first
	local look = clamp(rig.yawRate * 5.5, -34, 34)
	local head = CFrame.Angles(0, rad(chestYaw * 0.2 + look), 0)
		* deg(-leanF * 0.35 - guard + breath * 0.5 * (1 - run) - air * 3 - 5 * stepW, 0, leanS * 0.4)
	-- the eyes stay on the road: keep only part of what the body does
	local humanHead = CFrame.Angles(0, rad(look), 0) * deg(-rig.bendF * 0.3 - 5 * stepW, 0, rig.bendS * 0.35)
		* ID:Lerp(moved.Root * moved.Waist * moved.Neck, 0.85)
	head = head:Lerp(humanHead, human)
	out.Neck = (chest * neck.r0):Inverse() * head * neck.r1

	-- ---- arms: opposite the legs, elbows close up with speed
	local amp = (17 + 17 * run + 16 * sprint) * moving
	local elbow = mix(13 + 7 * moving, 80, run) + 10 * sprint
	for i, side in { "Right", "Left" } do
		local s = if i == 1 then 1 else -1
		local a = cos(TAU * (phase - 0.03)) * -s -- 1 when this arm is in front
		-- the lean tips the arms forward too, so the swing is centred a little behind the chest
		local px = a * amp + mix(3, -2, run) + breath * 0.8 * (1 - moving)
		local pz = mix(7, 4, run) + breath * 1.1 * (1 - moving)
		local yawIn = (13 + 9 * a) * run
		local e = elbow + a * (7 + 9 * run) * moving
		-- ready stance: hands up and forward, the front one higher
		local g = guard * (1 - 0.7 * run)
		px = mix(px, if s == 1 then 14 else 30, g * 0.8)
		e = mix(e, if s == 1 then 52 else 62, g * 0.8)
		pz = mix(pz, 14, g)
		if air > 0.01 then
			local rise = smooth((vy + 18) / 40)
			px = mix(px, mix(18, if s == 1 then -28 else 48, rise), air)
			pz = mix(pz, mix(16 + 30 * smooth(-vy / 55), 18, rise), air) -- arms only fly out in a real fall
			e = mix(e, mix(34, 46, rise), air)
		end
		px += stepW * 24
		pz += stepW * 16 - dip / L * 40
		-- arms trail the chest: they swing on when the body stops and lag when it starts
		local late = clamp(rig.bendFVel * 0.11, -26, 26)
		local arm = human * (1 - 0.7 * stepW) * (1 - g * 0.8)
		local shoulder, elbowJoint = rig.joints[side .. "Shoulder"], rig.joints[side .. "Elbow"]
		local humanArm = deg(late - dip / L * 30, 0, s * (math.abs(late) * 0.2 - dip / L * 40) + clamp(rig.bendSVel * 0.06, -12, 12)) * moved[side .. "Shoulder"]
		local humanElbow = deg(math.abs(late) * 0.5, 0, 0) * moved[side .. "Elbow"]
		out[side .. "Shoulder"] = shoulder.r0:Inverse() * deg(px, s * yawIn, s * pz):Lerp(humanArm, arm) * shoulder.r1
		out[side .. "Elbow"] = elbowJoint.r0:Inverse() * deg(math.max(e, 2), 0, 0):Lerp(humanElbow, arm) * elbowJoint.r1
		out[side .. "Wrist"] = ID
	end

	rig.cover = math.max(rollW, stepW)
	-- smoothed, so clipping a kerb doesn't snap the body upright
	rig.kick = mix(rig.kick, kick * (1 - air), 1 - exp(-9 * dt))
	rig.side = leanS
	rig.lean = 7 * sprint * ahead * (1 - air)

	-- ---- roll: the whole body turns over a ball on the ground
	if rollW > 0 then
		local turn = smooth((k - 0.05) / 0.62)
		local ball = -rig.stand + 0.74 * L
		local tuckY = CFrame.new(0, mix(pelvis.Y + 0.5, ball, smooth(k / 0.2) * (1 - smooth((k - 0.6) / 0.25))), 0)
			* CFrame.Angles(-TAU * turn, 0, 0)
			* deg(0, 16 * sin(math.pi * turn), 14 * sin(math.pi * turn)) -- over the shoulder, not a circus flip
			* CFrame.new(0, -0.5, 0.1)
		-- turn is 0 or 1 whenever rollW is partial, so blending the frames never spins backwards
		pelvis = pelvis:Lerp(tuckY, rollW)
		local reach = 1 - smooth((k - 0.1) / 0.16)
		for name, tuck in TUCK do
			local goal = tuck
			local r = REACH[name]
			if r then
				goal = tuck:Lerp(r, reach)
			end
			out[name] = out[name]:Lerp(goal, rollW)
		end
		-- ride up over whatever is underneath, so head and shoulders never sink into the ground
		local back = pelvis * waist.c0 * out.Waist * waist.c1:Inverse()
		local skull = back * neck.c0 * out.Neck * neck.c1:Inverse()
		local lowest = math.min(skull.Position.Y - 0.3 * L, back.Position.Y - 0.36 * L)
		pelvis += Vector3.new(0, math.max(-rig.stand - lowest, 0), 0)
	end
	out.Root = rig.joints.Root.c0:Inverse() * pelvis * rig.joints.Root.c1
end

-- The player's own Roblox animation, with weight added: the body leans with acceleration and turns, the
-- chest and arms trail behind. Only a dodge replaces the pose.
local function overStock(rig: Rig)
	local base, wrote, joints = rig.base, rig.wrote, rig.joints
	for name in out do
		local now = joints[name].inst.Transform
		-- a joint the current animation leaves alone still holds what we wrote last frame
		if now ~= wrote[name] then
			base[name] = now
		end
	end
	local lean = rig.lean + rig.kick * 0.55
	local lagF, lagS = rig.bendF - rig.kick, rig.bendS - rig.side
	local late = clamp(rig.bendFVel * 0.08, -18, 18)
	local look = clamp(rig.yawRate * 3, -20, 20)
	for name, dodge in out do
		local cf = base[name]
		if name == "Root" then
			local r = joints.Root
			local pelvis = r.c0 * cf * r.c1:Inverse()
			pelvis = CFrame.new(pelvis.Position) * deg(-lean, 0, rig.side * 0.6) * pelvis.Rotation
			cf = r.c0:Inverse() * pelvis * r.c1
		elseif name == "Waist" then
			cf *= deg(-lagF * 0.8, 0, lagS * 0.6)
		elseif name == "Neck" then
			cf *= deg(lean * 0.6, look, -rig.side * 0.4)
		elseif name == "RightShoulder" or name == "LeftShoulder" then
			cf = deg(late, 0, 0) * cf
		end
		out[name] = cf:Lerp(dodge, rig.cover)
	end
end

function Locomotion.step(dt: number)
	dt = clamp(dt, 1 / 1000, 0.1)
	local cam = workspace.CurrentCamera
	local eye = cam.CFrame.Position
	local now = os.clock()
	for model, rig in rigs do
		if not rig.root.Parent or (rig.root.Position - eye).Magnitude > VIEW_RANGE then
			continue
		end
		if rig.hum.HipHeight ~= rig.hipHeight or not rig.joints.Root.inst.Parent then
			-- the avatar was rescaled or swapped its body parts
			local fresh = build(model)
			if not fresh then
				continue
			end
			fresh.conns = rig.conns
			fresh.weight = rig.weight
			rigs[model] = fresh
			rig = fresh
		end
		rig.weight = mix(rig.weight, if wanted(rig) then 1 else 0, 1 - exp(-12 * dt))
		if rig.weight < 0.01 then
			rig.yaw = select(2, rig.root.CFrame:ToOrientation())
			rig.vel = Vector3.zero
			continue
		end
		animate(rig, dt, now)
		if STOCK then
			overStock(rig)
		end
		for name, cf in out do
			local inst = rig.joints[name].inst
			inst.Transform = if rig.weight > 0.99 then cf else inst.Transform:Lerp(cf, rig.weight)
			rig.wrote[name] = inst.Transform
		end
	end
end

function Locomotion.start()
	local function watch(p: Player)
		local isLocal = p == Players.LocalPlayer
		p.CharacterAdded:Connect(function(c)
			track(c, isLocal)
		end)
		if p.Character then
			track(p.Character, isLocal)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	local poses = require(Hollow:WaitForChild("Combat"):WaitForChild("Poses")) :: any
	poses.before = Locomotion.step
end

return Locomotion
