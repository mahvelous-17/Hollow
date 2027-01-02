--!strict
--[[
	CombatService — server authority for Marrow Lash (and later abilities).

	Flow for one attack:
	  client  -> Combat.Attack(moveKind, aimDir)        an input of shared Kits
	  server     validates (types, rate, alive, stun, busy, cooldown, combo order),
	             picks the move (Lash1..4 by its own combo clock), sets Attacking,
	             slows the attacker through Movement, broadcasts Combat.Cast to the
	             other clients, then at hitAt runs the shared Hitbox query from the
	             attacker's *server* position and applies damage, stun, knockback.
	  server  -> Combat.Hit(attacker, victim, moveId, damage, killed, velocity, pos)
	             to everyone (impact VFX, damage numbers, victim flinch/knockback).
	  server  -> Combat.Erupt(attacker, spot, delay)  Burrow: where it comes up, and when
	  client  -> Combat.Draw(out)  pull the kagune out or put it away (1). A player can
	             only attack while it is out (MarrowOut) and grown (MarrowReady).
	  client  -> Combat.Block(on)  hold F: the kagune closes round the body (shared
	             Combat/Block). Hits from the front are blocked until the guard breaks.
	             F just before a hit lands parries it: no damage, the attacker is stunned.
	  server  -> Combat.Reject(reason) to the attacker if a request was refused,
	             so the client can drop its predicted pose.

	Players against players (shared Combat/PvP has the rules and numbers):
	  a swing also finds players where they were on the attacker's screen (Rewind), and
	  a hit on a player waits a moment, at most Block.PARRY_GRACE_MAX, so that a parry or a
	  dodge that was in time on their screen counts here too.

	Other services can listen to hits (hunt, morality, suspicion):
	  CombatService.onHit(function(info) ... end)  -> returns a disconnect function
	  CombatService.onParry(function(attacker, victim) ... end)  -- a parried attack is not a hit
	and drive an NPC attacker with CombatService.performMove(model, "Lash", dir).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Block = require(Shared:WaitForChild("Block"))
local Deps = require(Shared:WaitForChild("Deps"))
local Hitbox = require(Shared:WaitForChild("Hitbox"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local MyriadMoves = require(Shared:WaitForChild("MyriadMoves"))
local Gears = require(Shared:WaitForChild("Gears"))
local Push = require(Shared:WaitForChild("Push"))
local Polarity = require(Shared:WaitForChild("Polarity"))
local PvP = require(Shared:WaitForChild("PvP"))
local SkillTrees = require(Shared:WaitForChild("SkillTrees"))
local Wounds = require(Shared:WaitForChild("Wounds"))
local Sides = require(ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Sides"))
local Polar = require(script:WaitForChild("Polar"))
local Wound = require(script:WaitForChild("Wound"))
local Course = require(script:WaitForChild("Course"))
local Gear = require(script:WaitForChild("Gear"))
local Rewind = require(script:WaitForChild("Rewind"))
local Skill = require(script:WaitForChild("Skill"))

local CombatService = {}

export type HitInfo = {
	attacker: Model,
	attackerPlayer: Player?,
	victim: Model,
	victimPlayer: Player?,
	move: string,
	damage: number,
	killed: boolean,
}

type State = {
	combo: number, -- index of the last lash played (0 = none)
	lastLashCancel: number, -- server time the last lash became cancellable
	busyUntil: number,
	finisherLock: number,
	readyAt: { [string]: number }, -- by move id
	guardMove: string?, -- the guard that is up and has not been hit yet
	moveToken: number,
	marrowToken: number,
	stunToken: number,
	deathHook: boolean?, -- puts the kagune away when this character dies
	parryAt: number, -- server time F went down, while it can still parry
	parryReadyAt: number,
	pinned: { [Model]: number }, -- who carries our crystal, until when (move.pins)
	armourUntil: number, -- light hits do not stop our move until then
	airUntil: number, -- a Rise has landed: the next lash is the Drop, until then
	comboedUntil: number, -- stunned by hits until then (a parry or a broken guard does not count)
	comboedBy: Model?,
	strikeFrom: Vector3, -- where the last attack began
	-- the last attack that hit this character: several hits of one count as one
	struckBy: Model?,
	struckToken: number,
	goal: any, -- what the last move with `goal` was aimed at
	swing: string?, -- the last move started, and when it lands: what Sleight can drop
	landsAt: number,
	outAt: number, -- the last blow that stunned this character: when it struck...
	outSince: number, -- ...and when it counted, after the wait for a parry (land)
	slippedAt: number, -- DodgeStart of the last dash that slipped a hit: one dash pays once
	-- the string of attacks this character is taking (PvP)
	chainHits: number,
	chainCarry: number, -- damage lost or won to rounding, owed to the next hit
	ownCarry: number, -- the same for an NPC
	chainFrom: number,
	chainUntil: number,
}

local states: { [Model]: State } = {}
local hitListeners: { (HitInfo) -> () } = {}
local parryListeners: { (Model, Model) -> () } = {}

local AttackRemote: RemoteEvent
local CastRemote: RemoteEvent
local HitRemote: RemoteEvent
local RejectRemote: RemoteEvent
local FormRemote: RemoteEvent
local EruptRemote: RemoteEvent
local DrawRemote: RemoteEvent
local BlockRemote: RemoteEvent
local BreakoutRemote: RemoteEvent

local Movement: any = nil

-- Rise: a lash with jump held, which only counts as the fourth of a chain
local VALID_KIND = { Lash = true, Rise = true }
for _, input in Kits.ABILITIES do
	VALID_KIND[input] = true
end

-- ------------------------------------------------------------------ helpers
local function stateOf(model: Model): State
	local s = states[model]
	if not s then
		s = {
			combo = 0,
			lastLashCancel = -math.huge,
			busyUntil = 0,
			finisherLock = 0,
			readyAt = {},
			moveToken = 0,
			marrowToken = 0,
			stunToken = 0,
			parryAt = -math.huge,
			parryReadyAt = 0,
			pinned = {},
			armourUntil = 0,
			airUntil = 0,
			comboedUntil = 0,
			strikeFrom = Vector3.zero,
			struckToken = -1,
			landsAt = 0,
			outAt = 0,
			outSince = 0,
			slippedAt = 0,
			chainHits = 0,
			chainCarry = 0,
			ownCarry = 0,
			chainFrom = 0,
			chainUntil = 0,
		}
		states[model] = s
		model.Destroying:Once(function()
			states[model] = nil
		end)
	end
	return s
end

local function isFiniteVector(v: any): boolean
	return typeof(v) == "Vector3" and v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < 1e6
end

local function flatUnit(v: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude < 1e-3 then
		f = Vector3.new(fallback.X, 0, fallback.Z)
	end
	if f.Magnitude < 1e-3 then
		return Vector3.new(0, 0, -1)
	end
	return f.Unit
end

-- Someone who is down counts as out of the fight: they cannot act, and hits pass them by.
local function aliveHumanoid(model: Model): Humanoid?
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 and model:GetAttribute("Downed") ~= true then
		return hum
	end
	return nil
end

local function setSpeed(player: Player?, model: Model, mult: number?)
	if player and Movement and Movement.setSpeed then
		Movement.setSpeed(player, "Combat", mult)
		return
	end
	-- fallback (no foundation Movement, or an NPC attacker): scale WalkSpeed directly
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local base = model:GetAttribute("BaseWalkSpeed")
	if type(base) ~= "number" then
		base = hum.WalkSpeed
		model:SetAttribute("BaseWalkSpeed", base)
	end
	if Deps.isStunned(model) then
		return
	end
	hum.WalkSpeed = (base :: number) * (mult or 1)
end

local function lockForMove(player: Player?, on: boolean)
	if player and Movement and Movement.lock then
		if on then
			Movement.lock(player, "Combat", { sprint = true }) -- CharacterState.canDodge rules dodges
		else
			Movement.unlock(player, "Combat")
		end
	end
end

--- In the safe part of a dodge. The leeway forgives an attack or block that arrives just
--- before the server's own clock ends it.
local function evading(model: Model): boolean
	local untilT = model:GetAttribute("IFrameUntil")
	return model:GetAttribute("Dodging") == true and type(untilT) == "number" and untilT - Deps.now() > MarrowLash.SERVER_LEEWAY
end

--- In the part of an attack that a block cannot cut short yet.
local function midAttack(model: Model, now: number): boolean
	local at = model:GetAttribute("RecoverAt")
	return model:GetAttribute("Attacking") == true and (type(at) ~= "number" or at - now > MarrowLash.SERVER_LEEWAY)
end

--- NPC attackers pull their kagune out by attacking and put it away a while later, unless
--- they look after it themselves (attribute KaguneStays). A player's only follows Combat.Draw.
local function marrowOut(model: Model, s: State)
	if model:GetAttribute("KaguneStays") == true then
		return
	end
	s.marrowToken += 1
	local token = s.marrowToken
	model:SetAttribute("MarrowOut", true)
	task.delay(MarrowLash.MARROW_LINGER, function()
		if s.marrowToken == token and model.Parent then
			model:SetAttribute("MarrowOut", false)
		end
	end)
end

--- Raise or drop the block. Dropping it is always allowed.
local function setBlocking(char: Model, player: Player?, on: boolean)
	if (char:GetAttribute("Blocking") == true) == on then
		return
	end
	char:SetAttribute("Blocking", on)
	setSpeed(player, char, if on then Block.SPEED else nil)
	lockForMove(player, on)
end

--- Raise or drop an NPC's block. `tryParry` also starts its parry window. Returns whether
--- it is up now.
function CombatService.guard(npc: Model, on: boolean, tryParry: boolean?): boolean
	local now = Deps.now()
	if on and (Deps.isStunned(npc) or npc:GetAttribute("Attacking") == true or Block.isBroken(npc, now)) then
		on = false
	elseif on and tryParry then
		stateOf(npc).parryAt = now
	end
	setBlocking(npc, nil, on)
	return on
end

--- Seconds until the swing of `model` lands; below 0 when it has.
function CombatService.landsIn(model: Model): number
	return stateOf(model).landsAt - Deps.now()
end

--- Take a blocked hit out of the guard. Returns true if that broke it.
local function spendGuard(char: Model, cost: number): boolean
	local now = Deps.now()
	local left = math.max(Block.guardOf(char, now) - cost, 0)
	char:SetAttribute("BlockGuard", left)
	char:SetAttribute("BlockHitAt", now)
	char:SetAttribute("BlockBroken", left <= 0)
	return left <= 0
end

--- Pull a player's kagune out or put it away.
local function setDrawn(char: Model, hum: Humanoid, out: boolean)
	if (char:GetAttribute("MarrowOut") == true) == out or (out and Sides.isWarden(char) and not Sides.ARMED) then
		return
	end
	local s = stateOf(char)
	s.combo = 0
	if out then
		char:SetAttribute("MarrowReady", Deps.now() + MarrowLash.DRAW_TIME)
		if not s.deathHook then
			s.deathHook = true
			hum.Died:Once(function()
				setBlocking(char, Players:GetPlayerFromCharacter(char), false)
				char:SetAttribute("MarrowOut", false)
			end)
		end
	else
		setBlocking(char, Players:GetPlayerFromCharacter(char), false)
	end
	char:SetAttribute("MarrowOut", out)
end

--- Set by DownService: answers true if it took over a killing hit.
CombatService.onLethal = nil :: ((victim: Model, attacker: Model) -> boolean)?

--- Pull a player's kagune out, as the 1 key does. Returns the seconds until it is ready.
function CombatService.draw(char: Model): number
	local hum = aliveHumanoid(char)
	if hum then
		setBlocking(char, Players:GetPlayerFromCharacter(char), false)
		setDrawn(char, hum, true)
	end
	return Kits.readyIn(char, Deps.now()) or 0
end

--- Take someone out of the fight: ends their attack and block, and puts a kagune away.
function CombatService.disarm(model: Model)
	CombatService.stun(model, 0.1)
	stateOf(model).marrowToken += 1
	model:SetAttribute("MarrowOut", false)
end

--- Stun any humanoid model (player character or NPC). Stacks by taking the later end.
function CombatService.stun(victim: Model, duration: number)
	setBlocking(victim, Players:GetPlayerFromCharacter(victim), false)
	local now = Deps.now()
	local current = victim:GetAttribute("StunnedUntil")
	local untilT = math.max(type(current) == "number" and current or 0, now + duration)
	victim:SetAttribute("StunnedUntil", untilT)
	victim:SetAttribute("Attacking", false)

	local s = stateOf(victim)
	s.stunToken += 1
	s.moveToken += 1 -- interrupts a move that has not reached its hit frame yet
	s.combo = 0
	s.airUntil = 0
	s.armourUntil = 0
	s.guardMove = nil
	s.parryAt = -math.huge
	victim:SetAttribute("GuardUntil", nil)
	victim:SetAttribute("ArmourUntil", nil)
	local token = s.stunToken
	local player = Players:GetPlayerFromCharacter(victim)
	local hum = victim:FindFirstChildOfClass("Humanoid")

	if player and Movement and Movement.lock then
		Movement.unlock(player, "Combat")
		Movement.setSpeed(player, "Combat", nil)
		Movement.lock(player, "Stun", { move = true, jump = true, sprint = true, dodge = true })
	elseif hum then
		local base = victim:GetAttribute("BaseWalkSpeed")
		if type(base) ~= "number" then
			victim:SetAttribute("BaseWalkSpeed", hum.WalkSpeed)
		end
		hum.WalkSpeed = 0
	end

	task.delay(untilT - now, function()
		if s.stunToken ~= token or not victim.Parent then
			return
		end
		if player and Movement and Movement.unlock then
			Movement.unlock(player, "Stun")
		elseif hum then
			local base = victim:GetAttribute("BaseWalkSpeed")
			if type(base) == "number" and hum.Health > 0 then
				hum.WalkSpeed = base
			end
		end
	end)
end

--- Let a player go before their stun is over.
local function unstun(char: Model, player: Player?)
	stateOf(char).stunToken += 1
	char:SetAttribute("StunnedUntil", 0)
	if player and Movement and Movement.unlock then
		Movement.unlock(player, "Stun")
	elseif not player then
		local hum, base = char:FindFirstChildOfClass("Humanoid"), char:GetAttribute("BaseWalkSpeed")
		if hum and type(base) == "number" then
			hum.WalkSpeed = base
		end
	end
end

--- Q in the middle of a combo, with a full meter: out of it, and the attacker is thrown off.
local function breakOut(player: Player)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local meter = char and char:GetAttribute("Breakout")
	if not char or not root or not aliveHumanoid(char) or type(meter) ~= "number" or meter < 1 then
		return
	end
	local s = stateOf(char)
	local now = Deps.now()
	if not Deps.isStunned(char) or now > s.comboedUntil then
		return
	end
	char:SetAttribute("Breakout", 0)
	s.comboedUntil, s.chainUntil = 0, 0
	unstun(char, player)
	char:SetAttribute("IFrameUntil", now + PvP.BREAK_FREE)

	local by, velocity = s.comboedBy, Vector3.zero
	local theirs = by and by:FindFirstChild("HumanoidRootPart") :: BasePart?
	if by and theirs and aliveHumanoid(by) and (theirs.Position - root.Position).Magnitude < PvP.BREAKOUT_REACH then
		velocity = flatUnit(theirs.Position - root.Position, -root.CFrame.LookVector) * PvP.BREAKOUT_PUSH
		CombatService.stun(by, PvP.BREAKOUT_STUN)
		if not Players:GetPlayerFromCharacter(by) then
			Push.fall(theirs)
			CombatService.push(by, velocity, Push.PARRY_TIME, false)
		end
	else
		by = nil
	end
	BreakoutRemote:FireAllClients(char, by, velocity)
end

--- Push a model `velocity * duration` studs (see Push: fast at first, then it eases out).
--- Used for server-owned bodies (NPCs). Player victims apply it on their own client.
function CombatService.push(victim: Model, velocity: Vector3, duration: number, knockdown: boolean)
	local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = victim:FindFirstChildOfClass("Humanoid")
	if not root then
		return
	end
	Push.apply(root, velocity, duration)
	if knockdown and hum then
		hum:ChangeState(Enum.HumanoidStateType.FallingDown)
	end
end

function CombatService.onHit(fn: (HitInfo) -> ()): () -> ()
	table.insert(hitListeners, fn)
	return function()
		local i = table.find(hitListeners, fn)
		if i then
			table.remove(hitListeners, i)
		end
	end
end

function CombatService.onParry(fn: (Model, Model) -> ())
	table.insert(parryListeners, fn)
end

-- ------------------------------------------------------------------ resolve
type Hit = { damage: number, stun: number, knockback: number, lift: number }

local startMove: (Model, Player?, MarrowLash.Move, Vector3, boolean) -> ()

--- Count a hit in the string a player is taking (`fresh`: the first hit of its attack). Returns
--- the share of its damage that lands and how long it may stun; at 0 the string is over and they break free.
local function chain(victim: Model, stun: number, fresh: boolean): (number, number)
	local s = stateOf(victim)
	local now = Deps.now()
	if now > s.chainUntil then
		s.chainHits, s.chainFrom, s.chainCarry = 0, now, 0
	end
	if fresh or s.chainHits == 0 then
		s.chainHits += 1
	end
	local allowed = math.clamp(s.chainFrom + PvP.MAX_STUN - now, 0, stun)
	if allowed < 0.1 then
		local stunned = victim:GetAttribute("StunnedUntil")
		victim:SetAttribute("IFrameUntil", math.max(now, if type(stunned) == "number" then stunned else 0) + PvP.BREAK_FREE)
		s.chainUntil = now
		return PvP.falloff(s.chainHits), 0
	end
	s.chainUntil = now + allowed + PvP.CHAIN_GAP
	return PvP.falloff(s.chainHits), allowed
end

--- The hit met a parry: nothing gets through, and the attacker is the one who is open.
local function parry(attacker: Model, player: Player?, move: MarrowLash.Move, victim: Model, aimDir: Vector3)
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart
	local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart
	stateOf(victim).parryReadyAt = 0
	local velocity = -flatUnit(vroot.Position - root.Position, aimDir) * Block.PARRY_PUSH
	CombatService.stun(attacker, Block.PARRY_STUN)
	if not player then
		CombatService.push(attacker, velocity, Push.PARRY_TIME, false)
	end
	HitRemote:FireAllClients(attacker, victim, move.id, 0, false, velocity, vroot.Position + Vector3.new(0, 0.8, 0), true, "parried")
	Skill.parried(victim)
	for _, fn in parryListeners do
		task.spawn(fn, attacker, victim)
	end
end

--- A player dashed through the hit while the dash was untouchable: the attacker is left open.
local function slip(attacker: Model, move: MarrowLash.Move, victim: Model)
	local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	local s = stateOf(victim)
	local start = victim:GetAttribute("DodgeStart")
	if not vroot or type(start) ~= "number" or s.slippedAt == start or not aliveHumanoid(attacker)
		or victim:GetAttribute("DodgeKind") ~= "Dash" or not PvP.canHurt(attacker, victim) then
		return
	end
	s.slippedAt = start
	CombatService.stun(attacker, PvP.SLIP_STUN)
	HitRemote:FireAllClients(attacker, victim, move.id, 0, false, Vector3.zero, vroot.Position, true, "slipped")
end

--- Damage fills the ultimate's meter, for the forms that have one.
local function feedMeter(char: Model, damage: number)
	if Kits.of(char).Ultimate then
		local v = char:GetAttribute("Ultimate")
		char:SetAttribute("Ultimate", math.min((if type(v) == "number" then v else 0) + damage * (1 + SkillTrees.trait(char, "meter")) / PvP.ULTIMATE, 1))
	end
end

--- Everyone who still carries this attacker's crystal, and is close enough to matter.
local function takePinned(attacker: Model, s: State, root: BasePart, reach: number): { Model }
	local found: { Model } = {}
	for victim, untilT in s.pinned do
		local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
		if victim.Parent and vroot and untilT + MarrowLash.SERVER_LEEWAY + 0.2 > Deps.now() and (vroot.Position - root.Position).Magnitude < reach then
			table.insert(found, victim)
		end
	end
	table.clear(s.pinned)
	return found
end

--- How much sooner a player's hit lands here than the move says: their client started the
--- move about this long before the server heard of it.
local function headStart(player: Player): number
	return math.clamp(Rewind.oneWay(player), 0, 0.1)
end

--- One damage frame of a move. `spot` is the ground point of a burrowing move.
--- `aimed` (Polar) names who is hit and how each of them flies, wherever they are, whatever the
--- attacker does by now; `landed` hears of everyone it moved.
local function resolve(attacker: Model, player: Player?, move: MarrowLash.Move, blow: Hit, aimDir: Vector3, token: number, spot: Vector3?, aimed: { [Model]: Vector3 }?, landed: ((Model, Vector3) -> ())?)
	local s = stateOf(attacker)
	if s.moveToken ~= token and not aimed then
		return -- interrupted (stunned) before the hit frame
	end
	if not aliveHumanoid(attacker) then
		return
	end
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	if aimed then
		blow = Skill.blow(attacker, move.id, blow) -- startMove has tuned every other
	end

	-- A player's own movement reaches the server a moment late, so a move that travels would be
	-- measured from the middle of its dive: check the rest of the lane too, up to its full reach.
	local zone = move.hitbox
	local rush = move.rush
	if player and rush then
		local gone = (root.Position - s.strikeFrom):Dot(aimDir)
		local long = math.clamp(rush.reach - gone, zone.size.Z, rush.reach)
		zone = { offset = CFrame.new(0, 0, -long / 2), size = Vector3.new(zone.size.X, zone.size.Y, long) }
	end

	local victims = if move.pinned
		then takePinned(attacker, s, root, move.far or 60)
		elseif spot then Hitbox.queryAt(attacker, CFrame.new(spot) * move.hitbox.offset, move.hitbox.size, spot, spot + Vector3.new(0, 2, 0))
		elseif aimed then {}
		else Hitbox.query(attacker, aimDir, zone)
	if not aimed and not move.pinned then
		-- a shell that Molt left behind breaks too
		Wound.swept(attacker, if spot then CFrame.new(spot) * move.hitbox.offset else Hitbox.frame(root, aimDir, zone), zone.size)
		if s.moveToken ~= token then
			return -- it stopped the swing
		end
	end
	for victim in aimed or {} do
		table.insert(victims, victim)
	end
	if player and not spot and not move.pinned and not aimed then
		local eye = root.Position + Vector3.new(0, 1.5, 0)
		for _, late in Rewind.query(player, attacker, Hitbox.frame(root, aimDir, zone), zone.size, eye, victims) do
			-- someone who has just dashed clear is where they are, not where they were
			local dodged = late:GetAttribute("DodgeStart")
			if type(dodged) ~= "number" or Deps.now() - dodged > PvP.DODGE_CLEAR then
				table.insert(victims, late)
			end
		end
	end
	if move.fan then
		victims = Hitbox.inFan(root.Position, aimDir, move.fan, victims)
	end
	if move.pull and #victims > 1 and not (move.id == "Skewer" and SkillTrees.trait(attacker, "pierce") > 0) then
		victims = { victims[1] } -- Skewer drags only the first body in line
	end

	local hitTime = Deps.now()
	local function untouchable(victim: Model): boolean
		return Deps.hasIFrames(victim) or victim:FindFirstChildOfClass("ForceField") ~= nil or not PvP.canHurt(attacker, victim)
	end

	-- `lag`: how far behind the server the victim saw this hit and answered it
	local function land(victim: Model, lag: number)
		local hum = aliveHumanoid(victim)
		local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or not vroot or not victim.Parent or not root.Parent then
			return
		end
		local dodged = victim:GetAttribute("DodgeStart")
		if type(dodged) == "number" and dodged >= hitTime then
			slip(attacker, move, victim)
			return -- they dodged while the hit waited for them, even if that is over by now
		end
		if untouchable(victim) then
			return
		end
		-- while the hit waited, a blow that struck first has knocked its attacker out of the swing.
		-- Blows within two frames of each other trade
		if not aimed and s.outSince >= hitTime and s.outAt < hitTime - 1 / 30 then
			return
		end
		if Block.parries(stateOf(victim).parryAt, hitTime, lag) and Block.faces(victim, root.Position) then
			parry(attacker, player, move, victim, aimDir)
			return
		end
		local victimPlayer = Players:GetPlayerFromCharacter(victim)
		if stateOf(victim).guardMove == "Palate" and Kits.isGuarding(victim, hitTime) then
			-- caught on the blade, from any side, and answered
			parry(attacker, player, move, victim, aimDir)
			local toward = flatUnit(root.Position - vroot.Position, vroot.CFrame.LookVector)
			startMove(victim, victimPlayer, Kits.find("Riposte") :: MarrowLash.Move, toward, true)
			Course.caught(victim)
			return
		elseif stateOf(victim).guardMove == "Brace" and Kits.isGuarding(victim, hitTime) then
			-- caught on the flat, from any side: what comes next is the Warden's choice
			parry(attacker, player, move, victim, aimDir)
			Gear.caught(victim)
			return
		end
		local spark = Polar.short(attacker, victim, move) -- the other charge

		-- a closed shell takes the edge off the hit, and opens on whoever is near
		local guarded = Kits.isGuarding(victim, Deps.now())
		-- a block (F) only covers the front, and wears down
		local blocked = not guarded and Block.covers(victim, root.Position)
		local shielded = guarded or blocked
		local damage = if guarded
			then math.ceil(blow.damage * MyriadMoves.GUARD_DAMAGE)
			elseif blocked then math.ceil(blow.damage * Block.DAMAGE)
			else (blow.damage + spark) * Wounds.softness(victim) * Skill.share(attacker, victim, hum)
		local stun = blow.stun
		local theirs = stateOf(victim)
		-- a light hit on someone in the middle of an armoured move hurts, and does not stop it
		local armoured = not shielded and not move.heavy and theirs.armourUntil > Deps.now()
		shielded = shielded or armoured
		local fresh = theirs.struckBy ~= attacker or theirs.struckToken ~= token
		theirs.struckBy, theirs.struckToken = attacker, token
		if player and victimPlayer then
			local share = PvP.DAMAGE
			if not shielded then
				local left
				left, stun = chain(victim, blow.stun, fresh)
				share *= left
			end
			local exact = damage * share + (if shielded then 0 else theirs.chainCarry)
			damage = math.max(1, math.round(exact))
			if not shielded then
				theirs.chainCarry = exact - damage
			end
		else
			local exact = damage + (if shielded then 0 else theirs.ownCarry)
			damage = math.round(exact)
			if not shielded then
				theirs.ownCarry = exact - damage
			end
		end
		if move.id ~= Kits.of(attacker).Ultimate and move.id ~= "Verdict" and move.id ~= "SecondCut" then
			feedMeter(attacker, damage * (if victimPlayer then 1 else PvP.ULTIMATE_NPC))
		end
		feedMeter(victim, damage * PvP.ULTIMATE_TAKEN)
		-- a hit that would kill may put them down instead (DownService)
		if damage < hum.Health or not CombatService.onLethal or not CombatService.onLethal(victim, attacker) then
			hum:TakeDamage(damage)
		end
		local killed = hum.Health <= 0
		local broke = blocked and spendGuard(victim, if move.breaks then Block.STRENGTH else Block.cost(blow.damage, move.heavy) * Skill.guard(attacker, victim)) and not killed
		if blocked and not broke and move.heavy and not move.breaks and s.moveToken == token then
			-- thrown off by the block: open to an answer
			s.busyUntil = math.max(s.busyUntil, hitTime + Block.HEAVY_OPEN)
			attacker:SetAttribute("RecoverAt", s.busyUntil)
		end

		Polar.struck(attacker, victim, move, shielded, spark > 0)
		Wound.struck(attacker, victim, move.id, shielded)
		Course.struck(attacker, player, victim, move.id, blow.damage, shielded, token, aimDir)
		Gear.struck(attacker, move.id, shielded, token)
		Skill.struck(attacker, player, victim, move.id, damage, shielded, killed or victim:GetAttribute("Downed") == true, token)
		if aimed and broke then
			shielded = false -- thrown out of the guard it has just lost
		end

		-- knockback / pull
		local away = flatUnit(vroot.Position - root.Position, aimDir)
		local velocity: Vector3
		local pushTime = Push.time(move)
		if shielded then
			velocity = Vector3.zero
		elseif aimed then
			velocity = aimed[victim] or Vector3.zero
		elseif move.pull then
			local target = root.Position + aimDir * move.pull
			local delta = target - vroot.Position
			velocity = Vector3.new(delta.X, 0, delta.Z) / pushTime + Vector3.new(0, move.lift, 0)
			if velocity.Magnitude > 140 then
				velocity = velocity.Unit * 140
			end
		else
			local push = blow.knockback
			if push < 0 then
				-- a drag stops 4 studs out instead of pulling the target through
				local gap = ((vroot.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude - 4
				push = -math.clamp(gap / pushTime, 0, -push)
			end
			velocity = away * push + Vector3.new(0, blow.lift, 0)
		end

		if broke then
			CombatService.stun(victim, Block.BREAK_STUN)
		elseif not killed and not shielded and stun > 0 then
			CombatService.stun(victim, stun)
			local vs = stateOf(victim)
			vs.comboedUntil, vs.comboedBy = Deps.now() + stun, attacker
			vs.outAt, vs.outSince = hitTime, Deps.now()
		end
		if victimPlayer and fresh and not shielded and not killed then
			local meter = victim:GetAttribute("Breakout")
			victim:SetAttribute("Breakout", math.min(math.round(((if type(meter) == "number" then meter else 0) * PvP.BREAKOUT_HITS + 1 + SkillTrees.trait(victim, "breakout")) * 100) / 100 / PvP.BREAKOUT_HITS, 1))
		end
		if not victimPlayer and not shielded and not move.still then
			CombatService.push(victim, velocity, pushTime, move.heavy and not killed)
			if move.slam then
				Push.slam(vroot)
			elseif move.launch and not killed then
				Push.hover(vroot, move.launch, MarrowLash.AIR_TIME)
			end
		end
		if move.pins and not shielded and not killed then
			s.pinned[victim] = Deps.now() + move.pins
			attacker:SetAttribute("PinnedUntil", Deps.now() + move.pins)
		end
		if move.launch and not shielded then
			-- it landed: both are in the air, and the next lash is the Drop
			s.airUntil = Deps.now() + MarrowLash.AIR_TIME
			if not player then
				Push.hover(root, move.launch, MarrowLash.AIR_TIME)
			end
		end

		local hitPos = vroot.Position + Vector3.new(0, 0.8, 0)
		HitRemote:FireAllClients(attacker, victim, move.id, damage, killed, velocity, hitPos, shielded, if broke then "broken" elseif blocked then "held" elseif armoured then "armoured" else nil)

		local info: HitInfo = {
			attacker = attacker,
			attackerPlayer = player,
			victim = victim,
			victimPlayer = victimPlayer,
			move = move.id,
			damage = damage,
			killed = killed,
		}
		for _, fn in table.clone(hitListeners) do
			task.spawn(fn, info)
		end
		if landed and not shielded and not killed then
			landed(victim, velocity)
		end

		local vs = stateOf(victim)
		if guarded and not killed and vs.guardMove then
			vs.guardMove = nil
			local toward = flatUnit(root.Position - vroot.Position, vroot.CFrame.LookVector)
			startMove(victim, victimPlayer, MyriadMoves.Moves.Bristle, toward, true)
			-- the shell still covers the body until it has burst
			victim:SetAttribute("GuardUntil", Deps.now() + MyriadMoves.Moves.Bristle.hitAt + 0.05)
		end
	end

	local early = if player then headStart(player) else 0
	for _, victim in victims do
		if untouchable(victim) then
			if victim:GetAttribute("Dodging") == true then
				slip(attacker, move, victim)
			end
			continue
		end
		-- their F or dodge may still be on its way; someone stunned can do neither
		local owner = Players:GetPlayerFromCharacter(victim)
		local wait = if owner and not Deps.isStunned(victim) then math.min(Block.PARRY_GRACE + early + Rewind.oneWay(owner) * 2, Block.PARRY_GRACE_MAX) else 0
		if wait > 1 / 60 then
			task.delay(wait, land, victim, math.max(wait - Block.PARRY_GRACE, 0))
		else
			land(victim, 0)
		end
	end
end

--- Where a burrowing move comes up: on the ground under the first target ahead,
--- or a fixed distance ahead when there is none (short of any wall).
local function burrowSpot(attacker: Model, move: MarrowLash.Move, aimDir: Vector3): Vector3?
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	local burrow = move.burrow
	if not root or not burrow then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { attacker }
	for _, m in Hitbox.query(attacker, aimDir, burrow.seek) do
		table.insert(ignore, m)
	end
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local from: Vector3
	local target = ignore[2] and ignore[2]:FindFirstChild("HumanoidRootPart") :: BasePart?
	if target then
		from = target.Position
	else
		local wall = Workspace:Raycast(root.Position, aimDir * burrow.reach, params)
		from = root.Position + aimDir * (if wall then math.max(wall.Distance - 2, 0) else burrow.reach)
	end
	local ground = Workspace:Raycast(from + Vector3.new(0, 1, 0), Vector3.new(0, -16, 0), params)
	return if ground then ground.Position else nil
end

--- Whether this press is one that gets its owner out of the combo they are in (Molt), and is ready.
local function escapes(attacker: Model, kind: string): boolean
	local id = (Kits.of(attacker) :: any)[kind]
	local move = if type(id) == "string" then Kits.find(id) else nil
	local s = stateOf(attacker)
	local now = Deps.now()
	return move ~= nil and move.escapes == true and now <= s.comboedUntil and now + MarrowLash.SERVER_LEEWAY >= (s.readyAt[id] or 0)
end

--- Start a move for any humanoid model. Returns the move id, or nil + reason.
--- `goal`: the person or the place a move with `goal` goes to.
function CombatService.performMove(attacker: Model, kind: string, aimDir: Vector3, player: Player?, goal: any?): (string?, string?)
	if not VALID_KIND[kind] then
		return nil, "kind"
	end
	local hum = aliveHumanoid(attacker)
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then
		return nil, "dead"
	end
	local slipping = Deps.isStunned(attacker) and escapes(attacker, kind)
	if Deps.isStunned(attacker) and not slipping then
		return nil, "stunned"
	end
	if evading(attacker) then
		return nil, "dodging"
	end
	if attacker:GetAttribute("Blocking") == true then
		return nil, "blocking"
	end
	if attacker:GetAttribute("Devouring") == true then
		return nil, "devouring"
	end
	local s = stateOf(attacker)
	local now = Deps.now()
	if player then
		local wait = Kits.readyIn(attacker, now)
		if not wait then
			return nil, "sheathed"
		elseif wait > MarrowLash.SERVER_LEEWAY then
			return nil, "drawing"
		end
	end
	local kit = Kits.of(attacker)
	local dropping = (kit :: any)[kind] == "Sleight"
	if dropping then
		if not Course.mayDrop(s.swing, s.landsAt, now) then
			return nil, "late"
		end
	elseif now + MarrowLash.SERVER_LEEWAY < s.busyUntil and not slipping then
		return nil, "busy"
	end

	local moveId: string
	if kind == "Lash" and now <= s.airUntil + MarrowLash.SERVER_LEEWAY then
		moveId = kit.Drop
	elseif kind == "Rise" then
		-- in the air already (or flying) there is nothing to rise from
		if s.combo ~= 3 or now > s.lastLashCancel + MarrowLash.COMBO_WINDOW + MarrowLash.SERVER_LEEWAY or attacker:GetAttribute("Flight") ~= nil then
			return nil, "combo"
		end
		moveId = kit.Rise
	elseif kind == "Lash" then
		if now + MarrowLash.SERVER_LEEWAY < s.finisherLock then
			return nil, "busy"
		end
		local chained = s.combo > 0 and s.combo < 4 and now <= s.lastLashCancel + MarrowLash.COMBO_WINDOW + MarrowLash.SERVER_LEEWAY
		local idx = if chained then s.combo + 1 else 1
		s.combo = idx
		moveId = kit.chain[idx]
	else
		local pinned = attacker:GetAttribute("PinnedUntil")
		local special = Kits.ability(kit, kind, if type(pinned) == "number" then pinned else 0, now)
		if not special then
			return nil, "kind"
		end
		if now + MarrowLash.SERVER_LEEWAY < (s.readyAt[special] or 0) then
			return nil, "cooldown"
		end
		if (Kits.find(special) :: MarrowLash.Move).goal and not Wound.allows(attacker, special, goal) then
			return nil, "goal"
		end
		if kind == "Ultimate" and player then
			local meter = attacker:GetAttribute("Ultimate")
			if type(meter) ~= "number" or meter < 1 then
				return nil, "meter"
			end
			attacker:SetAttribute("Ultimate", 0) -- spent last, so a refused press costs nothing
		end
		if not (Kits.find(special) :: MarrowLash.Move).keepsCombo then
			s.combo = 0
		end
		moveId = special
		if dropping and (s.swing == kit.chain[#kit.chain] or s.swing == kit.Rise) then
			s.combo, s.finisherLock = #kit.chain - 1, 0 -- the finish can still be had, or the rise
		end
		if special ~= (kit :: any)[kind] then
			attacker:SetAttribute("PinnedUntil", nil) -- the follow-up is spent
		end
	end
	local move = Kits.find(moveId) :: MarrowLash.Move
	local cooldown = Gears.cooldown(attacker, moveId, Polarity.cooldown(attacker, moveId, SkillTrees.cooldown(attacker, move), now), now)
	if cooldown > 0 then
		s.readyAt[moveId] = now + cooldown
	end
	if move.polar then
		move = Polar.variant(attacker, move, aimDir)
	elseif move.course then
		move = Course.variant(attacker, move)
	elseif move.gear then
		move = Gear.variant(attacker, move)
	end
	if moveId == kit.chain[1] then
		Course.string(attacker)
	end
	s.goal = if move.goal then goal else nil
	if slipping then
		-- as breaking out: the string on them is over
		s.comboedUntil, s.chainUntil = 0, 0
		unstun(attacker, player)
	end
	if move.keepsCombo then
		if s.combo > 0 then
			s.lastLashCancel = now + move.cancelAt -- the string goes on after it
		end
	else
		s.airUntil = 0
	end
	if moveId == kit.Rise or moveId == kit.Drop then
		s.finisherLock = now + move.endAt + MarrowLash.COMBO_RESET
		s.combo = 0
	elseif kind == "Lash" then
		s.lastLashCancel = now + move.cancelAt
		if s.combo == #kit.chain then
			s.finisherLock = now + move.endAt + MarrowLash.COMBO_RESET
			s.combo = 0
		end
	end
	startMove(attacker, player, move, aimDir, false)
	return moveId, nil
end

--- Play a move that has passed every check: state, broadcast and damage frames.
--- `forced` moves (the counter) were not predicted, so their own client is told too.
function startMove(attacker: Model, player: Player?, move: MarrowLash.Move, aimDir: Vector3, forced: boolean)
	move = SkillTrees.tune(attacker, move)
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart
	local s = stateOf(attacker)
	s.busyUntil = Deps.now() + move.cancelAt
	s.guardMove = nil
	attacker:SetAttribute("GuardUntil", nil)
	s.moveToken += 1
	s.armourUntil = if move.armour then Deps.now() + move.armour else 0
	attacker:SetAttribute("ArmourUntil", if move.armour then s.armourUntil else nil)
	s.strikeFrom = root.Position
	local token = s.moveToken

	local dir = flatUnit(aimDir, root.CFrame.LookVector)
	attacker:SetAttribute("RecoverAt", s.busyUntil) -- a dodge may cut the move short from here
	attacker:SetAttribute("Attacking", true)
	-- attacking gives up the safety of a dodge or a fresh spawn
	attacker:SetAttribute("Dodging", false)
	attacker:SetAttribute("IFrameUntil", 0)
	attacker:SetAttribute("SafeUntil", 0)
	if not player then
		marrowOut(attacker, s)
	end
	-- a player's own client slows them and glides them into the hit (CharacterController.strike):
	-- from here it would come a round trip late, and end late too
	if not player then
		setSpeed(nil, attacker, move.moveSpeed)
	end
	lockForMove(player, true)

	-- NPC attackers have no client to turn them, so the server faces them
	if not player then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
	end

	-- everyone else renders the cast; the attacker already predicted it
	for _, other in Players:GetPlayers() do
		if forced or other ~= player then
			CastRemote:FireClient(other, attacker, move.id, dir)
		end
	end

	-- latency compensation: the client started this move ~one-way-ping ago. Not for a move that
	-- travels: the one it hits should see it arrive first
	local comp = 0
	if player and not forced and not move.rush then
		comp = headStart(player)
	end
	s.swing, s.landsAt = move.id, Deps.now() + math.max(move.hitAt - comp, 0.03)
	if move.course then
		Course.begin(attacker, move, function()
			return s.moveToken == token
		end, comp)
	end
	if move.gear then
		Gear.begin(attacker, move, function()
			return s.moveToken == token
		end, comp)
	end
	if move.polar then
		Polar.begin(attacker, player, move, function()
			return s.moveToken == token
		end, comp)
	end
	if move.wound then
		Wound.begin(attacker, player, move, dir, s.goal, function()
			return s.moveToken == token
		end, comp)
	end
	local burrow, guard = move.burrow, move.guard
	if burrow then
		task.delay(math.max(burrow.lockAt - comp, 0.03), function()
			if s.moveToken ~= token then
				return
			end
			local spot = burrowSpot(attacker, move, dir)
			if spot then
				local wait = move.hitAt - burrow.lockAt
				EruptRemote:FireAllClients(attacker, spot, wait)
				task.delay(wait, resolve, attacker, player, move, move, dir, token, spot)
			end
		end)
	elseif guard then
		task.delay(math.max(guard.from - comp, 0.03), function()
			if s.moveToken == token then
				s.guardMove = move.id
				attacker:SetAttribute("GuardUntil", Deps.now() + guard.to - guard.from)
			end
		end)
	elseif not move.harmless then
		task.delay(math.max(move.hitAt - comp, 0.03), resolve, attacker, player, move, move, dir, token)
		for _, more in move.hits or {} do
			task.delay(math.max(more.at - comp, 0.03), resolve, attacker, player, move, more, dir, token)
		end
	end

	local function finish()
		if s.moveToken == token and attacker.Parent then
			local left = s.busyUntil - Deps.now()
			if left > 0.02 then
				task.delay(left, finish) -- a block holds them longer (Block.HEAVY_OPEN)
				return
			end
			attacker:SetAttribute("Attacking", false)
			setSpeed(player, attacker, nil)
			lockForMove(player, false)
		end
	end
	task.delay(move.endAt, finish)
end

--- End what is left of the last attack, for a dodge or a block.
local function cutShort(char: Model, player: Player)
	if char:GetAttribute("Attacking") == true then
		local s = stateOf(char)
		s.moveToken += 1
		s.busyUntil = 0
		s.airUntil = 0
		s.armourUntil = 0
		s.guardMove = nil
		char:SetAttribute("GuardUntil", nil)
		char:SetAttribute("ArmourUntil", nil)
		char:SetAttribute("Attacking", false)
		setSpeed(player, char, nil)
		lockForMove(player, false)
	end
end

--- A dodge the server accepted ends the block and the last attack.
local function onDodged(player: Player)
	local char = player.Character
	if char then
		setBlocking(char, player, false)
		cutShort(char, player)
	end
end

-- ------------------------------------------------------------------ lifecycle
function CombatService.init()
	local services = script.Parent
	local mv = services and services:FindFirstChild("Movement")
	if mv and mv:IsA("ModuleScript") then
		local ok, res = pcall(require, mv)
		if ok then
			Movement = res
		end
	end

	AttackRemote = Deps.event("Combat", "Attack")
	CastRemote = Deps.event("Combat", "Cast")
	HitRemote = Deps.event("Combat", "Hit")
	RejectRemote = Deps.event("Combat", "Reject")
	FormRemote = Deps.event("Combat", "Form")
	EruptRemote = Deps.event("Combat", "Erupt")
	DrawRemote = Deps.event("Combat", "Draw")
	BlockRemote = Deps.event("Combat", "Block")
	BreakoutRemote = Deps.event("Combat", "Breakout")
	Skill.remotes()
end

function CombatService.start()
	Rewind.start()
	Polar.init({ resolve = resolve, state = stateOf, alive = aliveHumanoid })
	Wound.init({ resolve = resolve, state = stateOf, alive = aliveHumanoid })
	Course.init({ resolve = resolve, state = stateOf, alive = aliveHumanoid })
	Gear.init({ resolve = resolve, state = stateOf, alive = aliveHumanoid })
	Skill.init({ state = stateOf, alive = aliveHumanoid })
	if Movement and Movement.dodged then
		Movement.dodged:Connect(onDodged)
	end

	AttackRemote.OnServerEvent:Connect(function(player: Player, kind: any, aimDir: any, goal: any)
		if not Deps.allow(player, "Combat.Attack", 8) then
			return
		end
		if type(kind) ~= "string" or not VALID_KIND[kind] or not isFiniteVector(aimDir) then
			return
		end
		local char = player.Character
		if not char then
			return
		end
		local moveId, reason = CombatService.performMove(char, kind, aimDir, player, goal)
		if not moveId then
			RejectRemote:FireClient(player, kind, reason)
		end
	end)

	DrawRemote.OnServerEvent:Connect(function(player: Player, out: any)
		if type(out) ~= "boolean" then
			return
		end
		local char = player.Character
		local hum = char and aliveHumanoid(char)
		if not char or not hum then
			return
		end
		local reason = if not Deps.allow(player, "Combat.Draw", 5)
			then "rate"
			elseif out and Sides.isWarden(char) and not Sides.ARMED then "side"
			elseif Deps.isStunned(char) then "stunned"
			elseif char:GetAttribute("Attacking") == true or char:GetAttribute("Devouring") == true then "busy"
			else nil
		if reason then
			RejectRemote:FireClient(player, "Draw", reason)
			return
		end
		setDrawn(char, hum, out)
	end)

	BreakoutRemote.OnServerEvent:Connect(function(player: Player)
		if Deps.allow(player, "Combat.Breakout", 5) then
			breakOut(player)
		end
	end)

	BlockRemote.OnServerEvent:Connect(function(player: Player, on: any)
		if type(on) ~= "boolean" then
			return
		end
		local char = player.Character
		if not char then
			return
		end
		if not on then
			-- before the rate limit: a lost release would leave them stuck
			setBlocking(char, player, false)
			return
		end
		local now = Deps.now()
		local wait = Kits.readyIn(char, now)
		local reason = if not Deps.allow(player, "Combat.Block", 8)
			then "rate"
			elseif not aliveHumanoid(char) then "dead"
			elseif Deps.isStunned(char) then "stunned"
			elseif midAttack(char, now) or char:GetAttribute("Devouring") == true then "busy"
			elseif evading(char) then "dodging"
			elseif not wait then "sheathed"
			elseif wait > MarrowLash.SERVER_LEEWAY then "drawing"
			elseif Block.isBroken(char, now) then "broken"
			else nil
		if reason then
			RejectRemote:FireClient(player, "Block", reason)
			return
		end
		local s = stateOf(char)
		if char:GetAttribute("Blocking") ~= true and now >= s.parryReadyAt then
			s.parryAt = now
			s.parryReadyAt = now + Block.PARRY_COOLDOWN
		end
		cutShort(char, player)
		setBlocking(char, player, true)
	end)
	-- a character that goes (reset, or fell out of the world) must not leave its stun or slow walk
	-- to the next one: its own timers stop with it
	local function watch(player: Player)
		player.CharacterRemoving:Connect(function(char)
			setBlocking(char, player, false)
			local s = states[char]
			if s then
				s.moveToken += 1
				s.stunToken += 1
			end
			if Movement and Movement.unlock then
				Movement.unlock(player, "Stun")
				Movement.unlock(player, "Combat")
				Movement.setSpeed(player, "Combat", nil)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	-- kagune form switch (Marrow tendrils / segmented Myriad / Lantern Moth wings). The form decides the
	-- moves too (shared Kits), so it only changes between attacks. It never pulls the
	-- kagune out; one that is out grows again in the new form.
	FormRemote.OnServerEvent:Connect(function(player: Player, form: any)
		if not Deps.allow(player, "Combat.Form", 2) then
			return
		end
		if form ~= "Marrow" and form ~= "Myriad" and form ~= "Lantern" and form ~= "Bellwether" and form ~= "Stormline" and form ~= "Executioner" and form ~= "Aristocrat" and form ~= "Omen" then
			return
		end
		local char = player.Character
		if not char or Sides.isWarden(char) or char:GetAttribute("Attacking") == true or char:GetAttribute("Devouring") == true or not aliveHumanoid(char) then
			return
		end
		stateOf(char).combo = 0
		if char:GetAttribute("MarrowOut") == true and Kits.of(char) ~= Kits[form] then
			char:SetAttribute("MarrowReady", Deps.now() + MarrowLash.DRAW_TIME)
			setBlocking(char, player, false)
		end
		char:SetAttribute("KaguneForm", form)
		player:SetAttribute("KaguneForm", form) -- kept across respawns
	end)

	local npc = script:FindFirstChild("NpcTarget")
	if npc and npc:IsA("ModuleScript") then
		require(npc).start(CombatService)
	end
end

return CombatService
