--!strict
--[[
	Marrow Lash — Hollow's first ghoul combat ability (original design).

	Four bone-and-sinew arms burst from the back: an upper pair with hooks from the
	shoulder blades, a lower pair with forked claws from the small of the back. The
	lower arm of a side follows the upper one's strike (Tendrils.luau). The kit is:
	  * Lash 1-4  (M1 / R2 / touch): a four-hit chain. 1 and 2 alternate single
	    tendril sweeps, 3 is a cross slash with both, 4 is an overhead slam finisher
	    that launches the target.
	  * Skewer    (E / Y / touch): both tendrils thrust in a straight line and drag
	    the first target back to you. 6 s cooldown. Good gap-closer / combo starter.

	This module is pure data shared by server (authority: timings, hitboxes, damage)
	and client (prediction: poses, tendril paths, VFX). Change tuning here only.

	Units: studs and seconds. 1 stud ~ 0.35 m. Positions in tendril paths and hitbox
	offsets are in the attacker's HumanoidRootPart space: +X right, +Y up, -Z forward.
]]

export type Waypoint = { t: number, pos: Vector3 }

export type Move = {
	id: string,
	-- timeline (seconds from the press)
	hitAt: number, -- the single damage frame
	cancelAt: number, -- next input is accepted from here (buffer opens INPUT_BUFFER earlier)
	endAt: number, -- pose and tendrils are back at rest
	-- hit
	damage: number,
	stun: number, -- seconds the victim cannot act
	knockback: number, -- studs/s away from attacker (horizontal), on average over Push.time(move)
	lift: number, -- studs/s upward
	pull: number?, -- if set: drag victim to this many studs in front of attacker
	heavy: boolean, -- heavier feedback: longer hitstop, shockwave, knockdown
	hitbox: { size: Vector3, offset: CFrame },
	-- feel
	hitstop: number, -- seconds both sides freeze on a confirmed hit
	shake: number, -- camera shake intensity (0..1)
	step: number, -- studs the attacker glides forward into the hit; up to twice that to reach a target
	rush: { from: number, to: number, reach: number }?, -- a move that travels: when it glides (default: round hitAt), and how far from its start it can hit
	moveSpeed: number, -- walk speed multiplier while the move plays
	-- tendril tips, per side, HRP space. Missing side = that tendril stays at rest.
	tendrils: { R: { Waypoint }?, L: { Waypoint }? },
	sound: { swing: string, swingAt: number, hit: string },
	-- optional, used by the Myriad moves
	low: { Waypoint }?, -- path of the third tail
	hits: { { at: number, damage: number, stun: number, knockback: number, lift: number } }?, -- further hits, same hitbox
	settleAt: number?, -- the tails stop following their paths here (default hitAt)
	smears: { { side: string, from: number, to: number } }?, -- swing trails (default: one per tendril)
	level: number?, -- feedback size 1..3
	cooldown: number?,
	harmless: boolean?, -- never hits
	braid: { from: number, to: number, turns: number }?, -- the tails wind round one line
	burrow: { lockAt: number, seek: { size: Vector3, offset: CFrame }, reach: number }?,
	guard: { from: number, to: number }?, -- hits taken in this window are blocked
	wrap: boolean?, -- the tails coil round the body
	launch: number?, -- a hit carries both fighters this many studs up, to go on in the air
	slam: boolean?, -- a hit throws the target straight down
	single: boolean?, -- only the upper two of four arms take part
	ripple: number?, -- Myriad: studs the tails wind from side to side on their way in
	far: number?, -- soft aim looks for a target this far out (default 15)
	fan: number?, -- the hitbox is cut to a fan, this many degrees to each side
	pins: number?, -- a hit leaves crystal in the target for this long, for `follow` to set off
	follow: string?, -- the move the same key does while something is pinned
	pinned: boolean?, -- hits whoever is pinned, wherever they are
	breaks: boolean?, -- breaks a block in one hit
	armour: number?, -- light hits do not stop it for this long: they only hurt
	-- Stormline (Combat/Polarity)
	polar: boolean?, -- CombatService.Polar has something to do when it starts
	keepsCombo: boolean?, -- used in the middle of an M1 string, the string goes on
	pushTime: number?, -- seconds its push takes (Push.time)
	react: string?, -- the pose of whoever it hits (Poses)
	-- Executioner (Combat/Wounds)
	wound: boolean?, -- CombatService.Wound has something to do when it starts
	goal: boolean?, -- needs a place or a person to go to, and is refused without one
	escapes: boolean?, -- can be used in the middle of someone's combo
	-- Aristocrat (Combat/Courses)
	course: boolean?, -- CombatService.Course has something to do when it starts
	still: boolean?, -- its hit does not move them: whatever push they are in goes on
	-- Ratchet (Combat/Gears)
	gear: boolean?, -- CombatService.Gear has something to do when it starts
}

