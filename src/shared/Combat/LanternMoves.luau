--!strict
--[[
	The Lantern Moth's own M1 chain: what a pair of burning wings does that a tendril
	cannot. Pure data, shared by server (timings, hitboxes, damage) and client (wing
	flight, poses). Change tuning here only.

	  Wingcut     the right pair sweeps across the front, wide open, edge first
	  Pirouette   a full turn on the spot with the wings held out: hits twice, all round
	  Scalestorm  three hard beats, each throwing a gust of burning scales far ahead
	  Last Light  up on one downbeat, a moment hanging in the air with the wings spread,
	              then down, and both wings clap shut on the target

	  E  Nightdive  low and fast to the target, up to 18 studs, and the wings scissor shut on it

	Wing flight (M.Flight) is client-only. It moves whole wings, not tips: a key says where
	the leading rib points and which way the rest of the fan lies from it, in body space for
	the right side (x out, y up, z back; the left is mirrored), then how long, how open, how
	cupped, and how much it burns along the edge.
]]

local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move
type Path = { MarrowLash.Waypoint }

-- shape = (length, spread, bend); fire.X = how much the edge burns, 0..1
export type Track = { axis: Path, chord: Path, shape: Path, fire: Path }
export type Flight = {
	fore: Track,
	hind: Track,
	foreL: Track?, -- the left pair, when it does something else
	hindL: Track?,
	backAt: number, -- from here the wings ease home, until the move's endAt
	beats: { { at: number, kind: string } }, -- bursts of fire: "gust" or "clap"
}

local M = {}

local function box(x: number, y: number, z: number, ox: number, oy: number, oz: number)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(ox, oy, oz) }
end

M.CHAIN = { "Wingcut", "Pirouette", "Scalestorm", "LastLight" }

M.Moves = {
	FeastLantern = MarrowLash.feast("FeastLantern", {}),
	Wingcut = {
		id = "Wingcut",
		hitAt = 0.2,
		cancelAt = 0.33,
		endAt = 0.5,
		damage = 7,
		stun = 0.55,
		knockback = 7,
		lift = 0,
		heavy = false,
		level = 1,
		hitbox = box(14, 7, 11, 0, 0.5, -5.5),
		hitstop = 0.05,
		shake = 0.18,
		step = 2.6,
		moveSpeed = 0.55,
		tendrils = {},
		smears = {}, -- the wings draw their own fire
		sound = { swing = "swing", swingAt = 0.12, hit = "hit" },
	} :: Move,

	Pirouette = {
		id = "Pirouette",
		hitAt = 0.18,
		hits = { { at = 0.34, damage = 4, stun = 0.6, knockback = 3, lift = 0 } },
		cancelAt = 0.46,
		endAt = 0.62,
		damage = 4,
		stun = 0.5,
		knockback = 0,
		lift = 0,
		heavy = false,
		level = 1,
		hitbox = box(16, 6, 16, 0, 0.5, 0), -- all round the body
		hitstop = 0.035,
		shake = 0.18,
		step = 2.4,
		moveSpeed = 0.55,
		tendrils = {},
		smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.1, hit = "hit" },
	} :: Move,

	Scalestorm = {
		id = "Scalestorm",
		hitAt = 0.22,
		hits = {
			{ at = 0.36, damage = 4, stun = 0.5, knockback = 0, lift = 0 },
			{ at = 0.5, damage = 5, stun = 0.75, knockback = 5, lift = 0 },
		},
		cancelAt = 0.6,
		endAt = 0.78,
		damage = 4,
		stun = 0.5,
		knockback = 0,
		lift = 0,
		heavy = false,
		level = 1,
		hitbox = box(10, 7, 18, 0, 0.5, -9), -- the scales fly further than any wing reaches
		hitstop = 0.025,
		shake = 0.15,
		step = 0,
		moveSpeed = 0.45,
		tendrils = {},
		smears = {},
		sound = { swing = "swing", swingAt = 0.14, hit = "hit" },
	} :: Move,

	LastLight = {
		id = "LastLight",
		hitAt = 0.48,
		cancelAt = 0.72,
		endAt = 0.94,
		damage = 15,
		stun = 1.1,
		knockback = 34,
		lift = 34,
		heavy = true,
		level = 3,
		hitbox = box(10, 11, 13, 0, 0.5, -6),
		hitstop = 0.12,
		shake = 0.6,
		step = 3.6,
		moveSpeed = 0.3,
		tendrils = {},
		smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.38, hit = "slam" },
	} :: Move,

	-- E: no tendril to pull anyone in with, so the moth goes to them
	Nightdive = {
		id = "Nightdive",
		hitAt = 0.4,
		cancelAt = 0.56,
		endAt = 0.78,
		damage = 11,
		stun = 1,
		knockback = 4,
		lift = 0,
		heavy = false,
		level = 2,
		cooldown = 6,
		hitbox = box(11, 8, 14, 0, 0, -7),
		hitstop = 0.08,
		shake = 0.35,
		step = 9,
		rush = { from = 0.05, to = 0.34, reach = 24 },
		moveSpeed = 0.3,
		tendrils = {},
		smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.08, hit = "pierce" },
	} :: Move,

	-- the air combo (jump held): a beat that carries both up, then the wings throw the target down
	Updraft = {
		id = "Updraft",
		hitAt = 0.22,
		cancelAt = 0.42,
		endAt = 0.56,
		damage = 6,
		stun = 1.1,
		knockback = 0,
		lift = 0,
		pull = 6,
		launch = 8.5,
		heavy = false,
		level = 2,
		hitbox = box(12, 9, 11, 0, 0.5, -5.5),
		hitstop = 0.07,
		shake = 0.4,
		step = 2.6,
		moveSpeed = 0.4,
		tendrils = {},
		smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.13, hit = "hit" },
	} :: Move,

	Cinderfall = {
		id = "Cinderfall",
		hitAt = 0.24,
		cancelAt = 0.5,
		endAt = 0.68,
		damage = 14,
		stun = 0.9,
		knockback = 12,
		lift = 0,
		slam = true,
		heavy = true,
		level = 3,
		hitbox = box(12, 14, 12, 0, -1, -5.5),
		hitstop = 0.1,
		shake = 0.55,
		step = 1.5,
		moveSpeed = 0.3,
		tendrils = {},
		smears = {},
		sound = { swing = "swingHeavy", swingAt = 0.15, hit = "slam" },
	} :: Move,
} :: { [string]: Move }

