--!strict
--[[
	Plays the layered Myriad sounds (data and timing: shared Combat/MyriadSounds).
	Client only and cosmetic. Each layer gets its own random take and pitch, so the
	same move never sounds quite the same twice.
]]

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Sounds = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MyriadSounds"))

local MyriadAudio = {}

local HEAR = 130 -- studs
local HEAR_DETAIL = 45
local MAX_VOLUME = 6
local FADE_OUT = 0.12

local group: SoundGroup
local lastTake: { [string]: number } = {}

--- A take other than the one heard last time.
local function pick(name: string): Sounds.Take?
	local takes = Sounds.Clips[name]
	if not takes then
		return nil
	end
	local i = math.random(1, #takes)
	if #takes > 1 and i == lastTake[name] then
		i = i % #takes + 1
	end
	lastTake[name] = i
	return takes[i]
end

local function playLayer(layer: Sounds.Layer, at: Vector3 | BasePart, still: (() -> boolean)?)
	local clip = pick(layer.clip)
	if not clip then
		return
	end
	local speed = layer.pitch[1] + math.random() * (layer.pitch[2] - layer.pitch[1])
	local wait, offset = Sounds.schedule(layer, clip, speed)
	local target = math.min(layer.vol / clip.amp, MAX_VOLUME)

	local host = Instance.new("Attachment")
	host.Name = "MyriadSound"
	if typeof(at) == "Vector3" then
		host.Parent = Workspace.Terrain
		host.WorldPosition = at
	else
		host.Position = Vector3.new(layer.x or 0, 0, 0)
		host.Parent = at
	end
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. clip.id
	s.PlaybackSpeed = speed
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 14
	s.RollOffMaxDistance = HEAR
	s.SoundGroup = group
	s.Volume = target
	s.Parent = host
	Debris:AddItem(host, wait + (layer.stop or 4) + 1)

	task.delay(wait, function()
		if not s.Parent or (still and not still()) then
			return
		end
		s.TimePosition = offset
		if offset > clip.on then
			-- joining part way through: ease in, or it clicks
			s.Volume = 0
			TweenService:Create(s, TweenInfo.new(0.015), { Volume = target }):Play()
		end
		s:Play()
		if layer.stop then
			task.delay(layer.stop, function()
				if s.Parent then
					TweenService:Create(s, TweenInfo.new(math.min(FADE_OUT, layer.stop * 0.5)), { Volume = 0 }):Play()
				end
			end)
		end
	end)
end

local function play(cue: { Sounds.Layer }?, at: Vector3 | BasePart, still: (() -> boolean)?)
	local cam = Workspace.CurrentCamera
	if not cue or not cam then
		return
	end
	local pos = if typeof(at) == "Vector3" then at else at.Position
	local distance = (cam.CFrame.Position - pos).Magnitude
	if distance > HEAR then
		return
	end
	for _, layer in cue do
		if not layer.detail or distance < HEAR_DETAIL then
			playLayer(layer, at, still)
		end
	end
end

--- The whole swing of a move, called as it starts. False for a move with no Myriad
--- sounds, so the caller can fall back to the shared ones. `still` is asked before
--- each layer starts: an attacker who gets stunned goes quiet.
function MyriadAudio.move(moveId: string, root: BasePart?, still: () -> boolean): boolean
	local cue = Sounds.Moves[moveId]
	if cue and root then
		play(cue, root, still)
	end
	return cue ~= nil
end

--- A hit landing on a body. False for a move with no Myriad sounds.
function MyriadAudio.hit(moveId: string, pos: Vector3): boolean
	local cue = Sounds.Hits[moveId]
	play(cue, pos)
	return cue ~= nil
end

--- A hit stopped by Carapace.
function MyriadAudio.guarded(pos: Vector3)
	play(Sounds.Hits.Guarded, pos)
end

--- Burrow: the tails running under the road.
function MyriadAudio.tunnel(from: Vector3, spot: Vector3)
	play(Sounds.Tunnel, from:Lerp(spot, 0.6))
end

--- Burrow: the jaw breaking out, called 0.07 s before it closes.
function MyriadAudio.erupt(spot: Vector3)
	play(Sounds.Erupt, spot)
end

--- A beat of the pull-out: swell, tear, spread or retract. `quick` is an attack
--- from cold, where the arms shoot straight out.
function MyriadAudio.grow(event: string, pos: Vector3, quick: boolean?)
	if quick then
		play(if event == "tear" then Sounds.Grow.quick else nil, pos)
	else
		play(Sounds.Grow[event], pos)
	end
end

function MyriadAudio.init()
	local parent: Instance = SoundService:FindFirstChild("Combat") or SoundService
	group = Instance.new("SoundGroup")
	group.Name = "Kagune"
	group.Volume = 0.75
	-- a short street echo, and a compressor so stacked layers land as one hit
	local echo = Instance.new("ReverbSoundEffect")
	echo.DecayTime = 0.9
	echo.Density = 0.8
	echo.Diffusion = 0.7
	echo.DryLevel = 0
	echo.WetLevel = -20
	echo.Priority = 1
	echo.Parent = group
	local glue = Instance.new("CompressorSoundEffect")
	glue.Threshold = -12
	glue.Ratio = 3
	glue.Attack = 0.005
	glue.Release = 0.12
	glue.GainMakeup = 0
	glue.Priority = 0
	glue.Parent = group
	group.Parent = parent

	task.spawn(function()
		local list: { Instance } = {}
		for _, takes in Sounds.Clips do
			for _, clip in takes do
				local s = Instance.new("Sound")
				s.SoundId = "rbxassetid://" .. clip.id
				table.insert(list, s)
			end
		end
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end)
end

return MyriadAudio