local M = {}

M.ABILITY_NAME = "Marrow Lash"
M.COMBO_WINDOW = 0.65 -- seconds after a lash's cancelAt to press the next one
M.COMBO_RESET = 0.7 -- lockout after the finisher before Lash 1 again
-- Air combo: hold jump during the third hit and the fourth is the form's Rise instead of its
-- finisher. If it lands, both hang in the air for AIR_TIME and the next M1 is its Drop.
M.AIR_TIME = 0.95
M.SKEWER_COOLDOWN = 6
M.MARROW_LINGER = 6 -- NPC attackers only: the kagune retracts after this long without attacking
M.DRAW_TIME = 1.6 -- seconds from pulling the kagune out (1) until it can attack; the length of both growths
M.INPUT_BUFFER = 0.4 -- a press this long before it can come out is kept
M.SERVER_LEEWAY = 0.12 -- network jitter allowance on the server's busy check

-- Rest pose of each tendril tip (HRP space), mirrored for L.
M.REST_TIP = Vector3.new(2.8, 6.2, 0.6)
M.REST_TIP_LOW = Vector3.new(6.2, 0.9, 0.2) -- the lower pair, out past the hips

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local function mirror(path: { Waypoint }): { Waypoint }
	local out = {}
	for i, w in path do
		out[i] = { t = w.t, pos = Vector3.new(-w.pos.X, w.pos.Y, w.pos.Z) }
	end
	return out
end

-- Tendril paths are client-only visuals (the server only uses hitAt/hitbox). Each
-- whip spans ~0.10 s (6 frames) from wind-up peak to contact so the swing reads
-- as one fluid motion instead of a 2-frame teleport; contact times are unchanged.

-- Lash 1: right tendril sweeps right -> left across the front.
local lash1R: { Waypoint } = {
	{ t = 0.00, pos = v(2.8, 6.2, 0.6) },
	{ t = 0.10, pos = v(7.5, 5.0, 2.5) },
	{ t = 0.15, pos = v(8.0, 2.6, -5.0) },
	{ t = 0.20, pos = v(0.5, 2.3, -10.5) },
	{ t = 0.25, pos = v(-7.0, 2.6, -5.5) },
	{ t = 0.31, pos = v(-5.0, 3.6, -1.0) },
	{ t = 0.46, pos = v(2.8, 6.2, 0.6) },
}

local cross_R: { Waypoint } = {
	{ t = 0.00, pos = v(2.8, 6.2, 0.6) },
	{ t = 0.11, pos = v(5.0, 9.0, 1.0) },
	{ t = 0.16, pos = v(3.5, 6.0, -6.5) },
	{ t = 0.21, pos = v(-3.5, 1.2, -9.0) },
	{ t = 0.27, pos = v(-6.0, 0.8, -4.0) },
	{ t = 0.50, pos = v(2.8, 6.2, 0.6) },
}

local slam_R: { Waypoint } = {
	{ t = 0.00, pos = v(2.8, 6.2, 0.6) },
	{ t = 0.20, pos = v(2.4, 10.5, 3.5) },
	{ t = 0.27, pos = v(1.8, 11.5, 0.5) },
	{ t = 0.33, pos = v(1.4, 7.0, -7.5) },
	{ t = 0.38, pos = v(1.2, -0.2, -9.5) },
	{ t = 0.58, pos = v(1.6, 0.4, -9.0) },
	{ t = 0.80, pos = v(2.8, 6.2, 0.6) },
}

local skewer_R: { Waypoint } = {
	{ t = 0.00, pos = v(2.8, 6.2, 0.6) },
	{ t = 0.16, pos = v(2.2, 3.6, 4.5) },
	{ t = 0.22, pos = v(1.0, 3.0, -8.0) },
	{ t = 0.28, pos = v(0.6, 2.8, -19.0) },
	{ t = 0.38, pos = v(0.6, 2.8, -18.0) },
	{ t = 0.50, pos = v(1.2, 3.0, -5.0) },
	{ t = 0.66, pos = v(2.8, 6.2, 0.6) },
}

-- Uproot: both arms rake up from the road.
local rise_R: { Waypoint } = {
	{ t = 0.00, pos = v(2.8, 6.2, 0.6) },
	{ t = 0.09, pos = v(5.0, 0.2, 3.0) },
	{ t = 0.15, pos = v(3.6, -1.6, -6.0) },
	{ t = 0.21, pos = v(1.6, 2.6, -9.8) },
	{ t = 0.27, pos = v(1.4, 9.0, -7.5) },
	{ t = 0.34, pos = v(2.0, 11.8, -3.0) },
	{ t = 0.52, pos = v(2.8, 6.2, 0.6) },
}

