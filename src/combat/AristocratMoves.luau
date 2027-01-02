--!strict
--[[
	Aristocrat: a biological sword grown round the right arm. A duelist.

	  Incision      a diagonal cut
	  Dissection    the cut back
	  Delicacy      a lunging thrust
	  FinalCourse   a full turn of the body behind the blade

	  E  Elegance      Piercing Elegance: one long thrust
	  R  Palate        a short parry, answered by Riposte
	  Z  Sleight       drops his own swing before it lands
	  X  Carve         the sword grows for one wide cut (carve)
	  V  GrandBanquet  every different hit lands a SecondCut

	The rules of the last four, and the plates they turn on, are in Courses. His M1s hit a little softer than the
	other duelists': the rest of his damage is in the plates. He keeps walking while he cuts. The bodies are
	in AristocratPoses, the effects in CombatController.AristocratFX.

	Pure data, shared by server and client. The blade is fixed to the arm, so there are no paths.
]]

local Courses = require(script.Parent:WaitForChild("Courses"))
local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move

local M = {}

M.CHAIN = { "Incision", "Dissection", "Delicacy", "FinalCourse" }

local function box(x: number, y: number, z: number)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(0, 0.5, -z / 2) }
end

M.Moves = {
	FeastAristocrat = MarrowLash.feast("FeastAristocrat", {}),
	Incision = {
		id = "Incision",
		hitAt = 0.19, cancelAt = 0.32, endAt = 0.46,
		damage = 6, stun = 0.5, knockback = 8, lift = 0,
		heavy = false,
		hitbox = box(12, 7, 9.5),
		hitstop = 0.05, shake = 0.18, step = 2.6, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Dissection = {
		id = "Dissection",
		hitAt = 0.19, cancelAt = 0.32, endAt = 0.46,
		damage = 6, stun = 0.5, knockback = 8, lift = 0,
		heavy = false,
		hitbox = box(12, 7, 9.5),
		hitstop = 0.05, shake = 0.18, step = 2.6, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Delicacy = {
		id = "Delicacy",
		hitAt = 0.2, cancelAt = 0.36, endAt = 0.5,
		damage = 8, stun = 0.65, knockback = 9, lift = 0,
		heavy = false,
		level = 2,
		hitbox = box(6, 8, 11),
		hitstop = 0.06, shake = 0.25, step = 4, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.14, hit = "pierce" },
	} :: Move,

	FinalCourse = {
		id = "FinalCourse",
		hitAt = 0.38, cancelAt = 0.62, endAt = 0.8,
		damage = 12, stun = 1.1, knockback = 36, lift = 32,
		heavy = true,
		level = 3,
		hitbox = box(10, 10, 11),
		hitstop = 0.12, shake = 0.6, step = 2.2, moveSpeed = 0.85,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.3, hit = "slam" },
	} :: Move,

	Elegance = {
		id = "Elegance",
		hitAt = 0.27, cancelAt = 0.48, endAt = 0.7,
		damage = 12, stun = 1, knockback = 10, lift = 0,
		heavy = false,
		level = 2,
		cooldown = 6,
		hitbox = box(4.5, 6, 13),
		hitstop = 0.09, shake = 0.4, step = 6, moveSpeed = 0.85,
		tendrils = {}, smears = {},
		sound = { swing = "skewer", swingAt = 0.21, hit = "pierce" },
	} :: Move,

	-- a parry: what touches the blade while it is up is thrown back, and Riposte follows (CombatService.Course)
	Palate = {
		id = "Palate",
		hitAt = Courses.PALATE_FROM, cancelAt = Courses.PALATE_TO + Courses.PALATE_OPEN, endAt = 1,
		damage = 0, stun = 0, knockback = 0, lift = 0,
		heavy = false,
		harmless = true,
		guard = { from = Courses.PALATE_FROM, to = Courses.PALATE_TO },
		cooldown = 7,
		hitbox = box(1, 1, 1),
		hitstop = 0, shake = 0, step = 0, moveSpeed = 0.45,
		tendrils = {}, smears = {},
		sound = { swing = "swing", swingAt = 0, hit = "hit" },
	} :: Move,

	-- over the top and down. Only Palate starts it
	Riposte = {
		id = "Riposte",
		hitAt = 0.18, cancelAt = 0.42, endAt = 0.6,
		damage = 10, stun = 0.9, knockback = 12, lift = 0,
		heavy = false,
		level = 2,
		hitbox = box(9, 9, 12),
		hitstop = 0.1, shake = 0.45, step = 5, moveSpeed = 0.85,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.1, hit = "hit" },
	} :: Move,

	Sleight = {
		id = "Sleight",
		hitAt = 0.05, cancelAt = 0.1, endAt = 0.3,
		damage = 0, stun = 0, knockback = 0, lift = 0,
		heavy = false,
		harmless = true,
		keepsCombo = true,
		cooldown = 5,
		hitbox = box(1, 1, 1),
		hitstop = 0, shake = 0, step = 0, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swing", swingAt = 0, hit = "hit" },
	} :: Move,

	-- as it is with no plates: see M.carve
	Carve = {
		id = "Carve",
		hitAt = 0.5, cancelAt = 0.8, endAt = 1,
		damage = Courses.CARVE_DAMAGE, stun = 1, knockback = 26, lift = 14,
		heavy = true,
		level = 3,
		breaks = true,
		course = true,
		cooldown = 9,
		fan = 62,
		far = 19,
		hitbox = box(18, 8, Courses.CARVE_REACH),
		hitstop = 0.11, shake = 0.55, step = 2, moveSpeed = 0.5,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.42, hit = "slam" },
	} :: Move,

	GrandBanquet = {
		id = "GrandBanquet",
		hitAt = 0.42, cancelAt = 0.58, endAt = 0.85,
		damage = 0, stun = 0, knockback = 0, lift = 0,
		heavy = false,
		level = 3,
		harmless = true,
		course = true,
		armour = 0.58,
		hitbox = box(1, 1, 1),
		hitstop = 0, shake = 0, step = 0, moveSpeed = 0.4,
		tendrils = {}, smears = {},
		sound = { swing = "skewer", swingAt = 0.36, hit = "hit" },
	} :: Move,

	-- nobody swings this one: it opens by itself where a cut went in (CombatService.Course)
	SecondCut = {
		id = "SecondCut",
		hitAt = 0.05, cancelAt = 0.05, endAt = 0.1,
		damage = 1, stun = 0.3, knockback = 0, lift = 0,
		heavy = false,
		still = true,
		hitbox = box(6, 6, 6),
		hitstop = 0.03, shake = 0.1, step = 0, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swing", swingAt = 0, hit = "hit" },
	} :: Move,

	-- the air combo (jump held)
	Aperitif = {
		id = "Aperitif",
		hitAt = 0.21, cancelAt = 0.4, endAt = 0.52,
		damage = 6, stun = 1.1, knockback = 0, lift = 0,
		pull = 6,
		launch = 8.5,
		heavy = false,
		level = 2,
		hitbox = box(10, 9, 9.5),
		hitstop = 0.07, shake = 0.4, step = 2.6, moveSpeed = 0.8,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.14, hit = "hit" },
	} :: Move,

	Digestif = {
		id = "Digestif",
		hitAt = 0.22, cancelAt = 0.48, endAt = 0.64,
		damage = 14, stun = 0.9, knockback = 12, lift = 0,
		slam = true,
		heavy = true,
		level = 3,
		hitbox = { size = Vector3.new(10, 14, 10.5), offset = CFrame.new(0, -1, -5.25) },
		hitstop = 0.1, shake = 0.6, step = 1.5, moveSpeed = 0.8,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.13, hit = "slam" },
	} :: Move,
} :: { [string]: Move }

local carves: { [number]: Move } = {}
--- Carve with this many plates in it.
function M.carve(plates: number): Move
	local n = math.clamp(plates, 0, Courses.MOST)
	local move = carves[n]
	if not move then
		move = table.clone(M.Moves.Carve)
		local long = Courses.carveReach(n)
		move.damage = Courses.carveDamage(n)
		move.hitbox = box(long * 1.7, 8, long)
		move.far = long + 8
		move.shake = 0.35 + 0.06 * n
		carves[n] = move
	end
	return move
end

return M
