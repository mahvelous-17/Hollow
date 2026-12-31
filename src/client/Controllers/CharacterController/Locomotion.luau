--!strict
--[[
	Procedural full-body movement animation for player characters (client only).

	Why procedural: Roblox's stock walk and run play at a fixed stride, so feet slide and the body
	never reacts. Here the feet are placed first. A planted foot moves back at exactly the ground
	speed, a two-bone solver bends hip and knee to reach it, and the body leans with the real
	acceleration and turn rate. No animation uploads are needed, and it fits any R15 avatar.

	Standing still plays the swaying clip in Idle, which Aaron picked: leave it as it is. The jog and
	sprint are keyframed in Blender (blender/run_anim.py) and baked into Strides, a row per frame; `gallop`
	is how much of them shows: 1 running forward, 0 otherwise.

	Runs from Poses.before (PreSimulation, after the Animator), so attack poses stack on top.
	Every client animates every player from replicated motion plus the Dodge* attributes.

	Conventions: root space, -Z forward, +X right. Shoulder and hip +X rotation swings the limb
	forward, knee -X bends it, waist and root -X lean forward.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Config = require(Hollow:WaitForChild("Config"))
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local Idle = require(script.Parent:WaitForChild("Idle"))
local Strides = require(script.Parent:WaitForChild("Strides"))
local FlightMotion = require(script.Parent:WaitForChild("FlightMotion"))

local DODGES = Config.Dodges
local DASH_CATCH = 0.2 -- seconds into a dash when the foot comes down to catch it
local DASH_SETTLE = 0.42 -- from there until the pose is gone; it outlasts the dash itself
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
	air: number, fallSpeed: number, grounded: boolean, walk: number,
	dip: number, dipVel: number, drop: number,
	guard: number, weight: number, hipYaw: number, seed: number,
	turn: number, square: number, -- the whole body turned toward a strafe, and how much it may
	bend: number, bendVel: number, bendS: number, bendSVel: number, -- the chest trailing the hips
	dodge: { kind: string, start: number, dir: Vector3? }?,
	conns: { RBXScriptConnection },
}

local Locomotion = {}
--- Called for each step the local player takes: weight 0..1, side 1 right or -1 left.
Locomotion.steering = false -- the local player is holding a direction
Locomotion.onStep = nil :: ((number, number) -> ())?
Locomotion.strafing = false -- the local player is shiftlocked with hands free: the body may turn to where it walks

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
		air = 0, fallSpeed = 0, grounded = true, walk = 1,
		dip = 0, dipVel = 0, drop = 0, guard = 0, weight = 0, hipYaw = 0, seed = math.random() * 100,
		turn = 0, square = 0,
		bend = 0, bendVel = 0, bendS = 0, bendSVel = 0,
		dodge = nil, conns = {},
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
local stepSound: (Rig) -> Sound

local kick: ParticleEmitter? = nil
--- Dust thrown along the ground in `dir`, by a foot that pushes off or skids.
local function kickDust(position: Vector3, dir: Vector3, count: number, power: number)
	local e = kick
	if not e or not e.Parent then
		local att = Instance.new("Attachment")
		att.Name = "HollowKick"
		att.Parent = workspace.Terrain
		e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Enabled = false
		e.EmissionDirection = Enum.NormalId.Front
		e.Color = ColorSequence.new(Color3.fromRGB(168, 162, 156))
		e.LightInfluence = 1
		e.Lifetime = NumberRange.new(0.3, 0.65)
		e.Drag = 6
		e.Acceleration = Vector3.new(0, 2, 0)
		e.SpreadAngle = Vector2.new(12, 34)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-90, 90)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(0.3, 1.7), NumberSequenceKeypoint.new(1, 2.8) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(0.4, 0.68), NumberSequenceKeypoint.new(1, 1) })
		e.Parent = att
		kick = e
	end
	local emitter = e :: ParticleEmitter
	emitter.Speed = NumberRange.new(5 * power, 20 * power);
	(emitter.Parent :: Attachment).WorldCFrame = CFrame.lookAlong(position + Vector3.new(0, 0.3, 0), (dir + Vector3.new(0, 0.18, 0)).Unit)
	emitter:Emit(count)
end

-- What a dash leaves behind: dust thrown back by the push-off, a rush of air, and dust again
-- under the foot that catches it.
local function dashFx(rig: Rig, dir: Vector3)
	local root = rig.root
	local down = Vector3.new(0, rig.stand, 0)
	if rig.grounded then
		kickDust(root.Position - down - dir * 0.6, -dir, 22, 1)
		local scuff = stepSound(rig)
		scuff.Volume, scuff.PlaybackSpeed, scuff.TimePosition = 0.55, 0.62, 0
		scuff:Play()
	end
	for i = 0, 2 do
		task.delay(DASH_CATCH + 0.04 + i * 0.05, function()
			if root.Parent and rig.grounded and rig.dodge and rig.dodge.kind == "Dash" then
				kickDust(root.Position - down + dir * 1.1, dir, 4, 0.45)
			end
		end)
	end
	local s = root:FindFirstChild("HollowDash") :: Sound?
	if not s then
		local new = Instance.new("Sound")
		new.Name = "HollowDash"
		new.SoundId = "rbxassetid://9120972321"
		new.Volume = 0.6
		new.RollOffMode = Enum.RollOffMode.InverseTapered
		new.RollOffMinDistance = 10
		new.RollOffMaxDistance = 110
		new.Parent = root
		s = new
	end
	local rush = s :: Sound
	rush.PlaybackSpeed = 0.82 + math.random() * 0.1
	rush.TimePosition = 0
	rush:Play()
