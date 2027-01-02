--!strict
--[[
	Bellwether: the Chimera kagune. A huge horned gauntlet on each of the user's own arms, joined to
	the back by a thin stem, and one horned serpent for a tail (low).

	  Toll      a right hook
	  Peal      a left hook
	  Maw       both fists clap shut on the target and drag it a step closer
	  Knell     both fists go up and come down together

	  E  Stampede  the whole body charges behind both fists
	  R  Devour    the tail strikes 21 studs out and drags its catch back to the fists

	The tank: a string of M1s does about a third more damage than another kagune's, and each
	takes almost twice as long to land, so it is easy to parry, dodge or interrupt. The extra time is all in the wind-up;
	the swing itself stays fast. A full string does about the same damage per second as the others,
	and takes most of a full guard (vault: Design/Combat - Bellwether, Design/Combat balance).

	Pure data, shared by server and client. The gauntlets are fixed to the arms, so their attacks
	are body poses (Combat/Poses) and have no paths here. `low` is where the tail goes, in
	HumanoidRootPart space (+X right, +Y up, -Z forward), and leads its neck.
]]

local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move
type Path = { MarrowLash.Waypoint }

local M = {}

M.CHAIN = { "Toll", "Peal", "Maw", "Knell" }

-- When the tail's jaw opens and when it snaps shut, in seconds of the move.
M.BITES = {
	Devour = { open = 0.2, shut = 0.42 },
	FeastBellwether = { open = 0.74, shut = 1.06 },
} :: { [string]: { open: number, shut: number } }

local function box(x: number, y: number, z: number, oy: number, oz: number)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(0, oy, oz) }
end

local function path(keys: { { number } }): Path
	local out: Path = {}
	for i, k in keys do
		out[i] = { t = k[1], pos = Vector3.new(k[2], k[3], k[4]) }
	end
	return out
end

local function swing(id: string, left: boolean): Move
	return {
		id = id,
		hitAt = 0.36, cancelAt = 0.58, endAt = 0.78,
		damage = 12, stun = 0.8, knockback = 6, lift = 0,
		heavy = false,
		level = 2,
		hitbox = box(12, 8, 10, 0.5, -5),
		hitstop = 0.1, shake = 0.45, step = 3.4, moveSpeed = 0.35,
		tendrils = {},
		smears = {}, -- the renderer draws its own
		sound = { swing = "swingHeavy", swingAt = 0.26, hit = "hit" },
	} :: Move
end

M.Moves = {
	-- the fists are body poses; the serpent comes round from the right and down on it
	FeastBellwether = MarrowLash.feast("FeastBellwether", {}, path({ { 0, 4, -1, -3 }, { 0.5, 6.5, 0.5, 2 }, { 0.74, 5.6, 3.4, -3 }, { 0.92, 3, 5, -5 }, { 1.06, 0.3, -0.6, -6 }, { 1.2, 0.2, -1.1, -6 }, { 1.44, 0.2, -0.9, -6 } })),

	Toll = swing("Toll", false),
	Peal = swing("Peal", true),

	Maw = {
		id = "Maw",
		hitAt = 0.34, cancelAt = 0.58, endAt = 0.76,
		damage = 10, stun = 1.15, knockback = -14, lift = 0, -- toward the attacker
		heavy = false,
		level = 2,
		hitbox = box(9, 7, 10, 0, -5),
		hitstop = 0.08, shake = 0.35, step = 3, moveSpeed = 0.35,
		tendrils = {},
		smears = {}, -- the renderer draws its own
		sound = { swing = "swingHeavy", swingAt = 0.25, hit = "hit" },
	} :: Move,

	Knell = {
		id = "Knell",
		hitAt = 0.62, settleAt = 0.76, cancelAt = 1.02, endAt = 1.3,
		damage = 20, stun = 1, knockback = 36, lift = 28,
		heavy = true,
		level = 3,
		hitbox = box(11, 10, 11.5, 0, -5.75),
		hitstop = 0.16, shake = 0.85, step = 3.6, moveSpeed = 0.2,
		tendrils = {},
		smears = {}, -- the renderer draws its own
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
		hitbox = box(11, 9, 10, 0.5, -5),
		hitstop = 0.1, shake = 0.45, step = 3.4, moveSpeed = 0.35,
		tendrils = {},
		smears = {}, -- the renderer draws its own
		sound = { swing = "swingHeavy", swingAt = 0.27, hit = "hit" },
	} :: Move,

	Felling = {
		id = "Felling",
		hitAt = 0.36, cancelAt = 0.7, endAt = 0.9,
		damage = 17, stun = 1.15, knockback = 12, lift = 0,
		slam = true,
		heavy = true,
		level = 3,
		hitbox = box(11, 14, 10.5, -1, -4.75),
		hitstop = 0.15, shake = 0.8, step = 1.5, moveSpeed = 0.3,
		tendrils = {},
		smears = {}, -- the renderer draws its own
		sound = { swing = "swingHeavy", swingAt = 0.25, hit = "slam" },
	} :: Move,

	Stampede = {
		id = "Stampede",
		hitAt = 0.64, settleAt = 0.72, cancelAt = 0.92, endAt = 1.2,
		damage = 16, stun = 1, knockback = 42, lift = 20,
		heavy = true,
		level = 3,
		cooldown = 8,
		hitbox = box(10, 9, 11.5, 0, -5.75),
		hitstop = 0.16, shake = 0.8, step = 9,
		rush = { from = 0.28, to = 0.6, reach = 24 },
		moveSpeed = 0.25,
		tendrils = {},
		low = path({ { 0, 4, -1, -3 }, { 0.32, 3.6, 0.6, 4.5 }, { 0.58, 2, 1.6, 6 }, { 0.72, 3, 0.4, 5 } }), -- streams out behind
		smears = {}, -- the renderer draws its own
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
		tendrils = {},
		low = path({ { 0, 4, -1, -3 }, { 0.29, 3, 1.2, 5 }, { 0.36, 1.4, 0.8, -7 }, { 0.42, 0.2, 0.6, -17.5 }, { 0.48, 0.2, 0.6, -16 }, { 0.6, 0.8, 0.6, -6.5 } }),
		smears = {}, -- the renderer draws its own
		sound = { swing = "skewer", swingAt = 0.34, hit = "pierce" },
	} :: Move,
} :: { [string]: Move }

return M
