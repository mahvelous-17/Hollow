--!strict
-- TrainService: the railway's server side.
--  * Scheduled trains follow the shared timetable (Prologue/Rail); nothing is replicated for them.
--  * TrainService.dispatch(track, opts) sends a scripted train to every client (for story beats,
--    e.g. the hunt thread's "train passes between you and the Butcher").
--  * Anyone standing inside a moving train's envelope gets hit: heavy damage and thrown off the track.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Hollow.Net)
local Rail = require(ReplicatedStorage.Hollow.Prologue.Rail)

local TrainService = {}

local HIT_DAMAGE = 60
local dispatched: { Rail.Run } = {}
local nextId = 0
local hitLog: { [string]: boolean } = {} -- userId .. run id
local dispatchEvent: RemoteEvent

export type DispatchOptions = {
	speed: number?,
	delay: number?, -- start the run from its spawn point after this many seconds
	passX: number?, -- or: time the run so its front reaches world x ...
	passIn: number?, -- ... this many seconds from now
}

function TrainService.init()
	dispatchEvent = Net.event("Rail", "Dispatch")
end

-- Sends a scripted train down track "S" (west->east, apartment side) or "N" (east->west).
-- Returns the run; Rail.timeAtX(run, x) tells you when its front passes any x.
function TrainService.dispatch(track: string, opts: DispatchOptions?): Rail.Run
	assert(Rail.TRACKS[track], "TrainService.dispatch: track must be \"S\" or \"N\"")
	local o: DispatchOptions = opts or {}
	local speed = o.speed or Rail.SPEED
	local now = workspace:GetServerTimeNow()
	nextId += 1
	local t0 = now + (o.delay or 0)
	if o.passX and o.passIn then
		t0 = Rail.t0For(track, o.passX, now + o.passIn, speed)
	end
	local run: Rail.Run = { id = "d" .. nextId, track = track, t0 = t0, speed = speed }
	table.insert(dispatched, run)
	dispatchEvent:FireAllClients(run)
	return run
end

-- every run (scheduled + scripted) moving at time t
function TrainService.activeRuns(t: number?): { Rail.Run }
	local now = t or workspace:GetServerTimeNow()
	local list = Rail.scheduled(now)
	for _, run in ipairs(dispatched) do
		if Rail.isActive(run, now) then
			table.insert(list, run)
		end
	end
	return list
end

local function prune(now: number)
	for i = #dispatched, 1, -1 do
		local run = dispatched[i]
		if now > run.t0 + Rail.duration(run.speed) + 5 then
			table.remove(dispatched, i)
		end
	end
end

local function strike(player: Player, run: Rail.Run, root: BasePart, humanoid: Humanoid)
	local key = tostring(player.UserId) .. run.id
	if hitLog[key] then
		return
	end
	hitLog[key] = true
	local tr = Rail.TRACKS[run.track]
	local side = (root.Position.Z >= tr.z) and 1 or -1
	humanoid:TakeDamage(HIT_DAMAGE)
	root.AssemblyLinearVelocity = Vector3.new(tr.dir * 70, 45, side * 55)
	task.delay(Rail.duration(run.speed), function()
		hitLog[key] = nil
	end)
end

function TrainService.start()
	Players.PlayerAdded:Connect(function(player)
		-- late joiners still see scripted trains that are under way
		local now = workspace:GetServerTimeNow()
		for _, run in ipairs(dispatched) do
			if Rail.isActive(run, now) then
				dispatchEvent:FireClient(player, run)
			end
		end
	end)
	while true do
		task.wait(0.1)
		local now = workspace:GetServerTimeNow()
		prune(now)
		local runs = TrainService.activeRuns(now)
		if #runs > 0 then
			for _, player in ipairs(Players:GetPlayers()) do
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if root and hum and hum.Health > 0 and root.Position.Y > Rail.DECK_Y - 2 then
					for _, run in ipairs(runs) do
						if Rail.hits(run, now, root.Position) then
							strike(player, run, root, hum)
						end
					end
				end
			end
		end
	end
end

return TrainService
