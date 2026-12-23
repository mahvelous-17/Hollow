--!strict
-- Third-person camera layered on top of Roblox's default camera (which keeps handling mouse, touch,
-- gamepad, zoom and occlusion). Each frame we:
--   undo last frame's layer and steer the clean camera (lock-on, drift) before the default camera runs
--   -> let it update -> add our layer: the body trails behind, shoulder offset, sprint FOV, shake.
-- Public API for other controllers:
--   CameraController.shake(intensity, duration)
--   CameraController.punchFov(deltaDegrees, duration)
--   CameraController.setCombatLock(on)   -- lock on to the best target; false lets go
--   CameraController.getLockPosition()   -- where the locked target is, or nil
--   CameraController.setScripted(on)     -- give the camera to a cutscene (CameraType Scriptable)
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Config = require(Hollow:WaitForChild("Config"))
local Signal = require(Hollow:WaitForChild("Signal"))

local C = Config.Camera
local player = Players.LocalPlayer

local CameraController = {}
CameraController.combatLockChanged = Signal.new() :: Signal.Signal<boolean>

local undo: CFrame? = nil -- the layer we applied last frame, so we can remove it
local offset = Vector3.zero
local fov = C.Fov
local roll = 0
local scripted = false
local trail: Vector3? = nil -- where the camera thinks the body is
local shakes: { { i: number, t: number, d: number } } = {}
local punches: { { a: number, t: number, d: number } } = {}

type Target = { model: Model, hum: Humanoid, root: BasePart }
local target: Target? = nil
local hiddenFor = 0
local recentreUntil = 0
local flick = 0
local flickReady = 0
local lookedAt = 0 -- last time the player turned the camera
local cursorFree = false
local buttonsShown = false
local marker: BillboardGui? = nil

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function character(): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	if not char then
		return nil, nil, nil
	end
	return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function wrap(a: number): number
	return (a + math.pi) % (math.pi * 2) - math.pi
end

function CameraController.shake(intensity: number, duration: number)
	table.insert(shakes, { i = intensity, t = 0, d = math.max(duration, 0.01) })
end

function CameraController.punchFov(delta: number, duration: number)
	table.insert(punches, { a = delta, t = 0, d = math.max(duration, 0.01) })
end

local bob, bobVel, tilt, tiltVel = 0, 0, 0, 0
--- The view sinks and tips a touch under each step.
function CameraController.footfall(weight: number, side: number)
	bobVel -= 1.5 * weight * weight
	tiltVel += side * 3.2 * weight * weight
end

-- ------------------------------------------------------------------ lock-on
local function alive(t: Target): boolean
	return t.model.Parent ~= nil and t.root.Parent ~= nil and t.hum.Health > 0
end

local function visible(from: Vector3, t: Target): boolean
	local char = player.Character
	rayParams.FilterDescendantsInstances = if char then { char, t.model } else { t.model }
	rayParams.RespectCanCollide = true
	local hit = workspace:Raycast(from, t.root.Position - from, rayParams)
	rayParams.RespectCanCollide = false
	return hit == nil
end

--- Best living target in view. `side` -1 or 1 only looks left or right of the current one.
local function findTarget(side: number?): Target?
	local char, _, root = character()
	if not char or not root then
		return nil
	end
	local cam = workspace.CurrentCamera
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local seen: { [Model]: boolean } = {}
	local best: Target? = nil
	local bestScore = math.huge
	for _, p in workspace:GetPartBoundsInRadius(root.Position, C.LockRange, params) do
		if p.Name ~= "HumanoidRootPart" then
			continue
		end
		local m = p.Parent
		if not m or not m:IsA("Model") or seen[m] or (target and m == target.model) then
			continue
		end
		seen[m] = true
		local hum = m:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			continue
		end
		local t = { model = m, hum = hum, root = p }
		local at = cam.CFrame:PointToObjectSpace(p.Position)
		local angle = math.atan2(at.X, -at.Z) -- + is right of the view
		if side then
			if angle * side < 0.03 or math.abs(angle) > 1.3 then
				continue
			end
		elseif math.abs(angle) > 1.05 then
			continue
		end
		local score = math.abs(angle) * 30 + (p.Position - root.Position).Magnitude * 0.6
		if score < bestScore and visible(root.Position + Vector3.new(0, 1.5, 0), t) then
			best, bestScore = t, score
		end
	end
	return best
