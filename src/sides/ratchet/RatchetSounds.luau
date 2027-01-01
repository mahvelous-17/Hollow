--[[
	A copy to read, not a script to run: what the shared Combat/KaguneVoices (Studio only) holds for Ratchet.
	Every clip is a real recording by Pro Sound Effects, free on the Creator Store and played by its id.
	A take is { id, where it begins, its loudest moment, how loud that is }, seconds into the file.
	A() puts a layer's loudest moment at a time, S() starts it then; the numbers after the time are volume and pitch.
]]

-- in M.Clips
	-- Ratchet: iron, chain, saws and air tools. Heavy things, so most are played below their own pitch
	raBar = { { 9116904685, 0.043, 0.064, 0.245 }, { 9116904242, 0.029, 0.075, 0.226 }, { 9116904947, 0.035, 0.064, 0.249 }, { 9116904577, 0.043, 0.08, 0.15 }, { 9116904231, 0.045, 0.083, 0.176 } }, -- an iron tube swung
	raShing = { { 9119076916, 0.128, 0.216, 0.635 }, { 9119076600, 0.096, 0.224, 0.836 }, { 9119076918, 0.067, 0.171, 0.84 }, { 9119076917, 0.099, 0.195, 0.853 } }, -- a large blade drawn along metal
	raVent = { { 9113051158, 0.005, 0.02, 0.62 }, { 9113050965, 0.003, 0.018, 0.62 }, { 9113050770, 0.003, 0.018, 0.6 }, { 9113051164, 0.005, 0.02, 0.64 }, { 9113050696, 0.003, 0.02, 0.6 }, { 9113051048, 0.003, 0.02, 0.59 } }, -- an air bolt gun
	raSteam = { { 9119623101, 0.059, 0.083, 0.85 }, { 9119623593, 0.04, 0.069, 0.87 }, { 9119622670, 0.067, 0.131, 0.86 }, { 9119622871, 0.077, 0.16, 0.88 }, { 9119623306, 0.059, 0.067, 0.87 } }, -- a steam piston
	raLatch = { { 9116728376, 0.011, 0.03, 0.4 }, { 9116728377, 0.008, 0.029, 0.39 }, { 9116722779, 0.008, 0.016, 0.47 } }, -- a steel latch thrown
	raClunk = { { 9118240078, 0.15, 0.184, 0.31 }, { 9118242144, 0.2, 0.232, 0.32 } }, -- a big machine part dropping home
	raIron = { { 9116673678, 0.005, 0.019, 1 }, { 9116673944, 0.01, 0.021, 1 }, { 9116673771, 0.003, 0.016, 1 } }, -- heavy metal struck
	raGate = { { 9116632786, 0.037, 0.059, 0.93 }, { 9116632772, 0.037, 0.053, 0.76 } }, -- a metal gate slammed
	raHammer = { { 9116679195, 0.104, 0.149, 0.44 }, { 9125669515, 0.003, 0.029, 0.5 }, { 9125669267, 0.003, 0.008, 0.48 } }, -- a railroad hammer on steel
	raAxe = { { 9113225986, 0.035, 0.08, 0.72 }, { 9113225979, 0.019, 0.03, 0.73 }, { 9113225985, 0.053, 0.07, 0.73 }, { 9113225734, 0.075, 0.11, 0.72 }, { 9113225735, 0.029, 0.05, 0.72 }, { 9113225726, 0.021, 0.04, 0.72 } }, -- a giant axe into boards
	raRoad = { { 9113225476, 0.003, 0.019, 1 }, { 9113225486, 0.003, 0.006, 1 }, { 9113225187, 0.003, 0.008, 1 }, { 9113225488, 0.003, 0.016, 1 } }, -- and into concrete
	raWreck = { { 9116546593, 0.163, 0.19, 0.52 }, { 9116546968, 0.163, 0.19, 0.57 }, { 9116547037, 0.163, 0.19, 0.52 } }, -- a great crash of metal
	raCut = { { 9116333519, 0.7, 0.712, 0.69 }, { 9116333375, 0.65, 0.661, 0.75 }, { 9116333605, 0.715, 0.739, 0.69 }, { 9116334387, 0.44, 0.456, 0.56 } }, -- a machete through something wet
	raSaw = { { 9113764695, 0.208, 0.283, 0.125 }, { 9113764906, 0.437, 0.5, 0.142 } }, -- a chainsaw given the throttle
	raRev = { { 9113764906, 1.68, 1.896, 0.142 } },
	raBlade = { { 9113811816, 0.168, 0.267, 0.37 }, { 9113811840, 0.08, 0.3, 0.23 } }, -- a saw blade passing
	raGong = { { 9113809762, 0.27, 0.283, 0.23 }, { 9113809897, 0.587, 0.637, 0.41 }, { 9113809880, 0.415, 0.424, 0.35 } }, -- a saw blade struck and left to ring
	raWinch = { { 9126234500, 0.152, 0.2, 0.81 } }, -- a hand winch
	raRatchet = { { 9118047781, 0.096, 0.12, 0.59 }, { 9118045838, 0.16, 0.171, 0.51 }, { 9118046124, 0.208, 0.23, 0.52 } },
	raChain = { { 9113763407, 0.109, 0.408, 1 }, { 9113763639, 0.091, 0.243, 0.93 } },

