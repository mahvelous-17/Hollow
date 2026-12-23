--!strict
-- HuntController (client): everything the player sees and hears during the first hunt.
-- Objective line, dialogue with the inner voice, the feed/spare choice, a scent trail, the
-- Butcher's terror radius (heartbeat + vignette), chase music, hit and feed effects, vaulting,
-- hiding, and the short camera shots for the reveal and the "too light" ending.
-- Server side: ServerScriptService.Hollow.Services.HuntService
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Hunt"):WaitForChild("HuntConfig"))

local HuntController = {}

local CameraController: any = nil
local Cutscene: any = nil -- CutsceneCamera: per-frame follow shots with a smooth glide back
local gui: ScreenGui
local ui: { [string]: any } = {}
local sounds: { [string]: Sound } = {}
local butcher: Model? = nil
local stage = "Idle"
local trail: Folder? = nil
local highlight: Highlight? = nil
local injured = false
local hidden = false
local scripted = false
local choiceRemote: RemoteEvent
local dialogueToken = 0

local RED = Color3.fromRGB(196, 32, 40)
local PAPER = Color3.fromRGB(236, 230, 220)

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local o = Instance.new(class)
	for k, v in pairs(props) do
		(o :: any)[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end

-- UI ---------------------------------------------------------------------------------------
local function edge(name: string, size: UDim2, pos: UDim2, rot: number): Frame
	local f = new("Frame", { Name = name, Size = size, Position = pos, BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, BackgroundTransparency = 0 }, ui.vignette)
	new("UIGradient", {
		Rotation = rot,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
	}, f)
	return f
end

local function buildUi()
	gui = new("ScreenGui", { Name = "HollowHunt", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))

	-- vignette (terror radius / hiding)
	ui.vignette = new("CanvasGroup", { Name = "Vignette", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1 }, gui)
	edge("L", UDim2.fromScale(0.28, 1), UDim2.fromScale(0, 0), 0)
	edge("R", UDim2.fromScale(0.28, 1), UDim2.fromScale(0.72, 0), 180)
	edge("T", UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0), 90)
	edge("B", UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0.7), -90)

	-- red wash (hits, injured)
	ui.red = new("Frame", { Name = "Red", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(120, 0, 8), BackgroundTransparency = 1, BorderSizePixel = 0 }, gui)

	-- cinematic bars
	ui.barTop = new("Frame", { Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, -0.11), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, gui)
	ui.barBot = new("Frame", { Size = UDim2.new(1, 0, 0.11, 0), Position = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 }, gui)

	-- objective, top left
	local obj = new("Frame", { Name = "Objective", Size = UDim2.new(0, 520, 0, 70), Position = UDim2.new(0, 34, 0, 92), BackgroundTransparency = 1 }, gui)
	ui.objHead = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Text = "THE HUNT", TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = RED, TextTransparency = 1,
	}, obj)
	ui.objText = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 44), Position = UDim2.new(0, 0, 0, 20), BackgroundTransparency = 1, Text = "", TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Font = Enum.Font.GothamMedium, TextSize = 20,
		TextColor3 = PAPER, TextTransparency = 1, TextStrokeTransparency = 0.6,
	}, obj)
	ui.objLine = new("Frame", { Size = UDim2.new(0, 0, 0, 2), Position = UDim2.new(0, 0, 0, 17), BackgroundColor3 = RED, BorderSizePixel = 0 }, obj)

	-- dialogue, bottom centre
	local dlg = new("Frame", { Name = "Dialogue", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.new(0.62, 0, 0, 120), Position = UDim2.new(0.5, 0, 1, -48), BackgroundTransparency = 1 }, gui)
	ui.dlg = dlg
	ui.dlgBg = new("Frame", { Size = UDim2.new(1.3, 0, 1.5, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0 }, dlg)
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.35), NumberSequenceKeypoint.new(0.75, 0.35), NumberSequenceKeypoint.new(1, 1) }) }, ui.dlgBg)
	ui.speaker = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Text = "", Font = Enum.Font.GothamBold, TextSize = 15,
		TextColor3 = RED, TextTransparency = 1,
	}, dlg)
	ui.line = new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 80), Position = UDim2.new(0, 0, 0, 26), BackgroundTransparency = 1, Text = "", RichText = true, TextWrapped = true,
		Font = Enum.Font.Gotham, TextSize = 24, TextColor3 = PAPER, TextTransparency = 1, TextStrokeTransparency = 0.5, TextYAlignment = Enum.TextYAlignment.Top,
	}, dlg)

	-- choices
	ui.choices = new("Frame", { Name = "Choices", AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.new(0, 640, 0, 92), Position = UDim2.new(0.5, 0, 1, -190), BackgroundTransparency = 1, Visible = false }, gui)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 24), SortOrder = Enum.SortOrder.LayoutOrder }, ui.choices)

	-- toast (outcome), centre
	ui.toast = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0.6, 0, 0, 40), Position = UDim2.fromScale(0.5, 0.3), BackgroundTransparency = 1, Text = "",
		Font = Enum.Font.GothamMedium, TextSize = 26, TextColor3 = PAPER, TextTransparency = 1, TextStrokeTransparency = 0.4, RichText = true,
	}, gui)

	-- fade
	ui.fade = new("Frame", { Name = "Fade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 50 }, gui)
end

local function setObjective(text: string?)
	if not text or text == "" then
		tween(ui.objText, 0.4, { TextTransparency = 1 })
		tween(ui.objHead, 0.4, { TextTransparency = 1 })
		tween(ui.objLine, 0.4, { Size = UDim2.new(0, 0, 0, 2) })
		return
	end
	ui.objText.Text = text
	ui.objText.TextTransparency = 1
	tween(ui.objHead, 0.5, { TextTransparency = 0 })
	tween(ui.objLine, 0.6, { Size = UDim2.new(0, 64, 0, 2) })
	tween(ui.objText, 0.8, { TextTransparency = 0 })
end

local function toast(text: string, hold: number?)
	ui.toast.Text = text
	tween(ui.toast, 0.6, { TextTransparency = 0 })
	task.delay(hold or 3, function()
		if ui.toast.Text == text then
			tween(ui.toast, 1, { TextTransparency = 1 })
		end
	end)
end

local function bars(on: boolean)
	tween(ui.barTop, 0.6, { Position = UDim2.fromScale(0, on and 0 or -0.11) })
	tween(ui.barBot, 0.6, { Position = UDim2.fromScale(0, on and 0.89 or 1) })
end

local function fade(out: boolean, t: number)
	tween(ui.fade, t, { BackgroundTransparency = out and 0 or 1 }, Enum.EasingStyle.Sine)
end

local function redFlash(peak: number, t: number)
	ui.red.BackgroundTransparency = 1 - peak
	tween(ui.red, t, { BackgroundTransparency = injured and 0.88 or 1 }, Enum.EasingStyle.Sine)
end

-- dialogue: lines arrive with their durations from the server
local function showLines(lines: { any })
	dialogueToken += 1
	local token = dialogueToken
	tween(ui.dlgBg, 0.4, { BackgroundTransparency = 0 })
	for _, l in ipairs(lines) do
		if token ~= dialogueToken then
			return
		end
		local inner = l.speaker == ""
		ui.speaker.Text = inner and "" or string.upper(l.speaker)
		ui.speaker.TextTransparency = 0
		local text = l.text
		local shown = ""
		ui.line.TextTransparency = 0
		ui.line.TextColor3 = inner and Color3.fromRGB(196, 190, 182) or PAPER
		-- typewriter
		local n = utf8.len(text) or #text
		local per = math.min(0.028, (l.time * 0.45) / math.max(n, 1))
		local i = 0
		for _, code in utf8.codes(text) do
			if token ~= dialogueToken then
				return
			end
			i += 1
			shown ..= utf8.char(code)
			ui.line.Text = inner and ("<i>" .. shown .. "</i>") or shown
			if i % 2 == 0 then
				task.wait(per * 2)
			end
		end
		task.wait(math.max(0.2, l.time - n * per))
	end
	if token == dialogueToken then
		tween(ui.line, 0.4, { TextTransparency = 1 })
		tween(ui.speaker, 0.4, { TextTransparency = 1 })
		tween(ui.dlgBg, 0.6, { BackgroundTransparency = 1 })
	end
end

local function clearChoices()
	for _, c in ipairs(ui.choices:GetChildren()) do
		if c:IsA("GuiButton") then
			c:Destroy()
		end
	end
	ui.choices.Visible = false
end

local choiceConn: RBXScriptConnection? = nil
local function showChoices(choices: { any })
	clearChoices()
	local picked = false
	local function pick(id: string)
		if picked then
			return
		end
		picked = true
		choiceRemote:FireServer(id)
		clearChoices()
		if choiceConn then
			choiceConn:Disconnect()
			choiceConn = nil
		end
		UserInputService.MouseIconEnabled = true
	end
	for i, c in ipairs(choices) do
		local b = new("TextButton", {
			Name = c.id, LayoutOrder = i, Size = UDim2.new(0, 290, 0, 84), BackgroundColor3 = Color3.fromRGB(14, 12, 12), BackgroundTransparency = 0.15,
			AutoButtonColor = false, Text = "", BorderSizePixel = 0,
		}, ui.choices)
		new("UIStroke", { Color = c.id == "feed" and RED or Color3.fromRGB(150, 150, 150), Thickness = 1.5, Transparency = 0.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		new("TextLabel", {
			Size = UDim2.new(1, -24, 0, 30), Position = UDim2.new(0, 12, 0, 12), BackgroundTransparency = 1, Text = string.format("%d   %s", i, string.upper(c.label)),
			Font = Enum.Font.GothamBold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = c.id == "feed" and Color3.fromRGB(240, 90, 90) or PAPER,
		}, b)
		new("TextLabel", {
			Size = UDim2.new(1, -24, 0, 24), Position = UDim2.new(0, 12, 0, 46), BackgroundTransparency = 1, Text = c.hint,
			Font = Enum.Font.Gotham, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(170, 166, 160),
		}, b)
		b.MouseEnter:Connect(function()
			tween(b, 0.15, { BackgroundTransparency = 0 })
		end)
		b.MouseLeave:Connect(function()
			tween(b, 0.15, { BackgroundTransparency = 0.15 })
		end)
		b.Activated:Connect(function()
			pick(c.id)
		end)
	end
	ui.choices.Visible = true
	UserInputService.MouseIconEnabled = true
	choiceConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local idx = (input.KeyCode == Enum.KeyCode.One or input.KeyCode == Enum.KeyCode.ButtonX) and 1
			or (input.KeyCode == Enum.KeyCode.Two or input.KeyCode == Enum.KeyCode.ButtonY) and 2
			or nil
		if idx and choices[idx] then
			pick(choices[idx].id)
		end
	end)
end

-- camera -----------------------------------------------------------------------------------
local function setScripted(on: boolean)
	scripted = on
	if CameraController and CameraController.setScripted then
		CameraController.setScripted(on)
	else
		workspace.CurrentCamera.CameraType = on and Enum.CameraType.Scriptable or Enum.CameraType.Custom
	end
end

local function shake(i: number, d: number)
	if CameraController and CameraController.shake then
		CameraController.shake(i, d)
		return
	end
	task.spawn(function()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum then
			return
		end
		local t0 = os.clock()
		while os.clock() - t0 < d do
			local k = (1 - (os.clock() - t0) / d) * i
			hum.CameraOffset = Vector3.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
			RunService.RenderStepped:Wait()
		end
		hum.CameraOffset = Vector3.zero
	end)
end

local function headOf(m: Instance?): BasePart?
	if not m then
		return nil
	end
	return (m:FindFirstChild("Head") or m:FindFirstChild("HumanoidRootPart") or (m:IsA("BasePart") and m or nil)) :: BasePart?
end

-- over-the-shoulder two-shot: camera behind the player's shoulder, looking at `focus`
local function shot(focus: Instance?, low: boolean?, dur: number?)
	if Cutscene and headOf(focus) then
		scripted = true
		Cutscene.follow(focus, { low = low == true, time = dur or 0.8 })
		return
	end
	local char = player.Character
	local myHead = char and char:FindFirstChild("Head") :: BasePart?
	local fh = headOf(focus)
	if not myHead or not fh then
		return
	end
	setScripted(true)
	local cam = workspace.CurrentCamera
	local me = myHead.Position
	local to = fh.Position
	local dir = Vector3.new(to.X - me.X, 0, to.Z - me.Z)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, -1)
	local right = dir:Cross(Vector3.yAxis)
	local pos
	if low then
		pos = me + dir * 1.2 - Vector3.new(0, 1.8, 0) + right * 1.2
	else
		pos = me - dir * 4.2 + right * 2.1 + Vector3.new(0, 0.7, 0)
	end
	tween(cam, dur or 0.8, { CFrame = CFrame.lookAt(pos, to - Vector3.new(0, low and 0 or 0.4, 0)) }, Enum.EasingStyle.Sine)
	tween(cam, dur or 0.8, { FieldOfView = low and 62 or 52 })
end

local function releaseShot()
	if scripted and Cutscene and Cutscene.isActive() then
		scripted = false
		Cutscene.release(0.6)
		return
	end
	if scripted then
		tween(workspace.CurrentCamera, 0.5, { FieldOfView = 70 })
		setScripted(false)
	end
end

-- audio ------------------------------------------------------------------------------------
local function makeSound(name: string, id: string, vol: number, looped: boolean): Sound
	local s = new("Sound", { Name = "Hunt" .. name, SoundId = id, Volume = vol, Looped = looped }, SoundService)
	sounds[name] = s
	return s
end

local function play(name: string, vol: number?, speed: number?)
	local s = sounds[name]
	if s then
		if vol then
			s.Volume = vol
		end
		s.PlaybackSpeed = speed or 1
		s:Play()
	end
end

-- scent trail: faint dark-red wisps along the path, and the prey "glows" to your senses
local function clearTrail()
	if trail then
		trail:Destroy()
		trail = nil
	end
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
end

local function makeTrail(points: { Vector3 }, target: Instance?)
	clearTrail()
	local f = new("Folder", { Name = "HuntScent" }, workspace)
	trail = f
	local last: Vector3? = nil
	for _, p in ipairs(points) do
		if last then
			local seg = p - last
			local n = math.max(1, math.floor(seg.Magnitude / 3.5))
			for k = 0, n - 1 do
				local pos = last + seg * (k / n) + Vector3.new(0, 1.2, 0)
				local a = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2), CFrame = CFrame.new(pos) }, f)
				new("ParticleEmitter", {
					Texture = "rbxasset://textures/particles/smoke_main.dds",
					Color = ColorSequence.new(Color3.fromRGB(150, 20, 30), Color3.fromRGB(60, 0, 10)),
					LightEmission = 0.6,
					LightInfluence = 0,
					Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.75), NumberSequenceKeypoint.new(1, 1) }),
					Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1.8) }),
					Lifetime = NumberRange.new(1.6, 2.6),
					Rate = 3,
					Speed = NumberRange.new(0.3, 0.8),
					SpreadAngle = Vector2.new(180, 180),
					Rotation = NumberRange.new(0, 360),
					RotSpeed = NumberRange.new(-20, 20),
					Acceleration = Vector3.new(0, 0.4, 0),
				}, a)
			end
		end
		last = p
	end
	if target then
		highlight = new("Highlight", {
			Adornee = target,
			FillColor = Color3.fromRGB(160, 20, 30),
			FillTransparency = 0.85,
			OutlineColor = Color3.fromRGB(230, 60, 60),
			OutlineTransparency = 0.45,
			DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
		}, f)
	end
