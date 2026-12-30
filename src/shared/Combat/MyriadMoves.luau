--!strict
--[[
	Myriad's own moves: what the three-tailed centipede kagune does that the Marrow
	tendrils cannot. Pure data, shared by server (timings, hitboxes, damage) and
	client (tail paths, poses). Change tuning here only.

	  M1 chain
	    Shear      the two upper tails close from both sides like scissors
	    Undertow   the low tail hooks the legs and drags the target a step closer
	    Drumbeat   three stabs, one tail after another
	    Auger      all three tails twist into one drill and ram straight ahead
	  Air combo (jump held)
	    Breach     every tail comes up from below at once and lifts the target
	    Collapse   they fold over it and bring it down
	  E  Burrow    the tails dive into the ground and come up as a closing jaw
	               under the nearest target ahead. The cracks show where; step off.
	  R  Carapace  the tails wrap round the body. A hit in that window does a fifth
	               of its damage, no stun, and the shell bursts open on everyone near.

	Paths are tail tips in HumanoidRootPart space: +X right, +Y up, -Z forward; the
	ground is at about y = -3.
]]

local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move
type Path = { MarrowLash.Waypoint }

local M = {}

local function at(t: number, x: number, y: number, z: number): MarrowLash.Waypoint
	return { t = t, pos = Vector3.new(x, y, z) }
end

local function box(x: number, y: number, z: number, ox: number, oy: number, oz: number)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(ox, oy, oz) }
end

local NO_BOX = box(0.1, 0.1, 0.1, 0, 0, 0)

M.GUARD_DAMAGE = 0.2 -- share of the damage that gets through Carapace

-- one after another into the body, then wound into one drill that stays in it
local feast = MarrowLash.feast("FeastMyriad", {
	R = { at(0, 6, 3, 0), at(0.12, 5, 7, 2.5), at(0.19, 3, 5.4, -3), at(0.26, 0.8, -1.6, -7.2), at(0.32, 0.8, -2.3, -7.4), at(0.7, 0.7, -2.2, -7.2), at(0.95, 0, -2, -7), at(1.42, 0, -2.4, -7) },
	L = { at(0, -6, 3, 0), at(0.28, -5.6, 7, 2.5), at(0.37, -3, 5.4, -3), at(0.44, -0.8, -1.6, -7.2), at(0.5, -0.8, -2.3, -7.4), at(0.7, -0.7, -2.2, -7.2), at(0.95, 0, -2, -7), at(1.42, 0, -2.4, -7) },
}, { at(0, 3, -1.6, -4), at(0.36, 1.4, 5, 1), at(0.52, 0, 8.6, -1), at(0.58, 0, 5, -5), at(0.64, 0, -1.6, -7.4), at(0.95, 0, -2, -7), at(1.42, 0, -2.4, -7) })
feast.braid = { from = 0.7, to = 1, turns = 2 }
feast.smears = { { side = "R", from = 0.12, to = 0.3 }, { side = "L", from = 0.3, to = 0.48 }, { side = "Low", from = 0.5, to = 0.68 } }