-- in M.Tail: seconds heard after the loudest moment
	raBar = 0.08, raShing = 0.26, raVent = 0.36, raSteam = 0.42, raLatch = 0.36, raClunk = 0.2, raIron = 0.5, raGate = 0.32, raHammer = 0.15, raAxe = 0.42, raRoad = 0.58, raCut = 0.3, raBlade = 0.2,

-- --------------------------------------------------------------- Ratchet
-- nine studs of iron. What is heard is the weight: cloth and chain as he hauls it back, one cough of the pipes, a low
-- broad rush of air, then the thing it meets. The steel itself only rings when it meets steel.
local function raSwing(hit: number, pitch: number, vol: number): Cue
	return {
		A("raVent", hit - 0.15, 0.17 * vol, 0.84 * pitch, 0.96 * pitch, { tip = true, stop = 0.3 }),
		A("raBar", hit - 0.016, 0.52 * vol, 0.7 * pitch, 0.8 * pitch, { tip = true }),
		A("broad", hit - 0.01, 0.34 * vol, 0.64 * pitch, 0.74 * pitch, { tip = true }),
		A("bat", hit - 0.014, 0.3 * vol, 0.68 * pitch, 0.78 * pitch),
		A("push", hit - 0.022, 0.34 * vol, 0.72 * pitch, 0.82 * pitch),
		A("raShing", hit + 0.004, 0.1 * vol, 0.78 * pitch, 0.92 * pitch, { tip = true, fine = true, chance = 0.7 }),
	}
end
local function raHaul(hit: number, pitch: number, vol: number): Cue
	return vary(raSwing(hit, pitch, vol), 1, 1, {
		A("robe", hit - 0.27, 0.17, 0.8, 0.92),
		S("raChain", math.max(hit - 0.38, 0), 0.18, 0.8, 0.94, { skip = 0.12, stop = 0.34, out = 0.16, fine = true }),
		S("raWinch", math.max(hit - 0.36, 0), 0.13, 0.74, 0.86, { stop = 0.2, out = 0.08, fine = true, chance = 0.6 }),
	})
end
local function saw(from: number, long: number, vol: number, pitch: number): Layer
	return S("raSaw", from, vol, pitch * 0.95, pitch * 1.05, { stop = long, out = math.min(0.14, long * 0.5), fade = 0.02 })
end
--- The point of it goes into the road.
local function raGround(at: number, pitch: number, vol: number): Cue
	return {
		A("raRoad", at, 0.42 * vol, 0.84 * pitch, 0.96 * pitch, { tip = true, stop = 0.5, out = 0.25 }),
		A("rock", at + 0.01, 0.36 * vol, 0.7 * pitch, 0.8 * pitch, { tip = true }),
		A("debris", at + 0.03, 0.2 * vol, 0.9, 1.04, { stop = 0.7, out = 0.35 }),
	}
