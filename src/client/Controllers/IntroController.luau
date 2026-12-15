--!strict
-- IntroController: the wake-up in apartment 302 (client side of PrologueService).
--   02:45. Black. Rain on the glass. Eyes open on the ceiling. A train comes, light from its windows
--   sweeps across the room, everything rattles. It passes. Silence. The stomach growls. "...Hungry."
-- Then control comes back with the objective "Find something to eat". The fridge (server prompt) only
-- has human food, which the body rejects; the objective becomes "Go outside". Leaving the building is
-- PrologueStage "Outside", where the hunt thread takes over.
-- Also owns the small subtitle / objective UI used by these beats.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Hollow.Net)
local Settings = require(ReplicatedStorage.Hollow.Prologue.Settings)
local Sounds = require(ReplicatedStorage.Hollow.Prologue.Sounds)

local IntroController = {}

local player = Players.LocalPlayer
local Camera: any = nil
local Trains: any = nil
local Hunger: any = nil
local Hud: any = nil

local gui: ScreenGui
local black: Frame
local subtitle: TextLabel
local objective: TextLabel
local clockLabel: TextLabel
local playing = false

------------------------------------------------------------------ UI
local function label(parent: Instance, size: UDim2, pos: UDim2, anchor: Vector2, font: Enum.Font, textSize: number): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.AnchorPoint = anchor
	t.Font = font
	t.TextSize = textSize
	t.TextColor3 = Color3.fromRGB(232, 228, 220)
	t.TextStrokeTransparency = 0.6
	t.TextTransparency = 1
	t.TextStrokeColor3 = Color3.new(0, 0, 0)
	t.Text = ""
	t.Parent = parent
	return t
end

local function buildUI()
	gui = Instance.new("ScreenGui")
	gui.Name = "HollowPrologue"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.Parent = player:WaitForChild("PlayerGui")
	black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.Parent = gui
	subtitle = label(gui, UDim2.new(0.7, 0, 0, 40), UDim2.fromScale(0.5, 0.86), Vector2.new(0.5, 0.5), Enum.Font.GothamMedium, 22)
	subtitle.TextWrapped = true
	objective = label(gui, UDim2.new(0, 420, 0, 26), UDim2.new(0, 28, 0, 64), Vector2.zero, Enum.Font.GothamBold, 17)
	objective.TextXAlignment = Enum.TextXAlignment.Left
	objective.TextColor3 = Color3.fromRGB(214, 196, 160)
	clockLabel = label(gui, UDim2.new(0, 200, 0, 40), UDim2.new(1, -40, 1, -40), Vector2.new(1, 1), Enum.Font.Code, 28)
	clockLabel.TextColor3 = Color3.fromRGB(200, 60, 50)
end

local function fade(obj: GuiObject, prop: string, goal: number, t: number)
	TweenService:Create(obj, TweenInfo.new(t, Enum.EasingStyle.Sine), { [prop] = goal }):Play()
end

function IntroController.say(text: string, hold: number?)
	subtitle.Text = text
	fade(subtitle, "TextTransparency", 0, 0.4)
	fade(subtitle, "TextStrokeTransparency", 0.6, 0.4)
	local mine = text
	task.delay(hold or 3, function()
		if subtitle.Text == mine then
			fade(subtitle, "TextTransparency", 1, 0.8)
			fade(subtitle, "TextStrokeTransparency", 1, 0.8)
		end
	end)
end

function IntroController.setObjective(text: string?)
	if not text or text == "" then
		fade(objective, "TextTransparency", 1, 0.6)
		return
	end
	objective.Text = "◆  " .. text
	objective.TextTransparency = 1
	fade(objective, "TextTransparency", 0, 0.8)
end

local function oneShot(id: string, vol: number)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol
	s.Parent = SoundService
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	return s
end

------------------------------------------------------------------ wake-up
local function apartmentMarker(name: string): BasePart?
	local lab = workspace:FindFirstChild("_HeroLab")
	local m = lab and lab:FindFirstChild("Prologue")
	m = m and m:FindFirstChild("Apartment")
	m = m and m:FindFirstChild("Markers")
	return m and m:FindFirstChild(name) :: BasePart?