-- { t,  leading rib x y z,  rest of the fan x y z,  length, spread, bend,  fire }
local function track(keys: { { number } }): Track
	local out: Track = { axis = {}, chord = {}, shape = {}, fire = {} }
	for _, k in keys do
		table.insert(out.axis, { t = k[1], pos = Vector3.new(k[2], k[3], k[4]).Unit })
		table.insert(out.chord, { t = k[1], pos = Vector3.new(k[5], k[6], k[7]).Unit })
		table.insert(out.shape, { t = k[1], pos = Vector3.new(k[8], k[9], k[10]) })
		table.insert(out.fire, { t = k[1], pos = Vector3.new(k[11], 0, 0) })
	end
	return out
end

-- FeastLantern: up on its own beat, then folded down over the body and kept there, burning.
local function feast(from: number, fore: boolean): Track
	if fore then
		return track({
			{ from - 0.14, 0.62, 0.92, 0.40, 0.80, -0.50, 0.30, 1.15, 1.05, 0.00, 0.3 },
			{ from - 0.07, 0.62, 0.80, -0.40, 0.65, -0.70, 0.00, 1.30, 1.05, 0.02, 1 },
			{ from, 0.34, 0.30, -0.95, 0.75, -0.65, 0.00, 1.32, 1.00, 0.08, 1 },
			{ from + 0.1, 0.22, 0.20, -1.00, 0.78, -0.65, 0.05, 1.30, 1.00, 0.12, 0.45 },
			{ 1.3, 0.14, 0.16, -1.00, 0.72, -0.72, 0.05, 1.26, 0.95, 0.14, 1 },
			{ 1.42, 0.14, 0.16, -1.00, 0.72, -0.72, 0.05, 1.26, 0.95, 0.14, 1 },
			{ 1.54, 0.90, 0.50, -0.30, 0.50, -0.85, 0.10, 1.30, 1.08, 0.00, 1 },
		})
	end
	return track({
		{ from - 0.12, 0.85, 0.15, 0.40, 0.20, -1.00, 0.10, 1.05, 1.05, 0.00, 0.1 },
		{ from + 0.02, 0.60, -0.02, -0.80, 0.40, -0.90, 0.10, 1.15, 1.00, 0.03, 0.8 },
		{ from + 0.12, 0.46, -0.08, -0.90, 0.45, -0.90, 0.10, 1.14, 0.95, 0.06, 0.3 },
		{ 1.42, 0.38, -0.12, -0.92, 0.42, -0.92, 0.10, 1.12, 0.92, 0.08, 0.8 },
		{ 1.56, 0.92, -0.10, 0.10, 0.10, -1.00, 0.10, 1.12, 1.05, 0.00, 0.4 },
	})
