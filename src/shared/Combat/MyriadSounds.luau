--!strict
--[[
	How Myriad sounds, and how every kagune's hits sound (Hits). Pure data plus the
	timing maths; Controllers/CombatController/MyriadAudio plays it.

	Every sound is built the way film foley is: several recordings of real things
	stacked on one moment. A hit is meat being chopped, plus bone cracking, plus a dull
	body thud. A swing is a whip, plus the push of air behind it, plus the armour
	plates ticking against each other.

	Clips are Pro Sound Effects recordings, free on the Creator Store. Their timings
	were measured from the audio itself: `on` is where the sound starts (most files
	open with about 0.1 s of silence), `peak` is its loudest instant and `amp` how loud
	that instant is. That is what lets a layer say "be loudest at 0.2 s", the frame the
	blades land.
]]

export type Take = { id: number, on: number, peak: number, amp: number }
export type Layer = {
	clip: string, -- a key of Clips; one take is picked at random
	vol: number, -- loudness of its peak, 1 = full scale
	pitch: { number }, -- playback speed range
	peakAt: number?, -- seconds into the cue at which it is loudest, or
	from: number?, -- seconds into the cue at which it starts
	skip: number?, -- seconds of the clip to jump past
	stop: number?, -- seconds it may play before it fades out
	tail: string?, -- the arm it travels with: "R", "L" or "Low"; otherwise the body
	detail: boolean?, -- too fine to hear from far away
}

local M = {}

local function take(id: number, on: number, peak: number, amp: number): Take
	return { id = id, on = on, peak = peak, amp = amp }
end

