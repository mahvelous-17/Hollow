--!strict
--[[
	Human motion for the walk, run, sprint and idle.

	Walk, run and sprint are recordings of real people from the Carnegie Mellon motion capture database
	(mocap.cs.cmu.edu, free to use and modify), fitted to the R15 body by tools/mocap. Idle was generated in
	Studio. Each is stored as a few sine waves per joint: tiny, loop-perfect and easy to blend.

	Rows: rotation about X, then Y, then Z in thousandths of a radian, each as
	constant, cos1, sin1, cos2, sin2, ... of the stride phase. Pelvis is an offset in thousandths of a leg.
	Only the right side is stored; the left is its mirror, half a stride later.
	Phase 0 is the right foot at its furthest forward.
]]
local HARMONICS = 6
local WIDTH = 1 + 2 * HARMONICS

type Rows = { [string]: { number } }
export type Pose = { [string]: CFrame }

local WALK: Rows = { -- a relaxed, purposeful walk (CMU_008_01)
	Root = { -116, 0, 0, -20, 4, 0, 0, -2, 4, 0, 0, 4, 0, 0, 137, 41, 0, 0, 5, -15, 0, 0, 4, -8, 0, 0, 0, -61, 55, 0, 0, -17, 5, 0, 0, -6, -1, 0, 0 },
	Waist = { 116, 0, 0, 16, -2, 0, 0, 6, 3, 0, 0, -5, 2, 0, -136, -21, 0, 0, 0, -8, 0, 0, 1, 5, 0, 0, 0, 23, -113, 0, 0, 21, -13, 0, 0, 8, -1, 0, 0 },
	Neck = { -73, 0, 0, 22, 28, 0, 0, -10, -10, 0, 0, 3, -3, 0, -17, -4, 0, 0, 0, 18, 0, 0, -4, 6, 0, 0, 0, 10, 39, 0, 0, 4, 16, 0, 0, -2, 5, 0, 0 },
	RightShoulder = { -49, -360, 42, 59, -31, 3, 19, 13, -3, -1, 3, -1, -5, -254, -289, -68, 2, -30, 17, 40, 12, 10, -11, 2, -4, -3, 180, -41, -4, 70, 33, 51, 38, 9, 15, -8, -4, -4, -10 },
	RightElbow = { 522, -413, -112, 54, 61, 49, -20, -1, 4, -7, -9, 0, -5, -21, 6, 1, -1, -3, -8, -2, -1, -2, 1, 1, 1, 1, 29, 53, 11, -3, 3, -3, -6, -1, -1, 2, 0, 0, 1 },
	RightHip = { 351, 491, -63, -96, 2, 37, 25, -14, 12, 4, -1, -7, -1, 7, -5, 0, 0, 14, 8, -13, -4, 2, 2, 4, -4, 3, -43, 66, -92, 23, 8, 16, -2, 2, -5, 5, 0, 1, -1 },
	RightKnee = { -653, -51, 254, 311, -198, -74, -72, 36, -50, -19, -4, 4, -1, -9, 12, -28, 12, 2, 3, 0, 1, -3, 1, 3, 0, -2, 8, -2, -1, 9, 1, 4, -10, 2, 0, 0, -1, -2, 1 },
	RightAnkle = { 139, 140, 109, -78, -173, -7, 9, 18, -29, -10, -17, 17, -13, 23, -112, 64, 33, -55, -28, 33, 28, -8, -18, -10, 9, 7, 50, -18, 72, 12, -53, -44, 24, 39, 6, -26, -27, 6, 28 },
	Pelvis = { 0, -6, 10, 0, 0, -2, -2, 0, 0, -1, 0, 0, 0, -47, 0, 0, -17, -11, 0, 0, 1, -3, 0, 0, 1, 0, -1, 0, 0, 1, -13, 0, 0, 1, -2, 0, 0, 0, -1 },
}
local RUN: Rows = { -- a steady run (CMU_016_46)
	Root = { -102, 0, 0, -23, 22, 0, 0, -15, 5, 0, 0, -2, 3, 0, -101, -98, 0, 0, -9, -11, 0, 0, 6, 3, 0, 0, 0, -78, 60, 0, 0, -19, -18, 0, 0, -1, -2, 0, 0 },
	Waist = { -58, 0, 0, 46, -55, 0, 0, 0, -11, 0, 0, -3, -5, 0, -141, 59, 0, 0, 15, 28, 0, 0, -4, -2, 0, 0, 0, 42, -127, 0, 0, 5, 22, 0, 0, -3, 7, 0, 0 },
	Neck = { -6, 0, 0, -20, 39, 0, 0, 10, 9, 0, 0, 4, 1, 0, 145, -24, 0, 0, -19, -23, 0, 0, -6, 1, 0, 0, 0, 43, 51, 0, 0, -5, -13, 0, 0, -6, -2, 0, 0 },
	RightShoulder = { -347, -203, 118, -16, -35, 25, -29, 10, -4, 1, 9, 2, 7, -9, -95, 4, -6, -34, -26, -20, 2, -2, -5, 6, -1, 0, 280, -22, 103, -7, -23, 6, -4, -1, -3, 11, -2, 0, -1 },
	RightElbow = { 1700, -150, 201, 109, -120, -15, 20, 10, 13, 2, -1, -2, -8, -27, -17, -4, 1, -6, -3, -1, 1, 0, -2, 1, 0, 0, -29, 19, -15, 1, 9, 1, 3, 0, 0, -1, -1, 0, 0 },
	RightHip = { 305, 552, -205, -97, 13, -23, 10, 20, 2, 0, -7, 2, -5, -19, -17, 41, 28, -12, -15, -23, 4, -5, -9, -5, 0, 2, -66, 85, -141, -51, -19, 36, 50, -4, -10, 1, 4, -1, 0 },
	RightKnee = { -922, 49, 498, 368, -181, 44, 13, 12, -12, 14, 5, -6, 3, -21, 18, -31, -2, -11, 5, 10, 0, -1, 0, 0, -1, 0, 3, -30, 26, 22, -11, -14, -16, 2, -2, -3, -2, 0, -2 },
	RightAnkle = { 224, -70, -38, -120, 257, -21, -235, -29, 33, -13, 14, 26, -23, 45, 23, 32, 39, -3, 24, 57, -20, -15, -20, 9, -1, -5, 95, -24, 60, 37, -3, -2, 40, -2, -32, -15, 20, 17, 5 },
	Pelvis = { 0, -2, 6, 0, 0, -3, -7, 0, 0, -2, -1, 0, 0, -71, 0, 0, 32, -20, 0, 0, -3, 4, 0, 0, 1, 2, 0, 0, 0, -16, -8, 0, 0, 5, 1, 0, 0, 0, -1 },
}
local DASH: Rows = { -- a hard run, leaning into it (CMU_127_08)
	Root = { -369, 0, 0, -2, 42, 0, 0, 5, -16, 0, 0, -6, 2, 0, 12, -97, 0, 0, -13, -2, 0, 0, -1, 12, 0, 0, 0, -122, 82, 0, 0, -26, -23, 0, 0, -2, -4, 0, 0 },
	Waist = { -92, 0, 0, 21, -43, 0, 0, 12, 7, 0, 0, -1, 2, 0, -154, 39, 0, 0, 3, 1, 0, 0, 6, -7, 0, 0, 0, 46, -100, 0, 0, 26, 32, 0, 0, -4, -2, 0, 0 },
	Neck = { 234, 0, 0, -20, 10, 0, 0, -21, 10, 0, 0, 10, -2, 0, 89, 74, 0, 0, 4, -5, 0, 0, -8, -7, 0, 0, 0, 46, 53, 0, 0, 6, -6, 0, 0, 5, 2, 0, 0 },
	RightShoulder = { -278, -294, 136, 17, -46, 21, -17, 1, -12, -1, 7, 9, 6, -3, -169, 69, 17, -51, 5, 0, -6, 4, -4, -12, -2, 0, 273, -29, -2, 6, -26, 0, -26, -5, 5, 12, 6, -5, -3 },
	RightElbow = { 1721, -338, 172, 202, -151, 4, 20, -19, 20, -6, -6, 1, -7, -23, -24, 13, 5, -8, 0, 6, -1, 0, -1, -2, 1, 0, -19, 31, -12, -3, 9, -2, 4, 2, -2, 0, 1, 1, 0 },
	RightHip = { 649, 738, -101, -99, -46, -13, -5, -4, 33, -7, -6, 5, 0, -34, -53, 30, 38, -18, -12, -14, 9, -4, 1, -6, 0, 2, -31, 135, -131, -29, -24, 33, 38, -7, -4, -1, 5, -2, 0 },
	RightKnee = { -1158, -150, 356, 350, -97, 22, 10, 14, -22, 29, 17, -1, -3, -11, 33, -32, 5, -11, 4, 8, 0, 1, 1, 1, -1, 0, -2, -30, 16, 32, -10, -9, -8, 7, -1, 1, 0, 1, 0 },
	RightAnkle = { 378, -28, 21, -120, 154, 52, -188, -25, 37, -23, 2, 35, 2, 33, -32, 61, 17, -13, 28, 34, -11, -11, -7, -3, -2, -3, 71, -27, 50, 20, -7, 2, 45, -3, -25, -1, 2, -11, -2 },
	Pelvis = { 0, -26, 7, 0, 0, -4, -2, 0, 0, -1, -1, 0, 0, -168, 0, 0, 16, 0, 0, 0, 3, -4, 0, 0, 0, 2, 0, 0, 0, -23, -10, 0, 0, 6, 1, 0, 0, 0, 1 },
}
local IDLE: Rows = {
	Root = { -10, -4, 6, -5, 8, 1, -3, 30, -18, 4, -15, -31, -6, 15, 2, -9, -6, 5, 1, 0, -4 },
	Waist = { -70, 6, -10, 5, -7, -10, 6, -20, 9, -2, -12, -19, -5, 8, -4, 11, 22, -26, 9, -3, 0 },
	Neck = { 60, -33, 13, 6, 2, 9, -7, 20, -9, -2, 32, 29, 12, -16, 0, -3, -42, 22, -27, 9, 6 },
	RightShoulder = { -20, 2, 13, 3, 32, 7, -45, 160, 11, 2, -18, -85, 3, 50, 80, 1, -20, 5, -40, 3, 7 },
	LeftShoulder = { 30, -14, 25, -16, 9, 11, 1, -120, 30, -24, -1, -56, -19, 2, -90, -1, -21, 4, -27, -1, 7 },
	RightElbow = { 260, -10, -9, 3, -1, 0, -10, 120, -8, -4, 3, 2, 0, -8, -40, -1, 1, -2, 3, 1, -3 },
	LeftElbow = { 210, 1, -20, 18, -1, 4, 2, -100, 0, 13, -11, 1, -2, -1, 40, 0, 0, -1, -2, 0, 1 },
	Pelvis = { -16, -38, -22, 25, -20, 2, -5, -20, 2, 1, -1, -1, 1, 0, 0, 10, 2, -2, -6, 3, 1 },
}