end

M.Flight = {
	FeastLantern = {
		fore = feast(0.32, true),
		hind = feast(0.32, false),
		foreL = feast(0.68, true),
		hindL = feast(0.68, false),
		backAt = 1.56,
		beats = { { at = 0.31, kind = "clap" }, { at = 0.67, kind = "clap" } },
	},
	Wingcut = {
		fore = track({
			{ 0.09, 0.55, 0.62, 0.75, 0.60, -0.60, 0.50, 1.00, 0.95, 0.03, 0.2 },
			{ 0.15, 1.00, 0.25, -0.15, 0.10, -0.50, 1.00, 1.18, 1.00, 0.02, 1 },
			{ 0.20, 0.35, 0.05, -1.00, 0.90, -0.50, 0.20, 1.28, 1.00, 0.00, 1 },
			{ 0.25, -0.40, -0.05, -1.00, 0.85, -0.50, -0.30, 1.22, 1.00, 0.02, 0.8 },
			{ 0.32, -0.62, 0.02, -0.78, 0.65, -0.60, -0.50, 1.10, 1.00, 0.04, 0.3 },
		}),
		hind = track({
			{ 0.11, 0.80, -0.05, 0.70, 0.20, -0.90, 0.35, 1.00, 0.95, 0.03, 0 },
			{ 0.17, 1.00, -0.25, -0.10, -0.10, -0.80, 0.70, 1.10, 1.00, 0.02, 0.5 },
			{ 0.22, 0.50, -0.35, -0.90, 0.60, -0.80, 0.30, 1.15, 1.00, 0.00, 0.6 },
			{ 0.28, 0.05, -0.35, -1.00, 0.70, -0.80, 0.10, 1.10, 1.00, 0.02, 0.4 },
			{ 0.34, 0.05, -0.32, -1.00, 0.70, -0.80, 0.10, 1.05, 1.00, 0.03, 0.1 },
		}),
		-- the left pair flares back against it
		foreL = track({
			{ 0.10, 0.80, 0.70, 0.10, 0.70, -0.65, 0.10, 1.00, 1.00, 0.04, 0 },
			{ 0.21, 0.80, 0.55, 0.85, 0.65, -0.70, 0.30, 1.05, 1.08, 0.02, 0 },
			{ 0.32, 0.75, 0.60, 0.75, 0.70, -0.65, 0.28, 1.00, 1.05, 0.03, 0 },
		}),
		hindL = track({
			{ 0.10, 0.90, -0.10, 0.35, 0.10, -1.00, 0.10, 1.00, 1.00, 0.04, 0 },
			{ 0.21, 0.80, -0.05, 0.85, 0.15, -1.00, 0.10, 1.05, 1.05, 0.02, 0 },
			{ 0.32, 0.85, -0.08, 0.70, 0.12, -1.00, 0.10, 1.00, 1.02, 0.03, 0 },
		}),
		backAt = 0.30,
		beats = {},
	},

	-- the body turns (its pose does that) and the wings are held out like blades. Each pair
	-- trails its fan behind its own leading rib, so the two sides are tilted opposite ways.
	Pirouette = {
		fore = track({
			{ 0.07, 0.95, 0.35, 0.30, 0.30, -0.70, 0.60, 1.05, 0.95, 0.03, 0.4 },
			{ 0.14, 1.00, 0.16, 0.05, 0.00, -0.45, 1.00, 1.22, 1.00, 0.00, 1 },
			{ 0.36, 1.00, 0.16, 0.05, 0.00, -0.45, 1.00, 1.22, 1.00, 0.00, 1 },
			{ 0.46, 0.95, 0.35, 0.25, 0.35, -0.60, 0.70, 1.08, 1.00, 0.02, 0.2 },
		}),
		hind = track({
			{ 0.07, 0.95, -0.15, 0.30, 0.00, -0.90, 0.40, 1.00, 0.95, 0.03, 0 },
			{ 0.14, 1.00, -0.22, 0.15, -0.10, -0.60, 0.90, 1.12, 1.00, 0.00, 0.5 },
			{ 0.36, 1.00, -0.22, 0.15, -0.10, -0.60, 0.90, 1.12, 1.00, 0.00, 0.5 },
			{ 0.46, 0.92, -0.15, 0.35, 0.00, -0.90, 0.35, 1.02, 1.00, 0.02, 0 },
		}),
		foreL = track({
			{ 0.07, 0.95, 0.30, -0.10, 0.50, -0.80, -0.30, 1.05, 0.95, 0.03, 0.4 },
			{ 0.14, 1.00, 0.16, -0.05, 0.00, -0.45, -1.00, 1.22, 1.00, 0.00, 1 },
			{ 0.36, 1.00, 0.16, -0.05, 0.00, -0.45, -1.00, 1.22, 1.00, 0.00, 1 },
			{ 0.46, 0.95, 0.35, 0.10, 0.45, -0.80, -0.30, 1.08, 1.00, 0.02, 0.2 },
		}),
		hindL = track({
			{ 0.07, 0.95, -0.15, 0.05, 0.00, -1.00, -0.20, 1.00, 0.95, 0.03, 0 },
			{ 0.14, 1.00, -0.22, -0.15, -0.10, -0.60, -0.90, 1.12, 1.00, 0.00, 0.5 },
			{ 0.36, 1.00, -0.22, -0.15, -0.10, -0.60, -0.90, 1.12, 1.00, 0.00, 0.5 },
			{ 0.46, 0.92, -0.15, 0.20, 0.00, -1.00, -0.10, 1.02, 1.00, 0.02, 0 },
		}),
		backAt = 0.42,
		beats = {},
	},

	Scalestorm = {
		fore = track({
			{ 0.13, 0.60, 0.70, 0.80, 0.75, -0.50, 0.30, 1.05, 1.05, -0.02, 0.15 },
			{ 0.22, 0.95, 0.42, -0.42, 0.30, -0.90, 0.10, 1.14, 1.05, 0.09, 0.32 },
			{ 0.29, 0.85, 0.62, 0.35, 0.60, -0.75, 0.20, 1.05, 1.05, 0.00, 0.2 },
			{ 0.36, 0.95, 0.40, -0.44, 0.30, -0.90, 0.10, 1.14, 1.05, 0.09, 0.32 },
			{ 0.43, 0.75, 0.72, 0.55, 0.70, -0.65, 0.20, 1.08, 1.08, -0.02, 0.2 },
			{ 0.50, 0.90, 0.40, -0.58, 0.40, -0.90, 0.15, 1.20, 1.05, 0.11, 0.34 },
			{ 0.58, 0.88, 0.36, -0.60, 0.42, -0.90, 0.15, 1.15, 1.02, 0.11, 0.15 },
		}),
		hind = track({
			{ 0.15, 0.85, 0.05, 0.75, 0.20, -1.00, 0.10, 1.00, 1.05, 0.00, 0 },
			{ 0.24, 0.85, -0.30, -0.55, 0.00, -1.00, 0.20, 1.08, 1.05, 0.08, 0.2 },
			{ 0.31, 0.90, -0.05, 0.40, 0.15, -1.00, 0.10, 1.00, 1.05, 0.00, 0.1 },
			{ 0.38, 0.85, -0.30, -0.55, 0.00, -1.00, 0.20, 1.08, 1.05, 0.08, 0.2 },
			{ 0.45, 0.88, 0.00, 0.55, 0.15, -1.00, 0.10, 1.00, 1.05, 0.00, 0.1 },
			{ 0.52, 0.75, -0.35, -0.75, 0.00, -1.00, 0.30, 1.12, 1.05, 0.09, 0.2 },
			{ 0.58, 0.75, -0.35, -0.75, 0.00, -1.00, 0.30, 1.08, 1.02, 0.09, 0 },
		}),
		backAt = 0.56,
		beats = { { at = 0.2, kind = "gust" }, { at = 0.34, kind = "gust" }, { at = 0.48, kind = "gust" } },
	},

	LastLight = {
		fore = track({
			{ 0.07, 0.45, 0.90, 0.30, 0.85, -0.40, 0.15, 1.00, 0.95, 0.00, 0 },
			{ 0.16, 0.95, -0.25, 0.10, -0.20, -0.95, 0.20, 1.12, 0.95, -0.03, 0.2 }, -- the downbeat that lifts
			{ 0.29, 0.88, 0.62, 0.40, 0.60, -0.78, 0.15, 1.25, 1.08, 0.03, 0.3 }, -- hanging, wide open
			{ 0.38, 0.98, 0.45, 0.42, 0.42, -0.90, 0.10, 1.30, 1.10, 0.00, 0.34 },
			{ 0.44, 0.88, 0.62, -0.35, 0.35, -0.95, -0.10, 1.38, 1.06, 0.02, 1 },
			{ 0.48, 0.26, 0.74, -0.78, 0.22, -0.72, -0.66, 1.42, 1.04, 0.00, 1 }, -- shut: towering over the target, a little open so it reads from behind
			{ 0.56, 0.20, 0.66, -0.84, 0.20, -0.78, -0.58, 1.38, 1.04, 0.00, 0.7 },
			{ 0.66, 0.42, 0.66, -0.70, 0.30, -0.80, -0.45, 1.24, 1.02, 0.02, 0.2 },
		}),
		hind = track({
			{ 0.09, 0.80, 0.25, 0.45, 0.25, -0.95, 0.10, 1.00, 0.95, 0.00, 0 },
			{ 0.18, 0.80, -0.65, 0.15, -0.60, -0.80, 0.10, 1.05, 0.95, -0.02, 0 },
			{ 0.31, 0.92, -0.05, 0.50, 0.10, -1.00, 0.10, 1.12, 1.08, 0.02, 0.1 },
			{ 0.39, 0.95, -0.10, 0.45, 0.08, -1.00, 0.10, 1.15, 1.10, 0.00, 0.2 },
			{ 0.45, 0.80, -0.30, -0.55, 0.00, -1.00, 0.25, 1.15, 1.02, 0.02, 0.6 },
			{ 0.49, 0.18, -0.35, -0.95, 0.02, -0.95, 0.35, 1.12, 0.95, 0.00, 0.6 },
			{ 0.57, 0.16, -0.35, -0.95, 0.02, -0.95, 0.35, 1.10, 0.95, 0.00, 0.3 },
			{ 0.66, 0.32, -0.32, -0.90, 0.04, -0.95, 0.30, 1.05, 0.98, 0.02, 0 },
		}),
		backAt = 0.64,
		beats = { { at = 0.47, kind = "clap" } },
	},

	Nightdive = {
		fore = track({
			{ 0.08, 0.70, 0.60, 0.75, 0.60, -0.60, 0.50, 1.05, 1.00, 0.00, 0.2 },
			{ 0.17, 0.48, 0.18, 1.00, 0.40, -0.90, 0.20, 1.18, 0.75, 0.02, 0.7 }, -- swept back, flat out
			{ 0.31, 1.00, 0.28, 0.15, 0.15, -0.75, 0.65, 1.28, 1.00, 0.00, 1 },
			{ 0.40, 0.28, 0.12, -1.00, 0.85, -0.55, 0.00, 1.40, 1.00, 0.00, 1 }, -- both sides cut in
			{ 0.47, -0.28, 0.02, -1.00, 0.85, -0.50, -0.30, 1.32, 1.00, 0.02, 0.7 },
			{ 0.58, 0.40, 0.25, -0.75, 0.65, -0.70, -0.10, 1.12, 1.00, 0.03, 0.15 },
		}),
		hind = track({
			{ 0.10, 0.80, 0.00, 0.70, 0.20, -0.95, 0.30, 1.00, 1.00, 0.00, 0 },
			{ 0.19, 0.35, -0.12, 1.00, 0.10, -1.00, 0.10, 1.12, 0.75, 0.02, 0.4 },
			{ 0.33, 0.98, -0.20, 0.20, 0.00, -0.85, 0.55, 1.15, 1.00, 0.00, 0.6 },
			{ 0.42, 0.42, -0.32, -0.95, 0.60, -0.80, 0.20, 1.18, 1.00, 0.00, 0.6 },
			{ 0.49, 0.08, -0.34, -1.00, 0.65, -0.80, 0.10, 1.12, 1.00, 0.02, 0.4 },
			{ 0.59, 0.50, -0.25, -0.60, 0.40, -0.90, 0.10, 1.04, 1.00, 0.02, 0 },
		}),
		backAt = 0.56,
		beats = { { at = 0.38, kind = "gust" } },
	},

	Updraft = {
		fore = track({
			{ 0.08, 0.80, -0.55, 0.35, 0.10, -0.90, 0.40, 1.05, 0.95, 0.00, 0.3 },
			{ 0.15, 0.70, -0.40, -0.80, 0.50, -0.85, -0.10, 1.20, 1.00, 0.03, 0.9 },
			{ 0.22, 0.60, 0.45, -0.85, 0.45, -0.90, -0.25, 1.32, 1.04, 0.02, 1 },
			{ 0.30, 0.65, 0.95, -0.30, 0.65, -0.65, -0.25, 1.25, 1.06, 0.00, 0.6 },
			{ 0.40, 0.88, 0.62, 0.30, 0.60, -0.75, 0.15, 1.10, 1.05, 0.00, 0.2 },
		}),
		hind = track({
			{ 0.10, 0.80, -0.65, 0.20, -0.30, -0.95, 0.15, 1.00, 0.95, 0.00, 0 },
			{ 0.17, 0.70, -0.60, -0.60, 0.00, -1.00, 0.15, 1.08, 1.00, 0.02, 0.4 },
			{ 0.24, 0.70, -0.10, -0.80, 0.20, -1.00, 0.10, 1.15, 1.02, 0.02, 0.6 },
			{ 0.32, 0.85, 0.15, -0.20, 0.20, -1.00, 0.10, 1.10, 1.05, 0.00, 0.3 },
			{ 0.40, 0.90, -0.05, 0.40, 0.10, -1.00, 0.10, 1.02, 1.04, 0.00, 0 },
		}),
		backAt = 0.4,
		beats = { { at = 0.19, kind = "gust" } },
	},

	Cinderfall = {
		fore = track({
			{ 0.08, 0.62, 0.92, 0.40, 0.80, -0.50, 0.30, 1.15, 1.05, 0.00, 0.3 },
			{ 0.16, 0.62, 0.88, -0.30, 0.65, -0.70, 0.00, 1.30, 1.05, 0.02, 0.9 },
			{ 0.24, 0.50, -0.10, -0.95, 0.50, -0.80, -0.35, 1.40, 1.02, 0.03, 1 },
			{ 0.32, 0.58, -0.48, -0.78, 0.45, -0.80, -0.35, 1.30, 1.00, 0.03, 0.6 },
			{ 0.44, 0.85, 0.10, -0.20, 0.45, -0.88, 0.05, 1.10, 1.00, 0.02, 0.1 },
		}),
		hind = track({
			{ 0.10, 0.85, 0.15, 0.40, 0.20, -1.00, 0.10, 1.05, 1.05, 0.00, 0.1 },
			{ 0.18, 0.80, 0.00, -0.50, 0.10, -1.00, 0.10, 1.12, 1.03, 0.02, 0.5 },
			{ 0.26, 0.55, -0.48, -0.80, 0.00, -0.95, 0.30, 1.15, 1.00, 0.03, 0.6 },
			{ 0.44, 0.88, -0.12, 0.25, 0.10, -1.00, 0.10, 1.02, 1.00, 0.00, 0 },
		}),
		backAt = 0.42,
		beats = { { at = 0.23, kind = "clap" } },
	},
} :: { [string]: Flight }

return M