M.Clips = {
	-- air
	whip = { take(9126229255, 0.086, 0.191, 0.52), take(9126229488, 0.113, 0.235, 0.6), take(9126229409, 0.154, 0.234, 0.52) },
	sweep = { take(9120629728, 0.162, 0.394, 0.77), take(9120629739, 0.397, 0.619, 0.39) },
	push = { take(9120728815, 0.097, 0.12, 0.68), take(9120729007, 0.088, 0.139, 0.41), take(9120728883, 0.106, 0.122, 0.56), take(9120729339, 0.095, 0.111, 0.59) },
	flick = { take(9120627691, 0.012, 0.079, 0.63), take(9120629501, 0.117, 0.192, 0.5) },
	spin = { take(9125959352, 0.097, 0.293, 0.54), take(9125959472, 0.243, 0.493, 0.44) },
	-- armour plates and bone
	clack = { take(9113542363, 0.102, 0.156, 0.52), take(9113542208, 0.086, 0.138, 0.82), take(9113738454, 0.088, 0.105, 0.57), take(9113541546, 0.154, 0.188, 0.53), take(9113542098, 0.083, 0.084, 0.48), take(9113542109, 0.107, 0.11, 0.42) },
	ripple = { take(9113542386, 0.104, 0.513, 0.53), take(9113538757, 0.046, 0.248, 0.43), take(9113540932, 0.103, 0.277, 0.51), take(9113542554, 0.04, 0.169, 0.52), take(9113542557, 0.046, 0.17, 0.59), take(9113544113, 0.091, 0.175, 0.49) },
	crackle = { take(9113542694, 0.057, 0.701, 0.6), take(9113543052, 0.06, 0.497, 0.81) },
	crack = { take(9113546532, 0.031, 0.046, 0.67), take(9113540587, 0.044, 0.098, 0.36), take(9113546474, 0.019, 0.12, 0.34) },
	shell = { take(9120490790, 0.185, 0.19, 0.26) },
	creak = { take(9125405369, 0.157, 0.875, 0.38), take(9125407481, 0.179, 0.753, 0.52) },
	strain = { take(9125405388, 0.237, 1.041, 0.6) },
	-- flesh
	chop = { take(9116482367, 0.082, 0.096, 0.48), take(9116484222, 0.078, 0.083, 0.5), take(9116484665, 0.083, 0.108, 0.51), take(9116481543, 0.084, 0.092, 0.51), take(9116484667, 0.069, 0.072, 0.52), take(9116482861, 0.085, 0.087, 0.54) },
	hack = { take(9116485127, 0.106, 0.169, 0.99), take(9116485130, 0.117, 0.19, 0.97) },
	stab = { take(9125619646, 0.059, 0.079, 0.71), take(9113511790, 0.004, 0.01, 0.93), take(9125619589, 0.066, 0.067, 0.62), take(9125619609, 0.1, 0.101, 0.57) },
	gut = { take(9113484620, 0.036, 0.043, 0.57), take(9113513536, 0.022, 0.054, 0.3) },
	-- the weight of a hit: a dense blow, a punch, a body taking it (rings for 0.2 s), a body
	-- thrown down
	impact = { take(71854224710325, 0, 0.016, 1) },
	punch = { take(9117969687, 0.022, 0.038, 1), take(9113525487, 0.105, 0.148, 0.8), take(9113525391, 0.098, 0.112, 0.66), take(9113525643, 0.104, 0.109, 0.64) },
	thud = { take(9116488391, 0.217, 0.241, 0.32), take(9116488784, 0.218, 0.243, 0.33), take(9116488632, 0.218, 0.242, 0.33), take(9116488438, 0.216, 0.24, 0.27), take(9116488191, 0.217, 0.242, 0.33), take(9116487032, 0.186, 0.221, 0.29) },
	thrown = { take(9113481033, 0.471, 0.568, 1), take(9113482129, 1.067, 1.105, 1), take(9113482032, 1.227, 1.287, 1) },
	-- and the wet of it: a sharp smack, then a squelch
	smack = { take(9113511610, 0.003, 0.006, 0.72), take(9113510976, 0.003, 0.005, 0.76), take(9113510991, 0.002, 0.007, 0.77), take(9113511933, 0.003, 0.016, 0.73) },
	squelch = { take(9119229504, 0.327, 0.34, 1), take(9119228387, 0.548, 0.57, 1), take(9114616147, 0.014, 0.017, 0.56), take(9114616114, 0.012, 0.014, 0.56) },
	skull = { take(9113509723, 0.029, 0.03, 0.55), take(9113510005, 0.002, 0.004, 0.53), take(9113510003, 0.003, 0.006, 0.55), take(9113510153, 0.003, 0.005, 0.56) },
	splat = { take(9114741337, 0.557, 0.591, 0.68), take(9114741339, 0.584, 0.64, 0.6) },
	slime = { take(9119990452, 0.128, 0.165, 0.54), take(9119990528, 0.337, 0.394, 0.31) },
	gurgle = { take(9113607285, 0.55, 0.586, 0.71), take(9113607683, 0.075, 0.128, 0.51) },
	gristle = { take(9119560180, 0.2, 0.21, 0.32), take(9119559515, 0.405, 0.623, 0.31), take(9119558965, 0.077, 0.711, 0.26) },
	-- road
	rock = { take(9118613208, 0.105, 0.113, 0.74), take(9118612665, 0.103, 0.14, 0.77), take(9118612306, 0.105, 0.113, 0.77) },
	grind = { take(9118617328, 0.073, 0.234, 0.97) },
	dirt = { take(9118598469, 0.003, 0.005, 1), take(9118598279, 0.003, 0.005, 0.92), take(9118598729, 0.004, 0.009, 1), take(9118597462, 0.008, 0.011, 0.72) },
	rumble = { take(9114222038, 0.399, 1.179, 0.25) },
	-- lightning
	zap = { take(9116279560, 0.02, 0.05, 0.6), take(9116279339, 0.02, 0.05, 0.6), take(9116276288, 0.02, 0.05, 0.6), take(9116275293, 0.02, 0.05, 0.6) },
	sizzle = { take(9116276051, 0.02, 0.1, 0.6), take(9116275992, 0.02, 0.1, 0.6), take(9116275998, 0.02, 0.1, 0.6) },
	debris = { take(9125869505, 0.002, 0.401, 0.39), take(9125869797, 0.002, 0.019, 0.35) },
} :: { [string]: { Take } }

-- One stab of Drumbeat, landing `at` seconds in.
local function stab(at: number, tail: string, vol: number, pitch: number): { Layer }
	return {
		{ clip = "flick", vol = 0.34 * vol, pitch = { pitch, pitch * 1.08 }, peakAt = at - 0.03, stop = 0.08, tail = tail },
		{ clip = "push", vol = 0.3 * vol, pitch = { 1.1, 1.2 }, peakAt = at - 0.02, tail = tail },
		{ clip = "clack", vol = 0.16 * vol, pitch = { 0.9, 1.05 }, peakAt = at, tail = tail, detail = true },
	}
end

local function join(lists: { { Layer } }): { Layer }
	local all: { Layer } = {}
	for _, list in lists do
		for _, layer in list do
			table.insert(all, layer)
		end
	end
	return all
end