end

-- custom prompt look (prompts with HuntPrompt=true use Style Custom) --------------------------
local function promptUi(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): BillboardGui
	local bb = new("BillboardGui", { Name = "HuntPrompt", Size = UDim2.fromOffset(190, 48), AlwaysOnTop = true, LightInfluence = 0, StudsOffset = Vector3.new(0, 1.2, 0), Adornee = prompt.Parent }, player:WaitForChild("PlayerGui"))
	local key = new("TextLabel", {
		Size = UDim2.fromOffset(38, 38), Position = UDim2.fromOffset(0, 5), BackgroundColor3 = Color3.fromRGB(14, 12, 12), BackgroundTransparency = 0.1,
		Text = inputType == Enum.ProximityPromptInputType.Gamepad and "X" or (inputType == Enum.ProximityPromptInputType.Touch and "TAP" or prompt.KeyboardKeyCode.Name),
		Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = PAPER,
	}, bb)
	new("UICorner", { CornerRadius = UDim.new(0, 6) }, key)
	new("UIStroke", { Color = RED, Thickness = 1.5 }, key)
	local fill = new("Frame", { Size = UDim2.new(0, 0, 0, 3), Position = UDim2.new(0, 0, 1, -3), BackgroundColor3 = RED, BorderSizePixel = 0 }, key)
	local label = new("TextLabel", {
		Size = UDim2.new(1, -48, 1, 0), Position = UDim2.fromOffset(48, 0), BackgroundTransparency = 1, Text = string.upper(prompt.ActionText),
		Font = Enum.Font.GothamBold, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = PAPER, TextStrokeTransparency = 0.5,
	}, bb)
	-- "Hide" turns into "Leave" while the prompt is still shown
	local c0 = prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
		label.Text = string.upper(prompt.ActionText)
	end)
	local btn = new("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "" }, bb)
	btn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldBegin()
		end
	end)
	btn.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldEnd()
		end
	end)
	local c1 = prompt.PromptButtonHoldBegan:Connect(function()
		if prompt.HoldDuration > 0 then
			fill.Size = UDim2.new(0, 0, 0, 3)
			tween(fill, prompt.HoldDuration, { Size = UDim2.new(1, 0, 0, 3) }, Enum.EasingStyle.Linear)
		end
	end)
	local c2 = prompt.PromptButtonHoldEnded:Connect(function()
		fill.Size = UDim2.new(0, 0, 0, 3)
	end)
	bb.Destroying:Connect(function()
		c0:Disconnect()
		c1:Disconnect()
		c2:Disconnect()
	end)
	return bb
