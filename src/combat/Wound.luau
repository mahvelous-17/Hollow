--!strict
--[[
	The server's side of Executioner's open wounds (rules and numbers: shared Combat/Wounds).
	Damage goes through CombatService's `resolve` with `aimed`, so parries, dodges, blocks, combo limits
	and downed players work as for any hit.

	  server -> Combat.Wound(kind, attacker, target, cuts, until, at)
	    "Cut" "Closed" "Reopen" "Sentence" "Burst"   target: who is cut
	    "Shell" "Break"                              target: the attacker. cuts: the number of the shell
	    "Hook"                                       target: who is hooked, or nil and `at` is a place
	    "Whiff"                                      to the attacker alone: nobody was cut
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Deps = require(Shared:WaitForChild("Deps"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local Push = require(Shared:WaitForChild("Push"))
local PvP = require(Shared:WaitForChild("PvP"))
local SkillTrees = require(Shared:WaitForChild("SkillTrees"))
local Wounds = require(Shared:WaitForChild("Wounds"))
local ExecutionerMoves = require(Shared:WaitForChild("ExecutionerMoves"))

type Mark = { cuts: number, over: number, sentenced: boolean }
type Shell = { id: number, owner: Model, player: Player?, at: Vector3, over: number }

local Wound = {}
local api: any
local remote: RemoteEvent
-- attacker -> victim -> cuts. Weak, so characters that are gone take their cuts along
local marks: { [Model]: { [Model]: Mark } } = setmetatable({}, { __mode = "k" }) :: any
local shells: { Shell } = {}
local shellCount = 0
local LAG = 8 -- studs further than the rule that a request from a client may be off

local function rootOf(model: Model): BasePart?
	return model:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function of(attacker: Model): { [Model]: Mark }
	local mine = marks[attacker]
	if not mine then
		mine = setmetatable({}, { __mode = "k" }) :: any
		marks[attacker] = mine
	end
	return mine
end

local function read(attacker: Model, victim: Model): Mark?
	local m = of(attacker)[victim]
	if m and (m.over <= Deps.now() or not victim.Parent or not api.alive(victim)) then
		of(attacker)[victim] = nil
		return nil
	end
	return m
end

--- How many cuts of `attacker` are open on `victim`.
function Wound.cuts(attacker: Model, victim: Model): number
	local m = read(attacker, victim)
	return if m then m.cuts else 0
end

function Wound.cut(attacker: Model, victim: Model, n: number)
	local m = read(attacker, victim) or { cuts = 0, over = 0, sentenced = false }
	m.cuts = math.min(m.cuts + n, if m.sentenced then Wounds.SENTENCE_MOST else Wounds.MOST)
	if not m.sentenced then
		m.over = Deps.now() + Wounds.TIME + SkillTrees.trait(attacker, "cutTime")
	end
	of(attacker)[victim] = m
	remote:FireAllClients("Cut", attacker, victim, m.cuts, m.over)
end

--- A hit landed. A block or armour keeps the skin whole.
function Wound.struck(attacker: Model, victim: Model, moveId: string, shielded: boolean)
	if shielded or Kits.of(attacker) ~= Kits.Executioner or not api.alive(victim) then
		return
	end
	local gives = Wounds.GIVES[moveId]
	if gives then
		Wound.cut(attacker, victim, gives + (if moveId == "Puncture" then SkillTrees.trait(attacker, "extraCut") else 0))
	elseif Wounds.SPENDS[moveId] then
		local m = read(attacker, victim)
		if m and not m.sentenced then
			of(attacker)[victim] = nil
			remote:FireAllClients("Closed", attacker, victim, 0, 0)
		elseif m then
			-- the finisher looks as if it took them: show them again
			task.delay(0.7, function()
				local still = read(attacker, victim)
				if still and still.cuts > 0 then
					remote:FireAllClients("Cut", attacker, victim, still.cuts, still.over)
				end
			end)
		end
	end
end

local function strike(attacker: Model, player: Player?, victim: Model, moveId: string, damage: number, stun: number, breaks: boolean?, velocity: Vector3?)
	local move = ExecutionerMoves.Moves[moveId]
	if breaks then
		move = table.clone(move)
		move.breaks = true
	end
	local blow = { damage = damage, stun = stun, knockback = 0, lift = 0 }
	api.resolve(attacker, player, move, blow, attacker:GetPivot().LookVector, api.state(attacker).moveToken, nil, { [victim] = velocity or Vector3.zero })
end

--- Nothing but characters between the two.
local function sees(attacker: Model, from: Vector3, to: Vector3, victim: Model?): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	params.FilterDescendantsInstances = if victim then { attacker, victim } else { attacker }
	local hit = Workspace:Raycast(from, to - from, params)
	return hit == nil or hit.Instance:FindFirstAncestorOfClass("Model") ~= nil and (hit.Instance:FindFirstAncestorOfClass("Model") :: Model):FindFirstChildOfClass("Humanoid") ~= nil
end

local function mayTake(attacker: Model, victim: any, reach: number): boolean
	if typeof(victim) ~= "Instance" or not victim:IsA("Model") or victim == attacker or not victim:IsDescendantOf(Workspace) then
		return false
	end
	local root, vroot = rootOf(attacker), rootOf(victim)
	return root ~= nil and vroot ~= nil and api.alive(victim) ~= nil and PvP.canHurt(attacker, victim)
		and (vroot.Position - root.Position).Magnitude <= reach + LAG
		and sees(attacker, root.Position + Vector3.new(0, 1.5, 0), vroot.Position, victim)
end

--- What Gallows would hook: where it holds, or who. nil: nothing there, so it is refused.
local function hookable(attacker: Model, goal: any): (Vector3?, Model?)
	local root = rootOf(attacker)
	if not root then
		return nil, nil
	end
	if typeof(goal) == "Instance" then
		if Wound.cuts(attacker, goal) > 0 and mayTake(attacker, goal, Wounds.GALLOWS_DRAG) then
			return nil, goal
		end
	elseif typeof(goal) == "Vector3" and goal == goal then
		local from = root.Position + Vector3.new(0, 1.5, 0)
		local way = goal - from
		if way.Magnitude < 3 or way.Magnitude > Wounds.GALLOWS_REACH + LAG then
			return nil, nil
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { attacker }
		params.RespectCanCollide = true
		params.IgnoreWater = true
		local hit = Workspace:Raycast(from, way.Unit * (way.Magnitude + 3), params)
		if hit and (hit.Position - goal).Magnitude < 7 then
			return hit.Position, nil
		end
	end
	return nil, nil
end

--- Whether a move that needs a goal has one. Asked before anything is spent.
function Wound.allows(attacker: Model, moveId: string, goal: any): boolean
	if moveId == "Gallows" then
		local at, who = hookable(attacker, goal)
		return at ~= nil or who ~= nil
	elseif moveId == "DeathSentence" then
		return mayTake(attacker, goal, Wounds.SENTENCE_REACH)
	end
	return true
end

local function reopen(attacker: Model, player: Player?)
	local root = rootOf(attacker)
	if not root then
		return
	end
	local hit = false
	for victim in table.clone(of(attacker)) do
		local m = read(attacker, victim)
		local vroot = rootOf(victim)
		if m and m.cuts > 0 and vroot and PvP.canHurt(attacker, victim) and (vroot.Position - root.Position).Magnitude <= Wounds.REOPEN_REACH then
			hit = true
			local cuts = m.cuts
			m.cuts = 0
			if not m.sentenced then
				of(attacker)[victim] = nil
			end
			remote:FireAllClients("Reopen", attacker, victim, cuts, m.over)
			strike(attacker, player, victim, "Reopen", Wounds.reopenDamage(cuts), Wounds.REOPEN_STUN[math.min(cuts, Wounds.MOST)], cuts >= Wounds.REOPEN_BREAKS)
		end
	end
	if not hit and player then
		api.state(attacker).readyAt.Reopen = Deps.now() + Wounds.WHIFF
		remote:FireClient(player, "Whiff", attacker, attacker, 0, 0)
	end
end

--- One Molt less has grown back; then the next begins.
local function regrow(model: Model)
	local untilT = model:GetAttribute("RawUntil")
	local wait = (if type(untilT) == "number" then untilT else 0) - Deps.now()
	task.delay(math.max(wait, 0.05), function()
		if not model.Parent or model:GetAttribute("RawUntil") ~= untilT then
			return -- another Molt started it again
		end
		local left = math.max(Wounds.raw(model) - 1, 0)
		model:SetAttribute("Raw", left)
		model:SetAttribute("RawUntil", if left > 0 then Deps.now() + Wounds.RAW_TIME - SkillTrees.trait(model, "rawTime") else nil)
		if left > 0 then
			regrow(model)
		end
	end)
end

local function molt(attacker: Model, player: Player?, away: Vector3)
	local root = rootOf(attacker)
	local hum = attacker:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	local now = Deps.now()
	attacker:SetAttribute("IFrameUntil", now + Wounds.MOLT_SAFE)
	if not player then
		Push.fall(root)
		Push.apply(root, away * (Wounds.MOLT_BACK / Wounds.MOLT_TIME), Wounds.MOLT_TIME)
	end
	-- the price
	local raw = Wounds.raw(attacker) + 1
	if raw >= Wounds.RAW_MOST then
		raw = Wounds.RAW_MOST
		hum.Health = math.max(hum.Health - Wounds.RAW_COST, math.min(hum.Health, 1))
	end
	attacker:SetAttribute("Raw", raw)
	attacker:SetAttribute("RawUntil", now + Wounds.RAW_TIME - SkillTrees.trait(attacker, "rawTime"))
	regrow(attacker)

	shellCount += 1
	local shell = { id = shellCount, owner = attacker, player = player, at = root.Position, over = now + Wounds.SHELL_TIME }
	table.insert(shells, shell)
	remote:FireAllClients("Shell", attacker, attacker, shell.id, shell.over, root.Position)
	task.delay(Wounds.SHELL_TIME, function()
		local i = table.find(shells, shell)
		if i then
			table.remove(shells, i)
		end
	end)
end

--- `attacker` swings through this box: any shell of somebody else in it breaks, and cuts them.
function Wound.swept(attacker: Model, frame: CFrame, size: Vector3)
	for i = #shells, 1, -1 do
		local shell = shells[i]
		if shell.owner == attacker or shell.over < Deps.now() or not PvP.canHurt(shell.owner, attacker) then
			continue
		end
		local at = frame:PointToObjectSpace(shell.at)
		local half = size / 2 + Vector3.one * Wounds.SHELL_SIZE
		if math.abs(at.X) <= half.X and math.abs(at.Y) <= half.Y and math.abs(at.Z) <= half.Z then
			table.remove(shells, i)
			remote:FireAllClients("Break", shell.owner, attacker, shell.id, 0, shell.at)
			if api.alive(shell.owner) then
				strike(shell.owner, shell.player, attacker, "Shell", Wounds.SHELL_DAMAGE, Wounds.SHELL_STUN)
			end
		end
	end
end

local function gallows(attacker: Model, player: Player?, goal: any)
	local at, who = hookable(attacker, goal)
	local root = rootOf(attacker)
	if not root or not (at or who) then
		return
	end
	if at then
		if not player then
			root.CFrame += at - root.Position
		end
		return -- their own client flies them there
	end
	local victim = who :: Model
	local vroot = rootOf(victim) :: BasePart
	local gap = (vroot.Position - root.Position) * Vector3.new(1, 0, 1)
	local move = ExecutionerMoves.Moves.Gallows
	local far = math.max(gap.Magnitude - Wounds.GALLOWS_STOP, 0)
	local lift = math.clamp((root.Position.Y - vroot.Position.Y) * 2 + 14, 0, 60)
	local way = if gap.Magnitude > 0.1 then -gap.Unit else Vector3.zero
	strike(attacker, player, victim, "Gallows", move.damage, move.stun, false, way * (far / Push.time(move)) + Vector3.new(0, lift, 0))
end

local function sentence(attacker: Model, player: Player?, victim: Model)
	if not mayTake(attacker, victim, Wounds.SENTENCE_REACH + 20) then
		return
	end
	local m = read(attacker, victim) or { cuts = 0, over = 0, sentenced = false }
	local long = Wounds.SENTENCE_TIME + SkillTrees.trait(attacker, "ultTime")
	local ends = Deps.now() + long
	m.sentenced, m.over = true, ends + 0.5
	of(attacker)[victim] = m
	remote:FireAllClients("Sentence", attacker, victim, m.cuts, ends)
	task.delay(long, function()
		if of(attacker)[victim] ~= m then
			return -- one of the two went down
		end
		of(attacker)[victim] = nil
		remote:FireAllClients("Burst", attacker, victim, m.cuts, 0)
		if m.cuts > 0 and api.alive(attacker) and api.alive(victim) then
			strike(attacker, player, victim, "Verdict", m.cuts * Wounds.SENTENCE_EACH, Wounds.SENTENCE_STUN, true)
		end
	end)
end

--- A move of this kit starts. `live`: nothing has stopped it. `comp`: how long ago its player saw it start.
function Wound.begin(attacker: Model, player: Player?, move: MarrowLash.Move, aim: Vector3, goal: any, live: () -> boolean, comp: number)
	if move.id == "Molt" then
		molt(attacker, player, aim)
		return
	end
	if move.id == "Gallows" then
		for _, other in Players:GetPlayers() do
			if other ~= player then
				remote:FireClient(other, "Hook", attacker, if typeof(goal) == "Instance" then goal else nil, 0, 0, if typeof(goal) == "Vector3" then goal else nil)
			end
		end
	end
	task.delay(math.max(move.hitAt - comp, 0.03), function()
		if not live() or not api.alive(attacker) then
			return
		end
		if move.id == "Reopen" then
			reopen(attacker, player)
		elseif move.id == "Gallows" then
			gallows(attacker, player, goal)
		elseif move.id == "DeathSentence" then
			sentence(attacker, player, goal)
		end
	end)
end

function Wound.init(theApi: any)
	api = theApi
	remote = Deps.event("Combat", "Wound")
end

return Wound
