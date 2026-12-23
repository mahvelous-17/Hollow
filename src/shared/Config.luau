--!strict
-- Movement and camera tuning. Readable by clients: the server re-checks anything that matters.
-- Scale: 1 stud ~ 0.35 m, a character is ~5 studs.
local Config = {}

-- Human proportions for every player (Services.BodyProportions).
Config.Body = {
	Enabled = true,
	Scales = {
		BodyHeightScale = 0.95, BodyWidthScale = 0.85, BodyDepthScale = 0.85, HeadScale = 0.95,
		BodyTypeScale = 1, BodyProportionScale = 1,
	},
}

Config.Movement = {
	WalkSpeed = 12, -- the jog: ~4.2 m/s
	SprintSpeed = 20, -- ~7 m/s, about as fast as a person can really run
	BackpedalMult = 0.78, -- moving away from a locked target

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

	TapTime = 0.2, -- roll/sprint key: shorter than this rolls, longer sprints
	DodgeBuffer = 0.35, -- a dodge pressed this long before you may act still comes out
}

export type Dodge = { Cost: number, Duration: number, Distance: number, IFrames: number, Cooldown: number }

-- IFrames is also when an attack may cancel the rest of the dodge. Cooldown is start to start.
Config.Dodges = {
	Roll = { Cost = 22, Duration = 0.72, Distance = 12.5, IFrames = 0.43, Cooldown = 0.74 },
	Backstep = { Cost = 14, Duration = 0.48, Distance = 6.5, IFrames = 0.24, Cooldown = 0.56 },
} :: { [string]: Dodge }

Config.Camera = {
	ShoulderOffset = Vector3.new(0, 1.1, 0), -- centred behind the character, a little high
	CombatShoulderOffset = Vector3.new(0, 1.9, 0), -- locked on: higher, to see past yourself
	OffsetLerp = 6, -- higher = snappier
	Fov = 66,
	SprintFov = 71,
	FovLerp = 3.5,
	MinZoom = 6,
	MaxZoom = 22,
	DefaultZoom = 13,

	-- the camera trails the body instead of being bolted to it
	FollowRate = 8, -- higher = tighter
	FollowRateY = 6,
	FollowMax = 2.4, -- studs it may fall behind

	MouseLook = true, -- mouse turns the camera without holding a button (Left Alt frees the cursor)
	DriftDelay = 1.6, -- seconds without looking around before the camera swings behind you
	DriftRate = 0.55, -- rad/s at most

	LockRange = 55, -- studs to find a target
	LockBreak = 75, -- studs at which the lock lets go
	LockHidden = 2.5, -- seconds behind a wall before it lets go
	LockRate = 7,
	LockFlick = 130, -- pixels of quick mouse movement that switch target
}

Config.Keys = {
	Sprint = { Enum.KeyCode.ButtonL3 }, -- hold
	RollSprint = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonB }, -- tap to roll, hold to sprint
	Dodge = { Enum.KeyCode.Q }, -- roll at once
	CombatLock = { Enum.KeyCode.LeftControl, Enum.UserInputType.MouseButton3, Enum.KeyCode.ButtonR3 },
	FreeCursor = { Enum.KeyCode.LeftAlt },
}

return Config