-- Hammerfall: both come down on whoever hangs in front.
local drop_R: { Waypoint } = {
	{ t = 0.00, pos = v(2.4, 10.5, -1.0) },
	{ t = 0.09, pos = v(2.6, 12.0, 3.0) },
	{ t = 0.16, pos = v(1.8, 10.8, -4.5) },
	{ t = 0.22, pos = v(1.0, 0.8, -9.0) },
	{ t = 0.30, pos = v(1.0, -3.0, -6.5) },
	{ t = 0.62, pos = v(2.8, 6.2, 0.6) },
}

--- How a form devours someone (Devours). Looks only: the server never strikes with it.
function M.feast(id: string, tendrils: { R: { Waypoint }?, L: { Waypoint }? }, low: { Waypoint }?): Move
	return {
		id = id,
		hitAt = 1.46, settleAt = 1.44, cancelAt = 1.6, endAt = 1.85, -- "hit": where it lets go
		damage = 0, stun = 0, knockback = 0, lift = 0,
		heavy = false,
		harmless = true,
		hitbox = { size = Vector3.one, offset = CFrame.identity },
		hitstop = 0, shake = 0, step = 0, moveSpeed = 1,
		tendrils = tendrils,
		low = low,
		smears = {},
		single = true,
		sound = { swing = "swing", swingAt = 0, hit = "hit" },
	}
end

-- FeastMarrow: one spears down into the body, the other after it, and both lift it.
local function feast(side: number, back: number): { Waypoint }
	return {
		{ t = 0.00, pos = v(2.8 * side, 6.2, 0.6) },
		{ t = back - 0.17, pos = v(4.4 * side, 10.8, 2.8) },
		{ t = back - 0.08, pos = v(2.8 * side, 8.2, -3.6) },
		{ t = back, pos = v(0.4 * side, -1.4, -7.0) },
		{ t = back + 0.06, pos = v(0.4 * side, -2.5, -7.1) },
		{ t = 0.80, pos = v(0.4 * side, -2.2, -7.0) },
		{ t = 1.15, pos = v(0.5 * side, 0.4, -7.0) },
		{ t = 1.44, pos = v(0.5 * side, 0.6, -7.0) },
	}
end

