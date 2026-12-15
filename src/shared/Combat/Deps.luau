--!strict
--[[
	Thin adapter over the foundation modules (see docs/FOUNDATION.md):
	ReplicatedStorage.Hollow.Net and ReplicatedStorage.Hollow.CharacterState.

	If a foundation module is missing (e.g. combat is being tested in a place where
	the foundation has not been installed yet) a minimal local fallback with the
	same behaviour is used, so combat never hard-fails on load order.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Deps = {}

local root = ReplicatedStorage:WaitForChild("Hollow")

local function tryRequire(name: string): any
	local m = root:FindFirstChild(name)
	if m and m:IsA("ModuleScript") then
		local ok, res = pcall(require, m)
		if ok then
			return res
		end
		warn("[Combat] could not load Hollow." .. name .. ": " .. tostring(res))
	end
	return nil
end

-- ------------------------------------------------------------------ Net
local Net = tryRequire("Net")

local function fallbackEvent(group: string, name: string): RemoteEvent
	if RunService:IsServer() then
		local remotes = root:FindFirstChild("Remotes")
		if not remotes then
			remotes = Instance.new("Folder")
			remotes.Name = "Remotes"
			remotes.Parent = root
		end
		local g = remotes:FindFirstChild(group)
		if not g then
			g = Instance.new("Folder")
			g.Name = group
			g.Parent = remotes
		end
		local ev = g:FindFirstChild(name)
		if not ev then
			ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = g
		end
		return ev :: RemoteEvent
	end
	return root:WaitForChild("Remotes"):WaitForChild(group):WaitForChild(name) :: RemoteEvent
end

function Deps.event(group: string, name: string): RemoteEvent
	if Net and Net.event then
		return Net.event(group, name)
	end
	return fallbackEvent(group, name)
end

local buckets: { [Player]: { [string]: { n: number, t: number } } } = {}
function Deps.allow(player: Player, key: string, perSecond: number): boolean
	if Net and Net.allow then
		return Net.allow(player, key, perSecond)
	end
	local b = buckets[player]
	if not b then
		b = {}
		buckets[player] = b
		player.AncestryChanged:Connect(function(_, parent)
			if not parent then
				buckets[player] = nil
			end
		end)
	end
	local e = b[key]
	local t = os.clock()
	if not e or t - e.t >= 1 then
		b[key] = { n = 1, t = t }
		return true
	end
	e.n += 1
	return e.n <= perSecond
end

-- ------------------------------------------------------------------ time + state
function Deps.now(): number
	return Workspace:GetServerTimeNow()
end

local CharacterState = tryRequire("CharacterState")

function Deps.hasIFrames(char: Model): boolean
	if CharacterState and CharacterState.hasIFrames then
		return CharacterState.hasIFrames(char)
	end
	local untilT = char:GetAttribute("IFrameUntil")
	return char:GetAttribute("Dodging") == true or (type(untilT) == "number" and untilT > Deps.now())
end

function Deps.isStunned(char: Model): boolean
	if CharacterState and CharacterState.isStunned then
		return CharacterState.isStunned(char)
	end
	local untilT = char:GetAttribute("StunnedUntil")
	return type(untilT) == "number" and untilT > Deps.now()
end

return Deps
