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
local ContentProvider = game:GetService("ContentProvider")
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

-- critically damped spring step (works for numbers and Vector3s): no overshoot, no stair-steps
local function crit(x: any, v: any, goal: any, w: number, dt: number): (any, any)
	local e = math.exp(-w * dt)
	local d = x - goal
	local k = (v + d * w) * dt
	return goal + (d + k) * e, (v - k * w) * e
end

-- everything the first frame needs, so the fade-in doesn't hitch on streaming meshes and sounds
local function preload(timeout: number)
	local list: { Instance } = {}
	local lab = workspace:FindFirstChild("_HeroLab")
	local apt = lab and lab:FindFirstChild("Prologue")
	apt = apt and apt:FindFirstChild("Apartment")
	local unit = apt and apt:FindFirstChild("Unit302")
	if unit then
		table.insert(list, unit)
	end
	local props = ReplicatedStorage:FindFirstChild("HollowProps")
	local train = props and props:FindFirstChild("Train")
	if train then
		table.insert(list, train)
	end
	for _, s in ipairs(SoundService:GetChildren()) do
		if s:IsA("Sound") then
			table.insert(list, s)
		end
	end
	local done = false
	task.spawn(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
		done = true
	end)
	local t0 = os.clock()
	while not done and os.clock() - t0 < timeout do
		task.wait()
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
	local fov0 = cam.FieldOfView

	-- Camera rig, driven once per rendered frame right after the engine camera step. The timeline
	-- below only sets goals; springs carry the head between them, so nothing steps or snaps.
	local eye = bed.Position + Vector3.new(0.4, 0.5, -0.4)
	local up = eye + Vector3.new(0.35, 3, 0.5)
	local towardWindow = look.Position
	local rig = {
		look = up, lookVel = Vector3.zero, lookGoal = up, lookW = 2.0,
		amp = 0, ampVel = 0, ampGoal = 0,
		fov = 62, fovGoal = 62, fovVel = 0,
	}
	local t0 = os.clock()
	RunService:BindToRenderStep("HollowIntroCam", Enum.RenderPriority.Camera.Value + 10, function(dt: number)
		dt = math.min(dt, 1 / 20) -- a long frame must not fling the springs
		local t = os.clock() - t0
		rig.look, rig.lookVel = crit(rig.look, rig.lookVel, rig.lookGoal, rig.lookW, dt)
		local rumble = Trains and Trains.rumble or 0
		rig.amp, rig.ampVel = crit(rig.amp, rig.ampVel, math.max(rig.ampGoal, rumble * 0.9), 6, dt)
		rig.fov, rig.fovVel = crit(rig.fov, rig.fovVel, rig.fovGoal, 1.5, dt)
		-- breathing: a slow rise and fall with a little pitch
		local breath = math.sin(t * 1.3)
		local pos = eye + Vector3.new(0, breath * 0.045, 0)
		-- shake as rotation from layered low-frequency noise (smooth, not per-frame random)
		local a = rig.amp
		local pitch = (math.noise(t * 6.5, 1.3) + math.noise(t * 17, 7.1) * 0.3) * a + breath * 0.25
		local yaw = (math.noise(t * 6.5, 4.7) + math.noise(t * 17, 2.9) * 0.3) * a
		local roll = math.noise(t * 4, 9.2) * a * 0.5
		cam.CFrame = CFrame.lookAt(pos, rig.look) * CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
		cam.FieldOfView = rig.fov
	end)
	local function lookAt(target: Vector3, speed: number)
		rig.lookGoal = target
		rig.lookW = speed
	end

	-- 0s: black, rain, the clock (the scene loads behind it)
	fade(clockLabel, "TextTransparency", 0, 1.2)
	local tClock = os.clock()
	preload(6)
	task.wait(math.max(0, 2.4 - (os.clock() - tClock)))
	fade(clockLabel, "TextTransparency", 1, 1.0)
	-- eyes open: two slow blinks
	fade(black, "BackgroundTransparency", 0.35, 1.2)
	task.wait(1.3)
	fade(black, "BackgroundTransparency", 0.9, 0.3)
	task.wait(0.45)
	fade(black, "BackgroundTransparency", 0.15, 0.22)
	task.wait(0.4)
	fade(black, "BackgroundTransparency", 1, 1.6)
	-- the train: front passes the apartment about 6.5 s from now on the near track
	if Trains and Trains.spawnLocal then
		Trains.spawnLocal("S", 30, 6.5)
	end
	task.wait(3.2)
	lookAt(towardWindow, 1.4) -- the light pulls the eyes to the window
	rig.fovGoal = 58
	task.wait(6.8)
	-- it's gone. Back to the ceiling. Quiet.
	lookAt(up, 1.2)
	rig.fovGoal = 62
	task.wait(3.2)
	-- the hunger
	rig.ampGoal = 0.6
	if Hunger and Hunger.growl then
		Hunger.growl(1)
	else
		oneShot(Sounds.StomachGrowl, 1)
	end
	lookAt(eye + Vector3.new(1.2, -0.6, -2.5), 3.2) -- glance down at the stomach
	task.wait(0.9)
	rig.ampGoal = 0
	IntroController.say("...", 1.2)
	task.wait(1.6)
	lookAt(up + Vector3.new(0.6, 0, 0.4), 1.6)
	IntroController.say("Hungry.", 2.4)
	task.wait(3)
	if Hunger and Hunger.growl then
		Hunger.growl(0.7)
	end
	IntroController.say("When did I last eat?", 2.6)
	task.wait(2.8)
	-- sit up: the eyes close for a moment and open on the player
	fade(black, "BackgroundTransparency", 0, 0.35)
	task.wait(0.4)
	RunService:UnbindFromRenderStep("HollowIntroCam")
	cam.FieldOfView = fov0
	setCharacterHidden(false)
	hideOtherUI(false)
	-- start the gameplay camera from a normal over-the-shoulder pose, not from the pillow (the
	-- follow camera keeps the pitch it is handed, which looked straight up from the floor)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
		cam.CFrame = CFrame.lookAt(root.Position - look * 7 + Vector3.new(0, 2.8, 0), root.Position + Vector3.new(0, 1.5, 0))
	end
	cam.CameraType = Enum.CameraType.Custom
	if Camera and Camera.setScripted then
		Camera.setScripted(false)
	end
	Net.event("Prologue", "IntroDone"):FireServer()
	task.wait(0.15) -- one camera update behind the black, so the first visible frame is settled
	fade(black, "BackgroundTransparency", 1, 0.7)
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
