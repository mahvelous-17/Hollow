--!strict
-- TrainController: draws and sounds every train locally.
-- Scheduled trains come from the shared timetable (Prologue/Rail) and need no network; scripted ones
-- arrive on Net "Rail.Dispatch" or are spawned locally with TrainController.spawnLocal (the wake-up).
-- Close trains rumble, shake the camera and rattle loose props tagged "HollowRattle".
-- TrainController.rumble (0..1) is how close/strong the nearest train feels right now.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Hollow.Net)
local Rail = require(ReplicatedStorage.Hollow.Prologue.Rail)
local Sounds = require(ReplicatedStorage.Hollow.Prologue.Sounds)

local TrainController = {}
TrainController.rumble = 0

type Live = { model: Model, roots: { BasePart }, sound: Sound?, seen: boolean }

local template: Model? = nil
local live: { [string]: Live } = {}
local pool: { Model } = {}
local extra: { Rail.Run } = {}
local localId = 0
local folder: Folder
local camera: any = nil
local shakeAccum = 0

local RUMBLE_RANGE = 75

-- Server time, smoothed. GetServerTimeNow() is re-synced now and then and can step by a few
-- milliseconds, which made the trains judder against the camera. Follow it with a slowly
-- corrected offset from the local clock instead; snap only if it drifts by more than 0.25 s.
local timeOffset: number? = nil
local function smoothNow(): number
	local raw = workspace:GetServerTimeNow()
	local c = os.clock()
	if timeOffset == nil or math.abs(raw - (c + timeOffset)) > 0.25 then
		timeOffset = raw - c
	else
		timeOffset += (raw - (c + timeOffset)) * 0.01
	end
	return c + (timeOffset :: number)
end
TrainController.now = smoothNow

local function prepare(model: Model)
	-- lamps: car local -Z is the direction of travel, so the "End = -1" cab leads
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local e = d:GetAttribute("End")
			if d.Name == "Headlight" then
				d.Transparency = (e == -1) and 0 or 1
			elseif d.Name == "Taillight" then
				d.Transparency = (e == 1) and 0 or 1
			elseif d.Name == "HeadBeam" then
				local s = d:FindFirstChildOfClass("SpotLight")
				if s then
					s.Enabled = (e == -1)
				end
			end
		end
	end
end

local function acquire(): Live?
	if not template then
		return nil
	end
	local model = table.remove(pool) or template:Clone()
	if not model:GetAttribute("Prepared") then
		prepare(model)
		model:SetAttribute("Prepared", true)
	end
	local roots = {}
	for i = 1, Rail.CARS do
		local car = model:FindFirstChild("Car" .. i) :: Model?
		local root = car and car.PrimaryPart
		if root then
			root.Anchored = true
			roots[i] = root
		end
	end
	local sound: Sound? = nil
	local mid = roots[2] or roots[1]
	if mid then
		sound = mid:FindFirstChild("Rumble") :: Sound?
		if not sound then
			local s = Instance.new("Sound")
			s.Name = "Rumble"
			s.SoundId = Sounds.TrainRumble
			s.Looped = true
			s.Volume = 0
			s.RollOffMode = Enum.RollOffMode.InverseTapered
			s.RollOffMinDistance = 25
			s.RollOffMaxDistance = 420
			s.Parent = mid
			sound = s
		end
	end
	model.Parent = folder
	if sound then
		sound.Volume = 0
		sound:Play()
	end
	return { model = model, roots = roots, sound = sound, seen = true }
end

local function release(entry: Live)
	if entry.sound then
		entry.sound:Stop()
	end
	entry.model.Parent = nil
	table.insert(pool, entry.model)
end

-- Local-only train (not seen by other players). passX/passIn time its front to reach x.
function TrainController.spawnLocal(track: string, passX: number?, passIn: number?, speed: number?): Rail.Run
	local sp = speed or Rail.SPEED
	local now = smoothNow()
	localId += 1
	local t0 = now
	if passX and passIn then
		t0 = Rail.t0For(track, passX, now + passIn, sp)
	end
	local run: Rail.Run = { id = "l" .. localId, track = track, t0 = t0, speed = sp }
	table.insert(extra, run)
	return run
end

