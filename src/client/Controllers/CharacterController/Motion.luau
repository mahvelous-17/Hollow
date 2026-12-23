--!strict
--[[
	Human motion for the walk, run, sprint and idle.

	Each clip was generated in Roblox Studio (Assistant animation generator), measured frame by frame,
	averaged over its strides and stored as a few sine waves per joint. That keeps the uneven timing of
	a real body (hips lead, chest follows, arms trail) while staying tiny, loop-perfect and blendable.

	Rows: rotation about X, then Y, then Z in thousandths of a radian, each as
	constant, cos1, sin1, cos2, sin2, ... of the stride phase. Pelvis is an offset in thousandths of a leg.
	Constants of the spine and shoulders are art directed: the raw sprint leaned 71 degrees.
	Phase 0 is the right foot at its furthest forward.
]]
local HARMONICS = 4
local WIDTH = 1 + 2 * HARMONICS

type Rows = { [string]: { number } }
export type Pose = { [string]: CFrame }

local WALK: Rows = {
	Root = { 30, 1, -2, 0, -25, -1, -1, -6, 133, 78, 0, 1, 1, 11, -1, -32, 23, 0, 1, -26, 2 },
	Waist = { -130, 0, 3, -11, 28, 1, 1, -6, -118, -20, -1, -1, 11, -9, 10, 37, -27, -1, -1, 28, -2 },
	Neck = { 80, -2, -6, 10, 17, 2, 0, 0, -26, -22, -1, -2, -10, 1, 0, -40, -17, 1, -3, -8, 5 },
	RightShoulder = { -20, -190, 58, 38, -23, -5, 0, 200, -168, -4, -2, 8, 1, -9, 60, -60, 19, 17, -31, -3, -2 },
	RightElbow = { 400, -67, 18, 59, -37, -19, -3, 200, -24, 8, 37, -23, -12, -2, -80, 0, 1, 6, -2, -2, 1 },
	Pelvis = { 0, -32, 45, -1, 1, -2, 0, -45, -2, 0, -24, -21, 0, 0, 0, -2, -2, 14, -13, 0, -1 },
}
local RUN: Rows = { -- a heavy, rolling run: shoulders carry the weight, arms hang wide
	Root = { -130, 0, 0, -24, 21, 0, 0, 3, 1, 0, 37, -45, 0, 0, 16, 3, 0, 0, 0, 38, 12, 0, 0, -32, -22, 0, 0 },
	Waist = { -260, 0, 0, 49, -15, 0, 0, 1, 2, 0, -118, 49, 0, 0, -16, 0, 0, 0, 0, -92, -58, 0, 0, 35, 22, 0, 0 },
	Neck = { 260, 0, 0, -76, -9, 0, 0, -11, -9, 0, 35, 39, 0, 0, -8, -9, 0, 0, 0, 20, 64, 0, 0, -9, 2, 0, 0 },
	RightShoulder = { -92, -150, 120, -36, 8, 1, -7, -3, -2, 23, -36, 69, 11, -6, -18, -12, 3, -1, 330, -22, 34, -23, -3, -7, 0, -2, 3 },
	RightElbow = { 1250, -90, 60, 0, -40, 4, 7, -1, 4, 620, 13, -1, 5, -2, 8, 0, -2, 3, -116, -13, 2, -3, -7, 4, 2, -1, -1 },
	Pelvis = { 0, -5, -5, 0, 0, 0, 0, 0, 0, -88, 0, 0, 13, -12, 0, 0, 0, 0, 0, 0, 0, -7, -2, 0, 0, 0, 0 },
}
local DASH: Rows = { -- a predator's sprint: folded low, head up, arms driving far behind
	Root = { -230, 0, 0, -41, 11, 0, 0, 1, 1, 0, 23, -60, 0, 0, -9, 4, 0, 0, 0, 73, -29, 0, 0, 4, -19, 0, 0 },
	Waist = { -500, 0, 0, 32, -4, 0, 0, -3, -3, 0, -200, 55, 0, 0, 8, -10, 0, 0, 0, -119, -51, 0, 0, -7, 17, 0, 0 },
	Neck = { 430, 0, 0, -44, -29, 0, 0, 6, 2, 0, 99, 10, 0, 0, 5, -1, 0, 0, 0, 41, 115, 0, 0, 6, -7, 0, 0 },
	RightShoulder = { 60, -430, 440, -81, -9, 17, -2, -2, 9, -250, 59, 172, -40, 97, 4, 5, -10, -2, 420, -300, 17, 13, -56, 1, 8, -3, 2 },
	RightElbow = { 1350, 67, -73, -19, -38, -7, -23, 11, -1, 620, 175, -51, 18, 18, 6, -3, 2, -2, -128, 22, 42, -13, 7, 2, -8, 3, -4 },
	Pelvis = { 0, -24, -5, 0, 0, -1, 0, 0, 0, -121, 0, 0, 2, 2, 0, 0, 0, 0, 0, 0, 0, -12, -2, 0, 0, -3, 0 },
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

local JOINTS = { "Root", "Waist", "Neck", "RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow", "Pelvis" }

-- Pad shorter clips to the full width, and mirror the right arm half a stride later where no left arm is given.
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
	for _, part in { "Shoulder", "Elbow" } do
		if not out["Left" .. part] then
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
			if w > 0.001 then
				local row = clip[name]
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
