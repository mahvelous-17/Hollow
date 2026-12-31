--!strict
-- Third-person camera layered on top of Roblox's default camera (which keeps handling mouse, touch,
-- gamepad, zoom and occlusion). Each frame we:
--   undo last frame's layer and let the clean camera drift round before the default camera runs
--   -> let it update -> add our layer: the body trails behind, shoulder offset, sprint FOV, shake.
-- Public API for other controllers:
--   CameraController.shake(intensity, duration)
--   CameraController.punchFov(deltaDegrees, duration)
--   CameraController.loosen(studs)       -- a dash: the body gets ahead of the camera for a moment
--   CameraController.setShiftLock(on)    -- the character faces where the camera looks
--   CameraController.getShiftLockYaw()   -- the yaw to face, or nil when shiftlock is off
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
local UiState = require(script.Parent.Parent:WaitForChild("Ui"):WaitForChild("State"))

local C = Config.Camera
local player = Players.LocalPlayer

local CameraController = {}
CameraController.shiftLockChanged = Signal.new() :: Signal.Signal<boolean>

CameraController.rushing = false -- set by CharacterController: flying fast

local undo: CFrame? = nil -- the layer we applied last frame, so we can remove it
local offset = Vector3.zero
local fov = C.Fov
local roll = 0
local scripted = false
local trail: Vector3? = nil -- where the camera thinks the body is
local shakes: { { i: number, t: number, d: number } } = {}
local punches: { { a: number, t: number, d: number } } = {}

local shiftLock = false
local lookYaw = 0 -- where the clean camera points
local lookedAt = 0 -- last time the player turned the camera
local cursorFree = false -- the player let the cursor out without leaving shiftlock
local buttonsShown = false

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
	intensity *= UiState.settings.CameraShake
	table.insert(shakes, { i = intensity, t = 0, d = math.max(duration, 0.01) })
end

function CameraController.punchFov(delta: number, duration: number)
	table.insert(punches, { a = delta, t = 0, d = math.max(duration, 0.01) })
end

local slack = 0
--- Let the body run ahead of the camera by up to `studs` more; it catches up by itself.
function CameraController.loosen(studs: number)
	slack = math.max(slack, studs)
end

local bob, bobVel, tilt, tiltVel = 0, 0, 0, 0
--- The view sinks and tips a touch under each step.
function CameraController.footfall(weight: number, side: number)
	bobVel -= 1.5 * weight * weight
	tiltVel += side * 3.2 * weight * weight
end

-- ------------------------------------------------------------------ shiftlock
function CameraController.isShiftLocked(): boolean
	return shiftLock
end

function CameraController.setShiftLock(on: boolean)
	if shiftLock ~= on then
		shiftLock = on
		cursorFree = false
		CameraController.shiftLockChanged:Fire(on)
	end
end

--- The yaw a shiftlocked character must face, or nil when it may turn freely.
function CameraController.getShiftLockYaw(): number?
	return if shiftLock and not scripted then lookYaw else nil
end

--- True while the shiftlock icon belongs on screen: not in cutscenes, menus or while the cursor is out.
function CameraController.isReticleShown(): boolean
	if not shiftLock or scripted or cursorFree or GuiService.MenuIsOpen then
		return false
	end
	-- on touch the action buttons are always on screen
	return not buttonsShown or UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

function CameraController.setScripted(on: boolean)
	scripted = on
	local cam = workspace.CurrentCamera
	if on then
		if undo then
			cam.CFrame = cam.CFrame * undo:Inverse()
			undo = nil
		end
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

	-- steer the clean camera; the default camera keeps whatever direction it finds
	local pitch, yaw = cam.CFrame:ToOrientation()
	local now = os.clock()
	if
		UserInputService:GetMouseDelta().Magnitude > 0.5
		or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		or UserInputService.PreferredInput == Enum.PreferredInput.Touch
	then
		lookedAt = now
	end
	local newYaw = yaw
	if not shiftLock and now - lookedAt > C.DriftDelay then
		-- running sideways without looking around: the view slowly comes round behind you
		local v = root.AssemblyLinearVelocity
		local speed = Vector2.new(v.X, v.Z).Magnitude
		if speed > 5 and hum.MoveDirection.Magnitude > 0.1 then
			local side = wrap(math.atan2(-v.X, -v.Z) - yaw)
			newYaw += math.sin(side) * C.DriftRate * math.min(speed / 13, 1.4) * dt
		end
	end
	if newYaw ~= yaw then
		cam.CFrame = CFrame.new(cam.CFrame.Position) * CFrame.fromOrientation(pitch, newYaw, 0)
	end
end

-- ------------------------------------------------------------------ after the default camera
local function updateCursor()
	-- only shiftlock holds the mouse. Without it the cursor is free and the default camera turns while
	-- the right button is held
	local free = not shiftLock
		or cursorFree
		or buttonsShown
		or GuiService.MenuIsOpen
		or UserInputService:GetFocusedTextBox() ~= nil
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
	local rushing = CameraController.rushing
	fov += ((if rushing then C.FlightFov elseif sprinting then C.SprintFov else C.Fov) - fov) * (1 - math.exp(-C.FovLerp * dt))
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
	local _, yaw = clean:ToOrientation()
	lookYaw = yaw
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
	if lag.Magnitude > C.FollowMax + slack then
		lag = lag.Unit * (C.FollowMax + slack)
	end
	slack *= math.exp(-3 * dt)
	trail = at + lag

	offset = offset:Lerp(if shiftLock then C.ShiftLockOffset else C.ShoulderOffset, 1 - math.exp(-C.OffsetLerp * dt))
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
	if sprinting or rushing then
		local right = Vector3.new(clean.RightVector.X, 0, clean.RightVector.Z)
		turn = if right.Magnitude > 0.01 then right.Unit:Dot(hum.MoveDirection) else 0
	end
	roll += (math.rad(if rushing then -3 else -0.8) * turn - roll) * (1 - math.exp(-4 * dt))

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

	ContextActionService:BindAction("Hollow_ShiftLock", function(_, state)
		if state == Enum.UserInputState.Begin and not scripted then
			CameraController.setShiftLock(not shiftLock)
		end
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(Config.Keys.ShiftLock))
	ContextActionService:SetTitle("Hollow_ShiftLock", "Lock")
	ContextActionService:SetPosition("Hollow_ShiftLock", UDim2.new(1, -170, 1, -160))

	ContextActionService:BindAction("Hollow_FreeCursor", function(_, state)
		if state == Enum.UserInputState.Begin then
			cursorFree = shiftLock and not cursorFree
		end
		return Enum.ContextActionResult.Pass
	end, false, table.unpack(Config.Keys.FreeCursor))

	player.CharacterAdded:Connect(function()
		trail = nil
		offset = Vector3.zero
	end)
end

return CameraController
