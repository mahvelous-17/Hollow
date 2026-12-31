--!strict
--[[
	Executioner: what the body does while the tail strikes (client only, used by Poses).

	The tail grows from the hips, so the hips throw it: they turn first, the chest follows, the arms
	are flung out as a counterweight, and the head stays on the target. No two attacks share a shape:

	  Flense      wound up over the right hip, thrown open to the left
	  Reave       out of that crouch, unfolding tall to the right
	  Impale      the bow: chest to the ground, arms back, the tail goes over the head
	  Guillotine  up on one leg, arms high, then down on the knee with it
	  Puncture    side on, one hand laid on the line, and the body opens as it goes through

	Same joint values as Poses: { rx, ry, rz } degrees, { .., px, py, pz } studs. Waist +Y twists left,
	+X leans back; Root +Z tips to the left; Hip and Shoulder +X lift forward; Knee is negative.

	Keys are poses the body passes THROUGH, not stops. PoseFlow joins them: hips lead and hands trail, the
	head stays on the target by itself (`Neck` is only what is added to that), the feet stay on the ground,
	and on a `snap` key the body hangs back and then lands fast, runs a little past it and settles.
]]

local flow = require(script.Parent:WaitForChild("PoseFlow")).flow

local M = {}

M.Flense = flow(0.6, {
	{ t = 0.1, Root = { -4, -30, -7, 0, 0, 0.18 }, Waist = { 6, -36, -10 },
		RightShoulder = { -34, 0, 52 }, RightElbow = { 58, 0, 0 }, LeftShoulder = { 72, 0, 22 }, LeftElbow = { 84, 0, 0 },
		RightHip = { -10, 0, 6 }, RightKnee = { -48, 0, 0 }, LeftHip = { 40, 0, -4 }, LeftKnee = { -52, 0, 0 } },
	{ t = 0.19, snap = 0.4, Root = { -10, 18, 7, 0, 0, -0.3 }, Waist = { -16, 26, 10 },
		RightShoulder = { 66, 0, 44 }, RightElbow = { 26, 0, 0 }, LeftShoulder = { -26, 0, -46 }, LeftElbow = { 36, 0, 0 },
		RightHip = { 36, 0, 4 }, RightKnee = { -52, 0, 0 }, LeftHip = { -26, 0, -6 }, LeftKnee = { -20, 0, 0 } },
	{ t = 0.28, Root = { -12, 36, 10, 0, 0, -0.38 }, Waist = { -20, 42, 14 },
		RightShoulder = { 96, 0, -26 }, RightElbow = { 42, 0, 0 }, LeftShoulder = { -56, 0, -58 }, LeftElbow = { 12, 0, 0 },
		RightHip = { 46, 0, 2 }, RightKnee = { -62, 0, 0 }, LeftHip = { -34, 0, -8 }, LeftKnee = { -16, 0, 0 } },
	{ t = 0.38, Root = { -10, 31, 8, 0, 0, -0.32 }, Waist = { -16, 36, 11 },
		RightShoulder = { 82, 0, -18 }, RightElbow = { 52, 0, 0 }, LeftShoulder = { -46, 0, -48 }, LeftElbow = { 24, 0, 0 },
		RightHip = { 40, 0, 2 }, RightKnee = { -56, 0, 0 }, LeftHip = { -28, 0, -6 }, LeftKnee = { -18, 0, 0 } },
})

M.Reave = flow(0.62, {
	{ t = 0.08, Root = { -14, 40, 10, 0, 0, -0.2 }, Waist = { -26, 40, 12 },
		RightShoulder = { 88, 0, -38 }, RightElbow = { 74, 0, 0 }, LeftShoulder = { -48, 0, -30 }, LeftElbow = { 50, 0, 0 },
		RightHip = { 58, 0, 2 }, RightKnee = { -86, 0, 0 }, LeftHip = { 2, 0, -8 }, LeftKnee = { -62, 0, 0 } },
	{ t = 0.19, snap = 0.4, Root = { -2, -14, -6, 0, 0, -0.2 }, Waist = { 0, -20, -8 },
		RightShoulder = { 40, 0, 62 }, RightElbow = { 30, 0, 0 }, LeftShoulder = { 58, 0, -48 }, LeftElbow = { 26, 0, 0 },
		RightHip = { 0, 0, 6 }, RightKnee = { -26, 0, 0 }, LeftHip = { 28, 0, -4 }, LeftKnee = { -36, 0, 0 } },
	{ t = 0.28, Root = { 5, -38, -10, 0, 0, -0.12 }, Waist = { 14, -42, -13 },
		RightShoulder = { -28, 0, 92 }, RightElbow = { 14, 0, 0 }, LeftShoulder = { 96, 0, -26 }, LeftElbow = { 12, 0, 0 },
		RightHip = { -26, 0, 8 }, RightKnee = { -10, 0, 0 }, LeftHip = { 34, 0, -4 }, LeftKnee = { -34, 0, 0 } },
	{ t = 0.39, Root = { 4, -32, -8, 0, 0, -0.1 }, Waist = { 11, -36, -11 },
		RightShoulder = { -22, 0, 76 }, RightElbow = { 26, 0, 0 }, LeftShoulder = { 80, 0, -22 }, LeftElbow = { 30, 0, 0 },
		RightHip = { -22, 0, 6 }, RightKnee = { -12, 0, 0 }, LeftHip = { 30, 0, -4 }, LeftKnee = { -32, 0, 0 } },
})

