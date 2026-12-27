--!strict
-- AtmosphereController: the unsettling night.
--  * Fog: during the prologue night (PrologueStage set and not "Done") the Atmosphere thickens and
--    the haze turns blue-grey; it eases back to the place's own settings afterwards. The city's
--    brighter lighting is kept (no exposure change), only density/haze move.
--  * Flicker: every Light / BasePart tagged "HollowFlicker" stutters like a dying fluorescent tube.
--    Works with HollowDayNight: it modulates Brightness / Color, never Enabled / Material.
--  * Sound: rain (muffled indoors), a distant city bed, a low dread drone during the prologue,
--    and the odd far-off sound (a dog, a siren, metal) at night.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Sounds = require(ReplicatedStorage.Hollow.Prologue.Sounds)

local AtmosphereController = {}

local player = Players.LocalPlayer
local PROLOGUE_FOG = { Density = 0.46, Offset = 0.18, Haze = 2.6, Color = Color3.fromRGB(70, 80, 100), Decay = Color3.fromRGB(40, 46, 62) }

local atmosphere: Atmosphere? = nil
local baseline: { [string]: any } = {}
local fogOn = false

local rain: Sound
local rainEq: EqualizerSoundEffect
local cityBed: Sound
local drone: Sound
local buzz: Sound

------------------------------------------------------------------ fog
local function inPrologue(): boolean
	local s = player:GetAttribute("PrologueStage")
	return s ~= nil and s ~= "Done"
end

local function isNight(): boolean
	local t = Lighting.ClockTime
	return t >= 17.8 or t < 6.3
end

local function updateFog()
	if not atmosphere then
		return
	end
	local want = inPrologue() and isNight()
	if want == fogOn then
		return
	end
	fogOn = want
	local goal = want and PROLOGUE_FOG or baseline
	TweenService:Create(atmosphere, TweenInfo.new(4, Enum.EasingStyle.Sine), goal):Play()
end

------------------------------------------------------------------ flicker
type Flick = { inst: Instance, base: any, nextAt: number, burst: number, off: boolean }
local flickers: { [Instance]: Flick } = {}

local function addFlicker(inst: Instance)
	if flickers[inst] then
		return
	end
	local base: any
	if inst:IsA("Light") then
		base = inst.Brightness
	elseif inst:IsA("BasePart") then
		base = inst.Color
	else
		return
	end
	flickers[inst] = { inst = inst, base = base, nextAt = os.clock() + math.random() * 4, burst = 0, off = false }
end

local function setFlick(f: Flick, off: boolean, level: number)
	f.off = off
	local inst = f.inst
	if inst:IsA("Light") then
		inst.Brightness = off and f.base * level or f.base
	elseif inst:IsA("BasePart") then
		local c = f.base :: Color3
		inst.Color = off and Color3.new(c.R * 0.25, c.G * 0.25, c.B * 0.25) or c
	end
end

local function stepFlicker()
	local now = os.clock()
	for inst, f in pairs(flickers) do
		if not inst.Parent then
			flickers[inst] = nil
		elseif now >= f.nextAt then
			if f.burst > 0 then
				-- inside a stutter: toggle fast
				f.burst -= 1
				setFlick(f, not f.off, math.random() * 0.2)
				f.nextAt = now + 0.03 + math.random() * 0.09
			elseif f.off then
				setFlick(f, false, 1)
				f.nextAt = now + 1.5 + math.random() * 6
			else
				-- start a stutter, sometimes a long dead pause
				f.burst = math.random(2, 7)
				if math.random() < 0.15 then
					setFlick(f, true, 0)
					f.burst = 0
					f.nextAt = now + 0.6 + math.random() * 1.4
				else
					f.nextAt = now
				end
			end
		end
	end
end