-- One gauntlet swung round (Bellwether).
local function ramSwing(tail: string): { Layer }
	return {
		{ clip = "creak", vol = 0.22, pitch = { 1.05, 1.15 }, from = 0, skip = 0.25, stop = 0.3, tail = tail },
		{ clip = "sweep", vol = 0.38, pitch = { 0.86, 0.94 }, peakAt = 0.33, tail = tail },
		{ clip = "push", vol = 0.36, pitch = { 0.72, 0.8 }, peakAt = 0.34, tail = tail },
		{ clip = "clack", vol = 0.16, pitch = { 0.6, 0.68 }, peakAt = 0.39, detail = true },
	}
end

-- One cut of a Stormline blade, at its fastest `at` seconds in: thin air, and a spark.
local function arcCut(at: number, blade: string, vol: number): { Layer }
	return {
		{ clip = "flick", vol = 0.34 * vol, pitch = { 1.08, 1.2 }, peakAt = at - 0.02, tail = blade },
		{ clip = "whip", vol = 0.24 * vol, pitch = { 1.2, 1.32 }, peakAt = at, tail = blade },
		{ clip = "push", vol = 0.2 * vol, pitch = { 1.15, 1.25 }, peakAt = at, tail = blade },
		{ clip = "zap", vol = 0.13 * vol, pitch = { 1.25, 1.45 }, peakAt = at, stop = 0.2, tail = blade },
	}
end

