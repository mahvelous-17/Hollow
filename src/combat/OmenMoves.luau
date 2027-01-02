--!strict
--[[
	Omen: one dying wing on the back. It fights, and drags the body after it.

	  Portent     the wing as a scythe, right to left
	  Murrain     back the other way, rising
	  Lychgate    every blade shut along the arch: a lance
	  LastRites   stands up over him and comes down

	  E  Visitation   it rears up on his right, opens, and is reaped down across everything in front

	Timings, stun and damage follow Executioner, so the two trade evenly. Visitation is wider
	than the chain, so it does less and comes back later. Hitboxes follow the reach of the wing: not balanced yet.
	The wing's poses are in CombatController.OmenStrikes, the bodies in OmenPoses, the ink in OmenFX.

	Pure data, shared by server and client.
]]

local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move

local M = {}

M.CHAIN = { "Portent", "Murrain", "Lychgate", "LastRites" }

local function box(x: number, y: number, z: number)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(0, 0.5, -z / 2) }
end

M.Moves = {
	FeastOmen = MarrowLash.feast("FeastOmen", {}),
	Portent = {
		id = "Portent",
		hitAt = 0.19, cancelAt = 0.32, endAt = 0.46,
		damage = 7, stun = 0.5, knockback = 8, lift = 0,
		heavy = false,
		hitbox = box(13, 7, 10.5),
		hitstop = 0.05, shake = 0.18, step = 2.6, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Murrain = {
		id = "Murrain",
		hitAt = 0.19, cancelAt = 0.32, endAt = 0.46,
		damage = 7, stun = 0.5, knockback = 8, lift = 0,
		heavy = false,
		hitbox = box(13, 7, 10.5),
		hitstop = 0.05, shake = 0.18, step = 2.6, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Lychgate = {
		id = "Lychgate",
		hitAt = 0.2, cancelAt = 0.36, endAt = 0.5,
		damage = 9, stun = 0.65, knockback = 9, lift = 0,
		heavy = false,
		level = 2,
		hitbox = box(6.5, 8, 13),
		hitstop = 0.06, shake = 0.25, step = 3.2, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.14, hit = "pierce" },
	} :: Move,

	LastRites = {
		id = "LastRites",
		hitAt = 0.38, cancelAt = 0.62, endAt = 0.8,
		damage = 14, stun = 1.1, knockback = 36, lift = 32,
		heavy = true,
		level = 3,
		hitbox = box(9, 10, 12.5),
		hitstop = 0.12, shake = 0.6, step = 2.2, moveSpeed = 0.85,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.3, hit = "slam" },
	} :: Move,

	Visitation = {
		id = "Visitation",
		hitAt = 0.27, cancelAt = 0.52, endAt = 0.75,
		damage = 10, stun = 0.9, knockback = 16, lift = 0,
		heavy = false,
		level = 2,
		cooldown = 8,
		hitbox = box(15, 8, 11.5), -- ahead of him, where the wing passes
		hitstop = 0.09, shake = 0.4, step = 0, moveSpeed = 0.7,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.2, hit = "slam" },
	} :: Move,

	-- the air combo (jump held)
	Exhume = {
		id = "Exhume",
		hitAt = 0.21, cancelAt = 0.4, endAt = 0.52,
		damage = 6, stun = 1.1, knockback = 0, lift = 0,
		pull = 6,
		launch = 8.5,
		heavy = false,
		level = 2,
		hitbox = box(10, 9, 10.5),
		hitstop = 0.07, shake = 0.4, step = 2.6, moveSpeed = 0.8,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.14, hit = "hit" },
	} :: Move,

	Interment = {
		id = "Interment",
		hitAt = 0.22, cancelAt = 0.48, endAt = 0.64,
		damage = 14, stun = 0.9, knockback = 12, lift = 0,
		slam = true,
		heavy = true,
		level = 3,
		hitbox = { size = Vector3.new(10, 14, 11.5), offset = CFrame.new(0, -1, -5.75) },
		hitstop = 0.1, shake = 0.6, step = 1.5, moveSpeed = 0.8,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.13, hit = "slam" },
	} :: Move,
} :: { [string]: Move }

return M
