--!strict
-- Private playback for Marrow Lash. The existing sound bank stays read-only.
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Hollow"):WaitForChild("Combat")
local bank = require(Shared:WaitForChild("MarrowLash")).Sounds
local Mix = {}
local USE_MARROW_PEAK_MIX = true
local rng = Random.new()
local lastTake: {[string]: number} = {}
-- Approximate source peaks in seconds, measured on client PlaybackLoudness.
local swingPeaks = {0.105, 0.062, 0.105}
local swingWeights = {0.84, 1.22, 1.14}

-- Keep silent templates loaded after first use without blocking a strike.
local templates: {[string]: Sound} = {}
if USE_MARROW_PEAK_MIX then
	local clips: {Instance} = {}
	for _, id in {bank.swing.ids[1], bank.swing.ids[2], bank.swing.ids[3],
		bank.slam.ids[1], bank.pierce.ids[1], bank.hitWet.ids[1]} do
		local clip = Instance.new("Sound")
		clip.SoundId = id
		clip.Name = "MarrowPreload"
		clip.Parent = SoundService
		templates[id] = clip
		table.insert(clips, clip)
	end
	task.defer(function()
		local ok, err = pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(clips)
		end)
		if not ok then warn("Marrow cue preload failed", err) end
	end)
end

local function varied(speed: number): number
	return speed * rng:NextNumber(0.97, 1.03)
end

local function play(parent: Instance, id: string, volume: number, speed: number, offset: number?)
	local sound = if templates[id] then templates[id]:Clone() else Instance.new("Sound")
	sound.Name = "MarrowCue"
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = speed
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = 140
	sound.SoundGroup = SoundService:FindFirstChild("Combat") :: SoundGroup?
	sound.Parent = parent
	Debris:AddItem(sound, 4)
	if offset then sound.TimePosition = math.max(0, offset) end
	sound:Play()
end

function Mix.swing(moveId: string, root: BasePart)
	if not root.Parent then return end
	if USE_MARROW_PEAK_MIX and (moveId == "Lash4" or moveId == "Skewer") then
		local heavy = moveId == "Lash4"
		local prev = lastTake[moveId]
		local take = rng:NextInteger(1, if prev then 2 else 3)
		if prev and take >= prev then take += 1 end
		lastTake[moveId] = take
		local speed = varied(if heavy then 0.81 else 0.80)
		local volume = (if heavy then 0.52 else 0.44) * swingWeights[take]
		local lead = if heavy then 0.080 else 0.060
		play(root, bank.swing.ids[take], volume, speed, swingPeaks[take] - speed * lead)
		return
	end
	if moveId == "Lash4" then
		play(root, bank.swingHeavy.ids[1], 0.52, 0.81)
	elseif moveId == "Skewer" then
		play(root, bank.skewer.ids[1], 0.44, 0.80)
	end
end

function Mix.contact(moveId: string, position: Vector3)
	if moveId ~= "Lash4" and moveId ~= "Skewer" then return end
	local anchor = Instance.new("Attachment")
	anchor.Name = "MarrowContact"
	anchor.Parent = workspace.Terrain
	anchor.WorldPosition = position
	Debris:AddItem(anchor, 4.1)
	local heavy = moveId == "Lash4"
	if USE_MARROW_PEAK_MIX then
		local speed = varied(if heavy then 0.95 else 1.18)
		local peak = if heavy then 0.115 else 0.590
		play(anchor, if heavy then bank.slam.ids[1] else bank.pierce.ids[1],
			if heavy then 0.64 else 0.56, speed, peak - speed * 0.020)
		-- Start the quieter layer now too, avoiding delay quantization.
		local wetSpeed = varied(if heavy then 1.02 else 1.12)
		play(anchor, bank.hitWet.ids[1], if heavy then 0.23 else 0.16,
			wetSpeed, 0.760 - wetSpeed * (if heavy then 0.065 else 0.055))
		return
	end
	if heavy then
		play(anchor, bank.slam.ids[1], 0.64, 0.95)
	else
		play(anchor, bank.pierce.ids[1], 0.56, 1.18)
	end
	task.delay(if heavy then 0.024 else 0.018, function()
		if anchor.Parent then
			play(anchor, bank.hitWet.ids[1], if heavy then 0.23 else 0.16, if heavy then 1.02 else 1.12)
		end
	end)
end

return Mix