end

local function setTarget(t: Target?)
	local was = target ~= nil
	target = t
	hiddenFor = 0
	if marker then
		marker.Adornee = if t then t.root else nil
		marker.Enabled = t ~= nil
	end
	if was ~= (t ~= nil) then
		CameraController.combatLockChanged:Fire(t ~= nil)
	end
end

function CameraController.isCombatLocked(): boolean
	return target ~= nil
end

function CameraController.getLockPosition(): Vector3?
	return if target and alive(target) then target.root.Position else nil
end

function CameraController.setCombatLock(on: boolean)
	if not on then
		setTarget(nil)
		return
	end
	local t = findTarget()
	if t then
		setTarget(t)
	else
		recentreUntil = os.clock() + 0.45 -- nobody to lock on to: swing behind the character
	end
end

function CameraController.setScripted(on: boolean)
	scripted = on
	local cam = workspace.CurrentCamera
	if on then
		if undo then
			cam.CFrame = cam.CFrame * undo:Inverse()
			undo = nil
		end
		setTarget(nil)
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		cam.CameraType = Enum.CameraType.Scriptable
	else
		trail = nil
		cam.CameraType = Enum.CameraType.Custom
		local _, hum = character()
		if hum then
			cam.CameraSubject = hum
		end
	end
end

-- ------------------------------------------------------------------ before the default camera
local function updateLock(dt: number, root: BasePart)
	local t = target
	if not t then
		return
	end
	if not alive(t) then
		target = nil -- so the search may not return the same body
		local after = findTarget()
		target = t
		setTarget(after)
		return
	end
	local far = (t.root.Position - root.Position).Magnitude > C.LockBreak
	hiddenFor = if visible(root.Position + Vector3.new(0, 1.5, 0), t) then 0 else hiddenFor + dt
	if far or hiddenFor > C.LockHidden then
		setTarget(nil)
		return
	end
	-- a quick flick of the mouse or right stick moves to the next target
	flick *= math.exp(-9 * dt)
	flick += UserInputService:GetMouseDelta().X
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick2 and math.abs(input.Position.X) > 0.75 then
			flick = math.sign(input.Position.X) * C.LockFlick * 1.1
		end
	end
	if math.abs(flick) > C.LockFlick and os.clock() > flickReady then
		local nxt = findTarget(math.sign(flick))
		if nxt then
			setTarget(nxt)
		end
		flick = 0
		flickReady = os.clock() + 0.45
	end
end

local function before(dt: number)
	local cam = workspace.CurrentCamera
	if undo and not scripted then
		cam.CFrame = cam.CFrame * undo:Inverse()
	end
	undo = nil
	local _, hum, root = character()
	if scripted or not hum or not root or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	updateLock(dt, root)

	-- steer the clean camera; the default camera keeps whatever direction it finds
	local pitch, yaw = cam.CFrame:ToOrientation()
	local now = os.clock()
	if UserInputService:GetMouseDelta().Magnitude > 0.5 or UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		lookedAt = now
	end
	local newPitch, newYaw = pitch, yaw
	if target then
		local to = target.root.Position - root.Position
		local flat = math.max(Vector2.new(to.X, to.Z).Magnitude, 1)
		local k = 1 - math.exp(-C.LockRate * dt)
		newYaw += wrap(math.atan2(-to.X, -to.Z) - yaw) * k
		-- look down a little, more when they are close, and follow them up or down
		local goal = math.clamp(math.atan2(to.Y, flat) * 0.6 - math.rad(9 + 60 / (flat + 4)), -0.9, 0.6)
		newPitch += (goal - pitch) * k
	elseif now < recentreUntil then
		local _, facing = root.CFrame:ToOrientation()
		local k = 1 - math.exp(-11 * dt)
		newYaw += wrap(facing - yaw) * k
		newPitch += (math.rad(-11) - pitch) * k
	elseif now - lookedAt > C.DriftDelay then
		-- running sideways without looking around: the view slowly comes round behind you
		local v = root.AssemblyLinearVelocity
		local speed = Vector2.new(v.X, v.Z).Magnitude
		if speed > 5 and hum.MoveDirection.Magnitude > 0.1 then
			local side = wrap(math.atan2(-v.X, -v.Z) - yaw)
			newYaw += math.sin(side) * C.DriftRate * math.min(speed / 13, 1.4) * dt
		end
	end
	if newYaw ~= yaw or newPitch ~= pitch then
		cam.CFrame = CFrame.new(cam.CFrame.Position) * CFrame.fromOrientation(newPitch, newYaw, 0)
	end
