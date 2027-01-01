--!strict
--[[
	Ratchet: how a Warden carries and swings the blade (client only, used by Poses).

	The solver is AristocratPoses': a key says where the upper arm and the blade point, in the space of
	the character (+X right, +Y up, -Z forward), and which way the cutting edge faces. This blade is held,
	not grown, so the forearm is worked out from the blade (AristocratPoses.Style); `grip` is how many degrees
	the wrist straightens (-) or cocks (+) it.

	It is a greatsword, and heavy. It rests on the shoulder, takes both hands to swing (`both`), every cut starts with
	the body and ends past where he wanted it, and when he runs it trails behind him.
]]
local AristocratPoses = require(script.Parent:WaitForChild("AristocratPoses"))

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z).Unit
end
local act = AristocratPoses.act

local ACTS = {
	-- The four M1s are slow to start and impossible to stop: he sinks and turns first and the blade is dragged up
	-- after him, it hangs for a moment, then it falls. It goes past where he wanted it and takes him along. Both hands.

	-- From over the shoulder down into the road at his left.
	Notch = act(1.12, {
		{ t = 0.15, ease = "soft", pitch = -5, lean = -7, wz = -6, yaw = -20, wy = -26, wx = 4, ny = 36, both = 1,
			arm = v(0.3, 0.1, -0.5), blade = v(0.36, 0.72, 0.6), edge = v(-0.2, 0.7, -0.68),
			lsx = 46, lsz = -12, le = 50, rh = -6, rk = -40, lh = 34, lk = -52 },
		{ t = 0.28, ease = "soft", pitch = 11, lean = -9, wz = -8, yaw = -26, wy = -32, wx = 15, ny = 44, pz = 0.25, both = 1,
			arm = v(0.3, 0.82, -0.12), blade = v(0.3, 0.02, 0.95), edge = v(-0.15, 0.98, 0.03),
			lsx = 120, lsz = -12, le = 60, rh = -22, rk = -18, lh = 40, lk = -44 },
		{ t = 0.355, ease = "fall", pitch = 0, lean = -2, wz = -2, yaw = -6, wy = -8, wx = 2, ny = 12, pz = -0.05, both = 1,
			arm = v(0.05, 0.5, -0.8), blade = v(0.3, 0.92, -0.05), edge = v(-0.35, 0.15, -0.92),
			lsx = 90, lsz = 0, le = 40, rh = 22, rk = -44, lh = 8, lk = -30 },
		{ t = 0.4, ease = "lin", pitch = -18, lean = 4, wz = 4, yaw = 10, wy = 12, wx = -14, ny = -14, pz = -0.35, both = 1,
			arm = v(-0.2, -0.1, -0.97), blade = v(0.02, 0.02, -1), edge = v(-0.55, -0.83, 0),
			lsx = 50, lsz = 10, le = 30, rh = 46, rk = -54, lh = -20, lk = -24 },
		{ t = 0.49, ease = "out", pitch = -32, lean = 13, wz = 12, yaw = 26, wy = 30, wx = -25, ny = -40, pz = -0.6, both = 1,
			arm = v(-0.42, -0.74, -0.52), blade = v(-0.64, -0.5, -0.58), edge = v(-0.5, -0.25, 0.83),
			lsx = 20, lsz = 10, le = 40, rh = 66, rk = -84, lh = -40, lk = -26 },
		{ t = 0.68, ease = "soft", pitch = -29, lean = 12, wz = 11, yaw = 25, wy = 29, wx = -23, ny = -36, pz = -0.55, both = 1,
			arm = v(-0.4, -0.78, -0.48), blade = v(-0.68, -0.5, -0.53), edge = v(-0.5, -0.25, 0.83),
			lsx = 20, lsz = 10, le = 40, rh = 62, rk = -84, lh = -38, lk = -28 },
		{ t = 0.94, ease = "soft", pitch = -9, lean = 3, wz = 3, yaw = 5, wy = 5, wx = -8, ny = -8, left = 0.8, leg = 0.6, both = 0.8,
			arm = v(0.15, -0.9, -0.4), blade = v(0.2, 0.2, -0.95), edge = v(-0.1, -0.95, -0.2),
			lsx = 10, lsz = -12, le = 40, rh = 22, rk = -34, lh = -10, lk = -18 },
	}),

	-- It is going that way anyhow, so he goes with it: once round, the blade dragging behind, and through them.
	Backspin = act(1.16, {
		{ t = 0.12, ease = "soft", turn = 26, pitch = -15, lean = 9, wz = 6, yaw = 20, wy = 30, wx = -14, ny = -20, both = 1,
			arm = v(-0.4, -0.62, -0.66), blade = v(-0.9, -0.3, -0.3), edge = v(-0.3, -0.1, 0.95),
			lsx = 20, lsz = 10, le = 40, rh = 34, rk = -62, lh = -6, lk = -50 },
		{ t = 0.27, ease = "into", turn = 176, pitch = -8, lean = -8, wz = -6, yaw = -14, wy = -30, wx = -6, ny = 44, both = 1,
			arm = v(0.42, -0.42, -0.72), blade = v(0.88, -0.12, 0.42), edge = v(-0.4, 0, -0.92),
			lsx = 40, lsz = 10, le = 40, rh = 30, rk = -74, lh = -4, lk = -26 },
		{ t = 0.4, ease = "lin", turn = 346, pitch = -12, lean = 2, wz = 2, yaw = 2, wy = -4, wx = -10, ny = 0, pz = -0.3, both = 1,
			arm = v(-0.05, -0.28, -0.95), blade = v(0.12, 0.03, -1), edge = v(-1, -0.1, -0.1),
			lsx = 50, lsz = 10, le = 30, rh = 44, rk = -56, lh = -16, lk = -32 },
		{ t = 0.5, ease = "out", turn = 384, pitch = -17, lean = 12, wz = 11, yaw = 22, wy = 34, wx = -13, ny = -46, pz = -0.5, both = 1,
			arm = v(-0.62, -0.36, -0.68), blade = v(-0.96, -0.12, 0.05), edge = v(0.05, 0, 1),
			lsx = 20, lsz = 10, le = 40, rh = 56, rk = -76, lh = -36, lk = -30 },
		{ t = 0.68, ease = "soft", turn = 378, pitch = -16, lean = 11, wz = 10, yaw = 21, wy = 34, wx = -14, ny = -42, pz = -0.45, both = 1,
			arm = v(-0.58, -0.48, -0.66), blade = v(-0.93, -0.3, 0.05), edge = v(0.05, 0, 1),
			lsx = 20, lsz = 10, le = 40, rh = 52, rk = -76, lh = -34, lk = -32 },
		{ t = 0.96, ease = "soft", turn = 361, pitch = -6, lean = 3, wz = 3, yaw = 6, wy = 8, wx = -5, ny = -10, left = 0.8, leg = 0.6, both = 0.8,
			arm = v(0.1, -0.88, -0.45), blade = v(0.1, 0.25, -0.95), edge = v(-0.2, -0.9, -0.3),
			lsx = 10, lsz = -14, le = 40, rh = 20, rk = -34, lh = -10, lk = -18 },
	}),

	-- He gets under it, heaves with his legs, and it comes up across them from the left.
	Crank = act(1.2, {
		{ t = 0.16, ease = "soft", pitch = -24, lean = 13, wz = 10, yaw = 30, wy = 40, wx = -18, ny = -58, both = 1,
			arm = v(-0.5, -0.66, -0.5), blade = v(-0.88, -0.42, 0.2), edge = v(0.1, -0.1, -0.99),
			lsx = 20, lsz = 10, le = 40, rh = 54, rk = -96, lh = -8, lk = -70 },
		{ t = 0.3, ease = "soft", pitch = -18, lean = 5, wz = 2, yaw = 10, wy = 22, wx = -14, ny = -30, both = 1,
			arm = v(-0.5, -0.6, -0.62), blade = v(-0.92, -0.38, 0), edge = v(0.1, -0.1, -0.99),
			lsx = 20, lsz = 10, le = 40, rh = 40, rk = -74, lh = 8, lk = -62 },
		{ t = 0.43, ease = "fall", pitch = -4, lean = -4, wz = -4, yaw = -6, wy = -6, wx = -2, ny = 8, pz = -0.25, both = 1,
			arm = v(-0.05, -0.12, -1), blade = v(-0.02, 0.14, -1), edge = v(0.88, 0.47, 0),
			lsx = 50, lsz = 10, le = 30, rh = 4, rk = -26, lh = 30, lk = -40 },
		{ t = 0.53, ease = "out", pitch = 11, lean = -14, wz = -13, yaw = -28, wy = -36, wx = 13, ny = 54, pz = -0.3, both = 1,
			arm = v(0.5, 0.56, -0.5), blade = v(0.66, 0.62, 0.42), edge = v(0.1, -0.5, 0.86),
			lsx = 90, lsz = -10, le = 50, rh = -30, rk = -14, lh = 46, lk = -56 },
		{ t = 0.7, ease = "soft", pitch = 9, lean = -13, wz = -12, yaw = -27, wy = -36, wx = 11, ny = 52, pz = -0.25, both = 1,
			arm = v(0.46, 0.5, -0.52), blade = v(0.56, 0.58, 0.58), edge = v(0.1, -0.6, 0.78),
			lsx = 90, lsz = -10, le = 50, rh = -28, rk = -16, lh = 44, lk = -56 },
		{ t = 0.98, ease = "soft", pitch = -1, lean = -4, wz = -4, yaw = -8, wy = -10, wx = 0, ny = 14, left = 0.6, leg = 0.5, both = 0.5,
			arm = v(0.45, -0.5, -0.55), blade = v(0.34, 0.8, 0.5), edge = v(-0.05, 0.5, -0.85),
			lsx = 30, lsz = -8, le = 40, rh = -6, rk = -20, lh = 18, lk = -30 },
	}),

	-- All of it over his head, as far back as it will go, and everything he has behind it. Then he has to pull it out.
	Deadfall = act(1.62, {
		{ t = 0.2, ease = "soft", pitch = -15, lean = -4, wz = -3, yaw = -14, wy = -16, wx = -12, ny = 22, both = 1,
			arm = v(0.2, -0.2, -0.85), blade = v(0.2, 0.9, 0.3), edge = v(0, 0.3, -0.95),
			lsx = 60, lsz = 10, le = 60, rh = 30, rk = -78, lh = 26, lk = -76 },
		{ t = 0.43, ease = "soft", pitch = 16, lean = -3, wz = -3, yaw = -6, wy = -8, wx = 20, ny = 10, nx = -8, both = 1,
			arm = v(0.02, 0.98, -0.12), blade = v(0.04, 0.12, 0.99), edge = v(0, 0.99, -0.12),
			lsx = 160, lsz = 10, le = 50, rh = -14, rk = -6, lh = 30, lk = -30 },
		{ t = 0.56, ease = "soft", pitch = 20, lean = -3, wz = -3, yaw = -6, wy = -8, wx = 24, ny = 10, nx = -10, both = 1,
			arm = v(0.02, 0.97, 0.05), blade = v(0.03, -0.22, 0.97), edge = v(0, 0.97, 0.22),
			lsx = 165, lsz = 10, le = 50, rh = -18, rk = -4, lh = 38, lk = -38 },
		{ t = 0.665, ease = "fall", pitch = 0, lean = -1, wz = -1, yaw = -1, wy = -2, wx = 2, ny = 2, pz = -0.2, both = 1,
			arm = v(-0.05, 0.6, -0.78), blade = v(0.02, 0.97, -0.2), edge = v(0, -0.2, -0.98),
			lsx = 110, lsz = 10, le = 40, rh = 34, rk = -50, lh = -4, lk = -24 },
		{ t = 0.72, ease = "lin", pitch = -32, lean = 2, wz = 2, yaw = 4, wy = 5, wx = -26, ny = -6, nx = 10, pz = -0.7, both = 1,
			arm = v(-0.2, -0.45, -0.87), blade = v(0, -0.28, -0.96), edge = v(0, -0.96, 0.28),
			lsx = 60, lsz = 10, le = 30, rh = 74, rk = -92, lh = -36, lk = -50 },
		{ t = 0.78, ease = "out", pitch = -42, lean = 3, wz = 3, yaw = 5, wy = 6, wx = -34, ny = -7, nx = 18, pz = -0.8, both = 1,
			arm = v(-0.2, -0.66, -0.72), blade = v(0, -0.46, -0.89), edge = v(0, -0.89, 0.46),
			lsx = 50, lsz = 10, le = 20, rh = 84, rk = -108, lh = -44, lk = -56 },
		{ t = 1.04, ease = "soft", pitch = -39, lean = 3, wz = 3, yaw = 5, wy = 6, wx = -31, ny = -7, nx = 16, pz = -0.76, both = 1,
			arm = v(-0.2, -0.68, -0.7), blade = v(0, -0.45, -0.89), edge = v(0, -0.89, 0.45),
			lsx = 50, lsz = 10, le = 20, rh = 80, rk = -106, lh = -42, lk = -58 },
		-- it does not want to come
		{ t = 1.2, ease = "soft", pitch = -24, lean = -3, wz = -4, yaw = -10, wy = -12, wx = -16, ny = 12, pz = -0.3, both = 1,
			arm = v(-0.1, -0.8, -0.55), blade = v(0.02, -0.38, -0.92), edge = v(0, -0.92, 0.38),
			lsx = 40, lsz = 10, le = 30, rh = 50, rk = -84, lh = -14, lk = -58 },
		{ t = 1.42, ease = "soft", pitch = -6, yaw = -4, wy = -5, wx = -3, ny = 7, left = 0.7, leg = 0.6, both = 0.6,
			arm = v(0.3, -0.78, -0.4), blade = v(0.25, 0.55, -0.6), edge = v(0, -0.7, -0.7),
			lsx = 20, lsz = -8, le = 40, rh = 16, rk = -30, lh = -4, lk = -20 },
	}),

	-- The motor catches, and drags him in after it.
	Drive = act(1.06, {
		{ t = 0.13, ease = "out", pitch = -6, lean = -6, wz = -4, yaw = -32, wy = -28, wx = 0, ny = 54, pz = 0.35, grip = -18,
			arm = v(0.5, -0.35, 0.8), blade = v(0.1, 0.06, -1), edge = v(0.1, -1, -0.06),
			lsx = 78, lsz = 14, le = 14, rh = 4, rk = -60, lh = 36, lk = -52 },
		{ t = 0.26, ease = "into", pitch = -24, lean = 4, yaw = 22, wy = 24, wx = -18, ny = -42, pz = -0.6, grip = -34,
			arm = v(0.05, 0.08, -1), blade = v(-0.03, 0.04, -1), edge = v(0, -1, -0.04),
			lsx = -56, lsz = -20, le = 10, rh = 64, rk = -64, lh = -46, lk = -6 },
		{ t = 0.38, ease = "lin", pitch = -27, lean = 5, yaw = 25, wy = 27, wx = -18, ny = -46, pz = -0.7, grip = -34,
			arm = v(0.02, 0.05, -1), blade = v(-0.05, 0.1, -1), edge = v(0.1, -1, -0.1),
			lsx = -60, lsz = -22, le = 10, rh = 66, rk = -66, lh = -48, lk = -6 },
		{ t = 0.46, ease = "soft", pitch = -24, lean = 2, yaw = 18, wy = 20, wx = -16, ny = -34, pz = -0.65, grip = -20,
			arm = v(0.1, -0.15, -1), blade = v(0, -0.06, -1), edge = v(0.3, -0.95, 0.06),
			lsx = -46, lsz = -24, le = 20, rh = 60, rk = -64, lh = -42, lk = -10 },
		-- torn out to the side
		{ t = 0.56, ease = "out", pitch = -10, lean = -8, wz = -8, yaw = -16, wy = -20, wx = -4, ny = 30, pz = -0.5,
			arm = v(0.85, -0.2, -0.45), blade = v(0.86, 0.24, -0.4), edge = v(0.45, 0.1, 0.88),
			lsx = 10, lsz = -40, le = 30, rh = 50, rk = -60, lh = -34, lk = -16 },
		{ t = 0.72, ease = "soft", pitch = -8, lean = -6, wz = -6, yaw = -14, wy = -18, wx = -3, ny = 27, pz = -0.4,
			arm = v(0.82, -0.3, -0.42), blade = v(0.84, 0.3, -0.3), edge = v(0.4, 0.1, 0.9),
			lsx = 8, lsz = -36, le = 30, rh = 44, rk = -54, lh = -30, lk = -16 },
		{ t = 0.9, ease = "soft", pitch = -2, lean = -1, yaw = -4, wy = -5, ny = 7, left = 0.5, leg = 0.6,
			arm = v(0.5, -0.75, -0.3), blade = v(0.5, 0.55, -0.4), edge = v(0.1, -0.2, -0.95),
			lsx = 2, lsz = -12, le = 20, rh = 16, rk = -24, lh = -8, lk = -10 },
	}),

	-- The flat of it up in front of him, the free hand on the spine.
	Brace = act(1, {
		{ t = 0.05, ease = "out", pitch = -8, lean = -2, yaw = -16, wy = -14, wx = -8, ny = 26, pz = 0.15,
			arm = v(0.4, -0.3, -0.85), blade = v(-0.72, 0.66, -0.2), edge = v(-0.3, -0.05, -0.95),
			lsx = 88, lsz = 26, le = 76, rh = 8, rk = -46, lh = 30, lk = -44 },
		{ t = 0.38, ease = "soft", pitch = -10, lean = -2, yaw = -18, wy = -15, wx = -9, ny = 28, pz = 0.25,
			arm = v(0.4, -0.26, -0.86), blade = v(-0.74, 0.64, -0.2), edge = v(-0.3, -0.05, -0.95),
			lsx = 90, lsz = 26, le = 78, rh = 6, rk = -52, lh = 32, lk = -48 },
		{ t = 0.58, ease = "into", pitch = -14, lean = 6, wz = 6, yaw = 8, wy = 12, wx = -14, ny = -10, nx = -6,
			arm = v(0.25, -0.85, -0.45), blade = v(0.1, -0.35, -0.93), edge = v(0, -0.93, 0.35),
			lsx = 20, lsz = -24, le = 30, rh = 30, rk = -46, lh = -10, lk = -28 },
		{ t = 0.78, ease = "soft", pitch = -6, lean = 3, wz = 3, yaw = 4, wy = 6, wx = -6, ny = -5, left = 0.6, leg = 0.8,
			arm = v(0.3, -0.85, -0.4), blade = v(0.2, 0.2, -0.96), edge = v(0, -0.96, -0.2),
			lsx = 8, lsz = -12, le = 22, rh = 18, rk = -28, lh = -6, lk = -16 },
	}),

	-- The drum screams with the blade held off behind him. Then all of it at once, up over and down.
	Overwind = act(1.3, {
		{ t = 0.14, ease = "out", pitch = -16, lean = -6, wz = -6, yaw = -34, wy = -34, wx = -10, ny = 60, pz = 0.3,
			arm = v(0.72, -0.5, 0.5), blade = v(0.5, -0.12, 0.86), edge = v(0.1, -1, -0.1),
			lsx = 60, lsz = 24, le = 40, rh = 10, rk = -70, lh = 36, lk = -66 },
		{ t = 0.31, ease = "lin", pitch = -19, lean = -7, wz = -7, yaw = -38, wy = -37, wx = -12, ny = 66, pz = 0.4,
			arm = v(0.74, -0.46, 0.52), blade = v(0.52, -0.06, 0.86), edge = v(0.1, -1, -0.06),
			lsx = 64, lsz = 24, le = 42, rh = 10, rk = -78, lh = 38, lk = -74 },
		{ t = 0.39, ease = "into", pitch = 6, lean = -2, wz = -2, yaw = -12, wy = -14, wx = 8, ny = 20,
			arm = v(0.45, 0.85, 0.1), blade = v(0.25, 0.8, 0.5), edge = v(-0.1, 0.5, -0.85),
			lsx = 130, lsz = 20, le = 30, rh = 18, rk = -30, lh = 22, lk = -40 },
		{ t = 0.46, ease = "lin", pitch = -24, lean = 5, wz = 5, yaw = 14, wy = 16, wx = -18, ny = -20, pz = -0.5,
			arm = v(0.1, 0, -1), blade = v(0, 0, -1), edge = v(-0.25, -0.97, 0),
			lsx = 40, lsz = 6, le = 30, rh = 58, rk = -70, lh = -32, lk = -34 },
		{ t = 0.53, ease = "out", pitch = -34, lean = 9, wz = 8, yaw = 24, wy = 28, wx = -26, ny = -34, nx = 10, pz = -0.65,
			arm = v(-0.25, -0.6, -0.75), blade = v(-0.4, -0.42, -0.82), edge = v(-0.2, -0.85, 0.5),
			lsx = -10, lsz = -40, le = 36, rh = 68, rk = -88, lh = -40, lk = -30 },
		{ t = 0.8, ease = "soft", pitch = -31, lean = 8, wz = 7, yaw = 23, wy = 27, wx = -24, ny = -32, nx = 10, pz = -0.6,
			arm = v(-0.22, -0.64, -0.73), blade = v(-0.4, -0.4, -0.83), edge = v(-0.2, -0.86, 0.48),
			lsx = -8, lsz = -36, le = 36, rh = 65, rk = -84, lh = -38, lk = -30 },
		{ t = 1.05, ease = "soft", pitch = -6, lean = 1, yaw = 4, wy = 5, wx = -4, ny = -6, left = 0.5, leg = 0.7,
			arm = v(0.3, -0.85, -0.4), blade = v(0.25, 0.3, -0.92), edge = v(0, -0.92, -0.3),
			lsx = -4, lsz = -12, le = 24, rh = 20, rk = -30, lh = -10, lk = -14 },
	}),

	-- He holds it up by his face, squeezes, and it opens up.
	Redline = act(1.1, {
		{ t = 0.16, ease = "out", pitch = -8, yaw = -6, wy = -10, wx = -10, ny = 12, nx = -8,
			arm = v(0.3, -0.55, -0.75), blade = v(-0.1, 0.98, 0.1), edge = v(-0.1, -0.1, -0.99),
			lsx = 80, lsz = 20, le = 74, rh = 8, rk = -36, lh = 20, lk = -36 },
		{ t = 0.34, ease = "lin", pitch = -12, yaw = -8, wy = -12, wx = -14, ny = 14, nx = -8,
			arm = v(0.3, -0.5, -0.78), blade = v(-0.12, 0.98, 0.14), edge = v(-0.1, -0.15, -0.98),
			lsx = 84, lsz = 20, le = 78, rh = 8, rk = -46, lh = 22, lk = -46 },
		{ t = 0.44, ease = "into", pitch = 8, lean = -5, wz = -5, yaw = -12, wy = -22, wx = 10, ny = 26, nx = 8,
			arm = v(0.85, 0.15, -0.3), blade = v(0.85, 0.5, -0.1), edge = v(0.1, -0.3, -0.95),
			lsx = -20, lsz = -50, le = 50, rh = -14, rk = -14, lh = 24, lk = -28 },
		{ t = 0.64, ease = "soft", pitch = 8, lean = -5, wz = -5, yaw = -12, wy = -21, wx = 10, ny = 25, nx = 8,
			arm = v(0.84, 0.1, -0.3), blade = v(0.84, 0.52, -0.05), edge = v(0.1, -0.3, -0.95),
			lsx = -18, lsz = -46, le = 48, rh = -13, rk = -14, lh = 23, lk = -27 },
		{ t = 0.86, ease = "soft", yaw = -3, wy = -5, ny = 6, left = 0.5, leg = 0.5,
			arm = v(0.5, -0.6, -0.4), blade = v(0.4, 0.8, 0.1), edge = v(0, 0, -1), le = 24 },
	}),

	-- Air combo: the chain bites low and throws them up off it.
	Jackup = act(0.7, {
		{ t = 0.11, ease = "out", pitch = -16, lean = -5, wz = -5, yaw = -14, wy = -22, wx = -14, ny = 28, grip = -10,
			arm = v(0.55, -0.75, 0.3), blade = v(0.5, -0.45, -0.6), edge = v(-0.2, 0.6, -0.75),
			lsx = 34, lsz = -12, le = 50, rh = 30, rk = -72, lh = 28, lk = -66 },
		{ t = 0.21, ease = "into", pitch = 6, lean = 3, wz = 3, yaw = 6, wy = 8, wx = 2, ny = -10, grip = -20,
			arm = v(0.2, -0.3, -0.93), blade = v(0.05, 0.3, -0.95), edge = v(-0.2, 0.93, 0.3),
			lsx = -12, lsz = -26, le = 40, rh = 6, rk = -18, lh = 10, lk = -18 },
		{ t = 0.3, ease = "out", pitch = 16, lean = 5, wz = 5, yaw = 10, wy = 14, wx = 14, ny = -16,
			arm = v(0.1, 0.7, -0.7), blade = v(-0.1, 0.93, 0.34), edge = v(-0.1, -0.34, 0.93),
			lsx = -30, lsz = -30, le = 34, rh = -6, rk = -6, lh = 4, lk = -6 },
		{ t = 0.52, ease = "soft", pitch = 2, wy = 4, ny = -4, left = 0.5, leg = 0.6,
			arm = v(0.4, -0.4, -0.7), blade = v(0.2, 0.9, 0.3), edge = v(0, 0.3, -0.95), le = 16 },
	}),
	Piledrive = act(0.9, {
		{ t = 0.12, ease = "out", pitch = 18, lean = -4, wz = -4, yaw = -8, wy = -12, wx = 18, ny = 12, nx = -8,
			arm = v(0.35, 0.9, 0.1), blade = v(0.1, 0.3, 0.95), edge = v(0, 0.95, -0.3),
			lsx = 150, lsz = 20, le = 40, rh = 20, rk = -70, lh = 34, lk = -72 },
		{ t = 0.22, ease = "into", pitch = -20, lean = 3, wz = 3, yaw = 5, wy = 7, wx = -16, ny = -7, nx = 6,
			arm = v(0.1, 0, -1), blade = v(0, -0.06, -1), edge = v(0, -1, 0.06),
			lsx = 60, lsz = 14, le = 30, rh = 42, rk = -64, lh = 12, lk = -50 },
		{ t = 0.3, ease = "out", pitch = -32, lean = 4, wz = 4, yaw = 8, wy = 11, wx = -26, ny = -11, nx = 14,
			arm = v(0.05, -0.65, -0.75), blade = v(-0.05, -0.75, -0.66), edge = v(0, -0.66, 0.75),
			lsx = 36, lsz = 12, le = 26, rh = 48, rk = -66, lh = -6, lk = -44 },
		{ t = 0.62, ease = "soft", pitch = -10, lean = 2, wz = 2, yaw = 4, wy = 5, wx = -10, ny = -5, nx = 6, left = 0.7, leg = 0.8,
			arm = v(0.25, -0.85, -0.45), blade = v(0.1, 0, -1), edge = v(0, -1, 0), le = 24, rh = 24, rk = -38, lh = -4, lk = -24 },
	}),

	-- Someone on the ground: a hard look, then the blade goes in and the motor runs.
	FeastRatchet = act(1.85, {
		{ t = 0.22, ease = "out", pitch = 8, lean = -3, yaw = -10, wy = -14, wx = 8, ny = 16, nx = -14,
			arm = v(0.4, 0.75, -0.1), blade = v(0.15, 0.55, 0.8), edge = v(0, 0.82, -0.56),
			lsx = 120, lsz = 20, le = 50, rh = -4, rk = -10, lh = 18, lk = -24 },
		{ t = 0.4, ease = "into", pitch = -26, lean = 2, yaw = 6, wy = 8, wx = -22, ny = -8, pz = -0.3, grip = -20,
			arm = v(0.2, -0.45, -0.85), blade = v(0, -0.75, -0.66), edge = v(0, -0.66, 0.75),
			lsx = 56, lsz = 18, le = 20, rh = 50, rk = -74, lh = -24, lk = -50 },
		{ t = 0.9, ease = "soft", pitch = -30, lean = 2, yaw = 7, wy = 9, wx = -25, ny = -9, pz = -0.4, grip = -20,
			arm = v(0.2, -0.5, -0.82), blade = v(0, -0.8, -0.6), edge = v(0, -0.6, 0.8),
			lsx = 52, lsz = 18, le = 18, rh = 56, rk = -82, lh = -28, lk = -52 },
		{ t = 1.36, ease = "soft", pitch = -33, lean = 2, yaw = 8, wy = 10, wx = -27, ny = -10, nx = 8, pz = -0.45, grip = -20,
			arm = v(0.2, -0.54, -0.8), blade = v(0, -0.84, -0.54), edge = v(0, -0.54, 0.84),
			lsx = 48, lsz = 18, le = 16, rh = 60, rk = -88, lh = -30, lk = -52 },
		{ t = 1.52, ease = "out", pitch = 4, lean = -5, wz = -4, yaw = -14, wy = -22, wx = 4, ny = 22,
			arm = v(0.85, -0.1, -0.3), blade = v(0.85, 0.5, -0.1), edge = v(0.2, -0.2, -0.95),
			lsx = -14, lsz = -24, le = 40, rh = 6, rk = -18, lh = 8, lk = -16 },
	}),

	-- Over the right shoulder, and down: the fangs slam out at the bottom of it.
	Unsling = act(1.55, {
		{ t = 0.24, ease = "soft", pitch = -4, lean = 4, wz = 5, yaw = -6, wy = -10, wx = -6, ny = 10, nx = -8, leg = 0.3, left = 0.5,
			arm = v(0.45, 0.82, 0.3), blade = v(-0.72, -0.69, 0.05), edge = v(0.69, -0.72, 0),
			lsx = 10, lsz = -6, le = 24 },
		{ t = 0.34, ease = "soft", pitch = -5, lean = 4, wz = 5, yaw = -7, wy = -11, wx = -7, ny = 11, nx = -8, leg = 0.3, left = 0.5,
			arm = v(0.45, 0.82, 0.3), blade = v(-0.72, -0.69, 0.05), edge = v(0.69, -0.72, 0),
			lsx = 12, lsz = -6, le = 26 },
		{ t = 0.56, ease = "into", pitch = 4, lean = -3, wz = -4, yaw = -8, wy = -14, wx = 8, ny = 16, leg = 0.5,
			arm = v(0.55, 0.75, -0.1), blade = v(0.2, 0.4, 0.9), edge = v(-0.1, 0.9, -0.4),
			lsx = 30, lsz = -12, le = 40, rh = -4, rk = -12, lh = 12, lk = -18 },
		{ t = 0.76, ease = "into", pitch = -12, lean = -4, wz = -4, yaw = -14, wy = -20, wx = -8, ny = 26, leg = 0.8,
			arm = v(0.5, -0.7, -0.4), blade = v(0.4, -0.35, -0.85), edge = v(0.1, -0.9, 0.4),
			lsx = 20, lsz = -24, le = 30, rh = 6, rk = -40, lh = 24, lk = -40 },
		{ t = 0.98, ease = "soft", pitch = -14, lean = -5, wz = -5, yaw = -16, wy = -22, wx = -9, ny = 28, leg = 0.8,
			arm = v(0.55, -0.7, -0.34), blade = v(0.5, -0.24, -0.83), edge = v(0.1, -0.95, 0.3),
			lsx = 18, lsz = -26, le = 28, rh = 6, rk = -44, lh = 26, lk = -44 },
		{ t = 1.16, ease = "out", pitch = 2, lean = -2, yaw = -6, wy = -10, wx = 4, ny = 12, leg = 0.4, left = 0.6,
			arm = v(0.5, -0.6, -0.5), blade = v(0.3, 0.6, -0.72), edge = v(0, -0.75, -0.65),
			lsx = 8, lsz = -10, le = 24, rh = 4, rk = -12, lh = 8, lk = -14 },
	}),
	-- and back where it came from
	Sling = act(0.95, {
		{ t = 0.16, ease = "out", wy = -10, wx = 2, ny = 12, yaw = -6, leg = 0.3, left = 0.4,
			arm = v(0.55, -0.55, -0.55), blade = v(0.35, 0.55, -0.75), edge = v(0, -0.8, -0.6), le = 20 },
		{ t = 0.4, ease = "soft", pitch = 3, wy = -12, wx = 6, ny = 14, yaw = -6, leg = 0.3, left = 0.4,
			arm = v(0.5, 0.8, 0), blade = v(0.15, 0.3, 0.95), edge = v(-0.3, 0.9, -0.3), le = 22 },
		{ t = 0.58, ease = "soft", pitch = -4, lean = 3, wz = 4, wy = -10, wx = -5, ny = 10, nx = -8, yaw = -5, leg = 0.3, left = 0.4,
			arm = v(0.45, 0.82, 0.3), blade = v(-0.72, -0.69, 0.05), edge = v(0.69, -0.72, 0), le = 22 },
		{ t = 0.68, ease = "soft", pitch = -3, lean = 2, wz = 3, wy = -8, wx = -4, ny = 8, nx = -6, yaw = -4, leg = 0.2, left = 0.3,
			arm = v(0.5, 0.78, 0.25), blade = v(-0.72, -0.69, 0.05), edge = v(0.69, -0.72, 0), le = 20 },
	}),

	-- F held: the flat across him, the legs his own. Lowered when F comes up.
	Bar = act(1e6, {
		{ t = 0.1, ease = "out", pitch = -4, yaw = -8, wy = -10, wx = -8, ny = 18, leg = 0.15,
			arm = v(0.42, -0.42, -0.8), blade = v(-0.68, 0.7, -0.2), edge = v(-0.3, 0, -0.95),
			lsx = 84, lsz = 24, le = 74 },
		{ t = 1e6 - 1, ease = "lin", pitch = -4, yaw = -8, wy = -10, wx = -8, ny = 18, leg = 0.15,
			arm = v(0.42, -0.42, -0.8), blade = v(-0.68, 0.7, -0.2), edge = v(-0.3, 0, -0.95),
			lsx = 84, lsz = 24, le = 74 },
	}),
	Lower = act(0.34, {
		{ t = 0.12, ease = "soft", wy = -6, ny = 8, leg = 0, left = 0.5,
			arm = v(0.45, -0.6, -0.6), blade = v(-0.1, 0.95, 0), edge = v(-0.1, 0, -1), lsx = 40, lsz = 10, le = 50 },
	}),
}
-- the air combo takes this much longer than it is written above; RatchetMoves has the same hit times
local WEIGHT = 1.15
for _, name in { "Jackup", "Piledrive" } do
	local a = ACTS[name]
	a.length *= WEIGHT
	for _, key in a.keys do
		key.t *= WEIGHT
	end
