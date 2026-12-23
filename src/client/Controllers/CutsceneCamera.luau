--!strict
-- CutsceneCamera: smooth scripted shots for story beats (the hunt's reveal / caught / dialogue shots).
--   CutsceneCamera.follow(focus, { low = bool?, fov = number?, time = number? })
--       Over-the-shoulder two-shot on `focus` (a Model or BasePart). It is recomputed every rendered
--       frame from where both characters are now and the camera springs toward it, so moving actors
--       stay framed and nothing judders (a one-off tween to a fixed point did).
--   CutsceneCamera.release(time?)
--       Glides back to where the gameplay camera was relative to the player when the shot began, then
--       hands control back. No hard cut.
-- Uses CameraController.setScripted, so the foundation camera layer stays out of the way.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CutsceneCamera = {}

local player = Players.LocalPlayer
local CameraController: any = nil
local BIND = "HollowCutsceneCam"

type State = {
	focus: Instance?,
	low: boolean,
	fovGoal: number,
	speed: number,
	pos: Vector3,
	posVel: Vector3,
	aim: Vector3,
	aimVel: Vector3,
	fov: number,
	fovVel: number,
	rel: CFrame?, -- gameplay camera when the shot began, position taken relative to the root
	fov0: number,
	releasing: boolean,
}
local state: State? = nil

local function crit(x: any, v: any, goal: any, w: number, dt: number): (any, any)
	local e = math.exp(-w * dt)
	local d = x - goal
	local k = (v + d * w) * dt
	return goal + (d + k) * e, (v - k * w) * e
end

local function headOf(m: Instance?): BasePart?
	if not m then
		return nil
	end
	return (m:FindFirstChild("Head") or m:FindFirstChild("HumanoidRootPart") or (m:IsA("BasePart") and m or nil)) :: BasePart?
end

local function rootPart(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function setScripted(on: boolean)
	if CameraController and CameraController.setScripted then
		CameraController.setScripted(on)
	else
		workspace.CurrentCamera.CameraType = on and Enum.CameraType.Scriptable or Enum.CameraType.Custom
	end
end

-- where the shot wants the camera this frame
local function goal(s: State): (Vector3?, Vector3?)
	local char = player.Character
	local me = char and headOf(char)
	local fh = headOf(s.focus)
	if not me or not fh then
		return nil, nil
	end
	local a, b = me.Position, fh.Position
	local dir = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, -1)
	local right = dir:Cross(Vector3.yAxis)
	if s.low then
		return a + dir * 1.2 - Vector3.new(0, 1.8, 0) + right * 1.2, b
	end
	return a - dir * 4.2 + right * 2.1 + Vector3.new(0, 0.7, 0), b - Vector3.new(0, 0.4, 0)
end

local function stepFn(dt: number)
	local s = state
	if not s then
		return
	end
	dt = math.min(dt, 1 / 20)
	local cam = workspace.CurrentCamera
	local p, aim = goal(s)
	if s.releasing then
		local root = rootPart()
		if root and s.rel then
			-- the default camera keeps its own world yaw/pitch, so return to the same world angle at the
			-- same offset from wherever the player is now: that is the pose it resumes with
			local back = s.rel + root.Position
			p, aim = back.Position, back.Position + back.LookVector * 10
		end
	end
	if p and aim then
		s.pos, s.posVel = crit(s.pos, s.posVel, p, s.speed, dt)
		s.aim, s.aimVel = crit(s.aim, s.aimVel, aim, s.speed * 1.3, dt)
	end
	s.fov, s.fovVel = crit(s.fov, s.fovVel, s.fovGoal, s.speed, dt)
	cam.CFrame = CFrame.lookAt(s.pos, s.aim)
	cam.FieldOfView = s.fov
end

function CutsceneCamera.isActive(): boolean
	return state ~= nil
end

function CutsceneCamera.follow(focus: Instance?, opts: { low: boolean?, fov: number?, time: number? }?)
	local o = opts or {}
	local cam = workspace.CurrentCamera
	local root = rootPart()
	local s = state
	if not s then
		local cf = cam.CFrame
		s = {
			focus = focus, low = false, fovGoal = 52, speed = 4,
			pos = cf.Position, posVel = Vector3.zero,
			aim = cf.Position + cf.LookVector * 10, aimVel = Vector3.zero,
			fov = cam.FieldOfView, fovVel = 0,
			rel = root and (cf - root.Position) or nil,
			fov0 = cam.FieldOfView, releasing = false,
		}
		state = s
		setScripted(true)
		RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 10, stepFn)
	end
	local st = state :: State
	st.focus = focus
	st.low = o.low == true
	st.fovGoal = o.fov or (st.low and 62 or 52)
	-- a spring settles in about 4 / speed seconds
	st.speed = 4 / math.max(o.time or 0.9, 0.2)
	st.releasing = false
end

function CutsceneCamera.release(time: number?)
	local s = state
	if not s or s.releasing then
		return
	end
	s.releasing = true
	s.fovGoal = s.fov0
	local t = time or 0.6
	s.speed = 4 / math.max(t, 0.2)
	task.delay(t, function()
		if state == s and s.releasing then
			RunService:UnbindFromRenderStep(BIND)
			workspace.CurrentCamera.FieldOfView = s.fov0
			state = nil
			setScripted(false)
		end
	end)
end

function CutsceneCamera.init()
	local m = script.Parent and script.Parent:FindFirstChild("CameraController")
	if m then
		local ok, mod = pcall(require, m :: ModuleScript)
		if ok then
			CameraController = mod
		end
	end
	player.CharacterAdded:Connect(function()
		if state then
			RunService:UnbindFromRenderStep(BIND)
			state = nil
			setScripted(false)
		end
	end)
end

function CutsceneCamera.start() end

return CutsceneCamera