end

local REMOTE_WAIT = 0.25 -- longest another player's dash pose waits for their body to move

--- Start the dash, roll or backstep animation. The local player calls it when the key is pressed.
function Locomotion.dodge(model: Model, kind: string, dir: Vector3?)
	local rig = rigs[model]
	if rig and DODGES[kind] then
		rig.dodge = { kind = kind, start = os.clock(), dir = dir }
		if kind == "Dash" and dir then
			dashFx(rig, dir)
		end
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
				local dir = model:GetAttribute("DodgeDir")
				if type(kind) == "string" then
					-- the news arrives before the smoothed movement does: wait for the body to set off
					local root = (rig :: Rig).root
					local giveUp = os.clock() + REMOTE_WAIT
					while kind == "Dash" and os.clock() < giveUp and root.AssemblyLinearVelocity.Magnitude < 35 do
						RunService.PreAnimation:Wait()
					end
					Locomotion.dodge(model, kind, if typeof(dir) == "Vector3" then dir else nil)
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
local function solveLeg(out: { [string]: CFrame }, side: string, leg: Leg, pelvis: CFrame, target: Vector3, foot: CFrame, pole: Vector3, give: number)
	local hipFrame = pelvis * leg.hip.c0
	local to = target - hipFrame.Position
	local l1, l2 = leg.l1, leg.l2
	local dist = to.Magnitude
	-- a leg nearing full stretch eases into it, or the knee would snap straight
	local slack = give * (l1 + l2)
	local easy = (l1 + l2) * 0.997 - slack
	if slack > 1e-3 and dist > easy then
		dist = easy + slack * (1 - exp((easy - dist) / slack))
	end
	dist = clamp(dist, math.abs(l1 - l2) + 0.05, (l1 + l2) * 0.997)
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
-- coming out of the roll with the chest a little forward and the eyes up
local RISE: { [string]: CFrame } = { Waist = deg(-14, 0, 0), Neck = deg(10, 0, 0) }
-- arms reach for the ground as the roll starts
local REACH: { [string]: CFrame } = {
	RightShoulder = deg(128, 0, 6), LeftShoulder = deg(112, 0, -6),
	RightElbow = deg(28, 0, 0), LeftElbow = deg(36, 0, 0),
}

-- The dash is a lunge, then a catch: a foot plants ahead and the body sits back against the speed.
-- Runners go straight from the lunge into their stride. Every shape is given for a dash forward, to
-- the side and backward, and mixed by the direction. Lengths are in leg lengths, angles in degrees;
-- `tilt` leans the way the dash goes, `lead` is the leg on that side.
type Shape = {
	tilt: number, chest: number, drop: number,
	leadOut: number, leadUp: number, leadPitch: number,
	trailOut: number, trailUp: number, trailPitch: number,
	arm: number, armOut: number, elbow: number, -- both arms
	split: number, -- arm on the far side minus arm on the near side
}
local LUNGE: { [string]: Shape } = {
	Front = {
		tilt = 46, chest = 16, drop = 0.3, leadOut = 0.5, leadUp = 0.34, leadPitch = -6,
		trailOut = -0.95, trailUp = 0.26, trailPitch = -68, arm = -64, armOut = 16, elbow = 10, split = 22,
	},
	Side = {
		tilt = 30, chest = 10, drop = 0.34, leadOut = 0.72, leadUp = 0.16, leadPitch = 0,
		trailOut = -0.78, trailUp = 0.08, trailPitch = -22, arm = 6, armOut = 44, elbow = 34, split = -40,
	},
	Back = {
		tilt = -24, chest = -22, drop = 0.42, leadOut = 0.62, leadUp = 0.2, leadPitch = -40,
		trailOut = -0.86, trailUp = 0.14, trailPitch = 16, arm = 46, armOut = 30, elbow = 16, split = 44,
	},
}
local CATCH: { [string]: Shape } = {
	Front = {
		tilt = 2, chest = 28, drop = 0.46, leadOut = 0.72, leadUp = 0, leadPitch = 8,
		trailOut = -0.72, trailUp = 0.06, trailPitch = -48, arm = 4, armOut = 40, elbow = 34, split = 56,
	},
	Side = {
		tilt = -14, chest = 8, drop = 0.36, leadOut = 0.66, leadUp = 0, leadPitch = 0,
		trailOut = -0.3, trailUp = 0, trailPitch = -8, arm = 16, armOut = 38, elbow = 40, split = 30,
	},
	Back = {
		tilt = -26, chest = -16, drop = 0.5, leadOut = 0.78, leadUp = 0.05, leadPitch = -38,
		trailOut = -0.5, trailUp = 0, trailPitch = 0, arm = 30, armOut = 32, elbow = 34, split = 50,
	},
}
local shape: Shape = table.clone(LUNGE.Front)
--- Mix the shape of this moment into `shape`: `x`, `z` is the direction in body space, `catch` 0..1.
local function shapeDash(x: number, z: number, catch: number)
	local ahead = if z < 0 then "Front" else "Back"
	local a, b = (LUNGE :: any)[ahead], (LUNGE :: any).Side
	local c, d = (CATCH :: any)[ahead], (CATCH :: any).Side
	local side = x * x / math.max(x * x + z * z, 1e-6)
	for key in shape :: any do
		(shape :: any)[key] = mix(mix(a[key], b[key], side), mix(c[key], d[key], side), catch)
	end
