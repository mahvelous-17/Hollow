--!strict
-- How the local character moves: weight, not switches. The stick asks for a heading and a speed; the
-- body accelerates, curves, plants to turn back, commits to jumps and rolls, and recovers from falls.
-- Sprint and dodge are predicted here and confirmed by the server (Services.Movement), which owns
-- stamina, cooldowns and i-frames. The body animation is in the Locomotion child module.
-- API:  CharacterController.dodged:Connect(function(direction, kind) end)
--       CharacterController.isSprinting()
--       CharacterController.isDodging()
--       CharacterController.isEvading()   -- the safe part of a dodge: no attack or block yet
--       CharacterController.mayDodge      -- set by combat: false while an attack can't be cut short
--       CharacterController.face(direction, seconds)   -- attacks: turn to a direction and hold it
--       CharacterController.strike(aim, move, target)  -- attacks: slow down and glide into the hit
--       CharacterController.endStrike()                -- the attack was stopped
-- Flying (T, Lantern Moth) is in the Flight child module; attacks and the dash work in the air too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Config = require(Hollow:WaitForChild("Config"))
local Net = require(Hollow:WaitForChild("Net"))
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local Signal = require(Hollow:WaitForChild("Signal"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local Locomotion = require(script:WaitForChild("Locomotion"))
local Flight = require(script:WaitForChild("Flight"))
local Kits = require(Hollow:WaitForChild("Combat"):WaitForChild("Kits"))

local M = Config.Movement
local DODGES = Config.Dodges
local player = Players.LocalPlayer

local CharacterController = {}
CharacterController.dodged = Signal.new() :: Signal.Signal<Vector3, string>
CharacterController.mayDodge = nil :: (() -> boolean)?
CharacterController.stunnedDash = nil :: (() -> boolean)? -- the dash key, pressed while stunned

local sprintRemote: RemoteEvent
local dodgeRemote: RemoteEvent

local char: Model? = nil
local hum: Humanoid? = nil
local root: BasePart? = nil
local baseJump = 7.2

-- input
local stick = Vector3.zero -- where the player is pushing, world space, length 0..1
local sprintHeld = false -- the dedicated sprint button
local tapAt: number? = nil -- roll/sprint key went down at
local sprintToggle = false -- touch uses a toggle
local needRepress = false -- after running dry, let go of sprint and press again
local sprinting = false -- what we told the server
local wantDodgeAt = -math.huge
local sinkHeld = false -- flying: go down
local wantDash = false -- the waiting dodge is a dash, not a roll
local tired: () -> () = function() end -- flashes the stamina bar

-- motion
local speed = 0
local heading = 0 -- yaw we travel along
local pivoting = false
local grounded = true
local fallSpeed = 0
local recoverUntil = 0
local recoverMult = 1
local driving = false -- we called Humanoid:Move last frame

type ActiveDodge = { kind: string, dir: Vector3, yaw: number, start: number, spec: Config.Dodge }
local dodge: ActiveDodge? = nil
local nextDodge = 0
local thrust: LinearVelocity? = nil -- drives a dash: walking alone is too soft to start and stop that fast
local airDashed = false

type Strike = { aim: Vector3, move: any, start: number, target: BasePart?, step: number }
local strike: Strike? = nil -- the attack that is moving us
local jumpSpent = false -- the jump key went into an air combo: it has to come up before the next jump
local walk = Vector3.zero -- during it: what the player's own steps add, and the glide on top
local glide = 0

local aimYaw = 0
local aimUntil = 0

-- ------------------------------------------------------------------ maths
local TAU = math.pi * 2
local function wrap(a: number): number
	return (a + math.pi) % TAU - math.pi
end
local function yawOf(v: Vector3): number
	return math.atan2(-v.X, -v.Z)
end
local function dirOf(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end
local function approach(v: number, goal: number, step: number): number
	return if v < goal then math.min(goal, v + step) else math.max(goal, v - step)
end
local function turnTo(yaw: number, goal: number, step: number): number
	return yaw + math.clamp(wrap(goal - yaw), -step, step)
end

local DASH_OUT = 0.25 -- share of the dash's top speed left at its end
local DASH_STEER = 4 -- rad/s the stick can bend it once it is no longer untouchable

-- Speed over a dodge, 0..1 in time. The roll carries through the tuck and settles as you stand up;
-- the backstep is one push. Scaled so the area covers exactly Distance.
local PROFILE: { [string]: (number) -> number } = {
	-- everything in the first moment, then it eases out to about sprint speed
	Dash = function(k)
		return if k < 0.28 then 1 else DASH_OUT + (1 - DASH_OUT) * (1 - (k - 0.28) / 0.72) ^ 2
	end,
	Roll = function(k)
		if k < 0.1 then
			return 0.65 + 3.5 * k
		elseif k < 0.45 then
			return 1
		end
		return 1 - 0.45 * ((k - 0.45) / 0.55) ^ 1.2
	end,
	Backstep = function(k)
		return math.min(1, 0.45 + 5 * k) * (1 - k) ^ 1.3
	end,
}
local PEAK: { [string]: number } = {}
for kind, f in PROFILE do
	local area = 0
	for i = 1, 100 do
		area += f((i - 0.5) / 100) / 100
	end
	PEAK[kind] = DODGES[kind].Distance / DODGES[kind].Duration / area
end

-- ------------------------------------------------------------------ state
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

local function holdsSprint(): boolean
	return sprintHeld or sprintToggle or (tapAt ~= nil and os.clock() - tapAt >= M.TapTime)
end

local function wantsSprint(moving: boolean): boolean
	if not holdsSprint() or Flight.mode() or needRepress or not moving or strike then
		return false
	end
	-- shiftlocked, only running forward is a sprint: sideways and backward are a jog
	local lockYaw = CameraController.getShiftLockYaw()
	if lockYaw and dirOf(lockYaw):Dot(stick.Unit) < 0.5 then
		return false
	end
	if attr("LockSprint") or attr("Exhausted") or stamina() <= 0 or os.clock() < recoverUntil then
		return false
	end
	return CharacterState.canAct(char)
end

-- ------------------------------------------------------------------ dodge
local function endDodge()
	dodge = nil
	if thrust then
		thrust:Destroy()
		thrust = nil
	end
end

local function push(velocity: Vector3)
	local body = root :: BasePart
	local lv = thrust
	if not lv then
		lv = Instance.new("LinearVelocity")
		lv.Name = "Dash"
		lv.Attachment0 = body:FindFirstChild("RootAttachment") :: Attachment
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		-- sideways only: gravity keeps pulling, so a dash in the air still falls
		lv.MaxAxesForce = Vector3.new(1, 0, 1) * body.AssemblyMass * 3000
		lv.Parent = body
		thrust = lv
	end
	lv.VectorVelocity = velocity
end

-- Returns true when the press is spent (started, or can't be afforded).
local function tryDodge(): boolean
	if not hum or not root or not char then
		return true
	end
	local now = os.clock()
	-- our own attack decides when it may be cut short; the server's Attacking arrives too late for that
	local free = if CharacterController.mayDodge then CharacterController.mayDodge() else CharacterState.canDodge(char)
	if now < nextDodge or not free or CharacterState.isStunned(char) or attr("LockDodge") then
		return false
	end
	if not grounded and (not wantDash or airDashed) then
		return false
	end
	local input = stick
	local steering = input.Magnitude > 0.1
	local kind = if wantDash then "Dash" elseif steering then "Roll" else "Backstep"
	local spec = DODGES[kind]
	if stamina() < spec.Cost then
		tired()
		return true
	end
	local _, facing = root.CFrame:ToOrientation()
	local lockYaw = CameraController.getShiftLockYaw()
	local dir, yaw
	if kind == "Dash" then
		-- where the stick points, or straight ahead; shiftlocked, the body keeps facing the target
		dir = if steering then input.Unit else dirOf(lockYaw or facing)
		yaw = lockYaw or yawOf(dir)
		airDashed = not grounded
	else
		dir = if kind == "Roll" then input.Unit else -dirOf(facing)
		yaw = if kind == "Roll" then yawOf(dir) else facing
	end

	endDodge()
	strike = nil
	nextDodge = now + spec.Cooldown
	dodge = { kind = kind, dir = dir, yaw = yaw, start = now, spec = spec }
	recoverUntil = 0
	aimUntil = 0
	pivoting = false
	dodgeRemote:FireServer(dir, kind)
	Locomotion.dodge(char, kind, dir)
	if kind == "Dash" then
		local right = workspace.CurrentCamera.CFrame.RightVector
		CameraController.punchFov(9, 0.42)
		CameraController.loosen(Config.Camera.DashSlack)
		CameraController.footfall(1.5, -dir:Dot(right) * 1.6) -- the view sinks and leans with it
	end
	CharacterController.dodged:Fire(dir, kind)
	return true
end

function CharacterController.isDodging(): boolean
	return dodge ~= nil
end

function CharacterController.isEvading(): boolean
	local d = dodge
	return d ~= nil and os.clock() - d.start < d.spec.IFrames
end

function CharacterController.isSprinting(): boolean
	return sprinting
end

--- Turn quickly to `direction` and keep facing it. Used by attacks.
function CharacterController.face(direction: Vector3, seconds: number)
	if dodge and dodge.kind == "Dash" and not CharacterController.isEvading() then
		endDodge() -- an attack out of a dash: the body turns to its target and keeps some of the speed
		speed = math.min(speed, M.SprintSpeed)
	end
	aimYaw = yawOf(direction)
	aimUntil = os.clock() + seconds
end

--- An attack starts. Until it ends you walk at its moveSpeed, and a step carries you into the hit:
--- toward `target` if there is one, but never into it. A run carries over into the first swing.
function CharacterController.strike(aim: Vector3, move: any, target: BasePart?)
	if not strike then
		walk, glide = dirOf(heading) * speed, 0
	end
	local reach = move.step
	if target and root and reach > 0 then
		local gap = ((target.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude - M.StrikeGap
		reach = math.clamp(gap, reach, reach * M.StrikeReach) -- strikeVelocity stops it short of the target
	end
	strike = { aim = aim, move = move, start = os.clock(), target = target, step = reach }
	jumpSpent = jumpSpent or move.launch ~= nil
	pivoting = false
end

function CharacterController.endStrike()
	strike = nil
end

--- The velocity an attack gives us this frame.
local function strikeVelocity(s: Strike, input: Vector3, mult: number, now: number, dt: number): Vector3
	local move = s.move
	local lt = now - s.start
	-- full speed comes back over the recovery
	local free = move.moveSpeed + (1 - move.moveSpeed) * math.clamp((lt - move.cancelAt) / math.max(move.endAt - move.cancelAt, 0.05), 0, 1)
	local goal = if input.Magnitude > 0.1 then input * (M.WalkSpeed * mult * free) else Vector3.zero
	local change = goal - walk
	local rate = (if goal.Magnitude < walk.Magnitude then M.StrikeBrake else M.Accel) * dt
	walk = if change.Magnitude <= rate then goal else walk + change.Unit * rate

	-- the step: one smooth swell of speed round the hit. With a target it never quite dies between
	-- the hits of a chain, so the two travel together
	local from, to = math.max(move.hitAt - 0.17, 0), move.hitAt + 0.14
	if move.rush then
		from, to = move.rush.from, move.rush.to
	end
	local x = (lt - from) / (to - from)
	local want = if x > 0 and x < 1 then s.step / (to - from) * (1 - math.cos(TAU * x)) else 0
	if s.target and s.step > 0 and lt < move.cancelAt then
		want = math.max(want, M.StrikeFlow)
	end
	glide += (want - glide) * (1 - math.exp(-M.StrikeGlide * dt))

	local v = walk + s.aim * glide
	local target = s.target
	if target and target.Parent and root then
		local d = (target.Position - root.Position) * Vector3.new(1, 0, 1)
		if d.Magnitude > 0.1 then
			-- ease up to the target instead of running into it
			local allowed = math.max(d.Magnitude - M.StrikeGap, 0) * 12
			local toward = v:Dot(d.Unit)
			if toward > allowed then
				v -= d.Unit * (toward - allowed)
			end
		end
	end
	return v
end

-- ------------------------------------------------------------------ landing
local function land()
	local impact = fallSpeed
	fallSpeed = 0
	if impact < 25 then
		return
	end
	local now = os.clock()
	if impact >= M.LandHeavySpeed then
		recoverUntil, recoverMult = now + M.LandHeavyRecover, 0.12
		speed *= 0.2
		CameraController.shake(1.6, 0.35)
	elseif impact >= M.LandSpeed then
		recoverUntil, recoverMult = now + M.LandRecover, 0.5
		speed *= 0.55
		CameraController.shake(0.7, 0.22)
	else
		speed *= 0.85
	end
end

-- ------------------------------------------------------------------ per frame
local OWN_STATES = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Freefall] = true,
	[Enum.HumanoidStateType.Landed] = true,
}

local function step(dt: number)
	if not hum or not root or not root.Parent or hum.Health <= 0 then
		return
	end
	dt = math.min(dt, 0.1)
	local now = os.clock()
	-- Roblox's control script (Input priority) has just written keys, thumbstick or touch into
	-- MoveDirection. Read it here, before our own Move call below replaces it.
	stick = hum.MoveDirection * Vector3.new(1, 0, 1)
	local input = stick
	local moving = input.Magnitude > 0.1

	-- ladders, water and seats keep the stock controller
	if not OWN_STATES[hum:GetState()] then
		hum.AutoRotate = true
		hum.WalkSpeed = M.WalkSpeed
		setSprinting(false)
		endDodge()
		Flight.stop()
		CameraController.rushing = false
		strike = nil
		speed, driving = 0, false
		return
	end
	hum.AutoRotate = false

	-- airborne and landing
	local touching = hum.FloorMaterial ~= Enum.Material.Air
	local flying = char ~= nil and Flight.check(char)
	local inAir = flying or not touching
	if flying then
		fallSpeed, airDashed = 0, false
	elseif inAir then
		fallSpeed = math.max(fallSpeed, -root.AssemblyLinearVelocity.Y)
	elseif not grounded then
		land()
	end
	grounded = not inAir
	if grounded and not dodge then
		airDashed = false
	end

	local locked = attr("LockMove") == true or CharacterState.isStunned(char)
	setSprinting(not locked and dodge == nil and wantsSprint(moving))
	Locomotion.strafing = CameraController.getShiftLockYaw() ~= nil and now >= aimUntil

	if wantDodgeAt > 0 then
		if now - wantDodgeAt > M.DodgeBuffer or (not locked and tryDodge()) then
			wantDodgeAt = -math.huge
		end
	end

	-- a jump may carry on the speed of a dash once its safe part is over
	local held = dodge ~= nil and (dodge.kind ~= "Dash" or CharacterController.isEvading())
	-- during an attack the jump key picks the air combo (CombatController) instead of jumping
	jumpSpent = jumpSpent and hum.Jump
	hum.JumpHeight = if locked or held or flying or strike or jumpSpent or attr("LockJump") or now < recoverUntil then 0 else baseJump
	if locked then
		-- stunned or in a scene: whatever locked us owns the body
		endDodge()
		Flight.stop()
		CameraController.rushing = false
		strike = nil
		speed, pivoting = 0, false
		hum.WalkSpeed = 0
		local _, y = root.CFrame:ToOrientation()
		heading = y
		return
	end

	local mult = attr("SpeedMult")
	mult = if type(mult) == "number" then mult else 1
	local _, facing = root.CFrame:ToOrientation()
	local faceGoal: number? = nil
	local faceRate = M.TurnSlow

	local d = dodge
	if d then
		local k = (now - d.start) / d.spec.Duration
		if d.kind == "Dash" then
			Locomotion.steering = moving
			-- stopped by a wall: end it there instead of pushing on
			if now - d.start > 0.07 and root.AssemblyLinearVelocity:Dot(d.dir) < speed * 0.2 then
				endDodge()
				speed = 0
				d = nil
			end
		end
		if not d then
			-- already over
		elseif k >= 1 then
			endDodge()
			-- come out of it already moving if the stick is held
			if d.kind == "Dash" then
				-- the speed left over runs out into the run, or into a short skid
				speed = if moving then DASH_OUT * PEAK.Dash else M.WalkSpeed
			else
				speed = if moving then M.WalkSpeed * 0.85 else M.WalkSpeed * 0.3
			end
			d = nil
		else
			speed = PROFILE[d.kind](k) * PEAK[d.kind]
			if d.kind == "Dash" and moving and now - d.start > d.spec.IFrames then
				local bent = turnTo(yawOf(d.dir), yawOf(input), DASH_STEER * dt)
				d.dir = dirOf(bent)
				if not CameraController.getShiftLockYaw() then
					d.yaw = bent
				end
			end
			heading = yawOf(d.dir)
			faceGoal, faceRate = d.yaw, (if d.kind == "Dash" then 40 else 26)
			if d.kind == "Dash" then
				push(d.dir * speed)
			end
		end
	end

	if not d then
		local lockYaw = CameraController.getShiftLockYaw()
		local target = 0
		if moving then
			-- a walk in the city, a jog with the kagune out
			local pace = if hum.Parent and hum.Parent:GetAttribute("MarrowOut") == true then M.WalkSpeed else M.StrollSpeed
			target = (if sprinting then M.SprintSpeed else pace * math.clamp(input.Magnitude, 0.3, 1)) * mult
			if now < recoverUntil then
				target *= recoverMult
			end
		end
		local want = if moving then yawOf(input) else heading
		local off = wrap(want - heading)
		-- strafe: shiftlock or an attack decides where we look, the stick only where we go
		local strafe = lockYaw ~= nil or now < aimUntil

		local s = strike
		if s and now - s.start >= s.move.endAt then
			strike, s = nil, nil
		end
		if s then
			local v = strikeVelocity(s, input, mult, now, dt)
			speed = v.Magnitude
			if speed > 0.1 then
				heading = yawOf(v)
			end
		elseif flying then
			pivoting = false -- Flight.step below
		elseif not grounded then
			pivoting = false
			if moving then
				speed = approach(speed, target, M.AirAccel * dt)
				if speed < 3 then
					heading = want
				end
				heading = turnTo(heading, want, M.AirTurn * dt)
			end
		elseif strafe then
			pivoting = false
			if moving then
				local travel = math.cos(wrap(want - facing))
				if travel < -0.3 then
					target *= M.BackpedalMult
				end
				-- dip through the reversal instead of flipping velocity
				if math.abs(off) > 1.4 and speed > 5 then
					speed = approach(speed, 0, M.PivotBrake * dt)
				else
					heading = if speed < 5 then want else turnTo(heading, want, 12 * dt)
					speed = approach(speed, target, (if target > speed then M.Accel else M.Brake) * dt)
				end
			else
				speed = approach(speed, 0, M.Brake * dt)
			end
		elseif moving then
			if not pivoting and math.abs(off) > M.PivotAngle and speed > 9 then
				pivoting = true
				Locomotion.puff(root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0), if speed > 17 then 6 else 2)
			end
			if pivoting then
				speed = approach(speed, 0, M.PivotBrake * dt)
				if speed < 3 or math.abs(off) < 1 then
					pivoting = false
				end
			else
				local fast = math.clamp((speed - M.WalkSpeed * 0.6) / (M.SprintSpeed - M.WalkSpeed * 0.6), 0, 1)
				if speed < 4 then
					heading = want -- first step goes where the stick points, the body catches up
				else
					heading = turnTo(heading, want, (M.TurnSlow + (M.TurnFast - M.TurnSlow) * fast) * dt)
				end
				if target > speed then
					local a = if speed < M.WalkSpeed * mult then M.Accel else M.SprintAccel
					-- no full thrust until the body has come round
					a *= math.clamp(0.35 + 0.65 * math.cos(wrap(heading - facing)), 0.35, 1)
					speed = approach(speed, target, a * dt)
				else
					speed = approach(speed, target, M.SprintBrake * dt)
				end
			end
		else
			pivoting = false
			speed = approach(speed, 0, (if speed > M.WalkSpeed + 1 then M.SprintBrake else M.Brake) * dt)
		end

		if now < aimUntil then
			faceGoal, faceRate = aimYaw, 30
		elseif lockYaw then
			faceGoal, faceRate = lockYaw, 30
		elseif moving and not pivoting then
			faceGoal = heading
			faceRate = if flying then 7 elseif grounded then M.TurnSlow else M.AirTurn * 2
		end
	end

	local rushing = false
	if flying then
		local s = strike
		rushing = moving and not d and not s and holdsSprint() and Flight.mode() == "Fly"
		local v, landed = Flight.step(root, {
			stick = input * mult,
			up = hum.Jump,
			down = sinkHeld,
			fast = rushing,
			strike = if s then dirOf(heading) * speed else nil,
			target = if s then s.target else nil,
			dash = if d then d.dir * speed else nil,
			touching = touching,
		}, dt)
		if not d and not s then
			speed = Vector2.new(v.X, v.Z).Magnitude
			if speed > 1 then
				heading = yawOf(v)
			end
		end
		if landed then
			grounded = true
			speed = math.min(speed, M.SprintSpeed)
			CameraController.footfall(1.4, 0)
			Locomotion.puff(root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0), 5)
		end
	end
	CameraController.rushing = rushing

	-- running into a wall should not store up speed
	local v = root.AssemblyLinearVelocity
	local actual = Vector3.new(v.X, 0, v.Z).Magnitude
	if not d and not flying and speed > M.WalkSpeed and actual < speed * 0.4 then
		speed = approach(speed, M.WalkSpeed, 90 * dt)
	end

	-- hand the result to the Humanoid, which still does floors, slopes, steps and jumping
	hum.WalkSpeed = speed
	if speed > 0.05 then
		hum:Move(dirOf(heading), false)
		driving = true
	elseif driving then
		hum:Move(Vector3.zero, false)
		driving = false
	end

	if faceGoal then
		-- ease into the goal so turns start and stop softly
		local diff = wrap(faceGoal - facing)
		local rate = math.min(faceRate, math.abs(diff) * faceRate * 1.15 + 0.4)
		local turn = math.clamp(diff, -rate * dt, rate * dt)
		if math.abs(turn) > 1e-4 then
			root.CFrame *= CFrame.Angles(0, turn, 0)
		end
	end
end

-- ------------------------------------------------------------------ flight keys
local function onFly(_: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin and char and root and not Flight.toggle(char, root) then
		tired()
	end
	return Enum.ContextActionResult.Sink
end
local function onSink(_: string, state: Enum.UserInputState): Enum.ContextActionResult
	sinkHeld = state == Enum.UserInputState.Begin
	return if Flight.mode() then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
end

--- Only the Lantern Moth has the fly key and touch button.
local flyBound = false
local function refreshFly()
	local can = char ~= nil and Kits.of(char) == Kits.Lantern
	if can == flyBound then
		return
	end
	flyBound = can
	if can then
		ContextActionService:BindAction("Hollow_Fly", onFly, true, table.unpack(Config.Keys.Fly))
		ContextActionService:SetTitle("Hollow_Fly", "Fly")
		ContextActionService:BindAction("Hollow_FlyDown", onSink, false, table.unpack(Config.Keys.FlyDown))
	else
		ContextActionService:UnbindAction("Hollow_Fly")
		ContextActionService:UnbindAction("Hollow_FlyDown")
		sinkHeld = false
	end
end

-- ------------------------------------------------------------------ setup
local function bindCharacter(c: Model)
	char = c
	hum = c:WaitForChild("Humanoid") :: Humanoid
	root = c:WaitForChild("HumanoidRootPart") :: BasePart
	assert(hum and root)
	endDodge()
	strike = nil
	airDashed = false
	sprinting, pivoting, driving = false, false, false
	speed, fallSpeed, recoverUntil, aimUntil, nextDodge = 0, 0, 0, 0, 0
	grounded = true
	wantDodgeAt = -math.huge
	local _, y = root.CFrame:ToOrientation()
	heading = y
	baseJump = hum.JumpHeight
	Flight.stop(true)
	refreshFly()
	c:GetAttributeChangedSignal("KaguneForm"):Connect(refreshFly)
end

function CharacterController.init()
	sprintRemote = Net.event("Movement", "Sprint")
	dodgeRemote = Net.event("Movement", "Dodge")
end

function CharacterController.start()
	Net.event("Movement", "SprintDenied").OnClientEvent:Connect(function()
		sprinting = false
		sprintToggle = false
		needRepress = sprintHeld or tapAt ~= nil
	end)
	-- DodgeDenied (cooldown or stamina mismatch) needs no rollback: the roll plays out without i-frames
	tired = function()
		(require(script.Parent:WaitForChild("HUDController")) :: any).flash("Stamina")
	end

	local function press(name: string, keys: { any }, touch: string?, fn: (boolean, InputObject) -> ())
		ContextActionService:BindAction(name, function(_, state, input)
			if state == Enum.UserInputState.Begin then
				fn(true, input)
			elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
				fn(false, input)
			end
			return Enum.ContextActionResult.Sink
		end, touch ~= nil, table.unpack(keys))
		if touch then
			ContextActionService:SetTitle(name, touch)
		end
	end
	press("Hollow_Sprint", Config.Keys.Sprint, "Run", function(down, input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if down then
				sprintToggle = not sprintToggle
			end
			return
		end
		sprintHeld = down
		needRepress = needRepress and not down
	end)
	ContextActionService:SetPosition("Hollow_Sprint", UDim2.new(1, -100, 1, -220))
	press("Hollow_RollSprint", Config.Keys.RollSprint, nil, function(down)
		local now = os.clock()
		if down then
			tapAt = now
			needRepress = false
		else
			if tapAt and now - tapAt < M.TapTime then
				wantDodgeAt, wantDash = now, false
			end
			tapAt = nil
		end
	end)
	press("Hollow_Dash", Config.Keys.Dash, "Dash", function(down)
		if down then
			if CharacterState.isStunned(player.Character) and CharacterController.stunnedDash and CharacterController.stunnedDash() then
				return -- it broke out of a combo instead
			end
			wantDodgeAt, wantDash = os.clock(), true
		end
	end)
	ContextActionService:SetPosition("Hollow_Dash", UDim2.new(1, -170, 1, -100))

	UserInputService.WindowFocusReleased:Connect(function()
		sprintHeld, sinkHeld = false, false
		tapAt = nil
	end)

	Locomotion.onStep = CameraController.footfall
	Locomotion.start()
	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
	RunService:BindToRenderStep("HollowCharacter", Enum.RenderPriority.Input.Value + 1, step)
end

return CharacterController
