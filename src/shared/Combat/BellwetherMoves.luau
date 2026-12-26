--!strict
--[[
	Bellwether: the Chimera kagune. Two kinds of limb on one body: a pair of heavy bone arms
	with ram-horned battering heads (tendrils.R and .L), and one horned serpent (low).

	  Toll      the right ram swings across
	  Peal      the left ram swings back
	  Maw       the serpent bites low and drags the target a step closer
	  Knell     both rams go up and come down together

	  E  Stampede  the rams lock in front and the whole body charges behind them
	  R  Devour    the serpent strikes 21 studs out and drags its catch back to the rams

	The tank: a string of M1s does about a third more damage than another kagune's, and each
	takes almost twice as long to land, so it is easy to parry, dodge or interrupt. The extra time is all in the wind-up;
	the swing itself stays fast. A full string does about the same damage per second as the others,
	and breaks a full guard (vault: Design/Combat - Bellwether).

	Pure data, shared by server and client. Paths are in HumanoidRootPart space (+X right, +Y up,
	-Z forward) and lead the neck of a head; the head itself reaches about 3 studs further.
]]

local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move
type Path = { MarrowLash.Waypoint }

local M = {}

M.CHAIN = { "Toll", "Peal", "Maw", "Knell" }

-- When the serpent's jaw opens and when it snaps shut, in seconds of the move.
M.BITES = {
	Maw = { open = 0.16, shut = 0.34 },
	Devour = { open = 0.2, shut = 0.42 },
	Upheave = { open = 0.2, shut = 0.4 },
	Knell = { open = 0.36, shut = 0.66 },
	Stampede = { open = 0.24, shut = 0.66 },
} :: { [string]: { open: number, shut: number } }

local function box(x: number, y: number, z: number, oy: number, oz: number)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(0, oy, oz) }
end

local function path(keys: { { number } }, flip: boolean?): Path
	local out: Path = {}
	for i, k in keys do
		out[i] = { t = k[1], pos = Vector3.new(if flip then -k[2] else k[2], k[3], k[4]) }
	end
	return out
end

-- one ram across the front; the other draws back behind the shoulder, ready to follow
local SWING = {
	{ 0, 4, 3, -1.5 },
	{ 0.24, 8, 3.4, 3 },
	{ 0.3, 7.6, 2.2, -4.5 },
	{ 0.36, 0.8, 1.4, -8.6 },
	{ 0.43, -5, 1.6, -6 },
}
local COCK = {
	{ 0, 4, 3, -1.5 },
	{ 0.36, 6.8, 3.6, 2.4 },
	{ 0.43, 7, 3.6, 2.6 },
}
local TRAIL = { { 0, 4, -1, -3 }, { 0.36, 5.5, -1.2, -1 } } -- the serpent stays out of the way

local function swing(id: string, left: boolean): Move
	return {
		id = id,
		hitAt = 0.36, cancelAt = 0.58, endAt = 0.78,
		damage = 12, stun = 0.8, knockback = 6, lift = 0,
		heavy = false,
		level = 2,
		hitbox = box(13, 8, 12, 0.5, -6),
		hitstop = 0.1, shake = 0.45, step = 2.4, moveSpeed = 0.35,
		tendrils = {
			R = path(if left then COCK else SWING),
			L = path(if left then SWING else COCK, true),
		},
		low = path(TRAIL),
		smears = { { side = if left then "L" else "R", from = 0.2, to = 0.46 } },
		sound = { swing = "swingHeavy", swingAt = 0.26, hit = "hit" },
	} :: Move
end