end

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
function stepSound(rig: Rig): Sound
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

-- The Blender clips, read at any moment of the stride: a smooth curve through the baked frames, with the
-- jog and sprint mixed by `sprint`, the backpedal by `back`, and the walk by `walk`.
local AT = Strides.Channels
local FRAMES = #Strides.Jog
local function clip(channel: number, phase: number, sprint: number, back: number, walk: number): number
	local x = (phase % 1) * FRAMES
	local i = math.floor(x)
	local t = x - i
	local pace, jog, dash, retreat = Strides.Walk, Strides.Jog, Strides.Sprint, Strides.Back
	local function at(k: number): number
		local n = (i + k) % FRAMES + 1
		return mix(mix(mix(jog[n][channel], dash[n][channel], sprint), retreat[n][channel], back), pace[n][channel], walk)
	end
	local a, b, c, d = at(-1), at(0), at(1), at(2)
	return b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)))
end

local walking = 0 -- how much of the walk shows on the body being posed; set at the top of its stride
local function stride(channel: number, phase: number, sprint: number, back: number): number
	return clip(channel, phase, sprint, back, walking)
end

local LUNGE_HOLD = 0.2 -- seconds of a dash during which the body keeps its angle
local TURN_RATE = 9 -- how quickly the body comes round into a strafe
local TURN_MAX = 620 -- degrees a second
local CHEST_OPEN = 0.2 -- share of that turn the chest gives back, so the neck never twists the full way
--- Facing a target, the whole body turns to walk where it is going and only the head keeps facing ahead.
--- Going backward it cannot turn round without losing sight of the target, so it backpedals, angled the
--- same way. Fighting, blocking, dodging and flying stay square. Returns degrees to the left.
local function turnBody(rig: Rig, rootCF: CFrame, now: number, dt: number): number
	local model = rig.model
	local own = rootCF:VectorToObjectSpace(rig.vel)
	local speed = own.Magnitude
	local may
	if model == Players.LocalPlayer.Character then
		may = Locomotion.strafing
	elseif math.abs(rig.yawRate) < 2.5 then
		may = true -- moving sideways and not turning into it: that player is shiftlocked
	else
		may = rig.square > 0.5
	end
	local dodge = rig.dodge
	local dashing = dodge ~= nil and dodge.kind == "Dash" and now - dodge.start < LUNGE_HOLD
	if
		model:GetAttribute("Flight") ~= nil
		or model:GetAttribute("Attacking") == true
		or model:GetAttribute("Blocking") == true
		or CharacterState.isStunned(model)
		or (dodge ~= nil and dodge.kind ~= "Dash")
	then
		may = false
	end
	rig.square = mix(rig.square, if may then 1 else 0, 1 - exp(-14 * dt))
	if dashing and may then
		return rig.turn -- the lunge plays in whatever direction the body already had
	end
	local goal = 0
	if may and speed > 1.5 then
		local x, z = own.X / speed, own.Z / speed
		goal = math.deg(if z <= 0.25 then math.atan2(-x, -z) else math.atan2(x, z)) * rig.square
	end
	local step = (goal - rig.turn) * (1 - exp(-(if may then TURN_RATE else 18) * dt))
	rig.turn += clamp(step, -TURN_MAX * dt, TURN_MAX * dt)
	return rig.turn
end

local out: { [string]: CFrame } = {}
local rested: Idle.Pose = {}