M.Moves = {
	FeastMyriad = feast,
	Shear = {
		id = "Shear",
		hitAt = 0.2,
		cancelAt = 0.34,
		endAt = 0.48,
		damage = 7,
		stun = 0.55,
		knockback = 7,
		lift = 0,
		heavy = false,
		level = 1,
		hitbox = box(14, 7, 11, 0, 0.5, -5.5),
		hitstop = 0.05,
		shake = 0.2,
		step = 2.6,
		moveSpeed = 0.55,
		tendrils = {
			R = { at(0, 6, 3, 0), at(0.11, 9.5, 3.6, -0.5), at(0.16, 7, 2, -7.5), at(0.2, 0.8, 1.2, -10.5), at(0.26, -3.6, 1.2, -9.5) },
			L = { at(0, -6, 3, 0), at(0.11, -9.5, 4.4, -0.5), at(0.16, -7, 3.2, -7), at(0.2, -0.8, 2.8, -10), at(0.26, 3.6, 2.8, -9) },
		},
		-- the low tail braces out to the left, loading the hook that comes next
		low = { at(0, -3, -1.6, -4), at(0.2, -7.5, -1.6, -2.5), at(0.26, -8, -1.6, -2) },
		smears = { { side = "R", from = 0.04, to = 0.3 }, { side = "L", from = 0.04, to = 0.3 } },
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Undertow = {
		id = "Undertow",
		hitAt = 0.2,
		cancelAt = 0.34,
		endAt = 0.48,
		damage = 7,
		stun = 0.6,
		knockback = -16, -- toward the attacker
		lift = 0,
		heavy = false,
		level = 1,
		hitbox = box(14, 6, 12, 0, -0.5, -6),
		hitstop = 0.05,
		shake = 0.2,
		step = 1.4,
		moveSpeed = 0.5,
		tendrils = { -- the upper tails draw back and up, ready to stab
			R = { at(0, 5, 3, -5), at(0.2, 6.8, 5.6, 0.5), at(0.26, 7, 5.8, 1) },
			L = { at(0, -5, 3, -5), at(0.2, -6.8, 5.6, 0.5), at(0.26, -7, 5.8, 1) },
		},
		low = { at(0, -7.5, -1.6, -2.5), at(0.1, -9, -1.4, -2.5), at(0.15, -6, -2, -9), at(0.2, 0.6, -2, -11.5), at(0.26, 5, -1.8, -6.5) },
		smears = { { side = "Low", from = 0.04, to = 0.32 } },
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Drumbeat = {
		id = "Drumbeat",
		hitAt = 0.17,
		hits = { -- the two that follow the first
			{ at = 0.27, damage = 3, stun = 0.5, knockback = 1, lift = 0 },
			{ at = 0.37, damage = 4, stun = 0.6, knockback = 5, lift = 0 },
		},
		settleAt = 0.37,
		cancelAt = 0.5,
		endAt = 0.62,
		damage = 3,
		stun = 0.5,
		knockback = 1,
		lift = 0,
		heavy = false,
		level = 1,
		hitbox = box(7, 8, 13, 0, 0, -6.5),
		hitstop = 0.03,
		shake = 0.16,
		step = 2,
		moveSpeed = 0.45,
		tendrils = {
			R = { at(0, 6.5, 5, 0), at(0.09, 5, 4.6, 2.2), at(0.17, 0.5, 1.6, -12.5), at(0.21, 0.5, 1.6, -12), at(0.37, 5.8, 4.2, -4.5) },
			L = { at(0, -6.5, 5, 0), at(0.17, -5.4, 4.8, 2.4), at(0.27, -0.4, 0.8, -12.5), at(0.31, -0.4, 0.8, -12), at(0.42, -4.6, 3.4, -6) },
		},
		low = { at(0, 4, -1.6, -5), at(0.26, -5.5, -1.4, 0.5), at(0.37, 0, -0.4, -13), at(0.43, 0, -0.3, -13.2) },
		smears = { { side = "R", from = 0.1, to = 0.22 }, { side = "L", from = 0.19, to = 0.32 }, { side = "Low", from = 0.28, to = 0.45 } },
		sound = { swing = "swing", swingAt = 0.1, hit = "hit" },
	} :: Move,

	Auger = {
		id = "Auger",
		hitAt = 0.36,
		settleAt = 0.5,
		cancelAt = 0.7,
		endAt = 0.86,
		damage = 15,
		stun = 1.1,
		knockback = 38,
		lift = 26,
		heavy = true,
		level = 3,
		hitbox = box(9, 8, 16, 0, 0, -8),
		hitstop = 0.11,
		shake = 0.55,
		step = 3.2,
		moveSpeed = 0.3,
		-- the tails wind round one line while it cocks back over the right shoulder,
		-- and are one drill by the time it drives forward
		braid = { from = 0.06, to = 0.26, turns = 1 },
		tendrils = {
			R = { at(0, 5.8, 4.2, -4.5), at(0.12, 5, 6, 2.5), at(0.21, 3.6, 5.4, 4.6), at(0.29, 2.2, 3, -5.5), at(0.36, 0, 0.9, -12), at(0.44, 0, 0.8, -13) },
			L = { at(0, -4.6, 3.4, -6), at(0.12, 0.5, 6.4, 1.5), at(0.21, 3.6, 5.4, 4.6), at(0.29, 2.2, 3, -5.5), at(0.36, 0, 0.9, -12), at(0.44, 0, 0.8, -13) },
		},
		low = { at(0, 0, -0.4, -11), at(0.12, 6, 1.5, -2), at(0.21, 3.6, 5.4, 4.6), at(0.29, 2.2, 3, -5.5), at(0.36, 0, 0.9, -12), at(0.44, 0, 0.8, -13) },
		smears = {}, -- the drill itself is the picture
		sound = { swing = "swingHeavy", swingAt = 0.22, hit = "slam" },
	} :: Move,

	Breach = {
		id = "Breach",
		hitAt = 0.22,
		cancelAt = 0.4,
		endAt = 0.54,
		damage = 6,
		stun = 1.1,
		knockback = 0,
		lift = 0,
		pull = 6,
		launch = 8.5,
		heavy = false,
		level = 2,
		hitbox = box(11, 9, 12, 0, 0.5, -6),
		hitstop = 0.07,
		shake = 0.4,
		step = 2.4,
		moveSpeed = 0.4,
		tendrils = {
			R = { at(0, 5.8, 4.2, -4.5), at(0.1, 6.5, -0.4, 1), at(0.16, 4.2, -2, -7), at(0.22, 1.4, 2, -10.5), at(0.28, 1.2, 8.5, -8.5), at(0.35, 2.2, 10.8, -5) },
			L = { at(0, -4.6, 3.4, -6), at(0.1, -6.5, -0.4, 1), at(0.16, -4.2, -2, -7), at(0.22, -1.4, 2, -10.5), at(0.28, -1.2, 8.5, -8.5), at(0.35, -2.2, 10.8, -5) },
		},
		low = { at(0, 0, -0.4, -11), at(0.1, 0, -1.8, -2), at(0.22, 0, -1, -10), at(0.3, 0, 5.5, -10.5) },
		smears = { { side = "R", from = 0.08, to = 0.34 }, { side = "L", from = 0.08, to = 0.34 } },
		sound = { swing = "swingHeavy", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Collapse = {
		id = "Collapse",
		hitAt = 0.23,
		cancelAt = 0.5,
		endAt = 0.66,
		damage = 13,
		stun = 1.15, -- long enough for Burrow to follow
		knockback = 12,
		lift = 0,
		slam = true,
		heavy = true,
		level = 3,
		hitbox = box(11, 14, 12, 0, -1, -5.5),
		hitstop = 0.1,
		shake = 0.55,
		step = 1.5,
		moveSpeed = 0.3,
		tendrils = {
			R = { at(0, 2.2, 10.8, -5), at(0.1, 3.4, 11.5, 2), at(0.17, 2.4, 9.5, -6), at(0.23, 0.9, 0.4, -10), at(0.31, 0.9, -2.2, -8.5) },
			L = { at(0, -2.2, 10.8, -5), at(0.1, -3.4, 11.5, 2), at(0.17, -2.4, 9.5, -6), at(0.23, -0.9, 0.4, -10), at(0.31, -0.9, -2.2, -8.5) },
		},
		low = { at(0, 0, 5.5, -9), at(0.12, 0, 7, -2), at(0.23, 0, 0, -11.5), at(0.31, 0, -2, -10) },
		smears = { { side = "R", from = 0.08, to = 0.34 }, { side = "L", from = 0.08, to = 0.34 } },
		sound = { swing = "swingHeavy", swingAt = 0.13, hit = "slam" },
	} :: Move,

	Burrow = {
		id = "Burrow",
		hitAt = 0.68,
		settleAt = 0.68,
		cancelAt = 0.74,
		endAt = 1.05,
		damage = 14,
		stun = 1.1,
		knockback = 0,
		lift = 42,
		heavy = true,
		level = 2,
		cooldown = 8,
		hitbox = box(9, 11, 9, 0, 4.5, 0), -- around the spot on the ground
		-- the spot is fixed at lockAt, under the first target in `seek`, and shows as
		-- cracks until hitAt; nobody there: it comes up `reach` studs ahead
		burrow = { lockAt = 0.3, seek = box(10, 12, 32, 0, 0, -16), reach = 18 },
		hitstop = 0.1,
		shake = 0.5,
		step = 0,
		moveSpeed = 0.15,
		tendrils = {
			R = { at(0, 5, 4, -1), at(0.18, 4.6, 8.5, 1), at(0.24, 3.6, 5, -5), at(0.3, 2.6, -4.5, -6.5), at(0.68, 2.6, -6, -6.5) },
			L = { at(0, -5, 4, -1), at(0.18, -4.6, 8.5, 1), at(0.24, -3.6, 5, -5), at(0.3, -2.6, -4.5, -6.5), at(0.68, -2.6, -6, -6.5) },
		},
		low = { at(0, 3, -1, -4), at(0.2, 6.5, 1, 1), at(0.26, 5, 0, -4), at(0.32, 3.8, -5, -4.5), at(0.68, 3.8, -6, -4.5) },
		smears = { { side = "R", from = 0.12, to = 0.32 }, { side = "L", from = 0.12, to = 0.32 } },
		sound = { swing = "swingHeavy", swingAt = 0.2, hit = "slam" },
	} :: Move,

	Carapace = {
		id = "Carapace",
		hitAt = 0.12,
		settleAt = 1,
		cancelAt = 1.15,
		endAt = 1.4,
		damage = 0,
		stun = 0,
		knockback = 0,
		lift = 0,
		heavy = false,
		level = 1,
		cooldown = 10,
		harmless = true,
		guard = { from = 0.1, to = 1.05 },
		wrap = true, -- the tails coil round the body instead of following a path
		hitbox = NO_BOX,
		hitstop = 0,
		shake = 0,
		step = 0,
		moveSpeed = 0.3,
		tendrils = {},
		smears = {},
		sound = { swing = "emerge", swingAt = 0, hit = "hit" },
	} :: Move,

	-- the shell bursting open: only the server starts it, when Carapace is hit
	Bristle = {
		id = "Bristle",
		hitAt = 0.14,
		settleAt = 0.26,
		cancelAt = 0.42,
		endAt = 0.6,
		damage = 10,
		stun = 1.2,
		knockback = 30,
		lift = 14,
		heavy = true,
		level = 3,
		hitbox = box(21, 9, 21, 0, 0.5, 0),
		hitstop = 0.1,
		shake = 0.5,
		step = 0,
		moveSpeed = 0.2,
		tendrils = {
			R = { at(0, 4, 3, -2), at(0.14, 10.5, 3, -4), at(0.26, 10, 3, -4) },
			L = { at(0, -4, 3, -2), at(0.14, -10.5, 3.4, -4), at(0.26, -10, 3.4, -4) },
		},
		low = { at(0, 0, -1, -4), at(0.14, 1, -1, -11.5), at(0.26, 1, -1, -11) },
		smears = {},
		sound = { swing = "swingHeavy", swingAt = 0, hit = "slam" },
	} :: Move,
} :: { [string]: Move }

M.CHAIN = { "Shear", "Undertow", "Drumbeat", "Auger" }

return M
