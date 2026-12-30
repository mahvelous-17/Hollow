--!strict
--[[
	Procedural pose layer for combat (client only).

	Why procedural: keyframed Animation assets must be uploaded and owned by the
	experience. These poses work in any place with no uploads, stack on top of the
	walk/idle animation, and support hitstop (freeze) natively. When real animation
	assets are made later, swap Poses.play for AnimationTrack:Play in one place.

	Every frame (PreSimulation, after the Animator wrote its pose) we multiply an
	offset onto each R15 Motor6D.Transform. Rigs without an Animator (some NPCs)
	are handled by remembering the base we wrote over.

	Joint values are { rx, ry, rz } in degrees, optional { .., px, py, pz } studs.
	Axis notes (R15, joint space): Shoulder +X raises the arm forward, Shoulder +Z
	raises the right arm outward (use -Z for the left), Waist +Y twists left,
	Waist +X leans back.
]]

local RunService = game:GetService("RunService")

local DevourPoses = require(script.Parent:WaitForChild("DevourPoses"))


export type Key = { t: number, ease: string?, joints: { [string]: { number } } }

type Track = {
	name: string,
	keys: { { t: number, ease: string, cf: { [string]: CFrame } } },
	duration: number,
	start: number,
	frozenFor: number,
	freezeUntil: number,
	speed: number,
	-- offsets the previous pose was showing when this one started; blended out
	-- over BLEND_IN so a combo cancel doesn't snap the body back to neutral
	from: { [string]: CFrame }?,
}

type Rig = {
	model: Model,
	motors: { [string]: any }, -- Motor6D, or AnimationConstraint on newer avatars (same Transform)
	track: Track?,
	stance: { [string]: CFrame }?,
	wantStance: boolean,
	stanceShare: number, -- 0..1
	lastOff: { [string]: CFrame }?,
	written: { [any]: CFrame },
	base: { [any]: CFrame },
}

local Poses = {}

-- Set by the movement animation (CharacterController.Locomotion). Runs first in the same step, so
-- attack poses always stack on top of the walk, run or roll it wrote this frame.
Poses.before = nil :: ((number) -> ())?
-- Set by DownController. Runs last, for bodies that nothing else may pose (lying, devouring).
Poses.after = nil :: ((number) -> ())?

local R = math.rad

local function cfOf(j: { number }): CFrame
	local rot = CFrame.Angles(R(j[1] or 0), R(j[2] or 0), R(j[3] or 0))
	if j[4] or j[5] or j[6] then
		return CFrame.new(j[4] or 0, j[5] or 0, j[6] or 0) * rot
	end
	return rot
end

local EASE: { [string]: (number) -> number } = {
	linear = function(a)
		return a
	end,
	out = function(a)
		return 1 - (1 - a) ^ 3
	end,
	sine = function(a)
		return (1 - math.cos(math.pi * a)) / 2
	end,
	inout = function(a)
		return if a < 0.5 then 4 * a ^ 3 else 1 - (-2 * a + 2) ^ 3 / 2
	end,
	back = function(a)
		local c1, c3 = 1.70158, 2.70158
		return 1 + c3 * (a - 1) ^ 3 + c1 * (a - 1) ^ 2
	end,
}

-- Mirror a key list left <-> right (swap joint names, flip Y and Z rotation, X position).
local function mirrorKeys(keys: { Key }): { Key }
	local out = {}
	for i, k in keys do
		local joints = {}
		for name, j in k.joints do
			local other = name
			if string.find(name, "Right") then
				other = string.gsub(name, "Right", "Left")
			elseif string.find(name, "Left") then
				other = string.gsub(name, "Left", "Right")
			end
			joints[other] = { j[1] or 0, -(j[2] or 0), -(j[3] or 0), -(j[4] or 0), j[5] or 0, j[6] or 0 }
		end
		out[i] = { t = k.t, ease = k.ease, joints = joints }
	end
	return out
end

-- ----------------------------------------------------------------- pose data
local lash1: { Key } = {
	{ t = 0, joints = {} },
	{
		t = 0.12,
		ease = "inout",
		joints = {
			Root = { 0, -12, 0, 0, -0.25, 0 },
			Waist = { 6, -38, 0 },
			Neck = { 0, 26, 0 },
			RightShoulder = { 25, -20, 80 },
			RightElbow = { 30, 0, 0 },
			LeftShoulder = { 35, 0, -18 },
			LeftElbow = { 45, 0, 0 },
			RightHip = { 18, 0, 0 },
			RightKnee = { -24, 0, 0 },
			LeftHip = { -8, 0, 0 },
		},
	},
	{
		t = 0.21,
		ease = "back", -- overshoot into the contact pose: the snap that sells the hit
		joints = {
			Root = { 0, 10, 0, 0, -0.35, 0 },
			Waist = { -8, 34, 0 },
			Neck = { 0, -22, 0 },
			RightShoulder = { 85, 45, 20 },
			RightElbow = { 8, 0, 0 },
			LeftShoulder = { -15, 0, -30 },
			LeftElbow = { 50, 0, 0 },
			RightHip = { 10, 0, 0 },
			RightKnee = { -18, 0, 0 },
			LeftHip = { 6, 0, 0 },
			LeftKnee = { -14, 0, 0 },
		},
	},
	{
		t = 0.30,
		ease = "sine", -- starts at rest like "back" ends: no speed jump after contact
		joints = {
			Root = { 0, 8, 0, 0, -0.3, 0 },
			Waist = { -6, 28, 0 },
			Neck = { 0, -18, 0 },
			RightShoulder = { 70, 40, 18 },
			RightElbow = { 14, 0, 0 },
			LeftShoulder = { -10, 0, -25 },
			LeftElbow = { 45, 0, 0 },
		},
	},
	{ t = 0.46, ease = "inout", joints = {} },
}

local lash3: { Key } = {
	{ t = 0, joints = {} },
	{
		t = 0.13,
		ease = "inout",
		joints = {
			Root = { 0, 0, 0, 0, -0.1, 0.15 },
			Waist = { 18, 0, 0 },
			Neck = { -12, 0, 0 },
			RightShoulder = { 140, 0, 35 },
			RightElbow = { 30, 0, 0 },
			LeftShoulder = { 140, 0, -35 },
			LeftElbow = { 30, 0, 0 },
		},
	},
	{
		t = 0.22,
		ease = "back", -- overshoot into the contact pose: the snap that sells the hit
		joints = {
			Root = { -6, 0, 0, 0, -0.45, -0.2 },
			Waist = { -24, 0, 0 },
			Neck = { 14, 0, 0 },
			RightShoulder = { 40, 25, -35 },
			RightElbow = { 12, 0, 0 },
			LeftShoulder = { 40, -25, 35 },
			LeftElbow = { 12, 0, 0 },
			RightHip = { 22, 0, 0 },
			RightKnee = { -30, 0, 0 },
			LeftHip = { -10, 0, 0 },
		},
	},
	{
		t = 0.32,
		ease = "sine",
		joints = {
			Root = { -5, 0, 0, 0, -0.4, -0.15 },
			Waist = { -20, 0, 0 },
			Neck = { 12, 0, 0 },
			RightShoulder = { 35, 20, -30 },
			LeftShoulder = { 35, -20, 30 },
			RightHip = { 18, 0, 0 },
			RightKnee = { -26, 0, 0 },
		},
	},
	{ t = 0.50, ease = "inout", joints = {} },
}

local lash4: { Key } = {
	{ t = 0, joints = {} },
	{
		t = 0.26,
		ease = "inout",
		joints = {
			Root = { 8, 0, 0, 0, -0.55, 0.3 },
			Waist = { 28, 0, 0 },
			Neck = { -20, 0, 0 },
			RightShoulder = { 165, 0, 28 },
			RightElbow = { 10, 0, 0 },
			LeftShoulder = { 165, 0, -28 },
			LeftElbow = { 10, 0, 0 },
			RightHip = { 30, 0, 0 },
			RightKnee = { -48, 0, 0 },
			LeftHip = { 30, 0, 0 },
			LeftKnee = { -48, 0, 0 },
		},
	},
	{
		t = 0.30,
		ease = "linear",
		joints = {
			Root = { 10, 0, 0, 0, -0.45, 0.35 },
			Waist = { 32, 0, 0 },
			Neck = { -24, 0, 0 },
			RightShoulder = { 172, 0, 24 },
			LeftShoulder = { 172, 0, -24 },
			RightHip = { 26, 0, 0 },
			RightKnee = { -40, 0, 0 },
			LeftHip = { 26, 0, 0 },
			LeftKnee = { -40, 0, 0 },
		},
	},
	{
		t = 0.38,
		ease = "back", -- overshoot into the contact pose: the snap that sells the hit
		joints = {
			Root = { -10, 0, 0, 0, -0.95, -0.35 },
			Waist = { -30, 0, 0 },
			Neck = { 26, 0, 0 },
			RightShoulder = { 30, 0, 18 },
			RightElbow = { 6, 0, 0 },
			LeftShoulder = { 30, 0, -18 },
			LeftElbow = { 6, 0, 0 },
			RightHip = { 55, 0, 0 },
			RightKnee = { -70, 0, 0 },
			LeftHip = { -5, 0, 0 },
			LeftKnee = { -55, 0, 0 },
		},
	},
	{
		t = 0.58,
		ease = "sine",
		joints = {
			Root = { -9, 0, 0, 0, -0.85, -0.3 },
			Waist = { -26, 0, 0 },
			Neck = { 22, 0, 0 },
			RightShoulder = { 28, 0, 20 },
			LeftShoulder = { 28, 0, -20 },
			RightHip = { 50, 0, 0 },
			RightKnee = { -66, 0, 0 },
			LeftHip = { -4, 0, 0 },
			LeftKnee = { -50, 0, 0 },
		},
	},
	{ t = 0.80, ease = "inout", joints = {} },
}

