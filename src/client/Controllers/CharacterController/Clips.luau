--!strict
--[[
	Whole-body run cycles made by hand by Roblox's own animators (the free avatar animation packs).

	The clips are read by asset id when the game starts and resampled into evenly spaced frames, so
	Locomotion can play them on its own stride clock, blend them with everything else and re-aim the
	feet. If a clip can't be loaded, Locomotion keeps using the Motion clips.

	Only use packs published by Roblox itself. Several others carry real brands.

	contact: where in the clip the right foot lands (0 to 1).
	stride: studs a planted foot travels per cycle on the default body.
	lean: extra forward lean at full sprint, in degrees.
]]
local AnimationClipProvider = game:GetService("AnimationClipProvider")

export type Style = { name: string, id: number, contact: number, stride: number, lean: number }
export type Frame = { [string]: CFrame }

local Clips = {}
--- Leg length of the body the clips were made on, in studs.
Clips.LEG = 1.93
Clips.styles = {
	{ name = "Beast", id = 1083216690, contact = 0.6, stride = 7.5, lean = 6 }, -- long bounding lunges, arms wide
	{ name = "Hunter", id = 616117076, contact = 0.06, stride = 6.4, lean = 16 }, -- fists driving, big shoulder twist
	{ name = "Runner", id = 2510198475, contact = 0.67, stride = 5.5, lean = 12 }, -- upright and natural
} :: { Style }

local FRAMES = 32
local PARTS = {
	LowerTorso = "Root", UpperTorso = "Waist", Head = "Neck",
	RightUpperArm = "RightShoulder", RightLowerArm = "RightElbow", RightHand = "RightWrist",
	LeftUpperArm = "LeftShoulder", LeftLowerArm = "LeftElbow", LeftHand = "LeftWrist",
	RightUpperLeg = "RightHip", RightLowerLeg = "RightKnee", RightFoot = "RightAnkle",
	LeftUpperLeg = "LeftHip", LeftLowerLeg = "LeftKnee", LeftFoot = "LeftAnkle",
}
local baked: { [string]: { Frame } } = {}

local function bake(style: Style): { Frame }
	local clip = AnimationClipProvider:GetAnimationClipAsync("rbxassetid://" .. style.id)
	assert(clip:IsA("KeyframeSequence"), "not a keyframe clip")
	local keys: { { time: number, pose: Frame } } = {}
	for _, key in (clip :: KeyframeSequence):GetKeyframes() do
		local pose: Frame = {}
		for _, p in key:GetDescendants() do
			local joint = PARTS[p.Name]
			if joint and p:IsA("Pose") then
				pose[joint] = p.CFrame
			end
		end
		table.insert(keys, { time = (key :: Keyframe).Time, pose = pose })
	end
	table.sort(keys, function(a, b)
		return a.time < b.time
	end)
	assert(#keys > 2, "empty clip")
	local length = keys[#keys].time
	local raw: { Frame } = {}
	for i = 1, FRAMES do
		local t = ((i - 1) / FRAMES + style.contact) % 1 * length
		local k = 1
		while k < #keys - 1 and keys[k + 1].time <= t do
			k += 1
		end
		local a, b = keys[k], keys[k + 1]
		local u = math.clamp((t - a.time) / math.max(b.time - a.time, 1e-4), 0, 1)
		local frame: Frame = {}
		for _, joint in PARTS do
			local from = a.pose[joint] or CFrame.identity
			frame[joint] = from:Lerp(b.pose[joint] or from, u)
		end
		raw[i] = frame
	end
	-- round off the corners between keys
	local frames: { Frame } = {}
	for i = 1, FRAMES do
		local before, after = raw[(i - 2) % FRAMES + 1], raw[i % FRAMES + 1]
		local frame: Frame = {}
		for joint, cf in raw[i] do
			frame[joint] = cf:Lerp(before[joint]:Lerp(after[joint], 0.5), 0.4)
		end
		frames[i] = frame
	end
	return frames
end

--- Load every style in the background.
function Clips.load()
	for _, style in Clips.styles do
		task.spawn(function()
			for try = 1, 3 do
				local ok, result = pcall(bake, style)
				if ok then
					baked[style.name] = result
					return
				elseif try == 3 then
					warn(`[Hollow] run style {style.name} not loaded: {result}`)
				end
				task.wait(2 * try)
			end
		end)
	end
end

--- The style called `name`, once it has loaded.
function Clips.get(name: string): Style?
	if not baked[name] then
		return nil
	end
	for _, style in Clips.styles do
		if style.name == name then
			return style
		end
	end
	return nil
end

--- Write the pose at `phase` (0 = right foot lands) into `pose`, as joint transforms.
function Clips.sample(name: string, phase: number, pose: Frame)
	local frames = baked[name]
	local at = phase % 1 * FRAMES
	local i = math.floor(at)
	local a, b = frames[i % FRAMES + 1], frames[(i + 1) % FRAMES + 1]
	for joint, cf in a do
		pose[joint] = cf:Lerp(b[joint], at - i)
	end
end

return Clips
