--!strict
--[[
	How each kagune devours someone who is down (rules: Downed). Pure data, client looks only.
	Every kagune drives one arm into the body, then a second one, and drains it as light. What it
	does with that is its own:

	  Marrow       the right arm, then the left, and both lift the body off the ground
	  Myriad       three tails, one after another, that wind into one drill
	  Lantern      the right wings fold over the body, then the left: a cocoon that burns
	  Bellwether   right fist, left fist, and the serpent comes round and snaps shut
	  Stormline    kneels, forearm blade by forearm blade, and lets the charge run through
	  Executioner  a stab, all the way out, a deeper one, and the tail pumps
	  Aristocrat   two quick thrusts and a slow last one
	  Omen         the wing as a lance, up again, and down as a shroud

	The way the limbs go is in each form's own Moves (and Flight, BLADES, BITES, OmenStrikes), the
	bodies in DevourPoses, under the same name (Kits: Feast). Here: how far from the chest the eater
	stands, and what lands when. Keep it free of blood, biting into flesh and wet sounds.

	`at` is in seconds from the moment the kagune is out; the last beat pulls loose, just before
	Downed.DEVOUR_TIME. `kind`:
	  stab   the first ones: a hit, a jolt through the body
	  deep   the one that goes all the way in. The draining starts here
	  pulse  a swallow of light
	  pull   out again
]]

export type Layer = {
	clip: string,
	vol: number, -- the level it really reaches
	lo: number, -- pitch
	hi: number,
	after: number?, -- loudest this long after the beat (before it, if negative)
	stop: number?, -- seconds heard
}
export type Beat = { at: number, kind: "stab" | "deep" | "pulse" | "pull", side: string?, cue: { Layer } }
export type Feast = {
	stand: number, -- studs from the chest
	lift: { from: number, to: number, height: number }?, -- the body leaves the ground
	color: Color3, -- of the light that leaves the body
	beats: { Beat },
	hum: number, -- pitch of the rising note under the draining
}

local M = {}

-- { id, seconds until it is heard, until it is loudest, how loud that is }. Pro Sound Effects, free
-- on the Creator Store; measured for MyriadSounds and KaguneVoices. flare is the Lantern Moth's own
M.Clips = {
	chop = { { 9116482367, 0.082, 0.096, 0.48 }, { 9116484222, 0.078, 0.083, 0.5 }, { 9116484665, 0.083, 0.108, 0.51 } },
	stab = { { 9125619646, 0.059, 0.079, 0.71 }, { 9125619589, 0.066, 0.067, 0.62 }, { 9125619609, 0.1, 0.101, 0.57 } },
	thud = { { 9116488391, 0.217, 0.241, 0.32 }, { 9116488784, 0.218, 0.243, 0.33 }, { 9116488632, 0.218, 0.242, 0.33 } },
	deep = { { 9125484367, 0.022, 0.107, 0.78 }, { 9125484743, 0.019, 0.172, 0.77 } },
	sonic = { { 9120769331, 0.255, 0.303, 0.95 } },
	rock = { { 9118613208, 0.105, 0.113, 0.74 }, { 9118612665, 0.103, 0.14, 0.77 }, { 9118612306, 0.105, 0.113, 0.77 } },
	debris = { { 9125869505, 0.002, 0.401, 0.39 }, { 9125869797, 0.002, 0.019, 0.35 } },
	clack = { { 9113542363, 0.102, 0.156, 0.52 }, { 9113542208, 0.086, 0.138, 0.82 }, { 9113738454, 0.088, 0.105, 0.57 } },
	crackle = { { 9113542694, 0.057, 0.701, 0.6 }, { 9113543052, 0.06, 0.497, 0.81 } },
	whip = { { 9126229255, 0.086, 0.191, 0.52 }, { 9126229488, 0.113, 0.235, 0.6 }, { 9126229409, 0.154, 0.234, 0.52 } },
	sweep = { { 9120629728, 0.162, 0.394, 0.77 } },
	bigwing = { { 9120776877, 0.134, 0.246, 0.71 }, { 9120771434, 0.101, 0.212, 0.7 }, { 9120772449, 0.104, 0.203, 1 } },
	coat = { { 9114884567, 0.988, 1.214, 0.78 } },
	shing = { { 9113450908, 0.171, 0.213, 0.27 }, { 9113450910, 0.167, 0.399, 0.33 } },
	edge = { { 9126013292, 0.127, 0.147, 0.57 }, { 9126014013, 0.143, 0.169, 0.66 }, { 9126014020, 0.066, 0.082, 0.68 } },
	shield = { { 9119072660, 0.002, 0.003, 1 }, { 9119072674, 0.002, 0.003, 1 } },
	zap = { { 9116275998, 0.05, 0.12, 0.7 }, { 9116279560, 0.05, 0.12, 0.7 } },
	flare = { { 104235765288348, 0.02, 0.15, 0.7 } },
} :: { [string]: { { number } } }
M.HUM = 9114353261 -- the rising note