-- Heard whether or not anything is hit. Times are the move's own (see MyriadMoves).
M.Moves = {
	Shear = {
		{ clip = "ripple", vol = 0.15, pitch = { 0.95, 1.1 }, from = 0, stop = 0.4, detail = true },
		{ clip = "whip", vol = 0.2, pitch = { 1, 1.08 }, peakAt = 0.15, tail = "R" },
		{ clip = "whip", vol = 0.18, pitch = { 0.88, 0.96 }, peakAt = 0.18, tail = "L" },
		{ clip = "push", vol = 0.25, pitch = { 1, 1.1 }, peakAt = 0.16 },
		-- the two blades scrape past each other
		{ clip = "clack", vol = 0.24, pitch = { 0.8, 0.9 }, peakAt = 0.2 },
	},
	Undertow = {
		{ clip = "ripple", vol = 0.13, pitch = { 0.85, 0.95 }, from = 0, stop = 0.4, detail = true },
		{ clip = "sweep", vol = 0.42, pitch = { 1.25, 1.35 }, peakAt = 0.17, tail = "Low" },
		-- the plates drag along the road
		{ clip = "grind", vol = 0.2, pitch = { 0.85, 0.95 }, peakAt = 0.19, stop = 0.34, tail = "Low" },
	},
	Drumbeat = join({ stab(0.17, "R", 0.9, 1.1), stab(0.27, "L", 0.95, 1.02), stab(0.37, "Low", 1.15, 0.9) }),
	Auger = {
		-- three tails twist tight...
		{ clip = "creak", vol = 0.26, pitch = { 1.25, 1.35 }, from = 0.02, skip = 0.2, stop = 0.3, tail = "R" },
		{ clip = "crackle", vol = 0.24, pitch = { 1.3, 1.4 }, from = 0.04, stop = 0.34, tail = "R" },
		-- ...and are driven through
		{ clip = "sweep", vol = 0.42, pitch = { 0.92, 1 }, peakAt = 0.33, tail = "R" },
		{ clip = "push", vol = 0.42, pitch = { 0.75, 0.85 }, peakAt = 0.34 },
		{ clip = "spin", vol = 0.25, pitch = { 1.3, 1.4 }, peakAt = 0.3, stop = 0.6 },
		{ clip = "rock", vol = 0.42, pitch = { 0.9, 1 }, peakAt = 0.37, stop = 1.1 },
		{ clip = "debris", vol = 0.12, pitch = { 0.95, 1.1 }, from = 0.45, detail = true },
	},
	Burrow = {
		{ clip = "ripple", vol = 0.18, pitch = { 0.85, 0.95 }, from = 0, stop = 0.4, detail = true },
		{ clip = "sweep", vol = 0.36, pitch = { 1.1, 1.2 }, peakAt = 0.24 },
		-- two tails punch through the road, then the third
		{ clip = "dirt", vol = 0.5, pitch = { 0.7, 0.78 }, peakAt = 0.28 },
		{ clip = "rock", vol = 0.36, pitch = { 1.15, 1.25 }, peakAt = 0.29, stop = 0.45 },
		{ clip = "dirt", vol = 0.36, pitch = { 0.82, 0.9 }, peakAt = 0.32, tail = "Low" },
	},
	Carapace = {
		{ clip = "push", vol = 0.25, pitch = { 1.1, 1.2 }, peakAt = 0.06 },
		{ clip = "crackle", vol = 0.3, pitch = { 1.2, 1.3 }, from = 0, stop = 0.75 },
		{ clip = "clack", vol = 0.38, pitch = { 0.68, 0.75 }, peakAt = 0.12 }, -- it locks shut
		{ clip = "gut", vol = 0.25, pitch = { 0.8, 0.9 }, peakAt = 0.13 },
		{ clip = "strain", vol = 0.13, pitch = { 0.75, 0.8 }, from = 0.15, skip = 0.2, stop = 0.9, detail = true },
	},
	-- Bellwether: weight first. Bone groans as a fist is hauled back, then a deep push of air
	Toll = ramSwing("R"),
	Peal = ramSwing("L"),
	Maw = {
		{ clip = "creak", vol = 0.22, pitch = { 0.95, 1.05 }, from = 0, skip = 0.25, stop = 0.28 }, -- the arms open
		{ clip = "push", vol = 0.4, pitch = { 0.78, 0.86 }, peakAt = 0.32 },
		{ clip = "skull", vol = 0.34, pitch = { 0.6, 0.68 }, peakAt = 0.35 }, -- and the fists ring together
		{ clip = "clack", vol = 0.36, pitch = { 0.7, 0.78 }, peakAt = 0.35 },
	},
	Knell = {
		{ clip = "strain", vol = 0.26, pitch = { 0.8, 0.88 }, from = 0, skip = 0.3, stop = 0.56 },
		{ clip = "crackle", vol = 0.2, pitch = { 0.8, 0.9 }, from = 0.02, stop = 0.52, detail = true },
		{ clip = "sweep", vol = 0.45, pitch = { 0.72, 0.8 }, peakAt = 0.58 },
		{ clip = "push", vol = 0.45, pitch = { 0.62, 0.7 }, peakAt = 0.59 },
		{ clip = "rock", vol = 0.6, pitch = { 0.74, 0.82 }, peakAt = 0.63, stop = 1.4 },
		{ clip = "skull", vol = 0.35, pitch = { 0.55, 0.62 }, peakAt = 0.63 }, -- the two fists ring together
		{ clip = "debris", vol = 0.16, pitch = { 0.85, 0.95 }, from = 0.72, detail = true },
	},
	Stampede = {
		{ clip = "creak", vol = 0.24, pitch = { 1, 1.1 }, from = 0, skip = 0.2, stop = 0.32 },
		{ clip = "dirt", vol = 0.45, pitch = { 0.6, 0.68 }, peakAt = 0.3 }, -- three strides
		{ clip = "dirt", vol = 0.4, pitch = { 0.66, 0.74 }, peakAt = 0.42 },
		{ clip = "dirt", vol = 0.45, pitch = { 0.62, 0.7 }, peakAt = 0.54 },
		{ clip = "rumble", vol = 0.35, pitch = { 1.2, 1.3 }, from = 0.12, skip = 0.6, stop = 0.57 },
		{ clip = "push", vol = 0.48, pitch = { 0.65, 0.72 }, peakAt = 0.61 },
		{ clip = "rock", vol = 0.45, pitch = { 0.8, 0.88 }, peakAt = 0.65, stop = 1.2 },
	},
	Devour = {
		{ clip = "slime", vol = 0.26, pitch = { 0.72, 0.8 }, from = 0.04, stop = 0.34, tail = "Low", detail = true },
		{ clip = "ripple", vol = 0.2, pitch = { 1.1, 1.2 }, from = 0.06, stop = 0.4, tail = "Low" }, -- the crest rattles past
		{ clip = "whip", vol = 0.34, pitch = { 0.72, 0.8 }, peakAt = 0.38, tail = "Low" },
		{ clip = "clack", vol = 0.46, pitch = { 0.7, 0.78 }, peakAt = 0.43, tail = "Low" },
		{ clip = "gristle", vol = 0.2, pitch = { 0.8, 0.9 }, from = 0.48, stop = 0.35, tail = "Low", detail = true },
	},
	-- Stormline: quick and thin, with a snap of current in every swing
	Jolt = arcCut(0.12, "RF", 0.9),
	Rake = arcCut(0.12, "LE", 1),
	Cyclone = join({ arcCut(0.17, "RL", 1.15), {
		{ clip = "spin", vol = 0.22, pitch = { 1.25, 1.35 }, peakAt = 0.18, stop = 0.4 },
	} }),
	Thunderclap = join({ arcCut(0.27, "RL", 1.3), {
		{ clip = "spin", vol = 0.26, pitch = { 1.1, 1.2 }, peakAt = 0.18, stop = 0.35 },
		{ clip = "sizzle", vol = 0.34, pitch = { 0.8, 0.9 }, peakAt = 0.31, stop = 0.7 },
		{ clip = "rock", vol = 0.38, pitch = { 0.9, 1 }, peakAt = 0.31, stop = 0.9 },
	} }),
	Skyhook = arcCut(0.16, "RL", 1.2),
	Groundstrike = join({ arcCut(0.19, "RF", 1.1), {
		{ clip = "sizzle", vol = 0.26, pitch = { 0.85, 0.95 }, peakAt = 0.23, stop = 0.5 },
	} }),
	Surge = join({ arcCut(0.31, "RF", 1.1), arcCut(0.33, "LF", 1), {
		{ clip = "sizzle", vol = 0.26, pitch = { 1.1, 1.2 }, from = 0.04, stop = 0.36 },
		{ clip = "push", vol = 0.4, pitch = { 0.8, 0.9 }, peakAt = 0.1 },
	} }),
	Tempest = join({ arcCut(0.2, "RL", 0.9), arcCut(0.33, "LL", 0.9), arcCut(0.46, "RL", 0.9), arcCut(0.6, "LL", 1.1), {
		{ clip = "spin", vol = 0.3, pitch = { 0.95, 1.05 }, peakAt = 0.34, stop = 0.8 },
		{ clip = "sizzle", vol = 0.16, pitch = { 1, 1.1 }, from = 0.14, stop = 0.55 },
	} }),
	Bristle = {
		{ clip = "crack", vol = 0.5, pitch = { 0.8, 0.88 }, peakAt = 0.03 },
		{ clip = "whip", vol = 0.25, pitch = { 0.8, 0.88 }, peakAt = 0.12 },
		{ clip = "push", vol = 0.4, pitch = { 0.8, 0.9 }, peakAt = 0.12 },
		{ clip = "rock", vol = 0.45, pitch = { 0.85, 0.92 }, peakAt = 0.14, stop = 1.2 },
		{ clip = "debris", vol = 0.12, pitch = { 0.9, 1 }, from = 0.3, detail = true },
	},
} :: { [string]: { Layer } }

