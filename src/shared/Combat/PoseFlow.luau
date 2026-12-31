--!strict
--[[
	PoseFlow: turns a few sparse poses into one continuous motion (client only, used by Poses).

	A key is a pose the body passes THROUGH, not a stop. Every joint has one curve of its own through
	the keys that name it, so a joint that a key leaves out keeps travelling to its next one: that is
	how an arm can still be coming round after the hips have landed. On top of that:

	  drag    each joint runs a little early or late: hips lead, hands trail
	  gaze    the head stays on the target however the chest turns; `Neck` is added to that
	  feet    the hips sit as low as the straighter leg needs, the soles stay level, and the legs do
	          not turn with the hips
	  Lift    { 0..1 }: how far the body is off the ground. At 1 the keys set the height themselves
	  snap    on a key (0..1): the share of the way there that the body hangs back, so the blow
	          leaves late and lands fast
	  weight  each joint is pulled along by a spring, heavy hips to loose wrists: it runs a little
	          past the blow and settles once

	Same joint values as Poses: { rx, ry, rz } degrees, { .., px, py, pz } studs.
]]

type Joints = { [string]: { number } }
export type Key = { t: number, ease: string?, joints: Joints }

local THIGH, SHIN = 0.863, 0.973 -- studs, on a body with a HipHeight of 2.1
local STEP = 1 / 90 -- the curve is baked this fine
local GAZE = 0.88
local PIVOT = 0.65 -- the share of the hips' turn that the feet do not follow

-- seconds a joint runs behind the key (negative: ahead of it)
local DRAG: { [string]: number } = {
	Root = -0.02, RightHip = -0.02, LeftHip = -0.02, RightKnee = -0.02, LeftKnee = -0.02,
	Waist = 0, RightShoulder = 0.016, LeftShoulder = 0.016, RightElbow = 0.036, LeftElbow = 0.036,
	RightWrist = 0.055, LeftWrist = 0.055,
}

-- how each joint is pulled along: { stiffness (rad/s), damping (1 = never runs past) }
local PULL: { [string]: { number } } = {
	Root = { 70, 0.85 }, Waist = { 58, 0.62 }, Neck = { 40, 0.75 },
	RightShoulder = { 52, 0.58 }, LeftShoulder = { 52, 0.58 }, RightElbow = { 44, 0.6 }, LeftElbow = { 44, 0.6 },
	RightWrist = { 34, 0.55 }, LeftWrist = { 34, 0.55 },
}
local PULL_LEGS = { 80, 1 }
local HANG = 0.12 -- how far it creeps toward a snap key while it hangs back

--- A curve through the values that never swings past them (Fritsch-Carlson).
local function curve(ts: { number }, vs: { number }): (number) -> number
	local n = #ts
	local d: { number }, m: { number } = {}, {}
	for i = 1, n - 1 do
		d[i] = (vs[i + 1] - vs[i]) / (ts[i + 1] - ts[i])
	end
	m[1], m[n] = 0, 0
	for i = 2, n - 1 do
		if d[i - 1] * d[i] <= 0 then
			m[i] = 0
		else
			local a, b = ts[i] - ts[i - 1], ts[i + 1] - ts[i]
			m[i] = 3 * (a + b) / ((2 * b + a) / d[i - 1] + (b + 2 * a) / d[i])
		end
	end
	return function(t: number): number
		if t <= ts[1] then
			return vs[1]
		end
		for i = 1, n - 1 do
			if t <= ts[i + 1] then
				local h = ts[i + 1] - ts[i]
				local x = (t - ts[i]) / h
				local x2, x3 = x * x, x * x * x
				return (2 * x3 - 3 * x2 + 1) * vs[i] + (x3 - 2 * x2 + x) * h * m[i]
					+ (3 * x2 - 2 * x3) * vs[i + 1] + (x3 - x2) * h * m[i + 1]
			end
		end
		return vs[n]
	end
end

local function turnOf(j: { number }): CFrame
	return CFrame.Angles(math.rad(j[1]), math.rad(j[2]), math.rad(j[3]))
end

