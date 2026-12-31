--!strict
--[[
	Plays the layered Myriad sounds, and the hits of every kagune (data and timing:
	shared Combat/MyriadSounds).
	Client only and cosmetic. Each layer gets its own random take and pitch, so the
	same move never sounds quite the same twice.
]]

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Sounds = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("MyriadSounds"))

local MyriadAudio = {}

local HEAR = 130 -- studs
local HEAR_DETAIL = 45
local CLEAR = 35 -- beyond this, sounds lose their treble as well as their volume
local MAX_VOLUME = 6
local FADE_OUT = 0.12

local TOGETHER = 0.05 -- hits this close in time are one blow striking several bodies

local group: SoundGroup -- arms moving
local hits: SoundGroup -- arms landing
local lastHit = -math.huge
local lastTake: { [string]: number } = {}
local latest: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any -- when its last move began
local out: { [Model]: boolean } = {}

type Tip = (model: Model, side: any) -> Vector3?
local getTip: Tip
local riders: { { host: Attachment, root: BasePart, tail: string } } = {}

--- Keep a sound on the tip of its arm, so a swing is heard crossing the screen.
local function ride(host: Attachment, root: BasePart, tail: string): boolean
	local model = root.Parent
	local tip = model and model:IsA("Model") and getTip(model, tail)
	if not host.Parent or not tip then
		return false
	end
	host.WorldPosition = tip
	return true
end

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

local function playLayer(layer: Sounds.Layer, at: Vector3 | BasePart, distance: number, still: (() -> boolean)?, bus: SoundGroup?, gain: number?)
	local clip = pick(layer.clip)
	if not clip then
		return
	end
	local speed = layer.pitch[1] + math.random() * (layer.pitch[2] - layer.pitch[1])
	local wait, offset = Sounds.schedule(layer, clip, speed)
	local target = math.min(layer.vol * (gain or 1) / clip.amp, MAX_VOLUME)

	local host = Instance.new("Attachment")
	host.Name = "MyriadSound"
	if typeof(at) == "Vector3" then
		host.Parent = Workspace.Terrain
		host.WorldPosition = at
	else
		host.Parent = at
		if layer.tail and ride(host, at, layer.tail) then
			table.insert(riders, { host = host, root = at, tail = layer.tail })
		end
	end
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. clip.id
	s.PlaybackSpeed = speed
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 14
	s.RollOffMaxDistance = HEAR
	s.SoundGroup = bus or group
	s.Volume = target
	if distance > CLEAR then
		local air = Instance.new("EqualizerSoundEffect")
		local far = (distance - CLEAR) / (HEAR - CLEAR)
		air.HighGain = -26 * far
		air.MidGain = -8 * far
		air.LowGain = 0
		air.Parent = s
	end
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

local function play(cue: { Sounds.Layer }?, at: Vector3 | BasePart, still: (() -> boolean)?, bus: SoundGroup?, gain: number?)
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
			playLayer(layer, at, distance, still, bus, gain)
		end
	end
end

--- The whole swing of a move, called as it starts. False for a move with no Myriad
--- sounds, so the caller can fall back to the shared ones. `still` is asked before
--- each layer starts: an attacker who gets stunned goes quiet. `settleAt` is when the
--- arms relax, heard only if no other move has begun by then.
function MyriadAudio.move(moveId: string, root: BasePart?, settleAt: number, still: () -> boolean): boolean
	local cue = Sounds.Moves[moveId]
	if cue and root then
		local began = os.clock()
		latest[root] = began
		play(cue, root, still)
		task.delay(settleAt, function()
			if latest[root] == began and root.Parent and still() then
				play(Sounds.Settle[moveId] or Sounds.Settle.default, root, still)
			end
		end)
	end
	return cue ~= nil
end

--- A hit landing on a body, from any kagune. False for a move with no sounds here.
function MyriadAudio.hit(moveId: string, pos: Vector3): boolean
	local cue = Sounds.Hits[moveId]
	-- a second and third body struck by the same blow add to it, not double it
	local now = os.clock()
	local gain = if now - lastHit < TOGETHER then 0.45 else 1
	lastHit = now
	play(cue, pos, nil, hits, gain)
	return cue ~= nil
end

--- The hit was the last one that body could take.
function MyriadAudio.kill(pos: Vector3)
	play(Sounds.Kill, pos, nil, hits)
end

--- A hit stopped by Carapace.
function MyriadAudio.guarded(pos: Vector3)
	play(Sounds.Hits.Guarded, pos, nil, hits)
end

--- The block (F) closing round the body, or opening again.
function MyriadAudio.block(root: BasePart, on: boolean)
	latest[root] = os.clock() -- no arms settling from the move before
	play(if on then Sounds.Moves.Carapace else Sounds.Settle.Carapace, root)
end

--- The hit that broke a block open.
function MyriadAudio.broken(pos: Vector3)
	play(Sounds.Hits.Broken, pos, nil, hits)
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
function MyriadAudio.grow(model: Model, event: string, pos: Vector3, quick: boolean?)
	out[model] = if event == "retract" then nil else true
	if quick then
		play(if event == "tear" then Sounds.Grow.quick else nil, pos)
	else
		play(Sounds.Grow[event], pos)
	end
end

--- Now and then a plate ticks or the flesh shifts on a kagune at rest.
local function idle()
	while true do
		task.wait(2.2 + math.random() * 3)
		for model in out do
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not model.Parent or not root then
				out[model] = nil
			elseif os.clock() - (latest[root] or 0) > 2 then
				local tip = getTip(model, (({ "R", "L", "Low" }) :: { string })[math.random(1, 3)])
				if tip then
					-- half way down the arm
					play(Sounds.Idle[math.random(1, #Sounds.Idle)], root.Position:Lerp(tip, 0.5))
				end
			end
		end
	end
end

--- `tip` says where the end of an arm is (Myriad.tip).
function MyriadAudio.init(tip: Tip)
	getTip = tip
	RunService.Heartbeat:Connect(function()
		for i = #riders, 1, -1 do
			local r = riders[i]
			if not ride(r.host, r.root, r.tail) then
				table.remove(riders, i)
			end
		end
	end)
	task.spawn(idle)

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

	-- Hits have their own bus: more low end, a wetter echo, and a compressor slow enough
	-- to let the first crack of the blow through before it holds the rest together.
	hits = Instance.new("SoundGroup")
	hits.Name = "KaguneHits"
	hits.Volume = 0.85
	local body = Instance.new("EqualizerSoundEffect")
	body.LowGain = 4
	body.MidGain = 0
	body.HighGain = 1
	body.Priority = 2
	body.Parent = hits
	local room = echo:Clone()
	room.DecayTime = 0.7
	room.WetLevel = -13
	room.Parent = hits
	local punch = glue:Clone()
	punch.Threshold = -10
	punch.Attack = 0.02
	punch.Release = 0.16
	punch.Parent = hits
	hits.Parent = parent
	-- and everything else dips for a moment under a hit, so it stands clear
	local duck = Instance.new("CompressorSoundEffect")
	duck.SideChain = hits
	duck.Threshold = -26
	duck.Ratio = 4
	duck.Attack = 0.005
	duck.Release = 0.14
	duck.GainMakeup = 0
	duck.Priority = -1
	duck.Parent = group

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
