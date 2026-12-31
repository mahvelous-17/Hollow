--!strict
--[[
	The local player's flight: the Lantern Moth's wings (T). CharacterController calls step() in
	place of its ground movement while mode() is set, and turns the body; FlightMotion draws it.

	  Fly    hovers, goes where you push. Jump climbs, C sinks, and pushing forward also follows
	         the camera when it looks well up or down (the only way down on touch and gamepad)
	  Glide  the wings only hold: you sink and steer until you land. T in the air starts it, and
	         so do running out of stamina and getting into combat with another player

	The start is predicted. The server's word is the attribute Flight (Services.FlightService).
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Config = require(Hollow:WaitForChild("Config"))
local FlightRules = require(Hollow:WaitForChild("Combat"):WaitForChild("FlightRules"))
local Net = require(Hollow:WaitForChild("Net"))
local FlightMotion = require(script.Parent:WaitForChild("FlightMotion"))

local F = Config.Flight
local ANSWER = 0.8 -- seconds the server's answer may take before we believe the attribute instead
local ABOVE = 2 -- studs over the target an attack in the air is made from: clear of the ground it stands on
local FLAT = Vector3.new(1, 0, 1)
local player = Players.LocalPlayer

export type Input = {
	stick: Vector3, -- world space, flat, 0..1
	up: boolean,
	down: boolean,
	fast: boolean,
	strike: Vector3?, -- an attack moves us along the ground plane at this velocity
	target: BasePart?, -- and toward the height of this one
	dash: Vector3?, -- a dash does; it has its own mover
	touching: boolean, -- something is under our feet
}

local Flight = {}

local mode: FlightRules.Mode? = nil
local velocity = Vector3.zero
local since = 0 -- take-off, os.clock
local sentAt = 0
local mover: LinearVelocity? = nil

local function send(what: string)
	sentAt = os.clock()
	Net.event("Movement", "Fly"):FireServer(what)
end

local function setMode(new: FlightRules.Mode?)
	mode = new
	FlightMotion.mine = new
end

function Flight.mode(): FlightRules.Mode?
	return mode
end

--- Let go of the body. `silent` when the server already knows.
function Flight.stop(silent: boolean?)
	if not mode then
		return
	end
	setMode(nil)
	if mover then
		mover:Destroy()
		mover = nil
	end
	if not silent then
		send("Land")
	end
end

--- T: take off, or from flight fold to a glide, or from a glide beat the wings again.
--- Returns false when there is too little stamina.
function Flight.toggle(char: Model, root: BasePart): boolean
	if mode == "Fly" then
		setMode("Glide")
		send("Glide")
		return true
	end
	if not FlightRules.mayFly(char, player) or not FlightRules.mayBeat(player) then
		return true
	end
	local stamina = player:GetAttribute("Stamina")
	if player:GetAttribute("Exhausted") == true or (type(stamina) == "number" and stamina < F.MinStamina) then
		return false
	end
	if not mode then
		velocity = root.AssemblyLinearVelocity
		local lv = Instance.new("LinearVelocity")
		lv.Name = "Flight"
		lv.Attachment0 = root:FindFirstChild("RootAttachment") :: Attachment
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		lv.VectorVelocity = velocity
		lv.Parent = root
		mover = lv
	end
	since = os.clock()
	setMode("Fly")
	send("Fly")
	return true
end

--- Whether we still fly. Ends it when the rules or the server say so.
function Flight.check(char: Model): boolean
	if not mode then
		return false
	end
	if not FlightRules.mayFly(char, player) then
		Flight.stop()
		return false
	end
	if mode == "Fly" and not FlightRules.mayBeat(player) then
		setMode("Glide") -- a fight has started; the server does the same
	end
	if os.clock() - sentAt > ANSWER then
		local told = FlightRules.modeOf(char)
		if not told then
			Flight.stop(true)
			return false
		elseif told == "Glide" then
			setMode("Glide")
		end
	end
	return true
end

local function toward(v: Vector3, goal: Vector3, most: number): Vector3
	local d = goal - v
	return if d.Magnitude <= most then goal else v + d.Unit * most
end

--- One frame. Returns the velocity, and true when this frame touched down.
function Flight.step(root: BasePart, input: Input, dt: number): (Vector3, boolean)
	local lv = mover
	if not lv or not lv.Parent then
		Flight.stop()
		return velocity, false
	end
	local gliding = mode == "Glide"
	local age = os.clock() - since
	local stick = input.stick
	local pushing = stick.Magnitude > 0.1

	-- held up by a wall or a ceiling: do not store speed against it
	local actual = root.AssemblyLinearVelocity
	if (velocity * FLAT).Magnitude > 8 and (actual * FLAT).Magnitude < (velocity * FLAT).Magnitude * 0.4 then
		velocity = actual * FLAT + Vector3.new(0, velocity.Y, 0)
	end
	if velocity.Y > 6 and actual.Y < 1 and age > 0.2 then
		velocity *= FLAT
	end

	-- ---- along the ground plane
	local flat = velocity * FLAT
	if input.dash then
		flat = input.dash
	elseif input.strike then
		flat = input.strike
	else
		local top = if gliding then F.GlideSpeed elseif input.fast then F.FastSpeed else F.Speed
		local goal = if pushing then stick * top else Vector3.zero
		flat = toward(flat, goal, (if pushing then F.Accel else F.Brake) * dt)
	end

	-- ---- up and down
	local rise = 0
	if input.up and not gliding then
		rise = F.Climb
	elseif input.down then
		rise = -F.Dive
	elseif pushing and not input.strike then
		-- flying the way the camera looks, once it looks clearly up or down
		local look = workspace.CurrentCamera.CFrame.LookVector
		local ahead = look * FLAT
		if ahead.Magnitude > 0.05 then
			local pitch = math.deg(math.asin(look.Y))
			local past = if pitch > F.LookUp then pitch - F.LookUp elseif pitch < F.LookDown then pitch - F.LookDown else 0
			rise = math.clamp(past / 25, -1, 1) * math.max(stick:Dot(ahead.Unit), 0) * (if past > 0 then F.Climb else F.Dive)
		end
	end
	if gliding then
		rise = math.min(rise, 0) - F.Sink
		rise = math.max(rise, -F.Dive)
	end
	if input.strike and input.target then
		-- an attack in the air drifts to the height of its target
		rise = math.clamp((input.target.Position.Y + ABOVE - root.Position.Y) * 6, -F.Climb, F.Climb)
	end
	if age < F.LeapTime and not gliding then
		rise = math.max(rise, F.Leap * (1 - 0.6 * age / F.LeapTime)) -- the first downbeat throws you up
	end
	local vy = velocity.Y + math.clamp(rise - velocity.Y, -F.Lift * dt, F.Lift * dt) * (if age < 0.12 then 3 else 1)
	if root.Position.Y > F.Ceiling then
		vy = math.min(vy, 0)
	end

	local landed = false
	if input.touching and age > F.LeapTime then
		if vy < -2 and not input.strike then
			landed = true
		else
			vy = math.max(vy, 3) -- skimming a roof: stay just clear of it
		end
	end

	velocity = flat + Vector3.new(0, vy, 0)
	local force = root.AssemblyMass * 3000
	lv.MaxAxesForce = if input.dash then Vector3.new(0, force, 0) else Vector3.one * force
	lv.VectorVelocity = velocity
	if landed then
		Flight.stop()
	end
	return velocity, landed
end

return Flight