local skewer: { Key } = {
	{ t = 0, joints = {} },
	{
		t = 0.18,
		ease = "inout",
		joints = {
			Root = { 0, -14, 0, 0, -0.3, 0.25 },
			Waist = { 10, -28, 0 },
			Neck = { 0, 22, 0 },
			RightShoulder = { -30, 0, 25 },
			RightElbow = { 75, 0, 0 },
			LeftShoulder = { 80, 0, -10 },
			LeftElbow = { 15, 0, 0 },
			RightHip = { -10, 0, 0 },
			LeftHip = { 22, 0, 0 },
			LeftKnee = { -30, 0, 0 },
		},
	},
	{
		t = 0.27,
		ease = "back", -- overshoot into the contact pose: the snap that sells the hit
		joints = {
			Root = { -6, 12, 0, 0, -0.4, -0.35 },
			Waist = { -18, 20, 0 },
			Neck = { 10, -16, 0 },
			RightShoulder = { 92, 0, 0 },
			RightElbow = { 0, 0, 0 },
			LeftShoulder = { -25, 0, -20 },
			LeftElbow = { 40, 0, 0 },
			RightHip = { 30, 0, 0 },
			RightKnee = { -36, 0, 0 },
			LeftHip = { -18, 0, 0 },
		},
	},
	{
		t = 0.40,
		ease = "sine",
		joints = {
			Root = { -4, 10, 0, 0, -0.35, -0.3 },
			Waist = { -12, 16, 0 },
			RightShoulder = { 70, 0, 6 },
			RightElbow = { 30, 0, 0 },
			LeftShoulder = { -20, 0, -18 },
			RightHip = { 24, 0, 0 },
			RightKnee = { -30, 0, 0 },
		},
	},
	{ t = 0.66, ease = "inout", joints = {} },
}

-- the air combo: heave up with the target, arch over it, throw everything down
local rise: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.1, joints = {
		Root = { -8, 0, 0, 0, -0.9, 0 }, Waist = { -24, 0, 0 }, Neck = { 20, 0, 0 },
		RightShoulder = { -30, 0, 22 }, LeftShoulder = { -30, 0, -22 }, RightElbow = { 30, 0, 0 }, LeftElbow = { 30, 0, 0 },
		RightHip = { 46, 0, 0 }, RightKnee = { -74, 0, 0 }, LeftHip = { 40, 0, 0 }, LeftKnee = { -72, 0, 0 },
	} },
	{ t = 0.22, ease = "out", joints = {
		Root = { 8, 0, 0, 0, 0.1, -0.1 }, Waist = { 18, 0, 0 }, Neck = { 4, 0, 0 },
		RightShoulder = { 150, 0, 16 }, LeftShoulder = { 150, 0, -16 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 34, 0, 0 }, RightKnee = { -58, 0, 0 }, LeftHip = { -14, 0, 0 }, LeftKnee = { -22, 0, 0 },
	} },
	{ t = 0.4, ease = "sine", joints = {
		Root = { 6, 0, 0 }, Waist = { 14, 0, 0 }, Neck = { -4, 0, 0 },
		RightShoulder = { 120, 0, 34 }, LeftShoulder = { 120, 0, -34 }, RightElbow = { 24, 0, 0 }, LeftElbow = { 24, 0, 0 },
		RightHip = { 30, 0, 0 }, RightKnee = { -52, 0, 0 }, LeftHip = { -8, 0, 0 }, LeftKnee = { -30, 0, 0 },
	} },
	{ t = 0.75, joints = {} },
}
local drop: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.12, joints = {
		Root = { 12, 0, 0 }, Waist = { 30, 0, 0 }, Neck = { -20, 0, 0 },
		RightShoulder = { 172, 0, 20 }, LeftShoulder = { 172, 0, -20 }, RightElbow = { 30, 0, 0 }, LeftElbow = { 30, 0, 0 },
		RightHip = { -14, 0, 0 }, RightKnee = { -60, 0, 0 }, LeftHip = { -20, 0, 0 }, LeftKnee = { -66, 0, 0 },
	} },
	{ t = 0.22, ease = "back", joints = {
		Root = { -12, 0, 0, 0, 0, -0.2 }, Waist = { -32, 0, 0 }, Neck = { 22, 0, 0 },
		RightShoulder = { 40, 0, 10 }, LeftShoulder = { 40, 0, -10 }, RightElbow = { 6, 0, 0 }, LeftElbow = { 6, 0, 0 },
		RightHip = { 48, 0, 0 }, RightKnee = { -50, 0, 0 }, LeftHip = { 26, 0, 0 }, LeftKnee = { -64, 0, 0 },
	} },
	{ t = 0.44, ease = "sine", joints = {
		Root = { -8, 0, 0 }, Waist = { -24, 0, 0 }, Neck = { 18, 0, 0 },
		RightShoulder = { 32, 0, 16 }, LeftShoulder = { 32, 0, -16 },
		RightHip = { 40, 0, 0 }, RightKnee = { -48, 0, 0 }, LeftHip = { 20, 0, 0 }, LeftKnee = { -52, 0, 0 },
	} },
	{ t = 0.68, joints = {} },
}
-- Nightdive: coil, go flat out along the ground, and snap both arms in with the wings
local nightdive: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.07, joints = {
		Root = { -12, 0, 0, 0, -0.7, 0.2 }, Waist = { -14, 0, 0 }, Neck = { 18, 0, 0 },
		RightShoulder = { -40, 0, 30 }, LeftShoulder = { -40, 0, -30 }, RightElbow = { 30, 0, 0 }, LeftElbow = { 30, 0, 0 },
		RightHip = { 50, 0, 0 }, RightKnee = { -78, 0, 0 }, LeftHip = { 20, 0, 0 }, LeftKnee = { -70, 0, 0 },
	} },
	{ t = 0.18, ease = "out", joints = {
		Root = { -52, 0, 0, 0, -0.6, -0.2 }, Waist = { -8, 0, 0 }, Neck = { 46, 0, 0 },
		RightShoulder = { -58, 0, 34 }, LeftShoulder = { -58, 0, -34 }, RightElbow = { 8, 0, 0 }, LeftElbow = { 8, 0, 0 },
		RightHip = { 10, 0, 0 }, RightKnee = { -34, 0, 0 }, LeftHip = { -18, 0, 0 }, LeftKnee = { -20, 0, 0 },
	} },
	{ t = 0.32, ease = "sine", joints = {
		Root = { -46, 0, 0, 0, -0.6, -0.2 }, Waist = { 4, 0, 0 }, Neck = { 40, 0, 0 },
		RightShoulder = { 20, 0, 84 }, LeftShoulder = { 20, 0, -84 }, RightElbow = { 10, 0, 0 }, LeftElbow = { 10, 0, 0 },
		RightHip = { 26, 0, 0 }, RightKnee = { -44, 0, 0 }, LeftHip = { -20, 0, 0 }, LeftKnee = { -18, 0, 0 },
	} },
	{ t = 0.40, ease = "back", joints = {
		Root = { -18, 0, 0, 0, -0.6, -0.3 }, Waist = { -24, 0, 0 }, Neck = { 24, 0, 0 },
		RightShoulder = { 88, 0, -26 }, LeftShoulder = { 80, 0, 26 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 56, 0, 0 }, RightKnee = { -62, 0, 0 }, LeftHip = { -30, 0, 0 }, LeftKnee = { -18, 0, 0 },
	} },
	{ t = 0.56, ease = "sine", joints = {
		Root = { -10, 0, 0, 0, -0.5, -0.1 }, Waist = { -16, 0, 0 }, Neck = { 16, 0, 0 },
		RightShoulder = { 62, 0, -10 }, LeftShoulder = { 54, 0, 10 }, RightElbow = { 22, 0, 0 }, LeftElbow = { 22, 0, 0 },
		RightHip = { 42, 0, 0 }, RightKnee = { -54, 0, 0 }, LeftHip = { -20, 0, 0 }, LeftKnee = { -18, 0, 0 },
	} },
	{ t = 0.80, joints = {} },
}
-- the one who is carried up: thrown back and limp until they come down
local launched: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.08, ease = "out", joints = {
		Root = { 14, 0, 0 }, Waist = { 26, 6, 0 }, Neck = { 28, 0, 0 },
		RightShoulder = { -30, 0, 40 }, LeftShoulder = { -36, 0, -34 },
		RightHip = { 30, 0, 0 }, LeftHip = { 14, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftKnee = { -44, 0, 0 },
	} },
	{ t = 0.4, ease = "sine", joints = {
		Root = { 22, 0, 0 }, Waist = { 20, -4, 0 }, Neck = { 24, 0, 0 },
		RightShoulder = { 24, 0, 52 }, LeftShoulder = { 14, 0, -58 }, RightElbow = { 26, 0, 0 }, LeftElbow = { 20, 0, 0 },
		RightHip = { 38, 0, 0 }, LeftHip = { 22, 0, 0 }, RightKnee = { -36, 0, 0 }, LeftKnee = { -50, 0, 0 },
	} },
	{ t = 0.95, ease = "linear", joints = {
		Root = { 18, 0, 0 }, Waist = { 14, 0, 0 }, Neck = { 18, 0, 0 },
		RightShoulder = { 30, 0, 44 }, LeftShoulder = { 26, 0, -48 }, RightElbow = { 24, 0, 0 }, LeftElbow = { 20, 0, 0 },
		RightHip = { 30, 0, 0 }, LeftHip = { 20, 0, 0 }, RightKnee = { -34, 0, 0 }, LeftKnee = { -40, 0, 0 },
	} },
	{ t = 1.15, joints = {} },
}
-- breaking out of a combo: everything thrown open
local breakout: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.07, ease = "out", joints = {
		Waist = { 26, 0, 0 }, Neck = { 16, 0, 0 },
		RightShoulder = { -14, 0, 84 }, LeftShoulder = { -14, 0, -84 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
	} },
	{ t = 0.24, ease = "sine", joints = {
		Waist = { 20, 0, 0 }, Neck = { 12, 0, 0 },
		RightShoulder = { -8, 0, 70 }, LeftShoulder = { -8, 0, -70 }, RightElbow = { 20, 0, 0 }, LeftElbow = { 20, 0, 0 },
	} },
	{ t = 0.5, joints = {} },
}

