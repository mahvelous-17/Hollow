--!strict
-- Remotes live at ReplicatedStorage.Hollow.Remotes.<Namespace>.<Name>.
-- The server creates them on first use; the client waits for them.
--   local attack = Net.event("Combat", "Attack")
--   if not Net.allow(player, "Combat.Attack", 8) then return end -- server rate limit
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local IS_SERVER = RunService:IsServer()
local root = script.Parent :: Folder

local Net = {}

local function folder(parent: Instance, name: string): Instance
	local f = parent:FindFirstChild(name)
	if f then
		return f
	end
	if not IS_SERVER then
		return parent:WaitForChild(name)
	end
	local nf = Instance.new("Folder")
	nf.Name = name
	nf.Parent = parent
	return nf
end

local function get(className: string, namespace: string, name: string): Instance
	local ns = folder(folder(root, "Remotes"), namespace)
	local r = ns:FindFirstChild(name)
	if r then
		assert(r.ClassName == className, `Remote {namespace}.{name} exists but is a {r.ClassName}`)
		return r
	end
	if not IS_SERVER then
		return ns:WaitForChild(name)
	end
	local nr = Instance.new(className)
	nr.Name = name
	nr.Parent = ns
	return nr
end

function Net.event(namespace: string, name: string): RemoteEvent
	return get("RemoteEvent", namespace, name) :: RemoteEvent
end

function Net.unreliable(namespace: string, name: string): UnreliableRemoteEvent
	return get("UnreliableRemoteEvent", namespace, name) :: UnreliableRemoteEvent
end

function Net.func(namespace: string, name: string): RemoteFunction
	return get("RemoteFunction", namespace, name) :: RemoteFunction
end

-- Token-bucket rate limit per player and key. Returns false when over the limit.
local buckets: { [Player]: { [string]: { tokens: number, at: number } } } = {}
function Net.allow(player: Player, key: string, perSecond: number, burst: number?): boolean
	local cap = burst or perSecond
	local pb = buckets[player]
	if not pb then
		pb = {}
		buckets[player] = pb
	end
	local now = os.clock()
	local b = pb[key]
	if not b then
		b = { tokens = cap, at = now }
		pb[key] = b
	end
	b.tokens = math.min(cap, b.tokens + (now - b.at) * perSecond)
	b.at = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

if IS_SERVER then
	Players.PlayerRemoving:Connect(function(p)
		buckets[p] = nil
	end)
end

-- Argument checks for server handlers
function Net.isVector3(v: any): boolean
	return typeof(v) == "Vector3" and v == v and v.Magnitude < 1e6
end
function Net.isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

return Net
