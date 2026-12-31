--!strict
--[[
	How a hit moves a body, the same for players (on their own client) and NPCs (on the
	server): fast off the hit, then easing to a stop, instead of one constant speed that
	ends dead. The body covers `velocity * duration` studs along the ground. Upward speed
	is held for LIFT_TIME only, then gravity has it. A new push replaces the last one.

	Air combos (Rise and Drop, see Combat/Kits) also hold bodies up: `hover` carries one to a
	height and keeps it there, `slam` throws it at the ground, `fall` lets go.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Push = {}

Push.PARRY_TIME = 0.2
Push.SLAM_SPEED = 105
local LIFT_TIME = 0.08
local HOVER_RATE = 13 -- higher = it gets there sooner
local HOVER_SPEED = 75
local SLAM_MAX = 0.4
local FORCE = 4000 -- per unit of mass: beats the Humanoid's own braking

--- How long the push of a move takes.
function Push.time(move: { heavy: boolean, pull: number? }): number
	return if move.pull then 0.24 elseif move.heavy then 0.4 else 0.2
end

local function clear(root: BasePart, name: string)
	local last = root:FindFirstChild(name)
	if last then
		last:Destroy()
	end
end

--- Straight up and down only, so it adds to a push or to the body's own walking.
local function vertical(root: BasePart): LinearVelocity
	clear(root, "CombatHover")
	local lv = Instance.new("LinearVelocity")
	lv.Name = "CombatHover"
	lv.Attachment0 = root:FindFirstChild("RootAttachment") :: Attachment
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(0, root.AssemblyMass * FORCE, 0)
	lv.VectorVelocity = Vector3.zero
	lv.Parent = root
	return lv
end

--- Rise `height` studs, fast at first, and hang there. Lets go after `seconds`.
function Push.hover(root: BasePart, height: number, seconds: number)
	local lv = vertical(root)
	local goal = root.Position.Y + height
	local t = 0
	local conn: RBXScriptConnection
	conn = RunService.PreSimulation:Connect(function(dt)
		t += dt
		if t >= seconds or not lv.Parent then
			conn:Disconnect()
			lv:Destroy()
			return
		end
		lv.VectorVelocity = Vector3.new(0, math.clamp((goal - root.Position.Y) * HOVER_RATE, -HOVER_SPEED, HOVER_SPEED), 0)
	end)
end

--- Straight down until the feet are near the ground.
function Push.slam(root: BasePart)
	local lv = vertical(root)
	lv.VectorVelocity = Vector3.new(0, -Push.SLAM_SPEED, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance }
	params.RespectCanCollide = true
	local t = 0
	local conn: RBXScriptConnection
	conn = RunService.PreSimulation:Connect(function(dt)
		t += dt
		local step = Vector3.new(0, -(3.5 + Push.SLAM_SPEED * dt), 0)
		if t >= SLAM_MAX or not lv.Parent or Workspace:Raycast(root.Position, step, params) then
			conn:Disconnect()
			if lv.Parent then
				lv:Destroy()
				root.AssemblyLinearVelocity *= Vector3.new(1, 0.2, 1) -- lands, instead of being pressed into the road
			end
		end
	end)
end

--- Let go of a body that hangs in the air.
function Push.fall(root: BasePart)
	clear(root, "CombatHover")
end

function Push.apply(root: BasePart, velocity: Vector3, duration: number)
	clear(root, "CombatPush")
	if velocity.Y ~= 0 then
		clear(root, "CombatHover")
	end
	local att = root:FindFirstChild("RootAttachment") :: Attachment?
	if not att then
		att = Instance.new("Attachment")
		att.Name = "RootAttachment"
		att.Parent = root
	end
	local flat = velocity * Vector3.new(1, 0, 1)
	local lift = Vector3.new(0, velocity.Y, 0)
	local force = root.AssemblyMass * FORCE
	local lv = Instance.new("LinearVelocity")
	lv.Name = "CombatPush"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(force, if velocity.Y > 0 then force else 0, force)
	lv.VectorVelocity = flat * 2 + lift
	lv.Parent = root

	local t = 0
	local conn: RBXScriptConnection
	conn = RunService.PreSimulation:Connect(function(dt)
		t += dt
		if t >= duration or not lv.Parent then
			conn:Disconnect()
			lv:Destroy()
			return
		end
		if t >= LIFT_TIME then
			lv.MaxAxesForce = Vector3.new(force, 0, force)
		end
		lv.VectorVelocity = flat * (2 * (1 - t / duration)) + lift
	end)
end

return Push