local flinch: { Key } = {
	{ t = 0, joints = {} },
	{
		t = 0.05,
		ease = "back", -- overshoot into the contact pose: the snap that sells the hit
		joints = {
			Root = { 6, 0, 0, 0, -0.1, 0.25 },
			Waist = { 20, 10, 0 },
			Neck = { 22, 0, 0 },
			RightShoulder = { -10, 0, 30 },
			LeftShoulder = { -10, 0, -30 },
			RightElbow = { 40, 0, 0 },
			LeftElbow = { 40, 0, 0 },
		},
	},
	{ t = 0.38, ease = "inout", joints = {} },
}

local knockdown: { Key } = {
	{ t = 0, joints = {} },
	{
		t = 0.06,
		ease = "out",
		joints = {
			Root = { 18, 0, 0 },
			Waist = { 34, 0, 0 },
			Neck = { 30, 0, 0 },
			RightShoulder = { -25, 0, 70 },
			LeftShoulder = { -25, 0, -70 },
			RightHip = { 40, 0, 0 },
			LeftHip = { 25, 0, 0 },
			RightKnee = { -30, 0, 0 },
		},
	},
	{ t = 0.7, ease = "inout", joints = {} },
}

-- Myriad: the arms do little, the hips and spine drive the tails.
local shear: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.12, joints = {
		Root = { 6, 0, 0, 0, -0.3, 0.2 }, Waist = { 16, 0, 0 }, Neck = { -14, 0, 0 },
		RightShoulder = { -20, 0, 75 }, LeftShoulder = { -20, 0, -75 }, RightElbow = { 35, 0, 0 }, LeftElbow = { 35, 0, 0 },
		RightHip = { 16, 0, 0 }, RightKnee = { -28, 0, 0 },
	} },
	{ t = 0.22, ease = "out", joints = {
		Root = { -8, 0, 0, 0, -0.45, -0.25 }, Waist = { -22, 0, 0 }, Neck = { 16, 0, 0 },
		RightShoulder = { 50, 30, -20 }, LeftShoulder = { 50, -30, 20 }, RightElbow = { 40, 0, 0 }, LeftElbow = { 40, 0, 0 },
		RightHip = { 28, 0, 0 }, RightKnee = { -36, 0, 0 }, LeftHip = { -12, 0, 0 },
	} },
	{ t = 0.48, joints = {} },
}
local undertow: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.11, joints = {
		Root = { 0, 24, 0, 0, -0.6, 0 }, Waist = { -10, 30, 0 }, Neck = { 6, -44, 0 },
		RightShoulder = { 40, 0, 20 }, LeftShoulder = { -30, 0, -40 },
		RightHip = { 34, 0, 0 }, RightKnee = { -56, 0, 0 }, LeftHip = { 20, 0, 0 }, LeftKnee = { -50, 0, 0 },
	} },
	{ t = 0.21, ease = "out", joints = {
		Root = { 0, -26, 0, 0, -0.85, 0 }, Waist = { -14, -30, 0 }, Neck = { 8, 46, 0 },
		RightShoulder = { -25, 0, 45 }, LeftShoulder = { 55, 0, -15 },
		RightHip = { 48, 0, 0 }, RightKnee = { -74, 0, 0 }, LeftHip = { 12, 0, 0 }, LeftKnee = { -62, 0, 0 },
	} },
	{ t = 0.48, joints = {} },
}
local drumbeat: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.09, joints = { Root = { 0, -14, 0, 0, -0.35, 0.1 }, Waist = { 4, -22, 0 }, Neck = { 0, 30, 0 }, RightShoulder = { -20, 0, 30 }, LeftShoulder = { 30, 0, -20 } } },
	{ t = 0.17, ease = "out", joints = { Root = { -5, 12, 0, 0, -0.45, -0.2 }, Waist = { -14, 20, 0 }, Neck = { 8, -30, 0 }, RightShoulder = { 60, 0, 10 }, LeftShoulder = { -20, 0, -30 }, RightHip = { 24, 0, 0 }, RightKnee = { -34, 0, 0 } } },
	{ t = 0.27, ease = "out", joints = { Root = { -6, -12, 0, 0, -0.5, -0.25 }, Waist = { -16, -20, 0 }, Neck = { 8, 30, 0 }, RightShoulder = { -20, 0, 30 }, LeftShoulder = { 60, 0, -10 }, RightHip = { 26, 0, 0 }, RightKnee = { -36, 0, 0 } } },
	{ t = 0.37, ease = "out", joints = { Root = { -12, 0, 0, 0, -0.75, -0.3 }, Waist = { -30, 0, 0 }, Neck = { 26, 0, 0 }, RightShoulder = { -35, 0, 40 }, LeftShoulder = { -35, 0, -40 }, RightHip = { 42, 0, 0 }, RightKnee = { -60, 0, 0 }, LeftKnee = { -30, 0, 0 } } },
	{ t = 0.62, joints = {} },
}
local burrow: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.18, joints = { Root = { 6, 0, 0, 0, -0.2, 0.1 }, Waist = { 22, 0, 0 }, Neck = { -8, 0, 0 }, RightShoulder = { 20, 0, 60 }, LeftShoulder = { 20, 0, -60 } } },
	{ t = 0.3, ease = "out", joints = {
		Root = { -10, 0, 0, 0, -1.1, -0.2 }, Waist = { -34, 0, 0 }, Neck = { 34, 0, 0 },
		RightShoulder = { 55, 0, 25 }, LeftShoulder = { 55, 0, -25 },
		RightHip = { 62, 0, 0 }, RightKnee = { -84, 0, 0 }, LeftHip = { 0, 0, 0 }, LeftKnee = { -64, 0, 0 },
	} },
	{ t = 0.62, ease = "linear", joints = {
		Root = { -10, 0, 0, 0, -1.15, -0.2 }, Waist = { -36, 0, 0 }, Neck = { 36, 0, 0 },
		RightShoulder = { 52, 0, 28 }, LeftShoulder = { 52, 0, -28 },
		RightHip = { 64, 0, 0 }, RightKnee = { -86, 0, 0 }, LeftHip = { 0, 0, 0 }, LeftKnee = { -66, 0, 0 },
	} },
	{ t = 0.7, ease = "out", joints = {
		Root = { 2, 0, 0, 0, -0.5, 0 }, Waist = { 14, 0, 0 }, Neck = { -6, 0, 0 },
		RightShoulder = { 110, 0, 40 }, LeftShoulder = { 110, 0, -40 }, RightHip = { 26, 0, 0 }, RightKnee = { -40, 0, 0 },
	} },
	{ t = 1.05, joints = {} },
}
local shellJoints = {
	Root = { -6, 0, 0, 0, -0.75, 0 }, Waist = { -26, 0, 0 }, Neck = { -18, 0, 0 },
	RightShoulder = { 95, 30, -20 }, LeftShoulder = { 95, -30, 20 }, RightElbow = { 95, 0, 0 }, LeftElbow = { 95, 0, 0 },
	RightHip = { 48, 0, 0 }, RightKnee = { -66, 0, 0 }, LeftHip = { 14, 0, 0 }, LeftKnee = { -54, 0, 0 },
}
local carapace: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.12, ease = "out", joints = shellJoints },
	{ t = 1.05, ease = "linear", joints = shellJoints },
	{ t = 1.4, joints = {} },
}
local openJoints = {
	Root = { 6, 0, 0, 0, -0.2, 0 }, Waist = { 24, 0, 0 }, Neck = { 12, 0, 0 },
	RightShoulder = { -10, 0, 95 }, LeftShoulder = { -10, 0, -95 }, RightHip = { 10, 0, 12 }, LeftHip = { 10, 0, -12 },
}
local bristle: { Key } = {
	{ t = 0, joints = shellJoints },
	{ t = 0.14, ease = "out", joints = openJoints },
	{ t = 0.28, ease = "linear", joints = openJoints },
	{ t = 0.6, joints = {} },
}
local auger: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.2, joints = {
		Root = { 8, -24, 0, 0, -0.55, 0.5 }, Waist = { 14, -34, 0 }, Neck = { -8, 52, 0 },
		RightShoulder = { -30, 0, 55 }, LeftShoulder = { 60, 0, -15 }, LeftElbow = { 40, 0, 0 },
		RightHip = { -14, 0, 0 }, RightKnee = { -40, 0, 0 }, LeftHip = { 38, 0, 0 }, LeftKnee = { -50, 0, 0 },
	} },
	{ t = 0.35, ease = "out", joints = {
		Root = { -16, 14, 0, 0, -0.95, -0.6 }, Waist = { -32, 20, 0 }, Neck = { 36, -30, 0 },
		RightShoulder = { 70, 0, 15 }, LeftShoulder = { -50, 0, -35 }, RightElbow = { 15, 0, 0 },
		RightHip = { 62, 0, 0 }, RightKnee = { -76, 0, 0 }, LeftHip = { -30, 0, 0 }, LeftKnee = { -26, 0, 0 },
	} },
	{ t = 0.54, ease = "linear", joints = {
		Root = { -17, 14, 0, 0, -1, -0.7 }, Waist = { -33, 20, 0 }, Neck = { 37, -30, 0 },
		RightShoulder = { 68, 0, 17 }, LeftShoulder = { -48, 0, -37 }, RightElbow = { 15, 0, 0 },
		RightHip = { 63, 0, 0 }, RightKnee = { -77, 0, 0 }, LeftHip = { -30, 0, 0 }, LeftKnee = { -27, 0, 0 },
	} },
	{ t = 0.86, joints = {} },
}

-- The block (F): Carapace's arms and hunched back, held until Unblock plays. Upper
-- body only, because the legs keep walking underneath.
local blockJoints = {
	Waist = shellJoints.Waist, Neck = { -10, 0, 0 },
	RightShoulder = shellJoints.RightShoulder, LeftShoulder = shellJoints.LeftShoulder,
	RightElbow = shellJoints.RightElbow, LeftElbow = shellJoints.LeftElbow,
}
local block: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.12, ease = "out", joints = blockJoints },
	{ t = 1e6, ease = "linear", joints = blockJoints },
}
-- Bellwether's own: both gauntlets upright in front of the face, side by side like a gate
local bulwarkJoints = {
	Waist = { -14, 0, 0 }, Neck = { -4, 0, 0 },
	RightShoulder = { 76, 0, -2 }, LeftShoulder = { 76, 0, 2 },
	RightElbow = { 94, 0, 0 }, LeftElbow = { 94, 0, 0 },
}
local bulwark: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.12, ease = "out", joints = bulwarkJoints },
	{ t = 1e6, ease = "linear", joints = bulwarkJoints },
}
local unblock: { Key } = {
	{ t = 0, joints = blockJoints },
	{ t = 0.32, joints = {} },
}