end

-- ------------------------------------------------------------------ after the default camera
local function updateCursor()
	-- the mouse steers the view unless something needs a cursor
	local free = cursorFree
		or buttonsShown
		or GuiService.MenuIsOpen
		or UserInputService:GetFocusedTextBox() ~= nil
		or not C.MouseLook
		or UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse
	if not free then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	UserInputService.MouseIconEnabled = free
end

local function after(dt: number)
	local cam = workspace.CurrentCamera
	local char, hum, root = character()

	-- FOV: base + sprint + punches
	local sprinting = char ~= nil and char:GetAttribute("Sprinting") == true and hum ~= nil and hum.MoveDirection.Magnitude > 0.1
	fov += ((if sprinting then C.SprintFov else C.Fov) - fov) * (1 - math.exp(-C.FovLerp * dt))
	local punch = 0
	for i = #punches, 1, -1 do
		local p = punches[i]
		p.t += dt
		if p.t >= p.d then
			table.remove(punches, i)
		else
			local k = p.t / p.d
			punch += p.a * math.sin(math.pi * math.min(k * 3, 1) * 0.5) * (1 - k) ^ 2
		end
	end
	cam.FieldOfView = fov + punch

	if scripted or not char or not hum or not root or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	updateCursor()

	local clean = cam.CFrame
	local pivot = cam.Focus.Position
	local zoom = (clean.Position - pivot).Magnitude
	local firstPerson = zoom < 1.5

	-- the camera trails the body: it gives way when you set off and settles in when you stop
	local at = root.Position
	local t = trail
	if not t or (t - at).Magnitude > 25 then
		t = at
	end
	local kXZ, kY = 1 - math.exp(-C.FollowRate * dt), 1 - math.exp(-C.FollowRateY * dt)
	t = (t :: Vector3) + (at - (t :: Vector3)) * Vector3.new(kXZ, kY, kXZ)
	local lag = t - at
	if lag.Magnitude > C.FollowMax then
		lag = lag.Unit * C.FollowMax
	end
	trail = at + lag

	offset = offset:Lerp(if target then C.CombatShoulderOffset else C.ShoulderOffset, 1 - math.exp(-C.OffsetLerp * dt))
	local position = clean.Position
	if not firstPerson then
		position += lag + clean:VectorToWorldSpace(offset)
		-- never end up inside a wall
		rayParams.FilterDescendantsInstances = { char }
		local to = position - pivot
		local hit = workspace:Raycast(pivot, to + to.Unit * 0.5, rayParams)
		if hit and hit.Instance:IsA("BasePart") and (hit.Instance :: BasePart).CanCollide and (hit.Instance :: BasePart).Transparency < 0.5 then
			position = pivot + to.Unit * math.max(hit.Distance - 0.5, 0.5)
		end
	end

	-- a slight lean into sprinting turns
	local turn = 0
	if sprinting then
		local right = Vector3.new(clean.RightVector.X, 0, clean.RightVector.Z)
		turn = if right.Magnitude > 0.01 then right.Unit:Dot(hum.MoveDirection) else 0
	end
	roll += (math.rad(-0.8) * turn - roll) * (1 - math.exp(-4 * dt))

	local h = math.min(dt, 0.05)
	bobVel += (-190 * bob - 17 * bobVel) * h
	bob += bobVel * h
	tiltVel += (-120 * tilt - 13 * tiltVel) * h
	tilt += tiltVel * h

	-- shake (decaying noise)
	local shakeRot = Vector3.zero
	local clock = os.clock()
	for i = #shakes, 1, -1 do
		local s = shakes[i]
		s.t += dt
		if s.t >= s.d then
			table.remove(shakes, i)
		else
			local a = s.i * (1 - s.t / s.d) ^ 2
			shakeRot += Vector3.new(
				math.noise(clock * 25, 0, i) * a,
				math.noise(0, clock * 25, i) * a,
				math.noise(i, 0, clock * 25) * a * 0.5
			)
		end
	end

	local final = CFrame.new(position + Vector3.new(0, if firstPerson then 0 else bob, 0))
		* clean.Rotation
		* CFrame.Angles(math.rad(shakeRot.X), math.rad(shakeRot.Y), roll + math.rad(shakeRot.Z + tilt))
	cam.CFrame = final
	undo = clean:ToObjectSpace(final)