local rattled: { [BasePart]: CFrame } = {}
local rattleT = 0
local function rattle(k: number, camPos: Vector3)
	if k <= 0.02 then
		for p, cf in pairs(rattled) do
			p.CFrame = cf
		end
		table.clear(rattled)
		return
	end
	for _, p in ipairs(CollectionService:GetTagged("HollowRattle")) do
		if p:IsA("BasePart") and (p.Position - camPos).Magnitude < 40 then
			local base = rattled[p] or p.CFrame
			rattled[p] = base
			-- smooth high-frequency noise per part (seeded by position) instead of a new random pose each frame
			local a = 0.03 * k
			local seed = base.Position.X * 0.37 + base.Position.Z * 0.71
			local function n(o: number): number
				return math.noise(rattleT * 28, seed, o)
			end
			p.CFrame = base * CFrame.new(n(1) * a, n(2) * a * 0.5, n(3) * a) * CFrame.Angles(n(4) * a * 0.5, n(5) * a * 0.5, n(6) * a * 0.5)
		end
	end
end

local function step(dt: number)
	local now = smoothNow()
	rattleT += dt
	local runs = Rail.scheduled(now)
	for i = #extra, 1, -1 do
		local r = extra[i]
		if Rail.isActive(r, now) then
			table.insert(runs, r)
		elseif now > r.t0 + Rail.duration(r.speed) then
			table.remove(extra, i)
		end
	end
	for _, entry in pairs(live) do
		entry.seen = false
	end
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	local nearest = math.huge
	for _, run in ipairs(runs) do
		local entry = live[run.id]
		if not entry then
			entry = acquire()
			if entry then
				live[run.id] = entry
			end
		end
		if entry then
			entry.seen = true
			for i, root in ipairs(entry.roots) do
				-- slight bogie bounce so the cars don't glide
				local bob = math.sin(now * 9 + i * 1.7) * 0.03
				root.CFrame = Rail.carCFrame(run, now, i) * CFrame.new(0, bob, 0)
			end
			local d = Rail.distance(run, now, camPos)
			nearest = math.min(nearest, d)
			if entry.sound then
				-- fade in/out at the ends of the line
				local x = Rail.headX(run, now)
				local edge = math.clamp((Rail.X_SPAWN - math.abs(x)) / 120, 0, 1)
				entry.sound.Volume = 1.4 * edge
				entry.sound.PlaybackSpeed = 0.9 + 0.2 * (run.speed / Rail.SPEED)
			end
		end
	end
	for id, entry in pairs(live) do
		if not entry.seen then
			release(entry)
			live[id] = nil
		end
	end
	local k = math.clamp(1 - nearest / RUMBLE_RANGE, 0, 1)
	k = k * k
	TrainController.rumble = k
	rattle(k, camPos)
	-- gameplay camera shake (the wake-up cutscene shakes its own scripted camera instead)
	-- short overlapping pulses add up to an even rumble (one long pulse every 0.15 s throbbed)
	shakeAccum += dt
	if camera and k > 0.05 and shakeAccum > 0.1 then
		shakeAccum = 0
		pcall(camera.shake, k * 1.1, 0.5) -- degrees of noise rotation (CameraController)
	end
end

function TrainController.init()
	folder = Instance.new("Folder")
	folder.Name = "HollowTrains"
	folder.Parent = workspace
	local ok, cc = pcall(require, script.Parent:FindFirstChild("CameraController") :: ModuleScript)
	if ok then
		camera = cc
	end
end

function TrainController.start()
	local props = ReplicatedStorage:WaitForChild("HollowProps", 30)
	template = props and props:WaitForChild("Train", 30) :: Model?
	if not template then
		warn("[Trains] ReplicatedStorage.HollowProps.Train missing; run HollowRailway.build()")
		return
	end
	Net.event("Rail", "Dispatch").OnClientEvent:Connect(function(run: Rail.Run)
		if typeof(run) == "table" and Rail.TRACKS[run.track] then
			table.insert(extra, run)
		end
	end)
	-- move the cars in the render step just before the camera, so train and camera agree every frame
	RunService:BindToRenderStep("HollowTrains", Enum.RenderPriority.Camera.Value - 2, step)
end

return TrainController