-- At the body that was hit, for every kagune. 0 is the contact frame. A hit is a smack
-- and a punch together, a thud that rings on under them for 0.2 s, then a squelch: drop
-- the last two and it sounds dry.
type Edge = { clip: string, vol: number, pitch: { number } }

-- `weight` is how hard it lands, and also how deep. `edge` is what the arm is made of.
local function light(weight: number, edge: Edge): { Layer }
	local deep = 1.12 - 0.14 * weight
	return {
		{ clip = "impact", vol = 0.36 * weight, pitch = { 0.88 * deep, 0.96 * deep }, peakAt = 0.016 },
		{ clip = "smack", vol = 0.3 * weight, pitch = { 0.92 * deep, 1.04 * deep }, peakAt = 0.01 },
		{ clip = "punch", vol = 0.62 * weight, pitch = { 0.94 * deep, 1.02 * deep }, peakAt = 0.014 },
		{ clip = "thud", vol = 0.8 * weight, pitch = { 0.84 * deep, 0.92 * deep }, peakAt = 0.028 },
		{ clip = edge.clip, vol = edge.vol * weight, pitch = edge.pitch, peakAt = 0.012 },
		{ clip = "crack", vol = 0.16 * weight, pitch = { 0.95, 1.1 }, peakAt = 0.03, stop = 0.25 },
		{ clip = "squelch", vol = 0.42 * weight, pitch = { 0.95, 1.12 }, peakAt = 0.06, stop = 0.4 },
		{ clip = "slime", vol = 0.12, pitch = { 0.95, 1.1 }, from = 0.1, stop = 0.4, detail = true },
	}
end