M.Moves = {
	FeastMarrow = M.feast("FeastMarrow", { R = feast(1, 0.3), L = feast(-1, 0.65) }),
	Uproot = {
		id = "Uproot",
		hitAt = 0.21,
		cancelAt = 0.4,
		endAt = 0.52,
		damage = 6,
		stun = 1.1,
		knockback = 0,
		lift = 0,
		pull = 6,
		launch = 8.5,
		heavy = false,
		level = 2,
		hitbox = { size = v(11, 9, 11), offset = CFrame.new(0, 0.5, -5.5) },
		hitstop = 0.07,
		shake = 0.4,
		step = 2.6,
		moveSpeed = 0.4,
		tendrils = { R = rise_R, L = mirror(rise_R) },
		sound = { swing = "swingHeavy", swingAt = 0.14, hit = "hit" },
	} :: Move,
	Hammerfall = {
		id = "Hammerfall",
		hitAt = 0.22,
		cancelAt = 0.48,
		endAt = 0.64,
		damage = 14,
		stun = 0.9,
		knockback = 12,
		lift = 0,
		slam = true,
		heavy = true,
		hitbox = { size = v(11, 14, 12), offset = CFrame.new(0, -1, -5.5) },
		hitstop = 0.1,
		shake = 0.6,
		step = 1.5,
		moveSpeed = 0.3,
		tendrils = { R = drop_R, L = mirror(drop_R) },
		sound = { swing = "swingHeavy", swingAt = 0.13, hit = "slam" },
	} :: Move,
	Lash1 = {
		id = "Lash1",
		hitAt = 0.19,
		cancelAt = 0.32,
		endAt = 0.46,
		damage = 7,
		stun = 0.5,
		knockback = 8,
		lift = 0,
		heavy = false,
		hitbox = { size = v(13, 7, 11), offset = CFrame.new(0, 0.5, -5.5) },
		hitstop = 0.05,
		shake = 0.18,
		step = 2.6,
		moveSpeed = 0.55,
		tendrils = { R = lash1R },
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,
	Lash2 = {
		id = "Lash2",
		hitAt = 0.19,
		cancelAt = 0.32,
		endAt = 0.46,
		damage = 7,
		stun = 0.5,
		knockback = 8,
		lift = 0,
		heavy = false,
		hitbox = { size = v(13, 7, 11), offset = CFrame.new(0, 0.5, -5.5) },
		hitstop = 0.05,
		shake = 0.18,
		step = 2.6,
		moveSpeed = 0.55,
		tendrils = { L = mirror(lash1R) },
		sound = { swing = "swing", swingAt = 0.13, hit = "hit" },
	} :: Move,
	Lash3 = {
		id = "Lash3",
		hitAt = 0.20,
		cancelAt = 0.36,
		endAt = 0.50,
		damage = 9,
		stun = 0.65,
		knockback = 9,
		lift = 0,
		heavy = false,
		hitbox = { size = v(11, 9, 11), offset = CFrame.new(0, 0.5, -5.5) },
		hitstop = 0.06,
		shake = 0.25,
		step = 2.8,
		moveSpeed = 0.5,
		tendrils = { R = cross_R, L = mirror(cross_R) },
		sound = { swing = "swingHeavy", swingAt = 0.14, hit = "hit" },
	} :: Move,
	Lash4 = {
		id = "Lash4",
		hitAt = 0.38,
		cancelAt = 0.62,
		endAt = 0.80,
		damage = 14,
		stun = 1.1,
		knockback = 36,
		lift = 32,
		heavy = true,
		hitbox = { size = v(9, 10, 13), offset = CFrame.new(0, 0.5, -6.5) },
		hitstop = 0.12,
		shake = 0.6,
		step = 2.2,
		moveSpeed = 0.3,
		tendrils = { R = slam_R, L = mirror(slam_R) },
		sound = { swing = "swingHeavy", swingAt = 0.30, hit = "slam" },
	} :: Move,
	Skewer = {
		id = "Skewer",
		hitAt = 0.27,
		cancelAt = 0.48,
		endAt = 0.66,
		damage = 11,
		stun = 1.0,
		knockback = 0,
		lift = 4,
		pull = 5,
		heavy = false,
		hitbox = { size = v(5, 6, 20), offset = CFrame.new(0, 0.5, -10) },
		hitstop = 0.08,
		shake = 0.35,
		step = 0,
		moveSpeed = 0.3,
		tendrils = { R = skewer_R, L = mirror(skewer_R) },
		sound = { swing = "skewer", swingAt = 0.21, hit = "pierce" },
	} :: Move,
} :: { [string]: Move }

M.LASH_CHAIN = { "Lash1", "Lash2", "Lash3", "Lash4" }

-- Sound ids. Pro Sound Effects / Creator Store public library, no music, no voices.
M.Sounds = {
	swing = { ids = { "rbxassetid://9120972321", "rbxassetid://9120972444", "rbxassetid://9120972323" }, volume = 0.55, pitch = { 1.05, 1.25 } },
	swingHeavy = { ids = { "rbxassetid://9120972321" }, volume = 0.7, pitch = { 0.78, 0.88 } },
	skewer = { ids = { "rbxassetid://9120972444" }, volume = 0.7, pitch = { 0.7, 0.8 } },
	hit = { ids = { "rbxassetid://71854224710325" }, volume = 0.8, pitch = { 0.9, 1.1 } },
	hitWet = { ids = { "rbxassetid://9114484243" }, volume = 0.35, pitch = { 1.0, 1.2 } },
	slam = { ids = { "rbxassetid://9125484367" }, volume = 0.55, pitch = { 0.95, 1.05 } },
	pierce = { ids = { "rbxassetid://9114484128" }, volume = 0.5, pitch = { 1.1, 1.25 } },
	parry = { ids = { "rbxassetid://9119747138" }, volume = 0.6, pitch = { 1.1, 1.2 } },
	-- the Lantern Moth: fire catching, flaring open and going out
	ignite = { ids = { "rbxassetid://103911273184692" }, volume = 0.6, pitch = { 0.95, 1.05 } },
	flare = { ids = { "rbxassetid://104235765288348" }, volume = 0.6, pitch = { 0.85, 0.95 } },
	gutter = { ids = { "rbxassetid://104235765288348" }, volume = 0.4, pitch = { 1.15, 1.3 } },
	wingbeat = { ids = { "rbxassetid://9120972321" }, volume = 0.4, pitch = { 0.5, 0.58 } },
	emerge = { ids = { "rbxassetid://9113660936" }, volume = 0.45, pitch = { 0.6, 0.7 } },
}

-- Palette: bone and sinew, with a hot crimson edge so it reads at night and by day.
M.Colors = {
	bone = Color3.fromRGB(226, 214, 192),
	sinew = Color3.fromRGB(104, 16, 28),
	glow = Color3.fromRGB(255, 46, 64),
	hot = Color3.fromRGB(255, 214, 204),
}

return M