M.Moves = {
	Toll = swing("Toll", false),
	Peal = swing("Peal", true),

	Maw = {
		id = "Maw",
		hitAt = 0.34, cancelAt = 0.58, endAt = 0.76,
		damage = 10, stun = 1.15, knockback = -14, lift = 0, -- toward the attacker
		heavy = false,
		level = 2,
		hitbox = box(8, 7, 13, 0, -6.5),
		hitstop = 0.08, shake = 0.35, step = 1.6, moveSpeed = 0.35,
		tendrils = { -- both rams go up and back, loading the slam
			R = path({ { 0, 5, 3, -2 }, { 0.34, 4.2, 6, 0.5 }, { 0.42, 4, 6.4, 1 } }),
			L = path({ { 0, 5, 3, -2 }, { 0.34, 4.2, 6, 0.5 }, { 0.42, 4, 6.4, 1 } }, true),
		},
		low = path({ { 0, 4, -1, -3 }, { 0.22, 4.6, 0.4, 1.6 }, { 0.28, 2.4, 0.2, -5 }, { 0.34, 0.2, 0.3, -10 }, { 0.4, 0, 0.5, -7.5 } }),
		smears = { { side = "Low", from = 0.18, to = 0.4 } },
		sound = { swing = "skewer", swingAt = 0.25, hit = "pierce" },
	} :: Move,

	Knell = {
		id = "Knell",
		hitAt = 0.62, settleAt = 0.76, cancelAt = 1.02, endAt = 1.3,
		damage = 20, stun = 1, knockback = 36, lift = 28,
		heavy = true,
		level = 3,
		hitbox = box(11, 10, 14, 0, -7),
		hitstop = 0.16, shake = 0.85, step = 2.4, moveSpeed = 0.2,
		tendrils = {
			R = path({ { 0, 4, 6, 0.5 }, { 0.4, 3, 9.6, 2.4 }, { 0.49, 2.7, 10, 0.4 }, { 0.56, 2.4, 6.5, -6.2 }, { 0.62, 2.1, -0.4, -7.6 }, { 0.76, 2.1, -0.7, -7.4 } }),
			L = path({ { 0, 4, 6, 0.5 }, { 0.4, 3, 9.6, 2.4 }, { 0.49, 2.7, 10, 0.4 }, { 0.56, 2.4, 6.5, -6.2 }, { 0.62, 2.1, -0.4, -7.6 }, { 0.76, 2.1, -0.7, -7.4 } }, true),
		},
		low = path({ { 0, 2, 0, -5 }, { 0.46, 5.5, 1.4, 1 }, { 0.62, 5, 0.6, -4 }, { 0.76, 4.8, 0.6, -4.4 } }),
		smears = { { side = "R", from = 0.42, to = 0.72 }, { side = "L", from = 0.42, to = 0.72 } },
		sound = { swing = "swingHeavy", swingAt = 0.52, hit = "slam" },
	} :: Move,

	-- the air combo (jump held)
	Upheave = {
		id = "Upheave",
		hitAt = 0.36, cancelAt = 0.58, endAt = 0.76,
		damage = 6, stun = 1.1, knockback = 0, lift = 0,
		pull = 6,
		launch = 8.5,
		heavy = false,
		level = 2,
		hitbox = box(11, 9, 12, 0.5, -6),
		hitstop = 0.1, shake = 0.45, step = 2.6, moveSpeed = 0.35,
		tendrils = {
			R = path({ { 0, 4, 5, 0 }, { 0.22, 5, -0.6, 2 }, { 0.29, 3.6, -1.6, -5 }, { 0.36, 2.2, 2, -7.6 }, { 0.42, 2.1, 7, -5.6 }, { 0.5, 2.6, 9, -2.5 } }),
			L = path({ { 0, 4, 5, 0 }, { 0.22, 5, -0.6, 2 }, { 0.29, 3.6, -1.6, -5 }, { 0.36, 2.2, 2, -7.6 }, { 0.42, 2.1, 7, -5.6 }, { 0.5, 2.6, 9, -2.5 } }, true),
		},
		low = path({ { 0, 2, 0, -5 }, { 0.24, 3, -1.4, 0 }, { 0.36, 0.4, -0.6, -8 }, { 0.44, 0.2, 4.5, -8 } }),
		smears = { { side = "R", from = 0.22, to = 0.48 }, { side = "L", from = 0.22, to = 0.48 } },
		sound = { swing = "swingHeavy", swingAt = 0.27, hit = "hit" },
	} :: Move,

	Felling = {
		id = "Felling",
		hitAt = 0.36, cancelAt = 0.7, endAt = 0.9,
		damage = 17, stun = 1.15, knockback = 12, lift = 0,
		slam = true,
		heavy = true,
		level = 3,
		hitbox = box(11, 14, 12, -1, -5.5),
		hitstop = 0.15, shake = 0.8, step = 1.5, moveSpeed = 0.3,
		tendrils = {
			R = path({ { 0, 2.6, 9, -2.5 }, { 0.21, 3, 10, 2 }, { 0.29, 2.6, 8, -5 }, { 0.36, 2.1, 0.4, -7.4 }, { 0.44, 2.1, -2, -6 } }),
			L = path({ { 0, 2.6, 9, -2.5 }, { 0.21, 3, 10, 2 }, { 0.29, 2.6, 8, -5 }, { 0.36, 2.1, 0.4, -7.4 }, { 0.44, 2.1, -2, -6 } }, true),
		},
		low = path({ { 0, 0.2, 4.5, -7 }, { 0.23, 3, 3, 0 }, { 0.36, 4, 0, -4 } }),
		smears = { { side = "R", from = 0.19, to = 0.47 }, { side = "L", from = 0.19, to = 0.47 } },
		sound = { swing = "swingHeavy", swingAt = 0.25, hit = "slam" },
	} :: Move,

	Stampede = {
		id = "Stampede",
		hitAt = 0.64, settleAt = 0.72, cancelAt = 0.92, endAt = 1.2,
		damage = 16, stun = 1, knockback = 42, lift = 20,
		heavy = true,
		level = 3,
		cooldown = 8,
		hitbox = box(10, 9, 14, 0, -7),
		hitstop = 0.16, shake = 0.8, step = 9,
		rush = { from = 0.28, to = 0.6, reach = 24 },
		moveSpeed = 0.25,
		tendrils = {
			R = path({ { 0, 4, 3, -1.5 }, { 0.27, 5.4, 2.6, 2.8 }, { 0.37, 2.8, 0.7, -4.6 }, { 0.57, 2.4, 0.5, -5 }, { 0.64, 2.1, 0.7, -8.6 }, { 0.72, 2.1, 0.7, -8.4 } }),
			L = path({ { 0, 4, 3, -1.5 }, { 0.27, 5.4, 2.6, 2.8 }, { 0.37, 2.8, 0.7, -4.6 }, { 0.57, 2.4, 0.5, -5 }, { 0.64, 2.1, 0.7, -8.6 }, { 0.72, 2.1, 0.7, -8.4 } }, true),
		},
		low = path({ { 0, 4, -1, -3 }, { 0.32, 3.6, 0.6, 4.5 }, { 0.58, 2, 1.6, 6 }, { 0.72, 3, 2.4, 1 } }), -- streams out behind
		smears = { { side = "R", from = 0.3, to = 0.72 }, { side = "L", from = 0.3, to = 0.72 } },
		sound = { swing = "swingHeavy", swingAt = 0.32, hit = "slam" },
	} :: Move,

	Devour = {
		id = "Devour",
		hitAt = 0.42, settleAt = 0.6, cancelAt = 0.7, endAt = 0.92,
		damage = 7, stun = 0.9, knockback = 0, lift = 4,
		pull = 6,
		heavy = false,
		level = 2,
		cooldown = 10,
		hitbox = box(5, 7, 21, 0.5, -10.5),
		hitstop = 0.08, shake = 0.35, step = 0, moveSpeed = 0.25,
		tendrils = { -- the rams spread, to close on whatever comes back
			R = path({ { 0, 4, 3, -1.5 }, { 0.42, 6, 3.4, -0.5 }, { 0.6, 6.2, 3.4, 0 } }),
			L = path({ { 0, 4, 3, -1.5 }, { 0.42, 6, 3.4, -0.5 }, { 0.6, 6.2, 3.4, 0 } }, true),
		},
		low = path({ { 0, 4, -1, -3 }, { 0.29, 3, 1.2, 5 }, { 0.36, 1.4, 0.8, -7 }, { 0.42, 0.2, 0.6, -17.5 }, { 0.48, 0.2, 0.6, -16 }, { 0.6, 0.8, 0.6, -6.5 } }),
		smears = { { side = "Low", from = 0.28, to = 0.5 } },
		sound = { swing = "skewer", swingAt = 0.34, hit = "pierce" },
	} :: Move,
} :: { [string]: Move }

return M