-- A parry: the guard is thrown open to one side, and the attacker reels back from it with
-- the arms knocked wide for as long as they are stunned. Upper body only.
local parry: { Key } = {
	{ t = 0, joints = blockJoints },
	{ t = 0.07, ease = "out", joints = {
		Waist = { 6, -34, 0 }, Neck = { 0, 26, 0 },
		RightShoulder = { 70, 20, 62 }, LeftShoulder = { 34, 0, -14 },
		RightElbow = { 22, 0, 0 }, LeftElbow = { 84, 0, 0 },
	} },
	{ t = 0.2, ease = "sine", joints = {
		Waist = { 4, -30, 0 }, Neck = { 0, 23, 0 },
		RightShoulder = { 60, 16, 56 }, LeftShoulder = { 30, 0, -14 },
		RightElbow = { 30, 0, 0 }, LeftElbow = { 80, 0, 0 },
	} },
	{ t = 0.46, joints = {} },
}
local reel: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.07, ease = "out", joints = {
		Waist = { 30, 16, 0 }, Neck = { 20, -8, 0 },
		RightShoulder = { -34, 0, 74 }, LeftShoulder = { -20, 0, -52 },
		RightElbow = { 18, 0, 0 }, LeftElbow = { 34, 0, 0 },
	} },
	{ t = 0.4, ease = "sine", joints = {
		Waist = { -16, 6, 0 }, Neck = { -20, 0, 0 },
		RightShoulder = { 6, 0, 24 }, LeftShoulder = { 8, 0, -20 },
		RightElbow = { 22, 0, 0 }, LeftElbow = { 26, 0, 0 },
	} },
	{ t = 0.85, ease = "sine", joints = {
		Waist = { -20, -5, 0 }, Neck = { -24, 0, 0 },
		RightShoulder = { 10, 0, 20 }, LeftShoulder = { 10, 0, -22 },
		RightElbow = { 24, 0, 0 }, LeftElbow = { 24, 0, 0 },
	} },
	{ t = 1.1, joints = {} },
}

-- Myriad's pull-out: hunch over the pain, jerk as each arm tears through (0.24,
-- 0.38, 0.5), then the weight of the arms opens the chest. Upper body only, so
-- walking still works underneath.
local draw: { Key } = {
	{ t = 0, joints = {} },
	{
		t = 0.22,
		ease = "out",
		joints = {
			Waist = { -30, 0, 0 },
			Neck = { -24, 0, 0 },
			RightShoulder = { 38, 0, -8 },
			RightElbow = { 62, 0, 0 },
			LeftShoulder = { 38, 0, 8 },
			LeftElbow = { 62, 0, 0 },
		},
	},
	{
		t = 0.3,
		ease = "out",
		joints = {
			Waist = { -20, -9, 0 },
			Neck = { -8, 6, 0 },
			RightShoulder = { 12, 0, 22 },
			RightElbow = { 72, 0, 0 },
			LeftShoulder = { 34, 0, 4 },
			LeftElbow = { 66, 0, 0 },
		},
	},
	{
		t = 0.44,
		ease = "out",
		joints = {
			Waist = { -27, 9, 0 },
			Neck = { -14, -6, 0 },
			RightShoulder = { 20, 0, 16 },
			RightElbow = { 70, 0, 0 },
			LeftShoulder = { 8, 0, -24 },
			LeftElbow = { 72, 0, 0 },
		},
	},
	{
		t = 0.62,
		ease = "out",
		joints = {
			Waist = { -32, 0, 0 },
			Neck = { -18, 0, 0 },
			RightShoulder = { 6, 0, 24 },
			RightElbow = { 60, 0, 0 },
			LeftShoulder = { 6, 0, -24 },
			LeftElbow = { 60, 0, 0 },
		},
	},
	{
		t = 1.3,
		ease = "sine",
		joints = {
			Waist = { 9, 0, 0 },
			Neck = { 10, 0, 0 },
			RightShoulder = { -20, 0, 26 },
			RightElbow = { 24, 0, 0 },
			LeftShoulder = { -20, 0, -26 },
			LeftElbow = { 24, 0, 0 },
		},
	},
	{ t = 1.85, ease = "sine", joints = {} },
}

-- Lantern Moth: a dancer. The wings do the work and the body carries them.
local wingcut: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.1, joints = {
		Root = { 0, -16, 0, 0, -0.2, 0.1 }, Waist = { 6, -30, 0 }, Neck = { 0, 38, 0 },
		RightShoulder = { -35, 0, 40 }, LeftShoulder = { 25, 0, -45 }, RightElbow = { 20, 0, 0 }, LeftElbow = { 30, 0, 0 },
		RightHip = { -10, 0, 0 }, RightKnee = { -20, 0, 0 }, LeftHip = { 20, 0, 0 }, LeftKnee = { -26, 0, 0 },
	} },
	{ t = 0.22, ease = "out", joints = {
		Root = { -4, 22, 0, 0, -0.35, -0.2 }, Waist = { -10, 34, 0 }, Neck = { 6, -44, 0 },
		RightShoulder = { 60, 30, 35 }, LeftShoulder = { -45, 0, -50 }, RightElbow = { 10, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 28, 0, 0 }, RightKnee = { -34, 0, 0 }, LeftHip = { -18, 0, 0 }, LeftKnee = { -14, 0, 0 },
	} },
	{ t = 0.32, ease = "sine", joints = {
		Root = { -3, 20, 0, 0, -0.3, -0.15 }, Waist = { -8, 30, 0 }, Neck = { 5, -38, 0 },
		RightShoulder = { 50, 26, 32 }, LeftShoulder = { -40, 0, -46 },
		RightHip = { 22, 0, 0 }, RightKnee = { -28, 0, 0 }, LeftHip = { -14, 0, 0 },
	} },
	{ t = 0.5, joints = {} },
}
-- one full turn to the left, on past the way Wingcut was going
local function turned(ry: number, py: number): { [string]: { number } }
	return {
		Root = { 0, ry, 0, 0, py, 0 }, Waist = { 6, 0, 0 }, Neck = { 4, 14, 0 },
		RightShoulder = { 0, 0, 82 }, LeftShoulder = { 0, 0, -82 }, RightElbow = { 12, 0, 0 }, LeftElbow = { 12, 0, 0 },
		RightHip = { 6, 0, 4 }, LeftHip = { 38, 0, -4 }, LeftKnee = { -70, 0, 0 },
	}