end

-- ------------------------------------------------------------------ setup
local function makeMarker()
	local gui = Instance.new("BillboardGui")
	gui.Name = "HollowLockOn"
	gui.Size = UDim2.fromOffset(11, 11)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.StudsOffsetWorldSpace = Vector3.new(0, 0.4, 0)
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromScale(1, 1)
	dot.BackgroundColor3 = Color3.fromRGB(244, 240, 234)
	dot.BorderSizePixel = 0
	dot.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dot
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(150, 20, 34)
	stroke.Thickness = 1.5
	stroke.Parent = dot
	gui.Parent = player:WaitForChild("PlayerGui")
	marker = gui
end

-- True while a menu or a choice with clickable buttons is on screen.
local function anyButtons(): boolean
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return false
	end
	for _, gui in pg:GetChildren() do
		if gui:IsA("ScreenGui") and gui.Enabled and gui.Name ~= "TouchGui" and gui.Name ~= "ContextActionGui" then
			for _, b in gui:GetDescendants() do
				if b:IsA("GuiButton") and b.Active and b.Visible then
					local shown = true
					local up = b.Parent
					while up and up ~= gui do
						if up:IsA("GuiObject") and not up.Visible then
							shown = false
							break
						end
						up = up.Parent
					end
					if shown then
						return true
					end
				end
			end
		end
	end
	return false
end

function CameraController.init()
	player.CameraMinZoomDistance = C.MinZoom
	player.CameraMaxZoomDistance = C.MaxZoom
end

function CameraController.start()
	makeMarker()
	RunService:BindToRenderStep("HollowCameraUndo", Enum.RenderPriority.Camera.Value - 1, before)
	RunService:BindToRenderStep("HollowCameraLayer", Enum.RenderPriority.Camera.Value + 1, after)
	task.spawn(function()
		while true do
			buttonsShown = anyButtons()
			task.wait(0.2)
		end
	end)

	-- start at a comfortable distance, then let the player zoom freely
	task.defer(function()
		player.CameraMinZoomDistance = C.DefaultZoom
		task.wait(0.2)
		player.CameraMinZoomDistance = C.MinZoom
	end)

	ContextActionService:BindAction("Hollow_CombatLock", function(_, state)
		if state == Enum.UserInputState.Begin and not scripted then
			CameraController.setCombatLock(target == nil)
		end
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(Config.Keys.CombatLock))
	ContextActionService:SetTitle("Hollow_CombatLock", "Lock")
	ContextActionService:SetPosition("Hollow_CombatLock", UDim2.new(1, -170, 1, -160))

	ContextActionService:BindAction("Hollow_FreeCursor", function(_, state)
		if state == Enum.UserInputState.Begin then
			cursorFree = not cursorFree
		end
		return Enum.ContextActionResult.Pass
	end, false, table.unpack(Config.Keys.FreeCursor))

	player.CharacterAdded:Connect(function()
		setTarget(nil)
		trail = nil
		offset = Vector3.zero
	end)
end

return CameraController