local JOINTS = { "Root", "Waist", "Neck", "RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow",
	"RightHip", "RightKnee", "RightAnkle", "LeftHip", "LeftKnee", "LeftAnkle", "Pelvis" }

-- Pad shorter clips to the full width, and mirror the right side half a stride later where no left is given.
local function prepare(rows: Rows): Rows
	local out: Rows = {}
	for name, row in rows do
		local per = #row // 3
		local wide = table.create(3 * WIDTH, 0)
		for axis = 0, 2 do
			for i = 1, per do
				wide[axis * WIDTH + i] = row[axis * per + i] / 1000
			end
		end
		out[name] = wide
	end
	for _, part in { "Shoulder", "Elbow", "Hip", "Knee", "Ankle" } do
		if out["Right" .. part] and not out["Left" .. part] then
			local left = table.clone(out["Right" .. part])
			for axis = 0, 2 do
				local sign = if axis == 0 then 1 else -1
				left[axis * WIDTH + 1] *= sign
				for h = 1, HARMONICS do
					local shift = if h % 2 == 1 then -sign else sign
					left[axis * WIDTH + 2 * h] *= shift
					left[axis * WIDTH + 2 * h + 1] *= shift
				end
			end
			out["Left" .. part] = left
		end
	end
	return out
end

