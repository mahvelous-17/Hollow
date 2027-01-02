--!strict
--[[
	Executioner: one armoured scorpion tail. Precision instead of reach all round.

	  Flense      the stinger sweeps right to left
	  Reave       and back again
	  Impale      a short straight stab: narrow, but longer than the sweeps
	  Guillotine  over the head and down

	  E  Puncture  the tail coils low, then runs one line through whoever is on it
	  R  Molt, Z  Reopen, X  Gallows, V  Death Sentence: what they do is in Combat/Wounds. Here is only how
	  they are timed. Shell and Verdict are the blows of a broken shell and of a sentence that ends

	Timings, stun and damage follow Marrow Lash, so the two trade evenly. moveSpeed does not:
	the Executioner keeps walking through its own attacks. Pure data, shared by
	server and client. tendrils.R is the path of the stinger's point (HumanoidRootPart space). Its first
key is only for a tail at rest: a strike starts from wherever the point is. The path ends where the
blow runs out, and ExecutionerTail brings the tail home from there (settleAt).
]]

local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move
type Path = { MarrowLash.Waypoint }

local M = {}

M.CHAIN = { "Flense", "Reave", "Impale", "Guillotine" }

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

local SWEEP = {
	{ 0, -1, 4.4, -1 },
	{ 0.075, 7.4, 5.4, 2.6 },
	{ 0.115, 8.6, 4.2, 1 }, -- hangs there, then lets go
	{ 0.155, 7, 2.7, -6.5 },
	{ 0.19, 0.5, 2, -11 },
	{ 0.23, -6.8, 2.4, -7 },
	{ 0.3, -9.4, 3.6, -0.5 },
}