end
local raHit: Cue = {
	A("raAxe", 0.004, 0.62, 0.9, 1.02),
	A("raCut", 0.006, 0.42, 0.82, 0.94),
	A("chop", 0.01, 0.34, 0.8, 0.9),
	A("meat", 0.014, 0.3, 0.82, 0.94),
	A("raHammer", 0.005, 0.09, 0.66, 0.78, { stop = 0.16, out = 0.1 }),
	A("thud", 0.022, 0.42, 0.84, 0.94),
}
local raDeep: Cue = vary(raHit, 0.92, 1.1, { A("raIron", 0.008, 0.2, 0.6, 0.7, { stop = 0.35, out = 0.2 }), A("squelch", 0.06, 0.22, 0.82, 0.94, { stop = 0.35 }) })
local raHeavy: Cue = {
	A("raRoad", 0.004, 0.5, 0.78, 0.88, { stop = 0.8, out = 0.4 }),
	A("raAxe", 0.006, 0.72, 0.74, 0.84),
	A("raCut", 0.01, 0.4, 0.7, 0.8),
	A("raIron", 0.008, 0.3, 0.56, 0.64, { stop = 0.6, out = 0.35 }),
	A("rock", 0.02, 0.4, 0.68, 0.76),
	A("thud", 0.03, 0.6, 0.72, 0.8),
	A("raWreck", 0.02, 0.14, 0.66, 0.74, { stop = 0.9, out = 0.5 }),
	A("debris", 0.1, 0.24, 0.9, 1.02, { stop = 0.8, out = 0.4 }),
}
for id, cue in {
	Notch = vary(raHaul(0.4, 1, 1), 1, 1, raGround(0.475, 1.06, 0.45)),
	Backspin = vary(raHaul(0.4, 1.04, 1.05), 1, 1, { A("raBlade", 0.39, 0.16, 0.6, 0.7, { tip = true, fine = true }) }),
	Crank = raHaul(0.43, 0.94, 1.12),
	Deadfall = vary(raHaul(0.72, 0.88, 1.3), 1, 1, raGround(0.73, 0.94, 0.9)),
	Jackup = raSwing(0.24, 1.1, 0.95), Piledrive = raSwing(0.25, 0.92, 1.2),
	Drive = vary(raSwing(0.27, 1.14, 0.85), 1, 1, { A("raVent", 0.2, 0.4, 0.8, 0.9), saw(0.22, 0.42, 0.34, 1.04), A("raBlade", 0.34, 0.16, 0.66, 0.74, { tip = true }) }),
	Brace = { S("raChain", 0, 0.12, 0.9, 1.02, { stop = 0.3, out = 0.15 }), A("raClunk", 0.07, 0.34, 1.02, 1.12), A("push", 0.03, 0.2, 0.9, 0.98), A("raBar", 0.58, 0.22, 0.8, 0.9) },
	-- the winch runs, the motor is given everything, and then it comes down
	Overwind = vary(raSwing(0.46, 0.86, 1.3), 1, 1, { S("raWinch", 0, 0.14, 1.24, 1.36, { stop = 0.3, out = 0.1 }), saw(0.06, 0.42, 0.4, 1.06), A("raVent", 0.39, 0.4, 0.66, 0.74), A("raSteam", 0.5, 0.2, 0.7, 0.8, { stop = 0.5, out = 0.3 }), raGround(0.475, 0.9, 1)[1], raGround(0.475, 0.9, 1)[3] }),
	Redline = {
		A("raClunk", 0.06, 0.4, 0.86, 0.94), S("raSaw", 0.1, 0.36, 0.96, 1.02, { stop = 0.5, out = 0.2, fade = 0.03 }), S("raRev", 0.42, 0.42, 0.92, 0.98, { stop = 0.85, out = 0.45, fade = 0.04 }),
		A("raVent", 0.41, 0.5, 0.62, 0.7), A("raSteam", 0.44, 0.36, 0.7, 0.8, { stop = 0.9, out = 0.5 }), A("thud", 0.42, 0.5, 0.7, 0.78), A("raIron", 0.41, 0.2, 0.54, 0.6, { stop = 0.7, out = 0.4 }),
	},
} :: { [string]: Cue } do
	M.Moves[id] = cue
end
for id, cue in {
	Notch = raDeep, Backspin = vary(raDeep, 1.05, 1), Crank = vary(raDeep, 0.92, 1.1), Jackup = vary(raHit, 1.04, 1.02),
	Drive = { A("raCut", 0.004, 0.52, 0.94, 1.06), A("stab", 0.008, 0.46, 0.84, 0.94), A("meat", 0.012, 0.42, 0.84, 0.94), A("raAxe", 0.008, 0.56, 1, 1.1), saw(0.01, 0.2, 0.34, 0.9) },
	Deadfall = raHeavy, Piledrive = vary(raHeavy, 1.06, 0.92),
	Overwind = vary(raHeavy, 0.94, 0.88, { A("raVent", 0.02, 0.44, 0.6, 0.68), A("raGong", 0.008, 0.2, 0.6, 0.68, { stop = 1.1, out = 0.7 }), A("deep", 0.03, 0.2, 0.9, 1, { stop = 0.6, out = 0.3 }) }),
} :: { [string]: Cue } do
	M.Hits[id] = cue
end

