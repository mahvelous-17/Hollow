--!strict
--[[
	Polar: Stormline's charges on the server. The rules and numbers are in shared Combat/Polarity.

	CombatService calls in here from three places:
	  short / struck   a hit lands: extra damage on the other charge, then the bar and the new charge
	  variant          a Surge toward the other charge goes further
	  begin            a move with `polar` starts: Invert, Polarity, Tempest, Dynamo
	Every body it moves goes through CombatService's own `resolve`, so parries, dodges, blocks, combo
	limits and downed players work the same as for any hit.

	  server -> Combat.Polar(kind, attacker, pole, list)   for the effects
	    "Release"  { { victim, way (1 thrown, -1 dragged), power } }   X, a flip in the air, a pulse
	    "Slam"     { { victim, point, normal, true for a wall and false for a body } }
	    "Short"    { { victim } }
	    "Whiff"    nobody to move: only to the attacker, whose cooldown gets shorter
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Deps = require(Shared:WaitForChild("Deps"))
local Hitbox = require(Shared:WaitForChild("Hitbox"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Polarity = require(Shared:WaitForChild("Polarity"))
local PvP = require(Shared:WaitForChild("PvP"))
local SkillTrees = require(Shared:WaitForChild("SkillTrees"))
local StormlineMoves = require(Shared:WaitForChild("StormlineMoves"))

local FLAT = Vector3.new(1, 0, 1)
local BODY = Vector3.new(2.4, 3, 1) -- what a flying body sweeps through the air
local OFF_COURSE = 9 -- studs a body may be from where it should hit: further and it got away
local BOUNCE = 14 -- studs/s off the wall
local MAX_BODIES = 8 -- in one release

type Move = MarrowLash.Move
type Flight = { victim: Model, way: number, live: boolean, over: number }
type Api = {
	resolve: (attacker: Model, player: Player?, move: Move, blow: any, aim: Vector3, token: number, spot: Vector3?, aimed: { [Model]: Vector3 }?, landed: ((Model, Vector3) -> ())?) -> (),
	state: (Model) -> any,
	alive: (Model) -> Humanoid?,
}

local Polar = {}

local api: Api
local PolarRemote: RemoteEvent
local charged: { [Model]: boolean } = {} -- everyone who may still carry a charge
local flights: { [Model]: { Flight } } = setmetatable({}, { __mode = "k" }) :: any -- by attacker, of the last release
local turned: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- that release was turned round already

local function rootOf(model: Model): BasePart?
	return model:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function wears(model: Model): boolean
	return Kits.of(model) == Kits.Stormline
end

local function setLevel(char: Model, level: number, now: number)
	char:SetAttribute("Polarity", math.clamp(math.round(level), 0, 100))
	char:SetAttribute("PolarityAt", now)
end

-- ------------------------------------------------------------------ hits
--- What a hit on the other charge adds to its damage. 0 when it does not short.
function Polar.short(attacker: Model, victim: Model, move: Move): number
	if Polarity.gain(move.id) == 0 or not wears(attacker) then
		return 0
	end
	return if Polarity.chargeOf(victim, Deps.now()) == -Polarity.pole(attacker) then Polarity.SHORT_DAMAGE + SkillTrees.trait(attacker, "short") else 0
end

--- A hit landed: it fills the bar, and leaves its charge unless something was in the way.
function Polar.struck(attacker: Model, victim: Model, move: Move, shielded: boolean, shorted: boolean)
	local gain = Polarity.gain(move.id)
	if gain == 0 or not wears(attacker) then
		return
	end
	local now = Deps.now()
	gain *= if shielded then Polarity.BLOCKED elseif shorted then Polarity.SHORT_GAIN else 1
	gain *= 1 + SkillTrees.trait(attacker, "charge")
	setLevel(attacker, Polarity.level(attacker, now) + gain, now)
	if shielded then
		return
	end
	victim:SetAttribute("Charge", Polarity.pole(attacker))
	victim:SetAttribute("ChargeUntil", now + Polarity.CHARGE_TIME + SkillTrees.trait(attacker, "chargeTime"))
	if not charged[victim] then
		charged[victim] = true
		victim.Destroying:Once(function()
			charged[victim] = nil
		end)
	end
	if shorted then
		PolarRemote:FireAllClients("Short", attacker, Polarity.pole(attacker), { { victim } })
	end
end

-- ------------------------------------------------------------------ flying bodies
local function isBody(part: Instance): Model?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

--- The first solid thing of the city in the way of a body, looking past everyone.
local function wallAhead(from: Vector3, dir: Vector3, far: number, params: RaycastParams): RaycastResult?
	for _ = 1, 6 do
		local hit = Workspace:Blockcast(CFrame.lookAlong(from + Vector3.new(0, 0.4, 0), dir), BODY, dir * far, params)
		local who = hit and isBody(hit.Instance)
		if not who then
			return if hit and math.abs(hit.Normal.Y) < 0.6 then hit else nil
		end
		params:AddToFilter(who)
	end
	return nil
end

local function worldParams(victim: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore: { Instance } = { victim }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	return params
end

--- Which way to throw someone: straight away, or bent a little to where there is something to hit.
local function throwWay(victim: Model, from: Vector3, away: Vector3, far: number): Vector3
	local params = worldParams(victim)
	for _, turn in { 0, Polarity.WALL_CONE / 2, -Polarity.WALL_CONE / 2, Polarity.WALL_CONE, -Polarity.WALL_CONE } do
		local dir = CFrame.Angles(0, math.rad(turn), 0) * away
		if wallAhead(from, dir, far * 0.9, params) then
			return dir
		end
	end
	return away
end

--- Is it still on its way along `dir` to `at`? A player moves their own body, so the server sees it late:
--- for them it only counts how far off to the side they are.
local function stillFlying(flight: Flight, at: Vector3, dir: Vector3): boolean
	local root = rootOf(flight.victim)
	if not flight.live or not root or not flight.victim.Parent or not Deps.isStunned(flight.victim) then
		return false
	end
	local off = (root.Position - at) * FLAT
	if Players:GetPlayerFromCharacter(flight.victim) then
		off -= dir * math.min(off:Dot(dir), 0)
	end
	return off.Magnitude < OFF_COURSE
end

--- `victim` is on its way with this velocity: find what it runs into, and when.
local function follow(attacker: Model, player: Player?, flight: Flight, velocity: Vector3, seconds: number, power: number, along: { [Model]: any })
	local victim = flight.victim
	local root = rootOf(victim)
	local flat = velocity * FLAT
	if not root or flat.Magnitude < 1 then
		return
	end
	local from, dir, far = root.Position, flat.Unit, flat.Magnitude * seconds
	local wall = wallAhead(from, dir, far, worldParams(victim))
	local reach = if wall then wall.Distance else far

	-- someone standing in the way takes it as well
	local other: Model? = nil
	if flight.way > 0 and reach > 4 then
		local box = CFrame.lookAlong(from + dir * reach / 2, dir)
		for _, m in Hitbox.queryAt(victim, box, Vector3.new(4.5, 5, reach), from, from) do
			if m ~= attacker and not along[m] and PvP.canHurt(attacker, m) then
				other = m
				reach = math.min(reach, math.max(((((rootOf(m) :: BasePart).Position - from) * FLAT):Dot(dir)) - 2, 0))
				break
			end
		end
	end
	if not wall and not other then
		return
	end

	-- a push eases out (Push): this long until it has gone that far
	local t = math.max(seconds * (1 - math.sqrt(1 - math.clamp(reach / far, 0, 1))), 0.04)
	local at = from + dir * reach
	local normal = if other or not wall then -dir else (wall.Normal * FLAT).Unit
	local point = if other or not wall then at + dir else wall.Position
	task.delay(t, function()
		if not stillFlying(flight, at, dir) or not api.alive(attacker) then
			return
		end
		flight.live = false
		local token = api.state(attacker).moveToken
		local slam = StormlineMoves.Moves.Slam
		local blow = { damage = math.round(slam.damage * (0.6 + 0.4 * power)), stun = slam.stun, knockback = 0, lift = 0 }
		local bodies: { [Model]: Vector3 } = { [victim] = normal * BOUNCE + Vector3.new(0, 5, 0) }
		if other then
			bodies[other] = dir * BOUNCE * 1.6 + Vector3.new(0, 8, 0)
		end
		api.resolve(attacker, player, slam, blow, dir, token, nil, bodies)
		PolarRemote:FireAllClients("Slam", attacker, Polarity.pole(attacker), { { victim, point, normal, other == nil } :: { any } })
	end)
end

--- Throw and drag everyone in `who` by the charge they carry. Returns how many there were.
local function release(attacker: Model, player: Player?, who: { Model }, power: number, breaks: boolean, share: number): number
	local root = rootOf(attacker)
	if not root or #who == 0 then
		return 0
	end
	local now = Deps.now()
	local pole = Polarity.pole(attacker)
	local token = api.state(attacker).moveToken
	local out: { [Model]: Vector3 }, into: { [Model]: Vector3 } = {}, {}
	local list = {}
	for _, victim in who do
		local vroot = rootOf(victim) :: BasePart
		local d = (vroot.Position - root.Position) * FLAT
		local away = if d.Magnitude > 0.2 then d.Unit else (root.CFrame.LookVector * FLAT).Unit
		local same = Polarity.chargeOf(victim, now) == pole
		if same then
			local far = Polarity.THROW * power
			out[victim] = throwWay(victim, vroot.Position, away, far) * (far / Polarity.THROW_TIME) + Vector3.new(0, Polarity.THROW_LIFT, 0)
		else
			local gap = math.max(d.Magnitude - Polarity.PULL_GAP, 0)
			into[victim] = -away * (gap / Polarity.PULL_TIME) + Vector3.new(0, if gap > 6 then Polarity.PULL_LIFT else 0, 0)
		end
		table.insert(list, { victim, if same then 1 else -1, power } :: { any })
	end
	PolarRemote:FireAllClients("Release", attacker, pole, list)

	local mine: { Flight } = {}
	flights[attacker] = mine
	local function send(id: string, bodies: { [Model]: Vector3 }, way: number, seconds: number)
		if next(bodies) == nil then
			return
		end
		local move = StormlineMoves.Moves[id]
		if breaks then
			move = table.clone(move)
			move.breaks = true
		end
		local blow = { damage = math.max(math.round(move.damage * share), 1), stun = move.stun, knockback = 0, lift = 0 }
		api.resolve(attacker, player, move, blow, root.CFrame.LookVector, token, nil, bodies, function(victim, velocity)
			local flight: Flight = { victim = victim, way = way, live = true, over = Deps.now() + seconds + 0.15 }
			table.insert(mine, flight)
			follow(attacker, player, flight, velocity, seconds, power, bodies)
		end)
	end
	send("Repel", out, 1, Polarity.THROW_TIME)
	send("Attract", into, -1, Polarity.PULL_TIME)
	return #who
end

--- Everyone in reach who carries a charge (or only the one given), nearest first.
local function chargedNear(attacker: Model, reach: number, only: number?): { Model }
	local root = rootOf(attacker)
	local now = Deps.now()
	local found: { { m: Model, d: number } } = {}
	if not root then
		return {}
	end
	for m in charged do
		local vroot = rootOf(m)
		local c = Polarity.chargeOf(m, now)
		if not m.Parent or c == 0 then
			if not m.Parent then
				charged[m] = nil
			end
			continue
		end
		if m ~= attacker and vroot and (only == nil or c == only) and api.alive(m) and PvP.canHurt(attacker, m) then
			local d = (vroot.Position - root.Position).Magnitude
			if d <= reach then
				table.insert(found, { m = m, d = d })
			end
		end
	end
	table.sort(found, function(a, b)
		return a.d < b.d
	end)
	local out: { Model } = {}
	for i = 1, math.min(#found, MAX_BODIES) do
		out[i] = found[i].m
	end
	return out
end

-- ------------------------------------------------------------------ the abilities
local function flip(attacker: Model, player: Player?)
	local now = Deps.now()
	local dynamo = Polarity.dynamo(attacker, now)
	local level = Polarity.level(attacker, now)
	attacker:SetAttribute("Pole", -Polarity.pole(attacker))
	if not dynamo then
		setLevel(attacker, level * math.min(Polarity.FLIP_KEEP + SkillTrees.trait(attacker, "flipKeep"), 1), now)
	end

	-- the bodies of the last release that are still in the air turn round
	local back: { Model } = {}
	if not turned[attacker] then
		for _, flight in flights[attacker] or {} do
			if flight.live and flight.over > now and api.alive(flight.victim) and Deps.isStunned(flight.victim) then
				flight.live = false
				table.insert(back, flight.victim)
			end
		end
	end
	if #back > 0 then
		turned[attacker] = true
		release(attacker, player, back, Polarity.TURN, false, 0.5)
	elseif dynamo then
		turned[attacker] = true -- a pulse is not turned round by the next one
		release(attacker, player, chargedNear(attacker, Polarity.PULSE_REACH), Polarity.PULSE, false, 0.5)
	end
end

local function unleash(attacker: Model, player: Player?)
	local now = Deps.now()
	local level = Polarity.level(attacker, now)
	local who = chargedNear(attacker, Polarity.REACH)
	if #who == 0 then
		api.state(attacker).readyAt.Polarity = now + Polarity.WHIFF
		if player then
			PolarRemote:FireClient(player, "Whiff", attacker, Polarity.pole(attacker), {})
		end
		return
	end
	turned[attacker] = nil
	release(attacker, player, who, Polarity.power(level), level >= Polarity.BREAK, 1)
	if not Polarity.dynamo(attacker, now) then
		setLevel(attacker, 0, now)
	end
end

local function drag(attacker: Model, player: Player?)
	local who = chargedNear(attacker, Polarity.DRAW_REACH, -Polarity.pole(attacker))
	turned[attacker] = true
	release(attacker, player, who, 0.5, false, 0.4)
end

--- A move that has to do with polarity starts. `live` is false once something has stopped it.
function Polar.begin(attacker: Model, player: Player?, move: Move, live: () -> boolean, headStart: number)
	local function at(t: number, fn: () -> ())
		task.delay(math.max(t - headStart, 0.03), function()
			if live() and api.alive(attacker) then
				fn()
			end
		end)
	end
	if move.id == "Invert" then
		at(move.hitAt, function()
			flip(attacker, player)
		end)
	elseif move.id == "Polarity" then
		at(move.hitAt, function()
			unleash(attacker, player)
		end)
	elseif move.id == "Tempest" then
		at(0.06, function()
			drag(attacker, player)
		end)
	elseif move.id == "Dynamo" then
		at(move.hitAt, function()
			local over = Deps.now() + Polarity.DYNAMO_TIME + SkillTrees.trait(attacker, "ultTime")
			attacker:SetAttribute("DynamoUntil", over)
			setLevel(attacker, 100, over)
			api.state(attacker).readyAt.Polarity = 0
		end)
	end
end

--- The move to play instead of `move`: a Surge goes further toward the other charge.
function Polar.variant(attacker: Model, move: Move, aim: Vector3): Move
	if move.id == "Surge" and wears(attacker) then
		local now = Deps.now()
		for m in charged do
			if m.Parent and api.alive(m) and Polarity.draws(attacker, m, aim, now) and PvP.canHurt(attacker, m) then
				return Polarity.longSurge()
			end
		end
	end
	return move
end

function Polar.init(theApi: Api)
	api = theApi
	PolarRemote = Deps.event("Combat", "Polar")
end

return Polar