M.Impale = flow(0.68, {
	{ t = 0.1, Root = { 6, -10, 0, 0, 0, 0.3 }, Waist = { 26, -14, 4 },
		RightShoulder = { 54, 0, 66 }, RightElbow = { 96, 0, 0 }, LeftShoulder = { 54, 0, -66 }, LeftElbow = { 96, 0, 0 },
		RightHip = { 4, 0, 4 }, RightKnee = { -50, 0, 0 }, LeftHip = { 40, 0, -4 }, LeftKnee = { -58, 0, 0 } },
	{ t = 0.2, snap = 0.4, Root = { -20, 6, 0, 0, 0, -0.45 }, Waist = { -44, 8, 0 },
		RightShoulder = { -62, 0, 44 }, RightElbow = { 16, 0, 0 }, LeftShoulder = { -62, 0, -44 }, LeftElbow = { 16, 0, 0 },
		RightHip = { 66, 0, 4 }, RightKnee = { -78, 0, 0 }, LeftHip = { -36, 0, -4 }, LeftKnee = { -14, 0, 0 } },
	{ t = 0.29, Root = { -24, 8, 0, 0, 0, -0.55 }, Waist = { -52, 10, 0 },
		RightShoulder = { -78, 0, 56 }, RightElbow = { 6, 0, 0 }, LeftShoulder = { -78, 0, -56 }, LeftElbow = { 6, 0, 0 },
		RightHip = { 70, 0, 4 }, RightKnee = { -82, 0, 0 }, LeftHip = { -42, 0, -4 }, LeftKnee = { -10, 0, 0 } },
	{ t = 0.42, Root = { -16, 5, 0, 0, 0, -0.4 }, Waist = { -34, 7, 0 },
		RightShoulder = { -50, 0, 40 }, RightElbow = { 22, 0, 0 }, LeftShoulder = { -50, 0, -40 }, LeftElbow = { 22, 0, 0 },
		RightHip = { 52, 0, 2 }, RightKnee = { -64, 0, 0 }, LeftHip = { -28, 0, -4 }, LeftKnee = { -14, 0, 0 } },
})

M.Guillotine = flow(1.02, {
	{ t = 0.1, Root = { -10, -12, 0, 0, 0, 0.1 }, Waist = { -24, -14, 0 },
		RightShoulder = { -36, 0, 34 }, RightElbow = { 34, 0, 0 }, LeftShoulder = { -30, 0, -30 }, LeftElbow = { 34, 0, 0 },
		RightHip = { 46, 0, 0 }, RightKnee = { -82, 0, 0 }, LeftHip = { 34, 0, 0 }, LeftKnee = { -72, 0, 0 } },
	{ t = 0.26, Root = { 10, -20, -4, 0, 0.12, 0.22 }, Waist = { 30, -18, -6 },
		RightShoulder = { 168, 0, 34 }, RightElbow = { 26, 0, 0 }, LeftShoulder = { 128, 0, -52 }, LeftElbow = { 44, 0, 0 },
		RightHip = { -8, 0, 2 }, RightKnee = { -4, 0, 0 }, LeftHip = { 88, 0, -4 }, LeftKnee = { -104, 0, 0 } },
	{ t = 0.31, Root = { 12, -18, -4, 0, 0.16, 0.2 }, Waist = { 34, -16, -6 },
		RightShoulder = { 178, 0, 26 }, RightElbow = { 34, 0, 0 }, LeftShoulder = { 134, 0, -48 }, LeftElbow = { 40, 0, 0 },
		RightHip = { -10, 0, 2 }, RightKnee = { -2, 0, 0 }, LeftHip = { 92, 0, -4 }, LeftKnee = { -100, 0, 0 } },
	{ t = 0.38, snap = 0.35, Root = { -12, 14, 4, 0, 0, -0.5 }, Waist = { -32, 16, 6 },
		RightShoulder = { 78, 0, 16 }, RightElbow = { 14, 0, 0 }, LeftShoulder = { -40, 0, -54 }, LeftElbow = { 18, 0, 0 },
		RightHip = { -2, 0, 4 }, RightKnee = { -76, 0, 0 }, LeftHip = { 84, 0, -4 }, LeftKnee = { -88, 0, 0 } },
	{ t = 0.46, Root = { -14, 18, 5, 0, 0, -0.55 }, Waist = { -38, 20, 8 },
		RightShoulder = { 54, 0, 24 }, RightElbow = { 24, 0, 0 }, LeftShoulder = { -66, 0, -62 }, LeftElbow = { 8, 0, 0 },
		RightHip = { -6, 0, 4 }, RightKnee = { -82, 0, 0 }, LeftHip = { 88, 0, -4 }, LeftKnee = { -92, 0, 0 } },
	{ t = 0.64, Root = { -11, 16, 4, 0, 0, -0.48 }, Waist = { -31, 17, 6 },
		RightShoulder = { 46, 0, 22 }, RightElbow = { 32, 0, 0 }, LeftShoulder = { -52, 0, -46 }, LeftElbow = { 26, 0, 0 },
		RightHip = { -4, 0, 4 }, RightKnee = { -76, 0, 0 }, LeftHip = { 80, 0, -4 }, LeftKnee = { -86, 0, 0 } },
	-- he takes his time getting up, head last
	{ t = 0.84, Root = { -4, 5, 1, 0, 0, -0.14 }, Waist = { -14, 5, 2 }, Neck = { 8, 0, 6 },
		RightShoulder = { 4, 0, 14 }, RightElbow = { 22, 0, 0 }, LeftShoulder = { -14, 0, -18 }, LeftElbow = { 26, 0, 0 },
		RightHip = { -6, 0, 2 }, RightKnee = { -20, 0, 0 }, LeftHip = { 26, 0, -2 }, LeftKnee = { -32, 0, 0 } },
})

