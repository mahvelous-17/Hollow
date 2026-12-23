--!strict
--[[
	Human motion for the walk, run, sprint and idle.

	Each clip was generated in Roblox Studio (Assistant animation generator), measured frame by frame,
	averaged over its strides and stored as a few sine waves per joint. That keeps the uneven timing of
	a real body (hips lead, chest follows, arms trail) while staying tiny, loop-perfect and blendable.

	Rows: rotation about X, then Y, then Z in thousandths of a radian, each as
	constant, cos1, sin1, cos2, sin2, ... of the stride phase. Pelvis is an offset in thousandths of a leg.
	Constants of the spine and shoulders are art directed: the raw run leaned 43 degrees.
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
local RUN: Rows = {
	Root = { -80, 15, 7, -38, 44, -2, -2, 5, 4, 0, -23, -67, 0, -1, 32, 7, -2, 0, -2, 93, 45, -3, -4, -40, -29, 3, -1 },
	Waist = { -190, -2, 9, 46, -44, 2, 0, -5, 5, 0, -229, 65, 1, -4, -16, -4, 2, 0, 29, -106, -61, 5, 1, 39, 28, -2, 1 },
	Neck = { 150, -57, -9, -48, 78, -4, 0, 1, -13, 0, 145, 18, 2, 6, -30, -7, 1, 0, -21, 86, 28, 0, 12, -30, -4, 0, -1 },
	RightShoulder = { -170, -117, 292, -91, 59, -10, -2, -7, -10, 110, 50, -82, -94, 84, -4, -11, 9, -25, 60, -81, -8, 39, -28, -9, 3, -1, 1 },
	RightElbow = { 1303, -282, 223, 87, -184, -5, -10, 21, 23, 480, -199, 156, 53, -119, -3, -9, 14, 17, -132, -31, -10, 21, -8, 1, 4, -2, -5 },
	Pelvis = { 0, 6, 10, 1, -1, 2, 0, 0, 0, -85, 3, 1, 11, -24, 0, 1, -1, -1, 0, 5, -1, -13, -3, 0, 1, 0, 0 },
}
local DASH: Rows = {
	Root = { -140, 4, 2, -42, 14, 0, 0, 3, 4, 0, 34, -178, 7, 1, -12, 14, 0, 0, -5, 84, 8, -2, 1, 13, -30, 0, 2 },
	Waist = { -330, 0, -1, 46, -5, -1, 1, -7, -5, 0, -210, 42, -3, 1, 6, -10, 0, 0, -14, -69, 6, 1, -1, -12, 30, 0, -2 },
	Neck = { 330, 14, -1, -81, -14, 1, 0, 13, -2, 0, 99, 76, -2, -4, 7, -14, -1, 0, 24, 43, 157, -8, -4, 8, -28, -1, 1 },
	RightShoulder = { -80, -514, 228, -84, -19, 6, 14, 0, -4, 260, -221, 134, -46, 26, -3, -24, -2, -5, 40, 20, 122, 50, 24, -14, -17, 3, -4 },
	RightElbow = { 1427, -76, 154, 133, -104, -23, 7, 3, 15, 560, -91, 101, 92, -62, -18, 15, 0, 11, -141, 22, -13, -2, 1, 2, -3, 4, -3 },
	Pelvis = { 0, -12, -9, 0, 0, 0, 0, 0, 0, -95, -1, 0, 16, -30, 0, 0, 0, 0, 0, -6, 2, -8, -3, -1, 0, -1, 0 },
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
