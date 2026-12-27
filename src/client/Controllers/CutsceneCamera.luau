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
	rot: CFrame, -- current look, rotation only (springs by angle, so it can never whip through the aim point)
	angVel: number,
	fov: number,
	fovVel: number,
	rel: CFrame?, -- gameplay camera when the shot began, position taken relative to the root
	fov0: number,
	releasing: boolean,
	side: number, -- which shoulder the two-shot is over: 1 right, -1 left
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
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

-- keep the camera on our side of walls and bushes: pull it in towards `from` if something is in the way
local function unblock(from: Vector3, to: Vector3, ignore: { Instance }): Vector3
	local skip = table.clone(ignore)
	local d = to - from
	for _ = 1, 4 do
		rayParams.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(from, d, rayParams)
		if not hit then
			return to
		end
		-- invisible zones and markers don't block the view
		if (hit.Instance :: BasePart).Transparency < 0.95 then
			return hit.Position - d.Unit * 0.6
		end
		table.insert(skip, hit.Instance)
	end
	return to
end

-- can the camera at `from` see the focus? (its head or its middle, through anything see-through)
local function sees(from: Vector3, focus: Instance, ignore: { Instance }): boolean
	local targets = {}
	local h = headOf(focus)
	if h then
		table.insert(targets, h.Position)
	end
	if focus:IsA("Model") then
		table.insert(targets, focus:GetPivot().Position)
	end
	for _, to in targets do
		if (unblock(from, to, ignore) - to).Magnitude < 0.05 then
			return true
		end
	end
	return false
end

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
	local ignore = { char :: Instance }
	local fm = s.focus and (s.focus:IsA("Model") and s.focus or s.focus:FindFirstAncestorOfClass("Model"))
	if fm then
		table.insert(ignore, fm)
	end
	if s.low then
		return unblock(a, a + dir * 1.2 - Vector3.new(0, 1.8, 0) + right * 1.4, ignore), b
	end
	-- a wide over-the-shoulder two-shot: far enough back and to the side that the player's own body
	-- (and kagune) sits at the frame edge, aimed between the two of them, weighted to the focus
	local from = a + Vector3.new(0, 0.5, 0)
	local function place(side: number, lift: number, back: number): Vector3
		local want = a - dir * back + right * (3.0 * side) + Vector3.new(0, 1.3 + lift, 0)
		local cam = unblock(from, want, ignore)
		local short = back - (cam - a).Magnitude
		if short > 0.5 then
			-- a wall or bush pulled the camera in (narrow alley): crane up over the shoulder instead
			cam = unblock(from, want + Vector3.new(0, short * 0.7, 0) + dir * short * 0.5, ignore)
		end
		return cam
	end
	-- keep the side we're on; if a pole, sign or wall hides the focus from there, try the other
	-- shoulder, then a higher angle, and stay with the first one that can see them
	local side = s.side
	local tries = {
		{ side, 0, 5.6 },
		{ -side, 0, 5.6 },
		{ side, 2.6, 4.6 },
		{ -side, 2.6, 4.6 },
	}
	local fm2 = fm or fh
	for _, t in tries do
		local cam = place(t[1], t[2], t[3])
		if sees(cam, fm2 :: Instance, ignore) then
			s.side = t[1]
			return cam, a:Lerp(b, 0.72) - Vector3.new(0, 0.3, 0)
		end
	end
	return place(side, 0, 5.6), a:Lerp(b, 0.72) - Vector3.new(0, 0.3, 0)
end

-- fade whatever of the player's own character is between the camera and the focus (kagune, hair)
local faded: { [BasePart]: boolean } = {}
local fadeParams = RaycastParams.new()
fadeParams.FilterType = Enum.RaycastFilterType.Include

local function restoreFade()
	for part in faded do
		if part.Parent then
			part.LocalTransparencyModifier = 0
		end
	end
	table.clear(faded)
end

local function fadeBlockers(s: State, camPos: Vector3)
	local char = player.Character
	local fh = headOf(s.focus)
	if not char or not fh then
		return
	end
	local now: { [BasePart]: boolean } = {}
	local me = headOf(char)
	local blocking = false
	if me then
		-- does the line from the camera to the focus pass close to our own head? (hair and hats don't
		-- take raycasts, so test the distance to the line instead)
		-- (measured from just above the head, wide enough for hats and kagune)
		local top = me.Position + Vector3.new(0, 0.6, 0)
		local d = fh.Position - camPos
		local t = math.clamp((top - camPos):Dot(d) / d:Dot(d), 0, 1)
		blocking = (camPos + d * t - top).Magnitude < 2.3 or (camPos - me.Position).Magnitude < 3.6
	end
	if blocking then
		-- ghost the whole body so the shot reads
		for _, d in char:GetDescendants() do
			if d:IsA("BasePart") then
				now[d] = true
				d.LocalTransparencyModifier = 0.6
			end
		end
	end
	fadeParams.FilterDescendantsInstances = { char }
	local from = camPos
	for _ = 1, 6 do
		local d = fh.Position - from
		local hit = workspace:Raycast(from, d, fadeParams)
		if not hit then
			break
		end
		local part = hit.Instance :: BasePart
		now[part] = true
		part.LocalTransparencyModifier = 0.8
		from = hit.Position + d.Unit * 0.05
	end
	for part in faded do
		if not now[part] and part.Parent then
			part.LocalTransparencyModifier = 0
		end
	end
	faded = now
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
		local want = CFrame.lookAt(p, aim).Rotation
		local _, turn = (s.rot:Inverse() * want):ToAxisAngle()
		if not s.releasing and math.abs(turn) > math.rad(100) then
			-- the new subject is behind us (he steps out behind the player): a clean cut reads better
			-- than a whip-pan through the player's head
			s.pos, s.posVel = p, Vector3.zero
			s.rot, s.angVel = want, 0
		else
			s.pos, s.posVel = crit(s.pos, s.posVel, p, s.speed, dt)
			-- spring the remaining angle to zero, then slerp that far towards the goal look
			local left = math.abs(turn)
			if left > 1e-4 then
				local nxt, v = crit(left, s.angVel, 0, s.speed * 1.2, dt)
				s.angVel = v
				s.rot = s.rot:Lerp(want, math.clamp(1 - nxt / left, 0, 1))
			else
				s.rot, s.angVel = want, 0
			end
		end
	end
	s.fov, s.fovVel = crit(s.fov, s.fovVel, s.fovGoal, s.speed, dt)
	cam.CFrame = CFrame.new(s.pos) * s.rot
	cam.FieldOfView = s.fov
	if s.releasing then
		restoreFade()
	else
		fadeBlockers(s, s.pos)
	end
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
			rot = cf.Rotation, angVel = 0,
			fov = cam.FieldOfView, fovVel = 0,
			rel = root and (cf - root.Position) or nil,
			fov0 = cam.FieldOfView, releasing = false, side = 1,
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
			restoreFade()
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
