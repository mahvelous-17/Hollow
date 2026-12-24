--!strict
--[[
	Where every player's character was over the last moments. An attacker sees other players a
	little late, so a swing that touches someone on their screen may find that player already gone
	on the server. Rewind.query looks at where the target was on the attacker's screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PvP = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat"):WaitForChild("PvP"))

local KEEP = PvP.REWIND_MAX + 0.1
local BODY = 1.2 -- studs from the centre of a body to its side

type Sample = { t: number, pos: Vector3 }
local trails: { [Model]: { Sample } } = {}

local Rewind = {}

local function rootOf(model: Model): BasePart?
	return model:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function record()
	local now = os.clock()
	local live: { [Model]: { Sample } } = {}
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local root = char and rootOf(char)
		if char and root then
			local trail = trails[char] or {}
			table.insert(trail, { t = now, pos = root.Position })
			while trail[2] and trail[2].t < now - KEEP do
				table.remove(trail, 1)
			end
			live[char] = trail
		end
	end
	trails = live
end

local function positionAt(char: Model, t: number): Vector3?
	local trail = trails[char]
	if not trail then
		return nil
	end
	for i = #trail - 1, 1, -1 do
		local a, b = trail[i], trail[i + 1]
		if a.t <= t then
			return a.pos:Lerp(b.pos, math.clamp((t - a.t) / math.max(b.t - a.t, 1e-3), 0, 1))
		end
	end
	return nil
end

--- Seconds a message takes between this player and the server (GetNetworkPing is there and back).
function Rewind.oneWay(player: Player): number
	return player:GetNetworkPing() / 2
end

--- Players inside the box as `attacker` saw them, except those already in `found`.
function Rewind.query(attacker: Player, char: Model, cf: CFrame, size: Vector3, eye: Vector3, found: { Model }): { Model }
	local ago = math.clamp(Rewind.oneWay(attacker) + PvP.SCREEN_DELAY, 0, PvP.REWIND_MAX)
	local half = size / 2 + Vector3.one * BODY
	local out: { Model } = {}
	local bodies: { Instance } = {} -- only the world blocks a swing, not whoever stands between
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(bodies, p.Character)
		end
	end
	for _, other in Players:GetPlayers() do
		local body = other.Character
		local hum = body and body:FindFirstChildOfClass("Humanoid")
		if not body or body == char or not hum or hum.Health <= 0 or table.find(found, body) then
			continue
		end
		local pos = positionAt(body, os.clock() - ago)
		local at = if pos then cf:PointToObjectSpace(pos) else nil
		if not pos or not at or math.abs(at.X) > half.X or math.abs(at.Y) > half.Y or math.abs(at.Z) > half.Z then
			continue
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = bodies
		params.RespectCanCollide = true
		if not Workspace:Raycast(eye, pos - eye, params) then
			table.insert(out, body)
		end
	end
	return out
end

function Rewind.start()
	RunService.Heartbeat:Connect(record)
end

return Rewind
