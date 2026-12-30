--!strict
--[[
	The standing idle: weight drifting from foot to foot while the hips, chest and arms sway along.
	Aaron picked this one, so keep the numbers as they are.

	Generated in Roblox Studio (Assistant animation generator), measured frame by frame and stored as a
	few sine waves per joint, so it loops perfectly and blends with everything else.

	Rows: rotation about X, then Y, then Z in thousandths of a radian, each as
	constant, cos1, sin1, cos2, sin2, cos3, sin3. Pelvis is an offset in thousandths of a leg.
]]
local WIDTH = 7
local PERIOD = 5.6 -- seconds per loop

export type Pose = { [string]: CFrame }

local ROWS: { [string]: { number } } = {
	Root = { -10, -4, 6, -5, 8, 1, -3, 30, -18, 4, -15, -31, -6, 15, 2, -9, -6, 5, 1, 0, -4 },
	Waist = { -70, 6, -10, 5, -7, -10, 6, -20, 9, -2, -12, -19, -5, 8, -4, 11, 22, -26, 9, -3, 0 },
	Neck = { 60, -33, 13, 6, 2, 9, -7, 20, -9, -2, 32, 29, 12, -16, 0, -3, -42, 22, -27, 9, 6 },
	RightShoulder = { -20, 2, 13, 3, 32, 7, -45, 160, 11, 2, -18, -85, 3, 50, 80, 1, -20, 5, -40, 3, 7 },
	LeftShoulder = { 30, -14, 25, -16, 9, 11, 1, -120, 30, -24, -1, -56, -19, 2, -90, -1, -21, 4, -27, -1, 7 },
	RightElbow = { 260, -10, -9, 3, -1, 0, -10, 120, -8, -4, 3, 2, 0, -8, -40, -1, 1, -2, 3, 1, -3 },
	LeftElbow = { 210, 1, -20, 18, -1, 4, 2, -100, 0, 13, -11, 1, -2, -1, 40, 0, 0, -1, -2, 0, 1 },
	Pelvis = { -16, -38, -22, 25, -20, 2, -5, -20, 2, 1, -1, -1, 1, 0, 0, 10, 2, -2, -6, 3, 1 },
}

local Idle = {}
local wave = table.create(WIDTH, 1)
local angles = { 0, 0, 0 }

--- Fill `pose` with local joint rotations at time `t`. Returns the pelvis offset in leg lengths.
function Idle.sample(pose: Pose, t: number): Vector3
	for h = 1, 3 do
		wave[2 * h] = math.cos(2 * math.pi * h * t / PERIOD)
		wave[2 * h + 1] = math.sin(2 * math.pi * h * t / PERIOD)
	end
	local pelvis = Vector3.zero
	for name, row in ROWS do
		for axis = 0, 2 do
			local sum = 0
			for i = 1, WIDTH do
				sum += row[axis * WIDTH + i] * wave[i]
			end
			angles[axis + 1] = sum / 1000
		end
		local v = Vector3.new(angles[1], angles[2], angles[3])
		if name == "Pelvis" then
			pelvis = v
		else
			local angle = v.Magnitude
			pose[name] = if angle > 1e-5 then CFrame.fromAxisAngle(v / angle, angle) else CFrame.identity
		end
	end
	return pelvis
end

return Idle