local function l(clip: string, vol: number, lo: number, hi: number, after: number?, stop: number?): Layer
	return { clip = clip, vol = vol, lo = lo, hi = hi, after = after, stop = stop }
end
local function join(a: { Layer }, b: { Layer }): { Layer }
	local out = table.clone(a)
	table.move(b, 1, #b, #out + 1, out)
	return out
end

-- under every kagune: the weight of it. Each adds its own voice on top
local STAB = { l("whip", 0.4, 0.72, 0.82, -0.05), l("stab", 0.8, 0.78, 0.88), l("chop", 0.6, 0.7, 0.8), l("thud", 0.95, 0.74, 0.84, 0.02), l("deep", 0.5, 1.05, 1.15, 0.03, 0.7) }
local DEEP = {
	l("whip", 0.5, 0.6, 0.68, -0.05), l("stab", 0.9, 0.62, 0.7), l("chop", 0.75, 0.58, 0.66), l("rock", 0.7, 0.62, 0.7, 0.02),
	l("thud", 1.2, 0.58, 0.66, 0.02), l("deep", 0.85, 0.8, 0.88, 0.04, 1.4), l("debris", 0.2, 0.8, 0.9, 0.12, 0.7),
}
local PULSE = { l("thud", 0.6, 0.5, 0.56) }
local PULL = { l("sweep", 0.6, 0.9, 1, -0.02), l("sonic", 0.8, 0.8, 0.86), l("deep", 1, 0.62, 0.68, 0.05, 1.8), l("thud", 1, 0.6, 0.68, 0.03), l("bigwing", 0.5, 0.7, 0.8, 0.02) }

type Voice = { stab: { Layer }, deep: { Layer }, pulse: { Layer }, pull: { Layer } }
type Mark = { any } -- { at, kind, side }
local function beats(voice: Voice, marks: { Mark }): { Beat }
	local under = { stab = STAB, deep = DEEP, pulse = PULSE, pull = PULL } :: any
	local out: { Beat } = {}
	for i, m in marks do
		out[i] = { at = m[1], kind = m[2], side = m[3], cue = join(under[m[2]], (voice :: any)[m[2]]) }
	end
	return out
end

M.Feasts = {
	FeastMarrow = {
		stand = 7,
		lift = { from = 0.8, to = 1.15, height = 2.6 },
		color = Color3.fromRGB(255, 46, 62),
		hum = 1,
		beats = beats({
			stab = { l("clack", 0.5, 0.66, 0.74) },
			deep = { l("clack", 0.7, 0.5, 0.58), l("sonic", 0.5, 0.7, 0.76) },
			pulse = { l("clack", 0.12, 0.5, 0.6) },
			pull = { l("clack", 0.5, 0.6, 0.7) },
		}, { { 0.3, "stab", "R" }, { 0.65, "deep", "L" }, { 0.92, "pulse" }, { 1.1, "pulse" }, { 1.24, "pulse" }, { 1.36, "pulse" }, { 1.5, "pull" } }),
	},
	FeastMyriad = {
		stand = 7,
		color = Color3.fromRGB(190, 90, 255),
		hum = 1.25,
		beats = beats({
			stab = { l("clack", 0.7, 1, 1.15), l("clack", 0.4, 1.2, 1.35, 0.05) },
			deep = { l("clack", 0.8, 0.8, 0.9), l("crackle", 0.6, 1.1, 1.2, 0.4, 0.9), l("rock", 0.5, 0.9, 1, 0.1) },
			pulse = { l("clack", 0.45, 1.2, 1.4), l("rock", 0.3, 1.1, 1.3) }, -- the drill turning
			pull = { l("clack", 0.7, 0.9, 1), l("crackle", 0.4, 1.2, 1.3, 0.1, 0.5) },
		}, { { 0.26, "stab", "R" }, { 0.44, "stab", "L" }, { 0.64, "deep", "Low" }, { 0.86, "pulse" }, { 0.98, "pulse" }, { 1.1, "pulse" }, { 1.21, "pulse" }, { 1.31, "pulse" }, { 1.4, "pulse" }, { 1.5, "pull" } }),
	},
	FeastLantern = {
		stand = 5.4,
		color = Color3.fromRGB(255, 150, 60),
		hum = 0.8,
		beats = beats({
			stab = { l("bigwing", 0.9, 0.8, 0.9), l("flare", 0.7, 0.9, 1, 0.05) },
			deep = { l("bigwing", 1, 0.6, 0.68), l("flare", 1, 0.65, 0.72, 0.05) },
			pulse = { l("crackle", 0.3, 0.8, 1, 0.05, 0.3) },
			pull = { l("flare", 1.1, 0.8, 0.9, 0.03), l("bigwing", 0.8, 0.55, 0.6) },
		}, { { 0.32, "stab", "R" }, { 0.68, "deep", "L" }, { 0.95, "pulse" }, { 1.15, "pulse" }, { 1.32, "pulse" }, { 1.48, "pull" } }),
	},
	FeastBellwether = {
		stand = 4.6,
		color = Color3.fromRGB(255, 110, 40),
		hum = 0.65,
		beats = beats({
			stab = { l("shield", 0.3, 0.4, 0.44), l("rock", 0.8, 0.6, 0.68) }, -- struck like a bell
			deep = { l("shield", 0.35, 0.3, 0.33), l("clack", 0.9, 0.44, 0.5), l("sonic", 0.6, 0.62, 0.68) },
			pulse = { l("rock", 0.25, 0.5, 0.56) },
			pull = { l("shield", 0.3, 0.26, 0.28), l("rock", 0.7, 0.5, 0.56) },
		}, { { 0.34, "stab", "R" }, { 0.68, "stab", "L" }, { 1.06, "deep", "Low" }, { 1.22, "pulse" }, { 1.36, "pulse" }, { 1.5, "pull" } }),
	},
	FeastStormline = {
		stand = 3.4,
		color = Color3.fromRGB(110, 255, 214),
		hum = 1.6,
		beats = beats({
			stab = { l("edge", 0.6, 1.1, 1.2, -0.03), l("zap", 0.7, 1.1, 1.25, 0.03) },
			deep = { l("edge", 0.6, 0.9, 1, -0.03), l("zap", 1, 0.8, 0.9, 0.04), l("sonic", 0.6, 0.95, 1.05) },
			pulse = { l("zap", 0.55, 1.2, 1.5) },
			pull = { l("zap", 1.2, 0.62, 0.7, 0.03), l("crackle", 0.4, 1.3, 1.5, 0.1, 0.5) },
		}, { { 0.26, "stab", "R" }, { 0.54, "deep", "L" }, { 0.8, "pulse" }, { 0.95, "pulse" }, { 1.09, "pulse" }, { 1.21, "pulse" }, { 1.32, "pulse" }, { 1.46, "pull" } }),
	},
	FeastExecutioner = {
		stand = 5.2,
		color = Color3.fromRGB(255, 46, 62),
		hum = 0.72,
		beats = beats({
			stab = { l("rock", 0.6, 0.8, 0.9), l("clack", 0.5, 0.56, 0.62) },
			deep = { l("clack", 0.7, 0.42, 0.48), l("sonic", 0.7, 0.6, 0.66) },
			pulse = { l("rock", 0.4, 0.46, 0.52), l("clack", 0.3, 0.46, 0.54, 0.03) }, -- plate over plate
			pull = { l("clack", 0.6, 0.5, 0.56), l("rock", 0.5, 0.6, 0.7) },
		}, { { 0.28, "stab", "R" }, { 0.72, "deep", "R" }, { 0.94, "pulse" }, { 1.12, "pulse" }, { 1.3, "pulse" }, { 1.5, "pull" } }),
	},
	FeastAristocrat = {
		stand = 5,
		color = Color3.fromRGB(226, 220, 255),
		hum = 1.4,
		beats = beats({
			stab = { l("edge", 0.9, 1, 1.08, -0.03), l("shing", 0.3, 0.9, 1, 0.04) },
			deep = { l("edge", 0.8, 0.8, 0.86, -0.04), l("shing", 0.45, 0.6, 0.66, 0.05) },
			pulse = { l("shing", 0.08, 1.2, 1.3, 0, 0.3) },
			pull = { l("shing", 0.5, 1, 1.05, 0.04), l("edge", 0.9, 0.9, 0.96) },
		}, { { 0.24, "stab", "R" }, { 0.52, "stab", "R" }, { 0.9, "deep", "R" }, { 1.12, "pulse" }, { 1.3, "pulse" }, { 1.48, "pull" } }),
	},
	FeastOmen = {
		stand = 5.4,
		color = Color3.fromRGB(196, 190, 214),
		hum = 0.55,
		beats = beats({
			stab = { l("clack", 0.6, 0.44, 0.5), l("coat", 0.5, 0.7, 0.76, -0.03) },
			deep = { l("coat", 0.9, 0.5, 0.55), l("bigwing", 0.9, 0.46, 0.5), l("sonic", 0.6, 0.5, 0.55) },
			pulse = { l("thud", 0.5, 0.42, 0.46, 0.14) }, -- a second, later beat: a heart
			pull = { l("coat", 0.9, 0.62, 0.68), l("bigwing", 0.9, 0.5, 0.56) },
		}, { { 0.3, "stab", "R" }, { 0.7, "deep", "R" }, { 0.96, "pulse" }, { 1.18, "pulse" }, { 1.36, "pulse" }, { 1.5, "pull" } }),
	},
} :: { [string]: Feast }

return M
