--!strict
--[[
	How a hit moves a body, the same for players (on their own client) and NPCs (on the
	server): fast off the hit, then easing to a stop, instead of one constant speed that
	ends dead. The body covers `velocity * duration` studs along the ground. Upward speed
	is held for LIFT_TIME only, then gravity has it. A new push replaces the last one.
]]

local RunService = game:GetService("RunService")

local Push = {}

Push.PARRY_TIME = 0.2
local LIFT_TIME = 0.08
local FORCE = 4000 -- per unit of mass: beats the Humanoid's own braking

--- How long the push of a move takes.
function Push.time(move: { heavy: boolean, pull: number? }): number
	return if move.pull then 0.24 elseif move.heavy then 0.4 else 0.2
end

function Push.apply(root: BasePart, velocity: Vector3, duration: number)
	local last = root:FindFirstChild("CombatPush")
	if last then
		last:Destroy()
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