end

-- terror radius ----------------------------------------------------------------------------
local function terror(dt: number)
	local hb = sounds.Heartbeat
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local broot = butcher and butcher.Parent and butcher:FindFirstChild("HumanoidRootPart") :: BasePart?
	local k = 0
	if hrp and broot and (stage == "Chase" or stage == "Reveal" or stage == "Caught") then
		local d = (broot.Position - hrp.Position).Magnitude
		k = math.clamp(1 - d / Config.Butcher.TerrorRadius, 0, 1)
	end
	if hidden then
		k = math.max(k, 0.55)
	end
	if hb then
		if k > 0.01 and not hb.IsPlaying then
			hb:Play()
		end
		hb.Volume += ((k * 1.6) - hb.Volume) * math.min(1, dt * 4)
		hb.PlaybackSpeed = 0.9 + k * 0.6
		if hb.Volume < 0.02 and k <= 0.01 and hb.IsPlaying then
			hb:Stop()
		end
	end
	local target = 1 - math.clamp(k * 0.9 + (injured and 0.25 or 0), 0, 0.95)
	ui.vignette.GroupTransparency += (target - ui.vignette.GroupTransparency) * math.min(1, dt * 3)
end

-- events -----------------------------------------------------------------------------------
local function chaseMusic(on: boolean)
	local m = sounds.ChaseMusic
	if not m then
		return
	end
	if on then
		m.Volume = 0
		m.TimePosition = 0
		m:Play()
		tween(m, 1.5, { Volume = 0.55 })
	else
		local tw = tween(m, 3, { Volume = 0 })
		tw.Completed:Once(function()
			if m.Volume < 0.05 then
				m:Stop()
			end
		end)
	end