-- in M.Forms.Ratchet
		-- the drum on the screen (GearBar), heard only by its owner: a steel latch for every tooth, a heavy part for the last
		tooth = { A("raLatch", 0.012, 0.3, 0.96, 1.04), S("raRatchet", 0, 0.24, 0.9, 1, { stop = 0.14, out = 0.06 }) },
		wound = { A("raLatch", 0.012, 0.26, 0.86, 0.92), A("raClunk", 0.03, 0.42, 0.9, 0.98), A("raGong", 0.034, 0.12, 0.9, 1, { stop = 0.9, out = 0.6 }) },
		slip = { S("raRatchet", 0, 0.7, 0.72, 0.8, { stop = 0.5, out = 0.2 }) },
		spent = { S("raRatchet", 0, 0.8, 1.16, 1.28, { stop = 0.6, out = 0.2 }) },
		full = { A("raClunk", 0.03, 0.4, 0.84, 0.92), A("raVent", 0.05, 0.2, 0.7, 0.8) },
		-- the claw lets go and the weight comes off his back; then the five fangs slam out one behind another
		swell = { A("robe", 0.16, 0.2, 0.9, 1), S("raChain", 0.2, 0.12, 0.84, 0.96, { stop = 0.4, out = 0.2 }), A("raClunk", 0.31, 0.38, 0.88, 0.96), A("push", 0.6, 0.28, 0.78, 0.86), A("raBar", 0.62, 0.36, 0.7, 0.8, { tip = true }), A("raShing", 0.6, 0.08, 0.84, 0.94, { tip = true }) },
		spread = {
			A("raLatch", 0.02, 0.22, 0.96, 1.06), A("raLatch", 0.08, 0.24, 0.92, 1.02), A("raLatch", 0.14, 0.26, 0.88, 0.98), A("raLatch", 0.2, 0.29, 0.84, 0.94), A("raClunk", 0.265, 0.44, 0.84, 0.92),
			A("raShing", 0.3, 0.12, 0.76, 0.84, { tip = true }), A("raVent", 0.29, 0.26, 0.76, 0.86), A("raSteam", 0.34, 0.1, 0.8, 0.9),
		},
		retract = { A("raLatch", 0.07, 0.18, 0.86, 0.94), A("raLatch", 0.15, 0.18, 0.82, 0.9), A("raLatch", 0.24, 0.2, 0.78, 0.86), A("robe", 0.5, 0.18, 0.9, 1), A("raClunk", 0.62, 0.36, 0.84, 0.92), S("raChain", 0.62, 0.07, 0.86, 0.96, { stop = 0.35, out = 0.2, fine = true }) },
		quick = { A("raClunk", 0.04, 0.3, 1.02, 1.1), A("raLatch", 0.1, 0.28, 0.86, 0.94), A("raBar", 0.1, 0.24, 0.9, 1) },
		guard = { A("raGate", 0.003, 0.3, 0.76, 0.88, { stop = 0.35, out = 0.2 }), A("raIron", 0.005, 0.26, 0.7, 0.8, { stop = 0.35, out = 0.2 }), A("raHammer", 0.006, 0.12, 0.72, 0.84, { stop = 0.2, out = 0.1 }), A("thud", 0.02, 0.42, 0.9, 1) },
		parry = { A("raHammer", 0.003, 0.4, 0.84, 0.94, { stop = 0.5, out = 0.3 }), A("raGate", 0.004, 0.42, 0.9, 1), A("raIron", 0.006, 0.3, 0.84, 0.94, { stop = 0.4, out = 0.25 }), A("raGong", 0.006, 0.24, 0.94, 1.06, { stop = 0.9, out = 0.6 }), A("raLatch", 0.13, 0.24, 0.94, 1.02), S("raChain", 0.05, 0.1, 0.94, 1.04, { stop = 0.4, out = 0.2, fine = true }) },
		broken = { A("raIron", 0.004, 0.5, 0.62, 0.7), A("raGate", 0.006, 0.34, 0.66, 0.74), A("raWreck", 0.02, 0.26, 0.84, 0.92, { stop = 0.8, out = 0.4 }), A("thud", 0.03, 0.6, 0.74, 0.82), S("raChain", 0.1, 0.18, 0.76, 0.86, { stop = 0.6, out = 0.3 }) },
		block = { S("raChain", 0.02, 0.09, 0.94, 1.04, { stop = 0.3, out = 0.15, fine = true }), A("raClunk", 0.09, 0.26, 1.02, 1.1), A("push", 0.06, 0.14, 0.9, 1) },
		unblock = { A("raBar", 0.14, 0.14, 0.8, 0.9), A("robe", 0.1, 0.12, 0.96, 1.06) },
		idle = {
			{ S("raChain", 0, 0.03, 0.84, 0.98, { fine = true, tip = true, stop = 0.5, out = 0.25 }) },
			{ A("raLatch", 0.02, 0.03, 0.74, 0.84, { tip = true, fine = true }) },
			{ A("robe", 0.1, 0.06, 0.86, 1, { fine = true }) },
		},