local Motion = { Walk = prepare(WALK), Run = prepare(RUN), Dash = prepare(DASH), Idle = prepare(IDLE) }

local wave = table.create(WIDTH, 0)
local value = { 0, 0, 0 }

--- Mix clips at `phase` (0 to 1) into `pose` as local joint rotations. Returns the pelvis offset in leg lengths.
--- `gain` scales the movement around each clip's average pose, so 1.1 is a slightly bigger performance.
function Motion.sample(pose: Pose, clips: { Rows }, weights: { number }, phase: number, gain: number): Vector3
	wave[1] = 1
	for h = 1, HARMONICS do
		wave[2 * h] = math.cos(2 * math.pi * h * phase) * gain
		wave[2 * h + 1] = math.sin(2 * math.pi * h * phase) * gain
	end
	local pelvis = Vector3.zero
	for _, name in JOINTS do
		value[1], value[2], value[3] = 0, 0, 0
		for c, clip in clips do
			local w = weights[c]
			local row = clip[name]
			if row and w > 0.001 then
				for axis = 0, 2 do
					local sum, base = 0, axis * WIDTH
					for i = 1, WIDTH do
						sum += row[base + i] * wave[i]
					end
					value[axis + 1] += sum * w
				end
			end
		end
		local v = Vector3.new(value[1], value[2], value[3])
		if name == "Pelvis" then
			pelvis = v
		else
			local angle = v.Magnitude
			pose[name] = if angle > 1e-5 then CFrame.fromAxisAngle(v / angle, angle) else CFrame.identity
		end
	end
	return pelvis
end

return Motion