end
-- both hands for these too, until the last of it
for _, name in { "Overwind", "Jackup", "Piledrive", "Drive" } do
	for i, key in ACTS[name].keys do
		key.both = if i < #ACTS[name].keys then 1 else 0.3
	end
end
for name, a in ACTS do
	AristocratPoses.ACTS[name] = a
end

-- Standing still. He holds it low, out to the side, the point just off the road and the flat of it in full view, and it
-- is heavy: it sinks with every breath out. Then he sets his feet and heaves it upright beside him, the ring at the
-- height of his head, looks along it, and lets it fall back. The ring turns with it (Ratchet: the faster, the faster).
local function low(t: number, ease: string, more: { [string]: any }): { [string]: any }
	local key: { [string]: any } = { t = t, ease = ease, yaw = -12, lean = -2, pitch = -3, wy = -8, wx = -3, wz = -2, ny = 17, nx = 1, px = 0.06,
		arm = v(0.34, -0.93, -0.12), blade = v(0.86, -0.25, -0.44), edge = v(-0.22, -0.97, 0.1), grip = 0,
		lsx = 6, lsz = -16, le = 24, rh = 9, rk = -17, rs = 11, lh = -3, lk = -11, ls = -10 }
	for k, x in more do
		key[k] = x
	end
	return key
