--!strict
--[[
	The sounds of the interface. Every one is made of real recordings by Pro Sound Effects, free on the
	Creator Store and played by their ids: glass that clinks, knocks on wood and marble, turned pages, ice
	that cracks, a bell tree, gongs, electric arcs and a low boom. They are laid over each other, as film
	sound is, and each layer has a few takes, so that nothing ticks like a clock.
	Sound.play("Press"), Sound.play("Hover", 0.5, 1.2) for quieter and higher.
]]
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Sound = {}

-- a take: its id, where in the file it begins to be heard, and how loud it is there (PlaybackLoudness)
type Take = { number }
local CLIPS: { [string]: { Take } } = {
	clink = { { 9114596112, 0.13, 115 }, { 9114597147, 0.04, 100 }, { 9114596712, 0.07, 189 }, { 9114596664, 0.03, 176 } }, -- two glasses
	tick = { { 9119717523, 0, 157 }, { 9120094547, 0.01, 60 } }, -- a small switch
	knock = { { 9125654847, 0, 179 } }, -- a knuckle on a table of marble and wood
	beam = { { 9126267420, 0, 179 }, { 9126267607, 0, 249 }, { 9120885468, 0, 263 } }, -- a heavy beam, struck
	page = { { 9118835414, 0.66, 94 }, { 9118836375, 0.03, 62 } }, -- a stiff page
	cloth = { { 9113824230, 0.3, 49 }, { 9113823418, 0.27, 76 } },
	latch = { { 9125921369, 1.47, 245 } },
	bells = { { 9119447936, 0.56, 45 } }, -- a hand drawn along a bell tree
	bellsDown = { { 9119448154, 1.8, 76 } },
	gong = { { 9114630421, 0, 151 } }, -- with a long trail
	gongBig = { { 9125585534, 0, 299 } },
	fork = { { 9120288772, 0.1, 263 }, { 9120288183, 0.1, 473 } }, -- a tuning fork
	glass = { { 9114591567, 0.02, 217 }, { 9114592117, 0.3, 218 } }, -- a pane that breaks
	ice = { { 9114858583, 0.08, 408 } }, -- a block of ice that cracks
	iceDeep = { { 9114858583, 0.55, 408 } },
	arc = { { 9116275998, 0.08, 285 }, { 9116272374, 0.12, 269 } }, -- electricity across a gap
	spark = { { 9116279339, 0, 85 }, { 9116274227, 0, 91 } },
	boom = { { 9120769331, 0.12, 850 } }, -- wind, and a low blow
	tank = { { 9116892199, 0.3, 239 } }, -- a steel tank, deep
	breath = { { 9120736182, 1.95, 268 } }, -- air drawn in, loudest at the end
	air = { { 9120057375, 1.2, 60 } }, -- a slow, wide breath of air with a long echo
	chord = { { 9116419823, 0.9, 45 } }, -- a soft tone that swells
}

-- a layer: the clip, its volume, its pitch, and when it starts, how long it is heard and how long it takes to go
type Layer = { clip: string, vol: number, pitch: number, at: number, long: number, out: number }
local function L(clip: string, vol: number, pitch: number?, at: number?, long: number?, out: number?): Layer
	return { clip = clip, vol = vol, pitch = pitch or 1, at = at or 0, long = long or 1, out = out or 0.15 }
end

