--!strict
-- Local character feel: walk/sprint speed ramps, dodge dash, movement locks, procedural lean.
-- Sprint and dodge are predicted here and confirmed by the server (Services.Movement), which owns
-- stamina, cooldowns and i-frames.
-- API:  CharacterController.dodged:Connect(function(direction) end)
--       CharacterController.isSprinting()
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Config = require(Hollow:WaitForChild("Config"))
local Net = require(Hollow:WaitForChild("Net"))
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local Signal = require(Hollow:WaitForChild("Signal"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))

local M = Config.Movement
local player = Players.LocalPlayer

local CharacterController = {}
CharacterController.dodged = Signal.new() :: Signal.Signal<Vector3>

local sprintRemote: RemoteEvent
local dodgeRemote: RemoteEvent

local char: Model? = nil
local hum: Humanoid? = nil
local root: BasePart? = nil
local rootJoint: Motor6D? = nil
local rootC0: CFrame = CFrame.identity
local baseJump = 7.2

local sprintHeld = false
local sprintToggle = false -- touch uses a toggle
local needRepress = false -- after running dry, let go of sprint and press again
local sprinting = false -- what we told the server
local speed = M.WalkSpeed
local lastDodge = -math.huge
local airDodges = 0
local dodgeUntil = 0
local lean = CFrame.identity

local function attr(name: string): any
	return player:GetAttribute(name)
end

local function stamina(): number
	local s = attr("Stamina")
	return if type(s) == "number" then s else M.StaminaMax
end

local function setSprinting(on: boolean)
	if sprinting == on then
		return
	end
	sprinting = on
	sprintRemote:FireServer(on)
end

local function wantsSprint(): boolean
	if not (sprintHeld or sprintToggle) or needRepress or not hum then
		return false
	end
	if attr("LockSprint") or attr("Exhausted") or stamina() <= 0 then
		return false
	end
	if not CharacterState.canAct(char) then
		return false
	end
	return true
end

-- procedural afterimage: faint red silhouettes left behind during a dodge
local function afterimage()
	if not char then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "HollowAfterimage"
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.Transparency < 1 then
			local ok, ghost = pcall(function()
				return d:Clone()
			end)
			if ok and ghost then
				ghost:ClearAllChildren()
				ghost.Anchored = true
				ghost.CanCollide = false
				ghost.CanQuery = false
				ghost.CanTouch = false
				ghost.CastShadow = false
				ghost.Massless = true
				ghost.Material = Enum.Material.Neon
				ghost.Color = Color3.fromRGB(150, 18, 30)
				ghost.Transparency = 0.72
				if ghost:IsA("MeshPart") then
					ghost.TextureID = ""
				end
				ghost.CFrame = d.CFrame
				ghost.Parent = folder
				TweenService:Create(ghost, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Transparency = 1,
				}):Play()
			end
		end
	end
	folder.Parent = workspace
	task.delay(0.4, function()
		folder:Destroy()
	end)
end

local function dodge()
	if not hum or not root or not char then
		return
	end
	local now = os.clock()
	if now - lastDodge < M.DodgeCooldown or now < dodgeUntil then
		return
	end
	if attr("LockDodge") or stamina() < M.DodgeCost or not CharacterState.canAct(char) then
		return
	end
	local inAir = hum.FloorMaterial == Enum.Material.Air
	if inAir and airDodges >= M.AirDodges then
		return
	end
	if inAir then
		airDodges += 1
	end

	local cam = workspace.CurrentCamera
	local dir = hum.MoveDirection
	local back = false
	if dir.Magnitude < 0.1 then
		-- no input: backstep away from where the camera looks
		local look = cam.CFrame.LookVector
		dir = -Vector3.new(look.X, 0, look.Z)
		back = true
	end
	dir = Vector3.new(dir.X, 0, dir.Z).Unit

	lastDodge = now
	dodgeUntil = now + M.DodgeDuration
	dodgeRemote:FireServer(dir)
	CharacterController.dodged:Fire(dir)

	-- dash: velocity on the horizontal plane only, easing out; gravity still applies
	local att = Instance.new("Attachment")
	att.Name = "HollowDodgeAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "HollowDodge"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(1, 0, 1) * 1e6
	-- velocity eases out as (1-k)^1.6, which averages 1/2.6 of the peak: scale so we cover DodgeDistance
	local peak = M.DodgeDistance / M.DodgeDuration * 2.6
	lv.VectorVelocity = dir * peak
	lv.Parent = root
	if inAir then
		-- a little lift so air dodges feel like a hop rather than a drop
		root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, math.max(root.AssemblyLinearVelocity.Y, 18), root.AssemblyLinearVelocity.Z)
	end

	-- lean into the dash relative to the body
	local localDir = root.CFrame:VectorToObjectSpace(dir)
	local pitch = -localDir.Z * math.rad(if back then 14 else 22)
	local rollA = -localDir.X * math.rad(18)
	local start = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local k = (os.clock() - start) / M.DodgeDuration
		if k >= 1 or not lv.Parent then
			conn:Disconnect()
			lv:Destroy()
			att:Destroy()
			return
		end
		-- ease out: fast start, soft stop
		lv.VectorVelocity = dir * peak * (1 - k) ^ 1.6
		local w = math.sin(math.pi * k)
		lean = CFrame.Angles(pitch * w, 0, rollA * w) * CFrame.new(0, -0.35 * w, 0)
	end)

	afterimage()
	task.delay(M.DodgeDuration * 0.45, afterimage)
	CameraController.punchFov(6, 0.35)
	CameraController.shake(0.35, 0.18)
