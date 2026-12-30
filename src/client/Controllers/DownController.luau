--!strict
--[[
	What going down and devouring look like (rules: shared Combat/Downed, server DownService).
	Every client poses everyone who is down, over all other animation, from the character
	attributes. Devouring is done by the kagune: it comes down on the body with the form's own Drop
	move, stays there, and drains it as red light. No blood and no biting: keep it that way.
	The local player also gets a line and a bar near the top (the body is lower down), a grey
	screen while down, and B to let go of a meal. Nothing here decides anything.
]]

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Combat = Hollow:WaitForChild("Combat")
local Downed = require(Combat:WaitForChild("Downed"))
local Kits = require(Combat:WaitForChild("Kits"))
local Net = require(Hollow:WaitForChild("Net"))
local Poses = require(Combat:WaitForChild("Poses"))
local Controllers = script.Parent
local CameraController = require(Controllers:WaitForChild("CameraController"))
local CombatController = require(Controllers:WaitForChild("CombatController")) :: any
local Fx = require(Controllers:WaitForChild("CombatController"):WaitForChild("Fx"))
local Ui = Controllers.Parent:WaitForChild("Ui")
local Kit = require(Ui:WaitForChild("Kit"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))

local C = Theme.Color
local player = Players.LocalPlayer
local DownController = {}

-- { sound, second it starts at, volume, seconds it plays }. Pro Sound Effects, free on the Creator Store
type Clip = { number }
local SOUND: { [string]: { Clip } } = {
	fall = { { 9116488391, 0.19, 0.5, 0.6 }, { 9116488632, 0.19, 0.5, 0.6 } },
}
local HEARTBEAT = "rbxassetid://9043365842" -- APM: heartbeat 96 bpm

-- ------------------------------------------------------------------ poses
-- Joint values in degrees, as in Combat/Poses. Offsets in studs, for a character with a hip height of 2.
type Pose = { [string]: { number } }
local KNEES: Pose = {
	Root = { -8, 0, 0, 0, -1.05, 0 },
	Waist = { -22, 0, 0 },
	Neck = { -24, 0, 0 },
	RightShoulder = { 14, 0, 10 }, RightElbow = { 18 },
	LeftShoulder = { 14, 0, -10 }, LeftElbow = { 18 },
	RightHip = { 12, 0, 5 }, RightKnee = { -98 }, RightAnkle = { -30 },
	LeftHip = { 12, 0, -5 }, LeftKnee = { -98 }, LeftAnkle = { -30 },
}
-- on the back, one knee up, a hand on the wound
local LYING: Pose = {
	Root = { 90, 0, 0, 0, -1.52, -0.6 },
	Waist = { -3, 0, 0 },
	Neck = { 4, 28, 0 },
	RightShoulder = { 8, 0, 48 }, RightElbow = { 24 },
	LeftShoulder = { 26, 0, 14 }, LeftElbow = { 88 },
	RightHip = { 46, 0, 6 }, RightKnee = { -82 }, RightAnkle = { 6 },
	LeftHip = { 2, 0, -9 }, LeftKnee = { -6 }, LeftAnkle = { -28 },
}
local GLOW = Color3.fromRGB(255, 46, 62)
local STEP_IN = 0.16 -- seconds to turn to the body and get the distance right
-- studs from its chest at which a Drop lands on it, by the move. Some kagune are shorter
local STAND = 7
local STANDS: { [string]: number } = { Felling = 4.8, Groundstrike = 5.6, Headfall = 6.2 }
local LET_GO = 0.3 -- the kagune leaves the body this long before the end
local MOTE_TIME = 0.42

local ID = CFrame.identity
local rad = math.rad

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function jointOf(pose: Pose, name: string, scale: number): CFrame
	local j = pose[name]
	if not j then
		return ID
	end
	return CFrame.new((j[4] or 0) * scale, (j[5] or 0) * scale, (j[6] or 0) * scale) * CFrame.Angles(rad(j[1] or 0), rad(j[2] or 0), rad(j[3] or 0))
end

type Body = { model: Model, hum: Humanoid, since: number, share: number, over: boolean }
local bodies: { [Model]: Body } = {}
-- by eater. `glow` is the light on the body while it is drained
type Meal = { victim: Model, since: number, takes: number, glow: Highlight? }
local meals: { [Model]: Meal } = {}
type Mote = { part: BasePart, from: Vector3, bend: Vector3, to: BasePart, start: number }
local motes: { Mote } = {}

