--!strict
--[[
	CombatService — server authority for Marrow Lash (and later abilities).

	Flow for one attack:
	  client  -> Combat.Attack(moveKind, aimDir)        "Lash" or "Skewer"
	  server     validates (types, rate, alive, stun, busy, cooldown, combo order),
	             picks the move (Lash1..4 by its own combo clock), sets Attacking,
	             slows the attacker through Movement, broadcasts Combat.Cast to the
	             other clients, then at hitAt runs the shared Hitbox query from the
	             attacker's *server* position and applies damage, stun, knockback.
	  server  -> Combat.Hit(attacker, victim, moveId, damage, killed, velocity, pos)
	             to everyone (impact VFX, damage numbers, victim flinch/knockback).
	  server  -> Combat.Reject(reason) to the attacker if a request was refused,
	             so the client can drop its predicted pose.

	Other services can listen to hits (hunt, morality, suspicion):
	  CombatService.onHit(function(info) ... end)  -> returns a disconnect function
	and drive an NPC attacker with CombatService.performMove(model, "Lash", dir).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local Deps = require(Shared:WaitForChild("Deps"))
local Hitbox = require(Shared:WaitForChild("Hitbox"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))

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
	skewerReadyAt: number,
	moveToken: number,
	marrowToken: number,
	stunToken: number,
}

local states: { [Model]: State } = {}
local hitListeners: { (HitInfo) -> () } = {}

local AttackRemote: RemoteEvent
local CastRemote: RemoteEvent
local HitRemote: RemoteEvent
local RejectRemote: RemoteEvent
local FormRemote: RemoteEvent

local Movement: any = nil

local VALID_KIND = { Lash = true, Skewer = true }

-- ------------------------------------------------------------------ helpers
local function stateOf(model: Model): State
	local s = states[model]
	if not s then
		s = {
			combo = 0,
			lastLashCancel = -math.huge,
			busyUntil = 0,
			finisherLock = 0,
			skewerReadyAt = 0,
			moveToken = 0,
			marrowToken = 0,
			stunToken = 0,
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

local function aliveHumanoid(model: Model): Humanoid?
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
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
			Movement.lock(player, "Combat", { sprint = true, dodge = true })
		else
			Movement.unlock(player, "Combat")
		end
	end
end

local function marrowOut(model: Model, s: State)
	s.marrowToken += 1
	local token = s.marrowToken
	model:SetAttribute("MarrowOut", true)
	task.delay(MarrowLash.MARROW_LINGER, function()
		if s.marrowToken == token and model.Parent then
			model:SetAttribute("MarrowOut", false)
		end
	end)
end

--- Stun any humanoid model (player character or NPC). Stacks by taking the later end.
function CombatService.stun(victim: Model, duration: number)
	local now = Deps.now()
	local current = victim:GetAttribute("StunnedUntil")
	local untilT = math.max(type(current) == "number" and current or 0, now + duration)
	victim:SetAttribute("StunnedUntil", untilT)
	victim:SetAttribute("Attacking", false)

	local s = stateOf(victim)
	s.stunToken += 1
	s.moveToken += 1 -- interrupts a move that has not reached its hit frame yet
	s.combo = 0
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

--- Push a model with a short-lived LinearVelocity (beats Humanoid ground braking).
--- Used for server-owned bodies (NPCs). Player victims apply it on their own client.
function CombatService.push(victim: Model, velocity: Vector3, duration: number, knockdown: boolean)
	local root = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = victim:FindFirstChildOfClass("Humanoid")
	if not root then
		return
	end
	local att = root:FindFirstChild("RootAttachment") :: Attachment?
	if not att then
		att = Instance.new("Attachment")
		att.Name = "RootAttachment"
		att.Parent = root
	end
	local lv = Instance.new("LinearVelocity")
	lv.Name = "CombatPush"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = velocity
	lv.MaxForce = root.AssemblyMass * 4000
	lv.Parent = root
	if knockdown and hum then
		hum:ChangeState(Enum.HumanoidStateType.FallingDown)
	end
	task.delay(duration, function()
		lv:Destroy()
	end)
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

-- ------------------------------------------------------------------ resolve
local function resolve(attacker: Model, player: Player?, move: MarrowLash.Move, aimDir: Vector3, token: number)
	local s = stateOf(attacker)
	if s.moveToken ~= token then
		return -- interrupted (stunned) before the hit frame
	end
	if not aliveHumanoid(attacker) then
		return
	end
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local victims = Hitbox.query(attacker, aimDir, move.hitbox)
	if move.pull and #victims > 1 then
		victims = { victims[1] } -- Skewer drags only the first body in line
	end

	for _, victim in victims do
		local hum = aliveHumanoid(victim)
		local vroot = victim:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or not vroot then
			continue
		end
		if Deps.hasIFrames(victim) then
			continue
		end
		if victim:FindFirstChildOfClass("ForceField") then
			continue
		end

		hum:TakeDamage(move.damage)
		local killed = hum.Health <= 0

		-- knockback / pull
		local away = flatUnit(vroot.Position - root.Position, aimDir)
		local velocity: Vector3
		local pushTime = if move.heavy then 0.22 else 0.12
		if move.pull then
			local target = root.Position + aimDir * move.pull
			local delta = target - vroot.Position
			velocity = Vector3.new(delta.X, 0, delta.Z) / 0.2 + Vector3.new(0, move.lift, 0)
			if velocity.Magnitude > 140 then
				velocity = velocity.Unit * 140
			end
			pushTime = 0.2
		else
			velocity = away * move.knockback + Vector3.new(0, move.lift, 0)
		end

		if not killed then
			CombatService.stun(victim, move.stun)
		end
		local victimPlayer = Players:GetPlayerFromCharacter(victim)
		if not victimPlayer then
			CombatService.push(victim, velocity, pushTime, move.heavy and not killed)
		end

		local hitPos = vroot.Position + Vector3.new(0, 0.8, 0)
		HitRemote:FireAllClients(attacker, victim, move.id, move.damage, killed, velocity, hitPos)

		local info: HitInfo = {
			attacker = attacker,
			attackerPlayer = player,
			victim = victim,
			victimPlayer = victimPlayer,
			move = move.id,
			damage = move.damage,
			killed = killed,
		}
		for _, fn in table.clone(hitListeners) do
			task.spawn(fn, info)
		end
	end
end

--- Start a move for any humanoid model. Returns the move id, or nil + reason.
function CombatService.performMove(attacker: Model, kind: string, aimDir: Vector3, player: Player?): (string?, string?)
	if not VALID_KIND[kind] then
		return nil, "kind"
	end
	local hum = aliveHumanoid(attacker)
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then
		return nil, "dead"
	end
	if Deps.isStunned(attacker) then
		return nil, "stunned"
	end
	if attacker:GetAttribute("Dodging") == true then
		return nil, "dodging"
	end
	local s = stateOf(attacker)
	local now = Deps.now()
	if now + MarrowLash.SERVER_LEEWAY < s.busyUntil then
		return nil, "busy"
	end

	local moveId: string
	if kind == "Lash" then
		if now + MarrowLash.SERVER_LEEWAY < s.finisherLock then
			return nil, "busy"
		end
		local chained = s.combo > 0 and s.combo < 4 and now <= s.lastLashCancel + MarrowLash.COMBO_WINDOW + MarrowLash.SERVER_LEEWAY
		local idx = if chained then s.combo + 1 else 1
		s.combo = idx
		moveId = MarrowLash.LASH_CHAIN[idx]
	else
		if now + MarrowLash.SERVER_LEEWAY < s.skewerReadyAt then
			return nil, "cooldown"
		end
		s.skewerReadyAt = now + MarrowLash.SKEWER_COOLDOWN
		s.combo = 0
		moveId = "Skewer"
	end
	local move = MarrowLash.Moves[moveId]

	s.busyUntil = now + move.cancelAt
	if moveId ~= "Skewer" then
		s.lastLashCancel = now + move.cancelAt
	end
	if moveId == "Lash4" then
		s.finisherLock = now + move.endAt + MarrowLash.COMBO_RESET
		s.combo = 0
	end
	s.moveToken += 1
	local token = s.moveToken

	local dir = flatUnit(aimDir, root.CFrame.LookVector)
	attacker:SetAttribute("Attacking", true)
	marrowOut(attacker, s)
	setSpeed(player, attacker, move.moveSpeed)
	lockForMove(player, true)

	-- NPC attackers have no client to turn them, so the server faces them
	if not player then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
	end

	-- everyone else renders the cast; the attacker already predicted it
	for _, other in Players:GetPlayers() do
		if other ~= player then
			CastRemote:FireClient(other, attacker, moveId, dir)
		end
	end

	-- latency compensation: the client started this move ~one-way-ping ago
	local comp = 0
	if player then
		comp = math.clamp(player:GetNetworkPing(), 0, 0.1)
	end
	task.delay(math.max(move.hitAt - comp, 0.03), resolve, attacker, player, move, dir, token)

	task.delay(move.endAt, function()
		if s.moveToken == token and attacker.Parent then
			attacker:SetAttribute("Attacking", false)
			setSpeed(player, attacker, nil)
			lockForMove(player, false)
		end
	end)
	return moveId, nil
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
end

function CombatService.start()
	AttackRemote.OnServerEvent:Connect(function(player: Player, kind: any, aimDir: any)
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
		local moveId, reason = CombatService.performMove(char, kind, aimDir, player)
		if not moveId then
			RejectRemote:FireClient(player, kind, reason)
		end
	end)

	-- kagune form switch (Marrow tendrils / segmented Myriad). Purely visual for
	-- now: moves, hitboxes and damage are identical, so the client only picks a form.
	FormRemote.OnServerEvent:Connect(function(player: Player, form: any)
		if not Deps.allow(player, "Combat.Form", 2) then
			return
		end
		if form ~= "Marrow" and form ~= "Myriad" then
			return
		end
		local char = player.Character
		if not char or char:GetAttribute("Attacking") == true or not aliveHumanoid(char) then
			return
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
