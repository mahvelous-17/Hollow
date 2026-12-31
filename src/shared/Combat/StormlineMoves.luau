--!strict
--[[
	Stormline: a kagune worn on the arms and legs. Blades grow from both forearms, both elbows
	and both calves, so the body itself does the hitting: no arms on the back, no reach to hide
	behind, and the fastest attacks of all.

	  Jolt          a straight right that drives the forearm blade in
	  Rake          the left elbow comes round behind it
	  Cyclone       a spinning kick with the calf blade
	  Thunderclap   a somersault that brings the heel down and throws the target

	  E  Surge      a low dash, up to 22 studs, that ends with both forearms crossing
	  R  Tempest    up on the hands, legs out, spinning: four quick hits all round

	The fast form: the first hit lands sooner and the whole string is shorter than any other, for
	less damage per hit and about two thirds of the reach (vault: Design/Combat - Stormline).

	Pure data, shared by server and client. The blades are fixed to the limbs, so there are no
	paths here: BLADES says which of them a move shoots out to full length, and when.
]]

local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move
-- RF/LF: forearm. RE/LE: elbow. RL/LL: calf
export type Cut = { blade: string, from: number, to: number, reach: number }

local M = {}

M.CHAIN = { "Jolt", "Rake", "Cyclone", "Thunderclap" }

local function cuts(from: number, to: number, reach: number, blades: { string }): { Cut }
	local out: { Cut } = {}
	for i, blade in blades do
		out[i] = { blade = blade, from = from, to = to, reach = reach }
	end
	return out
end

local feast = cuts(0.14, 1.5, 1.4, { "RF" })
table.insert(feast, { blade = "LF", from = 0.42, to = 1.5, reach = 1.4 })

M.BLADES = {
	FeastStormline = feast,
	Jolt = cuts(0.05, 0.24, 1.25, { "RF" }),
	Rake = cuts(0.04, 0.24, 1.3, { "LE" }),
	Cyclone = cuts(0.07, 0.36, 1.3, { "RL" }),
	Thunderclap = cuts(0.1, 0.42, 1.4, { "RL", "LL" }),
	Surge = cuts(0.22, 0.44, 1.35, { "RF", "LF" }),
	Tempest = cuts(0.1, 0.7, 1.35, { "RL", "LL" }),
	Skyhook = cuts(0.06, 0.32, 1.35, { "RL" }),
	Groundstrike = cuts(0.08, 0.32, 1.35, { "RF", "LF" }),
} :: { [string]: { Cut } }

-- For the electric stun, which comes later: how much charge one hit of a move should leave on
-- its target. Nothing reads this yet.
M.CHARGE = {
	Jolt = 1, Rake = 1, Cyclone = 1, Thunderclap = 2,
	Surge = 2, Tempest = 1, Skyhook = 1, Groundstrike = 2,
} :: { [string]: number }

local function box(x: number, y: number, z: number, oy: number, oz: number)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(0, oy, oz) }
end