M.Puncture = flow(0.95, {
	{ t = 0.13, Root = { -4, -46, -6, 0, 0, 0.34 }, Waist = { -6, -26, -8 },
		RightShoulder = { -42, 0, 46 }, RightElbow = { 88, 0, 0 }, LeftShoulder = { 92, 0, -58 }, LeftElbow = { 6, 0, 0 },
		RightHip = { 14, 0, 10 }, RightKnee = { -78, 0, 0 }, LeftHip = { 48, 0, -8 }, LeftKnee = { -54, 0, 0 } },
	{ t = 0.2, Root = { -5, -52, -8, 0, 0, 0.42 }, Waist = { -8, -30, -10 },
		RightShoulder = { -50, 0, 50 }, RightElbow = { 98, 0, 0 }, LeftShoulder = { 94, 0, -66 }, LeftElbow = { 2, 0, 0 },
		RightHip = { 16, 0, 10 }, RightKnee = { -86, 0, 0 }, LeftHip = { 52, 0, -8 }, LeftKnee = { -60, 0, 0 } },
	{ t = 0.27, snap = 0.45, Root = { -14, 24, 6, 0, 0, -0.5 }, Waist = { -26, 26, 8 },
		RightShoulder = { 88, 0, 12 }, RightElbow = { 4, 0, 0 }, LeftShoulder = { -48, 0, -62 }, LeftElbow = { 12, 0, 0 },
		RightHip = { 62, 0, 4 }, RightKnee = { -72, 0, 0 }, LeftHip = { -40, 0, -8 }, LeftKnee = { -10, 0, 0 } },
	{ t = 0.36, Root = { -16, 32, 8, 0, 0, -0.62 }, Waist = { -30, 34, 10 },
		RightShoulder = { 98, 0, -4 }, RightElbow = { 0, 0, 0 }, LeftShoulder = { -66, 0, -74 }, LeftElbow = { 4, 0, 0 },
		RightHip = { 68, 0, 4 }, RightKnee = { -78, 0, 0 }, LeftHip = { -46, 0, -8 }, LeftKnee = { -6, 0, 0 } },
	{ t = 0.52, Root = { -12, 25, 6, 0, 0, -0.5 }, Waist = { -22, 27, 8 },
		RightShoulder = { 84, 0, 4 }, RightElbow = { 18, 0, 0 }, LeftShoulder = { -48, 0, -54 }, LeftElbow = { 18, 0, 0 },
		RightHip = { 56, 0, 4 }, RightKnee = { -66, 0, 0 }, LeftHip = { -36, 0, -6 }, LeftKnee = { -10, 0, 0 } },
	-- the tail comes home and he straightens past upright, chin up
	{ t = 0.74, Root = { 2, 4, 0, 0, 0, -0.08 }, Waist = { 7, 4, 0 }, Neck = { 8, 0, 6 },
		RightShoulder = { 14, 0, 16 }, RightElbow = { 34, 0, 0 }, LeftShoulder = { -14, 0, -20 }, LeftElbow = { 14, 0, 0 },
		RightHip = { 16, 0, 2 }, RightKnee = { -22, 0, 0 }, LeftHip = { -10, 0, -2 }, LeftKnee = { -6, 0, 0 } },
})