end
local pirouette: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.07, joints = { Root = { 0, -14, 0, 0, -0.45, 0 }, Waist = { 0, -18, 0 }, RightShoulder = { 20, 0, 40 }, LeftShoulder = { 20, 0, -40 }, RightHip = { 26, 0, 0 }, RightKnee = { -44, 0, 0 }, LeftHip = { 26, 0, 0 }, LeftKnee = { -44, 0, 0 } } },
	{ t = 0.13, ease = "linear", joints = turned(70, 0.35) },
	{ t = 0.19, ease = "linear", joints = turned(150, 0.6) },
	{ t = 0.25, ease = "linear", joints = turned(230, 0.65) },
	{ t = 0.31, ease = "linear", joints = turned(300, 0.5) },
	{ t = 0.4, ease = "out", joints = turned(354, 0.1) },
	{ t = 0.62, joints = {} },
}
local gustBack = {
	Root = { 8, 0, 0, 0, 0.3, 0.2 }, Waist = { 20, 0, 0 }, Neck = { -10, 0, 0 },
	RightShoulder = { -30, 0, 65 }, LeftShoulder = { -30, 0, -65 }, RightElbow = { 25, 0, 0 }, LeftElbow = { 25, 0, 0 },
	RightHip = { -12, 0, 0 }, LeftHip = { 14, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftKnee = { -36, 0, 0 },
}
local gustThrow = {
	Root = { -8, 0, 0, 0, 0.1, -0.25 }, Waist = { -18, 0, 0 }, Neck = { 14, 0, 0 },
	RightShoulder = { 62, 0, 42 }, LeftShoulder = { 62, 0, -42 }, RightElbow = { 10, 0, 0 }, LeftElbow = { 10, 0, 0 },
	RightHip = { -20, 0, 0 }, LeftHip = { 6, 0, 0 }, RightKnee = { -40, 0, 0 }, LeftKnee = { -26, 0, 0 },
}
local scalestorm: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.13, joints = gustBack },
	{ t = 0.22, ease = "out", joints = gustThrow },
	{ t = 0.29, joints = gustBack },
	{ t = 0.36, ease = "out", joints = gustThrow },
	{ t = 0.43, joints = gustBack },
	{ t = 0.5, ease = "out", joints = gustThrow },
	{ t = 0.58, ease = "linear", joints = gustThrow },
	{ t = 0.78, joints = {} },
}
local lastLight: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.09, joints = {
		Root = { -6, 0, 0, 0, -0.9, 0 }, Waist = { -16, 0, 0 }, Neck = { 12, 0, 0 },
		RightShoulder = { -30, 0, 25 }, LeftShoulder = { -30, 0, -25 },
		RightHip = { 50, 0, 0 }, RightKnee = { -78, 0, 0 }, LeftHip = { 50, 0, 0 }, LeftKnee = { -78, 0, 0 },
	} },
	{ t = 0.28, ease = "out", joints = {
		Root = { 10, 0, 0, 0, 3, 0.3 }, Waist = { 20, 0, 0 }, Neck = { -22, 0, 0 },
		RightShoulder = { -10, 0, 105 }, LeftShoulder = { -10, 0, -105 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { -14, 0, 0 }, RightKnee = { -24, 0, 0 }, LeftHip = { 30, 0, 0 }, LeftKnee = { -62, 0, 0 },
	} },
	{ t = 0.38, ease = "linear", joints = {
		Root = { 12, 0, 0, 0, 3.1, 0.35 }, Waist = { 24, 0, 0 }, Neck = { -26, 0, 0 },
		RightShoulder = { -20, 0, 112 }, LeftShoulder = { -20, 0, -112 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { -16, 0, 0 }, RightKnee = { -28, 0, 0 }, LeftHip = { 34, 0, 0 }, LeftKnee = { -68, 0, 0 },
	} },
	{ t = 0.48, ease = "sine", joints = {
		Root = { -14, 0, 0, 0, -0.8, -0.4 }, Waist = { -30, 0, 0 }, Neck = { 28, 0, 0 },
		RightShoulder = { 88, 0, -8 }, LeftShoulder = { 88, 0, 8 }, RightElbow = { 6, 0, 0 }, LeftElbow = { 6, 0, 0 },
		RightHip = { 50, 0, 0 }, RightKnee = { -66, 0, 0 }, LeftHip = { -8, 0, 0 }, LeftKnee = { -50, 0, 0 },
	} },
	{ t = 0.64, ease = "sine", joints = {
		Root = { -12, 0, 0, 0, -0.75, -0.35 }, Waist = { -26, 0, 0 }, Neck = { 24, 0, 0 },
		RightShoulder = { 78, 0, 0 }, LeftShoulder = { 78, 0, 0 },
		RightHip = { 46, 0, 0 }, RightKnee = { -62, 0, 0 }, LeftHip = { -6, 0, 0 }, LeftKnee = { -46, 0, 0 },
	} },
	{ t = 0.94, joints = {} },
}

-- Bellwether: a gauntlet on each arm, so these poses are the attacks. Slow to wind up, with the
-- whole body dragged after the fist. At 90 degrees of shoulder X the arm is level, and shoulder Z
-- then turns it: out to the side, or across the body when it changes sign.
-- Toll: a right hook from far behind the shoulder; the other fist guards the chin
local toll: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.25, joints = {
		Root = { 2, -30, 0, 0, -0.45, 0.35 }, Waist = { 6, -44, 0 }, Neck = { -2, 60, 0 },
		RightShoulder = { 58, 0, 96 }, RightElbow = { 62, 0, 0 }, LeftShoulder = { 66, 0, 6 }, LeftElbow = { 96, 0, 0 },
		RightHip = { -12, 0, 0 }, RightKnee = { -36, 0, 0 }, LeftHip = { 34, 0, 0 }, LeftKnee = { -48, 0, 0 },
	} },
	{ t = 0.36, ease = "out", joints = {
		Root = { -8, 26, 0, 0, -0.75, -0.7 }, Waist = { -14, 34, 0 }, Neck = { 12, -48, 0 },
		RightShoulder = { 106, 0, 12 }, RightElbow = { 16, 0, 0 }, LeftShoulder = { 34, 0, -30 }, LeftElbow = { 104, 0, 0 },
		RightHip = { -26, 0, 0 }, RightKnee = { -28, 0, 0 }, LeftHip = { 56, 0, 0 }, LeftKnee = { -66, 0, 0 },
	} },
	{ t = 0.46, ease = "sine", joints = {
		Root = { -7, 34, 0, 0, -0.7, -0.6 }, Waist = { -12, 48, 0 }, Neck = { 10, -66, 0 },
		RightShoulder = { 98, 0, -26 }, RightElbow = { 34, 0, 0 }, LeftShoulder = { 26, 0, -34 }, LeftElbow = { 100, 0, 0 },
		RightHip = { -22, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftHip = { 50, 0, 0 }, LeftKnee = { -60, 0, 0 },
	} },
	{ t = 0.78, joints = {} },
}
-- Maw: both arms thrown wide, clapped shut on the target like a jaw, and hauled in to the chest
local maw: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.23, joints = {
		Root = { 6, 0, 0, 0, -0.5, 0.35 }, Waist = { 20, 0, 0 }, Neck = { -14, 0, 0 },
		RightShoulder = { 74, 0, 94 }, LeftShoulder = { 74, 0, -94 }, RightElbow = { 26, 0, 0 }, LeftElbow = { 26, 0, 0 },
		RightHip = { 30, 0, 0 }, RightKnee = { -54, 0, 0 }, LeftHip = { -6, 0, 0 }, LeftKnee = { -40, 0, 0 },
	} },
	{ t = 0.34, ease = "out", joints = {
		Root = { -10, 0, 0, 0, -0.8, -0.7 }, Waist = { -20, 0, 0 }, Neck = { 26, 0, 0 },
		RightShoulder = { 112, 0, -8 }, LeftShoulder = { 112, 0, 8 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 58, 0, 0 }, RightKnee = { -74, 0, 0 }, LeftHip = { -20, 0, 0 }, LeftKnee = { -34, 0, 0 },
	} },
	{ t = 0.48, ease = "sine", joints = {
		Root = { 6, 0, 0, 0, -0.6, 0.3 }, Waist = { 14, 0, 0 }, Neck = { -4, 0, 0 },
		RightShoulder = { 52, 0, 8 }, LeftShoulder = { 52, 0, -8 }, RightElbow = { 98, 0, 0 }, LeftElbow = { 98, 0, 0 },
		RightHip = { 36, 0, 0 }, RightKnee = { -60, 0, 0 }, LeftHip = { 4, 0, 0 }, LeftKnee = { -44, 0, 0 },
	} },
	{ t = 0.76, joints = {} },
}
-- Knell: both fists over the head, held there, then the whole weight down on them
local knell: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.42, joints = {
		Root = { 14, 0, 0, 0, 0.1, 0.35 }, Waist = { 26, 0, 0 }, Neck = { -18, 0, 0 },
		RightShoulder = { 176, 0, 14 }, LeftShoulder = { 176, 0, -14 }, RightElbow = { 40, 0, 0 }, LeftElbow = { 40, 0, 0 },
		RightHip = { -10, 0, 0 }, RightKnee = { -20, 0, 0 }, LeftHip = { 26, 0, 0 }, LeftKnee = { -24, 0, 0 },
	} },
	{ t = 0.5, ease = "linear", joints = {
		Root = { 16, 0, 0, 0, 0.15, 0.4 }, Waist = { 29, 0, 0 }, Neck = { -20, 0, 0 },
		RightShoulder = { 184, 0, 14 }, LeftShoulder = { 184, 0, -14 }, RightElbow = { 44, 0, 0 }, LeftElbow = { 44, 0, 0 },
		RightHip = { -12, 0, 0 }, RightKnee = { -20, 0, 0 }, LeftHip = { 28, 0, 0 }, LeftKnee = { -24, 0, 0 },
	} },
	{ t = 0.62, ease = "out", joints = {
		Root = { -16, 0, 0, 0, -1.15, -0.9 }, Waist = { -36, 0, 0 }, Neck = { 40, 0, 0 },
		RightShoulder = { 98, 0, 4 }, LeftShoulder = { 98, 0, -4 }, RightElbow = { 2, 0, 0 }, LeftElbow = { 2, 0, 0 },
		RightHip = { 66, 0, 0 }, RightKnee = { -88, 0, 0 }, LeftHip = { 4, 0, 0 }, LeftKnee = { -66, 0, 0 },
	} },
	{ t = 0.86, ease = "sine", joints = {
		Root = { -15, 0, 0, 0, -1.1, -0.85 }, Waist = { -33, 0, 0 }, Neck = { 36, 0, 0 },
		RightShoulder = { 92, 0, 7 }, LeftShoulder = { 92, 0, -7 }, RightElbow = { 6, 0, 0 }, LeftElbow = { 6, 0, 0 },
		RightHip = { 64, 0, 0 }, RightKnee = { -86, 0, 0 }, LeftHip = { 5, 0, 0 }, LeftKnee = { -64, 0, 0 },
	} },
	{ t = 1.3, joints = {} },
}
-- Upheave: down between the knees, then both fists up under the chin
local upheave: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.23, joints = {
		Root = { -10, 0, 0, 0, -1, 0.1 }, Waist = { -30, 0, 0 }, Neck = { 28, 0, 0 },
		RightShoulder = { 8, 0, 16 }, LeftShoulder = { 8, 0, -16 }, RightElbow = { 34, 0, 0 }, LeftElbow = { 34, 0, 0 },
		RightHip = { 50, 0, 0 }, RightKnee = { -82, 0, 0 }, LeftHip = { 38, 0, 0 }, LeftKnee = { -78, 0, 0 },
	} },
	{ t = 0.36, ease = "out", joints = {
		Root = { 6, 0, 0, 0, 0.1, -0.5 }, Waist = { 12, 0, 0 }, Neck = { 8, 0, 0 },
		RightShoulder = { 122, 0, 2 }, LeftShoulder = { 122, 0, -2 }, RightElbow = { 34, 0, 0 }, LeftElbow = { 34, 0, 0 },
		RightHip = { 30, 0, 0 }, RightKnee = { -50, 0, 0 }, LeftHip = { -18, 0, 0 }, LeftKnee = { -20, 0, 0 },
	} },
	{ t = 0.5, ease = "sine", joints = {
		Root = { 10, 0, 0, 0, 0.1, -0.2 }, Waist = { 20, 0, 0 }, Neck = { 0, 0, 0 },
		RightShoulder = { 166, 0, 12 }, LeftShoulder = { 166, 0, -12 }, RightElbow = { 22, 0, 0 }, LeftElbow = { 22, 0, 0 },
		RightHip = { 26, 0, 0 }, RightKnee = { -46, 0, 0 }, LeftHip = { -12, 0, 0 }, LeftKnee = { -26, 0, 0 },
	} },
	{ t = 0.78, joints = {} },
}
-- Felling: the same two fists, brought down on whoever is up there
local felling: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.25, joints = {
		Root = { 12, 0, 0 }, Waist = { 30, 0, 0 }, Neck = { -20, 0, 0 },
		RightShoulder = { 184, 0, 12 }, LeftShoulder = { 184, 0, -12 }, RightElbow = { 46, 0, 0 }, LeftElbow = { 46, 0, 0 },
		RightHip = { -14, 0, 0 }, RightKnee = { -60, 0, 0 }, LeftHip = { -20, 0, 0 }, LeftKnee = { -66, 0, 0 },
	} },
	{ t = 0.36, ease = "out", joints = {
		Root = { -12, 0, 0, 0, 0, -0.4 }, Waist = { -32, 0, 0 }, Neck = { 22, 0, 0 },
		RightShoulder = { 94, 0, 4 }, LeftShoulder = { 94, 0, -4 }, RightElbow = { 2, 0, 0 }, LeftElbow = { 2, 0, 0 },
		RightHip = { 48, 0, 0 }, RightKnee = { -50, 0, 0 }, LeftHip = { 26, 0, 0 }, LeftKnee = { -64, 0, 0 },
	} },
	{ t = 0.58, ease = "sine", joints = {
		Root = { -8, 0, 0 }, Waist = { -26, 0, 0 }, Neck = { 18, 0, 0 },
		RightShoulder = { 70, 0, 10 }, LeftShoulder = { 70, 0, -10 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 40, 0, 0 }, RightKnee = { -48, 0, 0 }, LeftHip = { 20, 0, 0 }, LeftKnee = { -52, 0, 0 },
	} },
	{ t = 0.86, joints = {} },
}
-- Stampede: down on the haunches, three long strides behind both fists, then they drive forward
local function stride(t: number, right: number, left: number): Key
	return { t = t, ease = "sine", joints = {
		Root = { -18, 0, 0, 0, -0.75, -0.3 }, Waist = { -26, right * 0.12, 0 }, Neck = { 40, 0, 0 },
		RightShoulder = { 96, 0, -4 }, LeftShoulder = { 96, 0, 4 }, RightElbow = { 66, 0, 0 }, LeftElbow = { 66, 0, 0 },
		RightHip = { right, 0, 0 }, RightKnee = { if right > 0 then -64 else -30, 0, 0 },
		LeftHip = { left, 0, 0 }, LeftKnee = { if left > 0 then -64 else -30, 0, 0 },
	} }