end
local function high(t: number, ease: string, more: { [string]: any }): { [string]: any }
	local key: { [string]: any } = { t = t, ease = ease, yaw = -6, lean = 1, pitch = 2, wy = -10, wx = 3, wz = 1, ny = 12, nx = 5, px = -0.05,
		arm = v(-0.02, -0.9, -0.43), blade = v(0.24, 0.96, -0.1), edge = v(0.97, -0.24, 0.02), grip = 4,
		lsx = -6, lsz = -20, le = 30, rh = 6, rk = -12, rs = 11, lh = -2, lk = -7, ls = -10 }
	for k, x in more do
		key[k] = x
	end
	return key
end
local IDLE = act(14, {
	low(0, "soft", {}),
	-- two breaths; the weight goes from one foot to the other
	low(1.5, "soft", { wx = 0.5, pitch = -2, nx = 3, blade = v(0.86, -0.19, -0.46), rk = -14, lk = -9, lsz = -18 }),
	low(3.2, "soft", { px = -0.03, lean = -0.5, wy = -6, ny = 10, blade = v(0.87, -0.26, -0.41), lk = -14, le = 28 }),
	low(4.8, "soft", { px = -0.05, lean = 0.5, wx = 0.5, wy = -5, ny = -12, nx = 2, blade = v(0.86, -0.2, -0.46), lk = -12, lsz = -19 }),
	low(6.4, "soft", { ny = 2, blade = v(0.86, -0.25, -0.44) }),
	-- down after it, and up it comes
	low(7, "soft", { pitch = -9, lean = -6, wz = -6, wx = -9, yaw = -17, wy = -14, ny = 24, rk = -30, lk = -24, rh = 15, blade = v(0.88, -0.28, -0.38), both = 0.2, le = 40, lsx = 26 }),
	high(7.75, "into", { pitch = 5, lean = 4, wx = 7, wz = 4, blade = v(0.1, 0.98, 0.05), arm = v(0, -0.86, -0.5), rk = -6, lk = -4, lsx = -16, lsz = -28 }),
	high(8.25, "out", {}),
	high(9.6, "soft", { wx = 0, nx = 8, ny = 20, blade = v(0.27, 0.95, -0.13), le = 24 }),
	high(11, "soft", { wx = 3, nx = 4, ny = 4, blade = v(0.25, 0.96, -0.08), px = 0.02 }),
	-- he lets go of the weight, and it drops
	high(11.5, "soft", { blade = v(0.36, 0.92, -0.14), lean = -1, wz = -2 }),
	low(12, "fall", { pitch = -8, lean = -5, wz = -5, wx = -8, rk = -28, lk = -22, blade = v(0.87, -0.3, -0.4), lsz = -30, le = 36 }),
	low(12.3, "out", { pitch = -6, lean = -4, wx = -6, rk = -24, lk = -18, blade = v(0.86, -0.22, -0.45), lsz = -26 }),
	low(14, "soft", {}),
})

local STYLE: AristocratPoses.Style = {
	idle = IDLE,
	-- walking: upright beside him, leaning back, the flat of it to whoever is behind
	guard = { arm = v(0.02, -0.9, -0.42), blade = v(0.34, 0.88, 0.34), edge = v(0.94, -0.34, 0), grip = 4 },
	-- running, it trails
	run = { arm = v(0.42, -0.86, 0.3), blade = v(0.34, -0.1, 0.94), edge = v(0, -1, -0.1), grip = 0 },
	reach = 7.6,
	lead = 0.055, lag = 0.06,
}

return {
	ACTS = ACTS,
	step = function(c: AristocratPoses.Context): { [string]: CFrame }
		return AristocratPoses.step(c, STYLE)
	end,
}