M.Moves = {
	FeastStormline = MarrowLash.feast("FeastStormline", {}),
	Jolt = {
		id = "Jolt",
		hitAt = 0.15, cancelAt = 0.25, endAt = 0.4,
		damage = 5, stun = 0.45, knockback = 5, lift = 0,
		heavy = false,
		level = 1,
		hitbox = box(7, 7, 8.5, 0.5, -4.25),
		hitstop = 0.035, shake = 0.14, step = 3.2, moveSpeed = 0.7,
		tendrils = {},
		smears = {}, -- the renderer draws its own trails and bolts
		sound = { swing = "swing", swingAt = 0.1, hit = "hit" },
	} :: Move,

	Rake = {
		id = "Rake",
		hitAt = 0.15, cancelAt = 0.25, endAt = 0.4,
		damage = 6, stun = 0.5, knockback = 5, lift = 0,
		heavy = false,
		level = 1,
		hitbox = box(9, 7, 8, 0.5, -4),
		hitstop = 0.04, shake = 0.16, step = 3.2, moveSpeed = 0.7,
		tendrils = {},
		smears = {}, -- the renderer draws its own trails and bolts
		sound = { swing = "swing", swingAt = 0.1, hit = "hit" },
	} :: Move,

	Cyclone = {
		id = "Cyclone",
		hitAt = 0.19, cancelAt = 0.32, endAt = 0.48,
		damage = 7, stun = 0.6, knockback = 6, lift = 0,
		heavy = false,
		level = 2,
		hitbox = box(11, 8, 9, 0.5, -4.5),
		hitstop = 0.05, shake = 0.24, step = 3, moveSpeed = 0.6,
		tendrils = {},
		smears = {}, -- the renderer draws its own trails and bolts
		sound = { swing = "swing", swingAt = 0.12, hit = "hit" },
	} :: Move,

	Thunderclap = {
		id = "Thunderclap",
		hitAt = 0.3, cancelAt = 0.5, endAt = 0.66,
		damage = 13, stun = 1, knockback = 34, lift = 28,
		heavy = true,
		level = 3,
		hitbox = box(8, 10, 10, 0, -5),
		hitstop = 0.1, shake = 0.55, step = 3.2, moveSpeed = 0.4,
		tendrils = {},
		smears = {}, -- the renderer draws its own trails and bolts
		sound = { swing = "swingHeavy", swingAt = 0.2, hit = "slam" },
	} :: Move,

	-- the air combo (jump held)
	Skyhook = {
		id = "Skyhook",
		hitAt = 0.18, cancelAt = 0.36, endAt = 0.5,
		damage = 5, stun = 1.05, knockback = 0, lift = 0,
		pull = 5,
		launch = 8.5,
		heavy = false,
		level = 2,
		hitbox = box(9, 9, 9, 0.5, -4.5),
		hitstop = 0.06, shake = 0.35, step = 3, moveSpeed = 0.4,
		tendrils = {},
		smears = {}, -- the renderer draws its own trails and bolts
		sound = { swing = "swingHeavy", swingAt = 0.1, hit = "hit" },
	} :: Move,

	Groundstrike = {
		id = "Groundstrike",
		hitAt = 0.22, cancelAt = 0.46, endAt = 0.62,
		damage = 12, stun = 0.9, knockback = 10, lift = 0,
		slam = true,
		heavy = true,
		level = 3,
		hitbox = box(9, 14, 10, -1, -4.5),
		hitstop = 0.09, shake = 0.55, step = 1.5, moveSpeed = 0.3,
		tendrils = {},
		smears = {}, -- the renderer draws its own trails and bolts
		sound = { swing = "swingHeavy", swingAt = 0.13, hit = "slam" },
	} :: Move,

	Surge = {
		id = "Surge",
		hitAt = 0.34, cancelAt = 0.52, endAt = 0.7,
		damage = 11, stun = 0.9, knockback = 6, lift = 0,
		heavy = false,
		level = 2,
		cooldown = 6,
		hitbox = box(8, 8, 10, 0, -5),
		hitstop = 0.08, shake = 0.4, step = 9,
		rush = { from = 0.07, to = 0.31, reach = 22 },
		moveSpeed = 0.3,
		tendrils = {},
		smears = {}, -- the renderer draws its own trails and bolts
		sound = { swing = "skewer", swingAt = 0.26, hit = "pierce" },
	} :: Move,

	Tempest = {
		id = "Tempest",
		hitAt = 0.2,
		hits = {
			{ at = 0.33, damage = 3, stun = 0.5, knockback = 0, lift = 0 },
			{ at = 0.46, damage = 3, stun = 0.5, knockback = 0, lift = 0 },
			{ at = 0.6, damage = 5, stun = 0.8, knockback = 14, lift = 6 },
		},
		cancelAt = 0.74, endAt = 0.96,
		damage = 3, stun = 0.5, knockback = 0, lift = 0,
		heavy = false,
		level = 1,
		cooldown = 9,
		hitbox = box(15, 8, 15, 0, 0), -- all round
		hitstop = 0.03, shake = 0.16, step = 0, moveSpeed = 0.55,
		tendrils = {},
		smears = {}, -- the renderer draws its own trails and bolts
		sound = { swing = "swing", swingAt = 0.12, hit = "hit" },
	} :: Move,
} :: { [string]: Move }

return M