local function animate(rig: Rig, dt: number, now: number)
	local root = rig.root
	local rootCF = root.CFrame
	local L = rig.legLen
	local up = Vector3.yAxis

	-- ---- motion, relative to whatever we stand on (trains move)
	local hit = workspace:Raycast(rootCF.Position, Vector3.new(0, -(rig.stand + 1.1), 0), rig.params)
	local v = root.AssemblyLinearVelocity
	local vy = v.Y
	local flight = FlightMotion.of(rig.model, root)
	local flying = flight ~= nil and flight.mode ~= nil
	local grounded = hit ~= nil and vy < 12 and not flying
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

	-- from here on rootCF is the turned body: everything is posed as if it simply ran forward
	local turn = turnBody(rig, rootCF, now, dt)
	rootCF *= CFrame.Angles(0, rad(turn), 0)
	local vel = rootCF:VectorToObjectSpace(rig.vel)
	local acc = rootCF:VectorToObjectSpace(rig.acc)
	local speed = vel.Magnitude
	local moving = smooth((speed - 0.3) / 2.2)
	local run = smooth((speed - 5) / 6)
	local sprint = smooth((speed - 14) / 6)
	local dir = if speed > 0.2 then vel / speed else Vector3.new(0, 0, -1)

	-- ---- landing
	if not grounded then
		rig.fallSpeed = if flying then 0 else math.max(rig.fallSpeed, -vy)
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

	local ready = rig.model:GetAttribute("MarrowOut") == true
	rig.guard = mix(rig.guard, if ready then 1 else 0, 1 - exp(-6 * dt))
	local guard = rig.guard

	-- ---- stride: cadence rises with speed, and a foot is down only as long as the leg can reach
	local turning = smooth((math.abs(rig.yawRate) - 1.2) / 3) * (1 - moving) -- small steps while turning on the spot
	-- Up to walking speed it is the walk; the jog is the pace with the kagune out.
	rig.walk = mix(rig.walk, 1 - smooth((speed - 9) / 1.1), 1 - exp(-12 * dt))
	walking = rig.walk
	local gallop = math.max(run, smooth((speed - 0.5) / 3) * walking) -- how much of the Blender clips shows
	-- Facing a target, the legs run whichever way we go: forward and sideways on the jog, backward on the
	-- backpedal. From the hips up we square up to the target as soon as we stop going forward.
	local back = smooth((dir.Z - 0.05) / 0.35)
	local brace = smooth((dir.Z + 0.75) / 0.6)
	local cadence = mix((0.9 + 0.041 * speed) * mix(1, 1.2, back), 0.5 + 0.08 * speed, walking) * math.max(moving, turning * 0.9) -- strides per second
	local last = rig.phase
	rig.phase = (rig.phase + cadence * dt) % 1
	local phase = rig.phase
	-- a foot lands when its half of the cycle wraps round
	if grounded and moving > 0.6 and dt < 0.05 then
		for _, leg in rig.legs do
			if (phase + leg.phase) % 1 < (last + leg.phase) % 1 then
				footfall(rig, leg, speed, sprint)
			end
		end
	end
	local halfMax = L * mix(0.42, 0.62, sprint) * mix(1, 0.72, math.abs(dir.X)) -- shorter sidesteps
	local duty = if cadence > 0.1 then clamp(2 * halfMax * cadence / math.max(speed, 0.1), 0.18, 0.62) else 0.62
	local half = if cadence > 0.1 then math.min(speed * duty / cadence / 2, halfMax * 1.15) else 0
	local lift = L * (0.07 + 0.2 * run + 0.17 * sprint)
	local heelUp = 0.13 * (0.4 + 0.6 * run) * L -- ankle height at toe-off
	local toePitch = -38 * (0.5 + 0.5 * run)
	-- The baked foot is on the ground for a fixed share of the stride; stretch its path so that it slides
	-- back by exactly the ground covered in that time.
	local beat = math.max(cadence, 0.1)
	local touch, leave = clip(AT.Along, 0, sprint, back, 0) / 1000 * L, clip(AT.Along, Strides.Down, sprint, back, 0) / 1000 * L
	local fit = clamp(speed * Strides.Down / beat / (touch - leave), 0.3, 1.2)
	local heelOn, toeOff = clip(AT.Along, 0, 0, 0, 1) / 1000 * L, clip(AT.Along, Strides.WalkDown, 0, 0, 1) / 1000 * L
	local walkFit = clamp(speed * Strides.WalkDown / beat / (heelOn - toeOff), 0.2, 1.4)
	local vigour = 1 + 0.12 * math.noise(now * 0.7, rig.seed) -- no two strides swing quite the same

	-- ---- pelvis
	local bob = cos(2 * TAU * (phase - duty / 2)) -- 1 when a leg is under the body
	local swing = cos(TAU * phase) -- 1 when the right leg is in front
	local y = -L * (0.025 + (0.05 * run + 0.03 * sprint) * (1 - gallop) + 0.05 * guard * (1 - run))
	y += moving * mix(0.022, -0.05, run) * (1 - gallop) * L * bob + stride(AT.HipY, phase, sprint, back) / 1000 * L * gallop
	local forward = clamp(-acc.Z, -75, 75)
	local kick = forward * (if forward > 0 then 0.17 else 0.24) + 4 * guard - dip / L * 40 -- reaction to forces
	local leanF = mix(2.5 * run + 9 * sprint, mix(mix(11 + 23 * sprint, 9, brace), 1.5, walking), gallop) + kick
	local leanS = clamp(rig.yawRate * speed * 0.16, -15, 15) - clamp(acc.X, -60, 60) * 0.09
		- dir.X * 6 * brace * gallop * (1 - 0.6 * walking) -- into a sidestep
	leanF *= 1 - air * 0.6
	leanS *= 1 - air
	-- The chest hangs on a soft spring behind the hips, so starts, stops and turns ripple up the body
	-- and settle instead of every part arriving on the same frame.
	for _ = 1, steps do
		rig.bendVel += (130 * (kick - rig.bend) - 14 * rig.bendVel) * h
		rig.bend += rig.bendVel * h
		rig.bendSVel += (130 * (leanS - rig.bendS) - 14 * rig.bendSVel) * h
		rig.bendS += rig.bendSVel * h
	end
	-- hips turn toward the travel direction while the chest keeps facing ahead
	local travel = math.atan2(-dir.X, if dir.Z <= 0.25 then -dir.Z else dir.Z)
	if dir.Z > 0.25 then
		travel = -travel -- walking backwards the hips open the other way
	end
	-- eased, because the side flips when a runner turns back on themselves
	rig.hipYaw = mix(rig.hipYaw, clamp(math.deg(travel), -65, 65) * mix(0.55, 0.72, brace * gallop) * moving, 1 - exp(-13 * dt))
	local hipYaw = rig.hipYaw

	local breath = sin(now * 1.75)
	local sway = sin(now * 0.62) * (1 - moving) * (1 - guard * 0.5)
	-- the hips tilt a few degrees with each step and no more: big hip rolls read as a skip from behind
	local pelvisSwing = mix(swing * (4 + 5 * run), stride(AT.HipYaw, phase, sprint, back) / 10, gallop) * moving
	local stepRoll = sin(TAU * phase) * 2.2 * (1 - gallop) * moving
	local shift = stride(AT.HipX, phase, sprint, back) / 1000 * L * gallop -- the trunk rocks over the standing foot

	rig.drop = mix(rig.drop, clamp(math.min(rig.legs[1].ground, rig.legs[2].ground), -0.45 * L, 0), 1 - exp(-12 * dt))
	local pelvis = rig.pelvis0
		+ Vector3.new(sway * 0.05 * L, y + dip + rig.drop * (1 - air) + breath * 0.008, 0)
	pelvis += Vector3.new(shift, 0, 0)
	pelvis *= CFrame.Angles(0, rad(hipYaw + pelvisSwing), 0)
		* deg(-leanF * 0.45 - stride(AT.HipPitch, phase, sprint, back) / 10 * gallop, 0, leanS * 0.6 + sway * 1.6 + stepRoll - stride(AT.HipRoll, phase, sprint, back) / 10 * gallop)

	-- ---- standing still: the swaying idle, still pushed around by stops and landings
	local still = (1 - moving) * (1 - air) * (1 - 0.8 * guard)
	if still > 0 then
		local offset = Idle.sample(rested, now + rig.seed)
		local swayed = rig.pelvis0 + Vector3.new(offset.X * L, offset.Y * L + dip + rig.drop, offset.Z * L)
		swayed *= deg(-kick * 0.4, 0, leanS * 0.6) * rested.Root
		pelvis = pelvis:Lerp(swayed, still)
	end

	-- ---- dodge progress
	local dodge = rig.dodge
	local rollW, stepW, dashW, k = 0, 0, 0, 0
	local dashDir = Vector3.new(0, 0, -1)
	local dashAxis = Vector3.new(-1, 0, 0) -- turning about this leans the way the dash goes
	if dodge then
		local age = now - dodge.start
		k = age / DODGES[dodge.kind].Duration
		if k >= 1 and (dodge.kind ~= "Dash" or age >= DASH_CATCH + DASH_SETTLE) then
			rig.dodge = nil
		elseif dodge.kind == "Roll" then
			rollW = smooth(k / 0.13) * (1 - smooth((k - 0.62) / 0.3))
		elseif dodge.kind == "Dash" then
			-- whoever keeps running skips most of the catch
			local stays = if rig.model == Players.LocalPlayer.Character and Locomotion.steering then 0.25 else 1
			local lunge = smooth(age / 0.05) * (1 - smooth((age - DASH_CATCH) / 0.12))
			local catch = smooth((age - DASH_CATCH) / 0.1) * (1 - smooth((age - DASH_CATCH - 0.14) / (DASH_SETTLE - 0.14))) * stays * (1 - air)
			dashW = math.min(lunge + catch, 1)
			dashDir = rootCF:VectorToObjectSpace(dodge.dir or rootCF.LookVector)
			dashAxis = up:Cross(dashDir).Unit
			shapeDash(dashDir.X, dashDir.Z, catch / math.max(lunge + catch, 1e-3))
			pelvis = pelvis.Rotation:Lerp(ID, dashW) + (pelvis.Position - Vector3.new(0, shape.drop * L * dashW, 0))
			pelvis *= CFrame.fromAxisAngle(dashAxis, rad(shape.tilt * dashW))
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
			along = half * (1 - 2 * u)
			local heel = smooth((u - 0.55) / 0.45) -- roll onto the toes before leaving the ground
			pitch = mix(10 * (1 - smooth(u / 0.25)), toePitch, heel)
			raise = heel * heelUp
		else
			local s = (p - duty) / (1 - duty)
			along = half * -cos(math.pi * s)
			raise = sin(math.pi * s ^ 0.82) * lift + (1 - smooth(s / 0.4)) * heelUp
			pitch = mix(toePitch, 10, smooth(s))
		end
		-- walking backwards or sideways the foot stays flatter
		pitch *= clamp(-dir.Z, 0.15, 1)
		if gallop > 0 then
			local ran = if p < Strides.Down
				then mix(touch, leave, p / Strides.Down)
				else clip(AT.Along, p, sprint, back, 0) / 1000 * L
			local walked = if p < Strides.WalkDown
				then mix(heelOn, toeOff, p / Strides.WalkDown)
				else clip(AT.Along, p, 0, 0, 1) / 1000 * L
			along = mix(along, mix(ran * fit, walked * walkFit, walking), gallop)
			raise = mix(raise, math.max(stride(AT.Raise, p, sprint, back), 0) / 1000 * L, gallop)
			pitch = mix(pitch, stride(AT.FootPitch, p, sprint, back) / 10 * (1 - 0.5 * math.abs(dir.X) * brace) * mix(1, -0.4, back * walking), gallop)
		end
		local gait = math.max(moving, turning)
		raise *= if moving > 0.01 then gait else turning * 0.8
		pitch *= moving

		local rest = leg.rest
		-- A walking foot turns about whatever touches the ground, the heel as it lands and the ball as it
		-- pushes off. Turned about the ankle, the sole skids backward and the feet outrun the body.
		local pivot = 0
		local grip = walking * gallop * math.max(if p < Strides.WalkDown then 1 else 1 - smooth((p - Strides.WalkDown) / 0.12), smooth((p - 0.9) / 0.1))
		if grip > 0.001 then
			local r, h = 0.286 * L, rest.Y + rig.stand -- ankle to the end of the sole, along and down
			local c, s = cos(rad(pitch)), sin(rad(math.abs(pitch)))
			pivot = (r - r * c + h * s) * (if pitch < 0 then 1 else -1) * grip
			raise = mix(raise, r * s + h * c - h, grip)
		end
		local stance = (1 - moving) * (1 - 0.35 * turning)
		-- idle: feet a little apart, one slightly ahead; ready stance: wider and staggered
		local x = rest.X * mix(1.12, mix(mix(0.9, 1.15, brace), mix(1, 1.2, brace), run), moving) + leg.side * 0.1 * guard * stance * L
		-- Each foot lands under the body and swings out around the standing leg. Kept straight ahead of its
		-- hip, it moves only toward or away from someone in front, and the legs read as pistons.
		x += leg.side * stride(AT.FootOut, p, sprint, back) / 1000 * L * gallop * (1 - brace) * moving
		local z = rest.Z - leg.side * stance * L * mix(0.04, -0.2, guard)
		-- the feet stay either side of the hips, so they never cross when the hips turn into a sidestep
		local base = CFrame.Angles(0, rad(hipYaw * brace), 0) * Vector3.new(x, 0, z)
		local target = base + Vector3.new(0, rest.Y + raise, 0) + dir * along * moving - Vector3.new(0, 0, pivot)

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
			local rise = smooth((vy + 45) / 95)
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

		if dashW > 0 then
			local lead = leg.side == (if dashDir.X < -0.3 then -1 else 1)
			local reach = dashDir * L * (if lead then shape.leadOut else shape.trailOut)
			local height = (if lead then shape.leadUp else shape.trailUp) * L
			target = target:Lerp(Vector3.new(x, rest.Y + height + leg.ground * planted, 0) + reach, dashW)
			pitch = mix(pitch, if lead then shape.leadPitch else shape.trailPitch, dashW)
		end

		local tilt = ID
		local n = leg.normal.Unit
		local axis = up:Cross(n)
		if axis.Magnitude > 0.02 and n.Y > 0.6 then
			tilt = CFrame.fromAxisAngle(axis.Unit, math.asin(clamp(axis.Magnitude, 0, 1)) * planted * (1 - run * 0.5))
		end
		local footYaw = hipYaw * 0.8 - leg.side * mix(7, 1 + 6 * gallop, moving) - leg.side * 8 * guard * stance
		local foot = tilt * CFrame.Angles(0, rad(footYaw), 0) * deg(pitch, 0, 0)
		local pole = (CFrame.Angles(0, rad(footYaw), 0) * Vector3.new(0, 0, -1))
		solveLeg(out, side, leg, pelvis, target, foot, pole, 0.1 * gallop)
	end

	-- ---- spine and head
	local chestYaw = -(hipYaw + pelvisSwing) - swing * (5 + 7 * run) * moving - 9 * guard * (1 - moving)
	local fold = -leanF * 0.55 - 3 * guard + breath * 1.1 * (1 - run)
	out.Waist = deg(fold - air * 7, chestYaw, leanS * 0.4 - sway * 1.8)
	-- the head stays level and looks into the turn first
	local look = clamp(rig.yawRate * 5.5, -34, 34)
	out.Neck = deg(leanF * 0.62 + 2 * guard - breath * 0.6 + air * 4, swing * 5 * moving * (0.6 + 0.4 * run) + look + 7 * guard * (1 - moving), -leanS * 0.6)
	if gallop > 0 then
		-- The lean always points straight ahead. Turned with the shoulders, it rocks the body from side to
		-- side when seen from the front, so most of the twist goes around the leaning spine.
		local wind = stride(AT.ChestYaw, phase, sprint, brace) / 10
		local nod = stride(AT.ChestPitch, phase, sprint, brace) / 10
		local rock = stride(AT.ChestRoll, phase, sprint, brace) / 10
		local lateF = leanF - kick + rig.bend
		local chest = CFrame.Angles(0, rad(wind * 0.25), 0)
			* deg(-lateF - nod - air * 7, 0, rig.bendS - rock)
			* CFrame.Angles(0, rad(wind * 0.75), 0)
		-- the head rides on the chest a moment late; held perfectly still it looks like a machine's
		local settle = stride(AT.ChestPitch, phase - 0.07, sprint, brace) / 10
		local head = CFrame.Angles(0, rad(wind * 0.2 + look), 0) * deg(-lateF * 0.3 - settle * 0.5 - air * 3, 0, leanS * 0.4 - rock * 0.35)
		local waist, neck = rig.joints.Waist, rig.joints.Neck
		out.Waist = out.Waist:Lerp((pelvis.Rotation * waist.r0):Inverse() * chest * waist.r1, gallop)
		out.Neck = out.Neck:Lerp((chest * neck.r0):Inverse() * head * neck.r1, gallop)
	end
	if still > 0 then
		local waist, neck = rig.joints.Waist, rig.joints.Neck
		local chest = deg(-rig.bend - 13 * stepW, 0, rig.bendS) * rested.Root * rested.Waist
		-- the eyes stay ahead: keep only part of what the body does
		local head = CFrame.Angles(0, rad(look), 0) * deg(-rig.bend * 0.3 - 5 * stepW, 0, rig.bendS * 0.35)
			* ID:Lerp(rested.Root * rested.Waist * rested.Neck, 0.6)
		out.Waist = out.Waist:Lerp((pelvis.Rotation * waist.r0):Inverse() * chest * waist.r1, still)
		out.Neck = out.Neck:Lerp((chest * neck.r0):Inverse() * head * neck.r1, still)
	end

	if dashW > 0 then
		-- the chest goes further than the hips, and the eyes stay on where you look
		out.Waist = out.Waist:Lerp(CFrame.fromAxisAngle(dashAxis, rad(shape.chest)), dashW)
		out.Neck = out.Neck:Lerp(CFrame.fromAxisAngle(dashAxis, rad(-0.8 * (shape.tilt + shape.chest))), dashW)
	end

	-- ---- arms: opposite the legs, elbows close up with speed
	local amp = (15 + 17 * run + 20 * sprint) * moving
	local elbow = mix(13 + 7 * moving, 72, run) + 14 * sprint
	for i, side in { "Right", "Left" } do
		local s = if i == 1 then 1 else -1
		local a = cos(TAU * (phase - 0.03)) * -s -- 1 when this arm is in front
		local px = a * amp + 3 - 8 * sprint + breath * 0.8 * (1 - moving)
		local pz = mix(8, 11, run) + breath * 1.1 * (1 - moving)
		local yawIn = 10 * run + math.max(a, 0) * 12 * run
		local e = elbow + a * (8 + 10 * run) * moving
		local wrist = 0
		if gallop > 0 then
			local q = if s == 1 then phase else phase + 0.485 -- the left hand a moment behind
			local loose = 1 + 0.16 * math.noise(now * 0.9, rig.seed, s * 7) -- nor are the two arms ever twins
			px = mix(px, stride(AT.Swing, q, sprint, brace) / 10 * vigour * loose + rig.bendVel * 0.05, gallop)
			pz = mix(pz, stride(AT.Out, q, sprint, brace) / 10, gallop)
			yawIn = mix(yawIn, stride(AT.In, q, sprint, brace) / 10, gallop)
			e = mix(e, stride(AT.Elbow, q, sprint, brace) / 10 * (2 - loose), gallop)
			wrist = stride(AT.Wrist, q, sprint, brace) / 10 * gallop * (1 - air)
		end
		-- ready stance: hands up and forward, the front one higher
		local g = guard * (1 - 0.7 * run)
		px = mix(px, if s == 1 then 14 else 30, g * 0.8)
		e = mix(e, if s == 1 then 52 else 62, g * 0.8)
		pz = mix(pz, 14, g)
		if air > 0.01 then
			local rise = smooth((vy + 45) / 95)
			px = mix(px, mix(18, if s == 1 then -28 else 48, rise), air)
			pz = mix(pz, mix(33, 17, rise), air)
			e = mix(e, mix(34, 46, rise), air)
		end
		px += stepW * 24
		pz += stepW * 16 - dip / L * 40
		out[side .. "Shoulder"] = deg(px, s * yawIn, s * pz)
		out[side .. "Elbow"] = deg(math.max(e, 2), 0, 0)
		if still > 0 then
			-- the arms swing on for a moment when the body stops
			local late = clamp(rig.bendVel * 0.11, -26, 26)
			local arm = still * (1 - 0.7 * stepW)
			local hang = deg(late - dip / L * 30, 0, s * (math.abs(late) * 0.2 - dip / L * 40) + clamp(rig.bendSVel * 0.06, -12, 12))
			out[side .. "Shoulder"] = out[side .. "Shoulder"]:Lerp(hang * rested[side .. "Shoulder"], arm)
			out[side .. "Elbow"] = out[side .. "Elbow"]:Lerp(deg(math.abs(late) * 0.5, 0, 0) * rested[side .. "Elbow"], arm)
		end
		if dashW > 0 then
			local near = s == (if dashDir.X < -0.3 then -1 else 1)
			local half2 = shape.split * (if near then -0.5 else 0.5)
			out[side .. "Shoulder"] = out[side .. "Shoulder"]:Lerp(deg(shape.arm + half2, 0, s * (shape.armOut + half2 * 0.5)), dashW)
			out[side .. "Elbow"] = out[side .. "Elbow"]:Lerp(deg(shape.elbow, 0, 0), dashW)
		end
		out[side .. "Wrist"] = deg(wrist, 0, 0)
	end

	-- ---- flight: hung from the wings, upright to hover and stretched out flat at speed
	if flight then
		local w = smooth(flight.w) * (1 - 0.6 * dashW) * (1 - rollW)
		local flatOut = clamp(flight.pitch / 68, 0, 1)
		local stroke = cos(flight.angle - 0.9) * flight.power -- the body answers a moment after the wings
		local about = CFrame.new(0, 0.3 - 0.32 * stroke, 0)
			* CFrame.Angles(0, 0, rad(flight.bank))
			* deg(-flight.pitch - 3 * stroke, 0, 0)
		pelvis = pelvis:Lerp(about * rig.pelvis0, w)
		local function pose(name: string, goal: CFrame)
			out[name] = out[name]:Lerp(goal, w)
		end
		pose("Waist", deg(6 + 10 * flatOut + 4 * stroke, 0, 0))
		pose("Neck", deg(math.min(flight.pitch * 0.62, 46), clamp(rig.yawRate * 5, -30, 30), 0))
		for _, side in { "Right", "Left" } do
			local s = if side == "Right" then 1 else -1
			local drift = 4 * sin(now * 1.9 + s) * (1 - flatOut) -- the legs never hang quite still
			local front = if s == 1 then 1 else 0 -- one knee drawn up, the other leg trailing
			pose(side .. "Hip", deg(mix(6 + 20 * front, -10 + 8 * front, flatOut) + drift + 6 * stroke, 0, s * 4))
			pose(side .. "Knee", deg(-mix(22 + 34 * front, 8 + 12 * front, flatOut) + drift, 0, 0))
			pose(side .. "Ankle", deg(-34, 0, 0))
			pose(side .. "Shoulder", deg(mix(-8, -34, flatOut) - 5 * stroke, 0, s * (mix(34, 18, flatOut) + 5 * stroke)))
			pose(side .. "Elbow", deg(mix(32, 12, flatOut), 0, 0))
			pose(side .. "Wrist", ID)
		end
	end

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
		local uncurl = smooth((k - 0.4) / 0.24) -- the back opens as the turn ends, so the chest comes up once
		for name, tuck in TUCK do
			local goal = tuck
			local r = REACH[name]
			if r then
				goal = tuck:Lerp(r, reach)
			end
			if name == "Waist" or name == "Neck" then
				goal = goal:Lerp(RISE[name], uncurl)
			end
			out[name] = out[name]:Lerp(goal, rollW)
		end
		local waist, neck = rig.joints.Waist, rig.joints.Neck
		-- ride up over whatever is underneath, so head and shoulders never sink into the ground
		local back = pelvis * waist.c0 * out.Waist * waist.c1:Inverse()
		local skull = back * neck.c0 * out.Neck * neck.c1:Inverse()
		local lowest = math.min(skull.Position.Y - 0.3 * L, back.Position.Y - 0.36 * L)
		pelvis += Vector3.new(0, math.max(-rig.stand - lowest, 0), 0)
	end

	-- ---- turned into a strafe: the head stays on the target
	if math.abs(turn) > 0.05 then
		local waist, neck = rig.joints.Waist, rig.joints.Neck
		local hips = pelvis.Rotation * waist.r0
		local chest = hips * out.Waist * waist.r1:Inverse()
		local skull = chest * neck.r0 * out.Neck * neck.r1:Inverse()
		chest = CFrame.Angles(0, rad(-turn * CHEST_OPEN), 0) * chest
		skull = CFrame.Angles(0, rad(-turn), 0) * skull
		out.Waist = hips:Inverse() * chest * waist.r1
		out.Neck = (chest * neck.r0):Inverse() * skull * neck.r1
		pelvis = CFrame.Angles(0, rad(turn), 0) * pelvis
	end
	out.Root = rig.joints.Root.c0:Inverse() * pelvis * rig.joints.Root.c1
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
		for name, cf in out do
			local inst = rig.joints[name].inst
			inst.Transform = if rig.weight > 0.99 then cf else inst.Transform:Lerp(cf, rig.weight)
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