end

local function vault(data: any)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end
	local from: CFrame, to: CFrame, t: number = data.from, data.to, data.time
	local mid = from.Position:Lerp(to.Position, 0.5) + Vector3.new(0, 2.6, 0)
	hrp.Anchored = true
	local tw1 = tween(hrp, t * 0.5, { CFrame = CFrame.new(mid) * to.Rotation }, Enum.EasingStyle.Sine)
	tw1.Completed:Wait()
	local tw2 = tween(hrp, t * 0.5, { CFrame = to }, Enum.EasingStyle.Sine)
	tw2.Completed:Wait()
	hrp.Anchored = false
	hrp.AssemblyLinearVelocity = to.LookVector * 18
end

local handlers: { [string]: (any) -> () } = {}

handlers.Stage = function(d: any)
	stage = d.stage
	if d.objective ~= nil then
		setObjective(d.objective)
	end
	if d.stage == "Scent" or d.stage == "Larder" then
		makeTrail(d.scent or {}, d.target)
		releaseShot()
		bars(false)
	else
		clearTrail()
	end
	if d.stage == "Chase" then
		butcher = d.butcher
		releaseShot()
		bars(false)
		chaseMusic(true)
		shake(0.6, 0.5)
	elseif d.stage == "Done" then
		chaseMusic(false)
		injured = false
		hidden = false
		releaseShot()
		bars(false)
		tween(ui.red, 1, { BackgroundTransparency = 1 })
		local fed = d.outcome == "Fed"
		local line = (fed and "You fed on Mabuchi.  <font color='#e05050'>Morality ▼</font>" or "You let Mabuchi go.  <font color='#9fd0a0'>Morality ▲</font>")
		task.delay(1.5, function()
			toast(line, 5)
		end)
		task.delay(10, function()
			if stage == "Done" then
				setObjective(nil)
			end
		end)
	elseif d.stage == "Idle" then
		chaseMusic(false)
		releaseShot()
		bars(false)
		setObjective(nil)
		butcher = nil
	end