-- keep the fluorescent buzz on the nearest flickering light
local function stepBuzz()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local best, bestD = nil, 30
	for inst in pairs(flickers) do
		if inst:IsA("BasePart") then
			local d = (inst.Position - cam.CFrame.Position).Magnitude
			if d < bestD then
				best, bestD = inst, d
			end
		end
	end
	if best and isNight() then
		if buzz.Parent ~= best then
			buzz.Parent = best
		end
		if not buzz.IsPlaying then
			buzz:Play()
		end
	elseif buzz.IsPlaying then
		buzz:Stop()
	end
end

------------------------------------------------------------------ sound
local function loop(id: string, vol: number): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Looped = true
	s.Volume = vol
	s.Parent = SoundService
	return s
end

local roofParams = RaycastParams.new()
roofParams.FilterType = Enum.RaycastFilterType.Exclude

local indoorK = 0
local function stepAudio(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	-- "indoors" = something solid within 30 studs straight up
	roofParams.FilterDescendantsInstances = { player.Character :: Instance, workspace:FindFirstChild("HollowTrains") :: Instance }
	local hit = workspace:Raycast(cam.CFrame.Position, Vector3.new(0, 30, 0), roofParams)
	local target = hit and 1 or 0
	indoorK += (target - indoorK) * math.min(1, dt * 2)
	local night = isNight()
	rain.Volume = 0.55 - 0.38 * indoorK
	rainEq.HighGain = -22 * indoorK
	rainEq.MidGain = -8 * indoorK
	cityBed.Volume = night and (0.32 - 0.18 * indoorK) or 0.18
	drone.Volume = (inPrologue() and night) and 0.16 or 0
end

-- far-off sounds at random places around the listener
local function distantOneShot()
	local cam = workspace.CurrentCamera
	if not cam or #Sounds.Distant == 0 then
		return
	end
	local a = math.random() * math.pi * 2
	local r = 90 + math.random() * 90
	local p = cam.CFrame.Position + Vector3.new(math.cos(a) * r, 6, math.sin(a) * r)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = p
	holder.Parent = workspace
	local s = Instance.new("Sound")
	s.SoundId = Sounds.Distant[math.random(1, #Sounds.Distant)]
	s.Volume = 0.6
	s.RollOffMinDistance = 30
	s.RollOffMaxDistance = 400
	s.PlaybackSpeed = 0.85 + math.random() * 0.2
	s.Parent = holder
	s:Play()
	task.delay(20, function()
		holder:Destroy()
	end)
end

function AtmosphereController.init()
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		for _, k in ipairs({ "Density", "Offset", "Haze", "Color", "Decay" }) do
			baseline[k] = (atmosphere :: any)[k]
		end
	end
	rain = loop(Sounds.RainLoop, 0.5)
	rainEq = Instance.new("EqualizerSoundEffect")
	rainEq.Parent = rain
	cityBed = loop(Sounds.CityNight, 0.25)
	drone = loop(Sounds.Dread, 0)
	buzz = Instance.new("Sound")
	buzz.SoundId = Sounds.FluoroBuzz
	buzz.Looped = true
	buzz.Volume = 0.35
	buzz.RollOffMinDistance = 4
	buzz.RollOffMaxDistance = 26
end

function AtmosphereController.start()
	for _, s in ipairs({ rain, cityBed, drone }) do
		s:Play()
	end
	for _, inst in ipairs(CollectionService:GetTagged("HollowFlicker")) do
		addFlicker(inst)
	end
	CollectionService:GetInstanceAddedSignal("HollowFlicker"):Connect(addFlicker)
	player:GetAttributeChangedSignal("PrologueStage"):Connect(updateFog)
	Lighting:GetPropertyChangedSignal("ClockTime"):Connect(updateFog)
	updateFog()
	local buzzAcc = 0
	RunService.Heartbeat:Connect(function(dt)
		stepFlicker()
		stepAudio(dt)
		buzzAcc += dt
		if buzzAcc > 0.5 then
			buzzAcc = 0
			stepBuzz()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(25 + math.random() * 40)
			if isNight() then
				distantOneShot()
			end
		end
	end)
end

return AtmosphereController