M.Moves = {
	-- in, all the way out, deeper in, and it pumps
	FeastExecutioner = MarrowLash.feast("FeastExecutioner", { R = path({
		{ 0, -1, 4.4, -1 },
		{ 0.15, 1.6, 9.5, 2.5 }, { 0.22, 1, 6.5, -4 }, { 0.28, 0, 0, -7 }, { 0.34, 0, -0.5, -7 },
		{ 0.52, 0.6, 11.5, 1.5 }, { 0.62, 0.5, 11, -2.5 }, { 0.72, 0, -0.7, -7.2 }, { 0.8, 0, -1.3, -7.2 },
		{ 0.88, 0, -0.2, -7.1 }, { 0.94, 0, -1.3, -7.2 }, { 1.05, 0, -0.2, -7.1 }, { 1.12, 0, -1.3, -7.2 },
		{ 1.23, 0, -0.2, -7.1 }, { 1.3, 0, -1.3, -7.2 }, { 1.42, 0, -1.1, -7.2 },
		{ 1.56, 0.4, 9, -2 }, { 1.85, -1, 4.4, -1 },
	}) }),

	Flense = {
		id = "Flense",
		hitAt = 0.19, settleAt = 0.27, cancelAt = 0.32, endAt = 0.46,
		damage = 7, stun = 0.5, knockback = 8, lift = 0,
		heavy = false,
		hitbox = box(13, 7, 11, 0.5, -5.5),
		hitstop = 0.05, shake = 0.18, step = 2.6, moveSpeed = 1,
		tendrils = { R = path(SWEEP) },
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Reave = {
		id = "Reave",
		hitAt = 0.19, settleAt = 0.27, cancelAt = 0.32, endAt = 0.46,
		damage = 7, stun = 0.5, knockback = 8, lift = 0,
		heavy = false,
		hitbox = box(13, 7, 11, 0.5, -5.5),
		hitstop = 0.05, shake = 0.18, step = 2.6, moveSpeed = 1,
		tendrils = { R = path(SWEEP, true) },
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Impale = {
		id = "Impale",
		hitAt = 0.2, settleAt = 0.2, cancelAt = 0.36, endAt = 0.5,
		damage = 9, stun = 0.65, knockback = 9, lift = 0,
		heavy = false,
		level = 2,
		hitbox = box(6.5, 8, 14, 0.5, -7),
		hitstop = 0.06, shake = 0.25, step = 2.8, moveSpeed = 1,
		tendrils = { R = path({
			{ 0, -1, 4.4, -1 },
			{ 0.08, 3, 7, 4.2 },
			{ 0.125, 1.4, 6.6, 3.4 },
			{ 0.165, 0.8, 3.6, -5.5 },
			{ 0.2, 0.2, 1.4, -13 },
			{ 0.26, 0.2, 1.3, -13.6 },
		}) },
		sound = { swing = "swingHeavy", swingAt = 0.14, hit = "pierce" },
	} :: Move,

	Guillotine = {
		id = "Guillotine",
		hitAt = 0.38, settleAt = 0.38, cancelAt = 0.62, endAt = 0.8,
		damage = 14, stun = 1.1, knockback = 36, lift = 32,
		heavy = true,
		level = 3,
		hitbox = box(9, 10, 13, 0.5, -6.5),
		hitstop = 0.12, shake = 0.6, step = 2.2, moveSpeed = 0.85,
		tendrils = { R = path({
			{ 0, -1, 4.4, -1 },
			{ 0.14, 1.6, 9, 3.5 },
			{ 0.24, 0.9, 12, 2.6 },
			{ 0.3, 0.6, 12.6, 0.4 },
			{ 0.345, 0.4, 7.5, -7.5 },
			{ 0.38, 0.2, -1.6, -9.5 },
			{ 0.44, 0.2, -2.2, -9.2 },
		}) },
		sound = { swing = "swingHeavy", swingAt = 0.3, hit = "slam" },
	} :: Move,

	Puncture = {
		id = "Puncture",
		hitAt = 0.27, settleAt = 0.27, cancelAt = 0.48, endAt = 0.7,
		damage = 12, stun = 1, knockback = 10, lift = 0,
		heavy = false,
		level = 2,
		cooldown = 6,
		hitbox = box(4.5, 6, 20, 0.5, -10),
		hitstop = 0.09, shake = 0.4, step = 0, moveSpeed = 0.85,
		tendrils = { R = path({
			{ 0, -1, 4.4, -1 },
			{ 0.1, 1.8, 2.2, 4.6 },
			{ 0.18, 1.5, 1.5, 6.2 },
			{ 0.225, 0.6, 1.6, -6 },
			{ 0.27, 0.2, 1.2, -19.5 },
			{ 0.33, 0.2, 1.2, -20 },
		}) },
		sound = { swing = "skewer", swingAt = 0.21, hit = "pierce" },
	} :: Move,

	-- a crack of the whip: up over the shoulder, and shut on the air in front
	Reopen = {
		id = "Reopen",
		hitAt = 0.17, settleAt = 0.2, cancelAt = 0.22, endAt = 0.46,
		damage = 2, stun = 0.9, knockback = 0, lift = 0,
		heavy = false,
		level = 2,
		cooldown = 7,
		wound = true, harmless = true, keepsCombo = true,
		hitbox = box(1, 1, 1, 0, 0),
		hitstop = 0.07, shake = 0.4, step = 0, moveSpeed = 1,
		tendrils = { R = path({
			{ 0, -1, 4.4, -1 },
			{ 0.08, 4.6, 8.4, 2.4 },
			{ 0.12, 3.4, 9.2, -1.5 },
			{ 0.17, 1.6, 5.2, -8.5 },
			{ 0.21, 1.2, 4.4, -7.6 },
			{ 0.26, 1.4, 5.4, -5.6 },
		}) },
		sound = { swing = "swingHeavy", swingAt = 0.12, hit = "pierce" },
	} :: Move,

	Molt = {
		id = "Molt",
		hitAt = 0.1, settleAt = 0.3, cancelAt = 0.4, endAt = 0.62,
		damage = 0, stun = 0, knockback = 0, lift = 0,
		heavy = false,
		cooldown = 14,
		wound = true, harmless = true, escapes = true,
		hitbox = box(1, 1, 1, 0, 0),
		hitstop = 0, shake = 0, step = 0, moveSpeed = 0.5,
		tendrils = { R = path({
			{ 0, -1, 4.4, -1 },
			{ 0.08, 1.4, 5.6, -4.6 },
			{ 0.18, 2.6, 3, -6.4 },
			{ 0.3, 3.4, 1.4, -5 },
		}) },
		sound = { swing = "swing", swingAt = 0.02, hit = "hit" },
	} :: Move,

	-- the point goes to the hook itself (ExecutionerTail.hook); this is only the wind-up
	Gallows = {
		id = "Gallows",
		hitAt = 0.18, settleAt = 0.18, cancelAt = 0.42, endAt = 0.7,
		damage = 6, stun = 0.75, knockback = 0, lift = 0,
		pushTime = 0.3,
		heavy = false,
		level = 2,
		cooldown = 10,
		wound = true, harmless = true, goal = true,
		hitbox = box(1, 1, 1, 0, 0),
		hitstop = 0.05, shake = 0.35, step = 0, moveSpeed = 0.4,
		tendrils = { R = path({
			{ 0, -1, 4.4, -1 },
			{ 0.07, 2.6, 6.4, 4.4 },
			{ 0.11, 2, 5.6, 3 },
			{ 0.18, 0.4, 2, -9 },
		}) },
		sound = { swing = "skewer", swingAt = 0.12, hit = "pierce" },
	} :: Move,

	-- the stinger points at them, and comes down like a gavel
	DeathSentence = {
		id = "DeathSentence",
		hitAt = 0.5, settleAt = 0.54, cancelAt = 0.72, endAt = 0.95,
		damage = 0, stun = 0, knockback = 0, lift = 0,
		heavy = true,
		level = 3,
		armour = 0.5,
		wound = true, harmless = true, goal = true,
		far = 40,
		hitbox = box(1, 1, 1, 0, 0),
		hitstop = 0, shake = 0.3, step = 0, moveSpeed = 0.35,
		tendrils = { R = path({
			{ 0, -1, 4.4, -1 },
			{ 0.2, 0.8, 8.2, -5.6 },
			{ 0.34, 0.5, 9.6, -4.4 },
			{ 0.42, 0.4, 10.4, -2.6 },
			{ 0.5, 0.2, 3, -9.6 },
			{ 0.56, 0.2, 1.6, -9.4 },
		}) },
		sound = { swing = "swingHeavy", swingAt = 0.42, hit = "slam" },
	} :: Move,

	-- blows without a swing of their own
	Shell = {
		id = "Shell",
		hitAt = 0, cancelAt = 0, endAt = 0,
		damage = 4, stun = 0.7, knockback = 0, lift = 0,
		heavy = false,
		level = 2,
		harmless = true,
		hitbox = box(1, 1, 1, 0, 0),
		hitstop = 0.06, shake = 0.35, step = 0, moveSpeed = 1,
		tendrils = {},
		sound = { swing = "swing", swingAt = 0, hit = "pierce" },
	} :: Move,

	Verdict = {
		id = "Verdict",
		hitAt = 0, cancelAt = 0, endAt = 0,
		damage = 3, stun = 1.2, knockback = 0, lift = 0,
		heavy = true,
		level = 3,
		harmless = true,
		hitbox = box(1, 1, 1, 0, 0),
		hitstop = 0.1, shake = 0.7, step = 0, moveSpeed = 1,
		tendrils = {},
		sound = { swing = "swing", swingAt = 0, hit = "slam" },
	} :: Move,

	-- the air combo (jump held)
	Hookrise = {
		id = "Hookrise",
		hitAt = 0.21, settleAt = 0.29, cancelAt = 0.4, endAt = 0.52,
		damage = 6, stun = 1.1, knockback = 0, lift = 0,
		pull = 6,
		launch = 8.5,
		heavy = false,
		level = 2,
		hitbox = box(11, 9, 11, 0.5, -5.5),
		hitstop = 0.07, shake = 0.4, step = 2.6, moveSpeed = 0.8,
		tendrils = { R = path({
			{ 0, -1, 4.4, -1 },
			{ 0.08, 3.8, 0.4, 3.4 },
			{ 0.115, 3.4, -0.8, 1.6 },
			{ 0.16, 1.9, -1.9, -6.8 },
			{ 0.21, 0.6, 2.5, -9.8 },
			{ 0.26, 0.4, 8.8, -7.8 },
			{ 0.34, 0.5, 12.4, -2.6 },
		}) },
		sound = { swing = "swingHeavy", swingAt = 0.14, hit = "hit" },
	} :: Move,

	Headfall = {
		id = "Headfall",
		hitAt = 0.22, settleAt = 0.25, cancelAt = 0.48, endAt = 0.64,
		damage = 14, stun = 0.9, knockback = 12, lift = 0,
		slam = true,
		heavy = true,
		level = 3,
		hitbox = box(11, 14, 12, -1, -5.5),
		hitstop = 0.1, shake = 0.6, step = 1.5, moveSpeed = 0.8,
		tendrils = { R = path({
			{ 0, 0.5, 11, -1 },
			{ 0.08, 0.7, 12.2, 3 },
			{ 0.12, 0.6, 12.4, 1.4 },
			{ 0.17, 0.4, 9.6, -5.5 },
			{ 0.22, 0.2, 0.5, -9 },
			{ 0.3, 0.2, -3, -7 },
		}) },
		sound = { swing = "swingHeavy", swingAt = 0.13, hit = "slam" },
	} :: Move,
} :: { [string]: Move }

return M
