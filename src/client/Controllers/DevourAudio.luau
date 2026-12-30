--!strict
--[[
	What devouring sounds like (client only). The layers are data: shared Combat/Devours. Each one is
	started early enough to be loudest on its beat, on a bus of its own: low end lifted, held together
	by a compressor, so it stands out from ordinary hits without clipping.
]]

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Devours = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("Devours"))

local LEVEL = 1.25 -- of all of it
local NEAR, FAR = 18, 140 -- studs: full level until, silent from
local LONGEST = 1
local HUM_LEVEL = 2.6 -- the recording is a quiet one

local DevourAudio = {}
export type Meal = { alive: boolean, sounds: { Sound } }
local bus: SoundGroup
local kept: Folder

local function sound(id: number, at: BasePart, speed: number, volume: number): Sound
	local s = Instance.new("Sound")
	s.Name = "Devour"
	s.SoundId = "rbxassetid://" .. id
	s.PlaybackSpeed = speed
	s.Volume = volume
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = NEAR, FAR
	s.SoundGroup = bus
	s.Parent = at
	return s
end

local function fade(s: Sound, seconds: number)
	TweenService:Create(s, TweenInfo.new(seconds), { Volume = 0 }):Play()
	task.delay(seconds + 0.02, s.Destroy, s)
end

--- Everything one meal will sound like, from now on. `at` is the body.
function DevourAudio.play(feast: Devours.Feast, at: BasePart): Meal
	local meal: Meal = { alive = true, sounds = {} }
	local function later(t: number, fn: () -> ())
		task.delay(math.max(t, 0), function()
			if meal.alive and at.Parent then
				fn()
			end
		end)
	end
	local deep, last = 0, 0
	for _, beat in feast.beats do
		last = beat.at
		if beat.kind == "deep" then
			deep = beat.at
		end
		for _, layer in beat.cue do
			local takes = Devours.Clips[layer.clip]
			local take = takes[math.random(#takes)]
			local speed = layer.lo + math.random() * (layer.hi - layer.lo)
			local offset = math.max(take[2] - 0.01, 0)
			local start = beat.at + (layer.after or 0) - (take[3] - offset) / speed
			if start < 0 then
				offset, start = offset - start * speed, 0
			end
			local stop = layer.stop or LONGEST
			later(start, function()
				local s = sound(take[1], at, speed, math.min(layer.vol / take[4], 9))
				s.TimePosition = offset
				s:Play()
				table.insert(meal.sounds, s)
				task.delay(stop, fade, s, 0.25)
			end)
		end
	end
	-- a note that climbs while the light is drained, cut off by the pull
	later(deep, function()
		local s = sound(Devours.HUM, at, feast.hum, 0)
		s.TimePosition = 2
		s:Play()
		table.insert(meal.sounds, s)
		TweenService:Create(s, TweenInfo.new(last - deep, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { PlaybackSpeed = feast.hum * 2.4, Volume = HUM_LEVEL }):Play()
		task.delay(last - deep, fade, s, 0.08)
	end)
	return meal
end

--- Interrupted: whatever has not sounded yet will not.
function DevourAudio.stop(meal: Meal)
	meal.alive = false
	for _, s in meal.sounds do
		if s.Parent then
			fade(s, 0.12)
		end
	end
end

function DevourAudio.init()
	bus = Instance.new("SoundGroup")
	bus.Name, bus.Volume = "Devour", LEVEL
	bus.Parent = SoundService:FindFirstChild("Combat") or SoundService
	local tone = Instance.new("EqualizerSoundEffect")
	tone.LowGain, tone.MidGain, tone.HighGain, tone.Priority = 5, 0, 1, 2
	tone.Parent = bus
	local echo = Instance.new("ReverbSoundEffect")
	echo.DecayTime, echo.Density, echo.Diffusion, echo.DryLevel, echo.WetLevel, echo.Priority = 1.4, 0.8, 0.7, 0, -13, 1
	echo.Parent = bus
	local squeeze = Instance.new("CompressorSoundEffect")
	squeeze.Threshold, squeeze.Ratio, squeeze.Attack, squeeze.Release, squeeze.GainMakeup, squeeze.Priority = -10, 3, 0.02, 0.16, 2, 0
	squeeze.Parent = bus

	-- one silent copy of each stays, or the first play of a clip comes late (see KaguneVoice)
	kept = Instance.new("Folder")
	kept.Name = "DevourKept"
	kept.Parent = SoundService
	local all: { Instance } = {}
	local function keep(id: number)
		local s = Instance.new("Sound")
		s.SoundId = "rbxassetid://" .. id
		s.Volume = 0
		s.Parent = kept
		table.insert(all, s)
	end
	for _, takes in Devours.Clips do
		for _, take in takes do
			keep(take[1])
		end
	end
	keep(Devours.HUM)
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(all)
		end)
	end)
end

return DevourAudio
