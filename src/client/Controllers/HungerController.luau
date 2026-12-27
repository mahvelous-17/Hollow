--!strict
-- HungerController: what hunger feels like. Reads the "Hunger" Player attribute (0 fed .. 100 starving).
--  >= HUNGRY   : stomach growls every so often, HUD pulse
--  >= STARVING : heartbeat, desaturated vision that pulses red at the edges, the occasional growl
-- The meter itself is drawn by the foundation HUDController; this only adds the body horror.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Settings = require(ReplicatedStorage.Hollow.Prologue.Settings)
local Sounds = require(ReplicatedStorage.Hollow.Prologue.Sounds)
local H = Settings.HUNGER

local HungerController = {}

local player = Players.LocalPlayer
local hud: any = nil
local cc: ColorCorrectionEffect
local edge: Frame
local heartbeat: Sound
local growl: Sound
local lastHunger = 0
local nextGrowl = 0
local suppressUntil = 0
local growlToken = 0
local GROWL_LENGTH = 3.2

local function makeSound(id: string, vol: number, looped: boolean): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol
	s.Looped = looped
	s.Parent = SoundService
	return s
end

local function flash()
	if hud and hud.flash then
		pcall(hud.flash, "Hunger")
	end
end

-- plays the growl now (also used by the wake-up)
function HungerController.growl(volume: number?)
	growl.Volume = volume or 0.9
	growl.PlaybackSpeed = 0.92 + math.random() * 0.16
	growl.TimePosition = 0
	growl:Play()
	-- the source clip is a long take of several growls; play one
	growlToken += 1
	local mine = growlToken
	task.delay(GROWL_LENGTH, function()
		if growlToken == mine then
			growl:Stop()
		end
	end)
	flash()
end

-- the wake-up handles its own growls; keep the ambient ones quiet until then
function HungerController.suppress(seconds: number)
	suppressUntil = os.clock() + seconds
end

local function buildEdge(): Frame
	local gui = Instance.new("ScreenGui")
	gui.Name = "HollowHungerFX"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")
	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Parent = gui
	-- four gradient strips make a red vignette without any image asset
	local specs = {
		{ UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 0), 90 },
		{ UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 0.68), -90 },
		{ UDim2.fromScale(0.25, 1), UDim2.fromScale(0, 0), 0 },
		{ UDim2.fromScale(0.25, 1), UDim2.fromScale(0.75, 0), 180 },
	}
	for _, s in ipairs(specs) do
		local f = Instance.new("Frame")
		f.Size = s[1]
		f.Position = s[2]
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(110, 0, 8)
		f.BackgroundTransparency = 0
		local g = Instance.new("UIGradient")
		g.Rotation = s[3]
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = f
		f.Parent = root
	end
	root.Visible = false
	return root
end

local function setEdgeAlpha(a: number)
	edge.Visible = a > 0.01
	for _, f in ipairs(edge:GetChildren()) do
		if f:IsA("Frame") then
			f.BackgroundTransparency = 1 - a
		end
	end
end

function HungerController.init()
	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "HollowHunger"
	cc.Parent = Lighting
	heartbeat = makeSound(Sounds.Heartbeat, 0, true)
	growl = makeSound(Sounds.StomachGrowl, 0.9, false)
	local ok, mod = pcall(function()
		return require(script.Parent:FindFirstChild("HUDController") :: ModuleScript)
	end)
	if ok then
		hud = mod
	end
end

function HungerController.start()
	edge = buildEdge()
	heartbeat:Play()
	nextGrowl = os.clock() + 20
	RunService.Heartbeat:Connect(function()
		local hunger = (player:GetAttribute("Hunger") :: number?) or 0
		local now = os.clock()
		-- threshold crossings pulse the HUD
		if (lastHunger < H.HUNGRY and hunger >= H.HUNGRY) or (lastHunger < H.STARVING and hunger >= H.STARVING) then
			flash()
		end
		lastHunger = hunger
		-- starving: heartbeat + vision
		local s = math.clamp((hunger - H.STARVING) / (100 - H.STARVING), 0, 1)
		local pulse = (math.sin(now * 2 * math.pi * 1.25) + 1) / 2 -- ~75 bpm
		heartbeat.Volume = s > 0 and (0.25 + 0.45 * s) or 0
		cc.Saturation = -0.35 * s
		cc.TintColor = Color3.new(1, 1 - 0.06 * s * pulse, 1 - 0.08 * s * pulse)
		setEdgeAlpha(s > 0 and (0.12 + 0.28 * s) * (0.5 + 0.5 * pulse) or 0)
		-- growls
		if hunger >= H.HUNGRY and now > nextGrowl and now > suppressUntil then
			HungerController.growl(0.55 + 0.4 * math.clamp((hunger - H.HUNGRY) / 40, 0, 1))
			local gap = hunger >= H.STARVING and math.random(14, 26) or math.random(35, 70)
			nextGrowl = now + gap
		end
	end)
end

return HungerController
