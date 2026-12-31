--!strict
--[[
	The fire a Lantern Moth throws off its wings during its M1 chain (client only):
	  gust  a cone of burning scales, forward from the chest (Scalestorm)
	  launch  the ring of fire of a take-off
	  clap  the burst where the wings slam shut (Last Light)
	Every burst gets its own short-lived emitters: particles sent from one that is moved
	afterwards in the same frame would all appear at its last place.
]]

local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local Fx = require(script.Parent:WaitForChild("Fx"))

local LanternGusts = {}

local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local PALE, HOT, RED = Color3.fromRGB(255, 120, 132), Color3.fromRGB(255, 34, 58), Color3.fromRGB(196, 8, 30)
local PLUM, COBALT = Color3.fromRGB(96, 8, 88), Color3.fromRGB(60, 74, 255)

local FIRE = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 66, 74)),
	ColorSequenceKeypoint.new(0.35, RED),
	ColorSequenceKeypoint.new(1, PLUM),
})
local SCALES = ColorSequence.new({
	ColorSequenceKeypoint.new(0, PALE),
	ColorSequenceKeypoint.new(0.4, HOT),
	ColorSequenceKeypoint.new(1, COBALT),
})
local FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.7),
	NumberSequenceKeypoint.new(0.15, 0.15),
	NumberSequenceKeypoint.new(0.6, 0.45),
	NumberSequenceKeypoint.new(1, 1),
})

type Burst = { count: number, speed: NumberRange, spread: Vector2, life: NumberRange, from: number, to: number, drag: number }

local function emitter(at: Attachment, texture: string, colour: ColorSequence, b: Burst): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Color = colour
	e.EmissionDirection = Enum.NormalId.Front
	e.Speed, e.SpreadAngle, e.Lifetime, e.Drag = b.speed, b.spread, b.life, b.drag
	e.Size = NumberSequence.new(b.from, b.to)
	e.Rate = 0
	e.LightInfluence = 0
	e.Parent = at
	return e
end

local function flames(at: Attachment, sheet: string, b: Burst)
	local e = emitter(at, sheet, FIRE, b)
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.Transparency = FADE
	e.LightEmission, e.Brightness = 0.35, 0.9
	e.Rotation = NumberRange.new(-20, 20)
	e.RotSpeed = NumberRange.new(-60, 60)
	e.Acceleration = Vector3.new(0, 6, 0)
	e:Emit(b.count)
end

local function scales(at: Attachment, b: Burst)
	local e = emitter(at, SPARK, SCALES, b)
	e.LightEmission = 1
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-300, 300)
	e.Acceleration = Vector3.new(0, -5, 0) -- they flutter down
	e:Emit(b.count)
end

local function dust(at: Attachment, b: Burst)
	local e = emitter(at, SMOKE, ColorSequence.new(RED, PLUM), b)
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.78), NumberSequenceKeypoint.new(1, 1) })
	e.LightEmission = 0.3
	e.Rotation = NumberRange.new(0, 360)
	e:Emit(b.count)
end

local function spotAt(cf: CFrame): Attachment
	local at = Instance.new("Attachment")
	at.Name = "LanternGust"
	at.Parent = Workspace.Terrain
	at.WorldCFrame = cf
	Debris:AddItem(at, 2)
	return at
end

--- `cf`: the attacker's root, looking where the attack goes.
function LanternGusts.gust(cf: CFrame, sheet: string)
	for _, x in { -2.4, 2.4 } do -- one stream off each wing, meeting ahead
		local from = cf * CFrame.new(x, 1.2, -2.5)
		local at = spotAt(CFrame.lookAt(from.Position, (cf * CFrame.new(0, 0.4, -15)).Position))
		flames(at, sheet, { count = 10, speed = NumberRange.new(26, 44), spread = Vector2.new(11, 9), life = NumberRange.new(0.3, 0.48), from = 1.4, to = 3.4, drag = 1.6 })
		scales(at, { count = 26, speed = NumberRange.new(30, 62), spread = Vector2.new(14, 12), life = NumberRange.new(0.35, 0.8), from = 0.34, to = 0.05, drag = 2.4 })
		dust(at, { count = 4, speed = NumberRange.new(20, 34), spread = Vector2.new(12, 10), life = NumberRange.new(0.3, 0.55), from = 1.5, to = 5, drag = 2 })
	end
	Fx.sound("flare", cf.Position, 0.55)
end

function LanternGusts.clap(cf: CFrame, sheet: string)
	-- fire squeezed out upward and forward along the line where the wings meet
	for _, z in { -3.5, -6, -8.5 } do
		local at = spotAt((cf * CFrame.new(0, -1.8, z)) * CFrame.Angles(math.rad(76), 0, 0))
		flames(at, sheet, { count = 11, speed = NumberRange.new(8, 32), spread = Vector2.new(30, 24), life = NumberRange.new(0.35, 0.75), from = 2.6, to = 6, drag = 2.2 })
		scales(at, { count = 26, speed = NumberRange.new(16, 52), spread = Vector2.new(70, 70), life = NumberRange.new(0.5, 1.3), from = 0.4, to = 0.05, drag = 2.8 })
	end
	local core = spotAt(cf * CFrame.new(0, 0.5, -6))
	dust(core, { count = 10, speed = NumberRange.new(10, 24), spread = Vector2.new(180, 40), life = NumberRange.new(0.4, 0.7), from = 2, to = 7, drag = 3 })
	local flash = Instance.new("PointLight")
	flash.Color, flash.Range, flash.Brightness = HOT, 20, 3
	flash.Parent = core
	task.spawn(function()
		for i = 9, 0, -1 do
			task.wait(0.03)
			flash.Brightness = i / 3
		end
	end)
	Fx.sound("ignite", core.WorldPosition, 1.1)
end

--- Take-off: the first downstroke hits the ground and rolls out in a ring.
function LanternGusts.launch(position: Vector3, sheet: string)
	local at = spotAt(CFrame.lookAlong(position + Vector3.new(0, 1, 0), -Vector3.yAxis, Vector3.xAxis))
	flames(at, sheet, { count = 14, speed = NumberRange.new(14, 26), spread = Vector2.new(62, 62), life = NumberRange.new(0.3, 0.55), from = 1.4, to = 3.8, drag = 2.4 })
	scales(at, { count = 40, speed = NumberRange.new(18, 44), spread = Vector2.new(80, 80), life = NumberRange.new(0.5, 1.2), from = 0.34, to = 0.05, drag = 2.6 })
	dust(at, { count = 8, speed = NumberRange.new(16, 30), spread = Vector2.new(75, 75), life = NumberRange.new(0.35, 0.7), from = 1.6, to = 6, drag = 2.6 })
	Fx.sound("flare", position, 0.8)
end

return LanternGusts
