--!strict
--[[
	What flight looks like for one character, worked out from its replicated movement: how far it
	leans, and where its wings are in their beat. Locomotion poses the body from this and
	CombatController.LanternWings the wings, so the two always move together. Visual only.

	The beat runs 0..1: the first DOWN of it is the downstroke, quicker than the way back up.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlightRules = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("FlightRules"))

local DOWN = 0.42
local TAU = math.pi * 2

export type Motion = {
	mode: FlightRules.Mode?,
	w: number, -- 0..1, how much of the flying pose shows
	glide: number,
	rush: number, -- 0..1, flying fast
	pitch: number, -- degrees, forward
	bank: number, -- degrees, to the left
	phase: number,
	angle: number, -- of the stroke: 0 wings up, pi wings down
	power: number, -- size of the stroke
	beats: number, -- downstrokes so far
	launches: number,
	yaw: number,
	yawRate: number,
	last: number,
}

local FlightMotion = {}
FlightMotion.mine = nil :: FlightRules.Mode? -- the local player's own flight, before the server confirms it

local motions: { [Model]: Motion } = setmetatable({}, { __mode = "k" }) :: any

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--- The motion of a character now, or nil when it is not flying. Any number of callers a frame.
function FlightMotion.of(model: Model, root: BasePart): Motion?
	local mode = if model == Players.LocalPlayer.Character then FlightMotion.mine else FlightRules.modeOf(model)
	local m = motions[model]
	local now = os.clock()
	if not m then
		if not mode then
			return nil
		end
		m = {
			mode = nil, w = 0, glide = 0, rush = 0, pitch = 0, bank = 0, phase = 0, angle = 0, power = 1.5,
			beats = 0, launches = 0, yaw = select(2, root.CFrame:ToOrientation()), yawRate = 0, last = now,
		}
		motions[model] = m
	end
	local f = m :: Motion
	local dt = math.min(now - f.last, 0.1)
	f.last = now
	if mode and not f.mode then
		f.launches += 1
		f.phase, f.power = 0, 1.5
		f.beats += 1
	end
	f.mode = mode
	local function ease(from: number, to: number, rate: number): number
		return from + (to - from) * (1 - math.exp(-rate * dt))
	end
	f.w = ease(f.w, if mode then 1 else 0, if mode then 9 else 7)
	if not mode and f.w < 0.01 then
		motions[model] = nil
		return nil
	end

	local v = root.AssemblyLinearVelocity
	local own = root.CFrame:VectorToObjectSpace(v)
	local flat = Vector2.new(v.X, v.Z).Magnitude
	f.glide = ease(f.glide, if mode == "Glide" then 1 else 0, 5)
	f.rush = ease(f.rush, smooth((flat - 30) / 10), 5)
	local _, yaw = root.CFrame:ToOrientation()
	local turned = (yaw - f.yaw + math.pi) % TAU - math.pi
	f.yaw = yaw
	if dt > 1e-4 then
		f.yawRate = ease(f.yawRate, math.clamp(turned / dt, -8, 8), 8)
	end

	-- upright to hover, nearly flat at full speed, the nose up in a climb and down in a dive
	local lean = math.clamp(-own.Z / 44, -0.3, 1)
	local pitch = 12 + 56 * lean - math.clamp(v.Y, -30, 24) * 0.9 * math.clamp(flat / 20, 0, 1)
	if model:GetAttribute("Attacking") == true then
		pitch *= 0.3
	end
	f.pitch = ease(f.pitch, math.clamp(pitch, -16, 84), 6)
	f.bank = ease(f.bank, math.clamp(f.yawRate * flat * 0.5 - own.X * 0.9, -42, 42), 6)

	local climb = math.clamp(v.Y / 20, -1, 1)
	local hold = math.max(f.glide, math.clamp(-climb * 1.6 - 0.3, 0, 1)) -- gliding or diving: the wings just hold
	f.power = ease(f.power, (1 + 0.3 * math.max(climb, 0) - 0.15 * f.rush) * (1 - 0.88 * hold), 4)
	local rate = (1.5 + 0.7 * f.rush + 1.1 * math.max(climb, 0)) * (1 - 0.65 * hold)
	local before = f.phase
	f.phase = (before + rate * dt) % 1
	if f.phase < before and mode and hold < 0.5 then
		f.beats += 1
	end
	f.angle = if f.phase < DOWN then math.pi * f.phase / DOWN else math.pi * (1 + (f.phase - DOWN) / (1 - DOWN))
	return f
end

return FlightMotion