end
local stampede: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.26, joints = {
		Root = { 4, 0, 0, 0, -0.95, 0.5 }, Waist = { -14, 0, 0 }, Neck = { 12, 0, 0 },
		RightShoulder = { 20, 0, 24 }, LeftShoulder = { 20, 0, -24 }, RightElbow = { 104, 0, 0 }, LeftElbow = { 104, 0, 0 },
		RightHip = { 58, 0, 0 }, RightKnee = { -92, 0, 0 }, LeftHip = { 30, 0, 0 }, LeftKnee = { -84, 0, 0 },
	} },
	stride(0.36, 64, -34),
	stride(0.46, -34, 64),
	stride(0.56, 64, -34),
	{ t = 0.64, ease = "out", joints = {
		Root = { -10, 0, 0, 0, -0.9, -0.9 }, Waist = { -30, 0, 0 }, Neck = { 38, 0, 0 },
		RightShoulder = { 128, 0, 2 }, LeftShoulder = { 128, 0, -2 }, RightElbow = { -8, 0, 0 }, LeftElbow = { -8, 0, 0 },
		RightHip = { 66, 0, 0 }, RightKnee = { -80, 0, 0 }, LeftHip = { -28, 0, 0 }, LeftKnee = { -30, 0, 0 },
	} },
	{ t = 0.8, ease = "sine", joints = {
		Root = { -6, 0, 0, 0, -0.75, -0.6 }, Waist = { -24, 0, 0 }, Neck = { 30, 0, 0 },
		RightShoulder = { 112, 0, 8 }, LeftShoulder = { 112, 0, -8 }, RightElbow = { 10, 0, 0 }, LeftElbow = { 10, 0, 0 },
		RightHip = { 56, 0, 0 }, RightKnee = { -72, 0, 0 }, LeftHip = { -20, 0, 0 }, LeftKnee = { -30, 0, 0 },
	} },
	{ t = 1.2, joints = {} },
}
-- Devour, the tail's bite: thrown from the hips, then hauled in with the whole back
local devour: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.29, joints = {
		Root = { 10, -22, 0, 0, -0.5, 0.5 }, Waist = { 22, -26, 0 }, Neck = { -14, 44, 0 },
		RightShoulder = { -34, 0, 48 }, LeftShoulder = { 64, 0, -14 }, LeftElbow = { 24, 0, 0 },
		RightHip = { -10, 0, 0 }, RightKnee = { -44, 0, 0 }, LeftHip = { 36, 0, 0 }, LeftKnee = { -48, 0, 0 },
	} },
	{ t = 0.42, ease = "out", joints = {
		Root = { -14, 14, 0, 0, -0.85, -0.6 }, Waist = { -34, 18, 0 }, Neck = { 40, -28, 0 },
		RightShoulder = { 82, 0, 10 }, LeftShoulder = { -40, 0, -46 }, RightElbow = { 8, 0, 0 },
		RightHip = { 60, 0, 0 }, RightKnee = { -74, 0, 0 }, LeftHip = { -26, 0, 0 }, LeftKnee = { -28, 0, 0 },
	} },
	{ t = 0.6, ease = "sine", joints = {
		Root = { 12, -10, 0, 0, -0.6, 0.55 }, Waist = { 26, -16, 0 }, Neck = { -14, 24, 0 },
		RightShoulder = { 36, 0, 30 }, LeftShoulder = { 24, 0, -34 }, RightElbow = { 74, 0, 0 }, LeftElbow = { 60, 0, 0 },
		RightHip = { 40, 0, 0 }, RightKnee = { -48, 0, 0 }, LeftHip = { 12, 0, 0 }, LeftKnee = { -52, 0, 0 },
	} },
	{ t = 0.92, joints = {} },
}

-- Stormline: the blades are on the limbs, so these poses are the attacks.
-- Jolt: a straight right with the whole hip behind it. The elbow goes past straight here, to
-- take out the bend the stance already has
local jolt: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.055, joints = {
		Root = { 0, -16, 0, 0, -0.35, 0.2 }, Waist = { 2, -34, 0 }, Neck = { 0, 44, 0 },
		RightShoulder = { 26, 0, 42 }, RightElbow = { 118, 0, 0 }, LeftShoulder = { 72, 0, -8 }, LeftElbow = { 92, 0, 0 },
		RightHip = { -4, 0, 0 }, RightKnee = { -40, 0, 0 }, LeftHip = { 30, 0, 0 }, LeftKnee = { -46, 0, 0 },
	} },
	{ t = 0.14, ease = "back", joints = {
		Root = { -8, 20, 0, 0, -0.6, -0.6 }, Waist = { -10, 40, 0 }, Neck = { 10, -56, 0 },
		RightShoulder = { 100, 0, 46 }, RightElbow = { -34, 0, 0 }, LeftShoulder = { 14, 0, -34 }, LeftElbow = { 118, 0, 0 },
		RightHip = { -30, 0, 0 }, RightKnee = { -22, 0, 0 }, LeftHip = { 58, 0, 0 }, LeftKnee = { -64, 0, 0 },
	} },
	{ t = 0.23, ease = "sine", joints = {
		Root = { -6, 16, 0, 0, -0.5, -0.45 }, Waist = { -8, 32, 0 }, Neck = { 8, -44, 0 },
		RightShoulder = { 84, 0, 38 }, RightElbow = { -24, 0, 0 }, LeftShoulder = { 30, 0, -26 }, LeftElbow = { 112, 0, 0 },
		RightHip = { -24, 0, 0 }, RightKnee = { -24, 0, 0 }, LeftHip = { 50, 0, 0 }, LeftKnee = { -58, 0, 0 },
	} },
	{ t = 0.4, joints = {} },
}
-- Rake: the left elbow, level with the shoulder, swung across by the turn of the body
local rake: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.05, joints = {
		Root = { 0, 18, 0, 0, -0.45, 0 }, Waist = { 0, 38, 0 }, Neck = { 0, -48, 0 },
		LeftShoulder = { 62, 0, -78 }, LeftElbow = { 128, 0, 0 }, RightShoulder = { 60, 0, 12 }, RightElbow = { 100, 0, 0 },
		LeftHip = { 34, 0, 0 }, LeftKnee = { -52, 0, 0 }, RightHip = { -14, 0, 0 }, RightKnee = { -34, 0, 0 },
	} },
	{ t = 0.14, ease = "back", joints = {
		Root = { -6, -30, 0, 0, -0.6, -0.55 }, Waist = { -8, -46, 0 }, Neck = { 8, 66, 0 },
		LeftShoulder = { 96, 0, -34 }, LeftElbow = { 134, 0, 0 }, RightShoulder = { -26, 0, 36 }, RightElbow = { 84, 0, 0 },
		LeftHip = { -22, 0, 0 }, LeftKnee = { -26, 0, 0 }, RightHip = { 52, 0, 0 }, RightKnee = { -60, 0, 0 },
	} },
	{ t = 0.23, ease = "sine", joints = {
		Root = { -5, -34, 0, 0, -0.5, -0.4 }, Waist = { -6, -52, 0 }, Neck = { 6, 74, 0 },
		LeftShoulder = { 88, 0, -22 }, LeftElbow = { 130, 0, 0 }, RightShoulder = { -14, 0, 32 }, RightElbow = { 86, 0, 0 },
		LeftHip = { -18, 0, 0 }, LeftKnee = { -28, 0, 0 }, RightHip = { 46, 0, 0 }, RightKnee = { -56, 0, 0 },
	} },
	{ t = 0.4, joints = {} },
}
-- Cyclone: one whole turn in the air, the right leg straight out. It points ahead at a quarter turn
local function whirl(ry: number, py: number, leg: number): { [string]: { number } }
	return {
		Root = { 0, ry, 0, 0, py, -0.2 }, Waist = { -4, 0, -14 }, Neck = { 4, 20, 0 },
		RightShoulder = { -20, 0, 52 }, RightElbow = { 40, 0, 0 }, LeftShoulder = { 40, 0, -44 }, LeftElbow = { 88, 0, 0 },
		RightHip = { 4, 0, leg }, RightKnee = { -4, 0, 0 }, LeftHip = { 34, 0, 0 }, LeftKnee = { -78, 0, 0 },
	}