-- One of several quick hits: the same, cut short so they stay apart.
local function quick(edge: Edge): { Layer }
	return {
		{ clip = "impact", vol = 0.26, pitch = { 1.02, 1.12 }, peakAt = 0.014, stop = 0.08 },
		{ clip = "smack", vol = 0.28, pitch = { 1, 1.14 }, peakAt = 0.01 },
		{ clip = "punch", vol = 0.48, pitch = { 1.04, 1.14 }, peakAt = 0.012 },
		{ clip = "thud", vol = 0.55, pitch = { 0.95, 1.05 }, peakAt = 0.022, stop = 0.1 },
		{ clip = edge.clip, vol = edge.vol * 0.9, pitch = edge.pitch, peakAt = 0.012 },
		{ clip = "squelch", vol = 0.2, pitch = { 1.1, 1.25 }, peakAt = 0.04, stop = 0.16, detail = true },
	}
end

-- Run through: more blade and tearing, less fist.
local function pierce(edge: Edge): { Layer }
	return {
		{ clip = "impact", vol = 0.32, pitch = { 0.8, 0.88 }, peakAt = 0.018 },
		{ clip = "hack", vol = 0.46, pitch = { 0.98, 1.08 }, peakAt = 0.014 },
		{ clip = "punch", vol = 0.5, pitch = { 0.84, 0.92 }, peakAt = 0.014 },
		{ clip = "thud", vol = 0.78, pitch = { 0.74, 0.82 }, peakAt = 0.03 },
		{ clip = edge.clip, vol = edge.vol, pitch = edge.pitch, peakAt = 0.012 },
		{ clip = "crack", vol = 0.26, pitch = { 0.9, 1 }, peakAt = 0.03, stop = 0.35 },
		{ clip = "squelch", vol = 0.42, pitch = { 0.84, 0.94 }, peakAt = 0.07, stop = 0.5 },
		{ clip = "gristle", vol = 0.2, pitch = { 0.9, 1 }, from = 0.12, stop = 0.5, detail = true },
	}
end

local HEAVY: { Layer } = {
	{ clip = "impact", vol = 0.36, pitch = { 0.7, 0.76 }, peakAt = 0.02 },
	{ clip = "smack", vol = 0.3, pitch = { 0.78, 0.86 }, peakAt = 0.01 },
	{ clip = "punch", vol = 0.62, pitch = { 0.74, 0.8 }, peakAt = 0.014 },
	{ clip = "thrown", vol = 0.62, pitch = { 0.82, 0.9 }, peakAt = 0.025, stop = 0.7 },
	{ clip = "thud", vol = 0.8, pitch = { 0.64, 0.7 }, peakAt = 0.035 },
	{ clip = "hack", vol = 0.36, pitch = { 0.85, 0.93 }, peakAt = 0.015 },
	{ clip = "skull", vol = 0.24, pitch = { 0.8, 0.9 }, peakAt = 0.015 },
	{ clip = "crack", vol = 0.36, pitch = { 0.8, 0.9 }, peakAt = 0.045, stop = 0.5 },
	{ clip = "squelch", vol = 0.42, pitch = { 0.76, 0.86 }, peakAt = 0.08, stop = 0.6 },
	{ clip = "splat", vol = 0.26, pitch = { 0.85, 0.95 }, from = 0.12, stop = 1, detail = true },
}

local TENDRIL: Edge = { clip = "chop", vol = 0.34, pitch = { 0.92, 1.04 } } -- Marrow: meat on meat
local PLATE: Edge = { clip = "clack", vol = 0.26, pitch = { 0.85, 1 } } -- Myriad: bone armour
local HORN: Edge = { clip = "skull", vol = 0.3, pitch = { 0.66, 0.76 } } -- Bellwether: a fist of horn
local ARC: Edge = { clip = "zap", vol = 0.3, pitch = { 0.95, 1.12 } } -- Stormline: current through the cut
local WING: Edge = { clip = "stab", vol = 0.36, pitch = { 1, 1.12 } } -- Lantern Moth: a slice