M.Hookrise = flow(0.8, {
	{ t = 0.1, Lift = { 1 }, Root = { -14, -26, -6, 0, -0.3, 0.1 }, Waist = { -30, -24, -8 },
		RightShoulder = { -48, 0, 30 }, RightElbow = { 40, 0, 0 }, LeftShoulder = { 62, 0, 6 }, LeftElbow = { 88, 0, 0 },
		RightHip = { 50, 0, 4 }, RightKnee = { -90, 0, 0 }, LeftHip = { 58, 0, -4 }, LeftKnee = { -84, 0, 0 } },
	{ t = 0.21, snap = 0.4, Lift = { 1 }, Root = { 10, 12, 5, 0, 0.15, -0.15 }, Waist = { 18, 16, 8 },
		RightShoulder = { 142, 0, 14 }, RightElbow = { 18, 0, 0 }, LeftShoulder = { -34, 0, -40 }, LeftElbow = { 26, 0, 0 },
		RightHip = { 74, 0, 2 }, RightKnee = { -92, 0, 0 }, LeftHip = { -22, 0, -4 }, LeftKnee = { -10, 0, 0 } },
	{ t = 0.3, Lift = { 1 }, Root = { 16, 22, 8, 0, 0.25, -0.1 }, Waist = { 30, 24, 10 },
		RightShoulder = { 172, 0, 10 }, RightElbow = { 6, 0, 0 }, LeftShoulder = { -52, 0, -62 }, LeftElbow = { 10, 0, 0 },
		RightHip = { 82, 0, 2 }, RightKnee = { -104, 0, 0 }, LeftHip = { -32, 0, -4 }, LeftKnee = { -16, 0, 0 } },
	{ t = 0.5, Lift = { 1 }, Root = { 8, 10, 3, 0, 0.1, 0 }, Waist = { 14, 10, 4 },
		RightShoulder = { 104, 0, 34 }, RightElbow = { 30, 0, 0 }, LeftShoulder = { -14, 0, -52 }, LeftElbow = { 24, 0, 0 },
		RightHip = { 46, 0, 2 }, RightKnee = { -74, 0, 0 }, LeftHip = { -12, 0, -4 }, LeftKnee = { -38, 0, 0 } },
})

M.Headfall = flow(0.78, {
	{ t = 0.11, Lift = { 1 }, Root = { 22, -8, 0, 0, 0.2, 0.2 }, Waist = { 36, -8, 0 },
		RightShoulder = { 176, 0, 38 }, RightElbow = { 40, 0, 0 }, LeftShoulder = { 168, 0, -44 }, LeftElbow = { 52, 0, 0 },
		RightHip = { -26, 0, 6 }, RightKnee = { -84, 0, 0 }, LeftHip = { -10, 0, -6 }, LeftKnee = { -98, 0, 0 } },
	{ t = 0.22, snap = 0.4, Lift = { 1 }, Root = { -26, 6, 0, 0, 0, -0.3 }, Waist = { -44, 8, 0 },
		RightShoulder = { 34, 0, 22 }, RightElbow = { 6, 0, 0 }, LeftShoulder = { 10, 0, -40 }, LeftElbow = { 10, 0, 0 },
		RightHip = { 84, 0, 4 }, RightKnee = { -58, 0, 0 }, LeftHip = { 50, 0, -4 }, LeftKnee = { -96, 0, 0 } },
	{ t = 0.31, Lift = { 1 }, Root = { -32, 10, 0, 0, 0, -0.35 }, Waist = { -52, 10, 0 },
		RightShoulder = { -18, 0, 40 }, RightElbow = { 4, 0, 0 }, LeftShoulder = { -40, 0, -60 }, LeftElbow = { 6, 0, 0 },
		RightHip = { 90, 0, 4 }, RightKnee = { -70, 0, 0 }, LeftHip = { 44, 0, -4 }, LeftKnee = { -92, 0, 0 } },
	{ t = 0.5, Lift = { 1 }, Root = { -16, 5, 0, 0, 0, -0.18 }, Waist = { -28, 6, 0 },
		RightShoulder = { -6, 0, 38 }, RightElbow = { 20, 0, 0 }, LeftShoulder = { -18, 0, -46 }, LeftElbow = { 20, 0, 0 },
		RightHip = { 50, 0, 2 }, RightKnee = { -56, 0, 0 }, LeftHip = { 22, 0, -2 }, LeftKnee = { -58, 0, 0 } },
})

return M
