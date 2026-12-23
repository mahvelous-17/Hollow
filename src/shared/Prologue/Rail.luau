--!strict
-- Shared railway numbers and the deterministic timetable.
-- Server (hazard checks, scripted beats) and every client (visuals, sound, shake) compute the same train
-- positions from workspace:GetServerTimeNow(), so scheduled trains cost no network traffic at all.
-- Geometry must match src/HollowRailway.lua (the Studio builder).
local Rail = {}

export type Run = { id: string, track: string, t0: number, speed: number }
export type Track = { z: number, dir: number }

Rail.RAIL_Y = 23.85
Rail.DECK_Y = 23
Rail.TRACKS = {
	S = { z = -1248, dir = 1 }, -- nearer the apartment; runs west -> east
	N = { z = -1238, dir = -1 }, -- runs east -> west
} :: { [string]: Track }
Rail.HALF_WIDTH = 4.6 -- train envelope either side of a track centre
Rail.HEIGHT = 12.5 -- envelope height above the rail
Rail.CARS = 4
Rail.PITCH = 45.2 -- car length + gap
Rail.LENGTH = Rail.CARS * Rail.PITCH
Rail.X_SPAWN = 760 -- trains appear / vanish at +-X_SPAWN, deep in the fog
Rail.SPEED = 62 -- studs per second (~78 km/h)
Rail.PERIOD = 80 -- one scheduled train every PERIOD seconds, alternating tracks
Rail.OFFSET = 17

function Rail.duration(speed: number): number
	return (2 * Rail.X_SPAWN + Rail.LENGTH) / speed
end

-- x of the train's front at time t
function Rail.headX(run: Run, t: number): number
	local tr = Rail.TRACKS[run.track]
	return -tr.dir * Rail.X_SPAWN + tr.dir * run.speed * (t - run.t0)
end

function Rail.isActive(run: Run, t: number): boolean
	return t >= run.t0 and t <= run.t0 + Rail.duration(run.speed)
end

-- time at which the train's front reaches world x
function Rail.timeAtX(run: Run, x: number): number
	local tr = Rail.TRACKS[run.track]
	return run.t0 + (x + tr.dir * Rail.X_SPAWN) * tr.dir / run.speed
end

-- t0 for a run on `track` whose front reaches x at time tx
function Rail.t0For(track: string, x: number, tx: number, speed: number): number
	local tr = Rail.TRACKS[track]
	return tx - (x + tr.dir * Rail.X_SPAWN) * tr.dir / speed
end

-- CFrame of car i (1 = front) for a run at time t. Car local -Z faces the direction of travel.
function Rail.carCFrame(run: Run, t: number, i: number): CFrame
	local tr = Rail.TRACKS[run.track]
	local x = Rail.headX(run, t) - tr.dir * (Rail.PITCH * (i - 1) + 22.6)
	local p = Vector3.new(x, Rail.RAIL_Y, tr.z)
	return CFrame.lookAt(p, p + Vector3.new(tr.dir, 0, 0))
end

-- scheduled runs active at time t (appended to out)
function Rail.scheduled(t: number, out: { Run }?): { Run }
	local list = out or {}
	local dur = Rail.duration(Rail.SPEED)
	local k0 = math.floor((t - dur - Rail.OFFSET) / Rail.PERIOD)
	local k1 = math.floor((t - Rail.OFFSET) / Rail.PERIOD)
	for k = k0, k1 do
		local run: Run = {
			id = "s" .. k,
			track = (k % 2 == 0) and "S" or "N",
			t0 = k * Rail.PERIOD + Rail.OFFSET,
			speed = Rail.SPEED,
		}
		if Rail.isActive(run, t) then
			table.insert(list, run)
		end
	end
	return list
end

-- true if world point p is inside the moving train's envelope
function Rail.hits(run: Run, t: number, p: Vector3): boolean
	local tr = Rail.TRACKS[run.track]
	if math.abs(p.Z - tr.z) > Rail.HALF_WIDTH then
		return false
	end
	if p.Y < Rail.RAIL_Y - 1 or p.Y > Rail.RAIL_Y + Rail.HEIGHT then
		return false
	end
	local head = Rail.headX(run, t)
	local tail = head - tr.dir * Rail.LENGTH
	return p.X >= math.min(head, tail) and p.X <= math.max(head, tail)
end

-- shortest distance from point p to the train body (approximate: a segment along the track)
function Rail.distance(run: Run, t: number, p: Vector3): number
	local tr = Rail.TRACKS[run.track]
	local head = Rail.headX(run, t)
	local tail = head - tr.dir * Rail.LENGTH
	local x = math.clamp(p.X, math.min(head, tail), math.max(head, tail))
	return (Vector3.new(x, Rail.RAIL_Y + 5, tr.z) - p).Magnitude
end

return Rail
