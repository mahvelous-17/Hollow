--!strict
-- Movement and camera tuning. Readable by clients: the server re-checks anything that matters.
-- Scale: 1 stud ~ 0.35 m, a character is ~5 studs.
local Config = {}

Config.Movement = {
	WalkSpeed = 13, -- ~4.5 m/s
	SprintSpeed = 25, -- ~8.8 m/s
	SpeedRampUp = 0.35, -- seconds to reach sprint speed
	SpeedRampDown = 0.25,
	JumpPower = 50,

	StaminaMax = 100,
	SprintDrain = 14, -- per second while sprinting and moving
	StaminaRegen = 28, -- per second
	RegenDelay = 0.9, -- seconds after the last use
	ExhaustedRegenDelay = 1.6, -- longer pause when you ran yourself dry
	SprintMinToStart = 35, -- need this much to sprint again after running dry

	DodgeCost = 22,
	DodgeCooldown = 0.5,
	DodgeDistance = 15,
	DodgeDuration = 0.26,
	DodgeIFrames = 0.28,
	AirDodges = 1, -- dodges allowed before landing
}

Config.Camera = {
	ShoulderOffset = Vector3.new(2.3, 0.9, 0), -- over the right shoulder
	CombatShoulderOffset = Vector3.new(2.7, 1.0, 0),
	OffsetLerp = 10, -- higher = snappier
	Fov = 70,
	SprintFov = 80,
	FovLerp = 6,
	MinZoom = 6,
	MaxZoom = 22,
	DefaultZoom = 12,
	SprintBob = 0.08, -- studs
	SprintBobRate = 9, -- Hz-ish
	SprintRoll = 1.2, -- degrees of lean into turns
}

Config.Keys = {
	Sprint = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 },
	Dodge = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB },
	CombatLock = { Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonR3 },
}

-- Animation ids. 0 = use the built-in procedural motion. Fill these in when the real anims are uploaded.
Config.Animations = {
	DodgeForward = 0,
	DodgeBack = 0,
	DodgeLeft = 0,
	DodgeRight = 0,
	Sprint = 0,
}

return Config