local CUES: { [string]: { Layer } } = {
	Hover = { L("knock", 0.05, 1.7, 0, 0.06, 0.05), L("tick", 0.03, 1.3, 0, 0.05, 0.03) },
	Press = { L("beam", 0.2, 1.35, 0, 0.14, 0.1), L("tick", 0.14, 0.8, 0, 0.1, 0.05) },
	Prompt = { L("knock", 0.12, 1.15, 0, 0.12, 0.1) },
	Page = { L("page", 0.3, 1, 0, 0.45, 0.2), L("cloth", 0.1, 1.05, 0.02, 0.3, 0.1) },
	Node = { L("clink", 0.16, 0.86, 0, 0.5, 0.3), L("knock", 0.14, 1.1, 0, 0.12, 0.08) },
	Open = { L("cloth", 0.2, 0.9, 0, 0.35, 0.1), L("boom", 0.16, 1.1, 0.04, 0.7, 0.6), L("beam", 0.18, 0.7, 0.1, 0.25, 0.15) },
	Close = { L("cloth", 0.16, 1, 0, 0.3, 0.1), L("beam", 0.24, 0.85, 0.12, 0.25, 0.15) },
	Wear = { L("cloth", 0.26, 0.9, 0, 0.35, 0.1), L("latch", 0.2, 0.86, 0.24, 0.3, 0.1), L("beam", 0.24, 0.72, 0.26, 0.3, 0.2), L("tank", 0.1, 1.1, 0.26, 0.5, 0.6) },
	Grow = { L("ice", 0.12, 1.15, 0, 0.5, 0.35), L("clink", 0.07, 0.75, 0.05, 0.5, 0.3) },
	Ready = { L("fork", 0.08, 1, 0, 0.7, 0.6) },
	Full = { L("gong", 0.18, 1.1, 0, 0.9, 1.1), L("beam", 0.24, 0.7, 0, 0.3, 0.15) },
	Banner = { L("gongBig", 0.2, 0.74, 0, 1.5, 1.4), L("tank", 0.14, 0.8, 0, 1, 1), L("beam", 0.3, 0.62, 0, 0.35, 0.2) },
	Strike = { L("tank", 0.22, 1, 0, 0.5, 0.7), L("beam", 0.34, 0.74, 0, 0.3, 0.2), L("glass", 0.1, 0.84, 0, 0.5, 0.3) },
	Fail = { L("beam", 0.3, 0.58, 0, 0.25, 0.15), L("beam", 0.2, 0.52, 0.11, 0.25, 0.15) },

	-- the skill tree. It stands in a very large and silent place, so these have a long echo (see FAR)
	TreeOpen = { L("boom", 0.2, 0.7, 0, 1.1, 1.4), L("air", 0.2, 0.72, 0.05, 3, 1.6), L("chord", 0.16, 0.75, 0.3, 3.4, 2), L("bells", 0.06, 0.8, 0.7, 1.1, 0.9) },
	TreeClose = { L("breath", 0.16, 1.2, 0, 0.45, 0.06), L("air", 0.12, 1.1, 0.1, 0.8, 1), L("knock", 0.16, 0.6, 0.42, 0.2, 0.1) },
	Swap = { L("breath", 0.1, 1.9, 0, 0.26, 0.05), L("air", 0.18, 1.15, 0.2, 0.9, 1), L("ice", 0.06, 1.1, 0.26, 0.55, 0.4) },
	-- the light runs to the skill, and everything near it is drawn in
	Charge = { L("arc", 0.06, 0.95, 0, 0.7, 0.12), L("breath", 0.2, 1.15, 0, 0.6, 0.05), L("chord", 0.12, 1.5, 0, 0.9, 0.5) },
	Unlock = { L("boom", 0.28, 0.95, 0, 0.7, 1), L("glass", 0.09, 0.86, 0, 0.6, 0.4), L("tank", 0.16, 0.95, 0, 0.5, 0.9), L("gong", 0.09, 1.2, 0, 1.2, 1.6), L("chord", 0.2, 1, 0.04, 2.2, 1.6), L("clink", 0.08, 0.8, 0.07, 0.6, 0.4) },
	UnlockLast = { L("boom", 0.46, 0.72, 0, 1.3, 1.5), L("glass", 0.13, 0.7, 0, 0.9, 0.5), L("tank", 0.26, 0.74, 0, 1, 1.3), L("gongBig", 0.14, 0.8, 0, 2, 2), L("chord", 0.28, 0.75, 0.04, 4, 2.4), L("air", 0.2, 0.8, 0.2, 2.4, 1.6), L("bells", 0.09, 0.74, 0.5, 1.3, 1) },
	Reset = { L("glass", 0.22, 0.95, 0, 0.9, 0.4), L("bellsDown", 0.1, 0.9, 0.06, 0.9, 0.6), L("boom", 0.16, 1.2, 0, 0.5, 0.6) },
}
local FAR: { [string]: boolean } = { TreeOpen = true, TreeClose = true, Swap = true, Charge = true, Unlock = true, UnlockLast = true, Reset = true, Node = true }
local REST: { [string]: number } = { Hover = 0.05, Prompt = 0.6 } -- running along a list, or a row of doors, must not rattle
local EVEN = 180 -- every take is brought to this loudness first
local VOICES = 3 -- of one take at the same time

local voices: { [number]: { Sound } } = {}
local turn: { [number]: number } = {}
local fades: { [Sound]: number } = {} -- which use of it is the newest
local before: { [Layer]: number } = {}
local last: { [string]: number } = {}

do
	local all: { Instance } = {}
	for name, takes in CLIPS do
		for _, t in takes do
			if not voices[t[1]] then
				voices[t[1]] = {}
				for i = 1, VOICES do
					local s = Instance.new("Sound")
					s.Name = `HollowUi_{name}_{i}`
					s.SoundId = `rbxassetid://{t[1]}`
					s.Parent = SoundService
					voices[t[1]][i] = s
				end
				table.insert(all, voices[t[1]][1])
			end
		end
	end
	task.spawn(function()
		ContentProvider:PreloadAsync(all)
	end)
end

-- the echo of a place without walls
local wide = Instance.new("SoundGroup")
wide.Name = "HollowUi_Far"
wide.Volume = 1
do
	local echo = Instance.new("ReverbSoundEffect")
	echo.DecayTime, echo.Density, echo.Diffusion, echo.DryLevel, echo.WetLevel = 5.5, 0.7, 1, 0, -9
	echo.Parent = wide
	wide.Parent = SoundService