local function play(name: string, at: BasePart)
	local list = SOUND[name]
	local clip = list[math.random(#list)]
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. clip[1]
	s.Volume = clip[3]
	s.PlaybackSpeed = 0.92 + math.random() * 0.14
	s.RollOffMaxDistance = 90
	s.RollOffMinDistance = 8
	s.TimePosition = clip[2]
	s.Parent = at
	s:Play()
	task.delay(clip[4], function()
		TweenService:Create(s, TweenInfo.new(0.15), { Volume = 0 }):Play()
	end)
	Debris:AddItem(s, clip[4] + 0.2)
end

--- Where the chest of someone lying down is, and which way their head points.
local function chestOf(victim: Model): (Vector3?, Vector3)
	local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, Vector3.zAxis
	end
	local head = -(root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local hum = victim:FindFirstChildOfClass("Humanoid")
	return root.Position + head * 0.9 - Vector3.new(0, (if hum then hum.HipHeight else 2) * 0.7, 0), head
end

--- Specks of light leave the body and sink into the back of the one who eats.
local function drain(victim: Model, eater: Model, count: number, over: number)
	local to = eater:FindFirstChild("UpperTorso") :: BasePart?
	if not to then
		return
	end
	for i = 1, count do
		task.delay(over * (i - 1) / count, function()
			local chest, head = chestOf(victim)
			if not chest or not to.Parent then
				return
			end
			local size = 0.14 + math.random() * 0.2
			local p = Instance.new("Part")
			p.Name = "DevourLight"
			p.Shape = Enum.PartType.Ball
			p.Material = Enum.Material.Neon
			p.Color = GLOW
			p.Size = Vector3.one * size
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			local a, b = Instance.new("Attachment"), Instance.new("Attachment")
			a.Position, b.Position = Vector3.new(0, size / 2, 0), Vector3.new(0, -size / 2, 0)
			a.Parent, b.Parent = p, p
			local trail = Instance.new("Trail")
			trail.Attachment0, trail.Attachment1 = a, b
			trail.Color = ColorSequence.new(GLOW)
			trail.Transparency = NumberSequence.new(0.35, 1)
			trail.WidthScale = NumberSequence.new(1, 0)
			trail.LightEmission = 1
			trail.Lifetime = 0.18
			trail.FaceCamera = true
			trail.Parent = p
			local from = chest + head * (math.random() * 3 - 2) + Vector3.new(math.random() - 0.5, 0.3, math.random() - 0.5)
			p.Position = from
			p.Parent = Workspace.CurrentCamera
			local bend = (from + to.Position) / 2 + Vector3.new(math.random() * 5 - 2.5, 1.5 + math.random() * 3, math.random() * 5 - 2.5)
			table.insert(motes, { part = p, from = from, bend = bend, to = to, start = os.clock() })
		end)
	end
end

local function stepMotes()
	local t = os.clock()
	for i = #motes, 1, -1 do
		local m = motes[i]
		local k = (t - m.start) / MOTE_TIME
		if k >= 1 or not m.to.Parent then
			m.part:Destroy()
			table.remove(motes, i)
		else
			k = k * k * (1.6 - 0.6 * k) -- slow to leave, then pulled in
			m.part.Position = m.from:Lerp(m.bend, k):Lerp(m.bend:Lerp(m.to.Position, k), k)
		end
	end
end

local function animate(b: Body, dt: number)
	local joints = Poses.joints(b.model)
	if not joints then
		return
	end
	local scale = b.hum.HipHeight / 2
	local t = os.clock() - b.since
	-- to the knees first, then over. Getting up is the same way back
	local left = if b.hum.Health > 0 then Downed.left(b.model) else math.huge
	local k = smooth((t - 0.16) / 0.42)
	if left < Downed.RISE_TIME then
		k = math.min(k, smooth((left - Downed.RISE_TIME * 0.45) / (Downed.RISE_TIME * 0.55)))
	end
	b.share = if b.over then b.share - dt / 0.3 else math.min(b.share + dt / 0.16, 1)
	local sway = if b.hum.Health > 0 then math.sin(t * 2.6) * 2 * k else 0 -- breathing
	local share = smooth(b.share)
	for name, motor in joints do
		local cf = jointOf(KNEES, name, scale):Lerp(jointOf(LYING, name, scale), k)
		if sway ~= 0 and (name == "Waist" or name == "Neck") then
			cf *= CFrame.Angles(rad(sway), 0, 0)
		end
		motor.Transform = if share >= 1 then cf else motor.Transform:Lerp(cf, share)
	end
end

local function step(dt: number)
	stepMotes()
	for model, b in bodies do
		if not model.Parent or (b.over and b.share <= 0) then
			bodies[model] = nil
		else
			animate(b, dt)
		end
	end
end

local function setDown(model: Model, on: boolean)
	local b = bodies[model]
	if not on then
		if b then
			b.over = true
		end
		return
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	bodies[model] = { model = model, hum = hum, since = os.clock(), share = if b then b.share else 0, over = false }
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		task.delay(0.42, function()
			if root.Parent and model:GetAttribute("Downed") == true then
				play("fall", root)
				if model == player.Character then
					CameraController.shake(0.8, 0.25)
				end
			end
		end)
	end
end

-- ------------------------------------------------------------------ eating
--- Turn our own character to the body, at the distance where the kagune lands on it.
local function squareUp(victim: Model)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local chest = chestOf(victim)
	if not char or not root or not chest then
		return
	end
	local flat = Vector3.new(chest.X, root.Position.Y, chest.Z)
	local out = root.Position - flat
	local dir = if out.Magnitude > 0.2 then out.Unit else -(root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local spot = flat + dir * (STANDS[Kits.of(char).Drop] or STAND)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, victim }
	params.RespectCanCollide = true
	local move = spot - root.Position
	if move.Magnitude > 0.1 and Workspace:Raycast(root.Position, move + move.Unit, params) then
		spot = root.Position -- something is in the way: only turn
	end
	local from = root.CFrame
	local goal = CFrame.lookAlong(spot, -dir)
	local start = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.PreSimulation:Connect(function()
		local k = (os.clock() - start) / STEP_IN
		if k >= 1 or not root.Parent then
			conn:Disconnect()
		end
		if root.Parent then
			root.CFrame = from:Lerp(goal, smooth(k))
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end)
end

--- The kagune is out: bring it down on the body and drain it.
local function feed(eater: Model, meal: Meal)
	local victim = meal.victim
	local root = eater:FindFirstChild("HumanoidRootPart") :: BasePart?
	local chest = chestOf(victim)
	if not root or not chest then
		return
	end
	local out = (chest - root.Position) * Vector3.new(1, 0, 1)
	local aim = if out.Magnitude > 0.1 then out.Unit else root.CFrame.LookVector
	-- the forms land at different moments; they all let go at the same one
	local move = Kits.find(Kits.of(eater).Drop) :: any
	local hold = math.max(Downed.DEVOUR_TIME - LET_GO - move.hitAt, 0.2)
	local lands = CombatController.devour(eater, aim, hold)
	task.delay(lands, function()
		if meals[eater] ~= meal or not victim.Parent then
			return
		end
		local ground = chestOf(victim)
		if ground then
			Fx.slam(ground - Vector3.new(0, 0.8, 0), true)
			Fx.shockRing(ground, Vector3.yAxis, 1, 8, 0.25)
		end
		local torso = victim:FindFirstChild("UpperTorso") :: BasePart?
		if torso then
			Fx.sound("slam", torso, 0.8)
		end
		if eater == player.Character or victim == player.Character then
			CameraController.shake(0.7, 0.25)
		end
		local glow = Instance.new("Highlight")
		glow.Name = "Devoured"
		glow.FillColor, glow.OutlineColor = GLOW, GLOW
		glow.FillTransparency, glow.OutlineTransparency = 1, 1
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Adornee = victim
		glow.Parent = victim
		meal.glow = glow
		TweenService:Create(glow, TweenInfo.new(hold, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { FillTransparency = 0.15, OutlineTransparency = 0.2 }):Play()
		drain(victim, eater, 18, hold)
	end)
end

local CANCEL = "Hollow_DevourStop"
local function onDevour(how: string, eater: Model, victim: Model, wait: number?)
	if typeof(eater) ~= "Instance" or typeof(victim) ~= "Instance" then
		return -- too far away to have been streamed in
	end
	if how == "start" then
		local ready = wait or 0
		local meal: Meal = { victim = victim, since = os.clock(), takes = ready + Downed.DEVOUR_TIME }
		meals[eater] = meal
		task.delay(ready, function()
			if meals[eater] == meal then
				feed(eater, meal)
			end
		end)
		if eater == player.Character then
			squareUp(victim)
			ContextActionService:BindAction(CANCEL, function(_, state)
				if state == Enum.UserInputState.Begin then
					Net.event("Down", "Cancel"):FireServer()
				end
				return Enum.ContextActionResult.Sink
			end, false, Enum.KeyCode.B, Enum.KeyCode.ButtonX)
		end
		return
	end
	local meal = meals[eater]
	meals[eater] = nil
	if eater == player.Character then
		ContextActionService:UnbindAction(CANCEL)
	end
	if how == "stop" then
		CombatController.stopDevour(eater)
		if meal and meal.glow then
			meal.glow:Destroy()
		end
		return
	end
	-- what is left turns to light and is gone
	drain(victim, eater, 14, 0.2)
	if eater == player.Character then
		CameraController.punchFov(-5, 0.4)
	end
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
	for _, d in victim:GetDescendants() do
		if (d:IsA("BasePart") or d:IsA("Decal")) and d.Transparency < 1 then
			TweenService:Create(d, info, { Transparency = 1 }):Play()
		end
	end
	if meal and meal.glow then
		TweenService:Create(meal.glow, info, { FillTransparency = 1, OutlineTransparency = 1 }):Play()
		Debris:AddItem(meal.glow, 0.6)
	end
end

-- ------------------------------------------------------------------ the local player's screen
local panel: Frame
local title: TextLabel
local note: TextLabel
local bar: any
local grade: ColorCorrectionEffect
local pulse: Sound
local shown = ""
local wait = Downed.DOWN_TIME -- how long this stay on the ground is

local function build()
	local gui = Kit.gui("HollowDown", 8)
	local root = Kit.root(gui, 0.72, true)
	panel = Kit.box({ Name = "Down", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.13), Size = UDim2.fromOffset(360, 74), Visible = false }, root)
	title = Kit.title("", 30, { Size = UDim2.new(1, 0, 0, 36), TextXAlignment = Enum.TextXAlignment.Center }, panel)
	note = Kit.text("", { Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 20), TextXAlignment = Enum.TextXAlignment.Center, FontFace = Theme.Font.Bold, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4 }, panel)
	bar = Kit.bar(300, 9, { Name = "Time", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 62) }, C.Red, C.Red, panel)
	State.menuChanged:Connect(function(open)
		root.Visible = not open
	end)

	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "HollowDown"
	grade.Parent = Lighting
	pulse = Instance.new("Sound")
	pulse.Name = "HollowDownPulse"
	pulse.SoundId = HEARTBEAT
	pulse.Looped = true
	pulse.Volume = 0
	pulse.Parent = SoundService
end

local function refresh()
	local char = player.Character
	local state = ""
	if char then
		if char:GetAttribute("Devouring") == true then
			state = "eat"
		elseif Downed.isDown(char) then
			local hum = char:FindFirstChildOfClass("Humanoid")
			state = if not hum or hum.Health <= 0 then "gone" elseif char:GetAttribute("BeingDevoured") == true then "eaten" else "down"
		end
	end
	if state ~= shown then
		shown = state
		if state == "down" and char then
			wait = math.max(Downed.left(char), 0.1)
		end
		panel.Visible = state ~= "" and state ~= "gone"
		-- nobody eats while they are down or already eating
		ProximityPromptService.Enabled = state == ""
		local low = state == "down" or state == "eaten" or state == "gone"
		Kit.tween(grade, TweenInfo.new(0.5), {
			Saturation = if low then -0.65 else 0,
			Brightness = if low then -0.06 else 0,
			TintColor = if state == "eaten" or state == "gone" then Color3.fromRGB(255, 170, 170) else Color3.new(1, 1, 1),
		})
		if low and not pulse.Playing then
			pulse:Play()
		end
		Kit.tween(pulse, TweenInfo.new(0.5), { Volume = if low then 0.5 else 0 })
		title.Text = if state == "eat" then "DEVOURING" elseif state == "eaten" then "BEING DEVOURED" else "YOU'RE DOWN"
	end
	if state == "down" and char then
		local left = Downed.left(char)
		note.Text = if left < Downed.RISE_TIME then "Getting up" else `Getting up in {math.ceil(left)} s`
		bar.set(1 - left / wait)
	elseif state == "eaten" then
		note.Text = "Someone has to hit them to save you"
	elseif state == "eat" and char then
		local meal = meals[char]
		note.Text = if Kit.device() == "Touch" then "A hit will stop you" else `{if Kit.device() == "Gamepad" then "X" else "B"} to stop. A hit stops you too`
		bar.set(if meal then (os.clock() - meal.since) / meal.takes else 0)
	end
	if state == "eaten" then
		for eater, meal in meals do
			if meal.victim == char and eater.Parent then
				bar.set((os.clock() - meal.since) / meal.takes)
			end
		end
	end
end

-- ------------------------------------------------------------------ setup
local function watch(model: Model)
	local function down()
		setDown(model, Downed.isDown(model))
	end
	model:GetAttributeChangedSignal("Downed"):Connect(down)
	if Downed.isDown(model) then
		down()
	end
end

function DownController.init()
	build()
end

function DownController.start()
	Net.event("Down", "Devour").OnClientEvent:Connect(onDevour)
	local function added(p: Player)
		p.CharacterAdded:Connect(watch)
		if p.Character then
			watch(p.Character)
		end
	end
	Players.PlayerAdded:Connect(added)
	for _, p in Players:GetPlayers() do
		added(p)
	end
	local function npc(m: Instance)
		if m:IsA("Model") then
			watch(m)
		end
	end
	CollectionService:GetInstanceAddedSignal("HollowCombatant"):Connect(npc)
	for _, m in CollectionService:GetTagged("HollowCombatant") do
		npc(m)
	end
	Poses.after = step
	RunService.Heartbeat:Connect(refresh)
end

return DownController