end

handlers.Dialogue = function(d: any)
	if d.focus and (stage == "Encounter" or stage == "Reveal" or stage == "Caught" or stage == "Escaping") then
		shot(d.focus, false)
		bars(true)
	end
	task.spawn(showLines, d.lines)
end

handlers.Choice = function(d: any)
	showChoices(d.choices)
end

handlers.Feed = function(d: any)
	clearChoices() -- a combat strike can start the feed while the cards are up
	bars(true)
	play("Feed", 1, 0.6)
	fade(true, 0.5)
	redFlash(0.6, 2.5)
	shake(0.4, 1.4)
	task.delay(0.7, function()
		play("Feed", 0.8, 0.5)
	end)
	task.delay(1.6, function()
		play("Feed", 0.9, 0.45)
	end)
	task.delay(2.6, function()
		fade(false, 1.2)
		if d and d.scraps then
			bars(false)
		end
	end)
end

handlers.Spared = function()
	toast("<i>You held it back.</i>", 2.5)
end

handlers.Reveal = function(d: any)
	butcher = d.butcher
	stage = "Reveal"
	play("Stinger", 1.2)
	shake(d.kind == "Spared" and 1.2 or 0.5, 0.8)
	bars(true)
	task.delay(d.kind == "Spared" and 1.0 or 0.4, function()
		shot(d.butcher, false, 1.0)
	end)
