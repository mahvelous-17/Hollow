--!strict
-- Third-person cinematic camera layered on top of Roblox's default camera (which keeps handling
-- mouse, touch, gamepad, zoom and occlusion). Each frame we:
--   undo last frame's offset (before the default camera runs) -> let it update -> add our layer:
--   over-the-shoulder offset (wall-safe), sprint FOV and bob, lean, shake and FOV punches.
-- Public API for other controllers:
--   CameraController.shake(intensity, duration)
--   CameraController.punchFov(deltaDegrees, duration)
--   CameraController.setCombatLock(on)   -- mouse centred, character faces where the camera looks
--   CameraController.setScripted(on)     -- give the camera to a cutscene (CameraType Scriptable)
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

local undo: CFrame? = nil -- the offset we applied last frame, so we can remove it
local offset = Vector3.zero
local fov = C.Fov
local bobT = 0
local roll = 0
local combatLock = false
local scripted = false
local shakes: { { i: number, t: number, d: number } } = {}
local punches: { { a: number, t: number, d: number } } = {}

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

function CameraController.shake(intensity: number, duration: number)
	table.insert(shakes, { i = intensity, t = 0, d = math.max(duration, 0.01) })
end

function CameraController.punchFov(delta: number, duration: number)
	table.insert(punches, { a = delta, t = 0, d = math.max(duration, 0.01) })
end

function CameraController.isCombatLocked(): boolean
	return combatLock
end

function CameraController.setCombatLock(on: boolean)
	if combatLock == on then
		return
	end
	combatLock = on
	local _, hum = character()
	if hum then
		hum.AutoRotate = not on
	end
	if not on then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	CameraController.combatLockChanged:Fire(on)
end

function CameraController.setScripted(on: boolean)
	scripted = on
	local cam = workspace.CurrentCamera
	if on then
		if undo then
			cam.CFrame = cam.CFrame * undo:Inverse()
			undo = nil
		end
		CameraController.setCombatLock(false)
		cam.CameraType = Enum.CameraType.Scriptable
	else
		cam.CameraType = Enum.CameraType.Custom
		local _, hum = character()
		if hum then
			cam.CameraSubject = hum
		end
	end
end

local function before()
	-- runs before the default camera: hand it back the clean CFrame it produced last frame
	if undo and not scripted then
		local cam = workspace.CurrentCamera
		cam.CFrame = cam.CFrame * undo:Inverse()
	end
	undo = nil
end

local function after(dt: number)
	local cam = workspace.CurrentCamera
	local char, hum, root = character()

	-- FOV: base + sprint + punches
	local sprinting = char ~= nil and char:GetAttribute("Sprinting") == true and hum ~= nil and hum.MoveDirection.Magnitude > 0.1
	local targetFov = if sprinting then C.SprintFov else C.Fov
	fov += (targetFov - fov) * (1 - math.exp(-C.FovLerp * dt))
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

	-- shoulder offset in camera space, shrunk if a wall is in the way
	local zoom = (cam.CFrame.Position - cam.Focus.Position).Magnitude
	local want = if combatLock then C.CombatShoulderOffset else C.ShoulderOffset
	if zoom < 1.5 then
		want = Vector3.zero -- first person
	end
	rayParams.FilterDescendantsInstances = { char }
	local right = cam.CFrame.RightVector
	local side = want.X
	if side > 0 then
		local hit = workspace:Raycast(cam.CFrame.Position, right * (side + 0.6), rayParams)
		if hit then
			side = math.max(0, hit.Distance - 0.6)
		end
	end
	want = Vector3.new(side, want.Y, want.Z)
	offset = offset:Lerp(want, 1 - math.exp(-C.OffsetLerp * dt))

	-- sprint bob and lean
	local speed = Vector2.new(root.AssemblyLinearVelocity.X, root.AssemblyLinearVelocity.Z).Magnitude
	local bob = Vector3.zero
	if sprinting and hum.FloorMaterial ~= Enum.Material.Air then
		bobT += dt * C.SprintBobRate * math.clamp(speed / 20, 0.5, 1.4)
		bob = Vector3.new(math.cos(bobT) * C.SprintBob * 0.6, math.abs(math.sin(bobT)) * C.SprintBob, 0)
	end
	local turn = 0
	if sprinting then
		local camFlat = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
		local md = hum.MoveDirection
		if camFlat.Magnitude > 0 and md.Magnitude > 0 then
			turn = camFlat.Unit:Cross(md.Unit).Y
		end
	end
	roll += (math.rad(C.SprintRoll) * -turn - roll) * (1 - math.exp(-6 * dt))

	-- shake (decaying noise)
	local shakeRot = Vector3.zero
	local t = os.clock()
	for i = #shakes, 1, -1 do
		local s = shakes[i]
		s.t += dt
		if s.t >= s.d then
			table.remove(shakes, i)
		else
			local a = s.i * (1 - s.t / s.d) ^ 2
			shakeRot += Vector3.new(
				math.noise(t * 25, 0, i) * a,
				math.noise(0, t * 25, i) * a,
				math.noise(i, 0, t * 25) * a * 0.5
			)
		end
	end

	local o = CFrame.new(offset + bob) * CFrame.Angles(math.rad(shakeRot.X), math.rad(shakeRot.Y), roll + math.rad(shakeRot.Z))
	cam.CFrame = cam.CFrame * o
	undo = o

	-- combat lock: keep the mouse centred and turn the character to the camera's yaw
	if combatLock then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		local look = cam.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 and not sprinting and char:GetAttribute("Dodging") ~= true then
			hum.AutoRotate = false
			local goal = CFrame.lookAt(root.Position, root.Position + flat)
			root.CFrame = root.CFrame:Lerp(goal, 1 - math.exp(-18 * dt))
		else
			hum.AutoRotate = true
		end
	end
end

function CameraController.init()
	player.CameraMinZoomDistance = C.MinZoom
	player.CameraMaxZoomDistance = C.MaxZoom
end

function CameraController.start()
	RunService:BindToRenderStep("HollowCameraUndo", Enum.RenderPriority.Camera.Value - 1, before)
	RunService:BindToRenderStep("HollowCameraLayer", Enum.RenderPriority.Camera.Value + 1, after)

	-- start at a comfortable distance, then let the player zoom freely
	task.defer(function()
		player.CameraMinZoomDistance = C.DefaultZoom
		task.wait(0.2)
		player.CameraMinZoomDistance = C.MinZoom
	end)

	ContextActionService:BindAction("Hollow_CombatLock", function(_, state)
		if state == Enum.UserInputState.Begin then
			CameraController.setCombatLock(not combatLock)
		end
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(Config.Keys.CombatLock))
	ContextActionService:SetTitle("Hollow_CombatLock", "Lock")
	ContextActionService:SetPosition("Hollow_CombatLock", UDim2.new(1, -170, 1, -160))

	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid") :: Humanoid
		hum.AutoRotate = not combatLock
		offset = Vector3.zero
	end)
end

return CameraController