end
local cyclone: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.07, joints = {
		Root = { 0, -38, 0, 0, -0.7, 0 }, Waist = { -6, -30, 0 }, Neck = { 0, 52, 0 },
		RightShoulder = { 30, 0, 40 }, RightElbow = { 80, 0, 0 }, LeftShoulder = { 60, 0, -20 }, LeftElbow = { 90, 0, 0 },
		RightHip = { 20, 0, 20 }, RightKnee = { -80, 0, 0 }, LeftHip = { 40, 0, 0 }, LeftKnee = { -70, 0, 0 },
	} },
	{ t = 0.13, ease = "linear", joints = whirl(20, 0.2, 70) },
	{ t = 0.19, ease = "linear", joints = whirl(98, 0.6, 86) },
	{ t = 0.26, ease = "linear", joints = whirl(200, 0.6, 80) },
	{ t = 0.33, ease = "linear", joints = whirl(290, 0.3, 58) },
	{ t = 0.4, ease = "out", joints = whirl(352, -0.1, 20) },
	{ t = 0.48, joints = {} },
}
-- Thunderclap: over in one somersault, and the right heel comes down like an axe
local function tumble(rx: number, py: number, pz: number): { [string]: { number } }
	return {
		Root = { rx, 0, 0, 0, py, pz }, Waist = { -30, 0, 0 }, Neck = { -14, 0, 0 },
		RightShoulder = { 60, 0, 30 }, LeftShoulder = { 60, 0, -30 }, RightElbow = { 90, 0, 0 }, LeftElbow = { 90, 0, 0 },
		RightHip = { 74, 0, 0 }, RightKnee = { -30, 0, 0 }, LeftHip = { 80, 0, 0 }, LeftKnee = { -108, 0, 0 },
	}
end
local thunderclap: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.07, joints = {
		Root = { -6, 0, 0, 0, -0.9, 0 }, Waist = { -20, 0, 0 }, Neck = { 16, 0, 0 },
		RightShoulder = { -40, 0, 20 }, LeftShoulder = { -40, 0, -20 }, RightElbow = { 30, 0, 0 }, LeftElbow = { 30, 0, 0 },
		RightHip = { 52, 0, 0 }, RightKnee = { -84, 0, 0 }, LeftHip = { 46, 0, 0 }, LeftKnee = { -82, 0, 0 },
	} },
	{ t = 0.13, ease = "linear", joints = tumble(-90, 1.9, -0.2) },
	{ t = 0.19, ease = "linear", joints = tumble(-190, 2.8, -0.5) },
	{ t = 0.25, ease = "linear", joints = {
		Root = { -290, 0, 0, 0, 2.1, -0.8 }, Waist = { 0, 0, 0 }, Neck = { -10, 0, 0 },
		RightShoulder = { 20, 0, 70 }, LeftShoulder = { 20, 0, -70 }, RightElbow = { 16, 0, 0 }, LeftElbow = { 16, 0, 0 },
		RightHip = { 112, 0, 0 }, RightKnee = { -4, 0, 0 }, LeftHip = { 30, 0, 0 }, LeftKnee = { -96, 0, 0 },
	} },
	{ t = 0.3, ease = "out", joints = {
		Root = { -372, 0, 0, 0, -0.7, -1 }, Waist = { -22, 0, 0 }, Neck = { 26, 0, 0 },
		RightShoulder = { -46, 0, 46 }, LeftShoulder = { -46, 0, -46 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 70, 0, 0 }, RightKnee = { -4, 0, 0 }, LeftHip = { 34, 0, 0 }, LeftKnee = { -104, 0, 0 },
	} },
	{ t = 0.44, ease = "sine", joints = {
		Root = { -368, 0, 0, 0, -0.75, -0.8 }, Waist = { -18, 0, 0 }, Neck = { 22, 0, 0 },
		RightShoulder = { -36, 0, 40 }, LeftShoulder = { -36, 0, -40 }, RightElbow = { 18, 0, 0 }, LeftElbow = { 18, 0, 0 },
		RightHip = { 66, 0, 0 }, RightKnee = { -14, 0, 0 }, LeftHip = { 26, 0, 0 }, LeftKnee = { -98, 0, 0 },
	} },
	{ t = 0.66, joints = {} },
}
-- Skyhook: a backflip that starts with the heel under the chin
local skyhook: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.07, joints = {
		Root = { -10, 0, 0, 0, -0.9, 0.1 }, Waist = { -22, 0, 0 }, Neck = { 20, 0, 0 },
		RightShoulder = { -40, 0, 24 }, LeftShoulder = { -40, 0, -24 }, RightElbow = { 24, 0, 0 }, LeftElbow = { 24, 0, 0 },
		RightHip = { -20, 0, 0 }, RightKnee = { -70, 0, 0 }, LeftHip = { 50, 0, 0 }, LeftKnee = { -84, 0, 0 },
	} },
	{ t = 0.18, ease = "out", joints = {
		Root = { 50, 0, 0, 0, 1.1, -0.2 }, Waist = { 16, 0, 0 }, Neck = { -16, 0, 0 },
		RightShoulder = { 30, 0, 64 }, LeftShoulder = { 30, 0, -64 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 116, 0, 0 }, RightKnee = { -2, 0, 0 }, LeftHip = { -16, 0, 0 }, LeftKnee = { -30, 0, 0 },
	} },
	{ t = 0.26, ease = "linear", joints = {
		Root = { 165, 0, 0, 0, 1.6, 0.2 }, Waist = { 0, 0, 0 },
		RightShoulder = { 60, 0, 40 }, LeftShoulder = { 60, 0, -40 }, RightElbow = { 70, 0, 0 }, LeftElbow = { 70, 0, 0 },
		RightHip = { 90, 0, 0 }, RightKnee = { -40, 0, 0 }, LeftHip = { 60, 0, 0 }, LeftKnee = { -90, 0, 0 },
	} },
	{ t = 0.34, ease = "linear", joints = {
		Root = { 280, 0, 0, 0, 0.9, 0.1 }, Waist = { -10, 0, 0 },
		RightShoulder = { 40, 0, 40 }, LeftShoulder = { 40, 0, -40 }, RightElbow = { 60, 0, 0 }, LeftElbow = { 60, 0, 0 },
		RightHip = { 60, 0, 0 }, RightKnee = { -70, 0, 0 }, LeftHip = { 50, 0, 0 }, LeftKnee = { -90, 0, 0 },
	} },
	{ t = 0.42, ease = "out", joints = { Root = { 360, 0, 0 }, RightHip = { 24, 0, 0 }, RightKnee = { -50, 0, 0 }, LeftHip = { 10, 0, 0 }, LeftKnee = { -40, 0, 0 } } },
	{ t = 0.5, joints = {} },
}
-- Surge: so low the hands nearly drag, arms trailing, then both forearms cross on the target
local function dart(t: number, r: number, l: number): Key
	return { t = t, ease = "sine", joints = {
		Root = { -30, 0, 0, 0, -1.1, -0.4 }, Waist = { -24, 0, 0 }, Neck = { 48, 0, 0 },
		RightShoulder = { -58, 0, 26 }, LeftShoulder = { -58, 0, -26 }, RightElbow = { 12, 0, 0 }, LeftElbow = { 12, 0, 0 },
		RightHip = { r, 0, 0 }, RightKnee = { if r > 0 then -96 else -34, 0, 0 }, LeftHip = { l, 0, 0 }, LeftKnee = { if l > 0 then -96 else -34, 0, 0 },
	} }
end
local surge: { Key } = {
	{ t = 0, joints = {} },
	dart(0.07, 84, -20),
	dart(0.15, -30, 90),
	dart(0.23, 90, -30),
	{ t = 0.28, joints = {
		Root = { -14, 0, 0, 0, -0.8, -0.4 }, Waist = { -4, 0, 0 }, Neck = { 18, 0, 0 },
		RightShoulder = { 76, 0, 84 }, LeftShoulder = { 76, 0, -84 }, RightElbow = { 24, 0, 0 }, LeftElbow = { 24, 0, 0 },
		RightHip = { 60, 0, 0 }, RightKnee = { -84, 0, 0 }, LeftHip = { -26, 0, 0 }, LeftKnee = { -30, 0, 0 },
	} },
	{ t = 0.34, ease = "out", joints = {
		Root = { -12, 0, 0, 0, -0.8, -0.8 }, Waist = { -26, 0, 0 }, Neck = { 32, 0, 0 },
		RightShoulder = { 92, 0, -36 }, LeftShoulder = { 78, 0, 36 }, RightElbow = { 6, 0, 0 }, LeftElbow = { 6, 0, 0 },
		RightHip = { 66, 0, 0 }, RightKnee = { -76, 0, 0 }, LeftHip = { -34, 0, 0 }, LeftKnee = { -22, 0, 0 },
	} },
	{ t = 0.48, ease = "sine", joints = {
		Root = { -10, 0, 0, 0, -0.7, -0.6 }, Waist = { -22, 0, 0 }, Neck = { 28, 0, 0 },
		RightShoulder = { 72, 0, -40 }, LeftShoulder = { 58, 0, 40 }, RightElbow = { 14, 0, 0 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 58, 0, 0 }, RightKnee = { -70, 0, 0 }, LeftHip = { -28, 0, 0 }, LeftKnee = { -26, 0, 0 },
	} },
	{ t = 0.7, joints = {} },
}
-- Tempest: up on the hands with the arm blades stuck in the road, legs split flat, two and a
-- half turns
local function wheel(t: number, ry: number): Key
	return { t = t, ease = "linear", joints = {
		Root = { 180, ry, 0, 0, 0.95, 0 }, Waist = { 6, 0, 0 }, Neck = { 30, 0, 0 },
		RightShoulder = { 172, 0, 14 }, LeftShoulder = { 172, 0, -14 }, RightElbow = { 6, 0, 0 }, LeftElbow = { 6, 0, 0 },
		RightHip = { 8, 0, 84 }, RightKnee = { -6, 0, 0 }, LeftHip = { 8, 0, -84 }, LeftKnee = { -6, 0, 0 },
	} }