end

local function setCharacterHidden(hidden: boolean)
	local char = player.Character
	if not char then
		return
	end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = hidden and 1 or 0
		end
	end
end

-- cutscene UI: hide every other ScreenGui (HUD, combat bar, ...) and bring back only what we hid
local hiddenGuis: { ScreenGui } = {}
local guiWatch: RBXScriptConnection? = nil
local function hideOtherUI(hide: boolean)
	local pg = player:WaitForChild("PlayerGui")
	if Hud and Hud.setVisible then
		pcall(Hud.setVisible, not hide)
	end
	if hide then
		local function consider(g: Instance)
			if g:IsA("ScreenGui") and g ~= gui and g.Enabled then
				g.Enabled = false
				table.insert(hiddenGuis, g)
			end
		end
		for _, g in ipairs(pg:GetChildren()) do
			consider(g)
		end
		guiWatch = pg.ChildAdded:Connect(consider)
	else
		if guiWatch then
			guiWatch:Disconnect()
			guiWatch = nil
		end
		for _, g in ipairs(hiddenGuis) do
			if g.Parent then
				g.Enabled = true
			end
		end
		table.clear(hiddenGuis)
	end
end

local function playWakeUp()
	if playing then
		return
	end
	playing = true
	local bed = apartmentMarker("BedHead")
	local look = apartmentMarker("WindowLook")
	local cam = workspace.CurrentCamera
	if not (bed and look and cam) then
		Net.event("Prologue", "IntroDone"):FireServer()
		playing = false
		return
	end
	if Hunger and Hunger.suppress then
		Hunger.suppress(40)
	end
	Lighting.ClockTime = Settings.NIGHT_CLOCK
	if Camera and Camera.setScripted then
		Camera.setScripted(true)
	end
	cam.CameraType = Enum.CameraType.Scriptable
	setCharacterHidden(true)
	hideOtherUI(true)
	black.BackgroundTransparency = 0
	clockLabel.Text = "02:45"

	-- lying on the bed: looking at the ceiling, head turned slightly toward the window
	local eye = bed.Position + Vector3.new(0.4, 0.5, -0.4)
	local up = eye + Vector3.new(0.35, 3, 0.5)
	local towardWindow = look.Position
	local lookTarget = up
	local shakeAmp = 0
	local t0 = os.clock()
	local conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		local breathe = math.sin(t * 1.4) * 0.04
		local rumble = Trains and Trains.rumble or 0
		local amp = math.max(shakeAmp, rumble * 0.9)
		local shake = Vector3.new(math.noise(t * 18, 1) * amp, math.noise(t * 18, 2) * amp, math.noise(t * 18, 3) * amp) * 0.12
		cam.CFrame = CFrame.lookAt(eye + Vector3.new(0, breathe, 0) + shake, lookTarget + shake * 4)
	end)
	local function lookAt(target: Vector3, dur: number)
		local from = lookTarget
		local s = os.clock()
		task.spawn(function()
			while os.clock() - s < dur do
				local a = (os.clock() - s) / dur
				a = a * a * (3 - 2 * a)
				lookTarget = from:Lerp(target, a)
				task.wait()
			end
			lookTarget = target
		end)
	end

	-- 0s: black, rain, the clock
	fade(clockLabel, "TextTransparency", 0, 1.2)
	task.wait(2.4)
	fade(clockLabel, "TextTransparency", 1, 1.0)
	-- 3s: eyes open (two slow blinks)
	fade(black, "BackgroundTransparency", 0.35, 1.2)
	task.wait(1.3)
	fade(black, "BackgroundTransparency", 0.9, 0.25)
	task.wait(0.35)
	fade(black, "BackgroundTransparency", 0.1, 0.2)
	task.wait(0.4)
	fade(black, "BackgroundTransparency", 1, 1.6)
	-- the train: front passes the apartment (x ~48) about 6.5 s from now on the near track
	if Trains and Trains.spawnLocal then
		Trains.spawnLocal("S", 30, 6.5)
	end
	task.wait(3.5)
	lookAt(towardWindow, 2.5) -- the light pulls the eyes to the window
	task.wait(6.5)
	-- 14s: it's gone. Back to the ceiling. Quiet.
	lookAt(up, 3)
	task.wait(3.2)
	-- the hunger
	shakeAmp = 0.35
	if Hunger and Hunger.growl then
		Hunger.growl(1)
	else
		oneShot(Sounds.StomachGrowl, 1)
	end
	lookAt(eye + Vector3.new(1.2, -0.6, -2.5), 1.2) -- glance down at the stomach
	task.wait(0.8)
	shakeAmp = 0
	IntroController.say("...", 1.2)
	task.wait(1.6)
	IntroController.say("Hungry.", 2.4)
	task.wait(3)
	if Hunger and Hunger.growl then
		Hunger.growl(0.7)
	end
	IntroController.say("When did I last eat?", 2.6)
	task.wait(2.8)
	-- sit up and hand control back
	fade(black, "BackgroundTransparency", 0, 0.5)
	task.wait(0.6)
	conn:Disconnect()
	setCharacterHidden(false)
	hideOtherUI(false)
	cam.CameraType = Enum.CameraType.Custom
	if Camera and Camera.setScripted then
		Camera.setScripted(false)
	end
	Net.event("Prologue", "IntroDone"):FireServer()
	fade(black, "BackgroundTransparency", 1, 0.8)
	IntroController.setObjective("Find something to eat")
	playing = false