end

handlers.Hit = function(d: any)
	injured = true
	play("Hit", 1.1, 0.9)
	redFlash(0.55, 1.4)
	shake(1.6, 0.45)
	if CameraController and CameraController.punchFov then
		CameraController.punchFov(8, 0.4)
	end
	toast(d.hits >= (d.max - 1) and "<font color='#e05050'>One more and he has you.</font>" or "", 2.5)
end

handlers.ButcherMissed = function() end

handlers.ButcherStunned = function()
	toast("<font color='#e8c070'>Stunned. Go.</font>", 1.6)
end

handlers.BarrierStun = function() end

handlers.ButcherSearching = function()
	toast("<i>He's lost sight of you.</i>", 2)
end

handlers.ButcherFound = function()
	play("Stinger", 0.6, 1.2)
end

handlers.Hidden = function()
	hidden = true
	setObjective(Config.Objectives.Hidden)
end

handlers.Unhidden = function()
	hidden = false
	if stage == "Chase" then
		setObjective(Config.Objectives.Chase)
	end
end

handlers.Vault = function(d: any)
	task.spawn(vault, d)
end

handlers.Lost = function()
	chaseMusic(false)
	toast("<i>The footsteps fade. He's gone.</i>", 3.5)
end

handlers.Escaped = function(d: any)
	stage = "Escaping"
	chaseMusic(false)
	butcher = d.butcher