end
local tempest: { Key } = {
	{ t = 0, joints = {} },
	{ t = 0.08, joints = {
		Root = { -96, 0, 0, 0, 0.1, -0.4 }, Waist = { -20, 0, 0 }, Neck = { 30, 0, 0 },
		RightShoulder = { 168, 0, 14 }, LeftShoulder = { 168, 0, -14 }, RightElbow = { 10, 0, 0 }, LeftElbow = { 10, 0, 0 },
		RightHip = { -10, 0, 40 }, RightKnee = { -30, 0, 0 }, LeftHip = { 40, 0, -40 }, LeftKnee = { -30, 0, 0 },
	} },
	wheel(0.15, 60),
	wheel(0.22, 170),
	wheel(0.29, 280),
	wheel(0.36, 390),
	wheel(0.43, 500),
	wheel(0.5, 610),
	wheel(0.57, 720),
	wheel(0.64, 830),
	{ t = 0.76, ease = "sine", joints = {
		Root = { 276, 900, 0, 0, 0.7, 0 }, Waist = { -26, 0, 0 },
		RightShoulder = { 120, 0, 30 }, LeftShoulder = { 120, 0, -30 }, RightElbow = { 40, 0, 0 }, LeftElbow = { 40, 0, 0 },
		RightHip = { 70, 0, 20 }, RightKnee = { -80, 0, 0 }, LeftHip = { 70, 0, -20 }, LeftKnee = { -80, 0, 0 },
	} },
	{ t = 0.96, joints = {} },
}

local DATA: { [string]: { Key } } = {
	Jolt = jolt,
	Rake = rake,
	Cyclone = cyclone,
	Thunderclap = thunderclap,
	Skyhook = skyhook,
	Groundstrike = drop,
	Surge = surge,
	Tempest = tempest,
	Toll = toll,
	Peal = mirrorKeys(toll),
	Maw = maw,
	Knell = knell,
	Upheave = upheave,
	Felling = felling,
	Stampede = stampede,
	Devour = devour,
	Shear = shear,
	Undertow = undertow,
	Drumbeat = drumbeat,
	Auger = auger,
	Burrow = burrow,
	Carapace = carapace,
	Bristle = bristle,
	Draw = draw,
	Block = block,
	Bulwark = bulwark,
	Unblock = unblock,
	Parry = parry,
	Reel = reel,
	Lash1 = lash1,
	Lash2 = mirrorKeys(lash1),
	Lash3 = lash3,
	Lash4 = lash4,
	Skewer = skewer,
	Wingcut = wingcut,
	Pirouette = pirouette,
	Scalestorm = scalestorm,
	LastLight = lastLight,
	Nightdive = nightdive,
	Uproot = rise,
	Breach = rise,
	Updraft = rise,
	Hammerfall = drop,
	Collapse = drop,
	Cinderfall = drop,
	Launched = launched,
	Breakout = breakout,
	Flinch = flinch,
	FlinchL = mirrorKeys(flinch),
	Knockdown = knockdown,
}

for name, keys in DevourPoses do
	DATA[name] = keys
end

-- Precompile to CFrames.
local COMPILED: { [string]: { { t: number, ease: string, cf: { [string]: CFrame } } } } = {}
for name, keys in DATA do
	local list = {}
	for i, k in keys do
		local cf = {}
		for joint, j in k.joints do
			cf[joint] = cfOf(j)
		end
		list[i] = { t = k.t, ease = k.ease or "inout", cf = cf }
	end
	COMPILED[name] = list
end

-- Stances: how a form carries itself while no pose plays. Added to the walk, run and idle.
local STANCES: { [string]: { [string]: CFrame } } = {
	Laden = { -- Bellwether: the arms bent under the weight of the gauntlets and held off the hips
		Waist = cfOf({ -5, 0, 0 }),
		Neck = cfOf({ 4, 0, 0 }),
		RightShoulder = cfOf({ 4, 0, 18 }),
		LeftShoulder = cfOf({ 4, 0, -18 }),
		RightElbow = cfOf({ 40, 0, 0 }),
		LeftElbow = cfOf({ 40, 0, 0 }),
	},
}
local STANCE_IN, STANCE_OUT = 7, 16 -- how fast it settles in, and makes way for a pose (1/s)

-- ----------------------------------------------------------------- runtime
local rigs: { [Model]: Rig } = {}
local ID = CFrame.identity
local BLEND_IN = 0.1
local HITSTOP_CRAWL = 0.12
local HITSTOP_RAMP = 0.05
local CATCH_UP = 0.6 -- as in Tendrils: the time lost to a hit-stop is won back after it

local function smooth01(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function getRig(model: Model): Rig?
	local rig = rigs[model]
	if rig then
		return rig
	end
	local motors: { [string]: any } = {}
	for _, d in model:GetDescendants() do
		if (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and not d:FindFirstAncestorWhichIsA("Accessory") then
			motors[d.Name] = d
		end
	end
	if not motors.Waist then
		return nil -- R15 only
	end
	rig = { model = model, motors = motors, written = {}, base = {}, wantStance = false, stanceShare = 0 }
	rigs[model] = rig
	model.Destroying:Once(function()
		rigs[model] = nil
	end)
	return rig
end

local function now(): number
	return os.clock()
end

local function sample(track: Track, t: number): { [string]: CFrame }
	local keys = track.keys
	local n = #keys
	if t <= keys[1].t then
		return keys[1].cf
	end
	if t >= keys[n].t then
		return keys[n].cf
	end
	for i = 1, n - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b.t then
			local alpha = (t - a.t) / math.max(b.t - a.t, 1e-4)
			alpha = (EASE[b.ease] or EASE.inout)(alpha)
			local out = {}
			for joint, cfB in b.cf do
				out[joint] = (a.cf[joint] or ID):Lerp(cfB, alpha)
			end
			for joint, cfA in a.cf do
				if not b.cf[joint] then
					out[joint] = cfA:Lerp(ID, alpha)
				end
			end
			return out
		end
	end
	return keys[n].cf
end

--- Play a named pose on a character. Replaces whatever was playing.
function Poses.play(model: Model, name: string, speed: number?)
	local keys = COMPILED[name]
	local rig = getRig(model)
	if not keys or not rig then
		return
	end
	rig.track = {
		name = name,
		from = if rig.track then rig.lastOff else nil,
		keys = keys,
		duration = keys[#keys].t,
		start = now(),
		frozenFor = 0,
		freezeUntil = 0,
		speed = speed or 1,
	}
end

--- Hitstop: hold the current frame for `duration` seconds.
function Poses.freeze(model: Model, duration: number)
	local rig = rigs[model]
	local track = rig and rig.track
	if not track then
		return
	end
	local t = now()
	if track.freezeUntil > t then
		track.freezeUntil = math.max(track.freezeUntil, t + duration)
	else
		track.freezeUntil = t + duration
	end
end

function Poses.stop(model: Model)
	local rig = rigs[model]
	if rig then
		rig.track = nil
	end
end

--- The pose a character is in now, if any.
function Poses.playing(model: Model): string?
	local rig = rigs[model]
	return if rig and rig.track then rig.track.name else nil
end

--- Hold a stance (see STANCES) until it is called with nil. Poses play over it.
function Poses.stance(model: Model, name: string?)
	local rig = if name then getRig(model) else rigs[model]
	if rig then
		rig.wantStance = name ~= nil
		if name then
			rig.stance = STANCES[name]
		end
	end
end

--- What the stance adds this frame. It fades out under a pose and back in after it.
local function heldStance(rig: Rig, dt: number, posing: boolean): { [string]: CFrame }?
	local stance = rig.stance
	if not stance then
		return nil
	end
	local want = if rig.wantStance and not posing then 1 else 0
	local share = rig.stanceShare
	share += (want - share) * (1 - math.exp(-dt * (if want > share then STANCE_IN else STANCE_OUT)))
	rig.stanceShare = share
	local held: { [string]: CFrame } = {}
	if share < 0.005 and not rig.wantStance then
		rig.stance = nil -- one last pass with nothing in it puts the joints back
		return held
	end
	for joint, cf in stance do
		held[joint] = ID:Lerp(cf, share)
	end
	return held
end

--- The joints of an R15 character by name.
function Poses.joints(model: Model): { [string]: any }?
	local rig = getRig(model)
	return if rig then rig.motors else nil
end

function Poses.has(name: string): boolean
	return COMPILED[name] ~= nil
end

local lastStep = now()
RunService.PreSimulation:Connect(function()
	local t = now()
	local dt = t - lastStep
	lastStep = t
	if Poses.before then
		Poses.before(dt)
	end
	for model, rig in rigs do
		local track = rig.track
		local offsets: { [string]: CFrame }? = nil
		if track then
			-- soft hit-stop: crawl at HITSTOP_CRAWL speed, then ease back to full speed
			-- over HITSTOP_RAMP (same curve as the tendrils)
			local scale = 1
			if t < track.freezeUntil then
				scale = HITSTOP_CRAWL
			elseif t < track.freezeUntil + HITSTOP_RAMP then
				scale = HITSTOP_CRAWL + (1 - HITSTOP_CRAWL) * smooth01((t - track.freezeUntil) / HITSTOP_RAMP)
			end
			if scale < 1 then
				track.frozenFor += dt * (1 - scale)
			else
				track.frozenFor = math.max(track.frozenFor - dt * CATCH_UP, 0)
			end
			local lt = (t - track.start - track.frozenFor) * track.speed
			offsets = if lt >= track.duration then nil else sample(track, lt)
			local from = track.from
			if offsets and from then
				if lt < BLEND_IN then
					local a = smooth01(lt / BLEND_IN)
					local mixed = {}
					for joint, cf in offsets do
						mixed[joint] = (from[joint] or ID):Lerp(cf, a)
					end
					for joint, cf in from do
						if not offsets[joint] then
							mixed[joint] = cf:Lerp(ID, a)
						end
					end
					offsets = mixed
				else
					track.from = nil
				end
			end
			rig.lastOff = offsets
			if not offsets then
				rig.track = nil
			end
		end
		local held = heldStance(rig, dt, offsets ~= nil)
		if track or held then
			for name, motor in rig.motors do
				local current = motor.Transform
				local wrote = rig.written[motor]
				local base = if wrote and current:FuzzyEq(wrote, 1e-3) then (rig.base[motor] or current) else current
				local off = offsets and offsets[name]
				local under = held and held[name]
				if under then
					off = if off then under * off else under
				end
				if off then
					local out = base * off
					motor.Transform = out
					rig.written[motor] = out
					rig.base[motor] = base
				elseif wrote then
					motor.Transform = base
					rig.written[motor] = nil
				end
			end
		end
	end
	if Poses.after then
		Poses.after(dt)
	end
end)

return Poses