end

------------------------------------------------------------------ beats
local function onBeat(kind: string)
	if kind == "Fridge" then
		task.spawn(function()
			IntroController.say("Leftovers. Rice, an egg, something wrapped in plastic.", 2.6)
			task.wait(2.8)
			IntroController.say("It smells like rot. All of it.", 2.2)
			task.wait(2.0)
			oneShot(Sounds.Retch, 0.9)
			if Camera and Camera.shake then
				pcall(Camera.shake, 2.5, 0.6)
			end
			local cc = Instance.new("ColorCorrectionEffect")
			cc.TintColor = Color3.fromRGB(200, 230, 170)
			cc.Saturation = -0.3
			cc.Parent = Lighting
			TweenService:Create(cc, TweenInfo.new(2.5), { TintColor = Color3.new(1, 1, 1), Saturation = 0 }):Play()
			task.delay(2.6, function()
				cc:Destroy()
			end)
			task.wait(1.2)
			IntroController.say("I can't keep it down. Not anymore.", 2.8)
			task.wait(3)
			if player:GetAttribute("PrologueStage") == "Apartment" then
				IntroController.setObjective("Go outside")
			end
		end)
	end
end

local function onStage()
	local stage = player:GetAttribute("PrologueStage")
	if stage == "Intro" then
		task.spawn(playWakeUp)
	elseif stage == "Outside" then
		IntroController.setObjective(nil)
	elseif stage == nil or stage == "Done" then
		IntroController.setObjective(nil)
	end
	-- keep the prologue at night locally until the hunt is over
	if stage ~= nil and stage ~= "Done" then
		Lighting.ClockTime = Settings.NIGHT_CLOCK
	end
end

function IntroController.init()
	local function try(name: string): any
		local m = script.Parent:FindFirstChild(name)
		if not m then
			return nil
		end
		local ok, mod = pcall(require, m :: ModuleScript)
		return ok and mod or nil
	end
	Camera = try("CameraController")
	Trains = try("TrainController")
	Hunger = try("HungerController")
	Hud = try("HUDController")
end

function IntroController.start()
	buildUI()
	Net.event("Prologue", "Beat").OnClientEvent:Connect(function(kind)
		if typeof(kind) == "string" then
			onBeat(kind)
		end
	end)
	player:GetAttributeChangedSignal("PrologueStage"):Connect(onStage)
	-- the stage may already be set when we get here; wait for the character so the camera is valid
	if not player.Character then
		player.CharacterAdded:Wait()
	end
	onStage()
end

return IntroController
