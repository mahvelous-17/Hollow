--!strict
--[=[
	ExecutionerStance: how an Executioner stands while the tail is out (client only, used by Poses).

	Upright and square where a Myriad crouches: the tail hangs over the left shoulder, so the weight sits
	on the right leg in front of it, one hand low and open toward the target, the other drawn back. It
	breathes in time with the tail. On the move the legs belong to the walk, and only the lean of the
	chest and the hang of the arms stay on top of it.

	Joint values are as in ExecutionerPoses.
]=]

local PoseFlow = require(script.Parent:WaitForChild("PoseFlow"))
local turnOf, solve = PoseFlow.turnOf, PoseFlow.solve

type Context = { base: (string) -> CFrame, t: number, still: number, fast: number, [string]: any }

local BREATH = 1.59 -- rad/s, as the tail's own (ExecutionerTail.guardNodes)
local SHIFT = 0.8

-- what is kept over the walk
local CARRY: { [string]: { number } } = {
	Waist = { -11, 0, 0 }, Neck = { 9, 0, 0 },
	RightShoulder = { -4, 0, 13 }, LeftShoulder = { -4, 0, -13 },
	RightElbow = { 26, 0, 0 }, LeftElbow = { 26, 0, 0 },
}

return function(ctx: Context): { [string]: CFrame }
	local t = ctx.t
	local function breath(behind: number): number
		return math.sin((t - behind) * BREATH)
	end
	local function shift(behind: number): number
		return math.sin((t - behind) * SHIFT)
	end
	local b, s = breath(0), shift(0)
	local joints = solve({
		Root = { -5, 20 + 1.6 * s, 1.4 * s, 0.04 * s, 0, -0.04 },
		Waist = { -13 + 2.2 * b, -7 - 2 * shift(0.25), -1.5 * s },
		Neck = { 1 - breath(0.3), 2.5 * shift(0.8), 0 },
		Lift = { 0 },
		RightHip = { 38 - 1.2 * s, 0, 9 }, RightKnee = { -50 + 1.4 * b + 2.5 * s, 0, 0 },
		LeftHip = { -10 - 1.2 * s, 0, -12 }, LeftKnee = { -34 + 1.4 * b - 2.5 * s, 0, 0 },
		RightShoulder = { 24 + 2 * breath(0.25), 0, 20 + 2 * breath(0.2) },
		RightElbow = { 50 + 3 * breath(0.45), 0, 0 }, RightWrist = { -14 + 4 * breath(0.65), 0, 0 },
		LeftShoulder = { -20 + 2 * breath(0.3), 0, -28 - 2 * breath(0.25) },
		LeftElbow = { 36 + 3 * breath(0.5), 0, 0 }, LeftWrist = { -10 + 4 * breath(0.7), 0, 0 },
	})
	local out: { [string]: CFrame } = {}
	local carry = 1 - 0.5 * ctx.fast
	for name, j in joints do
		local base = ctx.base(name)
		local add = CARRY[name]
		local moving = if add then base * CFrame.identity:Lerp(turnOf(add), carry) else base
		local standing = turnOf(j)
		if j[4] then
			standing += Vector3.new(j[4], j[5], j[6])
		end
		out[name] = moving:Lerp(standing, ctx.still)
	end
	return out
end