M.Hits = {
	-- Marrow. Each hit of a chain lands harder than the one before.
	Lash1 = light(0.88, TENDRIL),
	Lash2 = light(0.96, TENDRIL),
	Lash3 = light(1.08, TENDRIL),
	Lash4 = HEAVY,
	Skewer = pierce(TENDRIL),
	Uproot = light(1.12, TENDRIL),
	Hammerfall = HEAVY,
	-- Myriad
	Shear = light(0.9, PLATE),
	Undertow = light(1, PLATE),
	Drumbeat = quick(PLATE),
	Auger = HEAVY,
	Breach = light(1.12, PLATE),
	Collapse = HEAVY,
	Burrow = HEAVY,
	Bristle = HEAVY,
	-- Lantern Moth
	Wingcut = light(0.88, WING),
	Pirouette = quick(WING),
	Scalestorm = quick(WING),
	LastLight = HEAVY,
	Nightdive = pierce(WING),
	Updraft = light(1.12, WING),
	Cinderfall = HEAVY,
	-- Bellwether
	Toll = light(1.12, HORN),
	Peal = light(1.18, HORN),
	Maw = light(1.24, HORN),
	Knell = HEAVY,
	Upheave = light(1.2, HORN),
	Felling = HEAVY,
	Stampede = HEAVY,
	Devour = pierce(HORN),
	-- Stormline: light, but every one of them snaps
	Jolt = light(0.78, ARC),
	Rake = light(0.84, ARC),
	Cyclone = light(1, ARC),
	Thunderclap = join({ HEAVY, { { clip = "zap", vol = 0.42, pitch = { 0.8, 0.9 }, peakAt = 0.012 } } }),
	Skyhook = light(1.05, ARC),
	Groundstrike = join({ HEAVY, { { clip = "zap", vol = 0.36, pitch = { 0.8, 0.9 }, peakAt = 0.012 } } }),
	Surge = pierce(ARC),
	Tempest = quick(ARC),
	-- a hit landing on the closed shell
	Guarded = {
		{ clip = "clack", vol = 0.55, pitch = { 0.6, 0.68 }, peakAt = 0.01 },
		{ clip = "skull", vol = 0.4, pitch = { 0.6, 0.7 }, peakAt = 0.01 },
		{ clip = "gut", vol = 0.4, pitch = { 0.75, 0.85 }, peakAt = 0.01 },
		{ clip = "shell", vol = 0.2, pitch = { 0.85, 1 }, peakAt = 0.03, detail = true },
	},
	-- the hit that breaks a block open
	Broken = {
		{ clip = "crack", vol = 0.6, pitch = { 0.7, 0.78 }, peakAt = 0.02 },
		{ clip = "skull", vol = 0.45, pitch = { 0.6, 0.68 }, peakAt = 0.01 },
		{ clip = "push", vol = 0.35, pitch = { 0.75, 0.85 }, peakAt = 0.05 },
		{ clip = "crackle", vol = 0.3, pitch = { 0.85, 1 }, from = 0.05, stop = 0.8 },
	},
} :: { [string]: { Layer } }

-- Burrow under the road: `Tunnel` runs along the crack, `Erupt` is the jaw coming up,
-- with 0.07 s as its loudest instant.
M.Tunnel = {
	{ clip = "rumble", vol = 0.42, pitch = { 0.9, 1 }, from = 0, skip = 0.55, stop = 0.42 },
	{ clip = "crackle", vol = 0.12, pitch = { 0.7, 0.8 }, from = 0.02, stop = 0.4, detail = true },
} :: { Layer }
M.Erupt = {
	{ clip = "rock", vol = 0.62, pitch = { 0.85, 0.92 }, peakAt = 0.05, stop = 1.6 },
	{ clip = "dirt", vol = 0.4, pitch = { 0.6, 0.66 }, peakAt = 0.05 },
	{ clip = "push", vol = 0.45, pitch = { 0.8, 0.9 }, peakAt = 0.06 },
	{ clip = "clack", vol = 0.42, pitch = { 0.62, 0.7 }, peakAt = 0.08 }, -- the jaw snaps shut
	{ clip = "debris", vol = 0.16, pitch = { 0.9, 1 }, from = 0.25, detail = true },
} :: { Layer }