--- Finish a pose: the head's gaze, and legs that stand on the ground. Changes `joints`.
local function solve(joints: Joints): Joints
	local root, neck = joints.Root, joints.Neck
	local rx, ry, rz = CFrame.identity:Lerp((turnOf(root) * turnOf(joints.Waist)):Inverse(), GAZE):ToEulerAnglesXYZ()
	joints.Neck = { math.deg(rx) + neck[1], math.deg(ry) + neck[2], math.deg(rz) + neck[3] }

	local lift = joints.Lift[1]
	joints.Lift = nil :: any
	local ground = 1 - lift
	local reach = 0
	for _, side in { "Right", "Left" } do
		local hip, knee = joints[side .. "Hip"], joints[side .. "Knee"]
		-- the legs do not tip over or turn with the hips
		hip[1] -= root[1] * ground
		hip[2] -= root[2] * PIVOT * ground
		hip[3] -= root[3] * ground
		local a = root[1] + hip[1]
		local wide = math.cos(math.rad(root[3] + hip[3]))
		reach = math.max(reach, (THIGH * math.cos(math.rad(a)) + SHIN * math.cos(math.rad(a + knee[1]))) * wide)
		joints[side .. "Ankle"] = { -(a + knee[1]) * 0.85 * ground - 28 * lift, 0, -(root[3] + hip[3]) * 0.8 * ground }
	end
	root[5] += (reach - THIGH - SHIN) * ground
	return joints
end

--- Bake sparse keys into dense ones that Poses plays back.
local function flow(length: number, keys: { { [string]: any } }): { Key }
	local names: { [string]: boolean } = { Root = true, Waist = true, Neck = true, Lift = true, RightHip = true, LeftHip = true, RightKnee = true, LeftKnee = true }
	for _, k in keys do
		for name in k do
			if name ~= "t" and name ~= "snap" then
				names[name] = true
			end
		end
	end
	local at: { [string]: { (number) -> number } } = {}
	for name in names do
		at[name] = {}
		for c = 1, 6 do
			local ts, vs = { 0 }, { 0 }
			for _, k in keys do
				if k[name] then
					local v = k[name][c] or 0
					if k.snap then
						local t0, v0 = ts[#ts], vs[#vs]
						table.insert(ts, t0 + (k.t - t0) * k.snap)
						table.insert(vs, v0 + (v - v0) * HANG)
					end
					table.insert(ts, k.t)
					table.insert(vs, v)
				end
			end
			table.insert(ts, length)
			table.insert(vs, 0)
			at[name][c] = curve(ts, vs)
		end
	end
	local out: { Key } = {}
	local count = math.ceil(length / STEP)
	local step = length / count / 2
	local where: { [string]: { number } }, going: { [string]: { number } } = {}, {}
	for name in names do
		where[name], going[name] = table.create(6, 0), table.create(6, 0)
	end
	for i = 0, count do
		local t = length * i / count
		local joints: Joints = {}
		for name, axes in at do
			-- the drag closes at both ends, so everything starts and stops together
			local drag = (DRAG[name] or 0) * math.clamp(t / 0.06, 0, 1) * math.clamp((length - t) / 0.12, 0, 1)
			local v = {}
			local pull = PULL[name] or PULL_LEGS
			local w, damp = pull[1], pull[2]
			-- a spring runs this far behind a steady move: aim ahead by as much, so the blow stays on time
			local ahead = 2 * damp / w
			local close = math.clamp((length - t) / 0.12, 0, 1)
			for c = 1, 6 do
				local goal = axes[c](math.min(t - drag + ahead, length))
				local x, dx = where[name][c], going[name][c]
				for _ = 1, 2 do
					dx += (w * w * (goal - x) - 2 * damp * w * dx) * step
					x += dx * step
				end
				where[name][c], going[name][c] = x, dx
				v[c] = x * close
			end
			if name == "RightElbow" or name == "LeftElbow" then
				v[1] = math.max(v[1], 0)
			elseif name == "RightKnee" or name == "LeftKnee" then
				v[1] = math.min(v[1], 0)
			end
			joints[name] = v
		end
		out[i + 1] = { t = t, ease = "linear", joints = solve(joints) }
	end
	return out
end

return { flow = flow, solve = solve, turnOf = turnOf }