end

local function bindCharacter(c: Model)
	char = c
	hum = c:WaitForChild("Humanoid") :: Humanoid
	root = c:WaitForChild("HumanoidRootPart") :: BasePart
	sprinting = false
	speed = M.WalkSpeed
	airDodges = 0
	lean = CFrame.identity
	assert(hum)
	baseJump = hum.JumpHeight
	-- the joint that connects the root to the body: R15 "Root" in LowerTorso, R6 "RootJoint"
	rootJoint = nil
	for _, d in c:GetDescendants() do
		if d:IsA("Motor6D") and d.Part0 == root then
			rootJoint = d
			rootC0 = d.C0
			break
		end
	end
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
			airDodges = 0
		end
	end)
end

local function step(dt: number)
	if not hum or not root or hum.Health <= 0 then
		return
	end
	local locked = attr("LockMove") == true or CharacterState.isStunned(char)
	local want = wantsSprint()
	if want ~= sprinting then
		setSprinting(want)
	end

	local mult = attr("SpeedMult")
	mult = if type(mult) == "number" then mult else 1
	local target = (if sprinting and hum.MoveDirection.Magnitude > 0.1 then M.SprintSpeed else M.WalkSpeed) * mult
	if locked then
		target = 0
		speed = 0
	end
	local ramp = if target > speed then M.SpeedRampUp else M.SpeedRampDown
	local rate = (M.SprintSpeed - M.WalkSpeed) / math.max(ramp, 0.01)
	if target > speed then
		speed = math.min(target, speed + rate * dt)
	else
		speed = math.max(target, speed - rate * dt)
	end
	hum.WalkSpeed = speed
	hum.JumpHeight = if locked or attr("LockJump") then 0 else baseJump

	-- forward lean while sprinting, plus the dodge lean
	if rootJoint then
		local runLean = if sprinting and hum.MoveDirection.Magnitude > 0.1 then math.rad(-9) else 0
		if os.clock() >= dodgeUntil then
			lean = lean:Lerp(CFrame.identity, 1 - math.exp(-14 * dt))
		end
		rootJoint.C0 = rootC0 * CFrame.Angles(runLean * math.clamp(speed / M.SprintSpeed, 0, 1), 0, 0) * lean
	end
end

function CharacterController.isSprinting(): boolean
	return sprinting
end

function CharacterController.init()
	sprintRemote = Net.event("Movement", "Sprint")
	dodgeRemote = Net.event("Movement", "Dodge")
end

function CharacterController.start()
	Net.event("Movement", "SprintDenied").OnClientEvent:Connect(function()
		sprinting = false
		sprintToggle = false
		needRepress = sprintHeld
	end)
	Net.event("Movement", "DodgeDenied").OnClientEvent:Connect(function()
		-- server refused (cooldown/stamina mismatch): nothing to roll back, the dash is short
	end)

	ContextActionService:BindAction("Hollow_Sprint", function(_, state, input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if state == Enum.UserInputState.Begin then
				sprintToggle = not sprintToggle
			end
		else
			sprintHeld = state == Enum.UserInputState.Begin
			if sprintHeld then
				needRepress = false
			end
		end
		return Enum.ContextActionResult.Pass
	end, true, table.unpack(Config.Keys.Sprint))
	ContextActionService:SetTitle("Hollow_Sprint", "Run")
	ContextActionService:SetPosition("Hollow_Sprint", UDim2.new(1, -100, 1, -220))

	ContextActionService:BindAction("Hollow_Dodge", function(_, state)
		if state == Enum.UserInputState.Begin then
			dodge()
		end
		return Enum.ContextActionResult.Sink
	end, true, table.unpack(Config.Keys.Dodge))
	ContextActionService:SetTitle("Hollow_Dodge", "Dodge")
	ContextActionService:SetPosition("Hollow_Dodge", UDim2.new(1, -170, 1, -100))

	UserInputService.WindowFocusReleased:Connect(function()
		sprintHeld = false
	end)

	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
	RunService:BindToRenderStep("HollowCharacter", Enum.RenderPriority.Input.Value + 1, step)
end

return CharacterController