-- The pull-out, one cue per beat of the growth (see Fx.grow for the events).
M.Grow = {
	-- the back swells before anything shows
	swell = {
		{ clip = "gurgle", vol = 0.34, pitch = { 0.6, 0.68 }, from = 0.02, stop = 0.5 },
		{ clip = "gristle", vol = 0.45, pitch = { 0.75, 0.85 }, from = 0, stop = 0.55 },
		{ clip = "strain", vol = 0.2, pitch = { 0.65, 0.7 }, from = 0, stop = 0.6, detail = true },
	},
	-- one arm breaks the skin and slides out
	tear = {
		{ clip = "stab", vol = 0.45, pitch = { 0.62, 0.72 }, peakAt = 0.015 },
		{ clip = "crack", vol = 0.48, pitch = { 0.75, 0.88 }, peakAt = 0.03, stop = 0.4 },
		{ clip = "splat", vol = 0.28, pitch = { 0.8, 0.95 }, from = 0.03, stop = 0.6 },
		-- it comes in three heaves, each one stretching wet flesh
		{ clip = "slime", vol = 0.24, pitch = { 0.8, 0.9 }, peakAt = 0.16, stop = 0.3, detail = true },
		{ clip = "gristle", vol = 0.36, pitch = { 0.85, 1 }, from = 0.4, stop = 0.5 },
		{ clip = "slime", vol = 0.3, pitch = { 0.7, 0.8 }, peakAt = 0.48, stop = 0.4 },
		{ clip = "slime", vol = 0.24, pitch = { 0.62, 0.7 }, peakAt = 0.79, stop = 0.4, detail = true },
	},
	-- its plates and blades flick open from root to tip
	spread = {
		{ clip = "crackle", vol = 0.3, pitch = { 1.05, 1.25 }, from = 0, stop = 0.8 },
		{ clip = "ripple", vol = 0.16, pitch = { 1.15, 1.3 }, from = 0.25, stop = 0.6, detail = true },
	},
	-- attacking from cold: straight out, no build-up (all three arms at once, so quiet)
	quick = {
		{ clip = "stab", vol = 0.17, pitch = { 0.75, 0.85 }, peakAt = 0.015 },
		{ clip = "crack", vol = 0.16, pitch = { 0.95, 1.05 }, peakAt = 0.03, stop = 0.3 },
	},
	retract = {
		{ clip = "ripple", vol = 0.32, pitch = { 0.95, 1.1 }, from = 0, stop = 0.5 },
		{ clip = "slime", vol = 0.32, pitch = { 0.75, 0.85 }, from = 0.12, stop = 0.6 },
		{ clip = "gristle", vol = 0.32, pitch = { 0.8, 0.9 }, from = 0.3, stop = 0.45 },
		{ clip = "gut", vol = 0.32, pitch = { 0.7, 0.8 }, peakAt = 0.9 }, -- the back closes
	},
} :: { [string]: { Layer } }

-- After a move, if no other follows: the plates fold back down.
M.Settle = {
	default = {
		{ clip = "ripple", vol = 0.09, pitch = { 0.85, 1 }, from = 0, stop = 0.45, tail = "R", detail = true },
		{ clip = "clack", vol = 0.06, pitch = { 0.85, 1 }, from = 0.12, tail = "L", detail = true },
	},
	-- the shell opening again when nothing hit it
	Carapace = {
		{ clip = "ripple", vol = 0.26, pitch = { 1, 1.12 }, from = 0, stop = 0.5 },
		{ clip = "push", vol = 0.15, pitch = { 1, 1.1 }, peakAt = 0.12 },
		{ clip = "clack", vol = 0.16, pitch = { 0.8, 0.9 }, from = 0.16, detail = true },
	},
} :: { [string]: { Layer } }

-- On top of the hit that kills.
M.Kill = {
	{ clip = "crack", vol = 0.45, pitch = { 0.66, 0.74 }, from = 0.05, stop = 0.6 },
	{ clip = "gristle", vol = 0.35, pitch = { 0.7, 0.8 }, from = 0.1, stop = 0.7 },
	{ clip = "splat", vol = 0.3, pitch = { 0.72, 0.82 }, from = 0.16, stop = 1.2 },
} :: { Layer }

-- Standing still with the arms out: one of these every few seconds, barely there.
M.Idle = {
	{ { clip = "ripple", vol = 0.05, pitch = { 0.75, 0.95 }, from = 0, stop = 0.5, detail = true } },
	{ { clip = "clack", vol = 0.045, pitch = { 0.8, 1 }, from = 0, detail = true } },
	{ { clip = "creak", vol = 0.045, pitch = { 0.7, 0.8 }, from = 0, skip = 0.2, stop = 0.7, detail = true } },
	{ { clip = "slime", vol = 0.05, pitch = { 0.65, 0.75 }, from = 0, stop = 0.7, detail = true } },
} :: { { Layer } }

--- When to start a layer, and where in its clip, so that it peaks (or starts) on
--- time at this speed. A swing too short for the whole run-up joins it part way.
function M.schedule(layer: Layer, clip: Take, speed: number): (number, number)
	local offset = math.max(clip.on - 0.01, 0) + (layer.skip or 0)
	if not layer.peakAt then
		return layer.from or 0, offset
	end
	local wait = layer.peakAt - (clip.peak - offset) / speed
	if wait < 0 then
		offset -= wait * speed
		wait = 0
	end
	return wait, offset
end

return M
