--!strict
-- Movement and camera tuning. Readable by clients: the server re-checks anything that matters.
-- Scale: 1 stud ~ 0.35 m, a character is ~5 studs.
local Config = {}

Config.Movement = {
	StrollSpeed = 7.5, -- ~2.6 m/s: walking, whenever the kagune is away
	WalkSpeed = 13, -- ~4.5 m/s: the jog with the kagune out
	SprintSpeed = 21, -- ~7.4 m/s: as fast as the legs can cover without a blur
	BackpedalMult = 0.78, -- moving away from where the character faces

	-- Weight. Speeds are studs/s, accelerations studs/s^2, turn rates rad/s.
	Accel = 42, -- standing to jog in ~0.3 s
	SprintAccel = 24, -- jog to sprint in ~0.45 s
	Brake = 38, -- letting go of the stick
	SprintBrake = 36, -- a sprint takes a few steps to stop
	PivotBrake = 82, -- turning back on yourself: plant, then go
	PivotAngle = 2.2, -- radians between heading and stick that count as turning back
	TurnSlow = 13, -- turn rate standing or jogging slowly
	TurnFast = 5, -- turn rate at full sprint, so sprints curve
	AirAccel = 14, -- jumps are committed: little control in the air
	AirTurn = 1.6,

	-- Landing
	LandSpeed = 60, -- falling faster than this is a hard landing (a flat jump lands at ~53)
	LandHeavySpeed = 85,
	LandRecover = 0.22, -- seconds of slow movement after a hard landing
	LandHeavyRecover = 0.55,

	StaminaMax = 100,
	SprintDrain = 14, -- per second while sprinting and moving
	StaminaRegen = 28, -- per second
	RegenDelay = 0.9, -- seconds after the last use
	ExhaustedRegenDelay = 1.6, -- longer pause when you ran yourself dry
	SprintMinToStart = 35, -- need this much to sprint again after running dry

	-- Attacking: you keep moving, slower (each move's moveSpeed), and glide into the hit (its step)
	StrikeBrake = 50, -- how fast a run bleeds off into an attack
	StrikeGlide = 30, -- how fast the glide builds and fades; higher = snappier
	StrikeGap = 4.2, -- studs: never closer to the target than this
	StrikeFlow = 4, -- studs/s toward the target between the hits of a chain
	StrikeReach = 2, -- a step may grow this much to reach a target

	TapTime = 0.2, -- roll/sprint key (Shift): shorter than this rolls, longer sprints
	DodgeBuffer = 0.35, -- a dodge pressed this long before you may act still comes out
}

export type Dodge = { Cost: number, Duration: number, Distance: number, IFrames: number, Cooldown: number }

-- IFrames is also when an attack may cancel the rest of the dodge. Cooldown is start to start.
-- The dash is the quick one: further and faster than a roll, any direction, once per jump in the
-- air, but it protects you for a third of the time. All dodges share one cooldown.
Config.Dodges = {
	Dash = { Cost = 18, Duration = 0.36, Distance = 18, IFrames = 0.2, Cooldown = 0.85 },
	Roll = { Cost = 22, Duration = 0.72, Distance = 12.5, IFrames = 0.43, Cooldown = 0.74 },
	Backstep = { Cost = 14, Duration = 0.48, Distance = 6.5, IFrames = 0.24, Cooldown = 0.56 },
} :: { [string]: Dodge }

-- The Lantern Moth's flight (T). Studs and seconds; the walk is 13, the sprint 21.
Config.Flight = {
	Speed = 28,
	FastSpeed = 44, -- holding sprint
	GlideSpeed = 24,
	Accel = 42,
	Brake = 34,
	Climb = 20,
	Dive = 30,
	Sink = 13, -- gliding
	Lift = 85, -- how fast rising and sinking change
	Leap = 34, -- the take-off
	LeapTime = 0.45,
	LookUp = 8, -- pushing forward follows the camera when it looks further up or down than this (degrees)
	LookDown = -30,
	Ceiling = 420, -- the tallest roof is at 361

	MinStamina = 20, -- needed to take off
	Drain = 4, -- a second: 25 s in the air on a full bar
	FastDrain = 8,
}

Config.Camera = {
	ShoulderOffset = Vector3.new(0, 1.1, 0), -- centred behind the character, a little high
	ShiftLockOffset = Vector3.new(1.75, 1.1, 0), -- shiftlock: over the right shoulder, to see past yourself
	OffsetLerp = 6, -- higher = snappier
	Fov = 66,
	SprintFov = 71,
	FlightFov = 78, -- flying fast
	FovLerp = 3.5,
	MinZoom = 6,
	MaxZoom = 22,
	DefaultZoom = 13,

	-- the camera trails the body instead of being bolted to it
	FollowRate = 8, -- higher = tighter
	FollowRateY = 6,
	FollowMax = 2.4, -- studs it may fall behind
	DashSlack = 2.6, -- this much more during a dash, so you see yourself shoot ahead

	DriftDelay = 1.6, -- seconds without looking around before the camera swings behind you
	DriftRate = 0.55, -- rad/s at most
}

-- The sparring partner (Services.SparringService): a ghoul that fights back, for practising
-- parries, dashes and combos alone.
Config.Sparring = {
	Enabled = true,
	At = Vector3.new(16, 0, 36), -- on the street south of the spawn
	Health = 160,
	Notice = 20, -- studs. It only fights players whose kagune is out
	Leash = 60, -- studs from its place before it gives up
	Rest = { 0.9, 1.7 }, -- seconds between its strings of attacks
	Beat = 0.5, -- seconds between the lashes of a string: steady, so it can be learned
	BlockChance = 0.35, -- when it is attacked
	ParryChance = 0.12,
	AirChance = 0.35, -- of its strings that end in an air combo
}

Config.Keys = {
	Sprint = { Enum.KeyCode.ButtonL3 }, -- hold
	RollSprint = { Enum.KeyCode.LeftShift }, -- tap to roll, hold to sprint
	Dash = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB },
	ShiftLock = { Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonR3 }, -- press to turn on or off
	Fly = { Enum.KeyCode.T, Enum.KeyCode.DPadLeft }, -- Lantern Moth only
	FlyDown = { Enum.KeyCode.C }, -- hold. Up is the jump button
	FreeCursor = { Enum.KeyCode.LeftAlt }, -- let the cursor out during shiftlock
}

return Config