end

local function start(layer: Layer, loud: number, speed: number, far: boolean?)
	local takes = CLIPS[layer.clip]
	local k = math.random(#takes)
	if k == before[layer] then -- never the same one twice
		k = k % #takes + 1
	end
	before[layer] = k
	local take = takes[k]
	local id = take[1]
	local i = (turn[id] or 0) % VOICES + 1
	turn[id] = i
	local s = voices[id][i]
	local use = (fades[s] or 0) + 1
	fades[s] = use
	s:Stop()
	s.SoundGroup = if far then wide else nil
	s.Volume = math.clamp(layer.vol * loud * EVEN / take[3], 0, 2)
	s.PlaybackSpeed = layer.pitch * speed
	s.TimePosition = take[2]
	s:Play()
	s.TimePosition = take[2]
	task.delay(layer.long, function()
		if fades[s] ~= use then
			return
		end
		TweenService:Create(s, TweenInfo.new(layer.out, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Volume = 0 }):Play()
		task.wait(layer.out)
		if fades[s] == use then
			s:Stop()
		end
	end)
end

function Sound.play(name: string, loud: number?, speed: number?)
	local now = os.clock()
	if now - (last[name] or 0) < (REST[name] or 0.02) then
		return
	end
	last[name] = now
	local pitch = (speed or 1) * (0.96 + math.random() * 0.08)
	for _, layer in CUES[name] do
		if layer.at <= 0 then
			start(layer, loud or 1, pitch, FAR[name])
		else
			task.delay(layer.at, start, layer, loud or 1, pitch, FAR[name])
		end
	end
end

-- the air of the place where the skill tree stands: an even, low breath that never stops, wind that comes
-- over the sand and goes again (waves on a beach, played very slowly), and now and then a far, soft tone
type Bed = { id: number, from: number, long: number, vol: number, pitch: number, gap: number, rise: number }
local BEDS: { Bed } = {
	{ id = 9125446278, from = 1.1, long = 5.2, vol = 0.1, pitch = 0.55, gap = -3, rise = 3 },
	{ id = 9119681719, from = 0.1, long = 4.6, vol = 0.3, pitch = 0.42, gap = -2, rise = 4 },
	{ id = 9119681878, from = 0.1, long = 3.2, vol = 0.34, pitch = 0.36, gap = 1, rise = 3 },
	{ id = 9116419823, from = 0.9, long = 4.2, vol = 0.13, pitch = 0.5, gap = 9, rise = 2 },
}
local here = 0
local air: SoundGroup? = nil

--- The air is heard from now on, or no longer.
function Sound.place(on: boolean)
	here += 1
	local mine = here
	if not air then
		local g = Instance.new("SoundGroup")
		g.Name, g.Volume = "HollowUi_Air", 0
		local dull = Instance.new("EqualizerSoundEffect")
		dull.HighGain, dull.MidGain, dull.LowGain = -26, -5, 0
		dull.Parent = g
		local echo = Instance.new("ReverbSoundEffect")
		echo.DecayTime, echo.Diffusion, echo.DryLevel, echo.WetLevel = 7, 1, -2, -5
		echo.Parent = g
		g.Parent = SoundService
		air = g
	end
	local group = air :: SoundGroup
	TweenService:Create(group, TweenInfo.new(if on then 2.4 else 0.6, Enum.EasingStyle.Sine), { Volume = if on then 1 else 0 }):Play()
	if not on then
		task.delay(0.7, function()
			if here == mine then
				for _, s in group:GetChildren() do
					if s:IsA("Sound") then
						s:Destroy()
					end
				end
			end
		end)
		return
	end
	for i, bed in BEDS do
		task.spawn(function()
			task.wait((i - 1) * 0.9)
			while here == mine do
				local pitch = bed.pitch * (0.94 + math.random() * 0.12)
				local long = bed.long / pitch
				local s = Instance.new("Sound")
				s.Name, s.SoundId, s.Volume, s.PlaybackSpeed, s.SoundGroup = "HollowUi_Air", `rbxassetid://{bed.id}`, 0, pitch, group
				s.Parent = group
				s:Play()
				s.TimePosition = bed.from
				TweenService:Create(s, TweenInfo.new(bed.rise, Enum.EasingStyle.Sine), { Volume = bed.vol * (0.8 + math.random() * 0.4) }):Play()
				task.delay(long - bed.rise, function()
					TweenService:Create(s, TweenInfo.new(bed.rise, Enum.EasingStyle.Sine), { Volume = 0 }):Play()
					task.wait(bed.rise)
					s:Destroy()
				end)
				task.wait(math.max(long + bed.gap + (if bed.gap > 0 then math.random() * 6 else 0), 1))
			end
		end)
	end
end

return Sound