end

handlers.Caught = function(d: any)
	stage = "Caught"
	chaseMusic(false)
	redFlash(0.7, 2)
	shake(2, 0.6)
	play("Hit", 1.2, 0.7)
	task.delay(0.6, function()
		shot(d.butcher, true, 1.2)
		bars(true)
	end)
end

handlers.Fade = function(d: any)
	fade(d.out, d.time or 1)
end

handlers.BarrierDropped = function() end
handlers.BarrierBroken = function() end

-- lifecycle --------------------------------------------------------------------------------
function HuntController.init()
	local ok, cam = pcall(function()
		local m = script.Parent and script.Parent:FindFirstChild("CameraController")
		return m and require(m :: ModuleScript)
	end)
	if ok then
		CameraController = cam
	end
	local okC, cut = pcall(function()
		local m = script.Parent and script.Parent:FindFirstChild("CutsceneCamera")
		return m and require(m :: ModuleScript)
	end)
	if okC then
		Cutscene = cut
	end
end

function HuntController.start()
	buildUi()
	makeSound("Heartbeat", Config.Sounds.Heartbeat, 0, true)
	makeSound("ChaseMusic", Config.Sounds.ChaseMusic, 0, true)
	makeSound("Stinger", Config.Sounds.Stinger, 1, false)
	makeSound("Hit", Config.Sounds.Hit, 1, false)
	makeSound("Feed", Config.Sounds.Feed, 1, false)

	local remotes = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Remotes"):WaitForChild("Hunt")
	local ev = remotes:WaitForChild("Event") :: RemoteEvent
	choiceRemote = remotes:WaitForChild("Choice") :: RemoteEvent
	local sync = remotes:WaitForChild("Sync") :: RemoteEvent
	ev.OnClientEvent:Connect(function(kind: string, data: any)
		local h = handlers[kind]
		if h then
			local ok, err = pcall(h, data)
			if not ok then
				warn("[Hunt] client " .. kind .. ": " .. tostring(err))
			end
		end
	end)
	sync:FireServer()

	local shown: { [ProximityPrompt]: BillboardGui } = {}
	ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
		if prompt:GetAttribute("HuntPrompt") then
			shown[prompt] = promptUi(prompt, inputType)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		local g = shown[prompt]
		if g then
			g:Destroy()
			shown[prompt] = nil
		end
	end)

	RunService.RenderStepped:Connect(terror)
	player.CharacterAdded:Connect(function()
		injured = false
		hidden = false
		releaseShot()
	end)
end

return HuntController
